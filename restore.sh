#!/usr/bin/env bash
# restore.sh —— 从 backup.sh 生成的 .sql.gz 恢复数据库
set -euo pipefail
cd "$(dirname "$0")"

log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*"; }
die() { printf '[%s] 错误: %s\n' "$(date '+%F %T')" "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
用法: ./restore.sh <备份文件.sql.gz>
  把备份恢复进 db 容器的数据库；恢复前建议先停掉写入方
  -h, --help  显示本帮助
退出码: 0 成功 / 1 运行期失败 / 2 用法错误
EOF
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
  "")        usage >&2; exit 2 ;;
esac

file="$1"
[[ -f $file ]] || die "备份文件不存在: $file"
[[ -f .env ]] || die "缺少 .env"
set -a; . ./.env; set +a
: "${DB_NAME:=logops}" "${DB_USER:=logops}"

docker compose ps --status running --services 2>/dev/null | grep -qx db \
  || die "db 容器未运行，无法恢复"

log "开始恢复: $file -> $DB_NAME"
if [[ $file == *.gz ]]; then
  gzip -dc "$file" | docker compose exec -T db psql -U "$DB_USER" -d "$DB_NAME" \
    -v ON_ERROR_STOP=1 >/dev/null
else
  docker compose exec -T db psql -U "$DB_USER" -d "$DB_NAME" \
    -v ON_ERROR_STOP=1 < "$file" >/dev/null
fi
log "恢复完成"
