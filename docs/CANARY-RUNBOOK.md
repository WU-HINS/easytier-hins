# 灰度发布手册（第 6 道门）

**前置条件：** 门 1–5、7 全绿；产物 sha256 已登记在 [BUILD-RECORD.md](BUILD-RECORD.md)。

## 0. 选机

优先级：**非中心节点** > 中心节点。
本网内建议 `.3 XC-server`（2.7.1，直连路径最短），最不建议 `.1`（生产中心，故障堆栈就在它身上）。

## 1. 部署前取证（灰度机执行）

```bash
TS=$(date +%Y%m%d-%H%M%S)
docker cp EasyTier-core:/usr/local/bin/easytier-core /root/easytier-core.orig-$TS
sha256sum /root/easytier-core.orig-$TS      # 记下来，回滚时校验
docker exec EasyTier-core /usr/local/bin/easytier-core --version

# 基线快照
ss -tan | grep -c '10\.200\.0\.0:'          # 期望 0 或个位数
etprobe.py once                              # 若该机已装探针
```

## 2. 部署

```bash
sha256sum easytier-core-v2.7.1-hins-0d9c52b     # 必须等于 BUILD-RECORD 里的值
docker cp easytier-core-v2.7.1-hins-0d9c52b EasyTier-core:/usr/local/bin/easytier-core.new
docker exec EasyTier-core chmod 755 /usr/local/bin/easytier-core.new
docker exec EasyTier-core sh -c 'mv /usr/local/bin/easytier-core.new /usr/local/bin/easytier-core && kill -TERM 1'
sleep 20
```

## 3. 立即验证（5 分钟内，任何一项不过就回滚）

| 检查 | 命令 | 期望 |
|---|---|---|
| 进程拉起 | `docker ps \| grep EasyTier-core` | Up |
| 版本 | `docker exec EasyTier-core easytier-core --version` | `2.7.1-0d9c52b1` |
| peer 数 | `easytier-cli peer \| grep -c '/24'` | 与部署前一致 |
| 路由 | `easytier-cli route` 抽样 | 全 `DIRECT`，无异常中转 |
| 业务可达 | 对 2 个对端 `ping` + `TCP` | 全通 |
| 泄漏 | `ss -tan \| grep -c '10\.200\.0\.0:'` | 不高于基线 |
| 日志 | `docker logs --since 5m EasyTier-core` | 无 panic / 无 error |

## 4. 24 小时冒烟

```bash
./scripts/smoke.sh 24
```

每 5 分钟采样一次，任一项失败即中止：

- canary 不可达
- peer 数低于基线
- `10.200.0.0` socket 数超过基线 +200
- 进程重启

## 5. 回滚（一条命令）

```bash
BAK=/root/easytier-core.orig-<时间戳>
sha256sum $BAK     # 先核对
docker cp $BAK EasyTier-core:/usr/local/bin/easytier-core
docker exec EasyTier-core kill -TERM 1
```

回滚后重复第 3 节的表格，确认回到部署前状态。

## 6. 全量推进条件

24h 冒烟全绿 **且** 灰度机期间无数据面异常，才推进第二台；第二台再观察 24h 才推中心节点。

不要一次全推。
