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

| 姓名 | 学号 | 角色 | 负责模块 |
|---|---|---|---|
| 张三 | 2021______ | 组长 / 架构 | 整体设计、init.sh、deploy.sh、代码评审 |
| 李四 | 2021______ | 脚本开发 | analyze.sh、check.sh、crontab、测试数据 |
| 王五 | 2021______ | 容器与文档 | Dockerfile、compose.yml、nginx.conf、README、演示 |
