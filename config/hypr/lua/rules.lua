-- ==============================================================================
-- yusei-hypr: Window Rules & Layer Rules (lua/rules.lua)
-- ==============================================================================

hl.window_rule({ name = "suppress-maximize-events", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({ name = "fix-xwayland-drags", match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false }, no_focus = true })

for _, r in ipairs({
    { { class = [==[^([Ff]irefox|org.mozilla.firefox|[Ff]irefox-esr|[Ff]irefox-bin)$]==] }, "+browser" },
    { { class = [==[^([Gg]oogle-chrome(-beta|-dev|-unstable)?)$]==] }, "+browser" },
    { { class = [==[^(chrome-.+-Default)$]==] }, "+browser" },
    { { class = [==[^([Cc]hromium)$]==] }, "+browser" },
    { { class = [==[^([Mm]icrosoft-edge(-stable|-beta|-dev|-unstable))$]==] }, "+browser" },
    { { class = [==[^(Brave-browser(-beta|-dev|-unstable)?)$]==] }, "+browser" },
    { { class = [==[^([Tt]horium-browser|[Cc]achy-browser)$]==] }, "+browser" },
    { { class = [==[^(zen-alpha|zen)$]==] }, "+browser" },
    { { class = [==[^(swaync-control-center|swaync-notification-window|swaync-client|class)$]==] }, "+notif" },
    { { title = [==[^(KooL Quick Cheat Sheet)$]==] }, "+KooL_Cheat" },
    { { title = [==[^(KooL Hyprland Settings)$]==] }, "+KooL_Settings" },
    { { class = [==[^(nwg-displays|nwg-look)$]==] }, "+KooL-Settings" },
    { { class = [==[^(Alacritty|kitty|kitty-dropterm)$]==] }, "+terminal" },
    { { class = [==[^([Tt]hunderbird|org.mozilla.Thunderbird)$]==] }, "+email" },
    { { class = [==[^(eu.betterbird.Betterbird)$]==] }, "+email" },
    { { class = [==[^(org.gnome.Evolution)$]==] }, "+email" },
    { { class = [==[^(codium|codium-url-handler|VSCodium)$]==] }, "+projects" },
    { { class = [==[^(VSCode|code|code-url-handler)$]==] }, "+projects" },
    { { class = [==[^(jetbrains-.+)$]==] }, "+projects" },
    { { class = [==[^(dev.zed.Zed|antigravity)$]==] }, "+projects" },
    { { class = [==[^(com.obsproject.Studio)$]==] }, "+screenshare" },
    { { class = [==[^([Dd]iscord|[Ww]ebCord|[Vv]esktop)$]==] }, "+im" },
    { { class = [==[^([Ff]erdium)$]==] }, "+im" },
    { { class = [==[^([Ww]hatsapp-for-linux)$]==] }, "+im" },
    { { class = [==[^(org.telegram.desktop|io.github.tdesktop_x64.TDesktop)$]==] }, "+im" },
    { { class = [==[^(teams-for-linux)$]==] }, "+im" },
    { { class = [==[^(im.riot.Riot|Element)$]==] }, "+im" },
    { { class = [==[^(gamescope)$]==] }, "+games" },
    { { class = [==[^(steam_app_\d+)$]==] }, "+games" },
    { { class = [==[^([Ss]team)$]==] }, "+gamestore" },
    { { title = [==[^([Ll]utris)$]==] }, "+gamestore" },
    { { class = [==[^(com.heroicgameslauncher.hgl)$]==] }, "+gamestore" },
    { { class = [==[^([Tt]hunar|org.gnome.Nautilus|[Pp]cmanfm-qt)$]==] }, "+file-manager" },
    { { class = [==[^(app.drey.Warp)$]==] }, "+file-manager" },
    { { class = [==[^([Ww]aytrogen)$]==] }, "+wallpaper" },
    { { class = [==[^([Aa]udacious)$]==] }, "+multimedia" },
    { { class = [==[^([Mm]pv|vlc)$]==] }, "+multimedia_video" },
    { { title = [==[^(ROG Control)$]==] }, "+settings" },
    { { class = [==[^([Bb]aobab|org.gnome.[Bb]aobab)$]==] }, "+settings" },
    { { class = [==[^(gnome-disks|wihotspot(-gui)?)$]==] }, "+settings" },
    { { title = [==[(Kvantum Manager)]==] }, "+settings" },
    { { class = [==[^(file-roller|org.gnome.FileRoller)$]==] }, "+settings" },
    { { class = [==[^(nm-applet|nm-connection-editor|blueman-manager)$]==] }, "+settings" },
    { { class = [==[^(pavucontrol|org.pulseaudio.pavucontrol|com.saivert.pwvucontrol)$]==] }, "+settings" },
    { { class = [==[^(qt5ct|qt6ct)$]==] }, "+settings" },
    { { class = [==[(xdg-desktop-portal-gtk)]==] }, "+settings" },
    { { class = [==[^(org.kde.polkit-kde-authentication-agent-1)$]==] }, "+settings" },
    { { class = [==[^([Rr]ofi)$]==] }, "+settings" },
    { { class = [==[^(btrfs-assistant)$]==] }, "+settings" },
    { { class = [==[^(timeshift-gtk)$]==] }, "+settings" },
    { { class = [==[^(gnome-system-monitor|org.gnome.SystemMonitor|io.missioncenter.MissionCenter)$]==] }, "+viewer" },
    { { class = [==[^(evince)$]==] }, "+viewer" },
    { { class = [==[^(eog|org.gnome.Loupe)$]==] }, "+viewer" },
}) do
    hl.window_rule({ match = r[1], tag = r[2] })
end

-- Default global opacity baseline (placed BEFORE per-tag overrides)
hl.window_rule({ match = { class = ".*" }, opacity = "0.9 override 0.9 override 0.9 override" })
hl.window_rule({ match = { tag = "multimedia_video" }, no_blur = true, opacity = "1.0 override 1.0 override 1.0 override" })
hl.window_rule({ match = { tag = "multimedia" }, no_blur = true, opacity = "1.0 override 1.0 override 1.0 override" })
hl.window_rule({ match = { tag = "games" }, no_blur = true, immediate = true })

for _, r in ipairs({
    { match = { tag = "KooL_Cheat" }, center = true, float = true, size = "(monitor_w*0.65) (monitor_h*0.9)" },
    { match = { tag = "KooL_Settings" }, center = true, float = true },
    { match = { tag = "KooL-Settings" }, center = true, float = true, size = "(monitor_w*0.7) (monitor_h*0.7)" },
    { match = { tag = "wallpaper" }, center = true, float = true, size = "(monitor_w*0.7) (monitor_h*0.7)" },
    { match = { tag = "settings" }, center = true, float = true, size = "(monitor_w*0.7) (monitor_h*0.7)" },
    { match = { tag = "viewer" }, center = true, float = true },
    { match = { title = "^(ROG Control)$" }, center = true },
    { match = { title = "^(Keybindings)$" }, center = true },
    { match = { class = "^(pavucontrol|org.pulseaudio.pavucontrol|com.saivert.pwvucontrol)$" }, center = true },
    { match = { class = "^([Ff]erdium)$" }, center = true, float = true, size = "(monitor_w*0.6) (monitor_h*0.7)" },
    { match = { class = "([Zz]oom|onedriver|onedriver-launcher)" }, float = true },
    { match = { class = "(org.gnome.Calculator|qalculate-gtk)" }, float = true },
    { match = { class = "^(mpv|com.github.rafostar.Clapper)$" }, float = true },
    { match = { title = "^(Authentication Required)$" }, float = true, center = true },
    { match = { title = "^(Add Folder to Workspace)$" }, float = true, center = true, size = "(monitor_w*0.7) (monitor_h*0.6)" },
    { match = { title = "^(Save As)$" }, float = true, center = true, size = "(monitor_w*0.7) (monitor_h*0.6)" },
    { match = { initial_title = "(Open Files)" }, float = true, size = "(monitor_w*0.7) (monitor_h*0.6)" },
    { match = { title = "^(SDDM Background)$" }, float = true, center = true, size = "(monitor_w*0.16) (monitor_h*0.12)" },
    { match = { class = "^(yad)$" }, float = true, center = true, size = "(monitor_w*0.2) (monitor_h*0.2)" },
    { name = "Whatsapp-zapzap", match = { class = "^([Ww]hatsapp-for-linux|ZapZap|com.rtosta.zapzap)$" }, center = true, size = "(monitor_w*0.6) (monitor_h*0.7)" },
    { name = "Thunar-Progress-bar", match = { class = "^(thunar)$", title = "^(File Operation Progress)$" }, float = true, center = true, size = "(monitor_w*0.26) (monitor_h*0.18)" },
    { match = { class = "^(jetbrains-.+)$" }, no_initial_focus = true },
    { match = { fullscreen = true }, idle_inhibit = "fullscreen" },
}) do
    hl.window_rule(r)
end

for _, op in ipairs({
    { "browser", "0.99 override 0.85 override" },
    { "projects", "0.92 override 0.82 override" },
    { "im", "0.94 override 0.86 override" },
    { "file-manager", "0.90 override 0.80 override" },
    { "terminal", "0.92 override 0.75 override" },
    { "settings", "0.85 override 0.75 override" },
    { "viewer", "0.88 override 0.78 override" },
    { "wallpaper", "0.90 override 0.75 override" },
}) do
    hl.window_rule({ match = { tag = op[1] }, opacity = op[2] })
end

-- Placed AFTER per-tag opacity rules so browser PiP keeps its dedicated opacity
hl.window_rule({ name = "Picture-in-Picture", match = { title = "^(Picture-in-Picture)$" }, float = true, move = "72% 7%", opacity = "0.95 override 0.75 override", pin = true, keep_aspect_ratio = true, size = "(monitor_w*0.3) (monitor_h*0.3)" })

-- Native Yusei Camera studio window (floating centered, always 100% opaque & sharp)
hl.window_rule({ name = "Yusei-Camera", match = { class = "^(dev\\.yusei\\.Camera)$" }, float = true, center = true, size = "(monitor_w*0.68) (monitor_h*0.72)", no_blur = true, opacity = "1.0 override 1.0 override 1.0 override" })

-- Native slide-top animation for dropterm (prevents close ghost-border artifact)
hl.window_rule({ match = { class = "^(kitty-dropterm)$" }, float = true, animation = "slide top" })

-- Layer rules for Waybar, Rofi, SwayNC, and Quickshell overview
for _, ns in ipairs({
    "waybar",
    "rofi",
    "swaync-control-center",
    "swaync-notification-window",
    "notifications",
    "quickshell:overview",
}) do
    hl.layer_rule({ match = { namespace = ns }, blur = true, ignore_alpha = 0.5 })
end
