#!/usr/bin/env bash
# analyze.sh —— 分析 nginx access.log，产出 out/report.md 与 out/summary.csv
set -euo pipefail
cd "$(dirname "$0")"

log()  { printf '[%s] %s\n' "$(date +%T)" "$*"; }

LOG="data/logs/access.log"
TOP=10
OUT="out"

usage() {
  cat <<'EOF'
用法: ./analyze.sh [--log FILE] [--top N] [--out DIR]
  --log FILE   访问日志路径，支持 .gz（默认 data/logs/access.log）
  --top N      TOP N 的 URL 数量，正整数（默认 10）
  --out DIR    输出目录（默认 out）
  -h, --help   显示本帮助
退出码: 0 成功 / 1 日志不可用 / 2 参数错误
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --log) LOG="${2:-}"; [[ -n $LOG ]] || { usage >&2; exit 2; }; shift 2 ;;
    --top) TOP="${2:-}"; [[ -n $TOP ]] || { usage >&2; exit 2; }; shift 2 ;;
    --out) OUT="${2:-}"; [[ -n $OUT ]] || { usage >&2; exit 2; }; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; printf '未知参数: %s\n' "$1" >&2; exit 2 ;;
  esac
done

[[ $TOP =~ ^[1-9][0-9]*$ ]] || { printf -- '--top 需要正整数，收到: %s\n' "$TOP" >&2; exit 2; }
[[ -r $LOG ]] || { printf '日志不可读: %s\n' "$LOG" >&2; exit 1; }

mkdir -p "$OUT"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if [[ $LOG == *.gz ]]; then
  gzip -dc -- "$LOG" > "$WORK/log"
  SRC="$WORK/log"
else
  SRC="$LOG"
fi

total=$(awk 'END{print NR}' "$SRC")
if (( total == 0 )); then
  printf '日志为空: %s（可能是 logrotate 刚切割，请检查归档文件）\n' "$LOG" >&2
  exit 1
fi

ips=$(awk '{print $1}' "$SRC" | sort -u | wc -l)
fivexx=$(awk '$9 ~ /^5/' "$SRC" | wc -l)
rate=$(awk -v n="$fivexx" -v t="$total" 'BEGIN{printf "%.2f", t ? n * 100 / t : 0}')
peak=$(awk '{c[substr($4,14,2)]++} END{for (k in c) if (c[k] > mx) {mx = c[k]; p = k} print p}' "$SRC")

awk '{print $7}' "$SRC" | sort | uniq -c | sort -rn | head -n "$TOP" > "$WORK/top.txt"
awk '{print $9}' "$SRC" | sort | uniq -c | sort -k2,2n              > "$WORK/code.txt"
awk '$9 ~ /^5/ {c[$9]++} END{for (k in c) printf "| %s | %d |\n", k, c[k]}' "$SRC" \
  | sort                                                           > "$WORK/five.txt"
awk '{c[substr($4,14,2)]++} END{for (k in c) printf "| %s 时 | %d |\n", k, c[k]}' "$SRC" \
  | sort -k2,2n                                                    > "$WORK/hour.txt"

{
  printf '# 访问日志分析报告\n\n'
  printf -- '- 日志文件：`%s`\n' "$LOG"
  printf -- '- 生成时间：%s\n' "$(date '+%F %T')"
  printf -- '- 总行数：%s（%.1f MB）\n\n' "$total" \
         "$(awk -v b="$(wc -c < "$SRC")" 'BEGIN{print b/1048576}')"
  printf '## 一、总量指标\n\n| 指标 | 数值 |\n| --- | --- |\n'
  printf '| 总请求数 | %s |\n' "$total"
  printf '| 独立 IP 数 | %s |\n' "$ips"
  printf '| 5xx 请求数 | %s |\n' "$fivexx"
  printf '| 5xx 占比 | %s%% |\n\n' "$rate"
  printf '## 二、TOP %s URL\n\n| 次数 | URL |\n| --- | --- |\n' "$TOP"
  awk '{printf "| %s | %s |\n", $1, $2}' "$WORK/top.txt"
  printf '\n## 三、状态码分布\n\n| 状态码 | 次数 |\n| --- | --- |\n'
  awk '{printf "| %s | %s |\n", $2, $1}' "$WORK/code.txt"
  printf '\n## 四、5xx 明细\n\n| 状态码 | 次数 |\n| --- | --- |\n'
  cat "$WORK/five.txt"
  printf '\n## 五、按小时请求趋势\n\n| 小时 | 请求数 |\n| --- | --- |\n'
  cat "$WORK/hour.txt"
} > "$OUT/report.md"

{
  printf '指标,数值\n'
  printf '总请求数,%s\n'   "$total"
  printf '独立IP数,%s\n'   "$ips"
  printf '5xx请求数,%s\n'  "$fivexx"
  printf '5xx占比,%s%%\n'  "$rate"
  printf 'TOP1URL,%s\n'    "$(awk 'NR==1{print $2}' "$WORK/top.txt")"
  printf '峰值小时,%s\n'   "$peak"
} > "$OUT/summary.csv"

# 按天留一份归档副本，供 rotate.sh 做 7 天清理；report.md / summary.csv 始终是最新那份
mkdir -p "$OUT/archive"
cp "$OUT/report.md" "$OUT/archive/report-$(date +%F).md"
cp "$OUT/summary.csv" "$OUT/archive/summary-$(date +%F).csv"

log "报告已生成: $OUT/report.md, $OUT/summary.csv（$total 行，$ips 个 IP）"

# 可选：把本周汇总归档进 db；db 不在线时降级，不影响报告
if [[ -f .env ]]; then set -a; . ./.env; set +a; fi
if docker compose ps --status running --services 2>/dev/null | grep -qx db; then
  docker compose exec -T db psql -U "${DB_USER:-logops}" -d "${DB_NAME:-logops}" \
    -v ON_ERROR_STOP=1 \
    -c "CREATE TABLE IF NOT EXISTS weekly_summary (
          week text PRIMARY KEY, total bigint, ips bigint,
          fivexx bigint, peak_hour text);" \
    -c "INSERT INTO weekly_summary VALUES ('$(date +%G-W%V)', $total, $ips, $fivexx, '$peak')
        ON CONFLICT (week) DO UPDATE SET total = excluded.total, ips = excluded.ips,
          fivexx = excluded.fivexx, peak_hour = excluded.peak_hour;" </dev/null >/dev/null \
    || printf '归档失败（不影响报告生成）\n' >&2
fi
