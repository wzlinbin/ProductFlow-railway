#!/usr/bin/env bash
set -euo pipefail

export PORT="${PORT:-8080}"
export APP_PORT="${APP_PORT:-29280}"
export STORAGE_ROOT="${STORAGE_ROOT:-/app/storage}"
export LOG_DIR="${LOG_DIR:-${STORAGE_ROOT}/logs}"
export RAILWAY_RUN_WORKER="${RAILWAY_RUN_WORKER:-true}"

mkdir -p "${STORAGE_ROOT}" "${LOG_DIR}" /run/nginx /var/log/nginx
envsubst '${PORT} ${APP_PORT}' \
    < /etc/nginx/templates/default.conf.template \
    > /etc/nginx/sites-enabled/default

echo "执行数据库迁移"
alembic upgrade head

pids=()

uvicorn productflow_backend.main:app --host 0.0.0.0 --port "${APP_PORT}" &
pids+=("$!")

case "${RAILWAY_RUN_WORKER,,}" in
    0|false|no|off)
        echo "已跳过 Dramatiq worker"
        ;;
    *)
        dramatiq --processes "${RAILWAY_WORKER_PROCESSES:-2}" --threads "${RAILWAY_WORKER_THREADS:-4}" productflow_backend.workers &
        pids+=("$!")
        ;;
esac

nginx -g "daemon off;" &
pids+=("$!")

terminate() {
    for pid in "${pids[@]}"; do
        kill -TERM "${pid}" 2>/dev/null || true
    done
    wait || true
}

trap terminate INT TERM

while true; do
    for pid in "${pids[@]}"; do
        if ! kill -0 "${pid}" 2>/dev/null; then
            set +e
            wait "${pid}"
            status="$?"
            set -e
            terminate
            exit "${status}"
        fi
    done
    sleep 1
done
