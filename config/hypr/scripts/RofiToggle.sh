#!/usr/bin/env bash
# ==============================================================================
# yusei-hypr: Generic Rofi Toggle / Switch Wrapper (RofiToggle.sh)
# ==============================================================================
# Usage: RofiToggle.sh <mode_tag> [rofi args...]
# Toggles off if the same mode_tag is already open; otherwise closes the active
# Rofi menu cleanly (waiting for pidfile release) and execs rofi.
# ==============================================================================

set -u

export PATH="$HOME/.local/bin:$PATH"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$SCRIPT_DIR/rofi-lib.sh" ]]; then
    # shellcheck source=/dev/null
    source "$SCRIPT_DIR/rofi-lib.sh"
elif [[ -f "$HOME/.config/hypr/scripts/rofi-lib.sh" ]]; then
    # shellcheck source=/dev/null
    source "$HOME/.config/hypr/scripts/rofi-lib.sh"
fi

MODE_TAG="${1:-drun}"
if [[ $# -gt 0 ]]; then
    shift
fi

if declare -F rofi_toggle_or_replace >/dev/null 2>&1; then
    rofi_toggle_or_replace "$MODE_TAG"
fi

exec rofi "$@"
