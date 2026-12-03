#!/bin/bash
set -euo pipefail

mode="flutter"
use_mailpit=false
restart_port=false

for arg in "$@"; do
    case "$arg" in
        --serve|--same-origin) mode="serve" ;;
        --api-only) mode="api" ;;
        --mailpit) use_mailpit=true ;;
        --restart) restart_port=true ;;
        --real-email) use_mailpit=false ;;
        -h|--help)
            echo 'Usage: ./run-local.sh [--serve] [--api-only] [--mailpit] [--restart]'
            echo '  Default:      Start Express API + PostgreSQL on http://localhost:8080 and launch Flutter in Chrome.'
            echo '  --serve:      Serve built Flutter Web + API together on http://localhost:8080 (mirrors AWS EC2).'
            echo '  --api-only:   Run Express API on http://localhost:8080 without opening Chrome.'
            echo '  --mailpit:    Use local Mailpit SMTP inbox at http://127.0.0.1:8025 instead of .env SMTP.'
            echo '  --restart:    Stop any existing process listening on port 8080 before starting.'
            exit 0 ;;
        *)
            echo "Unknown option: $arg" >&2
            echo 'Usage: ./run-local.sh [--serve] [--api-only] [--mailpit] [--restart]' >&2
            exit 2 ;;
    esac
done

cd "$(dirname "$0")"
project_dir=$PWD
express_dir="$project_dir/backend/express_server"

existing_pids=$(lsof -nP -iTCP:8080 -sTCP:LISTEN -t 2>/dev/null || true)
if [ -n "$existing_pids" ]; then
    if [ "$restart_port" = true ]; then
        echo "Stopping existing process on port 8080 ($existing_pids)..."
        kill $existing_pids 2>/dev/null || true
        sleep 1
    else
        echo 'Port 8080 is already in use. Re-run with --restart or stop the previous process.' >&2
        lsof -nP -iTCP:8080 -sTCP:LISTEN >&2
        exit 1
    fi
fi

api_pid=
mail_pid=
cleanup() {
    if [ -n "$api_pid" ]; then kill "$api_pid" 2>/dev/null || true; fi
    if [ -n "$mail_pid" ]; then kill "$mail_pid" 2>/dev/null || true; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

cd "$express_dir"
if [ ! -f .env ]; then
    sed \
        -e "s|^JWT_SECRET=.*|JWT_SECRET=$(openssl rand -hex 32)|" \
        -e "s|^DATA_ENCRYPTION_KEY=.*|DATA_ENCRYPTION_KEY=$(openssl rand -hex 32)|" \
        .env.example > .env
fi

if ! grep -q '^DATA_ENCRYPTION_KEY=' .env; then
    printf '\nDATA_ENCRYPTION_KEY=%s\n' "$(openssl rand -hex 32)" >> .env
fi

if [ ! -d node_modules ]; then
    npm install
fi

if ! grep -q '^DATABASE_URL=' .env; then
    echo 'Set DATABASE_URL in backend/express_server/.env before starting the API.' >&2
    exit 1
fi

if [ "$use_mailpit" = true ]; then
    if ! curl -fsS --max-time 2 http://127.0.0.1:8025/api/v1/messages >/dev/null 2>&1; then
        mailpit --smtp 127.0.0.1:1025 --listen 127.0.0.1:8025 >/dev/null 2>&1 &
        mail_pid=$!
        if ! curl -fsS --retry 5 --retry-connrefused --retry-delay 1 --max-time 2 \
            http://127.0.0.1:8025/api/v1/messages >/dev/null 2>&1; then
            echo 'Mailpit failed to start. Check that mailpit is installed and ports 1025/8025 are free.' >&2
            exit 1
        fi
    fi
    echo 'Local OTP inbox: http://127.0.0.1:8025'
    SMTP_HOST=127.0.0.1 SMTP_PORT=1025 SMTP_SECURE=false SMTP_USER= SMTP_PASS= SMTP_PASSWORD= \
        SMTP_FROM='ATK Local <no-reply@atk.test>' OTP_FROM_EMAIL='no-reply@atk.test' \
        node server.js &
else
    node server.js &
fi
api_pid=$!

for _ in $(seq 1 30); do
    ready_code=$(curl -s --max-time 2 -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/health/ready || true)
    if [ "$ready_code" = 200 ]; then
        break
    fi
    if [ "$ready_code" = 503 ]; then
        echo 'Express started but PostgreSQL is not reachable. Check backend/express_server/.env and PostgreSQL service.' >&2
        exit 1
    fi
    if ! kill -0 "$api_pid" 2>/dev/null; then
        wait "$api_pid"
        exit 1
    fi
    sleep 1
done

if [ "${ready_code:-}" != 200 ]; then
    echo 'Timed out waiting for http://127.0.0.1:8080/health/ready.' >&2
    exit 1
fi

echo 'Express API + PostgreSQL ready at http://localhost:8080'

cd "$project_dir/app"
if [ "$mode" = "api" ]; then
    echo 'Running in --api-only mode (Ctrl+C to stop).'
    wait "$api_pid"
elif [ "$mode" = "serve" ]; then
    if [ ! -f build/web/index.html ]; then
        flutter build web --release --pwa-strategy=none --no-tree-shake-icons --no-web-resources-cdn
    fi
    echo 'Opening local release bundle at http://localhost:8080 (same setup as AWS EC2).'
    open http://localhost:8080 || true
    wait "$api_pid"
else
    flutter run -d chrome --dart-define=ATK_API_URL=http://localhost:8080
fi
