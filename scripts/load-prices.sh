#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT/environment"
DC=(docker compose -f docker-compose.yml -f docker-compose.test.yml)

n=0
for _ in $(seq 1 30); do
  n=$("${DC[@]}" exec -T db psql -U postgres -d fctrademanager -tAc 'SELECT COUNT(*) FROM "Cards"' || echo 0)
  [ "${n:-0}" -gt 0 ] && break
  sleep 2
done
[ "${n:-0}" -gt 0 ] || { echo "Catálogo não foi importado"; exit 1; }

python3 "$ROOT/price-seed-script/seed_prices.py" "$ROOT/backend/FcTradeManager.API/Data/cards.csv" "$ROOT/price_seed.sql"
"${DC[@]}" exec -T db psql -U postgres -d fctrademanager -v ON_ERROR_STOP=1 < "$ROOT/price_seed.sql"