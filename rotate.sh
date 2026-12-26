#!/usr/bin/env bash
# rotate.sh —— 按天轮转 access.log，并清理超过 REPORT_KEEP_DAYS 天的归档与报表副本
set -euo pipefail
cd "$(dirname "$0")"

[[ -f .env ]] && { set -a; . ./.env; set +a; }
: "${REPORT_KEEP_DAYS:=7}"

LOG="data/logs/access.log"
ARCH="data/archive"
mkdir -p "$ARCH" out/archive

if [[ -s $LOG ]]; then
  day=$(date -d 'yesterday' +%F 2>/dev/null || date +%F)
  gzip -c "$LOG" > "$ARCH/access-$day.log.gz"
  : > "$LOG"
  printf '[%s] 已轮转 %s -> %s/access-%s.log.gz\n' "$(date '+%F %T')" "$LOG" "$ARCH" "$day"
else
  printf '[%s] %s 为空，跳过轮转\n' "$(date '+%F %T')" "$LOG"
fi

# -mtime +N：修改时间早于 N 天前
find "$ARCH" -type f -name 'access-*.log.gz' -mtime +"$REPORT_KEEP_DAYS" -delete
find out/archive -type f \( -name 'report-*.md' -o -name 'summary-*.csv' \) \
  -mtime +"$REPORT_KEEP_DAYS" -delete
printf '[%s] 清理完成（保留 %s 天）\n' "$(date '+%F %T')" "$REPORT_KEEP_DAYS"
