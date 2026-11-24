#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for cand in \
    "$SCRIPT_DIR/../../../scripts/power-optimizer.sh" \
    "${XDG_DATA_HOME:-$HOME/.local/share}/yusei-hypr/scripts/power-optimizer.sh"; do
    [[ -x "$cand" ]] && exec "$cand" "$@"
done
echo "Error: canonical scripts/power-optimizer.sh not found" >&2; exit 127
