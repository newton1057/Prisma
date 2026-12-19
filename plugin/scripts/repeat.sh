#!/bin/bash
# Repeats the last message spoken by Prisma through the local API.
set -euo pipefail

SUPPORT="$HOME/Library/Application Support/Prisma"
RUNTIME="$SUPPORT/runtime.json"

if [ ! -f "$RUNTIME" ]; then
  echo "❌ Prisma no está abierto; no hay un mensaje reciente que repetir." >&2
  exit 1
fi

PORT="$(jq -r '.port // empty' "$RUNTIME" 2>/dev/null || true)"
TOKEN="$(jq -r '.token // empty' "$RUNTIME" 2>/dev/null || true)"
if [ -z "$PORT" ] || [ -z "$TOKEN" ]; then
  echo "❌ No se pudo leer la conexión local de Prisma." >&2
  exit 1
fi

if ! curl -fsS --max-time 5 -X POST "http://127.0.0.1:${PORT}/repeat" \
  -H "Content-Type: application/json" \
  -H "Expect:" \
  -H "X-Prisma-Token: ${TOKEN}" \
  --data-binary '{}' >/dev/null 2>&1; then
  echo "❌ No se pudo contactar a Prisma. ¿Está abierto?" >&2
  exit 1
fi
