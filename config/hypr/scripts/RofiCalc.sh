#!/usr/bin/env bash
# /* ---- 💫 https://github.com/JaKooLit 💫 ---- */
# /* Calculator (using qalculate) and rofi */
# /* Submitted by: https://github.com/JosephArmas */

rofi_theme="$HOME/.config/rofi/config-calc.rasi"

# Toggle or replace active Rofi instance cleanly
# shellcheck source=/dev/null
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/rofi-lib.sh" 2>/dev/null || source "$HOME/.config/hypr/scripts/rofi-lib.sh"
rofi_toggle_or_replace "calc"

# main function

while true; do
    result=$(
        rofi -i -dmenu \
            -config $rofi_theme \
            -mesg "$result      =    $calc_result"
    )

    if [ $? -ne 0 ]; then
        exit
    fi

    if [ -n "$result" ]; then
        calc_result=$(qalc -t -- "$result")
        echo "$calc_result" | wl-copy
    fi
    sleep 0.1
done
