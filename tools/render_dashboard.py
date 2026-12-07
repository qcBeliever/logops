#!/usr/bin/env python3
# 构建期把 summary.csv 渲染成静态看板（只用标准库，不引入第三方依赖）
import csv
import sys
from datetime import datetime


def main(src: str) -> None:
    rows = []
    with open(src, newline="", encoding="utf-8") as f:
        for k, v in csv.reader(f):
            if k != "指标":
                rows.append((k, v))

    cards = "\n".join(
        f'<div class="card"><div class="k">{k}</div><div class="v">{v}</div></div>'
        for k, v in rows
    )
    print(f"""<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8">
<title>课程网站访问周报</title>
<style>
  body{{font-family:system-ui,"Microsoft YaHei",sans-serif;margin:0;
       background:#f6f8fb;color:#22303f}}
  header{{background:#1f6fb2;color:#fff;padding:28px 40px}}
  h1{{margin:0;font-size:24px;font-weight:600}}
  main{{padding:32px 40px;display:grid;gap:16px;
       grid-template-columns:repeat(auto-fit,minmax(180px,1fr))}}
  .card{{background:#fff;border:1px solid #dbe4ee;border-radius:10px;padding:18px}}
  .k{{color:#6b7c90;font-size:14px}}
  .v{{font-size:26px;font-weight:600;margin-top:6px}}
  footer{{padding:0 40px 32px;color:#8b9aab;font-size:12px}}
</style></head>
<body>
<header><h1>课程网站访问周报</h1></header>
<main>
{cards}
</main>
<footer>快照生成于 {datetime.now():%Y-%m-%d %H:%M}；
运行期数据以 /report/summary.csv 为准。</footer>
</body></html>""")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "demo-summary.csv")
