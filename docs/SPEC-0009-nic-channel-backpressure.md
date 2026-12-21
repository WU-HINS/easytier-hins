# SPEC-0009 · nic_channel 背压：定位与补丁

## 结论（先说答案）

劣化不在隧道里，在 **core 把包交给宿主 TUN 的 128 槽环 `host_packet_channel()`**。
两个生产者共用这个环：

- `NicPacketProcessor`（peer_manager.rs:474）用 `try_send`，满了**静默丢弃**（日志在 `trace` 级，线上看不见）—— 入站的 ping reply / 数据包在这里消失，peer 表仍绿；
- `TcpProxyServiceFilter::handle_peer_packet`（tcp_proxy_service.rs:481）用的是 `send().await` —— 它在唯一的 peer 包路由任务 `PeerPacketRouter::run()`（peer_manager.rs:3060）里**串行 await**，环满时整条 peer 管线停摆。

这正好对应 12-21 窗口里的两件事同时发生：

1. canary ping 全丢（入站 reply 被 `try_send` 丢掉），而 `easytier-cli peer` 表全绿（心跳走 peer_conn 自己的队列）；
2. `tcp connection accepted for proxy` 掉到 ~60% 且从 `syn received` 到 accept 的 p90 8.2s、max 33s，30s 后冒出 `syn nat entry expired`（450 条）。

## 证据（2026-12-21，10.200.0.1）

| 观测 | 数值 |
|---|---|
| 劣化分钟 / 正常分钟 | 85 / 1112（按分钟 canary_ok!=3） |
| 窗口内 `tcp syn received` | 10~30/min，未中断 |
| 窗口内 `tcp connection accepted for proxy` | 9.0/min（正常 15.1/min） |
| SYN → accept 延迟 | p90 8.2s，max 33s |
| accepted → established | p90 0.05s（正常） |
| `syn nat entry expired` | 450 条，全部落在窗口内（06:32–06:34 / 07:32–07:35 / 08:08–08:28 UTC） |
| ERROR 行（14h，docker logs） | 0（`dropping packet because nic channel cannot accept it` 是 trace，看不见） |
| tun rx/tx 包量 | 窗口内比正常高 1.9x（小包变多），字节 -16% |
| tun tx_dropped | 窗口内 +0 |
| 重启后 | 17:45 +357、18:14 +504、18:52 +501（≈ qlen 500），说明 TUN tx 队列确实会打满 |

## 补丁 0009 · 两处，共 4 行有效改动

1. `easytier-core/src/host/packet.rs`：`mpsc::channel(128)` → `4096`。900 pkt/s 下 128 槽只有 0.14s 余量。
2. `easytier-core/src/gateway/proxy/tcp_proxy_service.rs`：`get_nic_channel().send(...).await` → `try_send(...)`，失败打 `warn`（把静默阻塞换成可见丢弃；对端会重传 SYN）。

### 构建

```bash
cd easytier-hins && ./scripts/build.sh
# -> dist/easytier-core-v2.7.1-hins-<base>
```

### 部署（单节点，可回滚）

```bash
./scripts/deploy.sh dist/easytier-core-v2.7.1-hins-<base> EasyTier-core
# 回滚：docker cp /tmp/easytier-core.bak-<ts> EasyTier-core:/usr/local/bin/easytier-core && docker exec EasyTier-core kill -TERM 1
```

### 确认回归的判据

- 劣化分钟不再出现 `syn nat entry expired`；
- 若仍丢包，日志里应出现 `nic channel full, dropping rewritten packet instead of blocking`（说明环仍被打满，说明下游宿主 TUN 写者更慢，下一步查 shared dispatcher）；
- `power off` 时 `tun tx_dropped` 不再在 500 附近跳（qlen 500 被打满说明 host→ET 方向也满）。

## 未证与风险

- 置信度 MEDIUM：缺口在 nic_channel 是从严格串行 + 双生产者共用同一环 + 无 ERROR 推出来的，**没有**抓到环满那一刻的现场计数（trace 级别）。补丁 0009 同时补上了这个可见性。
- 补丁不改变语义：TCP 重传由对端负责，丢一个重写的 SYN 相当于少一次试探。
