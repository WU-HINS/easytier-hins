# SPEC-0002 · 零进展检测器（只加观测，不改行为）

## 目的

让"数据面静默停摆"变得可见。当前所有现成指标在该故障下都显示正常，导致 9 小时内零输出。

## 落点（已由源码审查确认）

| 位置 | 改动 |
|---|---|
| `peers/traffic_metrics.rs` · `TrafficMetricRecorder` | 新增只读访问器 `peer_data_bytes(peer_id) -> Option<(u64,u64)>`，读既有 `per_peer: DashMap<PeerId, CachedPeerTrafficCounters>`，取 `CounterHandle::get()`（纯读、无锁、无分配） |
| `peers/peer_manager.rs:2328` · `PeerMaintenanceTasks::spawn_into` | 增加第 7 个 routine，写法沿用 `spawn_traffic_metrics_gc_routine`（2408 行） |
| `instance/virtual_nic.rs:1208` · `do_forward_nic_to_peers` | 入口加 1 次 relaxed add（~2 行），用于"入口 > 0 而出向 == 0"的比对 |

改动量估计 **+30~40 行**，热路径新增 1 条 relaxed 计数指令。

## 判定规则（不是简单阈值）

**禁止**使用"peer tx 增量为 0"作为判据 —— 该条件在每个空闲 peer 上恒成立，20 节点 mesh 每轮约 19 条误报。

必须使用状态跃迁：

1. 该 peer 在最近 `M` 分钟内出现过 data 方向增量 → 标记 `Active`
2. 之后连续 `N` 秒 data 增量恒为 0
3. 且 conn 存活、`loss_rate == 0`（pingpong 正常，说明控制面没坏）
4. 触发 `WARN`，附带 peer_id / 路由 / 连接数 / 最后一次收发时间
5. `remove_peer` 清缓存时重置基线（否则计数器被清会被误读成"突然静默"）

建议 `M = 5min`，`N = 60s`，WARN 限频 5 分钟一次。

## 已知限制（必须写进 PR 描述）

1. **抓不到本次事故的全部形态**：整体停摆时全网 data tx 也归零，与"空闲网络"在现有计数器上同构。需要上面的 ingress 计数才能区分。
2. 若 tun 读取线程本身卡死，连 ingress 计数也不动 —— 这一层仍然盲。
3. `peer_conn_ping.rs` 的 `tx_increase/rx_increase` **不可复用**：它读 `tunnel/filter.rs:278` 的 `Throughput`，把 ping/pong 计入 tx，正是"控制面在跑、数据面零字节"看起来仍正常的原因。
4. `CounterHandle` 底层是非原子 `UnsafeCell<u64>`（`foundation/stats.rs:515`），跨线程读有理论撕裂风险；与现有 prometheus 导出同风险，非本次引入。

## 验收

- 单测：构造"活跃 → 静默"序列，断言 WARN 恰好触发一次；构造"一直空闲"，断言零 WARN
- 演示：人为 `iptables -A OUTPUT -p udp --dport <peer> -j DROP` 后，应在一个 N 周期内看到 WARN
