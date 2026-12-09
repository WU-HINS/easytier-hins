**TL;DR** — With `RUST_LOG` enabled on a busy central node, the data plane was found dead while `easytier-cli peer` still reported all peers healthy (`loss 0.0%`). The cause chain is: the per-connection *ordinary* queue is only **32 entries deep**, overflow goes through `try_send` and **drops the packet silently**, and `BufferFull` is explicitly excluded from `notify_close`, so the connection is **never rebuilt**. Heartbeat has its own 8-entry queue and keeps working, which is why the peer table stays green. Two proposals at the end (A: deeper queue, B: rebuild on sustained BufferFull).

---

# 数据面静默停摆：ordinary 队列仅 32 深度、溢出即丢包、且永远不重建连接

v2.7.1，6 节点 UDP/TCP 混连，中心节点 `10.200.0.1`。周期性（约每半个月，近期每天）出现
**peer 面板全绿、数据面双向不通**，重启即恢复。

## 现象

- `ping`/TCP 到多个对端全部失败；`easytier-cli peer` 仍显示 6 条 peer、`loss 0.0%`、route 全 `DIRECT`
- 中心节点 proxy 端口上堆积 **2,025 条半开连接**（1,351 FIN-WAIT-2 + 669 ESTAB）
- 从对端向中心节点方向一切正常（对端 30 分钟内 0 错误），**只有中心节点 → 对端单向失效**

## 关键日志（`RUST_LOG` 打开后）

``
ERROR gateway::proxy::wrapped_transport: failed to send wrapped transport packet
  error=Tunnel(BufferFull) transport=Kcp role=Destination peer_id=1321152350
``

30 分钟内 359 条；同时

``
WARN gateway::proxy::tcp_proxy_engine: syn nat entry expired
  flow: src: 10.200.0.1:41710, mapped_dst: 10.200.0.2:8080
``

61 条 —— SYN 被翻译后包发不出去，NAT 条目到期作废。

**所有 socket 的 Send-Q 均为 0**，内核层没有背压，堵点在进程内。

## 代码路径

`tunnel/mpsc.rs:71`

``rust
let (sender, receiver) = channel(32);          // ordinary，深 32
let (tx, rx) = channel(8);                     // heartbeat，仅连接类通道
``

`peers/conn/peer_conn.rs:1472`

``rust
let result = if is_heartbeat(&msg) {
    self.sink.send(msg).await
} else {
    let result = self.sink.try_send(msg);       // 满了直接丢
    ...
};
if let Err(error) = result {
    if !matches!(error, TunnelError::BufferFull) {
        self.close_event_notifier.notify_close();   // BufferFull 被显式排除
    }
``

三者叠加：

1. ordinary 队列只有 **32 条**，按 1352 B/包、1.6 MB/s 估算只能吸收 **约 26 ms** 的突发
2. 溢出走 `try_send` → 直接丢弃，只打一条 ERROR
3. `BufferFull` 不触发 `notify_close`，连接永远不重建
4. 心跳走容量 8 的独立队列，**照常收发** → 面板始终 `loss 0.0%`

于是“一次拥塞”变成“永久数据面死亡且监控不可见”。

## 两个方案

### A · 治本：加大 ordinary 队列深度（本 PR）

`ORDINARY_QUEUE_CAPACITY = 1024`（32 → 1024，约 32 倍突发容忍度）。

- 不改背压语义、不改丢弃策略、不动热路径逻辑
- 内存代价：约 1.4 MB/连接（按 1400 B/包），8 条连接约 11 MB
- 仍是“满了才丢”，但把 26 ms 拉到约 830 ms，普通突发基本吸收得掉

### B · 治标：持续 BufferFull 触发重建

在 `peer_conn.rs` 记录连续 `BufferFull` 次数，超过阈值（如 1000 次或持续 5 s）就
`notify_close()`，让连接重建。代价是可能产生重连风暴，需要限频。

### 也可考虑

把 proxy 路径改为有界等待（`timeout(50ms, send())`）而不是立刻丢——但这会改变作者刻意设计的
“不能阻塞共享 dispatcher”语义，需要维护者判断。

## 环境

EasyTier 2.7.1 / `multi_thread=true` / 中心节点 net=host，`enable_kcp_proxy` 开启，
`proxy_cidrs=10.200.1.0/24`。完整取证（ss/conntrack/pcap/CLI 全量）可提供。