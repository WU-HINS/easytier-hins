# 0002 前提验证（源码级，已核对）

补丁：`patches/0002-pingpong-send-timeout.patch`
落点：`easytier-core/src/peers/conn/peer_conn_ping.rs` · `PeerConnPinger::pingpong()`

## 1. 阻塞点确实存在

`do_pingpong_once` 第 197 行：

```rust
self.sink.send(req).await?;
```

`tunnel/mpsc.rs:38-47`：

```rust
pub async fn send(&self, item: ZCPacket) -> Result<(), TunnelError> {
    let sender = self.sender(&item);
    match sender.try_send(item) {
        Ok(()) => Ok(()),
        Err(TrySendError::Full(item)) => {
            sender.send(item).await.map_err(|_| TunnelError::Shutdown)   // ← 满则永久等待
        }
        Err(TrySendError::Closed(_)) => Err(TunnelError::Shutdown),
    }
}
```

channel 是 **有界** 的：`tunnel/mpsc.rs:71` `let (sender, receiver) = channel(32);`

源码自带测试 `sender_falls_back_to_waiting_when_channel_is_full`（275 行）直接证明"满即挂起"。

## 2. 现有的 2s timeout 覆盖不到它

`do_pingpong_once` 内：

```rust
let resp = timeout(Duration::from_secs(2), async {
    if let Some(token) = liveness_token { ... } else { wait_for_pong.await ... }
}).await;
```

这个 timeout **只包住"等 pong"**；`sink.send()` 在它之前，不在其中。

## 3. 后果链（与现场证据逐条对应）

| 源码位置 | 后果 | 现场对应 |
|---|---|---|
| 197 行 `sink.send().await` 阻塞 | pingpong 任务永不返回 | 该 peer 的 pingpong 停摆 |
| 311-314 行 `loss_counter.fetch_add` 执行不到 | 丢包计数永不递增 | —— |
| 332-339 行 `loss_counter >= 5` 永不成立 | 连接永不关闭、永不重建 | 连接一直挂着 |
| `latency_stats` 停在最后一次成功值 | 面板显示 `loss 0.0%` | **peer 全绿** |
| 全程无 error 分支 | 无日志 | **9 小时 0 行** |
| 数据包同样走该 sink 队列 | 数据面一起停 | **双向黑洞** |
| 通道/任务随进程重建 | 重启即恢复 | **restart 修好** |

这一条链是**目前唯一能同时解释全部六项观察**的假设。

## 4. 改动

把 295-297 行的调用整体包 5s 超时，失败走**已有的** `loss_counter.fetch_add` 路径。
不新增分支、不改数据路径、不动 KCP、不改探活阈值。

超时选 5s：内层"等 pong"是 2s，外层必须大于它；最坏 5 次 × 5s = 25s 完成判死并重建。

## 5. 已知局限

- 不解决 proxy 层那 2,042 条 CLOSE_WAIT（那是另一层，`ss -K` 已证明清掉也不恢复数据面）
- 需要灰度验证"重建 PeerConn 是否足以让数据面恢复"，而不是只让面板变红
- 若接收端停摆是全局性（所有 peer 共享同一执行体），5 个 peer 会同时判死并重建，可能有一次性重连风暴

## 6. 待完成

- [ ] 编译验证（需 >= 8 GB 构建机）
- [ ] 单测：构造一个不消费的 sink，断言 25s 内 `PeerConn` 关闭
- [ ] 灰度：人为阻塞 sink，观察是否按预期判死并恢复
