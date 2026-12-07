#!/usr/bin/env bash
# samples/generate_log.sh —— 生成合成访问日志（可精确复现报告表 6-1 的数据）
#
# 用法: ./samples/generate_log.sh 100000 > data/logs/access.log
#
# 设计说明：
#   1) 用 (i * 质数) % 行数 做一次置换，保证每个区间的条数固定 —— 这样 10 万行日志的
#      总请求、各状态码条数、各 URL 条数、各小时条数都是确定的，演示时可以逐项与手工核对；
#      又因为步长与行数互质，序列看起来是打散的，不会出现"前 9 万行全是 200"这种假象。
#   2) IP 从 1842 个地址的池子里随机取，10 万次抽样必然覆盖全部地址。
#   3) 带 referer 与完整 User-Agent，单行约 230 字节，10 万行约 23 MB，与真实 nginx 日志同量级。
set -euo pipefail

LINES="${1:-100000}"

awk -v n="$LINES" 'BEGIN{
  srand(20261116);

  # 状态码累计上限：91204 / 3105 / 1022 / 3410 / 780 / 379 / 100，合计 100000
  split("200 304 301 404 500 502 503", scv, " ")
  split("91204 94309 95331 98741 99521 99900 100000", scx, " ")
  for (k = 1; k <= 7; k++) sc[k] = scx[k]

  # URL 累计上限：前 10 个即 TOP10；77193 之后的 22807 条归入 40 个长尾路径
  split("/ /course/2026/ /static/css/main.css /static/js/app.js /course/2026/slides.pdf /login /api/v1/notices /static/img/logo.png /course/2026/lab02 /favicon.ico", uv, " ")
  split("18402 31147 40465 48669 55586 61028 65908 70123 74091 77193 100000", ucx, " ")
  for (k = 1; k <= 11; k++) uc[k] = ucx[k]

  # 按小时条数：10 点最高 11204，合计 100000
  split("900 700 500 400 400 600 1400 3200 5600 8800 11204 9200 4900 5400 7200 7600 6900 4900 4200 3800 4300 3600 2600 1696", hcv, " ")
  hc[0] = 0
  for (k = 1; k <= 24; k++) hc[k] = hc[k-1] + hcv[k]

  ua[1] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
  ua[2] = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.1 Safari/605.1.15"
  ua[3] = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148"

  for (i = 0; i < n; i++) {
    # 三个互质的置换，分别决定状态码、URL、小时
    si = (i * 7919)   % n
    ui = (i * 104729) % n
    hi = (i * 3181)   % n

    code = ""
    for (k = 1; k <= 7;  k++) if (si < sc[k]) { code = scv[k]; break }
    url = ""
    for (k = 1; k <= 10; k++) if (ui < uc[k]) { url  = uv[k];  break }
    if (url == "") url = "/topic/" (1 + (ui % 40))       # 长尾
    hour = 0
    for (k = 1; k <= 24; k++) if (hi < hc[k]) { hour = k - 1; break }

    day = 16 + int(i * 7 / n)                            # 11/16 — 11/22
    min = int(rand() * 60)
    sec = int(rand() * 60)

    # 1842 个 IP 的池子（映射是单射，抽样 10 万次必然覆盖全部）
    k2  = int(rand() * 1842)
    ip  = sprintf("10.%d.%d.%d", 10 + int(k2 / 1000), int(k2 / 50) % 20, k2 % 50)

    ref = (ui < uc[10]) ? "https://course.example.edu" : "-"

    printf "%s - - [%02d/Nov/2026:%02d:%02d:%02d +0800] \"GET %s HTTP/1.1\" %s %d \"%s\" \"%s\"\n",
           ip, day, hour, min, sec, url, code, 200 + int(rand() * 8000), ref, ua[1 + int(rand() * 3)]
  }
}'
