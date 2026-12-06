# 构建记录

## 产物 A · run 47649858100

| 项 | 值 |
|---|---|
| workflow run | [47649858100](https://github.com/WU-HINS/easytier-hins/actions/runs/47649858100) |
| 基线 | EasyTier `v2.7.1` @ `0d9c52b` |
| 补丁 | `0002-pingpong-send-timeout.patch` |
| 工具链 | `rustc 1.100.1 (20ddd0171 2026-11-25)` |
| 目标 | `x86_64-unknown-linux-musl` |
| 文件 | `easytier-core-v2.7.1-hins-0d9c52b` |
| 大小 | 26,518,448 bytes |
| 类型 | `ELF 64-bit LSB pie executable, static-pie linked, stripped` |
| sha256 | `68a0a006b9b0d929fa4f7eea1a9decbb2281984721dcc1938ce865042d6dd593` |

### 已执行的验证

| 验证 | 方法 | 结果 |
|---|---|---|
| 可执行 | `--version` | `easytier-core 2.7.1-0d9c52b1~-20261115` |
| CLI 可用 | `--help` | 正常输出全部参数 |
| **补丁在二进制里** | `strings \| grep "pingpong send/recv timed out"` | 命中 1 次 —— 不是源码里，是产物里 |
| 静态链接 | `file` | `static-pie linked`，无 interpreter |
| 无调试残留 | `readelf -S` | `.debug*` 0 个、`.symtab` 0 个 |

### 回滚基线（生产机 10.200.0.1）

| 项 | 值 |
|---|---|
| 备份路径 | `/root/easytier-core.orig-20261206-204735` |
| sha256 | `442d846bae32b644b42e69edbc15080c31ca0c5ae078e8e593d61b5ecf38114f` |
| 与容器内文件 | **逐字节一致**（已比对） |
| 类型 | `statically linked`，7,479,144 bytes |

## 已知偏差（未解释，不阻塞但需记录）

| 项 | 上游镜像 | 本产物 |
|---|---|---|
| 大小 | 7,479,144 | 26,518,448（3.5×） |
| 链接形态 | statically linked | static-pie linked |

已排除：调试段、符号表（均为 0）。两者都走仓库 `[profile.release]`（`lto=true, codegen-units=1, opt-level=3, strip=true`）。
**推测**上游发布物用了 `[profile.mini]`（`opt-level="z"`），未证实。

影响：功能不受影响；但"与上游行为一致"的论断强度下降，需由 24h 冒烟兜底。
