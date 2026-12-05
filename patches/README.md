# 补丁清单

| 文件 | 状态 | 说明 |
|---|---|---|
| `0001-tcp-proxy-connect-timeout.patch` | ❌ **已撤销** | 给 `tcp_proxy_service.rs:421` 的 `connector.connect` 加外层 10s 超时。**前提错误**：`tcp_socket_connector.rs` 内部本就有 `timeout(10s)`；外层会与内层撞车，并砍掉 KCP/QUIC 5 路 hedge 最坏 ~10.8s 的合法窗口。保留仅为记录。 |
| `0002-pingpong-send-timeout.patch` | 🔍 **待编译验证** | 给 `pingpong()` 的 `do_pingpong_once` 整链加 5s 超时。前提已验证（见 [../docs/VERIFICATION-0002.md](../docs/VERIFICATION-0002.md)）：`sink.send` 走容量 32 的有界 channel，满则永久阻塞，导致 loss_counter 永不递增、连接永不关闭、面板停在 `0.0%`。 |

**没有通过审核的补丁，本仓库不产出二进制。**
