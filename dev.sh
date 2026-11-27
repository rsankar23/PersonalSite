#!/usr/bin/env bash
# Run the Medium agent backend (local API) and the Flutter web frontend together.
#
#   ./dev.sh                 backend + frontend
#   ./dev.sh backend         backend only
#   ./dev.sh frontend        frontend only
#
# Backend: http://127.0.0.1:8787  (state in backend/medium_agent/.local, auth header x-api-key: dev-key)
# Frontend: http://localhost:8080 (Flutter, hot reload keys work in this terminal)
# Bedrock calls are real and billed; the per-draft budget limits still apply.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
BACKEND="$ROOT/backend/medium_agent"
VENV="$BACKEND/.venv"
API_PORT="${DEV_PORT:-8787}"
WEB_PORT="${WEB_PORT:-8080}"
MODE="${1:-all}"
BACKEND_PID=""

cleanup() {
  [ -n "$BACKEND_PID" ] && kill "$BACKEND_PID" 2>/dev/null && wait "$BACKEND_PID" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

start_backend() {
  command -v python3 >/dev/null || { echo "python3 not found" >&2; exit 1; }
  [ -f "$BACKEND/.env" ] || { echo "Missing $BACKEND/.env (copy .env.example)." >&2; exit 1; }

  if [ ! -x "$VENV/bin/python" ]; then
    echo "Creating backend virtualenv..."
    python3 -m venv "$VENV"
  fi
  # Reinstall only when requirements change.
  STAMP="$VENV/.deps-stamp"
  if [ ! -f "$STAMP" ] || [ "$BACKEND/src/requirements.txt" -nt "$STAMP" ]; then
    echo "Installing backend dependencies..."
    "$VENV/bin/pip" install -q --upgrade pip boto3 -r "$BACKEND/src/requirements.txt"
    touch "$STAMP"
  fi

  if lsof -iTCP:"$API_PORT" -sTCP:LISTEN >/dev/null 2>&1; then
    echo "Port $API_PORT is already in use. Stop that process or set DEV_PORT." >&2
    exit 1
  fi

  echo "Starting backend on http://127.0.0.1:$API_PORT ..."
  DEV_PORT="$API_PORT" "$VENV/bin/python" "$BACKEND/scripts/dev_server.py" &
  BACKEND_PID=$!

  for _ in $(seq 1 30); do
    if curl -fsS "http://127.0.0.1:$API_PORT/healthz" >/dev/null 2>&1; then
      echo "Backend ready."
      return
    fi
    kill -0 "$BACKEND_PID" 2>/dev/null || { echo "Backend exited during startup." >&2; exit 1; }
    sleep 0.5
  done
  echo "Backend did not become healthy in 15s." >&2
  exit 1
}

start_frontend() {
  command -v flutter >/dev/null || { echo "flutter not found on PATH" >&2; exit 1; }
  cd "$ROOT"
  flutter pub get
  # MEDIUM_AGENT_URL is available to Dart via String.fromEnvironment once a UI uses it.
  flutter run -d chrome --web-port "$WEB_PORT" \
    --dart-define=MEDIUM_AGENT_URL="http://127.0.0.1:$API_PORT"
}

case "$MODE" in
  backend)  start_backend; echo "Ctrl-C to stop."; wait "$BACKEND_PID" ;;
  frontend) start_frontend ;;
  all)      start_backend; start_frontend ;;
  *) echo "Usage: $0 [all|backend|frontend]" >&2; exit 2 ;;
esac
