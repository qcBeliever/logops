#!/usr/bin/env bash
# deploy.sh —— 一键交付：build → up → 等健康 → 出报告 → 打印地址
set -euo pipefail
cd "$(dirname "$0")"

log()  { printf '[%s] %s\n' "$(date +%T)" "$*"; }
die()  { printf '[%s] 错误: %s\n' "$(date +%T)" "$*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }

[[ -f .env ]] || die "缺少 .env，请先执行 ./init.sh"
set -a; . ./.env; set +a
: "${WEB_PORT:=8080}"
mkdir -p out

step "1/5 构建镜像"
docker compose build --pull || die "镜像构建失败"

step "2/5 启动容器"
docker compose up -d --remove-orphans || die "容器启动失败"

step "3/5 等待 web 健康（最长 120 秒）"
cid=$(docker compose ps -q web)
st=starting
for _ in $(seq 1 60); do
  st=$(docker inspect -f '{{.State.Health.Status}}' "$cid" 2>/dev/null || echo starting)
  [[ $st == healthy ]] && break
  sleep 2
done
if [[ $st != healthy ]]; then
  docker compose logs --tail 40 web >&2
  docker compose down --remove-orphans
  die "web 在 120 秒内未就绪，已停止本次发布"
fi
log "web 状态: $st"

step "4/5 生成报告"
./analyze.sh

step "5/5 完成"
ip=$(hostname -I | awk '{print $1}')
printf '\n访问地址: http://%s:%s/report/\n' "$ip" "$WEB_PORT"
printf '健康检查: http://%s:%s/healthz\n' "$ip" "$WEB_PORT"
