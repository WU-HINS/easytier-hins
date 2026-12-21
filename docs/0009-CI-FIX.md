# 0009 构建失败的原因：单测自己读了未初始化的包头

## 结论

CI（run 50806824967）挂在 `peers::conn::peer_conn_ping::tests::pong_latency_includes_waiting_for_send_queue_capacity`，**与 0009 无关**，是上游 v2.7.1 这条用例自身的问题：

- 用例用 `ZCPacket::new_with_payload(b"queued business")` 灌满队列，这个构造函数只 `reserve` + `set_len`，**没有写 peer manager 头**（`packet/mod.rs:679-687`）；
- 头部的 `packet_type` 是 1 字节，读到的是未初始化内存。运气不好读到 `4`（`PacketType::Ping`），
- 后面的 drainer 把这条垃圾包当成探测 Ping：`ctrl_sender.send(packet); return;` → 丢弃 `stream` → 对端 ring 关闭 → `MpscTunnel` 关闭，
- 真正的 Ping 还没发出去就 `Tunnel(Shutdown)`，`probe.await.unwrap()` panic（`peer_conn_ping.rs:419`）。

复现概率约等于那 1 字节恰好为 4 的概率（约 1/256 量级），所以 12-13 那次过了，12-21 这次挂。

## 修法：patch 0010（只动测试，不动产品代码）

`easytier-core/src/peers/conn/peer_conn_ping.rs` 里给灌队列的包补上真实头：

```rust
let mut packet = ZCPacket::new_with_payload(b"queued business");
packet.fill_peer_manager_hdr(1, 2, PacketType::Data as u8);
sender.send(packet).await.unwrap();
```

已验证：在干净的 v2.7.1 克隆上依次 `git apply` 0003→0010 全部成功。

## 顺带发现（未处理，仅记录）

`ZCPacket::new_with_payload` 不初始化包头这件事，线上调用点 `gateway/vpn_portal/runtime.rs:1451,1799,1836` 也是直接 `send_msg_by_ip`，没有补头。`send_msg_by_ip` 会先读 `to_peer_id`（`peer_manager.rs:2837`），读到非零就会按那个随机 peer 发。目前没在日志里看到对应现象，先记着，不在 0009 里动。
