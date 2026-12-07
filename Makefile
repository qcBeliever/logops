# Makefile —— 把常用操作收敛成几个目标（选做⑤）
.PHONY: init deploy build up down check report logs

init:            ## 初始化目录与 .env
	./init.sh

deploy:          ## 一键交付（build → up → 等健康 → 出报告）
	./deploy.sh

build:
	docker compose build

up:
	docker compose up -d

down:
	docker compose down

check:           ## 巡检，异常时退出码为 1
	./check.sh

report:          ## 只重算报表
	./analyze.sh

logs:
	docker compose logs -f --tail 50
