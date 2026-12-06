#!/usr/bin/env bash
# ==============================================================================
# yusei-hypr: Animated Window Border Color Cycling (RainbowBorders.sh)
# Architecture: hyprctl IPC Active Border Updater | Wallust Dynamic Palette
# Modes: "wallust_random", "rainbow", "gradient_flow"
# ==============================================================================

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    echo "Usage: $(basename "$0")"
    echo "Cycles window active borders through animated gradients using Wallust dynamic colors."
    exit 0
fi

# Possible values: "wallust_random", "rainbow", "gradient_flow"
EFFECT_TYPE="${EFFECT_TYPE:-gradient_flow}"


WALLUST_COLORS_SOURCE="$HOME/.config/hypr/wallust/wallust-hyprland.conf"

WALLUST_COLORS=()

# ---------- LOAD WALLUST COLORS ----------
if [[ "$EFFECT_TYPE" == "wallust_random" || "$EFFECT_TYPE" == "gradient_flow" ]]; then
    # Accept hex (0xffRRGGBB, #RRGGBB, rgb(RRGGBB)) or rgb(r,g,b) and normalize to 0xffRRGGBB
    if [[ -f "$WALLUST_COLORS_SOURCE" ]]; then
        mapfile -t WALLUST_COLORS < <(
            grep -E '^\$color[0-9]+' "$WALLUST_COLORS_SOURCE" | awk '
            function hex2(s){ return (length(s)==6 ? "0xff"s : ""); }
            function rgb2(r,g,b){ return sprintf("0xff%02x%02x%02x", r, g, b); }
            {
                if (match($0, /0x([0-9a-fA-F]{8})/, m)) { print "0x" m[1]; next }
                if (match($0, /#([0-9a-fA-F]{6})/, m))  { print hex2(m[1]); next }
                if (match($0, /rgb\([ ]*([0-9a-fA-F]{6})[ ]*\)/, m)) { print hex2(m[1]); next }
                if (match($0, /rgb\([ ]*([0-9]+),[ ]*([0-9]+),[ ]*([0-9]+)[ ]*\)/, m)) {
                    print rgb2(m[1], m[2], m[3]); next
                }
            }'
        )
    fi

    if (( ${#WALLUST_COLORS[@]} == 0 )); then
        # If wallust colors can't be loaded, fall back to random_hex
        EFFECT_TYPE="rainbow"
    fi
fi

# ---------- RANDOM WALLUST COLORS ----------
function wallust_random() {
    echo "${WALLUST_COLORS[RANDOM % ${#WALLUST_COLORS[@]}]}"
}

# ---------- RAINBOW COLORS ----------
function random_hex() {
    echo "0xff$(openssl rand -hex 3)"
}

# ---------- FLOW MODE ----------
BASE_COLOR="${WALLUST_COLORS[10]}"
GRAD1_COLOR="${WALLUST_COLORS[14]}"
GRAD2_COLOR="${WALLUST_COLORS[13]}"
GLOW_COLOR="${WALLUST_COLORS[15]}"

MAX_POS=10
GLOW_POS=0

function gradient_flow_color() {
    local pos=$1
    local d=$(( pos - GLOW_POS ))

    # wrap distance (-9..9)
    if (( d >  MAX_POS/2 )); then d=$((d - MAX_POS)); fi
    if (( d < -MAX_POS/2 )); then d=$((d + MAX_POS)); fi

    case "${d#-}" in
        0) echo "$GLOW_COLOR" ;;
        1) echo "$GRAD1_COLOR" ;;
        2) echo "$GRAD2_COLOR" ;;
        *) echo "$BASE_COLOR" ;;
    esac

    if (( pos == MAX_POS - 1 )); then
        GLOW_POS=$(( (GLOW_POS + 1) % MAX_POS ))
    fi
}

# ---------- Main function ---------- 

function get_color() {
    if [[ "$EFFECT_TYPE" == "wallust_random" && ${#WALLUST_COLORS[@]} -gt 0 ]]; then
        wallust_random
    elif [[ "$EFFECT_TYPE" == "gradient_flow" && ${#WALLUST_COLORS[@]} -ge 16 ]]; then
        gradient_flow_color "$1"
    else
        random_hex
    fi
}

# border effect for ACTIVE window
C0="$(get_color 0)"
C1="$(get_color 1)"
C2="$(get_color 2)"
C3="$(get_color 3)"
C4="$(get_color 4)"
C5="$(get_color 5)"
C6="$(get_color 6)"
C7="$(get_color 7)"
C8="$(get_color 8)"
C9="$(get_color 9)"
BORDER_STR="${C0} ${C1} ${C2} ${C3} ${C4} ${C5} ${C6} ${C7} ${C8} ${C9} 270deg"
LUA_COLORS="\"${C0}\", \"${C1}\", \"${C2}\", \"${C3}\", \"${C4}\", \"${C5}\", \"${C6}\", \"${C7}\", \"${C8}\", \"${C9}\""
eval_out="$(hyprctl eval "hl.config({ general = { col = { active_border = { colors = { ${LUA_COLORS} }, angle = 270 } } } })" 2>&1 || true)"
if [[ "$eval_out" != ok* ]]; then
    hyprctl keyword general:col.active_border ${BORDER_STR} >/dev/null 2>&1 || true
fi

# border effect for INACTIVE windows
#hyprctl keyword general:col.inactive_border $(get_color 0) $(get_color 1) $(get_color 2) $(get_color 3) $(get_color 4) $(get_color 5) $(get_color 6) $(get_color 7) $(get_color 8) $(get_color 9) 270deg