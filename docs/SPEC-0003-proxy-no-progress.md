# SPEC-0003 · proxy 层零进展看门狗（候选，未实现）

> 状态：**仅为规格，未实现、未验证。** 0002 已否决（见 [VERDICT](VERDICT.md)）。

## 为什么换层

0002 打在 pingpong 层，但生产证据全在 **proxy 层**：

| 现场事实 | 说明 |
|---|---|
| 2,042 条 `CLOSE_WAIT` 到 kcp-proxy 端口 | 连接被 accept 后无人释放 |
| 双方窗口 501 / 507 | 应用层不读，接收缓冲不腾空 |
| 99% 纯 ACK、载荷 0 | 只剩零窗口探针在互发 |
| peer 面板 `loss 0.0%` | pingpong 从未失败 → 0002 那条路径没参与 |
| `tcp_proxy_connect` 标签 `protocol=KCP` | 走的是 proxy，不是裸 peer 通道 |

结论：故障路径在 `gateway/proxy/`，不在 `peers/conn/peer_conn_ping.rs`。

## 候选改动

在 `gateway/proxy/tcp_proxy_service.rs` 的 `copy_bidirectional`（约 434 / 517 行）外包一层**双向无进展看门狗**：

- 每 N 秒采样 `src` 与 `dst` 两侧的累计字节数
- 若两侧在 M 秒内**均无增长**，主动断开该连接并记一条 WARN（带 conn id / dst / 已传输字节）
- 建议 N=10s、M=60s，WARN 限频

## 与 0002 的区别

| | 0002 | 0003 |
|---|---|---|
| 层 | pingpong | proxy data path |
| 触发条件 | mpsc channel 满（**实验中从未发生**） | 双端零字节进展（**现场就是这个形态**） |
| 可观测性 | 加了 debug 才发现零触发 | 天然可测：注入不读的对端即可 |

## 仍未解决的问题

**无法在受控环境复现生产形态。** 需要的是"proxy 连接被 accept、dst 不可达但 src 仍持有"，这在容器外构造不出来。

因此 0003 与 0002 面临同样的验证困境：**除非在生产节点上开着 `RUST_LOG=debug` 捕获一次真实故障**，否则仍是源码推理。

## 前置条件（需人工决定）

1. 是否在 `10.200.0.1` 开启 `RUST_LOG=debug` 常驻（日志量显著上升，需配 logrotate 与磁盘监控）
2. 或：等下次故障复现时手动开启并抓现场
3. 拿到现场后再决定是否实现 0003
