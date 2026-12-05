#!/usr/bin/env bash
# 用 docker cp 替换容器内二进制（不重建镜像）。必须在变更单里记录。
#   ./deploy.sh <二进制路径> <容器名>
set -euo pipefail
BIN="${1:?用法: deploy.sh <binary> <container>}"
CTR="${2:-EasyTier-core}"
TS="$(date +%Y%m%d-%H%M%S)"
BAK="/tmp/easytier-core.bak-$TS"

echo ">> 备份原二进制"
docker cp "$CTR:/usr/local/bin/easytier-core" "$BAK"
echo "   backup: $BAK  sha256=$(sha256sum "$BAK" | cut -d' ' -f1)"

echo ">> 校验新二进制"
sha256sum "$BIN"
docker cp "$BIN" "$CTR:/usr/local/bin/easytier-core.new"
docker exec "$CTR" chmod 755 /usr/local/bin/easytier-core.new

echo ">> 原子替换 + 让 tini 拉起"
docker exec "$CTR" sh -c 'mv /usr/local/bin/easytier-core.new /usr/local/bin/easytier-core && kill -TERM 1'
sleep 20

echo ">> 验证"
docker ps --format '{{.Names}}|{{.Status}}' | grep "$CTR"
for ip in 10.200.0.2 10.200.0.3; do printf "%s=" "$ip"; ping -c2 -W1 "$ip" >/dev/null 2>&1 && echo OK || echo FAIL; done

cat <<EOF

回滚（一条命令）：
  docker cp $BAK $CTR:/usr/local/bin/easytier-core && docker exec $CTR kill -TERM 1
EOF
