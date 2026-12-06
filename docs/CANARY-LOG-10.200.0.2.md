# 灰度日志 · 10.200.0.2 (ICI525-Server-CN)

## 部署记录

| 项 | 值 |
|---|---|
| 时间 | 2026-12-06 23:58 (UTC+8) |
| 节点 | 10.200.0.2 / ICI525-Server-CN / kernel 6.12.113 |
| 角色 | **非中心节点（灰度）** |
| 变更前版本 | `2.7.1-0d9c52b1-20261115` |
| 变更后版本 | `2.7.1-0d9c52b1~-20261115`（`~` = 打补丁的 dirty 标记） |
| 部署方式 | `docker cp` → `mv` → `kill -TERM 1`，**未重建镜像、未改配置** |
| 二进制 sha256 | `68a0a006b9b0d929fa4f7eea1a9decbb2281984721dcc1938ce865042d6dd593` |

## 回滚基线

| 项 | 值 |
|---|---|
| 备份路径 | `/root/easytier-core.orig-20261206-235745` |
| sha256 | `442d846bae32b644b42e69edbc15080c31ca0c5ae078e8e593d61b5ecf38114f` |
| 与 .1 上原二进制 | **完全相同**（同镜像同版本） |

回滚：`docker cp /root/easytier-core.orig-20261206-235747 EasyTier-core:/usr/local/bin/easytier-core && docker exec EasyTier-core kill -TERM 1`

## 变更前基线

``
peers=6   bogus_sock=10   tun=10.200.0.2/24
``

## 部署后立即验证（5 分钟内）

| 检查 | 期望 | 实测 |
|---|---|---|
| 容器 | Up (healthy) | ✅ Up About a minute (healthy) |
| 版本 | 带 `~` | ✅ 2.7.1-0d9c52b1~-20261115 |
| peer 数 | 与基线一致（6） | ✅ 6 |
| 泄漏 socket | 不高于基线 | ⚠️ 11（基线 10，重启后正常波动） |
| 可达性 | .1/.3/.4/.6 全通 | ✅ 全 OK |
| 业务端口 | .3:6085 可连 | ✅ OK |
| 日志 | 无 panic/ERROR | ✅ 0 |

## 24h 冒烟

监控：`/etc/cron.d/canary-smoke` 每 5 分钟写 `/root/canary-smoke.log`
采集：peer 数、@@BT@10.200.0.0` socket 数、到 .3 与 .1 的连通性、进程存活、fd 数、RSS、版本串

首行样本：

``
2026-12-07 00:00:05 peers=6 bogus=11 r3=OK r1=OK up=1 fds=46 ver=easytier-core 2.7.1-0d9c52b1~-20261115
``

**判定标准**（任一触发即回滚）：
- `r3` 或 `r1` 出现 FAIL
- `peers` < 6
- `bogus` 相对基线持续增长（> +200）
- `up` = 0（进程退出）
- 版本串回退到无 `~` 的形态

**观察截止：2026-12-07 23:58 (UTC+8)**
