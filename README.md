# logops —— 一键交付的日志分析服务

用 Shell 与 Docker 把课程网站的 nginx 访问日志变成周报：一条命令起服务，一个页面看报表，cron 负责巡检、轮转和备份。只依赖 bash 与 Docker，不调用任何在线服务。

## 三条命令

```bash
git clone https://github.com/qcBeliever/logops.git logops && cd logops
./init.sh        # 建目录、查依赖、生成 .env；首次生成 10 万行样例日志（幂等）
./deploy.sh      # build → up → 等健康 → 生成报告 → 打印访问地址
```

打开 `http://<本机IP>:8080/report/` 可以看到 `report.md` 与 `summary.csv`，首页 `/` 是构建期生成的静态看板。

补充说明：

- `init.sh` 首次会在 `data/logs/access.log` 生成 10 万行样例日志（约 21 MB），已有日志则跳过。要重新生成可执行
  `bash samples/generate_log.sh 100000 > data/logs/access.log`。
- 如果仓库不是用 `git clone` 拿到的（例如压缩包解压、从 Windows 拷到 Linux），先补执行权限：`chmod +x *.sh samples/*.sh`。
- 需要定时巡检、出报表、轮转和备份时安装 cron：先把 `conf/logops.cron` 里的 `LOG_DIR` 改成仓库实际路径，再执行 `crontab conf/logops.cron`。

## 环境要求

- Ubuntu 22.04（或任意带 bash 的 Linux）
- Docker Engine 24+，Docker Compose v2.20+（`docker compose version` 可用）
- 仅使用 bash 与 docker，不依赖在线服务

## 目录结构

```
logops/
├── init.sh                  # 初始化：目录、依赖检查、生成 .env、首次生成样例日志
├── analyze.sh               # 日志分析：--log/--top/--out，出 report.md 与 summary.csv
├── check.sh                 # 巡检：磁盘/内存/容器/端口，异常写 alert.log 并 exit 1
├── deploy.sh                # 一键交付：build → up → 等健康 → analyze → 打印地址
├── rotate.sh                # 按天轮转 access.log，清理 7 天前的归档与报表副本
├── backup.sh                # 数据库全量备份（pg_dump + gzip），保留 7 天
├── restore.sh               # 从备份文件恢复数据库
├── Dockerfile               # web 镜像（多阶段、非 root、含 healthcheck）
├── compose.yml              # web + db + 卷 + 网络 + 健康检查
├── Makefile                 # make init/deploy/check/report/logs 等
├── .env.example             # 环境变量模板（密码由 init.sh 随机生成）
├── conf/nginx.conf          # 监听 8080、/healthz、/report/ 只读目录
├── conf/logops.cron         # crontab 模板（全部绝对路径）
├── tools/render_dashboard.py# 构建期渲染静态看板
├── samples/demo-summary.csv # 看板用的示例数据
├── samples/generate_log.sh  # 合成 10 万行访问日志
├── data/logs/               # nginx 写的 access.log（不入库）
├── out/                     # report.md / summary.csv / alert.log（不入库）
└── README.md
```

## 逐项验收命令（14 项，按执行顺序）

以下命令都在仓库根目录执行。验收单编号为 1—14，但 7—11 依赖服务已经启动，实际按
**1 → 2 → 3 → 4 → 5 → 6 → 12 → 7 → 8 → 9 → 10 → 11 → 13 → 14** 的顺序做：
前六项准备并核对报表，第 12 项把服务拉起来，接着检查镜像、运行用户、健康、持久化和告警，最后两项现场讲解与问答。

### 1. 仓库可 clone

```bash
git clone https://github.com/qcBeliever/logops.git logops && cd logops
git log --oneline | wc -l
git ls-files | wc -l
```

预期：能列出提交历史；`git ls-files` 为 21 个文件（提交数随文档修订增加，验收时为 15 个）。

### 2. init.sh 幂等

```bash
./init.sh; md5sum .env
./init.sh; md5sum .env
```

预期：第二次输出 `.env 已存在，跳过`，两次 md5 相同。

### 3. 依赖检查

```bash
mkdir -p /tmp/empty
for b in bash awk sed grep date dirname; do ln -sf "$(command -v $b)" /tmp/empty/$b; done
PATH=/tmp/empty bash ./init.sh; echo $?
```

预期：输出 `错误: 缺少依赖: docker`，退出码 1。

### 4. analyze.sh 参数

```bash
./analyze.sh --top abc; echo $?
./analyze.sh --help; echo $?
```

预期：依次输出 2 和 0。

### 5. 指标正确

```bash
./analyze.sh
L=data/logs/access.log
awk 'END{print NR}' "$L"; grep '^总请求数' out/summary.csv
awk '{print $1}' "$L" | sort -u | wc -l; grep '^独立IP数' out/summary.csv
awk '$9 ~ /^5/' "$L" | wc -l; grep '^5xx请求数' out/summary.csv
```

预期：每行两个数相等。服务运行后 nginx 会继续往日志追加记录，核对前先重跑 `./analyze.sh`。

### 6. 报表完整

```bash
./analyze.sh
grep -c '^##' out/report.md
wc -l out/summary.csv
head -5 out/summary.csv
```

预期：5 节；7 行；表头加 6 类指标齐全。

### 12. 一键部署（放在这里，后面的检查依赖服务已启动）

```bash
time ./deploy.sh
```

预期：打印访问地址，退出码 0；镜像已就绪时 16—20 秒，首次含拉取镜像约 5 分 50 秒，不超过 10 分钟。

### 7. 镜像可用

```bash
docker images logops-web:1.0
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/
```

预期：`logops-web:1.0` 约 73.7 MB；HTTP 返回 200。

### 8. 非 root 运行

```bash
docker exec logops-web whoami
docker exec logops-web id
```

预期：`app`；`uid=1000(app)`。

### 9. 健康检查

```bash
docker compose ps
curl -s http://127.0.0.1:8080/healthz
```

预期：web 与 db 都是 healthy（`Up (healthy)`）；返回 `ok`。

### 10. 数据持久化

```bash
wc -l data/logs/access.log
docker compose restart web && sleep 8
wc -l data/logs/access.log
ls out/
```

预期：重启前后行数一致；`out/` 下的 `report.md`、`summary.csv` 仍在。

### 11. 巡检告警

```bash
./check.sh; echo $?            # 正常，0
docker stop logops-web
./check.sh; echo $?            # 异常，1
tail -2 out/alert.log
docker start logops-web
```

预期：退出码先 0 后 1；`alert.log` 追加 `DOCKER` 与 `PORT` 两行告警；`docker start` 后再执行 `./check.sh` 恢复为 0。



## 选做完成情况

| 选做项 | 状态 | 说明 |
|---|---|---|
| ① 多阶段构建（镜像 <100 MB） | 已完成 | `Dockerfile` 分 builder / runtime 两阶段；最终镜像 73.7 MB，运行时镜像里没有 Python |
| ② 日志轮转（保留 7 天） | 已完成 | `rotate.sh` 每天轮转 `access.log` 并清理 7 天前归档；`analyze.sh` 留带日期副本；容器日志 10 MB × 3 |
| ③ 备份与恢复 | 已完成 | `backup.sh` 与 `restore.sh` 已配 cron；演练：备份 → 删除表 → 恢复，数据一致 |
| ④ 简易看板 | 已完成 | 构建期用 `tools/render_dashboard.py` 把 `samples/demo-summary.csv` 渲染成 `index.html`，由 nginx 托管 |
| ⑤ Makefile 封装 | 已完成 | `init` / `deploy` / `build` / `up` / `down` / `check` / `report` / `logs` 共 8 个目标 |

### 选做验证命令

①④⑤（只读，直接看输出）：

```bash
grep '^FROM' Dockerfile                                      # ① 两阶段：python builder / nginx runtime
docker images logops-web:1.0                                 # ① 73.7 MB
curl -s http://127.0.0.1:8080/ | grep -o '<title>[^<]*</title>'   # ④ 课程网站访问周报
curl -s http://127.0.0.1:8080/ | grep -c 'class="card"'      # ④ 6 张指标卡片
grep -E '^[a-z]+:' Makefile                                  # ⑤ 8 个目标
```

②③（先装 cron，再做一次演练）：

```bash
crontab conf/logops.cron && crontab -l     # 每 5 分钟巡检；01:30 分析；02:00 备份；03:30 轮转

# ② 日志轮转 + 7 天清理
cp data/logs/access.log /tmp/access.log.before-rotate
mkdir -p data/archive
touch -d '8 days ago' data/archive/access-2000-01-01.log.gz   # 造一个 8 天前的旧归档
./rotate.sh
ls -lh data/archive/                        # 出现 access-<昨天日期>.log.gz
wc -l data/logs/access.log                  # 0
gzip -dc data/archive/access-$(date -d yesterday +%F).log.gz | wc -l
cp /tmp/access.log.before-rotate data/logs/access.log   # 恢复演示前的日志

# ③ 备份 → 删表 → 恢复
set -a; . ./.env; set +a
./backup.sh
file=$(ls -t backups/*.sql.gz | head -1)
docker compose exec -T db psql -U "$DB_USER" -d "$DB_NAME" -c 'select * from weekly_summary;' </dev/null
docker compose exec -T db psql -U "$DB_USER" -d "$DB_NAME" -c 'drop table weekly_summary;' </dev/null
./restore.sh "$file"
docker compose exec -T db psql -U "$DB_USER" -d "$DB_NAME" -c 'select * from weekly_summary;' </dev/null

# ③ 备份保留期：造一个 8 天前的旧包，再备份一次，旧包应被删除
touch -d '8 days ago' backups/logops-20000101-000000.sql.gz
./backup.sh
```

> `docker compose exec` 后面的 `</dev/null` 是给“把命令粘进脚本批量执行”用的，防止它吃掉 stdin 里后面的命令；交互手敲可以省略。
> ② 中归档文件名里的日期是“昨天”，由 `rotate.sh` 按 `date -d yesterday` 生成。

## 日志轮转、备份与恢复

- `rotate.sh` 每天 03:30 由 cron 调用：把 `data/logs/access.log` 压缩为
  `data/archive/access-<昨天日期>.log.gz`，再清空原文件；同时删除 `data/archive/` 与
  `out/archive/` 中修改时间超过 `REPORT_KEEP_DAYS`（默认 7）天的文件。
- `analyze.sh` 每次运行会在 `out/archive/` 留一份带日期的 `report-<日期>.md` 与
  `summary-<日期>.csv`，`out/report.md` 始终是最新版本。
- `backup.sh` 用 `pg_dump --clean --if-exists` 导出整库并 gzip，按 `BACKUP_KEEP_DAYS` 清理旧包；
  `restore.sh` 支持 `.sql.gz` 与 `.sql`，恢复前建议先停掉写入方。

## 常用命令

```bash
./analyze.sh --log data/logs/access.log.1.gz --top 20   # 分析历史归档
./check.sh; echo $?                                     # 巡检，正常为 0
make check                                              # 等价写法
./rotate.sh                                             # 按天轮转 access.log，清理 7 天前归档
./backup.sh                                             # 数据库全量备份到 backups/*.sql.gz
./restore.sh backups/logops-20261227-*.sql.gz           # 从备份恢复
```

## 常见问题

- **端口冲突**：宿主 8080 被占用时改 `.env` 的 `WEB_PORT`，再 `./deploy.sh`。
- **第二次执行报“目录已存在 / 服务已存在”**：本项目所有脚本都是幂等的，正常情况下不会出现；
  若手工改过 `compose.yml`，先 `docker compose down` 再部署。
- **cron 不执行**：`crontab -l` 检查是否安装了 `conf/logops.cron`；注意把其中的 `LOG_DIR` 改成实际路径。
  cron 的 PATH 很短，模板里已显式声明 `SHELL` 与 `PATH`，命令全部用绝对路径，输出重定向到 `out/cron.log`。
- **容器数据丢失**：不要执行 `docker compose down -v`，`-v` 会删除 `pgdata` 命名卷。
- **非 root 权限**：镜像内 uid 1000 与宿主登录用户对齐；若宿主用户不是 1000，
  请执行 `sudo chown -R $(id -u):$(id -g) data out`。
- **指标对不上**：web 运行期间每次访问都会往 `access.log` 追加一行，比对前先 `./analyze.sh` 重算。

## 分工表

> 按课程 5.2 的六个岗位分工如下。

| 姓名 | 角色 | 主要职责 | 对应模块 |
|---|---|---|---|
| 彭鑫 | 组长 / 架构 | 拆分任务、把控进度、评审提交、对外沟通 | 整体 |
| 刘明辉 | 脚本开发 A | `init.sh`、`deploy.sh` 与参数解析、错误处理 | M1、M5 |
| 李昊然 | 脚本开发 B | `analyze.sh` 的指标算法与报表格式 | M2 |
| 任禹翔 | 容器与镜像 | `Dockerfile`、`compose.yml`、卷与网络、健康检查 | M3、M4 |
| 刘水生 | 数据与巡检 | 日志准备、`check.sh`、`crontab`、告警规则 | M5 |
| 彭鑫 | 测试与文档 | 验收清单逐项测试、`README`、报告、演示材料 | 全部 |



**改动约定**：动 `compose.yml` 或 `.env.example` 之前先在群里说一声（脚本与容器都依赖它们）；阈值一律改 `.env.example`，不要写死在脚本里。
