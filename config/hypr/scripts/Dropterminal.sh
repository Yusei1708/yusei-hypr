#!/usr/bin/env bash
# ==============================================================================
# yusei-hypr: Dropdown Scratchpad Terminal (Dropterminal.sh)
# Optimized for Hyprland 0.57+ Lua API with smooth easing animation
# ==============================================================================

set -euo pipefail

DEBUG=0
if [[ "${1:-}" == "-d" ]]; then DEBUG=1; shift; fi
TERMINAL=${1:-kitty}
if [[ -z "$TERMINAL" ]]; then TERMINAL=kitty; fi

log() { (( DEBUG )) && printf '[dropdown] %s\n' "$*" >&2 || true; }
dispatch() {
    local out="" rc=0
    out="$(hyprctl dispatch "$1" 2>&1)" || rc=$?
    if [[ $rc -ne 0 || "$out" != ok* ]]; then
        log "dispatch failed ($rc): $out"
        return 1
    fi
}

find_terminal() {
    local clients addr
    clients=$(hyprctl clients -j 2>/dev/null || echo "[]")
    if [[ -s /tmp/dropdown_terminal_addr ]]; then
        addr=$(cut -d' ' -f1 /tmp/dropdown_terminal_addr)
        if jq -e --arg a "$addr" 'any(.[]; .address == $a and ((.class // "" | ascii_downcase) == "kitty-dropterm" or (.class // "" | ascii_downcase) == "kitty"))' <<<"$clients" >/dev/null 2>&1; then
            printf '%s' "$addr"
            return 0
        fi
    fi
    jq -r 'map(select((.class // "" | ascii_downcase) == "kitty-dropterm")) | sort_by(.focusHistoryID) | last | .address // empty' <<<"$clients"
}

active_ws=$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id // empty' || true)
monitor=$(hyprctl monitors -j 2>/dev/null | jq -c 'first(.[] | select(.focused == true))' || true)
[[ -n "$active_ws" && -n "$monitor" && "$monitor" != "null" ]] || { echo 'Không đọc được workspace/monitor đang dùng.' >&2; exit 0; }

special_ws=$(jq -r '.specialWorkspace.name // empty' <<<"$monitor")
if [[ -n "$special_ws" && "$special_ws" != "special:scratchpad" ]]; then
    target_ws="$special_ws"
    is_special=1
else
    target_ws="$active_ws"
    is_special=0
fi

read -r mon_x mon_y mon_w mon_h mon_scale mon_name < <(jq -r '[.x,.y,.width,.height,.scale,.name] | @tsv' <<<"$monitor")
read -r x y width height < <(awk -v x="$mon_x" -v y="$mon_y" -v w="$mon_w" -v h="$mon_h" -v s="$mon_scale" 'BEGIN { if (s <= 0) s=1; w=int(w/s); h=int(h/s); W=int(w*.65); H=int(h*.65); printf "%d %d %d %d\n", int(x+(w-W)/2), int(y+h*.10), W, H }')
start_y=$((y - height - 50))

LAUNCH_CMD="$TERMINAL"
if [[ "$TERMINAL" == "kitty" ]]; then
    LAUNCH_CMD="kitty --class kitty-dropterm"
fi

addr=$(find_terminal || true)
if [[ -z "$addr" ]]; then
    log "Starting $LAUNCH_CMD silently in hidden scratchpad"
    dispatch "hl.dsp.exec_cmd('$LAUNCH_CMD', { workspace = 'special:scratchpad silent', float = true, size = '$width $height', move = '$x $start_y' })"
    for _ in {1..40}; do
        sleep 0.05
        addr=$(find_terminal || true)
        [[ -n "$addr" ]] && break
    done
    [[ -n "$addr" ]] || { echo 'Terminal chưa xuất hiện sau 2 giây.' >&2; exit 0; }
    printf '%s %s\n' "$addr" "$mon_name" > /tmp/dropdown_terminal_addr
fi

client=$(hyprctl clients -j 2>/dev/null | jq -c --arg a "$addr" '.[] | select(.address == $a)' || true)
[[ -n "$client" ]] || { rm -f /tmp/dropdown_terminal_addr; exit 0; }
ws_name=$(jq -r '.workspace.name // ""' <<<"$client")
ws_id=$(jq -r '.workspace.id // empty' <<<"$client")
is_pinned=$(jq -r '.pinned // false' <<<"$client")
window="address:$addr"

is_visible=0
if (( is_special )); then
    [[ "$ws_name" == "$target_ws" ]] && is_visible=1
else
    if [[ "$ws_name" != special:* ]] && [[ "$is_pinned" == "true" || "$ws_id" == "$active_ws" || "$ws_name" == "$active_ws" ]]; then
        is_visible=1
    fi
fi

if (( ! is_visible )); then
    log "Showing Kitty on workspace $target_ws"
    if (( is_special )) && [[ "$is_pinned" == "true" ]]; then
        dispatch "hl.dsp.window.pin({ window = '$window', action = 'off' })"
    fi
    dispatch "hl.dsp.window.resize({ window = '$window', x = $width, y = $height, relative = false })"
    dispatch "hl.dsp.window.move({ window = '$window', x = $x, y = $start_y, relative = false })"
    if (( is_special )); then
        dispatch "hl.dsp.window.move({ window = '$window', workspace = '$target_ws', follow = false })"
        dispatch "hl.dsp.focus({ window = '$window' })"
    else
        dispatch "hl.dsp.window.move({ window = '$window', workspace = '$target_ws', follow = true })"
        dispatch "hl.dsp.window.pin({ window = '$window', action = 'on' })"
    fi
    dispatch "hl.dsp.window.move({ window = '$window', x = $x, y = $y, relative = false })"
else
    log 'Hiding Kitty in the scratchpad'
    geometry=$(hyprctl clients -j 2>/dev/null | jq -r --arg a "$addr" '.[] | select(.address == $a) | "\(.at[0]) \(.at[1]) \(.size[1])"')
    read -r current_x current_y current_height <<<"$geometry"
    end_y=$((current_y - current_height - 50))
    dispatch "hl.dsp.window.move({ window = '$window', x = $current_x, y = $end_y, relative = false })"
    sleep 0.22
    if [[ "$is_pinned" == "true" ]]; then
        dispatch "hl.dsp.window.pin({ window = '$window', action = 'off' })"
    fi
    dispatch "hl.dsp.window.move({ window = '$window', workspace = 'special:scratchpad', follow = false })"
fi
printf '%s %s\n' "$addr" "$mon_name" > /tmp/dropdown_terminal_addr
