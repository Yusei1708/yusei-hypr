#!/usr/bin/env bash
# ==============================================================================
# yusei-hypr: Safe Pre-Sleep Lock & System Power Action Dispatcher (PowerAction.sh)
# ==============================================================================
# Invoked cleanly by wlogout without escaped JSON quotes.
# Features:
#   - Pre-flight CanSuspend / kernel sleep-state check before locking screen
#   - Actionable desktop notifications (notify-send) on error
#   - Strict fail-closed LockScreen.sh --lock-and-wait prior to systemctl suspend
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOCK_SCRIPT="${YUSEI_POWER_LOCK_SCRIPT:-$SCRIPT_DIR/LockScreen.sh}"
SYS_STATE_FILE="${YUSEI_POWER_SYS_STATE:-/sys/power/state}"
PRELOCK_SETTLE_DELAY="${YUSEI_PRELOCK_SETTLE_DELAY:-0.15}"

usage() {
    cat <<EOF
Usage: $(basename "$0") <ACTION>

Actions:
  suspend     Verify suspend support, lock screen securely, then suspend to RAM/s2idle
  -h, --help  Show this help message
EOF
}

notify_user() {
    local urgency="$1" title="$2" body="$3"
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -u "$urgency" -a "yusei-power" "$title" "$body" >/dev/null 2>&1 || true
    fi
}

query_can_suspend() {
    if [[ -n "${YUSEI_POWER_CAN_SUSPEND:-}" ]]; then
        printf '%s' "$YUSEI_POWER_CAN_SUSPEND"
        return 0
    fi
    if command -v gdbus >/dev/null 2>&1; then
        local raw=""
        raw="$(gdbus call --system \
            --dest org.freedesktop.login1 \
            --object-path /org/freedesktop/login1 \
            --method org.freedesktop.login1.Manager.CanSuspend 2>/dev/null || true)"
        if [[ "$raw" =~ \'([a-zA-Z]+)\' ]]; then
            printf '%s' "${BASH_REMATCH[1]}"
            return 0
        fi
    fi
    if [[ -r "$SYS_STATE_FILE" ]] && grep -qwE 'mem|freeze' "$SYS_STATE_FILE" 2>/dev/null; then
        printf 'yes'
        return 0
    fi
    printf 'unknown'
}

preflight_suspend() {
    local cap=""
    cap="$(query_can_suspend)"
    case "$cap" in
        yes|challenge|unknown)
            if [[ -r "$SYS_STATE_FILE" ]] && ! grep -qwE 'mem|freeze' "$SYS_STATE_FILE" 2>/dev/null; then
                local msg="Kernel không hỗ trợ trạng thái ngủ (mem/freeze) trong $SYS_STATE_FILE."
                echo "Error: $msg" >&2
                notify_user critical "Không thể Suspend" "$msg"
                return 1
            fi
            return 0
            ;;
        no|na)
            local msg="logind từ chối Suspend (CanSuspend=${cap}). Kiểm tra chính sách polkit hoặc Sleep trong sleep.conf."
            echo "Error: $msg" >&2
            notify_user critical "Không thể Suspend" "$msg"
            return 1
            ;;
    esac
    return 0
}

ACTION="${1:-}"
case "$ACTION" in
    -h|--help)
        usage
        exit 0
        ;;
    suspend)
        preflight_suspend || exit 1
        ;;
    "")
        echo "Error: Missing power action." >&2
        usage >&2
        exit 2
        ;;
    *)
        echo "Error: Unknown action '$ACTION'." >&2
        usage >&2
        exit 2
        ;;
esac

if [[ "$PRELOCK_SETTLE_DELAY" != "0" && "$PRELOCK_SETTLE_DELAY" != "0.0" ]]; then
    sleep "$PRELOCK_SETTLE_DELAY"
fi

if [[ ! -x "$LOCK_SCRIPT" ]]; then
    msg="Không tìm thấy script khóa màn hình khả dụng tại: $LOCK_SCRIPT"
    echo "Error: $msg" >&2
    notify_user critical "Lỗi khóa màn hình" "$msg"
    exit 1
fi

if ! "$LOCK_SCRIPT" --lock-and-wait; then
    msg="Không thể khởi chạy hyprlock; hủy lệnh suspend để tránh bỏ qua màn hình khóa."
    echo "Error: $msg" >&2
    notify_user critical "Hủy suspend do lỗi khóa màn hình" "$msg"
    exit 1
fi

sys_err=""
if ! sys_err="$(systemctl suspend 2>&1)"; then
    msg="systemctl suspend thất bại: ${sys_err:-unknown error}"
    echo "Error: $msg" >&2
    notify_user critical "Lỗi thực thi suspend" "$msg"
    exit 1
fi
