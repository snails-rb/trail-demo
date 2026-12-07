#!/bin/bash
# Start the real app for the browser tests. The binary is started directly so
# it never reads the developer's .env.development; the test owns its token,
# database, and port.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export PATH="$HOME/.local/bin:$PATH"
export DATABASE_PATH="${TMPDIR:-/tmp}/trail-web-e2e.sqlite3"
export PORT="3000"
export TRAIL_INGEST_TOKEN="web-e2e-token"
export TRAIL_OPERATOR_TOKEN="web-e2e-operator-token"
export SECRET_KEY_BASE="web-e2e-secret-key-base"
export TRAIL_CORS_ORIGINS="http://127.0.0.1:5173"
export MOCK_AGENT=1
export QUERY_AGENT_OPERATOR_TOKEN="web-e2e-agent-token"
export TRAIL_OTLP_ENDPOINT="http://127.0.0.1:3000"
export DEMO_DRIVER=0

rm -f "$DATABASE_PATH"
snails migrate apply --app "$ROOT" --database "$DATABASE_PATH"
"$ROOT/bin/seed-demo-logs" --database "$DATABASE_PATH"
"$ROOT/bin/build-binary"

exec "$ROOT/build/bin/trail-demo"
