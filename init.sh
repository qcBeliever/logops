#!/usr/bin/env bash
# init.sh —— 初始化 logops 运行环境（幂等，可重复执行）
set -euo pipefail
cd "$(dirname "$0")"

log()  { printf '[%s] %s\n'   "$(date +%T)" "$*"; }
die()  { printf '[%s] 错误: %s\n' "$(date +%T)" "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "缺少依赖: $1"; }

usage() {
  cat <<'EOF'
用法: ./init.sh [--force]
  初始化运行环境：检查依赖、创建 data/logs|out|conf、生成 .env
  --force     重新生成 .env（旧文件备份为 .env.bak.时间戳）
  -h, --help  显示本帮助
退出码: 0 成功 / 1 运行期失败 / 2 用法错误
EOF
}

FORCE=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --force)   FORCE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *)         usage >&2; exit 2 ;;
  esac
done

for c in bash awk sed grep docker; do need "$c"; done
docker compose version >/dev/null 2>&1 \
  || die "缺少 docker compose v2 插件（docker compose version 执行失败）"

mkdir -p data/logs out conf
log "目录就绪: data/logs out conf"

# 首次初始化生成 10 万行样例日志，让 clone → init → deploy 三条命令直接跑通
if [[ ! -s data/logs/access.log ]]; then
  if [[ -f samples/generate_log.sh ]]; then
    bash samples/generate_log.sh 100000 > data/logs/access.log
    log "已生成 10 万行样例日志: data/logs/access.log"
  else
    log "缺少 samples/generate_log.sh，跳过样例日志生成"
  fi
fi

rand_pw() {
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex 16
  else
    od -An -N16 -tx1 /dev/urandom | tr -d ' \n'
  fi
}

if [[ -f .env && $FORCE -eq 0 ]]; then
  log ".env 已存在，跳过（如需重建请执行 ./init.sh --force）"
else
  [[ -f .env.example ]] || die "缺少 .env.example"
  if [[ -f .env ]]; then
    cp .env ".env.bak.$(date +%Y%m%d%H%M%S)"
    log "旧 .env 已备份"
  fi
  # 分隔符用 | ：随机密码中可能出现 /
  sed "s|^DB_PASSWORD=.*|DB_PASSWORD=$(rand_pw)|" .env.example > .env
  chmod 600 .env
  log ".env 已生成（权限 600，密码随机）"
fi

log "初始化完成，下一步: ./deploy.sh"
