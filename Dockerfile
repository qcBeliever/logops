# syntax=docker/dockerfile:1

# ---------- 构建阶段：只在构建期存在，不进入最终镜像 ----------
FROM python:3.12-alpine AS builder
WORKDIR /build
COPY tools/render_dashboard.py ./
COPY samples/demo-summary.csv ./
RUN python render_dashboard.py demo-summary.csv > dashboard.html

# ---------- 运行阶段 ----------
FROM nginx:1.27-alpine AS runtime

# uid 1000 与宿主登录用户对齐，bind mount 才能读写
RUN addgroup -g 1000 -S app \
 && adduser  -u 1000 -S -G app app \
 && rm -rf /usr/share/nginx/html/* \
 && chown -R app:app /var/cache/nginx /var/log/nginx /usr/share/nginx/html \
 && sed -i '/^user  *nginx;/d' /etc/nginx/nginx.conf \
 && sed -i 's|^pid .*|pid /tmp/nginx.pid;|' /etc/nginx/nginx.conf

COPY conf/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=builder /build/dashboard.html /usr/share/nginx/html/index.html

USER app
EXPOSE 8080
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/healthz >/dev/null || exit 1
