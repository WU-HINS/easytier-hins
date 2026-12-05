关联 #2337,是同一类故障的**另一种表现形式**。

## 与已报告案例的差异

| | #2337 首个案例 / @Anton-beep | 本例 |
|---|---|---|
| 版本 | 2.4.5 / 2.6.4 | **2.7.1** |
| `latency_first` | `true`（关闭后症状消失） | **未配置，默认 false** ← 所以不是这个触发点 |
| `nofile` 软限 | 1024 → 撞 EMFILE | **1,048,576 → 永远撞不到 EMFILE** |
| 表现 | `accept` 失败、`easytier-cli peer` 挂死 | **数据面整体黑洞,EasyTier 自身完全静默** |

关键点:**fd 上限调到 1M 之后,这个泄漏不再以 EMFILE 暴露,而是把数据面拖死。** 这对判断影响面很重要。

## 环境

- 6 节点 UDP 直连,本机是中心节点
- `enable_kcp_proxy = true`,`proxy_cidrs = ['10.200.1.0/24']` ← 正是你在 #2337 里追问的两个开关
- `latency_first` 未配置;`enable_quic_proxy` 关闭;`multi_thread = true`;`use_smoltcp` 关闭
- 运行约 2 天后出现,重启即恢复

## 现象与取证

- 所有 peer 的 `ping` / TCP 全部失败
- `easytier-cli peer`:6 条 peer、loss `0.0%`、route 全 `DIRECT`
- 进程存活:CPU 22%(配额 1 核)、fd **2,088**、conntrack 5.4%
- **该网络 9 小时 0 行日志**
- tun 仍有 ~800 pps 双向流量

`conntrack -L --dport <kcp-proxy 端口>`:**2,042 条**,绝大多数 `CLOSE_WAIT`,四元组 `src=<对端> → dst=<本机>`。

`tcpdump`:双向各 ~800 pps,**99% 为纯 ACK、载荷 0**,双方接收窗口停在 **501 / 507**。

`ss -K dst <对端>`:2,042 条全部销毁,**15 秒内重建且仍无人读取**,数据面不恢复。

## 一个可能的额外线索

`easytier-cli stats` 里 `tcp_proxy_connect` 的标签是 `protocol=KCP`,说明这条代理路径走的是 KCP 而非 TCP。
如果 duplicate tunnel 只在 KCP 代理路径上累积,可能和 TCP-only 的案例不是同一处代码。

完整取证包(ss / conntrack / pcap / 每个线程的内核栈 / CLI 全量输出)可提供。
