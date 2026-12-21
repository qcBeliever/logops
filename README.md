# logops —— 一键交付的日志分析服务

一条命令把环境、服务与报表全部就绪：从课程网站的 `access.log` 算出周报，容器托管报表页，cron 每 5 分钟巡检告警。

## 三条命令

```bash
git clone <仓库地址> logops && cd logops
./init.sh        # 建目录、查依赖、生成 .env（幂等，可重复执行）
./deploy.sh      # build → up → 等健康 → 出报告 → 打印访问地址
```

跑完打开 `http://<本机IP>:8080/report/` 就能看到 `report.md` 与 `summary.csv`。

> 如果仓库不是用 `git clone` 拿到的（例如从压缩包解压、或从 Windows 拷到 Linux），
> 先补上可执行权限：`chmod +x *.sh samples/*.sh`。

## 环境要求

- Ubuntu 22.04（或任意带 bash 的 Linux）
- Docker Engine 24+，Docker Compose v2.20+（`docker compose version` 可用）
- 仅用 bash 与 docker，不依赖任何在线服务

## 目录结构

```
logops/
├── init.sh                  # 初始化：目录、依赖检查、生成 .env
├── analyze.sh               # 日志分析：--log/--top/--out，出 report.md 与 summary.csv
├── check.sh                 # 巡检：磁盘/内存/容器/端口，异常写 alert.log 并 exit 1
├── deploy.sh                # 一键交付：build → up → 等健康 → analyze → 打印地址
├── Dockerfile               # web 镜像（多阶段、非 root、含 healthcheck）
├── compose.yml              # web + db + 卷 + 网络 + 健康检查
├── Makefile                 # make init/deploy/check/report
├── .env.example             # 环境变量模板（密码由 init.sh 随机生成）
├── conf/nginx.conf          # 监听 8080、/healthz、/report/ 只读目录
├── conf/logops.cron         # crontab 模板（全部绝对路径）
├── tools/render_dashboard.py# 构建期渲染静态看板
├── samples/demo-summary.csv # 构建期示例数据
├── samples/generate_log.sh  # 合成 10 万行访问日志
├── data/logs/               # nginx 写的 access.log（不入库）
├── out/                     # report.md / summary.csv / alert.log（不入库）
└── README.md
```

## 验收六步

1. 展示结构：`git log --oneline`、`tree -L 2`、本 README 的三条命令。
2. 幂等：`./init.sh` 连跑两次，第二次输出“`.env` 已存在，跳过”。
3. 分析：`./samples/generate_log.sh 100000 > data/logs/access.log` 后执行 `./analyze.sh`，
   打开 `out/report.md` 与 `out/summary.csv`，任指一项现场用 awk 复算。
4. 部署：`./deploy.sh`，等 `healthy`，浏览器打开 `/report/`。
5. 故障：`docker stop logops-web`，执行 `./check.sh`，应看到红色告警、退出码 1，`out/alert.log` 多一行。
6. 持久化：`docker inspect logops-web --format '{{json .Mounts}}'` 查看挂载，重启容器后 `out/` 与 `data/logs/` 内容仍在。

常用命令：

```bash
./analyze.sh --log data/logs/access.log.1.gz --top 20   # 分析历史归档
./check.sh; echo $?                                     # 巡检，正常为 0
make check                                              # 等价写法
```

## 常见问题

- **端口冲突**：宿主 8080 被占用时改 `.env` 的 `WEB_PORT`，再 `./deploy.sh`。
- **第二次执行报“目录已存在/服务已存在”**：本项目所有脚本都是幂等的，正常情况下不会出现；
  若手工改过 `compose.yml`，先 `docker compose down` 再部署。
- **cron 不执行**：`crontab -l` 检查是否安装 `conf/logops.cron`；cron 的 PATH 很短，
  模板里已显式声明 `SHELL` 与 `PATH`，命令全部绝对路径，输出重定向到 `out/cron.log`。
- **容器日志丢失**：不要 `docker compose down -v`——`-v` 会删除 `pgdata` 命名卷。
- **非 root 权限**：镜像内 uid 1000 与宿主登录用户对齐；若宿主用户不是 1000，
  请 `sudo chown -R $(id -u):$(id -g) data out`。

## 分工表

> 按课程 5.2 的六个岗位划分，每个岗位都要有人负责；可一人多岗，姓名与学号待填。
> 文件不按人拆目录（会破坏 4.1 的目录结构与脚本里的相对路径），只约定“谁负责哪个文件”。

| 角色 | 姓名 | 学号 | 负责文件 | 对应模块 |
|---|---|---|---|---|
| 组长 / 架构 | 张　三 | 2021______ | 整体评审、答辩主讲；`.gitignore`、`.dockerignore`、`.env.example`、`Makefile` | 整体 |
| 脚本开发 A | 李　四 | 2021______ | `init.sh`、`deploy.sh`（参数解析、退出码、失败回滚） | M1、M5 |
| 脚本开发 B | 王　五 | 2021______ | `analyze.sh`（六类指标口径、report.md / summary.csv 格式） | M2 |
| 容器与镜像 | ______ | 2021______ | `Dockerfile`、`compose.yml`、`conf/nginx.conf`、`tools/render_dashboard.py` | M3、M4 |
| 数据与巡检 | ______ | 2021______ | `check.sh`、`conf/logops.cron`、`samples/generate_log.sh`、`samples/demo-summary.csv`、`data/logs/.gitkeep` | M5 |
| 测试与文档 | ______ | 2021______ | `README.md`、设计报告、验收清单与截图、演示材料、`out/.gitkeep` | 全部 |

运行期产物不入库，但归属同一负责人：

| 产物 | 产生方式 | 负责人 |
|---|---|---|
| `.env` | `init.sh` 生成 | 脚本开发 A |
| `data/logs/access.log` | `samples/generate_log.sh` 生成 / web 容器追加 | 数据与巡检 |
| `out/report.md`、`out/summary.csv` | `analyze.sh` 生成 | 脚本开发 B |
| `out/alert.log`、`out/cron.log` | `check.sh` / crontab 写入 | 数据与巡检 |

**3 人组如何合并**（可一人多岗，但每个模块只能有一个负责人）：

| 成员 | 合并的角色 | 负责文件 |
|---|---|---|
| 张三 | 组长 / 架构 + 测试与文档 | `.gitignore` `.dockerignore` `.env.example` `Makefile` `README.md` 报告 |
| 李四 | 脚本开发 A + 容器与镜像 | `init.sh` `deploy.sh` `Dockerfile` `compose.yml` `conf/nginx.conf` `tools/render_dashboard.py` |
| 王五 | 脚本开发 B + 数据与巡检 | `analyze.sh` `check.sh` `conf/logops.cron` `samples/` |

**改动约定**：动 `compose.yml` 或 `.env.example` 之前在群里说一声（脚本与容器都依赖它们）；阈值一律改 `.env.example`，不要写死在脚本里。

