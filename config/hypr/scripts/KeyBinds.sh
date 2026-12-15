#!/usr/bin/env bash
# /* ---- 💫 https://github.com/JaKooLit 💫 ---- */  ##
# searchable enabled keybinds using rofi (supports bindd descriptions)

# kill yad to not interfere with this binds
pkill yad || true

# Toggle or replace active Rofi instance cleanly
# shellcheck source=/dev/null
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/rofi-lib.sh" 2>/dev/null || source "$HOME/.config/hypr/scripts/rofi-lib.sh"
rofi_toggle_or_replace "keybinds"

# define the config files
rofi_theme="$HOME/.config/rofi/config-keybinds.rasi"
msg='☣️ NOTE ☣️: Clicking with Mouse or Pressing ENTER will have NO function'

# collect raw bind lines from active entrypoint (Lua vs Legacy)
files=()
if [[ -f "$HOME/.config/hypr/hyprland.lua" ]]; then
    for kconf in "$HOME/.config/hypr/hyprland.lua" \
                 "$HOME/.config/hypr/userprefs.lua"; do
        [[ -f "$kconf" ]] && files+=("$kconf")
    done
else
    for kconf in "$HOME/.config/hypr/keybinds.conf" \
                 "$HOME/.config/hypr/legacy/keybinds.conf" \
                 "$HOME/.config/hypr/Laptops.conf" \
                 "$HOME/.config/hypr/UserConfigs/Laptops.conf" \
                 "$HOME/.config/hypr/UserConfigs/UserKeybinds.conf"; do
        [[ -f "$kconf" ]] && files+=("$kconf")
    done
fi

# Resilient fallback if custom Rofi theme is missing
rofi_args=(-dmenu -i -mesg "$msg")
[[ -f "$rofi_theme" ]] && rofi_args+=(-config "$rofi_theme")

# Parse binds using the python script for speed
parser_script="$(dirname "$0")/keybinds_parser.py"
[[ ! -f "$parser_script" ]] && parser_script="$HOME/.config/hypr/scripts/keybinds_parser.py"

display_keybinds=$("$parser_script" "${files[@]}" 2>/dev/null || true)

# Check for suggestions file created by python script
if [[ -f "/tmp/hypr_keybind_suggestions_file" ]]; then
  suggestions_file=$(cat "/tmp/hypr_keybind_suggestions_file")
  rm "/tmp/hypr_keybind_suggestions_file"
  if [[ -n "$suggestions_file" && -f "$suggestions_file" ]]; then
     count=$(wc -l < "$suggestions_file")
     msg="$msg | Overrides missing unbind: $count (suggestions: $suggestions_file)"
  fi
fi

# use rofi to display the keybinds
printf '%s\n' "$display_keybinds" | rofi "${rofi_args[@]}"
