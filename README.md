# easytier-hins

EasyTier `v2.7.2` 的**打补丁构建仓库**，以及对应的诊断工具与审核材料。

> 上游仓库：https://github.com/EasyTier/EasyTier
> 基线版本：`v2.7.2`（`2d5d1c9e`；历史 2.7.1 适配见 docs/ 与 git 历史）

## 这个仓库是什么

我们在一台中心节点上遇到 EasyTier 数据面整体停摆（详见 [docs/INCIDENT-2026-12-05.md](docs/INCIDENT-2026-12-05.md)）。
上游有同类未关闭 issue（[#2337](https://github.com/EasyTier/EasyTier/issues/2337)），但表现不同。

本仓库用来承载：

1. 基于 `v2.7.2` 的补丁与可复现构建
2. 上游 issue / 评论草稿
3. 产出物的审核清单与灰度验收脚本

## 当前状态

| 项 | 状态 |
|---|---|
| 补丁 0001（connect 超时） | ❌ **已撤销**，前提错误：`tcp_socket_connector.rs` 内部本就有 `timeout(10s)` |
| 补丁 0002（pingpong 超时） | ❌ **前提被证伪，已否决**（[docs/VERDICT.md](docs/VERDICT.md)） |
| 二进制产物 | ⬜ 无。**没有通过审核的补丁，就不出二进制** |
| 上游 issue / 评论 | 📝 草稿见 `upstream/` |


## 安装（编排挂载）

从 [Releases](https://github.com/WU-HINS/easytier-hins/releases) 下载 @@BT@@easytier-core-v2.7.1-hins-0d9c52b@@BT@@，
放到 compose 同目录，加一行挂载：

@@BT@@@@BT@@yaml
    volumes:
      - ./easytier-core-hins:/usr/local/bin/easytier-core:ro
@@BT@@@@BT@@

@@BT@@docker compose up -d easytier-core@@BT@@

校验：@@BT@@docker exec EasyTier-core easytier-core --version@@BT@@ 应显示 @@BT@@2.7.1-0d9c52b1~@@BT@@（带 @@BT@@~@@BT@@）。

回滚：删掉那行挂载，重新 @@BT@@up -d@@BT@@。

## 构建

本仓库**不承载生产二进制**。任何二进制都必须走 [docs/REVIEW-CHECKLIST.md](docs/REVIEW-CHECKLIST.md) 的七道门。

```bash
./scripts/build.sh          # 需要 >= 8 GB 内存的构建机或 CI
```

## 纪律

- 补丁必须独立成文件、逐行可审
- 二进制必须可追溯到具体 patch 与 commit
- 灰度必须 24h 通过 `scripts/smoke.sh` 才可全网
- 回滚命令必须写进变更单

## 许可

补丁与脚本沿用 EasyTier 上游许可（Apache-2.0 / MIT，以 `EasyTier` 仓库为准）。
