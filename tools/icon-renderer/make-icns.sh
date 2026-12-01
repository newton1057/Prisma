#!/bin/bash
# Builds app/Prisma.icns from the current orb code and refreshes the README
# preview. Run after changing OverlayView.swift or the icon composition.
# Usage: tools/icon-renderer/make-icns.sh [theme] [idle|thinking|voice] [scale]
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
THEME="${1:-prisma}"
STATE="${2:-idle}"
SCALE="${3:-1.78}"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
MASTER="$WORK/Prisma-1024.png"
ICONSET="$WORK/Prisma.iconset"
mkdir -p "$ICONSET"

"$HERE/render-icon.sh" "$MASTER" "$THEME" "$STATE" "$SCALE"

for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$MASTER" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    sips -z "$((size * 2))" "$((size * 2))" "$MASTER" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done

iconutil -c icns "$ICONSET" -o "$ROOT/app/Prisma.icns"
sips -z 256 256 "$MASTER" --out "$ROOT/docs/prisma-icon.png" >/dev/null
echo "✅ app/Prisma.icns and docs/prisma-icon.png updated ($THEME, $STATE, scale $SCALE)"
