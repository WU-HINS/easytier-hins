# 生产部署记录 · 10.200.0.1

## 变更

| 项 | 值 |
|---|---|
| 时间 | 2026-12-09 22:54 (UTC+8) |
| 节点 | 10.200.0.1 / IXE312-HINS-Server（**中心节点**） |
| 补丁 | 0003（队列 32→1024）+ 0004（持续溢出重建） |
| 产物 sha256 | @@BT@@0622c0639adfcd19a774a88bff7b2cc570d0921143fa47c9ebec2323f0a1baa6@@BT@@ |
| 部署方式 | **编排挂载**，非 docker cp |
| 变更前版本 | 2.7.1-0d9c52b1-20261115 |

## 编排改动

二进制放在编排同目录 @@BT@@/data/dockerdata/easytier/easytier-core-hins@@BT@@，compose 增加一行：

@@BT@@@@BT@@yaml
    volumes:
      - /etc/machine-id:/etc/machine-id:ro
      - ./data/config:/config
      - ./easytier-core-hins:/usr/local/bin/easytier-core:ro    # 新增
@@BT@@@@BT@@

挂载遮蔽镜像内同名文件，**watchtower 每日重建容器也不会丢**，无需再 docker cp。

## 部署后验证

| 检查 | 结果 |
|---|---|
| 容器 | Up (healthy) |
| 版本 | @@BT@@2.7.1-0d9c52b1~-20261115@@BT@@（带 @@BT@@~@@BT@@） |
| 容器内 sha256 | @@BT@@0622c063…baa6@@BT@@，与产物一致 |
| 挂载 | @@BT@@./easytier-core-hins -> /usr/local/bin/easytier-core@@BT@@ |
| peers | 6 |
| 10.200.0.0 半开 socket | 启动瞬间 75 → **90 秒后 10** |
| TCP .2/.3/.4/.6:22 | 全 OK |
| TCP .2:8080（proxy 目标） | OK |
| 近 90 秒 ERROR | **0** |
| fd | 49 |

启动瞬间的 13 条 ERROR 是重连风暴（hole punching aborted / peer_center report），属预期，已归零。

## 回滚

编辑 compose，删掉或注释下面这行，然后 @@BT@@docker compose up -d easytier-core@@BT@@：

@@BT@@@@BT@@yaml
      - ./easytier-core-hins:/usr/local/bin/easytier-core:ro
@@BT@@@@BT@@

即回到镜像自带二进制（@@BT@@2.7.1-0d9c52b1-20261115@@BT@@），无需拷贝文件。

## 待观察

- 探针 @@BT@@/etc/cron.d/etprobe@@BT@@ 每分钟采样
- debug 日志（scoped，100m×5）保留，观察是否出现 @@BT@@ordinary queue overflow persisted@@BT@@
- 重点指标：@@BT@@ss -tan | grep -c "10.200.0.0:"@@BT@@ 的斜率、@@BT@@easytier-cli peer@@BT@@ 的 loss 列、ERROR 率

---

## 同步到 10.200.0.2（2026-12-09 23:00 UTC+8）

| 项 | 值 |
|---|---|
| 节点 | 10.200.0.2 / ICI525-Server-CN |
| 编排目录 | `/opt/1panel/docker/compose/easytier/`（1Panel 管理） |
| 二进制 | 同目录 `easytier-core-hins`，sha `0622c063…baa6`（与 .1 同一份产物） |
| 挂载 | `./easytier-core-hins:/usr/local/bin/easytier-core:ro` |
| 部署后版本 | `2.7.1-0d9c52b1~-20261115` |
| peers | 6，10.200.0.0 半开 socket = 20 |
| TCP .1/.3/.4 | 全 OK |
| 近 2 分钟 ERROR | 0 |

回滚方式与 .1 相同：删掉 compose 里那行挂载 → `docker compose up -d easytier-core`。

> 注：`RUST_LOG` 只在 .1 上开（printf 层故障发生在中心节点）；.2 保持默认级别，避免日志噪音。
