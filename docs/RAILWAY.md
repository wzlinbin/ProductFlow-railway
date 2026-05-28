# Railway 部署说明

本仓库保留原有 Docker Compose 自托管路径，并新增 Railway 专用单容器入口。Railway 使用根目录 `Dockerfile` 和 `railway.toml`，容器内同时运行：

- nginx：监听 Railway 注入的 `PORT`，服务 Vite 静态资源，并把 `/api/*` 代理到本容器内的 FastAPI。
- FastAPI：监听内部 `APP_PORT`，默认 `29280`。
- Dramatiq worker：默认随服务启动，使用同一个 `STORAGE_ROOT`。

## Railway 服务

在 Railway 中创建一个 Web Service，构建源指向本仓库和 `railway` 分支。配置文件使用根目录 `railway.toml`。

同时添加 Railway PostgreSQL 与 Redis 插件，并在 Web Service 的 Variables 中配置：

```text
DATABASE_URL=${{Postgres.DATABASE_URL}}
REDIS_URL=${{Redis.REDIS_URL}}
```

插件服务名如果不是 `Postgres` 或 `Redis`，按 Railway 项目里的实际服务名调整引用。

## 持久化存储

给 Web Service 挂载 Railway Volume，并把挂载路径设为：

```text
/app/storage
```

服务变量保持：

```text
STORAGE_ROOT=/app/storage
LOG_DIR=/app/storage/logs
```

API 上传文件和 worker 生成文件都写入该目录。不要把 API 和 worker 拆成两个 Railway 服务，除非先替换成本项目支持的共享对象存储方案。

## 必填变量

可从 `railway/variables.example.env` 复制变量名到 Railway Variables。至少需要设置：

```text
APP_ENV=production
DATABASE_URL=${{Postgres.DATABASE_URL}}
REDIS_URL=${{Redis.REDIS_URL}}
STORAGE_ROOT=/app/storage
LOG_DIR=/app/storage/logs
ADMIN_ACCESS_KEY=<随机长字符串>
SETTINGS_ACCESS_TOKEN=<独立随机长字符串>
SESSION_SECRET=<随机长字符串>
CREDENTIAL_VAULT_KEY=<至少 32 字符的稳定随机字符串>
```

默认 `VITE_API_BASE_URL` 留空，前端通过同源 `/api` 访问后端。保持 `BACKEND_CORS_ORIGINS=`、`SESSION_COOKIE_SECURE=false`、`SESSION_COOKIE_SAMESITE=lax` 即可用于单域名同源部署。

## 启动流程

`scripts/railway_start.sh` 会按顺序执行：

```bash
alembic upgrade head
uvicorn productflow_backend.main:app --host 0.0.0.0 --port "$APP_PORT"
dramatiq --processes "$RAILWAY_WORKER_PROCESSES" --threads "$RAILWAY_WORKER_THREADS" productflow_backend.workers
nginx -g "daemon off;"
```

如需临时只运行 Web/API 而不运行 worker，可设置：

```text
RAILWAY_RUN_WORKER=false
```

生产服务副本数保持 1。当前单容器方案依赖本地持久卷，横向扩容会让多个 worker 副本并行运行，并且不同副本的本地文件路径不再天然一致。

## 健康检查

Railway 健康检查路径配置为：

```text
/api/healthz
```

该路径由 nginx 代理到 FastAPI `/healthz`，预期响应：

```json
{"status":"ok"}
```
