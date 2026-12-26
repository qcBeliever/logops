#!/usr/bin/env bash
# backup.sh —— 数据库全量备份（pg_dump + gzip），保留 BACKUP_KEEP_DAYS 天
set -euo pipefail
cd "$(dirname "$0")"

log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*"; }
die() { printf '[%s] 错误: %s\n' "$(date '+%F %T')" "$*" >&2; exit 1; }

[[ -f .env ]] || die "缺少 .env，请先执行 ./init.sh"
set -a; . ./.env; set +a
: "${DB_NAME:=logops}" "${DB_USER:=logops}" "${BACKUP_KEEP_DAYS:=7}" "${BACKUP_DIR:=backups}"

docker compose ps --status running --services 2>/dev/null | grep -qx db \
  || die "db 容器未运行，无法备份"

mkdir -p "$BACKUP_DIR"
file="$BACKUP_DIR/$DB_NAME-$(date +%Y%m%d-%H%M%S).sql.gz"
tmp="$file.tmp"

if ! docker compose exec -T db pg_dump -U "$DB_USER" -d "$DB_NAME" --clean --if-exists </dev/null \
     | gzip > "$tmp"; then
  rm -f "$tmp"
  die "pg_dump 失败"
fi
mv "$tmp" "$file"
log "备份完成: $file ($(du -h "$file" | cut -f1))"

find "$BACKUP_DIR" -type f -name '*.sql.gz' -mtime +"$BACKUP_KEEP_DAYS" -delete
log "已清理超过 $BACKUP_KEEP_DAYS 天的旧备份"
