#!/bin/bash
# The app icon is generated from the orb code, so check that the committed
# .icns is complete, wired into the bundle and previewed in the README.
set -euo pipefail
cd "$(dirname "$0")/.."

failures=0
check() {
    if [[ "$2" == "1" ]]; then
        echo "ok - $1"
    else
        echo "FAIL - $1"
        failures=$((failures + 1))
    fi
}

check "app/Prisma.icns exists" "$([[ -f app/Prisma.icns ]] && echo 1 || echo 0)"
check "docs/prisma-icon.png exists" "$([[ -f docs/prisma-icon.png ]] && echo 1 || echo 0)"
check "Info.plist names the icon" \
    "$([[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' app/Info.plist 2>/dev/null)" == "Prisma" ]] && echo 1 || echo 0)"
check "build.sh copies the icon" \
    "$(grep -q 'Prisma.icns' app/build.sh && echo 1 || echo 0)"
check "README shows the icon" \
    "$(grep -q 'docs/prisma-icon.png' README.md && echo 1 || echo 0)"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
if iconutil -c iconset app/Prisma.icns -o "$WORK/Prisma.iconset" 2>/dev/null; then
    check "iconutil reads the icns" 1
else
    check "iconutil reads the icns" 0
fi

for size in 16 32 128 256 512; do
    for suffix in "" "@2x"; do
        name="icon_${size}x${size}${suffix}.png"
        file="$WORK/Prisma.iconset/$name"
        if [[ ! -f "$file" ]]; then
            check "$name exists" 0
            continue
        fi
        if [[ "$suffix" == "@2x" ]]; then
            expected=$((size * 2))
        else
            expected=$size
        fi
        actual="$(sips -g pixelWidth "$file" 2>/dev/null | awk '/pixelWidth/ {print $2}')"
        check "$name is ${expected}px" "$([[ "$actual" == "$expected" ]] && echo 1 || echo 0)"
    done
done

preview_width="$(sips -g pixelWidth docs/prisma-icon.png 2>/dev/null | awk '/pixelWidth/ {print $2}')"
check "README preview is 256px" "$([[ "$preview_width" == "256" ]] && echo 1 || echo 0)"

if [[ "$failures" -ne 0 ]]; then
    echo "Icon checks failed: $failures"
    exit 1
fi
echo "App icon checks passed"
