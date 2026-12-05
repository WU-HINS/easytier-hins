# 补丁清单

| 文件 | 状态 | 说明 |
|---|---|---|
| `0001-tcp-proxy-connect-timeout.patch` | ❌ **已撤销** | 给 `tcp_proxy_service.rs:421` 的 `connector.connect` 加外层 10s 超时。**前提错误**：`tcp_socket_connector.rs` 内部本就有 `timeout(10s)`；外层会与内层撞车，并砍掉 KCP/QUIC 5 路 hedge 最坏 ~10.8s 的合法窗口。保留仅为记录。 |
| `0002-diagnostic-no-progress.patch` | 📝 待实现 | 见 [../docs/SPEC-0002-diagnostic.md](../docs/SPEC-0002-diagnostic.md) |

**没有通过审核的补丁，本仓库不产出二进制。**
