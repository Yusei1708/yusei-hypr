<div align="center">

```
  ██╗   ██╗██╗   ██╗███████╗███████╗██╗    ██╗  ██╗██╗   ██╗██████╗ ██████╗ 
  ╚██╗ ██╔╝██║   ██║██╔════╝██╔════╝██║    ██║  ██║╚██╗ ██╔╝██╔══██╗██╔══██╗
   ╚████╔╝ ██║   ██║███████╗█████╗  ██║    ███████║ ╚████╔╝ ██████╔╝██████╔╝
    ╚██╔╝  ██║   ██║╚════██║██╔══╝  ██║    ██╔══██║  ╚██╔╝  ██╔═══╝ ██╔══██╗
     ██║   ╚██████╔╝███████║███████╗██║    ██║  ██║   ██║   ██║     ██║  ██║
     ╚═╝    ╚═════╝ ╚══════╝╚══════╝╚═╝    ╚═╝  ╚═╝   ╚═╝   ╚═╝     ╚═╝  ╚═╝
```

# ✨ yusei-hypr ✨
### Modular Material 3 Hyprland Desktop Suite & Automated Installer for Arch Linux
*Fusing End-4's Material 3 (Material You) Design Language with JaKooLit's Battle-Tested Operational Backbone on Hyprland 0.57+ Lua*

<br/>

[![Arch Linux](https://img.shields.io/badge/Arch_Linux-1793D1?style=for-the-badge&logo=archlinux&logoColor=white)](https://archlinux.org/)
[![Hyprland](https://img.shields.io/badge/Hyprland-0.57+-00a8ff?style=for-the-badge&logo=wayland&logoColor=white)](https://hyprland.org/)
[![Design Language](https://img.shields.io/badge/Design-End--4_Material_3-d3bbff?style=for-the-badge)](https://github.com/end-4/dots-hyprland)
[![Operational Core](https://img.shields.io/badge/Core-JaKooLit_Backbone-ff79c6?style=for-the-badge)](https://github.com/JaKooLit/Arch-Hyprland)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue?style=for-the-badge)](LICENSE)

<br/>

[![Latest Release](https://img.shields.io/github/v/release/Yusei1708/yusei-hypr?style=flat-square&logo=github&color=a6e3a1&labelColor=1e1e2e)](https://github.com/Yusei1708/yusei-hypr/releases)
[![GitHub Stars](https://img.shields.io/github/stars/Yusei1708/yusei-hypr?style=flat-square&logo=github&color=86dbd7&labelColor=1e1e2e)](https://github.com/Yusei1708/yusei-hypr/stargazers)
[![Last Commit](https://img.shields.io/github/last-commit/Yusei1708/yusei-hypr?style=flat-square&logo=git&color=b4befe&labelColor=1e1e2e)](https://github.com/Yusei1708/yusei-hypr/commits/main)
[![Test Suites](https://img.shields.io/badge/Tests-10%2F10_Suites_Passing-89b4fa?style=flat-square&logo=checkmarx&labelColor=1e1e2e)](#-verification--testing)

<br/>

[Overview](#-overview--philosophy) •
[Highlights](#-highlights) •
[Architecture](#-system-architecture) •
[Components](#-component-matrix) •
[Yusei Settings](#-yusei-settings-control-center) •
[Installation](#-installation-guide) •
[Updates & Rollback](#-updates-backup--uninstall) •
[IME & Rofi](#️-vietnamese-ime--native-wayland-rofi) •
[Power](#-power--refresh-rate-management) •
[Keybindings](#️-keybindings-reference) •
[License](#-license)

</div>

---

## 💡 Overview & Philosophy

**yusei-hypr** is a complete, non-destructive Wayland desktop suite for **Arch Linux** built on **Hyprland 0.57+**. It separates visual styling from system automation so upgrades, wallpaper theme switches, and user overrides never break core workflows:

| Layer | Design Inspiration | What It Delivers |
| :--- | :--- | :--- |
| **Visual System** | **End-4 Material 3** | Floating Waybar pill islands, centered Rofi cards, SwayNC Material 3 control center, Quickshell desktop overview, expressive bezier physics, and synchronized Wallust Material You palettes across all apps. |
| **Operational Core** | **JaKooLit + Custom Hardening** | Modular Hyprland Lua entrypoint (`config/hypr/lua/*.lua`), 70 operational scripts, singleton daemons, hardware/NVIDIA auto-detection (`scripts/hardware-detect.sh`), bundled `swww 0.9.5`, and strict user config isolation (`userprefs.conf` / `userprefs.lua`). |

---

## 🌟 Highlights

- ⚡ **Modular Hyprland 0.57+ Lua Engine (`config/hypr/hyprland.lua` + `lua/*.lua`)**: Cleanly split across 9 focused Lua modules (`helpers`, `env`, `monitors`, `autostart`, `decorations`, `animations`, `keybinds`, `rules`, `overrides`) with legacy `.conf` mirrors preserved under `config/hypr/legacy/`.
- 🧩 **Native GTK4 Control Center & Web UI (`yusei_settings`)**: Manage 46 Waybar layouts, 54 Waybar styles, 22 Rofi themes, 171 Kitty themes, 17 animation presets, 186 bundled wallpapers, live blur/opacity sliders, Power/Refresh telemetry, Keybinds Cheat Sheet, and System Maintenance with a 5-stage safe apply engine.
- 🇻🇳 **Zero-Flip Vietnamese IME & Native Wayland Rofi (`Fcitx5` + `lib/rofi-no-text-input.c`)**: Configures `ShareInputState=All`, `resetStateWhenFocusIn=No`, `AltTriggerKeys=` (disables solo `Shift_L` toggle), `Items/0=keyboard-us`, and `ModifySurroundingText=True` in `unikey.conf`, paired with an `LD_PRELOAD` Wayland shim (`librofi-no-text-input.so`) so Rofi uses `wl_keyboard` directly without trapping characters in preedit or auto-switching US ↔ VN.
- 🖼️ **Bundled `swww 0.9.5` & Safe Upgrades**: Ships standalone `swww` / `swww-daemon` (`0.9.5`) inside `~/.local/bin` and guards `IgnorePkg = swww awww` inside `[options]` of `pacman.conf` to block unwanted `awww` replacement prompts.
- 🔔 **Single-Slot 3-Second Notification Engine (`bin/notify-send`)**: Non-stacking notification wrapper with SwayNC integration and 21 bundled system icons (`config/swaync/icons/`).
- 🔌 **Waybar Hyprland 0.57+ C Bridge (`lib/waybar-hyprland-compat.c`)**: Scoped `LD_PRELOAD` shim (`bin/waybar`) translating legacy workspace IPC dispatches into Hyprland 0.57+ Lua calls (`hl.dsp.focus`), preserving tray applets during `SIGUSR2` CSS/layout hot-reloads.
- 🔒 **Hardened Lock & DPMS Pipeline**: `LockScreen.sh --lock-and-wait` pre-sleep locking, strict zero-grace `hyprlock` authentication exposing `$PAMFAIL`, 5-button `wlogout` (no hibernate), idempotent `DpmsControl.sh`, and `fadeDpms` disabled to eliminate wake flicker.
- 🧰 **Post-Install App Selector (`scripts/05-optional-apps.sh`)**: TUI/CLI selector for browsers, utilities, `sddm`, `ufw`, `btop`, `cava`, and `pokemon-colorscripts`.

---

## 🏛️ System Architecture

```text
yusei-hypr/
├── LICENSE                         # GNU General Public License v3.0
├── install.sh                      # Interactive & non-interactive (-y) installer
├── update.sh                       # Non-destructive updater (--dry-run, --skip-git, --no-reload)
├── uninstall.sh                    # Snapshot picker uninstaller & service cleanup
├── README.md                       # Project documentation
├── assets/
│   ├── packages/                   # Bundled swww 0.9.5 Arch package archive
│   └── wallpapers/                 # 186 curated wallpapers
├── bin/
│   ├── notify-send                 # Single-slot 3s notification wrapper
│   ├── power-optimizer             # Power profile & display refresh CLI wrapper
│   ├── rofi                        # Native wl_keyboard Rofi wrapper (loads librofi-no-text-input.so)
│   ├── swww / swww-daemon          # Bundled standalone swww 0.9.5 binaries
│   ├── theme-engine.sh             # Dynamic Material You theming CLI wrapper
│   ├── waybar                      # Scoped LD_PRELOAD Waybar 0.57+ Lua IPC wrapper
│   └── yusei-settings              # GTK4 / Web / CLI Control Center launcher
├── lib/
│   ├── rofi-no-text-input.c        # Wayland registry filter shim (hides zwp_text_input_manager_v3 for rofi)
│   └── waybar-hyprland-compat.c    # Waybar IPC compatibility bridge for Hyprland 0.57+
├── yusei_settings/                 # GTK4/Libadwaita + Web Control Center (Python)
│   ├── cli.py                      # Launcher (--gui, --web, --list) & workspace resolver
│   ├── server.py                   # Local HTTP API (/api/keybinds, /api/system/*, /api/power/*)
│   ├── core/                       # Discovery, 5-stage Safety, KeybindParser, Decorations, Power
│   └── ui/                         # GTK4 Adwaita window & Fluent Web UI
├── scripts/
│   ├── hardware-detect.sh          # Standalone GPU (NVIDIA/Intel/AMD), chassis & audio detector
│   ├── 01-detect.sh                # Installer hardware probe shim
│   ├── 02-packages.sh              # Package installer & IgnorePkg = swww awww guard
│   ├── 03-backup.sh                # Timestamped snapshot (~/.config/yusei-hypr-backup-*/ + manifest.json)
│   ├── 04-install-configs.sh       # Safe overlay deployer (protects userprefs, UserConfigs/, fcitx5)
│   ├── 05-optional-apps.sh         # Interactive optional apps TUI/CLI selector
│   ├── 05-verify.sh                # 18-point live system & hardware health verifier
│   ├── launch-daemons.sh           # Singleton daemon supervisor (swww, waybar, swaync, hypridle)
│   ├── power-optimizer.sh          # Eco/Balanced/Turbo profiles + auto 60Hz/Max Hz daemon
│   ├── rollback.sh                 # 1-command snapshot restore engine
│   ├── setup-{nvidia,sddm,services}.sh
│   └── theme-engine.sh             # Wallust / PIL Material You generator & reloader
├── tests/                          # 10 automated regression test suites
│   ├── run-all-tests.sh            # Master E2E test runner (10/10 suites)
│   ├── test_syntax.sh              # bash -n, jq JSON/JSONC, py_compile, luac -p, gcc -fsyntax-only
│   ├── test_docs_and_licensing.sh  # GPL-3.0 licensing & documentation parity checks
│   ├── test_config_isolation.sh    # userprefs, fcitx5 preservation & atomic .so deploy tests
│   ├── test_hardware_detect.sh     # Hardware detection & NVIDIA flag injection tests
│   ├── test_management_scripts.sh  # update.sh, uninstall.sh & rollback.sh tests
│   ├── test_power_optimizer.sh     # Power profiles, sysfs EPP, daemon PID & refresh tests
│   ├── test_dpms_idle.sh           # DPMS, hyprlock, wlogout, notify-send & Lua config tests
│   ├── test_rofi_input.sh          # Rofi Wayland shim C harness, LD_PRELOAD strip & Fcitx5 defaults
│   └── test_hyprsunset.sh          # Night Light state & verification tests
└── config/
    ├── fcitx5/                     # Default config (ShareInputState=All), profile & conf/unikey.conf
    ├── hypr/
    │   ├── hyprland.lua            # Active Hyprland 0.57+ Lua entrypoint
    │   ├── lua/                    # 9 modular files (helpers, env, monitors, autostart, decorations, animations, keybinds, rules, overrides)
    │   ├── legacy/                 # Fallback .conf layout (hyprland, env, autostart, decorations, keybinds, rules)
    │   ├── userprefs.conf          # Layer 8 user overrides (NEVER overwritten; supports userprefs.lua too)
    │   ├── hypridle.conf           # Idle dim → lock → DPMS off → suspend
    │   ├── hyprlock.conf           # Hardened lockscreen (no grace, $PAMFAIL, battery status)
    │   ├── animations/             # 17 animation preset files
    │   ├── scripts/                # 70 operational scripts (incl. Weather.py, DpmsControl.sh, OcrGrab.sh, ScreenRecord.sh)
    │   ├── UserConfigs/            # Optional JaKooLit-style user overrides
    │   └── UserScripts/            # User scripts (incl. Weather.py compatibility shim)
    ├── quickshell/overview/        # Interactive workspace overview (Hyprland Lua dispatchers)
    ├── waybar/                     # Default Material 3 bar + 46 layouts + 54 CSS styles
    ├── rofi/                       # Centered launcher + 22 themes + utility dialogs
    ├── swaync/                     # Control Center + 21 bundled notification icons
    ├── kitty/                      # Terminal setup + 171 themes
    ├── wlogout/                    # 5-button power menu (Lock, Logout, Suspend, Reboot, Shutdown)
    ├── fastfetch/, btop/, cava/, swappy/, wallust/, Kvantum/, qt5ct/, qt6ct/
```

---

## 🧩 Component Matrix

| Category | Component | Role |
| :--- | :--- | :--- |
| **Control Center** | `yusei_settings` | Native GTK4/Libadwaita (`--gui`) & Fluent Web (`--web`) settings center with Keybinds Cheat Sheet |
| **Compositor** | Hyprland `0.57+` | Wayland compositor running modular `hyprland.lua` + `lua/*.lua` |
| **Overview** | Quickshell (`qs -c overview`) | Workspace overview overlay using `hl.dsp.*` dispatches |
| **Status Bar** | Waybar + `libwaybar-hyprland.so` | Floating pill bar with `SIGUSR2` hot-reload and Lua IPC translation |
| **App Launcher** | Rofi (Wayland) + `librofi-no-text-input.so` | Centered card launcher with direct `wl_keyboard` input |
| **Notifications** | SwayNC + `bin/notify-send` | Control Center & single-slot 3-second popup notifications |
| **Wallpaper & Theme** | Bundled `swww 0.9.5` + Wallust | Wallpaper daemon & live Material You color generation |
| **Lock & Idle** | Hyprlock + Hypridle + `DpmsControl.sh` | Zero-grace lockscreen, pre-sleep locking, flicker-free DPMS wake |
| **Vietnamese IME** | Fcitx5 + Unikey | Wayland IME with `ShareInputState=All` and `ModifySurroundingText=True` |
| **Terminal & Tools** | Kitty, Btop, Cava, Fastfetch, Grim/Slurp/Swappy | GPU terminal (`171` themes), monitors, Pokemon greeting, screenshots & OCR |

---

## ⚙️ Yusei Settings (Control Center)

`yusei-settings` provides a unified dashboard to browse, preview, and safely apply themes, decorations, power profiles, and keybinds:

- **Visual Catalog**: Browse 46 Waybar layouts, 54 Waybar styles, 22 Rofi themes, 171 Kitty themes, 17 Hyprland animations, and 186 wallpapers (3-column thumbnail grid).
- **Live Hyprland Controls**: Real-time rounding, opacity, and blur sliders persisted safely to `UserDecorations.conf` and `yusei-decorations.lua`.
- **Keybinds Cheat Sheet (`/api/keybinds`)**: Parses modular `hyprland.lua` (`lua/helpers.lua` + `lua/keybinds.lua`) and `legacy/keybinds.conf` into 12 searchable categories.
- **System Maintenance (`/api/system/*`)**: Live git branch/dirty/commit telemetry, `userprefs.conf` check, 1-click snapshot backup, and upstream update integration.
- **5-Stage Safe Apply Engine**: Previews target files, creates a timestamped snapshot with `manifest.json`, enforces explicit confirmation, applies atomically, and supports 1-click rollback.

```bash
yusei-settings --gui    # Launch native GTK4 / Libadwaita app (or press Super + Shift + Y)
yusei-settings --web    # Launch local Fluent Web UI (http://localhost:8999)
yusei-settings --list   # Print discovered assets in terminal
```

---

## 🚀 Installation Guide

### Prerequisites
- **OS**: Arch Linux (or Arch-based distro), `x86_64`
- **Access**: User account with `sudo`

### Quick Install

```bash
git clone https://github.com/Yusei1708/yusei-hypr.git
cd yusei-hypr
chmod +x install.sh
./install.sh        # Interactive setup wizard (use ./install.sh -y for unattended mode)
```

**Installer stages:**
1. **`01-detect.sh` & `hardware-detect.sh`**: Detects GPU (`NVIDIA`/`Intel`/`AMD`), kernel headers, laptop battery, and ASUS ROG devices.
2. **`02-packages.sh`**: Installs core Wayland stack, PipeWire, Bluetooth, fonts, and pins `IgnorePkg = swww awww` inside `[options]` of `/etc/pacman.conf` while keeping `swww 0.9.5` standalone.
3. **`setup-nvidia.sh` / `setup-services.sh` / `setup-sddm.sh`**: Configures NVIDIA KMS/modeset (`mkinitcpio`, `modprobe`, GRUB/systemd-boot), systemd services, and `simple-sddm-2` SDDM theme.
4. **`03-backup.sh` & `04-install-configs.sh`**: Snapshots existing `~/.config/*` before deploying dotfiles cleanly, compiles `lib/libwaybar-hyprland.so` & `lib/librofi-no-text-input.so` atomically, and preserves user configs (`userprefs.conf`, `userprefs.lua`, `monitors.conf`, `animations.conf`, `UserConfigs/`, `fcitx5/`).
5. **`05-verify.sh` & `05-optional-apps.sh`**: Verifies live hardware/system readiness (18 checks) and offers curated optional apps (`--list-apps`, `--dry-run`, `--cli`).

---

## 🔄 Updates, Backup & Uninstall

### Non-Destructive Updates (`update.sh`)
Updates repo files and overlays system configs without ever overwriting `~/.config/hypr/userprefs.conf`, `UserConfigs/`, `monitors.conf`, `animations.conf`, `power.json`, or `fcitx5/` user files:

```bash
./update.sh             # Interactive update (git pull -> snapshot backup -> overlay sync -> safe reload)
./update.sh -y          # Unattended update
./update.sh --dry-run   # Simulate without modifying disk
./update.sh --skip-git  # Sync local repo changes without git pull
./update.sh --no-reload # Skip compositor/Waybar/SwayNC reload
```

### Automated Snapshots & Instant Rollback
Before `./install.sh` or `./update.sh` writes anything, `scripts/03-backup.sh` creates a timestamped backup in `~/.config/yusei-hypr-backup-<YYYYMMDD_HHMMSS>/` (with `manifest.json`) and updates `~/.config/yusei-hypr-backup-latest`:

```bash
./scripts/rollback.sh                                      # Restore latest snapshot
./scripts/rollback.sh ~/.config/yusei-hypr-backup-20261114_214613
```

### Clean Uninstallation (`uninstall.sh`)
Restores your chosen pre-install backup snapshot via `scripts/rollback.sh`, removes `yusei-hypr` wrappers and shared libs (`libwaybar-hyprland.so`, `librofi-no-text-input.so`), and offers optional systemd/NVIDIA cleanup:

```bash
./uninstall.sh           # Interactive snapshot picker (whiptail/dialog)
./uninstall.sh --cli     # Pure-bash fallback menu
./uninstall.sh --dry-run # Safe simulation
./uninstall.sh -y        # Non-interactive restore from latest snapshot
```

---

## 🇻🇳 Vietnamese IME & Native Wayland Rofi

- **Environment (`config/hypr/lua/env.lua`)**: Exports `XMODIFIERS=@im=fcitx`, `QT_IM_MODULE=fcitx`, `SDL_IM_MODULE=fcitx`, and `GLFW_IM_MODULE=ibus` (intentionally omitting `GTK_IM_MODULE` on Wayland so GTK apps use native Wayland text-input).
- **Consistent State Across Windows (`config/fcitx5/`)**:
  - `config/fcitx5/config` sets `ShareInputState=All`, `resetStateWhenFocusIn=No`, and `AltTriggerKeys=` (disables accidental single-press `Shift_L` switching). Switch between `keyboard-us` and `unikey` explicitly with `Ctrl + Space`.
  - `config/fcitx5/profile` places `keyboard-us` at `Items/0` and `unikey` at `Items/1`.
  - `config/fcitx5/conf/unikey.conf` enables `SurroundingText=True` and `ModifySurroundingText=True`.
- **Native Wayland Rofi Without Switching IM (`bin/rofi` + `lib/rofi-no-text-input.c`)**:
  - Upstream `rofi` 2.x drops `zwp_text_input_v3::preedit_string` buffers until Enter when bound to Wayland IME.
  - `bin/rofi` loads `librofi-no-text-input.so`, which hides `zwp_text_input_manager_v3` from `wl_registry::global` strictly for `rofi`, so Rofi receives immediate `wl_keyboard` keystrokes while leaving Fcitx5's active US/VN state untouched. The shim strips itself from `LD_PRELOAD` in its constructor so child apps launched from Rofi retain full Fcitx5-Unikey input.

---

## ⚡ Power & Refresh Rate Management

`scripts/power-optimizer.sh` (daemonized on laptops via `config/hypr/lua/autostart.lua`) coordinates CPU energy profiles via pure-C `busctl` (falling back to `powerprofilesctl` / `sysfs`) and display refresh rates (`60Hz` on battery ↔ max native Hz on AC):

```bash
power-optimizer --status [--json | --notify]
power-optimizer --set-profile=eco | balanced | turbo
power-optimizer --cycle-profile
power-optimizer --toggle-hz
power-optimizer --auto
```

Override defaults persistently in `~/.config/hypr/userprefs.conf`:
```ini
env = YUSEI_AUTO_60HZ,1
env = YUSEI_AC_PROFILE,balanced
env = YUSEI_BAT_PROFILE,eco
env = YUSEI_POWER_DAEMON,1
```

---

## ⌨️ Keybindings Reference

Default modifier: `$mainMod = SUPER`. Workspace number binds use hardware keycodes (`code:10..19`). Press <kbd>Super</kbd> + <kbd>Shift</kbd> + <kbd>K</kbd> for live searchable keybinds or <kbd>Super</kbd> + <kbd>H</kbd> for the quick cheat sheet.

### Applications, Windows & Navigation
| Key Combination | Dispatcher / Action | Description |
| :--- | :--- | :--- |
| <kbd>Super</kbd> + <kbd>Return</kbd> | `exec, Dropterminal.sh kitty` | Toggle dropdown terminal |
| <kbd>Super</kbd> + <kbd>Shift</kbd> + <kbd>Return</kbd> | `exec, kitty` | Open new terminal (`kitty`) |
| <kbd>Super</kbd> + <kbd>D</kbd> | `exec, pkill -x rofi \|\| rofi -show drun ...` | Application Launcher (`Rofi`) |
| <kbd>Super</kbd> + <kbd>S</kbd> | `exec, RofiSearch.sh` | Web search via Rofi |
| <kbd>Super</kbd> + <kbd>Ctrl</kbd> + <kbd>S</kbd> | `exec, rofi -show window` | Window switcher via Rofi |
| <kbd>Super</kbd> + <kbd>E</kbd> | `exec, thunar` | Open file manager (`Thunar`) |
| <kbd>Super</kbd> + <kbd>B</kbd> | `exec, xdg-open 'https://'` | Open default browser |
| <kbd>Super</kbd> + <kbd>A</kbd> | `exec, OverviewToggle.sh` | Toggle Quickshell desktop overview |
| <kbd>Super</kbd> + <kbd>Shift</kbd> + <kbd>Y</kbd> | `exec, yusei-settings` | Open Yusei Settings Control Center |
| <kbd>Super</kbd> + <kbd>Shift</kbd> + <kbd>E</kbd> | `exec, Kool_Quick_Settings.sh` | Open Quick Settings hub |
| <kbd>Super</kbd> + <kbd>Shift</kbd> + <kbd>K</kbd> | `exec, KeyBinds.sh` | Searchable keybinds menu |
| <kbd>Super</kbd> + <kbd>H</kbd> | `exec, KeyHints.sh` | Quick keybinding hints |
| <kbd>Super</kbd> + <kbd>Q</kbd> / <kbd>Super</kbd> + <kbd>C</kbd> | `killactive` | Close active window |
| <kbd>Super</kbd> + <kbd>Shift</kbd> + <kbd>Q</kbd> | `exec, KillActiveProcess.sh` | Force kill active process |
| <kbd>Super</kbd> + <kbd>Space</kbd> | `togglefloating` | Toggle floating mode for active window |
| <kbd>Super</kbd> + <kbd>Alt</kbd> + <kbd>Space</kbd> | `exec, ToggleAllFloating.sh` | Toggle floating for all windows |
| <kbd>Super</kbd> + <kbd>Shift</kbd> + <kbd>F</kbd> | `fullscreen` | Toggle fullscreen mode |
| <kbd>Super</kbd> + <kbd>Ctrl</kbd> + <kbd>F</kbd> | `fullscreen, 1` | Maximize window (keep Waybar visible) |
| <kbd>Super</kbd> + <kbd>P</kbd> / <kbd>Super</kbd> + <kbd>G</kbd> | `pseudo` / `togglegroup` | Pseudotile / window group tabbing |
| <kbd>Super</kbd> + <kbd>Tab</kbd> (`Super + Tab`) | `workspace, m+1` | Cycle to next workspace |
| <kbd>Super</kbd> + <kbd>Shift</kbd> + <kbd>Tab</kbd> (`Super + Shift + Tab`) | `workspace, m-1` | Cycle to previous workspace |
| <kbd>Alt</kbd> + <kbd>Tab</kbd> (`Alt + Tab`) | `cyclenext` + `alterzorder top` | Cycle focus to next window & raise |
| <kbd>Super</kbd> + <kbd>Arrows</kbd> / <kbd>Ctrl</kbd> / <kbd>Shift</kbd> / <kbd>Alt</kbd> | `movefocus` / `movewindow` / `resizeactive` / `swapwindow` | Move focus, window position, resize (-/+50px), or swap |
| <kbd>Super</kbd> + <kbd>1..0</kbd> (`code:10..19`) | `workspace` / `movetoworkspace` / `silent` (+Shift / +Ctrl) | Switch or move windows across Workspaces 1–10 |
| <kbd>Super</kbd> + <kbd>U</kbd> / <kbd>Super</kbd> + <kbd>Z</kbd> | `togglespecialworkspace` / `magic` | Toggle scratchpad / magic workspace (+Shift moves window) |
| <kbd>Super</kbd> + <kbd>Shift</kbd> + <kbd>M</kbd> / <kbd>B</kbd> | `togglespecialworkspace, music` / `monitor` | Toggle Spotify music / `btop` monitor scratchpad |
| <kbd>Super</kbd> + <kbd>LMB</kbd> / <kbd>RMB</kbd> | `movewindow` / `resizewindow` | Mouse drag move / resize |

### Utilities, Media, Screenshots & Hardware Fn Keys
| Key Combination | Command | Action |
| :--- | :--- | :--- |
| <kbd>Super</kbd> + <kbd>T</kbd> / <kbd>Super</kbd> + <kbd>W</kbd> | `ThemeChanger.sh` / `WallpaperSelect.sh` | Global theme switcher / wallpaper picker |
| <kbd>Super</kbd> + <kbd>Alt</kbd> + <kbd>V</kbd> / <kbd>E</kbd> / <kbd>C</kbd> | `ClipManager.sh` / `RofiEmoji.sh` / `RofiCalc.sh` | Clipboard history, emoji picker, calculator |
| <kbd>Super</kbd> + <kbd>N</kbd> / <kbd>Super</kbd> + <kbd>Shift</kbd> + <kbd>N</kbd> | `Hyprsunset.sh toggle` / `swaync-client -t -sw` | Night Light toggle / SwayNC panel |
| <kbd>Super</kbd> + <kbd>Alt</kbd> + <kbd>R</kbd> | `Refresh.sh` | Reload Hyprland config, Quickshell, Waybar & SwayNC |
| <kbd>Super</kbd> + <kbd>Shift</kbd> + <kbd>P</kbd> | `power-optimizer.sh --toggle-hz` | Toggle 60Hz ↔ max native refresh rate |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>L</kbd> / <kbd>P</kbd> / <kbd>Delete</kbd> | `LockScreen.sh` / `Wlogout.sh` / `exit` | Lock screen, power menu, exit Hyprland |
| <kbd>Super</kbd> + <kbd>Print</kbd> / <kbd>Shift+Print</kbd> / <kbd>Shift+S</kbd> | `ScreenShot.sh` (`--now`, `--area`, `--swappy`) | Fullscreen, region, and annotated screenshots |
| <kbd>Super</kbd> + <kbd>Shift</kbd> + <kbd>R</kbd> / <kbd>+Alt+R</kbd> | `ScreenRecord.sh` (`--toggle`, `--region`) | Fullscreen / region screen recording |
| <kbd>Super</kbd> + <kbd>Alt</kbd> + <kbd>T</kbd> | `OcrGrab.sh` | OCR text grab (`eng+vie`) to clipboard |
| <kbd>XF86AudioRaiseVolume</kbd> / <kbd>LowerVolume</kbd> / <kbd>Mute</kbd> | `Volume.sh --inc` / `--dec` / `--toggle` | Output volume & mute controls |
| <kbd>XF86AudioPlay</kbd> / <kbd>Pause</kbd> / <kbd>Next</kbd> / <kbd>Prev</kbd> | `MediaCtrl.sh --pause` / `--nxt` / `--prv` | Media playback controls |
| <kbd>XF86MonBrightnessUp</kbd> / <kbd>Down</kbd> | `Brightness.sh --inc` / `--dec` | Screen backlight controls |

---

## ✅ Verification & Testing

Run the full automated regression suite (`10` suites covering syntax, docs/licensing, config isolation, hardware detect, management scripts, power optimizer, DPMS/idle, Rofi Wayland shim + Fcitx5, Hyprsunset, and `yusei_settings` unit tests) plus the live system verifier:

```bash
./tests/run-all-tests.sh      # Master E2E runner (10/10 suites)
./scripts/05-verify.sh --soft # 18-point live system diagnostics
```

---

## 📜 License

This project is licensed under the **GNU General Public License v3.0 (GPL-3.0)**.

```text
                    GNU GENERAL PUBLIC LICENSE
                       Version 3, 29 June 2007

 Copyright (C) 2026 yusei-hypr contributors <https://github.com/Yusei1708/yusei-hypr>
 Everyone is permitted to copy and distribute verbatim copies
 of this license document, but changing it is not allowed.
```

See the [LICENSE](LICENSE) file in the repository root for complete legal terms.

---

<div align="center">

**Maintained with ❤️ by [yusei1708](https://github.com/Yusei1708)**

</div>
