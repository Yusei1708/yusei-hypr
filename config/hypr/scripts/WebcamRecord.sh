#!/usr/bin/env bash
# ==============================================================================
# yusei-hypr: Waybar Webcam Status & Stop Helper (WebcamRecord.sh)
# Reads runtime state emitted by the native Yusei Camera app (dev.yusei.Camera)
# Signal: RTMIN+10 | Supported flags: --waybar, --stop, --status
# ==============================================================================

PID_FILE="/tmp/yusei_webcamrecord.pid"
META_FILE="/tmp/yusei_webcamrecord.file"
PAUSED_FILE="/tmp/yusei_webcamrecord.paused"

signal_waybar() {
    pkill -RTMIN+10 -x waybar >/dev/null 2>&1 || true
}

get_active_ffmpeg_pid() {
    if [ -f "$PID_FILE" ]; then
        local pid cmdline
        pid=$(cat "$PID_FILE" 2>/dev/null || true)
        if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && [ -r "/proc/$pid/cmdline" ]; then
            cmdline=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)
            if [[ "$cmdline" == *"ffmpeg"* ]]; then
                echo "$pid"
                return 0
            fi
        fi
    fi
    return 1
}

get_paused_info() {
    if [ -f "$PAUSED_FILE" ]; then
        local raw app_pid elapsed
        raw=$(cat "$PAUSED_FILE" 2>/dev/null || true)
        app_pid="${raw%%|*}"
        elapsed="${raw#*|}"
        if [ -n "$app_pid" ] && kill -0 "$app_pid" 2>/dev/null; then
            printf '%s|%s\n' "$app_pid" "$elapsed"
            return 0
        fi
    fi
    return 1
}

print_waybar_json() {
    local rec_name=""
    if [ -f "$META_FILE" ]; then
        local rec_file
        rec_file=$(cat "$META_FILE" 2>/dev/null || true)
        [ -n "$rec_file" ] && rec_name=$(basename "$rec_file")
    fi

    local paused_info
    if paused_info=$(get_paused_info 2>/dev/null); then
        local elapsed="${paused_info#*|}"
        local tip="Đang tạm dừng quay webcam"
        [ -n "$elapsed" ] && tip="${tip} (${elapsed})"
        [ -n "$rec_name" ] && tip="${tip}\\n${rec_name}"
        tip="${tip}\\nClick trái: Mở Camera | Click phải: Dừng quay"
        tip=${tip//\"/\\\"}
        printf '{"text":" ⏸","tooltip":"%s","class":"recording","alt":"paused"}\n' "$tip"
        return 0
    fi

    local pid
    if pid=$(get_active_ffmpeg_pid 2>/dev/null); then
        local elapsed
        elapsed=$(ps -o etime= -p "$pid" 2>/dev/null | tr -d '[:space:]' || true)
        local tip="Đang quay webcam"
        [ -n "$elapsed" ] && tip="${tip} (${elapsed})"
        [ -n "$rec_name" ] && tip="${tip}\\n${rec_name}"
        tip="${tip}\\nClick trái: Mở Camera | Click phải: Dừng quay"
        tip=${tip//\"/\\\"}
        printf '{"text":" ●","tooltip":"%s","class":"recording","alt":"recording"}\n' "$tip"
        return 0
    fi

    # Clean stale state files if process is gone
    rm -f "$PID_FILE" "$PAUSED_FILE" 2>/dev/null || true
    printf '{"text":"","tooltip":"","class":"idle"}\n'
}

stop_recording() {
    if command -v yusei-camera >/dev/null 2>&1; then
        yusei-camera --stop-recording >/dev/null 2>&1 || true
        sleep 0.25
    fi

    local pid
    if pid=$(get_active_ffmpeg_pid 2>/dev/null); then
        kill -INT "$pid" 2>/dev/null || true
        local count=0
        while kill -0 "$pid" 2>/dev/null && [ $count -lt 40 ]; do
            sleep 0.1
            count=$((count + 1))
        done
        if kill -0 "$pid" 2>/dev/null; then
            kill -TERM "$pid" 2>/dev/null || true
        fi
    fi

    rm -f "$PID_FILE" "$META_FILE" "$PAUSED_FILE" 2>/dev/null || true
    signal_waybar
}

case "${1:---waybar}" in
    --waybar)
        print_waybar_json
        ;;
    --stop)
        stop_recording
        ;;
    --status)
        if get_paused_info >/dev/null 2>&1 || get_active_ffmpeg_pid >/dev/null 2>&1; then
            exit 0
        fi
        exit 1
        ;;
    -h|--help)
        echo "Usage: $(basename "$0") [--waybar|--stop|--status]"
        ;;
    *)
        echo "Usage: $(basename "$0") [--waybar|--stop|--status]" >&2
        exit 1
        ;;
esac
