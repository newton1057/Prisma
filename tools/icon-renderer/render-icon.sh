#!/bin/bash
# Renders the Prisma app icon from the app's current orb code.
# Usage: tools/icon-renderer/render-icon.sh <out.png> [theme] [idle|thinking|voice] [scale]
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
OUT="${1:?usage: render-icon.sh <out.png> [theme] [idle|thinking|voice] [scale]}"
THEME="${2:-prisma}"
STATE="${3:-idle}"
SCALE="${4:-1.78}"

BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT
# ImageRenderer cannot draw the native blur; use the harness stand-in.
sed 's/VisualEffectBlur(/HarnessBlur(/' "$ROOT/app/Sources/Prisma/OverlayView.swift" > "$BUILD/OverlayView.swift"
swiftc -O -swift-version 5 -parse-as-library \
  "$ROOT/tools/orb-renderer/StandIn.swift" \
  "$HERE/Icon.swift" \
  "$BUILD/OverlayView.swift" -o "$BUILD/render"
"$BUILD/render" "$OUT" "$THEME" "$STATE" "$SCALE"
