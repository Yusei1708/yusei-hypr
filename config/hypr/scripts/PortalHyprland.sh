#!/usr/bin/env bash
# ==============================================================================
# yusei-hypr: Clean Systemd-Managed XDG Desktop Portal & MIME Sync Bootstrap
# ==============================================================================
# Synchronously exports full session environment to D-Bus/systemd, runs
# yusei-mime-sync, clears any orphaned/conflicting portals, and restarts the
# portal stack cleanly under systemd --user (with binary fallback only if no
# systemd user manager is available).
# ==============================================================================

set -euo pipefail

# Ensure ~/.local/bin precedes system binaries
LOCAL_BIN="$HOME/.local/bin"
case ":${PATH:-}:" in
    *":$LOCAL_BIN:"*) ;;
    *) export PATH="$LOCAL_BIN:${PATH:-/usr/local/bin:/usr/bin:/bin}" ;;
esac

# Ensure XDG_DATA_DIRS includes Flatpak exports and standard system dirs
_add_data_dir() {
    local d="$1"
    case ":${XDG_DATA_DIRS:-}:" in
        *":$d:"*) ;;
        *) XDG_DATA_DIRS="${XDG_DATA_DIRS:+${XDG_DATA_DIRS}:}$d" ;;
    esac
}
for _d in \
    "$HOME/.local/share/flatpak/exports/share" \
    "/var/lib/flatpak/exports/share" \
    "/usr/local/share" \
    "/usr/share"; do
    _add_data_dir "$_d"
done
export XDG_DATA_DIRS

# Defaults for core desktop session variables
export XDG_CURRENT_DESKTOP="${XDG_CURRENT_DESKTOP:-Hyprland}"
export XDG_SESSION_TYPE="${XDG_SESSION_TYPE:-wayland}"
export XDG_SESSION_DESKTOP="${XDG_SESSION_DESKTOP:-Hyprland}"
export GDK_BACKEND="${GDK_BACKEND:-wayland,x11,*}"
export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-wayland;xcb}"

ENV_VARS=(
    WAYLAND_DISPLAY
    XDG_CURRENT_DESKTOP
    XDG_SESSION_TYPE
    XDG_SESSION_DESKTOP
    HYPRLAND_INSTANCE_SIGNATURE
    DISPLAY
    PATH
    XDG_DATA_DIRS
    QT_QPA_PLATFORM
    GDK_BACKEND
)

# 1. Synchronously import session env into D-Bus and systemd (avoids startup race)
if command -v dbus-update-activation-environment >/dev/null 2>&1; then
    dbus-update-activation-environment --systemd "${ENV_VARS[@]}" 2>/dev/null || true
fi
if command -v systemctl >/dev/null 2>&1; then
    systemctl --user import-environment "${ENV_VARS[@]}" 2>/dev/null || true
fi

# 2. Synchronize MIME scheme handlers and desktop database before launching portals
if [[ -x "$HOME/.local/bin/yusei-mime-sync" ]]; then
    "$HOME/.local/bin/yusei-mime-sync" 2>/dev/null || true
elif command -v yusei-mime-sync >/dev/null 2>&1; then
    yusei-mime-sync 2>/dev/null || true
elif command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "${XDG_DATA_HOME:-$HOME/.local/share}/applications" 2>/dev/null || true
fi

kill_quietly() {
    killall -q "$1" 2>/dev/null || true
}

start_portal_binary() {
    local description="$1"
    shift
    local candidate
    for candidate in "$@"; do
        if [[ -x "$candidate" ]]; then
            "$candidate" &
            return 0
        fi
    done
    echo "Warning: no $description binary found (checked: $*)" >&2
    return 1
}

# 3. Prefer systemd --user managed portals so services stay tracked with full env
if command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
    systemctl --user stop \
        xdg-desktop-portal.service \
        xdg-desktop-portal-hyprland.service \
        xdg-desktop-portal-gtk.service 2>/dev/null || true

    for proc in \
        xdg-desktop-portal-wlr \
        xdg-desktop-portal-gnome \
        xdg-desktop-portal-kde \
        xdg-desktop-portal-lxqt \
        xdg-desktop-portal-hyprland \
        xdg-desktop-portal-gtk \
        xdg-desktop-portal; do
        kill_quietly "$proc"
    done
    sleep 0.3

    systemctl --user restart \
        xdg-desktop-portal-hyprland.service \
        xdg-desktop-portal-gtk.service
    systemctl --user restart xdg-desktop-portal.service

    # Ensure real-time MIME watcher is active if installed
    if systemctl --user list-unit-files yusei-mime-sync.path >/dev/null 2>&1; then
        systemctl --user start yusei-mime-sync.path 2>/dev/null || true
    fi
else
    # Fallback for non-systemd environments
    for proc in \
        xdg-desktop-portal-wlr \
        xdg-desktop-portal-gnome \
        xdg-desktop-portal-kde \
        xdg-desktop-portal-lxqt \
        xdg-desktop-portal-hyprland \
        xdg-desktop-portal-gtk \
        xdg-desktop-portal; do
        kill_quietly "$proc"
    done
    sleep 0.5

    start_portal_binary "xdg-desktop-portal-hyprland" \
        /usr/lib/xdg-desktop-portal-hyprland \
        /usr/libexec/xdg-desktop-portal-hyprland || true

    start_portal_binary "xdg-desktop-portal-gtk" \
        /usr/lib/xdg-desktop-portal-gtk \
        /usr/libexec/xdg-desktop-portal-gtk || true

    sleep 1

    start_portal_binary "xdg-desktop-portal" \
        /usr/lib/xdg-desktop-portal \
        /usr/libexec/xdg-desktop-portal || true
fi
