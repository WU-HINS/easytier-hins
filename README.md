# easytier-hins

EasyTier `v2.7.1` 的**打补丁构建仓库**，以及对应的诊断工具与审核材料。

> 上游仓库：https://github.com/EasyTier/EasyTier
> 基线版本：`v2.7.1`（当前最新 tag）

## 这个仓库是什么

我们在一台中心节点上遇到 EasyTier 数据面整体停摆（详见 [docs/INCIDENT-2026-12-05.md](docs/INCIDENT-2026-12-05.md)）。
上游有同类未关闭 issue（[#2337](https://github.com/EasyTier/EasyTier/issues/2337)），但表现不同。

本仓库用来承载：

1. 基于 `v2.7.1` 的补丁与可复现构建
2. 上游 issue / 评论草稿
3. 产出物的审核清单与灰度验收脚本

## 当前状态

| 项 | 状态 |
|---|---|
| 补丁 0001（connect 超时） | ❌ **已撤销**，前提错误：`tcp_socket_connector.rs` 内部本就有 `timeout(10s)` |
| 补丁 0002（零进展检测器） | 📝 规格已定，待实现与编译验证（[docs/SPEC-0002-diagnostic.md](docs/SPEC-0002-diagnostic.md)） |
| 二进制产物 | ⬜ 无。**没有通过审核的补丁，就不出二进制** |
| 上游 issue / 评论 | 📝 草稿见 `upstream/` |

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
