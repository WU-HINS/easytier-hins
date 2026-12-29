# 补丁清单

> 基线：EasyTier `v2.7.2` @ `2d5d1c9e`。2026-12-29 全部补丁已按 2.7.2 源码重新适配（0003/0004/0005/0008/0009 有上下文变化）。

| 文件 | 状态 | 说明 |
|---|---|---|
| `rejected/0001-tcp-proxy-connect-timeout.patch` | ❌ 撤销 | `connector.connect` 内部本就有 `timeout(10s)`，前提错误 |
| `rejected/0002-pingpong-send-timeout.patch` | ❌ 否决 | debug 构建实测超时零触发，前提不可复现（见 ../docs/VERDICT.md） |
| `0003-ordinary-queue-capacity.patch` | ✅ 采用（治本） | ordinary 队列 32 → 1024。依据：现场 `BufferFull` 359 条/30min、`syn nat entry expired` 61 条/30min、所有 socket `Send-Q=0`；32 条深仅吸收约 26 ms 突发 |
| `0004-close-on-sustained-bufferfull.patch` | ✅ 采用（治标） | 连续 500 次 `BufferFull` 触发 `notify_close()`，让连接重建。依据：`BufferFull` 被显式排除在关闭条件外，队列长期满时永不自愈 |
| \`0005-shard-datagram-egress.patch\` | ✅ 采用（根治队头阻塞） | egress 单任务 → 16 分片按 peer_id 取模。依据：40 并发打 .4 时 .2 p50 12→67ms、.3 p50 8→208ms |
| `0011-dispatcher-drop-counters.patch` | ✅ 采用（可观测性） | 共享虚拟 NIC dispatcher 原先只在 trace 级记录丢包（ring 满 / reserve_reply 失败 / 无 owner 等）。改为每实例累计计数 + 5s 限流 `warn!("shared virtual nic dropped packet", reason, total, ...)`，下次复现可直接判断丢包是否发生在 dispatcher 层 |

## 补丁分工

- **0003**：把瞬时拥塞吸收掉，让 `BufferFull` 变得罕见
- **0004**：万一还是持续溢出，保证连接会重建，而不是“面板全绿、数据面死九小时”

单独上 0003 可能只是把 26 ms 拉到 830 ms；两个一起上才是完整闭环。

**没有通过审核的补丁，本仓库不产出二进制。**
