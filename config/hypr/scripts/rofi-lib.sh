#!/usr/bin/env bash
# ==============================================================================
# yusei-hypr: Shared Rofi Process Lifecycle & Toggle Helper (rofi-lib.sh)
# ==============================================================================
# Prevents /run/user/$UID/rofi.pid flock() races when toggling or switching
# between Rofi menus by ensuring any active Rofi instance exits cleanly before
# launching a new one.
# ==============================================================================

ROFI_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
ROFI_MODE_FILE="${ROFI_RUNTIME_DIR}/yusei-rofi.mode"
ROFI_PID_FILE="${ROFI_RUNTIME_DIR}/rofi.pid"

rofi_is_running() {
    pgrep -u "$(id -u)" -x rofi >/dev/null 2>&1
}

rofi_stop_and_wait() {
    local uid
    uid="$(id -u)"

    if rofi_is_running; then
        pkill -u "$uid" -x rofi >/dev/null 2>&1 || true
        local i
        for ((i = 0; i < 25; i++)); do
            rofi_is_running || break
            sleep 0.02
        done
        if rofi_is_running; then
            pkill -9 -u "$uid" -x rofi >/dev/null 2>&1 || true
            for ((i = 0; i < 10; i++)); do
                rofi_is_running || break
                sleep 0.02
            done
        fi
    fi

    rm -f "$ROFI_MODE_FILE" 2>/dev/null || true
}

rofi_toggle_or_replace() {
    local mode_tag="${1:-drun}"
    local active_mode=""

    if rofi_is_running; then
        if [[ -f "$ROFI_MODE_FILE" ]]; then
            active_mode="$(cat "$ROFI_MODE_FILE" 2>/dev/null || true)"
        fi
        rofi_stop_and_wait
        if [[ "$active_mode" == "$mode_tag" ]]; then
            exit 0
        fi
    fi

    mkdir -p "$ROFI_RUNTIME_DIR" 2>/dev/null || true
    printf '%s' "$mode_tag" > "$ROFI_MODE_FILE" 2>/dev/null || true
    return 0
}
