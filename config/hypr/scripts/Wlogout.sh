#!/usr/bin/env bash
# ==============================================================================
# yusei-hypr: Session Power Menu & Lock Screen Launcher (Wlogout.sh)
# Architecture: Resolution-Aware Dynamic Padding | 5-Button Single-Row wlogout
# ==============================================================================

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    echo "Usage: $(basename "$0")"
    echo "Opens the 5-button wlogout session power menu, scaled to the focused monitor."
    exit 0
fi

# Toggle closed if already open
if pgrep -x "wlogout" >/dev/null; then
    pkill -x "wlogout"
    exit 0
fi

# Detect monitor logical height and scaling factor
resolution="$(hyprctl -j monitors 2>/dev/null | jq -r '.[] | select(.focused==true) | .height / .scale' 2>/dev/null | awk -F'.' '{print $1}')"
hypr_scale="$(hyprctl -j monitors 2>/dev/null | jq -r '.[] | select(.focused==true) | .scale' 2>/dev/null || echo "1")"

if [[ -n "$resolution" && "$resolution" =~ ^[0-9]+$ && "$resolution" -ge 720 ]]; then
    ref=720 v_base=50 h_base=40
    if ((resolution >= 2160)); then
        ref=2160 v_base=600 h_base=240
    elif ((resolution >= 1600)); then
        ref=1600 v_base=400 h_base=180
    elif ((resolution >= 1440)); then
        ref=1440 v_base=400 h_base=160
    elif ((resolution >= 1080)); then
        ref=1080 v_base=200 h_base=100
    fi
    V_val="$(awk "BEGIN {printf \"%.0f\", $v_base * $ref * ${hypr_scale:-1} / $resolution}")"
    H_val="$(awk "BEGIN {printf \"%.0f\", $h_base * $ref * ${hypr_scale:-1} / $resolution}")"
    wlogout --protocol layer-shell -b 5 -T "$V_val" -B "$V_val" -L "$H_val" -R "$H_val" &
else
    wlogout -b 5 &
fi
