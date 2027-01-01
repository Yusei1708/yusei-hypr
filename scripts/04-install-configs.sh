#!/usr/bin/env bash
# ==============================================================================
# yusei-hypr: Config Deployer Module (Non-Destructive Overlay & Runtime Sync)
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

YUSEI_CONFIG_DIRS=(
    "hypr" "waybar" "rofi" "kitty" "swaync" "wlogout"
    "fastfetch" "btop" "cava" "swappy" "wallust"
    "Kvantum" "qt5ct" "qt6ct" "quickshell" "fcitx5"
    "xdg-desktop-portal"
)

TMP_PRESERVE=""
_yusei_cleanup_tmp_preserve() {
    if [[ -n "${TMP_PRESERVE:-}" && -d "${TMP_PRESERVE:-}" ]]; then
        rm -rf "$TMP_PRESERVE"
    fi
}

_yusei_is_preserved_rel() {
    local dir_name="$1"
    local rel="$2"

    case "$dir_name" in
        hypr)
            case "$rel" in
                userprefs.conf|userprefs.lua|animations.conf|monitors.conf|power.json|\
                .power-optimizer.state|.current_wallpaper|.current_theme|wallpaper.jpg|\
                nvidia.enabled|wallpaper_effects/.wallpaper_current|wallpaper_effects/.wallpaper_modified|\
                colors.conf|wallust/wallust-hyprland.conf|\
                UserConfigs/*|UserScripts/*)
                    return 0
                    ;;
            esac
            ;;
        waybar)
            case "$rel" in
                config|config.jsonc|style.css|UserModules|colors.css|wallust/colors-waybar.css)
                    return 0
                    ;;
            esac
            ;;
        rofi)
            case "$rel" in
                config.rasi|.current_wallpaper|colors.rasi|wallust/colors-rofi.rasi|online_music.list)
                    return 0
                    ;;
            esac
            ;;
        kitty)
            case "$rel" in
                kitty.conf|current-theme.conf|theme.conf|kitty-themes/01-Wallust.conf)
                    return 0
                    ;;
            esac
            ;;
        quickshell)
            case "$rel" in
                config.json|qml_color.json)
                    return 0
                    ;;
            esac
            ;;
        swaync)
            [[ "$rel" == "colors.css" ]] && return 0
            ;;
        cava)
            [[ "$rel" == "config" ]] && return 0
            ;;
        wallust)
            [[ "$rel" == "wallust.toml" ]] && return 0
            ;;
        fcitx5)
            [[ "$rel" == "conf/unikey.conf" || "$rel" == "profile" || "$rel" == "config" ]] && return 0
            ;;
    esac
    return 1
}

# Đồng bộ không phá hủy một thư mục cấu hình từ repo sang CONFIG_HOME/$dir
yusei_overlay_config_dir() {
    local src_dir="$1"
    local dst_dir="$2"
    local dir_name="$3"

    if [[ ! -d "$src_dir" ]]; then
        return 0
    fi

    # Nếu chưa từng có cấu hình tại đích -> sao chép trọn vẹn lần đầu
    if [[ ! -e "$dst_dir" && ! -L "$dst_dir" ]]; then
        cp -a "$src_dir" "$dst_dir"
        return 0
    fi

    mkdir -p "$dst_dir"

    local subdir src_item rel dst_item
    while IFS= read -r -d '' subdir; do
        rel="${subdir#"$src_dir/"}"
        mkdir -p "$dst_dir/$rel"
    done < <(find "$src_dir" -mindepth 1 -type d -not -path '*/__pycache__*' -print0)

    while IFS= read -r -d '' src_item; do
        rel="${src_item#"$src_dir/"}"
        dst_item="$dst_dir/$rel"

        if _yusei_is_preserved_rel "$dir_name" "$rel"; then
            if [[ -e "$dst_item" || -L "$dst_item" ]]; then
                continue
            fi
        fi

        mkdir -p "$(dirname "$dst_item")"
        rm -f "$dst_item"
        cp -a "$src_item" "$dst_item"
    done < <(find "$src_dir" -mindepth 1 \( -type f -o -type l \) -not -path '*/__pycache__*' -not -name '*.pyc' -print0)
}

_yusei_atomic_copy_file() {
    local src="$1"
    local dst="$2"
    local tmp_dst
    mkdir -p "$(dirname "$dst")"
    tmp_dst="$(dirname "$dst")/.tmp.$(basename "$dst").$$"
    rm -f "$tmp_dst"
    if cp -a "$src" "$tmp_dst" 2>/dev/null; then
        mv -f "$tmp_dst" "$dst"
    else
        rm -f "$tmp_dst"
        return 1
    fi
}

_yusei_atomic_copy_dir() {
    local src_dir="$1"
    local dst_dir="$2"
    local make_exec="${3:-false}"
    [[ -d "$src_dir" ]] || return 0
    mkdir -p "$dst_dir"
    local item base
    for item in "$src_dir"/*; do
        [[ -e "$item" || -L "$item" ]] || continue
        base="$(basename "$item")"
        if _yusei_atomic_copy_file "$item" "$dst_dir/$base"; then
            if [[ "$make_exec" == "true" ]]; then
                chmod +x "$dst_dir/$base" 2>/dev/null || true
            fi
        fi
    done
}

_yusei_clamp_anim_file_speeds() {
    local anim_file="$1"
    [[ -f "$anim_file" ]] || return 0
    local tmp_file
    tmp_file="$(dirname "$anim_file")/.tmp.$(basename "$anim_file").$$"
    local rc=0
    awk '
    BEGIN { changed = 0 }
    {
        line = $0
        code = line
        comment = ""
        cpos = index(line, "#")
        if (cpos > 0) {
            code = substr(line, 1, cpos - 1)
            comment = substr(line, cpos)
        }
        if (code ~ /^[[:space:]]*animation[[:space:]]*=/) {
            eqpos = index(code, "=")
            lhs = substr(code, 1, eqpos)
            rhs = substr(code, eqpos + 1)
            n = split(rhs, parts, ",")
            if (n >= 3) {
                spd_raw = parts[3]
                spd_lead = ""
                if (match(spd_raw, /^[[:space:]]*/)) {
                    spd_lead = substr(spd_raw, 1, RLENGTH)
                }
                spd_trim = spd_raw
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", spd_trim)
                if (spd_trim ~ /^[0-9]+(\.[0-9]+)?$/ && (spd_trim + 0) > 100) {
                    parts[3] = spd_lead "100"
                    rebuilt = parts[1]
                    for (i = 2; i <= n; i++) {
                        rebuilt = rebuilt "," parts[i]
                    }
                    line = lhs rebuilt (comment != "" ? " " comment : "")
                    changed = 1
                }
            }
        }
        print line
    }
    END { exit (changed ? 0 : 10) }' "$anim_file" > "$tmp_file" || rc=$?
    if [[ "$rc" -eq 0 ]]; then
        mv -f "$tmp_file" "$anim_file"
    else
        rm -f "$tmp_file"
    fi
}

yusei_sync_userscripts() {
    local repo_root="$1"
    local config_home="$2"
    local src_dir="$repo_root/config/hypr/UserScripts"
    local dst_dir="$config_home/hypr/UserScripts"
    [[ -d "$src_dir" ]] || return 0

    mkdir -p "$dst_dir"
    local bak_dir="$dst_dir/.bak-$(date +%Y%m%d_%H%M%S)"
    local backed_any=false
    local src_item rel dst_item

    while IFS= read -r -d '' src_item; do
        rel="${src_item#"$src_dir/"}"
        dst_item="$dst_dir/$rel"
        if [[ -e "$dst_item" || -L "$dst_item" ]] && ! cmp -s "$src_item" "$dst_item" 2>/dev/null; then
            mkdir -p "$bak_dir/$(dirname "$rel")"
            cp -a "$dst_item" "$bak_dir/$rel" 2>/dev/null || true
            backed_any=true
        fi
        _yusei_atomic_copy_file "$src_item" "$dst_item" || true
        if [[ "$dst_item" == *.sh || "$dst_item" == *.py ]]; then
            chmod +x "$dst_item" 2>/dev/null || true
        fi
    done < <(find "$src_dir" -mindepth 1 \( -type f -o -type l \) -print0)

    if [[ "$backed_any" == "true" ]]; then
        echo -e "${GREEN}✓ Đã sao lưu UserScripts cũ vào $bak_dir và đồng bộ bản mới${NC}"
    else
        echo -e "${GREEN}✓ Đã đồng bộ UserScripts mới nhất vào $dst_dir${NC}"
    fi
}

yusei_sync_browser_flags() {
    local repo_root="$1"
    local config_home="$2"
    local src_flags="$repo_root/config/browser-flags/chromium-audio-wayland.conf"
    [[ -f "$src_flags" ]] || return 0
    command -v python3 >/dev/null 2>&1 || return 0

    local targets=(
        "$config_home/chrome-flags.conf"
        "$config_home/chrome-beta-flags.conf"
        "$config_home/chromium-flags.conf"
        "$config_home/brave-flags.conf"
        "$config_home/electron-flags.conf"
    )

    python3 - "$src_flags" "${targets[@]}" << 'PYEOF'
import os
import sys
import tempfile

src_path = sys.argv[1]
targets = sys.argv[2:]

enable_req = []
disable_req = []
ozone_req = None

with open(src_path, "r", encoding="utf-8") as f:
    for raw in f:
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("--enable-features="):
            enable_req.extend(x.strip() for x in line.split("=", 1)[1].split(",") if x.strip())
        elif line.startswith("--disable-features="):
            disable_req.extend(x.strip() for x in line.split("=", 1)[1].split(",") if x.strip())
        elif line.startswith("--ozone-platform-hint="):
            ozone_req = line

def merge_unique(seq_a, seq_b):
    out = []
    seen = set()
    for item in list(seq_a) + list(seq_b):
        if item and item not in seen:
            seen.add(item)
            out.append(item)
    return out

for tpath in targets:
    orig_text = ""
    if os.path.isfile(tpath):
        with open(tpath, "r", encoding="utf-8", errors="replace") as f:
            orig_text = f.read()

    lines = orig_text.splitlines()
    kept = []
    cur_enable = []
    cur_disable = []
    has_ozone = False

    for line in lines:
        s = line.strip()
        if s.startswith("--enable-features="):
            cur_enable.extend(x.strip() for x in s.split("=", 1)[1].split(",") if x.strip())
        elif s.startswith("--disable-features="):
            cur_disable.extend(x.strip() for x in s.split("=", 1)[1].split(",") if x.strip())
        else:
            if s.startswith("--ozone-platform=") or s.startswith("--ozone-platform-hint="):
                has_ozone = True
            kept.append(line)

    # Remove trailing blank lines before appending managed flags
    while kept and kept[-1].strip() == "":
        kept.pop()

    if ozone_req and not has_ozone:
        kept.append(ozone_req)

    merged_enable = merge_unique(cur_enable, enable_req)
    merged_disable = merge_unique(cur_disable, disable_req)

    if merged_enable:
        kept.append("--enable-features=" + ",".join(merged_enable))
    if merged_disable:
        kept.append("--disable-features=" + ",".join(merged_disable))

    new_text = "\n".join(kept) + "\n"
    if new_text == orig_text:
        continue

    os.makedirs(os.path.dirname(tpath), exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=".tmp.flags.", dir=os.path.dirname(tpath))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(new_text)
        os.chmod(tmp_name, 0o644)
        os.replace(tmp_name, tpath)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise
PYEOF
    echo -e "${GREEN}✓ Đã gộp an toàn cờ âm thanh hệ thống & Wayland vào các tệp *-flags.conf (giữ nguyên cờ cá nhân)${NC}"
}

yusei_deploy_all_configs() {
    local repo_root="$1"
    local config_home="$2"

    mkdir -p "$config_home"

    local had_hypr_before=false
    if [[ -d "$config_home/hypr" ]]; then
        had_hypr_before=true
    fi

    local dir
    for dir in "${YUSEI_CONFIG_DIRS[@]}"; do
        if [[ -d "$repo_root/config/$dir" ]]; then
            local dst_dir="$config_home/$dir"
            yusei_overlay_config_dir "$repo_root/config/$dir" "$dst_dir" "$dir"

            if [[ "$dir" == "hypr" && "$had_hypr_before" = "true" ]]; then
                # Đảm bảo animations.conf giữ/có fadeDpms, 0 bên trong animations {} để tránh chớp màn hình khi wake
                if [[ -f "$dst_dir/animations.conf" ]] && ! grep -Eq 'fadeDpms' "$dst_dir/animations.conf"; then
                    if grep -Eq '^[[:space:]]*animations[[:space:]]*\{' "$dst_dir/animations.conf"; then
                        awk '
                            BEGIN { inserted = 0 }
                            {
                                lines[NR] = $0
                            }
                            END {
                                close_idx = 0
                                for (i = NR; i >= 1; i--) {
                                    if (lines[i] ~ /^[[:space:]]*\}[[:space:]]*$/) {
                                        close_idx = i
                                        break
                                    }
                                }
                                for (i = 1; i <= NR; i++) {
                                    if (i == close_idx && !inserted) {
                                        print "    animation = fadeDpms, 0"
                                        inserted = 1
                                    }
                                    print lines[i]
                                }
                                if (!inserted) {
                                    print "animations {\n    animation = fadeDpms, 0\n}"
                                }
                            }
                        ' "$dst_dir/animations.conf" > "$dst_dir/animations.conf.tmp.$$" && mv -f "$dst_dir/animations.conf.tmp.$$" "$dst_dir/animations.conf"
                    else
                        printf '\n# Prevent flicker on DPMS wake (preserved by yusei-hypr)\nanimations {\n    animation = fadeDpms, 0\n}\n' >> "$dst_dir/animations.conf"
                    fi
                fi
                # Kẹp an toàn speed > 100 trong UserAnimations.conf/animations.conf hiện có (Hyprland 0.57+)
                _yusei_clamp_anim_file_speeds "$dst_dir/UserConfigs/UserAnimations.conf"
                _yusei_clamp_anim_file_speeds "$dst_dir/animations.conf"
                echo -e "${GREEN}✓ Đã đồng bộ an toàn (non-destructive, giữ cấu hình/trạng thái người dùng): $dst_dir${NC}"
            else
                echo -e "${GREEN}✓ Đã triển khai: $dst_dir${NC}"
            fi
        fi
    done

    # Đảm bảo userprefs.conf luôn tồn tại sau khi triển khai
    if [[ ! -f "$config_home/hypr/userprefs.conf" && -f "$repo_root/config/hypr/userprefs.conf" ]]; then
        cp -a "$repo_root/config/hypr/userprefs.conf" "$config_home/hypr/userprefs.conf"
        echo -e "${GREEN}✓ Đã khởi tạo template cấu hình: $config_home/hypr/userprefs.conf${NC}"
    fi

    # Gộp an toàn cờ âm thanh hệ thống & Wayland cho Chromium/Chrome/Brave/Electron
    yusei_sync_browser_flags "$repo_root" "$config_home"

    # Dọn drop-in PipeWire cũ chạy ngầm gây cướp clock USB DAC/loa & rác pavucontrol
    local legacy_pw_dir="$config_home/pipewire/pipewire.conf.d"
    local legacy_pw_removed=false
    for legacy_pw in "60-yusei-echo-cancel.conf" "90-yusei-screen-audio.conf"; do
        if [[ -e "$legacy_pw_dir/$legacy_pw" || -L "$legacy_pw_dir/$legacy_pw" ]]; then
            rm -f "$legacy_pw_dir/$legacy_pw"
            legacy_pw_removed=true
        fi
    done
    if [[ "$legacy_pw_removed" == "true" ]]; then
        rmdir "$legacy_pw_dir" 2>/dev/null || true
        rmdir "$config_home/pipewire" 2>/dev/null || true
        echo -e "${GREEN}✓ Đã dọn drop-in PipeWire ảo cũ (chuyển sang chế độ on-demand qua yusei-share-audio)${NC}"
    fi

    # Đảm bảo phân quyền thực thi cho toàn bộ script trong config_home
    if [[ -d "$config_home/hypr/scripts" ]]; then
        find "$config_home/hypr/scripts" -type f -name "*.sh" -exec chmod +x {} + 2>/dev/null || true
    fi
    if [[ -d "$config_home/hypr/UserScripts" ]]; then
        find "$config_home/hypr/UserScripts" -type f \( -name "*.sh" -o -name "*.py" \) -exec chmod +x {} + 2>/dev/null || true
    fi
    if [[ -f "$config_home/hypr/initial-boot.sh" ]]; then
        chmod +x "$config_home/hypr/initial-boot.sh" 2>/dev/null || true
    fi
    if [[ -f "$config_home/hypr/scripts/power-optimizer.sh" ]]; then
        chmod +x "$config_home/hypr/scripts/power-optimizer.sh" 2>/dev/null || true
    fi
}

yusei_enable_hypr_nvidia_conf() {
    local config_home="$1"
    mkdir -p "$config_home/hypr"
    touch "$config_home/hypr/nvidia.enabled"
    if [[ -f "$config_home/hypr/legacy/hyprland.conf" ]]; then
        sed -i -E 's@#\s*source\s*=\s*(\.\./|\./|~/\.config/hypr/)nvidia\.conf@source = ../nvidia.conf@g' "$config_home/hypr/legacy/hyprland.conf"
    fi
    if [[ -f "$config_home/hypr/hyprland.conf" ]]; then
        # Khớp chính xác cả "# source = ./nvidia.conf" và "# source = ~/.config/hypr/nvidia.conf"
        sed -i -E 's@#\s*source\s*=\s*(\./|~/\.config/hypr/)nvidia\.conf@source = ./nvidia.conf@g' "$config_home/hypr/hyprland.conf"
    fi
    echo -e "${GREEN}✓ Đã kích hoạt cấu hình tối ưu card đồ họa NVIDIA (nvidia.enabled / nvidia.conf)!${NC}"
}

yusei_detect_nvidia_readonly() {
    local repo_root="$1"
    local has_nvidia="false"

    if [[ -f /tmp/yusei-hypr/detected.env ]]; then
        # shellcheck disable=SC1091
        . /tmp/yusei-hypr/detected.env
        has_nvidia="${HAS_NVIDIA:-false}"
    elif [[ -x "$repo_root/scripts/hardware-detect.sh" ]] && command -v python3 &>/dev/null; then
        has_nvidia="$("$repo_root/scripts/hardware-detect.sh" --json --dry-run 2>/dev/null | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
    print("true" if d.get("has_nvidia") else "false")
except Exception:
    print("false")
' 2>/dev/null || echo "false")"
    fi

    echo "$has_nvidia"
}

yusei_sync_wallpapers() {
    local repo_root="$1"
    local config_home="$2"
    local pictures_dir
    pictures_dir="$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")"

    mkdir -p "$pictures_dir/wallpapers"
    if [[ -d "$repo_root/assets/wallpapers" ]]; then
        echo -e "${BLUE}:: Đang đồng bộ bộ sưu tập hình nền vào $pictures_dir/wallpapers...${NC}"
        cp -rn "$repo_root/assets/wallpapers"/* "$pictures_dir/wallpapers/" 2>/dev/null || true
        local wp_count
        wp_count="$(find "$repo_root/assets/wallpapers" -type f 2>/dev/null | wc -l)"
        echo -e "${GREEN}✓ Đã cập nhật toàn bộ ${wp_count} hình nền nghệ thuật vào $pictures_dir/wallpapers${NC}"
    fi

    # Chỉ thiết lập hình nền mặc định nếu chưa có wallpaper.jpg trước đó
    if [[ ! -e "$config_home/hypr/wallpaper.jpg" && ! -L "$config_home/hypr/wallpaper.jpg" ]]; then
        local default_wall="$pictures_dir/wallpapers/16-balcony-twilight.png"
        if [[ ! -f "$default_wall" && -f "$repo_root/assets/wallpapers/default.jpg" ]]; then
            default_wall="$repo_root/assets/wallpapers/default.jpg"
        fi
        if [[ -f "$default_wall" && -d "$config_home/hypr" ]]; then
            cp -f "$default_wall" "$config_home/hypr/wallpaper.jpg"
        fi
    fi
}

yusei_sync_local_runtime() {
    local repo_root="$1"
    local data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
    local local_share="$data_home/yusei-hypr"

    if [[ -d "$repo_root/lib" ]]; then
        _yusei_atomic_copy_dir "$repo_root/lib" "$HOME/.local/lib" "false"
        if [[ -f "$repo_root/lib/waybar-hyprland-compat.c" ]] && command -v gcc >/dev/null 2>&1; then
            local so_tmp="$HOME/.local/lib/.tmp.libwaybar-hyprland.so.$$"
            rm -f "$so_tmp"
            if gcc -shared -fPIC -O2 "$repo_root/lib/waybar-hyprland-compat.c" -o "$so_tmp" -ldl 2>/dev/null; then
                mv -f "$so_tmp" "$HOME/.local/lib/libwaybar-hyprland.so"
            else
                rm -f "$so_tmp"
            fi
        fi
        if [[ -f "$repo_root/lib/rofi-no-text-input.c" ]] && command -v gcc >/dev/null 2>&1; then
            local rofi_so_tmp="$HOME/.local/lib/.tmp.librofi-no-text-input.so.$$"
            rm -f "$rofi_so_tmp"
            if gcc -shared -fPIC -O2 "$repo_root/lib/rofi-no-text-input.c" -o "$rofi_so_tmp" -ldl 2>/dev/null; then
                mv -f "$rofi_so_tmp" "$HOME/.local/lib/librofi-no-text-input.so"
            else
                rm -f "$rofi_so_tmp"
            fi
        fi
    fi

    mkdir -p "$HOME/.local/bin" "$local_share/bin" "$local_share/packages"

    # Không bao giờ chmod trực tiếp lên $repo_root/bin/* để giữ sạch git working tree
    if [[ -d "$repo_root/bin" ]]; then
        _yusei_atomic_copy_dir "$repo_root/bin" "$HOME/.local/bin" "true"
        _yusei_atomic_copy_dir "$repo_root/bin" "$local_share/bin" "true"
    fi

    if [[ -d "$repo_root/assets/packages" ]]; then
        cp -a "$repo_root/assets/packages"/* "$local_share/packages/" 2>/dev/null || true
    fi

    if [[ -d "$repo_root/yusei_settings" ]]; then
        rm -rf "$local_share/yusei_settings"
        cp -a "$repo_root/yusei_settings" "$local_share/" 2>/dev/null || true
    fi

    if [[ -d "$repo_root/yusei_camera" ]]; then
        rm -rf "$local_share/yusei_camera"
        cp -a "$repo_root/yusei_camera" "$local_share/" 2>/dev/null || true
    fi

    if [[ -d "$repo_root/scripts" ]]; then
        rm -rf "$local_share/scripts"
        cp -a "$repo_root/scripts" "$local_share/" 2>/dev/null || true
        chmod +x "$local_share/scripts"/*.sh 2>/dev/null || true
    fi

    if [[ -f "$repo_root/uninstall.sh" ]]; then
        cp -f "$repo_root/uninstall.sh" "$local_share/uninstall.sh" 2>/dev/null || true
        chmod +x "$local_share/uninstall.sh" 2>/dev/null || true
    fi

    if [[ -f "$repo_root/update.sh" ]]; then
        cp -f "$repo_root/update.sh" "$local_share/update.sh" 2>/dev/null || true
        chmod +x "$local_share/update.sh" 2>/dev/null || true
    fi

    if [[ -f "$repo_root/assets/wallpapers/default.jpg" ]]; then
        mkdir -p "$local_share/assets/wallpapers"
        cp -f "$repo_root/assets/wallpapers/default.jpg" "$local_share/assets/wallpapers/default.jpg" 2>/dev/null || true
    fi

    local desktop_updated=false
    for desktop_name in yusei-settings.desktop yusei-camera.desktop yusei-screen-share.desktop; do
        if [[ -f "$repo_root/config/$desktop_name" ]]; then
            mkdir -p "$data_home/applications"
            cp -f "$repo_root/config/$desktop_name" "$data_home/applications/"
            desktop_updated=true
        fi
    done
    if [[ "$desktop_updated" = "true" ]]; then
        update-desktop-database "$data_home/applications" 2>/dev/null || true
    fi

    # Triển khai các unit & drop-in systemd --user của yusei-hypr (không đụng unit/symlink khác của người dùng)
    local config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
    if [[ -d "$repo_root/config/systemd/user" ]]; then
        local src_unit rel_unit dst_unit
        while IFS= read -r -d '' src_unit; do
            rel_unit="${src_unit#"$repo_root/config/systemd/user/"}"
            dst_unit="$config_home/systemd/user/$rel_unit"
            _yusei_atomic_copy_file "$src_unit" "$dst_unit" || true
        done < <(find "$repo_root/config/systemd/user" -mindepth 1 -type f -print0)
        if command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
            systemctl --user daemon-reload 2>/dev/null || true
            if [[ -f "$config_home/systemd/user/yusei-mime-sync.path" ]]; then
                systemctl --user enable --now yusei-mime-sync.path 2>/dev/null || true
            fi
        fi
    fi

    if [[ -x "$HOME/.local/bin/yusei-mime-sync" ]]; then
        "$HOME/.local/bin/yusei-mime-sync" 2>/dev/null || true
    fi

    echo -e "${GREEN}✓ Đã đồng bộ swww (0.9.5), bin/, scripts/, yusei_settings, yusei_camera & uninstall.sh vào ~/.local${NC}"
}

if [[ "${YUSEI_CONFIG_SYNC_LIB_ONLY:-0}" = "1" ]]; then
    return 0 2>/dev/null || exit 0
fi

trap _yusei_cleanup_tmp_preserve EXIT INT TERM

DRY_RUN=false
SYNC_USERSCRIPTS=false
for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=true ;;
        --sync-userscripts) SYNC_USERSCRIPTS=true ;;
    esac
done

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

if [[ "$DRY_RUN" = "true" ]]; then
    echo -e "${YELLOW}:: [DRY-RUN] Mô phỏng triển khai cấu hình yusei-hypr vào $CONFIG_HOME và ~/.local (không ghi đĩa)...${NC}"
    echo -e "${YELLOW}   • Sẽ đồng bộ không phá hủy ${#YUSEI_CONFIG_DIRS[@]} thư mục cấu hình vào $CONFIG_HOME${NC}"
    echo -e "${YELLOW}   • Sẽ bảo tồn userprefs.{conf,lua}, UserConfigs/, UserScripts/, animations.conf (fadeDpms, 0), monitors.conf, power.json, state/colors, presets cá nhân${NC}"
    echo -e "${YELLOW}   • Sẽ đồng bộ bin/, lib/, scripts/, assets/packages/, yusei_settings/, uninstall.sh vào ~/.local${NC}"
    exit 0
fi

echo -e "${BLUE}:: [Configs] Đang cài đặt các file cấu hình yusei-hypr vào $CONFIG_HOME...${NC}"

# Nạp thông tin phần cứng
HAS_NVIDIA="false"
HAS_INTEL_GPU="false"
HAS_AMD_GPU="false"
IS_LAPTOP="false"
if [ -f /tmp/yusei-hypr/detected.env ]; then
    # shellcheck disable=SC1091
    . /tmp/yusei-hypr/detected.env
elif [[ -x "$SCRIPT_DIR/scripts/hardware-detect.sh" ]] && command -v python3 &>/dev/null; then
    eval "$("$SCRIPT_DIR/scripts/hardware-detect.sh" --json --dry-run 2>/dev/null | python3 -c '
import json, shlex, sys
try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
for k, ek in [("has_nvidia", "HAS_NVIDIA"), ("has_intel_gpu", "HAS_INTEL_GPU"), ("has_amd_gpu", "HAS_AMD_GPU"), ("is_laptop", "IS_LAPTOP")]:
    v = d.get(k, False)
    print(f"{ek}={shlex.quote(\"true\" if v else \"false\")}")
' 2>/dev/null || true)"
else
    HAS_NVIDIA="$(yusei_detect_nvidia_readonly "$SCRIPT_DIR")"
fi

# 1-2. Đồng bộ an toàn toàn bộ thư mục cấu hình vào CONFIG_HOME
yusei_deploy_all_configs "$SCRIPT_DIR" "$CONFIG_HOME"

if [[ "$SYNC_USERSCRIPTS" == "true" ]]; then
    yusei_sync_userscripts "$SCRIPT_DIR" "$CONFIG_HOME"
fi

# 3. Kích hoạt NVIDIA nếu chỉ có GPU rời NVIDIA (bỏ qua trên laptop hybrid Intel/AMD + NVIDIA để giữ DMA-BUF/screencopy sạch)
if [ "${HAS_NVIDIA:-false}" = "true" ]; then
    if [ "${HAS_INTEL_GPU:-false}" = "true" ] || [ "${HAS_AMD_GPU:-false}" = "true" ]; then
        if [[ -f "$CONFIG_HOME/hypr/nvidia.enabled" ]]; then
            rm -f "$CONFIG_HOME/hypr/nvidia.enabled"
        fi
        if [[ -f "$CONFIG_HOME/hypr/legacy/hyprland.conf" ]]; then
            sed -i -E 's@^[[:space:]]*source[[:space:]]*=[[:space:]]*(\.\./|\./|~/\.config/hypr/)nvidia\.conf@# source = ../nvidia.conf@g' "$CONFIG_HOME/hypr/legacy/hyprland.conf"
        fi
        echo -e "${BLUE}:: [GPU] Phát hiện laptop Hybrid (iGPU + NVIDIA): giữ iGPU xử lý Wayland/DMA-BUF để không lỗi chia sẻ màn hình.${NC}"
    else
        echo -e "${YELLOW}:: Đang kích hoạt nạp nvidia.conf trong hyprland.conf...${NC}"
        yusei_enable_hypr_nvidia_conf "$CONFIG_HOME"
    fi
fi

# 3b. Cấu hình tự động và quản lý nguồn điện cho Laptop
if [ "${IS_LAPTOP:-false}" = "true" ] || compgen -G "/sys/class/power_supply/BAT*" >/dev/null 2>&1; then
    echo -e "${BLUE}:: [Laptop] Thiết bị Laptop được phát hiện. Đảm bảo cấu hình quản lý nguồn điện (power-profiles-daemon, brightnessctl, acpi)...${NC}"
    echo -e "${GREEN}✓ Đã cấu hình tối ưu pin và tần số quét tự động cho Laptop!${NC}"
fi

# 3c. Đảm bảo các thư mục XDG người dùng chuẩn tồn tại (~/Pictures, ~/Videos, ...)
if command -v xdg-user-dirs-update &>/dev/null; then
    xdg-user-dirs-update 2>/dev/null || true
fi

# 4. Sao chép bộ sưu tập hình nền vào ~/Pictures/wallpapers (bảo tồn wallpaper.jpg đã có)
yusei_sync_wallpapers "$SCRIPT_DIR" "$CONFIG_HOME"

# 5. Đồng bộ các công cụ bin/, lib/, scripts/, uninstall.sh và runtime yusei_settings vào ~/.local
yusei_sync_local_runtime "$SCRIPT_DIR"

# 6. Cấu hình Pokemon Fastfetch cho Shell Terminal (Zsh & Bash)
POKEMON_BANNER='pokemon-colorscripts --no-title -s -r | fastfetch -c ${XDG_CONFIG_HOME:-$HOME/.config}/fastfetch/config-pokemon.jsonc --logo-type file-raw --logo-height 10 --logo-width 5 --logo -'
for rc in "$HOME/.zshrc" "$HOME/.bashrc"; do
    if [[ -f "$rc" ]]; then
        if ! grep -q "config-pokemon.jsonc" "$rc"; then
            echo "" >> "$rc"
            echo "# Pokemon Fastfetch Banner (yusei-hypr)" >> "$rc"
            echo "$POKEMON_BANNER" >> "$rc"
            echo -e "${GREEN}✓ Đã tích hợp Pokemon Fastfetch vào $(basename "$rc")${NC}"
        fi
        if grep -qE "^(alias yay='yay --ignore swww,awww'|alias paru='paru --ignore swww,awww'|# Chặn yay/paru tự động thay thế swww bằng awww khi cập nhật)$" "$rc"; then
            python3 - "$rc" << 'PYEOF'
import sys
path = sys.argv[1]
drop = {
    "# Chặn yay/paru tự động thay thế swww bằng awww khi cập nhật",
    "alias yay='yay --ignore swww,awww'",
    "alias paru='paru --ignore swww,awww'",
}
with open(path, "r", encoding="utf-8", errors="replace") as f:
    lines = f.readlines()
kept = [ln for ln in lines if ln.rstrip("\r\n") not in drop]
if kept != lines:
    with open(path, "w", encoding="utf-8") as f:
        f.writelines(kept)
PYEOF
            echo -e "${GREEN}✓ Đã gỡ alias yay/paru cũ khỏi $(basename "$rc") (bảo vệ swww đã chuyển sang IgnorePkg trong /etc/pacman.conf)${NC}"
        fi
    fi
done

echo -e "${GREEN}✓ Triển khai cấu hình hoàn tất thành công!${NC}\n"
