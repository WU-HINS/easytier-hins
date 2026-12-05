# 数据面整体停摆：peer 表全绿、进程存活、**缺少任何可观测点**

v2.7.1，6 节点 UDP 直连。连续运行约 2 天后数据面整体停摆，重启即恢复。

## 现象

- `ping` / TCP 到所有 peer 全部失败
- `easytier-cli peer`：6 条 peer、loss 0%、route 全 DIRECT、tun 正常
- 进程存活：CPU 22%（配额 1 核）、fd 2,088 / 1,048,576、conntrack 5.4%
- tun 仍有 ~800 pps 双向流量

## 关键问题：现象发生时,所有现成指标都显示正常

停摆持续了至少 9 小时,这段时间里**没有任何周期性输出**,也没有任何指标进入异常区间。
稳定运行态本来就不打印日志,所以这不是"日志坏了",而是**缺少观测点**:

- pingpong 实测 loss 一直是 `0.0%` —— 它只证明控制面通路在
- `peer_conn_ping.rs` 的 `tx_increase/rx_increase` 读的是 `tunnel/filter.rs` 的 `Throughput`,
  该计数器**把 ping/pong 计入 tx**,所以"控制面在跑、数据面零字节"时它仍然显示 tx 在增长
- 全网 data tx 归零与"本来就空闲的网络"在现有计数器上完全同构,无法区分

## 取证

`conntrack -L --dport <kcp-proxy 端口>`：2,042 条连接,绝大多数 **CLOSE_WAIT**。

`tcpdump`：双向各 ~800 pps,**99% 为纯 ACK、载荷 0**,双方接收窗口停在 **501 / 507**。

`ss -K` 销毁全部 2,042 条后,15 秒内重建且仍无人读取,数据面不恢复。

## 已排除

conntrack / neighbour / fd / ACL（总计丢弃 44 包）/ MTU（1352 一致）/ cgroup 内存与 CPU 限流 / 内核丢包计数。

## 这是假设,不是结论

`copy_bidirectional` 卡在向 dst 写、因而停止读 src —— **待验证**,尚无证据。
初判的"connector.connect 无超时"已被排除:`tcp_socket_connector.rs` 内部本就有 `timeout(10s)`。

## 提议

不附带行为变更,只加观测点,让这类故障可见：

1. `peers/traffic_metrics.rs` 已有 per-peer 且 data/control 分离的计数器,加一个只读访问器
2. `peers/peer_manager.rs` 的维护任务里加一个 1Hz 冷路径检测：某 peer 曾活跃 → 连续 N 秒 data 增量为 0
   → 且 conn 存活、`loss_rate == 0` → 打一条限频 WARN
3. 整体停摆另需 1 个 ingress 计数（`instance/virtual_nic.rs` 的 `do_forward_nic_to_peers`），
   做「入口 > 0 而出向 == 0」的比对

完整取证包（ss / conntrack / pcap / 线程内核栈 / CLI 全量输出）可提供。
