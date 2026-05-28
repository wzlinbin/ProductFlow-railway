FROM node:22-alpine AS web-build

WORKDIR /app/web

COPY web/package.json web/pnpm-lock.yaml ./
RUN corepack enable \
    && corepack prepare pnpm@10.25.0 --activate \
    && pnpm install --frozen-lockfile

COPY web/ ./
ARG VITE_API_BASE_URL=
ENV VITE_API_BASE_URL=$VITE_API_BASE_URL
RUN pnpm build

FROM python:3.12-slim AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PORT=8080 \
    APP_PORT=29280 \
    STORAGE_ROOT=/app/storage \
    LOG_DIR=/app/storage/logs

WORKDIR /app

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates fonts-wqy-zenhei gettext-base nginx \
    && rm -rf /var/lib/apt/lists/*

COPY README.md /README.md
COPY backend/pyproject.toml backend/alembic.ini ./
COPY backend/alembic ./alembic
COPY backend/src ./src

RUN pip install --upgrade pip \
    && pip install .

COPY --from=web-build /app/web/dist /usr/share/nginx/html
COPY web/nginx.railway.conf.template /etc/nginx/templates/default.conf.template
COPY scripts/railway_start.sh /app/scripts/railway_start.sh

RUN chmod +x /app/scripts/railway_start.sh \
    && mkdir -p /app/storage/logs /run/nginx

EXPOSE 8080

CMD ["/app/scripts/railway_start.sh"]
