#!/usr/bin/env bash
# ==============================================================================
# yusei-hypr: Post-Installation Diagnostics & Verification Module
# ==============================================================================

set -euo pipefail

CYAN='\033[0;36m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BOLD='\033[1m'
NC='\033[0m'

DRY_RUN=false
SOFT_EXIT=false
for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=true ;;
        --soft|--no-fail) SOFT_EXIT=true ;;
    esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

echo -e "${CYAN}${BOLD}================================================================================${NC}"
echo -e "${CYAN}${BOLD}   🔍 yusei-hypr: BÁO CÁO KIỂM ĐỊNH HỆ THỐNG & ĐỘ ỔN ĐỊNH PHẦN CỨNG             ${NC}"
echo -e "${CYAN}${BOLD}================================================================================${NC}"
if [ "$DRY_RUN" = "true" ]; then
    echo -e "${YELLOW}:: [DRY-RUN] Chế độ kiểm định chỉ đọc — không thoát lỗi nếu chưa cài đặt xong.${NC}"
fi

# Nạp thông tin phần cứng đã quét
HAS_NVIDIA="false"
NVIDIA_DRIVER_BRANCH=""
HAS_INTEL_GPU="false"
HAS_AMD_GPU="false"
IS_LAPTOP="false"
KERNEL_HEADERS_PKG=""
IS_ASUS_ROG="false"

if [ -f /tmp/yusei-hypr/detected.env ]; then
    # shellcheck disable=SC1091
    . /tmp/yusei-hypr/detected.env
elif [ -x "$SCRIPT_DIR/hardware-detect.sh" ] && command -v python3 &>/dev/null; then
    eval "$("$SCRIPT_DIR/hardware-detect.sh" --json --dry-run 2>/dev/null | python3 -c '
import json, shlex, sys
try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
for k, env_k in [
    ("has_nvidia", "HAS_NVIDIA"),
    ("nvidia_driver_branch", "NVIDIA_DRIVER_BRANCH"),
    ("has_intel_gpu", "HAS_INTEL_GPU"),
    ("has_amd_gpu", "HAS_AMD_GPU"),
    ("is_laptop", "IS_LAPTOP"),
    ("kernel_headers_pkg", "KERNEL_HEADERS_PKG"),
    ("is_asus_rog", "IS_ASUS_ROG"),
]:
    v = d.get(k, "")
    if isinstance(v, bool):
        v = "true" if v else "false"
    print(f"{env_k}={shlex.quote(str(v))}")
')" 2>/dev/null || true
fi

TOTAL_CHECKS=0
PASSED_CHECKS=0
WARN_CHECKS=0
FAIL_CHECKS=0

report_item() {
    local category="$1"
    local name="$2"
    local status="$3" # OK, WARN, FAIL
    local detail="$4"

    TOTAL_CHECKS=$((TOTAL_CHECKS + 1))
    local tag=""
    case "$status" in
        OK)
            tag="${GREEN}[OK]      ${NC}"
            PASSED_CHECKS=$((PASSED_CHECKS + 1))
            ;;
        WARN)
            tag="${YELLOW}[CẢNH BÁO]${NC}"
            WARN_CHECKS=$((WARN_CHECKS + 1))
            ;;
        FAIL)
            tag="${RED}[LỖI]     ${NC}"
            FAIL_CHECKS=$((FAIL_CHECKS + 1))
            ;;
    esac

    printf " %b %-24s %-28s %b\n" "$tag" "$category" "$name" "$detail"
}

printf "\n ${BOLD}%-10s %-24s %-28s %s${NC}\n" "TRẠNG THÁI" "DANH MỤC" "THÀNH PHẦN" "CHI TIẾT KIỂM TRA"
echo -e " --------------------------------------------------------------------------------------------------"

# 1. Kiểm tra Đồ họa (GPU & Drivers)
if [ "$HAS_NVIDIA" = "true" ]; then
    NVIDIA_PKG_FOUND=""
    for pkg in nvidia-580xx-dkms nvidia-open-dkms nvidia-open nvidia-dkms nvidia-lts nvidia; do
        if pacman -Qi "$pkg" &>/dev/null; then
            NVIDIA_PKG_FOUND="$pkg"
            break
        fi
    done

    if [ -n "$NVIDIA_PKG_FOUND" ]; then
        report_item "Card Đồ Họa (GPU)" "Driver NVIDIA" "OK" "$NVIDIA_PKG_FOUND đã được cài đặt"
    else
        report_item "Card Đồ Họa (GPU)" "Driver NVIDIA" "FAIL" "Chưa cài đặt gói driver NVIDIA (nvidia-580xx-dkms/nvidia-open-dkms)"
    fi

    if lsmod 2>/dev/null | grep -q "nvidia"; then
        report_item "Card Đồ Họa (GPU)" "NVIDIA Kernel Module" "OK" "Module nvidia đang tải trong Kernel"
    else
        report_item "Card Đồ Họa (GPU)" "NVIDIA Kernel Module" "WARN" "Module chưa nạp (cần reboot để áp dụng)"
    fi

    if [ -f /etc/modprobe.d/nvidia.conf ]; then
        report_item "Card Đồ Họa (GPU)" "Modprobe DRM Modeset" "OK" "Đã có options nvidia_drm modeset=1 fbdev=1"
    else
        report_item "Card Đồ Họa (GPU)" "Modprobe DRM Modeset" "WARN" "Chưa có /etc/modprobe.d/nvidia.conf"
    fi
fi

if [ "$HAS_INTEL_GPU" = "true" ]; then
    MISSING_INTEL=()
    for pkg in intel-media-driver vulkan-intel; do
        pacman -Qi "$pkg" &>/dev/null || MISSING_INTEL+=("$pkg")
    done
    if [ ${#MISSING_INTEL[@]} -eq 0 ]; then
        report_item "Card Đồ Họa (GPU)" "Intel GPU Acceleration" "OK" "Đã cài intel-media-driver & vulkan-intel"
    else
        report_item "Card Đồ Họa (GPU)" "Intel GPU Acceleration" "WARN" "Thiếu: ${MISSING_INTEL[*]} (chạy ./scripts/02-packages.sh)"
    fi
fi

if [ "$HAS_NVIDIA" != "true" ] && [ "$HAS_INTEL_GPU" != "true" ]; then
    report_item "Card Đồ Họa (GPU)" "Intel / AMD GPU" "OK" "Tương thích tốt Native Wayland"
fi

# 2. Kiểm tra Hệ thống Âm thanh (Audio Stack)
if pgrep -x pipewire >/dev/null 2>&1 || (command -v systemctl &>/dev/null && systemctl --user is-active pipewire &>/dev/null); then
    report_item "Hệ thống Âm thanh" "PipeWire Daemon" "OK" "Dịch vụ âm thanh PipeWire đang hoạt động"
elif pacman -Qi pipewire &>/dev/null; then
    report_item "Hệ thống Âm thanh" "PipeWire Daemon" "WARN" "Đã cài đặt (sẽ tự chạy khi đăng nhập Hyprland)"
else
    report_item "Hệ thống Âm thanh" "PipeWire Daemon" "FAIL" "Thiếu gói pipewire"
fi

if pgrep -x wireplumber >/dev/null 2>&1 || (command -v systemctl &>/dev/null && systemctl --user is-active wireplumber &>/dev/null); then
    report_item "Hệ thống Âm thanh" "WirePlumber Session" "OK" "Session Manager WirePlumber đang chạy"
elif pacman -Qi wireplumber &>/dev/null; then
    report_item "Hệ thống Âm thanh" "WirePlumber Session" "WARN" "Đã cài đặt (sẽ tự chạy khi đăng nhập Hyprland)"
else
    report_item "Hệ thống Âm thanh" "WirePlumber Session" "FAIL" "Thiếu gói wireplumber"
fi

if [ "$IS_LAPTOP" = "true" ] || [ "$HAS_INTEL_GPU" = "true" ]; then
    if pacman -Qi sof-firmware &>/dev/null; then
        report_item "Hệ thống Âm thanh" "SOF Audio Firmware" "OK" "sof-firmware đã được cài đặt"
    else
        report_item "Hệ thống Âm thanh" "SOF Audio Firmware" "WARN" "Thiếu sof-firmware (có thể gây lỗi Dummy Output mất loa/mic trên laptop Intel/AMD)"
    fi
fi

# 3. Kiểm tra Bluetooth
if pacman -Qi bluez &>/dev/null; then
    if systemctl is-enabled bluetooth.service &>/dev/null; then
        report_item "Kết nối Bluetooth" "Bluetooth Service" "OK" "bluez đã cài & bluetooth.service đã enable"
    else
        report_item "Kết nối Bluetooth" "Bluetooth Service" "WARN" "Gói bluez đã có nhưng service chưa enable"
    fi
else
    report_item "Kết nối Bluetooth" "Bluetooth Package" "WARN" "Chưa cài bluez/bluez-utils (tùy chọn nếu máy có Bluetooth)"
fi

# 3b. Kiểm tra Wallpaper Daemon (swww vs awww Provides: swww)
SWWW_OWNER="$(pacman -Q swww 2>/dev/null | awk '{print $1}' || true)"
AWWW_INSTALLED=false
if pacman -Q awww &>/dev/null || [ "$SWWW_OWNER" = "awww" ]; then
    AWWW_INSTALLED=true
fi

if [ "$AWWW_INSTALLED" = "true" ] && [ -x "$HOME/.local/bin/swww" ] && [ -x "$HOME/.local/bin/swww-daemon" ]; then
    report_item "Wallpaper Daemon" "Xung đột swww/awww" "WARN" "Phát hiện gói 'awww' (Provides: swww); đang dùng fallback ~/.local/bin/swww"
elif [ "$AWWW_INSTALLED" = "true" ]; then
    report_item "Wallpaper Daemon" "Xung đột swww/awww" "FAIL" "Gói 'awww' đang chiếm Provides: swww; cần gỡ awww và cài swww 0.9.5"
elif [ "$SWWW_OWNER" = "swww" ]; then
    SWWW_VER="$(pacman -Q swww 2>/dev/null | awk '{print $2}' || true)"
    report_item "Wallpaper Daemon" "swww Daemon" "OK" "Gói swww ($SWWW_VER) đã được cài đặt chuẩn"
elif [ -x "$HOME/.local/bin/swww" ] && [ -x "$HOME/.local/bin/swww-daemon" ]; then
    report_item "Wallpaper Daemon" "swww Daemon" "OK" "Đã có ~/.local/bin/swww & swww-daemon"
else
    report_item "Wallpaper Daemon" "swww Daemon" "WARN" "Chưa tìm thấy swww/swww-daemon (hình nền có thể chưa hoạt động)"
fi

# 4. Kiểm tra Display Manager (SDDM)
if pacman -Qi sddm &>/dev/null; then
    if systemctl is-enabled sddm.service &>/dev/null; then
        report_item "Display Manager" "SDDM Service" "OK" "sddm.service đã được enable"
    else
        report_item "Display Manager" "SDDM Service" "WARN" "SDDM đã cài nhưng chưa enable làm DM mặc định"
    fi

    SDDM_ACTIVE_THEME=""
    for sddm_cfg in /etc/sddm.conf /etc/sddm.conf.d/*.conf; do
        [ -f "$sddm_cfg" ] || continue
        sddm_val="$(awk -F= '/^[[:space:]]*Current[[:space:]]*=/{v=$2} END{gsub(/^[[:space:]]+|[[:space:]]+$/, "", v); print v}' "$sddm_cfg" 2>/dev/null || true)"
        [ -n "$sddm_val" ] && SDDM_ACTIVE_THEME="$sddm_val"
    done
    if [ -n "$SDDM_ACTIVE_THEME" ] && [ -d "/usr/share/sddm/themes/$SDDM_ACTIVE_THEME" ]; then
        report_item "Display Manager" "SDDM Theme" "OK" "Giao diện $SDDM_ACTIVE_THEME đã sẵn sàng"
    elif [ -d "/usr/share/sddm/themes/simple_sddm_2" ] || [ -d "/usr/share/sddm/themes/simple-sddm-2" ] || [ -d "/usr/share/sddm/themes/sequoia_2" ]; then
        report_item "Display Manager" "SDDM Theme" "OK" "Đã tìm thấy theme SDDM khả dụng trong /usr/share/sddm/themes"
    else
        report_item "Display Manager" "SDDM Theme" "WARN" "Chưa tìm thấy theme SDDM (${SDDM_ACTIVE_THEME:-simple-sddm-2}) trong /usr/share/sddm/themes"
    fi
else
    report_item "Display Manager" "SDDM" "WARN" "Chưa cài đặt SDDM (Khởi động qua tty/start-hyprland)"
fi

# 5. Kiểm tra XDG Desktop Portal (Screen Share, FileChooser & OpenURI/AppChooser)
if pacman -Qi xdg-desktop-portal-hyprland &>/dev/null; then
    report_item "Desktop Portal" "Portal Hyprland" "OK" "xdg-desktop-portal-hyprland đã được cài đặt"
else
    report_item "Desktop Portal" "Portal Hyprland" "FAIL" "Thiếu xdg-desktop-portal-hyprland (ảnh hưởng share màn hình)"
fi

if pacman -Qi xdg-desktop-portal-gtk &>/dev/null; then
    report_item "Desktop Portal" "Portal GTK" "OK" "xdg-desktop-portal-gtk đã được cài đặt"
else
    report_item "Desktop Portal" "Portal GTK" "FAIL" "Thiếu xdg-desktop-portal-gtk (ảnh hưởng FileChooser/AppChooser)"
fi

if pacman -Qi xdg-desktop-portal &>/dev/null; then
    report_item "Desktop Portal" "Portal Core" "OK" "xdg-desktop-portal đã được cài đặt"
else
    report_item "Desktop Portal" "Portal Core" "FAIL" "Thiếu xdg-desktop-portal"
fi

if [ -f "$CONFIG_HOME/xdg-desktop-portal/hyprland-portals.conf" ]; then
    report_item "Desktop Portal" "Portal Config" "OK" "Đã triển khai hyprland-portals.conf (FileChooser/AppChooser=gtk)"
else
    report_item "Desktop Portal" "Portal Config" "WARN" "Thiếu $CONFIG_HOME/xdg-desktop-portal/hyprland-portals.conf"
fi

if [ "$DRY_RUN" = "true" ] || [ -z "${WAYLAND_DISPLAY:-}" ] || ! command -v systemctl &>/dev/null || ! systemctl --user show-environment >/dev/null 2>&1; then
    report_item "Desktop Portal" "Portal Services (live)" "OK" "Bỏ qua kiểm tra live (chế độ dry-run hoặc ngoài phiên Wayland)"
else
    INACTIVE_PORTALS=()
    for psvc in xdg-desktop-portal.service xdg-desktop-portal-hyprland.service xdg-desktop-portal-gtk.service; do
        if ! systemctl --user is-active "$psvc" &>/dev/null; then
            INACTIVE_PORTALS+=("${psvc%.service}")
        fi
    done
    if [ ${#INACTIVE_PORTALS[@]} -ne 0 ]; then
        report_item "Desktop Portal" "Portal Services (live)" "WARN" "Chưa active qua systemd --user: ${INACTIVE_PORTALS[*]} (chạy PortalHyprland.sh)"
    elif command -v pw-cli &>/dev/null && pw-cli info 0 >/dev/null 2>&1; then
        MISSING_PW_CLIENTS=()
        PW_CLIENTS="$(pw-cli ls Client 2>/dev/null || true)"
        echo "$PW_CLIENTS" | grep -q 'application\.name = "xdg-desktop-portal-hyprland"' || MISSING_PW_CLIENTS+=("xdg-desktop-portal-hyprland")
        echo "$PW_CLIENTS" | grep -q 'application\.name = "xdg-desktop-portal"' || MISSING_PW_CLIENTS+=("xdg-desktop-portal")
        if [ ${#MISSING_PW_CLIENTS[@]} -eq 0 ]; then
            report_item "Desktop Portal" "Portal Services (live)" "OK" "core, hyprland & gtk active + đã kết nối PipeWire live"
        else
            report_item "Desktop Portal" "Portal Services (live)" "FAIL" "Mất kết nối PipeWire client: ${MISSING_PW_CLIENTS[*]} (chạy PortalHyprland.sh)"
        fi
    else
        report_item "Desktop Portal" "Portal Services (live)" "OK" "core, hyprland & gtk đều đang chạy qua systemd --user"
    fi
fi

MISSING_PORTAL_DROPINS=()
XDPH_DROPIN="$CONFIG_HOME/systemd/user/xdg-desktop-portal-hyprland.service.d/10-yusei-pipewire.conf"
XDP_DROPIN="$CONFIG_HOME/systemd/user/xdg-desktop-portal.service.d/10-yusei-pipewire.conf"
[ -f "$XDPH_DROPIN" ] || MISSING_PORTAL_DROPINS+=("xdph")
[ -f "$XDP_DROPIN" ] || MISSING_PORTAL_DROPINS+=("xdp")
if [ ${#MISSING_PORTAL_DROPINS[@]} -ne 0 ]; then
    report_item "Desktop Portal" "PipeWire Coupling" "WARN" "Thiếu drop-in 10-yusei-pipewire.conf cho: ${MISSING_PORTAL_DROPINS[*]}"
elif ! grep -q '^PartOf=pipewire\.service' "$XDPH_DROPIN" 2>/dev/null || ! grep -q '^Environment="PATH=' "$XDPH_DROPIN" 2>/dev/null; then
    report_item "Desktop Portal" "PipeWire Coupling" "WARN" "Drop-in xdph thiếu PartOf=pipewire.service hoặc Environment=PATH"
else
    report_item "Desktop Portal" "PipeWire Coupling" "OK" "Đã triển khai drop-in PartOf=pipewire.service + PATH (xdph & xdp)"
fi

# 5b. Kiểm tra hạ tầng mở URI / ứng dụng ngoài (yusei-mime-sync + xdg-open wrapper)
MISSING_URI_TOOLS=()
[ -x "$HOME/.local/bin/yusei-mime-sync" ] || MISSING_URI_TOOLS+=("yusei-mime-sync")
[ -x "$HOME/.local/bin/xdg-open" ] || MISSING_URI_TOOLS+=("xdg-open")
if [ ${#MISSING_URI_TOOLS[@]} -gt 0 ]; then
    report_item "URI & App Handler" "MIME Sync & xdg-open" "WARN" "Thiếu trong ~/.local/bin: ${MISSING_URI_TOOLS[*]}"
elif [ "$DRY_RUN" = "true" ] || ! command -v systemctl &>/dev/null || ! systemctl --user show-environment >/dev/null 2>&1; then
    report_item "URI & App Handler" "MIME Sync & xdg-open" "OK" "Đã có yusei-mime-sync & xdg-open (bỏ qua check watcher live)"
elif systemctl --user is-enabled yusei-mime-sync.path &>/dev/null && systemctl --user is-active yusei-mime-sync.path &>/dev/null; then
    report_item "URI & App Handler" "MIME Sync & xdg-open" "OK" "yusei-mime-sync, xdg-open & watcher yusei-mime-sync.path đang hoạt động"
else
    report_item "URI & App Handler" "MIME Sync & xdg-open" "WARN" "yusei-mime-sync.path chưa bật/chạy (chạy: systemctl --user enable --now yusei-mime-sync.path)"
fi

# 5c. Kiểm tra Screen Share Remember Picker & System Audio (PipeWire + Browser Flags)
MISSING_SHARE_PICKER=()
[ -f "$CONFIG_HOME/hypr/xdph.conf" ] || MISSING_SHARE_PICKER+=("xdph.conf")
[ -x "$HOME/.local/bin/yusei-share-picker" ] || MISSING_SHARE_PICKER+=("yusei-share-picker")
if [ "$HAS_NVIDIA" = "true" ] && { [ "$HAS_INTEL_GPU" = "true" ] || [ "$HAS_AMD_GPU" = "true" ]; } && [ -f "$CONFIG_HOME/hypr/nvidia.enabled" ]; then
    report_item "Screen Share" "Picker & Hybrid GPU" "WARN" "Laptop hybrid đang có nvidia.enabled (gỡ để tránh ép GBM_BACKEND=nvidia-drm hỏng DMA-BUF)"
elif [ ${#MISSING_SHARE_PICKER[@]} -eq 0 ]; then
    report_item "Screen Share" "Picker & Remember" "OK" "xdph.conf & yusei-share-picker sẵn sàng"
else
    report_item "Screen Share" "Picker & Remember" "WARN" "Thiếu: ${MISSING_SHARE_PICKER[*]}"
fi

SHARE_AUDIO_WARNS=()
for legacy_pw in "60-yusei-echo-cancel.conf" "90-yusei-screen-audio.conf"; do
    if [ -e "$CONFIG_HOME/pipewire/pipewire.conf.d/$legacy_pw" ] || [ -L "$CONFIG_HOME/pipewire/pipewire.conf.d/$legacy_pw" ]; then
        SHARE_AUDIO_WARNS+=("còn drop-in cũ $legacy_pw (gây cướp clock USB DAC/loa)")
    fi
done
[ -x "$HOME/.local/bin/yusei-share-audio" ] || SHARE_AUDIO_WARNS+=("yusei-share-audio")
[ -x "$HOME/.local/bin/yusei-share-menu" ] || SHARE_AUDIO_WARNS+=("yusei-share-menu")
if [ -f "$CONFIG_HOME/chrome-flags.conf" ]; then
    grep -q "PulseaudioLoopbackForScreenShare" "$CONFIG_HOME/chrome-flags.conf" 2>/dev/null || SHARE_AUDIO_WARNS+=("chrome-flags.conf thiếu PulseaudioLoopbackForScreenShare")
    grep -q "ChromeWideEchoCancellation" "$CONFIG_HOME/chrome-flags.conf" 2>/dev/null || SHARE_AUDIO_WARNS+=("chrome-flags.conf thiếu ChromeWideEchoCancellation")
fi
if [ "$DRY_RUN" != "true" ] && command -v pactl &>/dev/null && pactl info &>/dev/null; then
    DEF_SINK="$(pactl get-default-sink 2>/dev/null || true)"
    DEF_SRC="$(pactl get-default-source 2>/dev/null || true)"
    if [[ -z "$DEF_SINK" || "$DEF_SINK" == yusei_* || "$DEF_SINK" == "auto_null" ]]; then
        SHARE_AUDIO_WARNS+=("default sink không phải thiết bị phần cứng (${DEF_SINK:-empty})")
    fi
    if [[ "$DEF_SRC" == "yusei_share_sink.monitor" || "$DEF_SRC" == yusei_system_audio_* || "$DEF_SRC" == "yusei_mic_system_share" ]]; then
        SHARE_AUDIO_WARNS+=("default source đang kẹt ở node chia sẻ ảo ($DEF_SRC)")
    elif [[ "$DEF_SRC" == "yusei_aec_mic" ]] && ! pactl list short sources 2>/dev/null | awk '{print $2}' | grep -qx "yusei_aec_mic"; then
        SHARE_AUDIO_WARNS+=("default source kẹt ở node AEC cũ không còn tồn tại (yusei_aec_mic)")
    fi
fi
if [ ${#SHARE_AUDIO_WARNS[@]} -eq 0 ]; then
    report_item "Screen Share" "System Audio & Flags" "OK" "Đầu ra phần cứng sạch, split-bus/AEC on-demand & Chrome flags sẵn sàng"
else
    report_item "Screen Share" "System Audio & Flags" "WARN" "Vấn đề: ${SHARE_AUDIO_WARNS[*]}"
fi

# 6. Kiểm tra Font & Bộ gõ tiếng Việt (Fcitx5)
if pacman -Qi fcitx5 &>/dev/null && pacman -Qi fcitx5-unikey &>/dev/null; then
    if [ -f "$CONFIG_HOME/fcitx5/profile" ]; then
        FCITX_ITEM0="$(awk '
            /^\[Groups\/0\/Items\/0\]/ { in_i0 = 1; next }
            /^\[/ { in_i0 = 0; next }
            in_i0 && /^Name=/ { sub(/^Name=/, ""); print; exit }
        ' "$CONFIG_HOME/fcitx5/profile" 2>/dev/null || true)"
        if [ -n "$FCITX_ITEM0" ] && [[ "$FCITX_ITEM0" != keyboard-* ]]; then
            report_item "Gõ Tiếng Việt" "Fcitx5 Profile" "WARN" "Items/0=$FCITX_ITEM0 (nên đặt keyboard-us ở Items/0 để giữ mặc định ổn định)"
        else
            fcitx_share=""
            if [ -f "$CONFIG_HOME/fcitx5/config" ]; then
                fcitx_share="$(grep -E '^ShareInputState=' "$CONFIG_HOME/fcitx5/config" 2>/dev/null | head -n1 | cut -d= -f2 || true)"
            fi
            rofi_shim_state="thiếu shim"
            if [ -f "$HOME/.local/lib/librofi-no-text-input.so" ]; then
                rofi_shim_state="Rofi no-text-input shim sẵn sàng"
            fi
            report_item "Gõ Tiếng Việt" "Fcitx5 + Unikey" "OK" "Sẵn sàng (Items/0=$FCITX_ITEM0, ShareInputState=${fcitx_share:-default}, $rofi_shim_state)"
        fi
    else
        report_item "Gõ Tiếng Việt" "Fcitx5 + Unikey" "OK" "Bộ gõ tiếng Việt Fcitx5-Unikey đã sẵn sàng"
    fi
else
    report_item "Gõ Tiếng Việt" "Fcitx5 + Unikey" "WARN" "Chưa cài đặt đủ gói fcitx5 hoặc fcitx5-unikey"
fi

FONT_STATUS="OK"
if ! pacman -Qi ttf-jetbrains-mono-nerd &>/dev/null || (! pacman -Qi otf-font-awesome &>/dev/null && ! pacman -Qi ttf-font-awesome &>/dev/null) || ! pacman -Qi noto-fonts-emoji &>/dev/null; then
    FONT_STATUS="WARN"
fi
report_item "Giao Diện & Font" "Nerd Font & Emoji" "$FONT_STATUS" "Kiểm tra JetBrains Mono, FontAwesome, Noto Emoji"

# 7. Kiểm tra Thunar & Thumbnailers
THUNAR_STATUS="OK"
if ! pacman -Qi tumbler &>/dev/null || ! pacman -Qi ffmpegthumbnailer &>/dev/null; then
    THUNAR_STATUS="WARN"
fi
report_item "Quản Lý Tệp Tin" "Thunar Thumbnailers" "$THUNAR_STATUS" "Xem trước thumbnail ảnh và video trong Thunar"

# 8. Cấu hình người dùng (User Configs)
HYPR_CONF_LEGACY="$CONFIG_HOME/hypr/legacy/hyprland.conf"
[ -f "$HYPR_CONF_LEGACY" ] || HYPR_CONF_LEGACY="$CONFIG_HOME/hypr/hyprland.conf"
if [ -f "$CONFIG_HOME/hypr/hyprland.lua" ]; then
    lua_err=""
    if command -v luac &>/dev/null; then
        if ! luac -p "$CONFIG_HOME/hypr/hyprland.lua" &>/dev/null; then
            lua_err="$CONFIG_HOME/hypr/hyprland.lua"
        elif [ -d "$CONFIG_HOME/hypr/lua" ]; then
            for lf in "$CONFIG_HOME/hypr/lua"/*.lua; do
                [ -f "$lf" ] || continue
                if ! luac -p "$lf" &>/dev/null; then
                    lua_err="$lf"
                    break
                fi
            done
        fi
    fi
    if [ -n "$lua_err" ]; then
        report_item "Cấu Hình Desktop" "Hyprland Lua Config" "FAIL" "Lỗi cú pháp trong $lua_err"
    elif [ -f "$HYPR_CONF_LEGACY" ]; then
        report_item "Cấu Hình Desktop" "Hyprland Config" "OK" "Đã tìm thấy hyprland.lua (+ lua/*.lua) & legacy/hyprland.conf"
    else
        report_item "Cấu Hình Desktop" "Hyprland Config" "OK" "Đã tìm thấy $CONFIG_HOME/hypr/hyprland.lua"
    fi
elif [ -f "$HYPR_CONF_LEGACY" ]; then
    report_item "Cấu Hình Desktop" "Hyprland Config" "WARN" "Chỉ thấy hyprland.conf (thiếu hyprland.lua chính)"
else
    report_item "Cấu Hình Desktop" "Hyprland Config" "WARN" "Chưa triển khai cấu hình trong $CONFIG_HOME/hypr"
fi

if [ -f "$CONFIG_HOME/waybar/config" ] || [ -f "$CONFIG_HOME/waybar/config.jsonc" ]; then
    report_item "Cấu Hình Desktop" "Waybar Material 3" "OK" "Đã tìm thấy cấu hình thanh trạng thái Waybar"
else
    report_item "Cấu Hình Desktop" "Waybar Material 3" "WARN" "Chưa tìm thấy cấu hình Waybar trong $CONFIG_HOME"
fi

# 9. Kiểm tra tính năng ASUS ROG (nếu có)
if [ "$IS_ASUS_ROG" = "true" ]; then
    if pacman -Qi asusctl &>/dev/null && pacman -Qi supergfxctl &>/dev/null; then
        report_item "Phần Cứng ASUS ROG" "asusctl & supergfxctl" "OK" "Đã cài đặt công cụ quản trị ASUS ROG"
    else
        report_item "Phần Cứng ASUS ROG" "asusctl & supergfxctl" "WARN" "Chưa cài đặt đủ công cụ cho laptop ASUS ROG"
    fi
fi

# 10. Kiểm tra công cụ tiện ích Desktop (Night Light, Color Picker, Screen Recording, OCR, IPC)
if command -v hyprsunset &>/dev/null || pacman -Qi hyprsunset &>/dev/null; then
    report_item "Tiện ích Desktop" "Hyprsunset (Night Light)" "OK" "hyprsunset đã được cài đặt"
else
    report_item "Tiện ích Desktop" "Hyprsunset (Night Light)" "WARN" "Thiếu hyprsunset (Super + N sẽ báo Not Installed — chạy: sudo pacman -S hyprsunset)"
fi

MISSING_RUNTIME_TOOLS=()
for tool_pkg in hyprpicker wf-recorder tesseract tesseract-data-vie socat libqalculate ffmpeg v4l-utils nwg-look nwg-displays qt5-wayland; do
    if ! pacman -Qi "$tool_pkg" &>/dev/null; then
        MISSING_RUNTIME_TOOLS+=("$tool_pkg")
    fi
done
if ! command -v yusei-camera >/dev/null 2>&1 && [ ! -x "$HOME/.local/bin/yusei-camera" ]; then
    MISSING_RUNTIME_TOOLS+=("yusei-camera")
fi
if [ ${#MISSING_RUNTIME_TOOLS[@]} -eq 0 ]; then
    report_item "Tiện ích Desktop" "Công cụ bổ trợ" "OK" "Đầy đủ công cụ (OCR eng+vie, qalc, ffmpeg, v4l-utils, nwg-look/displays, qt5-wayland, yusei-camera)"
else
    report_item "Tiện ích Desktop" "Công cụ bổ trợ" "WARN" "Thiếu: ${MISSING_RUNTIME_TOOLS[*]} (chạy ./scripts/02-packages.sh để cài)"
fi

echo -e " --------------------------------------------------------------------------------------------------"
echo -e "\n${BOLD}📊 TỔNG KẾT KIỂM ĐỊNH:${NC}"
echo -e "   • Tổng số mục kiểm tra: ${BOLD}$TOTAL_CHECKS${NC}"
echo -e "   • Đạt chuẩn (${GREEN}OK${NC})       : ${GREEN}${BOLD}$PASSED_CHECKS${NC}"
echo -e "   • Cảnh báo (${YELLOW}WARN${NC})    : ${YELLOW}${BOLD}$WARN_CHECKS${NC}"
echo -e "   • Cần xử lý (${RED}FAIL${NC})   : ${RED}${BOLD}$FAIL_CHECKS${NC}"
echo ""

if [ "$FAIL_CHECKS" -gt 0 ]; then
    echo -e "${RED}${BOLD}⚠️ Phát hiện $FAIL_CHECKS lỗi nghiêm trọng có thể ảnh hưởng đến khả năng khởi động Desktop.${NC}"
    echo -e "${YELLOW}Gợi ý: Hãy chạy lại './install.sh' để tự động hoàn thiện các thành phần còn thiếu.${NC}\n"
    if [ "$DRY_RUN" = "true" ] || [ "$SOFT_EXIT" = "true" ]; then
        exit 0
    fi
    exit 1
elif [ "$WARN_CHECKS" -gt 0 ]; then
    echo -e "${YELLOW}${BOLD}ℹ️ Hệ thống cơ bản đã hoàn tất, một số thay đổi (như kernel module) sẽ có hiệu lực sau khi Reboot.${NC}\n"
    exit 0
else
    echo -e "${GREEN}${BOLD}🎉 Tuyệt vời! Hệ thống của bạn đạt 100% tiêu chuẩn tương thích và ổn định phần cứng!${NC}\n"
    exit 0
fi
