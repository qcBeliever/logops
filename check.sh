#!/usr/bin/env bash
# check.sh —— 四项巡检，越界写 out/alert.log 并 exit 1（供 cron 每 5 分钟调用）
set -euo pipefail
cd "$(dirname "$0")"

[[ -f .env ]] && { set -a; . ./.env; set +a; }
: "${DISK_THRESHOLD:=80}" "${MEM_THRESHOLD:=90}" "${WEB_PORT:=8080}"
ALERT="out/alert.log"
mkdir -p out
rc=0

log()   { printf '[%s] %s\n' "$(date '+%F %T')" "$*"; }
alert() {
  printf '[%s] %-6s %s\n' "$(date '+%F %T')" "$1" "$2" | tee -a "$ALERT" >&2
  rc=1
}

use=$(LC_ALL=C df -P / | awk 'NR==2 {gsub(/%/,"",$5); print $5}')
(( use > DISK_THRESHOLD )) && alert DISK "根分区已用 ${use}%（阈值 ${DISK_THRESHOLD}%）"

# 内存读 /proc/meminfo：free 的表头会随语言环境翻译（中文下是“内存：”），匹配 ^Mem: 会失配
mem=$(awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END{printf "%d", (t-a)*100/t}' /proc/meminfo)
(( mem > MEM_THRESHOLD )) && alert MEM "内存已用 ${mem}%（阈值 ${MEM_THRESHOLD}%）"

if ! docker compose ps --status running --services 2>/dev/null | grep -qx web; then
  alert DOCKER "web 容器未处于 running 状态"
fi

if ! LC_ALL=C ss -lnt 2>/dev/null | awk '{print $4}' | grep -q ":${WEB_PORT}$"; then
  alert PORT "宿主端口 ${WEB_PORT} 未监听"
fi

if (( rc == 0 )); then
  log "巡检通过：磁盘 ${use}%、内存 ${mem}%、web running、端口 ${WEB_PORT} 在听"
fi
exit $rc
