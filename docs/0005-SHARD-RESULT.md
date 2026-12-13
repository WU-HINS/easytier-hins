# 0005 分片补丁 · 实测结果

部署 2026-12-14 00:25 · sha b7ee48313448e29f · 生产 10.200.0.1

## 队头阻塞：改善但未消除

40 并发猛打 `10.200.0.4:3002`（Symmetric NAT、47ms）时，测健康的 `.2` / `.3`：

| 版本 | .2 p50 | .3 p50 |
|---|---|---|
| 基线（无压测） | 27ms | 7ms |
| **0003+0004（无分片）** | **67ms**（5.6×） | **208ms**（26×） |
| **+0005（分片）** | **16ms**（0.6×） | **62ms**（9×） |

`.2` 完全恢复（甚至比基线更快，因采样波动）；`.3` 从 208ms 降到 62ms，**改善 3.4 倍，但仍比基线慢 9 倍**。

## 分片实际生效

@@BT@@@@BT@@
shard=0  640 次满载   → peer 3731679856 (XC-server .3)
shard=5  509 次满载   → peer 682453365  (ICI525 .2)
@@BT@@@@BT@@

两个最热的对端已落到**不同分片**，互不阻塞——这是 `.3` 从 208ms 掉到 62ms 的直接原因。

## 仍存在的第二处串行

`kcp_sys` 的 `KcpEndpoint` 是**全进程唯一**的：

@@BT@@@@BT@@rust
// kcpsys/src/endpoint.rs:860
let (output_sender, output_receiver) = tokio::sync::mpsc::channel(1024);
@@BT@@@@BT@@

所有 KCP 会话共用这一个 output channel 与一个 `handle_kcp_output` 消费任务
（`easytier/src/gateway/kcp_proxy.rs:110`）。0005 只分片了 **egress 出口**，
没有分片这个 **KCP 输出口**——所以仍有残留拖累，以及 `send output data failed` 的静默丢包。

## 稳态

压测停止后 60 秒：

@@BT@@@@BT@@
shard_full = 0
kcp_drop   = 0
peers      = 5
504 (今日) = 3        （部署前单小时就有 60 条）
@@BT@@@@BT@@

## 未解释项

`10.200.0.6` (ThinkPad-T460) 自 **2026-12-12 15:18** 起未再出现——**早于本次部署**，
与 0005 无关，是该节点自身掉线。

## 下一步（若继续）

分片 `KcpEndpoint` 的 output：按 conv 取模开 N 个 output channel + N 个
`handle_kcp_output` 任务，彻底消除 KCP 输出口的单消费者。
