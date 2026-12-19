#!/bin/bash
# Repeats the last message spoken by Prisma.
set -euo pipefail
exec bash "$(dirname "$0")/plugin/scripts/repeat.sh" "$@"
