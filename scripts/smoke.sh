#!/usr/bin/env bash
# 灰度验收：在灰度节点上跑，默认 24h
#   ./smoke.sh [小时数]
set -uo pipefail
HOURS="${1:-24}"
CORE=EasyTier-core
STATE=/var/lib/etwatch

fail() { echo "FAIL: $*" >&2; exit 1; }
say()  { echo "$(date '+%F %T') $*"; }

say "== 启动验收，时长 ${HOURS}h =="
[ "$(docker inspect -f '{{.State.Running}}' $CORE 2>/dev/null)" = "true" ] || fail "容器未运行"

# 基线
P0="$(docker exec $CORE sh -c 'easytier-cli peer 2>/dev/null' | grep -c '/24')"
S0="$(ss -tan 2>/dev/null | grep -c '10\.200\.0\.0:')"
say "baseline peers=$P0 bogus=$S0"

END=$(( $(date +%s) + HOURS*3600 ))
while [ "$(date +%s)" -lt "$END" ]; do
  sleep 300
  P="$(docker exec $CORE sh -c 'easytier-cli peer 2>/dev/null' | grep -c '/24')"
  S="$(ss -tan 2>/dev/null | grep -c '10\.200\.0\.0:')"
  R="$(ping -c2 -W1 10.200.0.3 >/dev/null 2>&1 && echo OK || echo FAIL)"
  say "peers=$P bogus=$S canary=$R"
  [ "$R" = "OK" ] || fail "canary 不可达"
  [ "$P" -ge "$P0" ] || fail "peer 数下降 $P0->$P"
  [ "$S" -le $(( S0 + 200 )) ] || fail "bogus socket 增长 $S0->$S"
done

say "== PASS =="
