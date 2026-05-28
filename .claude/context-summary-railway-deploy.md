# 项目上下文摘要（Railway 部署）

生成时间：2026-05-28 09:54:20

## 1. 相似实现分析

实现1：`backend/Dockerfile`
- 模式：Python 3.12 slim 运行镜像，复制后端源码、Alembic 配置和根 README 后执行 `pip install .`。
- 可复用：后端安装路径、中文字体包、`/app/storage/logs` 目录约定、`productflow_backend.main:app` 入口。
- 需注意：当前默认 `CMD` 固定监听 `29280`，Railway 需要监听平台注入的 `PORT`。

实现2：`web/Dockerfile` 与 `web/nginx.conf`
- 模式：Node 构建 Vite 静态资源，nginx 运行时服务静态文件，并把 `/api/*` 代理到后端服务名。
- 可复用：`pnpm build`、Vite 静态资源目录、SPA `try_files` 和 `/api/healthz` 健康代理。
- 需注意：现有 nginx 配置固定监听 `80`，且代理目标是 Compose 服务名 `productflow-backend:29280`，不能直接用于 Railway 单容器运行。

实现3：`docker-compose.yml`
- 模式：PostgreSQL、Redis、API、worker、Web 五服务，自托管时 API 和 worker 共享 `/app/storage` volume。
- 可复用：后端启动前执行 `alembic upgrade head`，worker 命令为 `dramatiq --processes 2 --threads 4 productflow_backend.workers`。
- 需注意：Railway 拆分 API 与 worker 会让本地 storage 难以共享；Railway 专用方案应让 API 与 worker 在同一容器内共享同一挂载路径。

实现4：`backend/src/productflow_backend/config.py`
- 模式：基础设施配置由环境变量读取，业务配置可由数据库覆盖。
- 可复用：`DATABASE_URL`、`REDIS_URL`、`STORAGE_ROOT`、`APP_ENV`、`SESSION_*` 等环境变量契约。
- 需注意：Railway 需要使用插件提供的 PostgreSQL/Redis 连接变量，并把 `STORAGE_ROOT` 指向持久卷挂载目录。

## 2. 项目约定

命名约定：Python 文件和脚本使用 `snake_case`；Docker/部署文件使用平台约定名称。

文件组织：Compose 自托管路径保留现状；Railway 专用入口放在根 `Dockerfile`、`railway.toml`、`scripts/railway_start.sh` 和 `web/nginx.railway.conf.template`。

导入顺序：本任务不修改 Python 导入。

代码风格：Dockerfile 沿用多阶段构建；shell 脚本使用 `set -euo pipefail`，部署文档使用简体中文。

## 3. 可复用组件清单

`backend/Dockerfile`：后端依赖安装和运行目录约定。

`web/Dockerfile`：前端构建流程和 pnpm/corepack 用法。

`web/nginx.conf`：静态资源、SPA fallback、API 反向代理和健康检查路径。

`docker-compose.yml`：迁移命令、worker 命令、storage 共享路径、健康检查路径。

`backend/src/productflow_backend/config.py`：环境变量配置契约。

## 4. 测试策略

测试框架：后端 pytest/Ruff，前端 TypeScript/Vite build，Docker 配置验证。

参考文件：`backend/tests/test_auth_settings_runtime_config.py`、`backend/tests/test_queue_recovery.py`、`web/src/lib/*.test.ts`。

覆盖要求：本次是部署入口改动，验证重点是 Dockerfile 构建语法、Railway 配置格式、前端构建、后端静态检查，以及启动脚本语法。

## 5. 依赖和集成点

外部依赖：Railway Web Service、Railway PostgreSQL、Railway Redis、Railway Volume。

内部依赖：FastAPI `/healthz`、nginx `/api/*` 代理、Dramatiq worker、Alembic migration、LocalStorage。

集成方式：单 Railway 服务容器内运行 nginx、uvicorn、Dramatiq；PostgreSQL/Redis 使用环境变量连接；持久文件写入 `STORAGE_ROOT`。

配置来源：Railway Variables、`railway.toml`、根 `Dockerfile`。

## 6. 技术选型理由

为什么用这个方案：现有应用把用户上传和生成图片写入本地 storage，API 负责上传/下载，worker 负责生成/落盘。单容器 Railway 入口能共享同一持久卷路径，避免多服务间 storage 不一致。

优势：不破坏现有 Compose 路径；前端保持同源 `/api` 访问；cookie/CORS 配置更简单；迁移、API、worker、静态站点一并启动。

劣势和风险：单容器不适合横向扩容；Railway 服务副本数应保持 1，否则 worker 可能并行运行并增加生成压力。

## 7. 关键风险点

并发问题：Railway 服务横向扩容会让同一个镜像内的 worker 多副本运行，需要保持单副本。

边界条件：Railway 注入的 `PORT` 必须由 nginx 监听，uvicorn 使用内部端口；迁移失败时容器必须退出。

性能瓶颈：同一容器内同时运行 nginx、API 和 worker，生成任务高峰会共享 CPU/内存。

安全考虑：本次不新增认证或授权逻辑；Railway 生产变量必须使用平台变量，不写入仓库。
