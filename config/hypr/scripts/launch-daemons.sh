#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for cand in \
    "$SCRIPT_DIR/../../../scripts/launch-daemons.sh" \
    "${XDG_DATA_HOME:-$HOME/.local/share}/yusei-hypr/scripts/launch-daemons.sh"; do
    [[ -x "$cand" ]] && exec "$cand" "$@"
done
echo "Error: canonical scripts/launch-daemons.sh not found" >&2; exit 127
