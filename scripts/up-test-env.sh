#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
args=(-f docker-compose.yml -f docker-compose.test.yml)
[ -n "${1:-}" ] && args+=(--profile "$1")
docker compose "${args[@]}" up -d --build --wait