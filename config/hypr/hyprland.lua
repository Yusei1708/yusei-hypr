-- ==============================================================================
-- yusei-hypr: Universal Hyprland 0.57+ Lua Configuration (hyprland.lua)
-- Combining End-4 Material 3 Design System with JaKooLit Operational Backbone
-- ==============================================================================

--------------------------------------------------------------------------------
-- 1. DIRECTORIES, HELPERS & PALETTE
--------------------------------------------------------------------------------
local home        = os.getenv("HOME")
local scriptsDir  = home .. "/.config/hypr/scripts"
local userScripts = home .. "/.config/hypr/UserScripts"

local terminal    = "kitty"
local fileManager = "thunar"
local rofiMenu    = "pkill -x rofi || rofi -show drun -modi drun,filebrowser,run,window"

local function trim(s)
    return s:match("^%s*(.-)%s*$")
end

local function each_clean_line(path, fn)
    local f = io.open(path, "r")
    if not f then return end
    for line in f:lines() do
        local clean = trim(line:gsub("#.*$", ""))
        if clean ~= "" and fn(clean) == false then break end
    end
    f:close()
end

local function file_exists(path)
    local f = io.open(path, "r")
    if f then f:close() return true end
    return false
end

local function parse_bool(val)
    local l = val:lower()
    if l == "true" or l == "1" or l == "yes" or l == "on" then return true end
    if l == "false" or l == "0" or l == "no" or l == "off" then return false end
    return nil
end

local palette = {}
for _, path in ipairs({
    home .. "/.config/hypr/colors.conf",
    home .. "/.config/hypr/wallust/wallust-hyprland.conf",
}) do
    each_clean_line(path, function(line)
        local k, v = line:match("^%$(color%d+)%s*=%s*(rgb%([^%)]+%))")
        if not k then k, v = line:match("^%$(%w+)%s*=%s*(rgba?%([^%)]+%))") end
        if k and v then palette[k] = v end
    end)
end

--------------------------------------------------------------------------------
-- 2. ENVIRONMENT VARIABLES
--------------------------------------------------------------------------------
local env_aq = os.getenv("AQ_DRM_DEVICES")
if env_aq and env_aq ~= "" then hl.env("AQ_DRM_DEVICES", env_aq) end

for _, pair in ipairs({
    { "XDG_CURRENT_DESKTOP", "Hyprland" },
    { "XDG_SESSION_DESKTOP", "Hyprland" },
    { "XDG_SESSION_TYPE", "wayland" },
    { "GDK_BACKEND", "wayland,x11,*" },
    { "CLUTTER_BACKEND", "wayland" },
    { "QT_QPA_PLATFORM", "wayland;xcb" },
    { "QT_AUTO_SCREEN_SCALE_FACTOR", "1" },
    { "QT_WAYLAND_DISABLE_WINDOWDECORATION", "1" },
    { "QT_QPA_PLATFORMTHEME", "qt6ct" },
    { "QT_QUICK_CONTROLS_STYLE", "org.hyprland.style" },
    { "GDK_SCALE", "1" },
    { "QT_SCALE_FACTOR", "1" },
    { "MOZ_ENABLE_WAYLAND", "1" },
    { "ELECTRON_OZONE_PLATFORM_HINT", "auto" },
    { "XMODIFIERS", "@im=fcitx" },
    { "QT_IM_MODULE", "fcitx" },
    { "GLFW_IM_MODULE", "ibus" },
    { "HYPRCURSOR_THEME", "Bibata-Modern-Ice" },
    { "HYPRCURSOR_SIZE", "24" },
    { "XCURSOR_SIZE", "24" },
}) do
    hl.env(pair[1], pair[2])
end

-- PATH priority: ensure ~/.local/bin is first for wrappers and yusei CLI tools
local current_path = os.getenv("PATH") or "/usr/local/bin:/usr/bin:/bin"
local local_bin = home .. "/.local/bin"
if current_path ~= local_bin and current_path:sub(1, #local_bin + 1) ~= (local_bin .. ":") then
    hl.env("PATH", local_bin .. ":" .. current_path)
end

local function should_load_nvidia()
    local sourced = false
    each_clean_line(home .. "/.config/hypr/hyprland.conf", function(clean)
        local src = clean:match("^source%s*=%s*(.+)$")
        if src and src:match("nvidia%.conf") then sourced = true return false end
    end)
    if sourced then return true end
    if not file_exists("/proc/driver/nvidia/version") then return false end
    for idx = 0, 5 do
        local uev = io.open("/sys/class/drm/card" .. idx .. "/device/uevent", "r")
        if uev then
            local content = uev:read("*a") or ""
            uev:close()
            if content:match("DRIVER=i915") or content:match("DRIVER=amdgpu") or content:match("DRIVER=xe") then
                return false
            end
        end
    end
    return true
end

local nvidia_enabled = should_load_nvidia()

local function load_custom_env(filepath)
    each_clean_line(filepath, function(clean)
        local k, v = clean:match("^env%s*=%s*([^,]+)%s*,%s*(.+)$")
        if k and v then pcall(function() hl.env(trim(k), trim(v)) end) end
    end)
end
load_custom_env(home .. "/.config/hypr/UserConfigs/ENVariables.conf")
if nvidia_enabled then load_custom_env(home .. "/.config/hypr/nvidia.conf") end
load_custom_env(home .. "/.config/hypr/userprefs.conf")

--------------------------------------------------------------------------------
-- 3. MONITORS & DYNAMIC WORKSPACE RULES
--------------------------------------------------------------------------------
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "1",
})

local function load_custom_monitors(filepath)
    each_clean_line(filepath, function(clean)
        local mon_args = clean:match("^monitor%s*=%s*(.+)$")
        if not mon_args then return end
        local parts = {}
        for part in (mon_args .. ","):gmatch("([^,]*),") do table.insert(parts, trim(part)) end
        if #parts >= 2 and (parts[2] == "disable" or parts[2] == "disabled") then
            pcall(function() hl.monitor({ output = parts[1], disabled = true }) end)
        elseif #parts >= 4 then
            local spec = { output = parts[1], mode = parts[2], position = parts[3], scale = parts[4] }
            local i = 5
            while i + 1 <= #parts do
                local opt, val = parts[i], parts[i + 1]
                if (opt == "mirror" or opt == "cm" or opt == "icc") and val ~= "" then
                    spec[opt] = val; i = i + 2
                elseif (opt == "bitdepth" or opt == "transform" or opt == "vrr" or opt == "sdrbrightness" or opt == "sdrsaturation") and tonumber(val) then
                    spec[opt] = tonumber(val); i = i + 2
                else
                    i = i + 1
                end
            end
            pcall(function() hl.monitor(spec) end)
        end
    end)
end

for _, p in ipairs({
    home .. "/.config/hypr/monitors.conf",
    home .. "/.config/hypr/Monitors.conf",
    home .. "/.config/hypr/UserConfigs/LaptopDisplay.conf",
    home .. "/.config/hypr/userprefs.conf",
}) do
    load_custom_monitors(p)
end

local function parse_css_gap(val)
    local n = tonumber(val)
    if n then return n end
    local nums = {}
    for tok in val:gmatch("%S+") do
        local t = tonumber(tok)
        if not t then return nil end
        table.insert(nums, t)
    end
    if #nums == 2 then return { top = nums[1], bottom = nums[1], left = nums[2], right = nums[2] } end
    if #nums == 4 then return { top = nums[1], right = nums[2], bottom = nums[3], left = nums[4] } end
    return nil
end

local ws_inv_bool = { rounding = "no_rounding", border = "no_border", shadow = "no_shadow" }
local ws_gap_keys = { gapsin = "gaps_in", gaps_in = "gaps_in", gapsout = "gaps_out", gaps_out = "gaps_out", floatgaps = "float_gaps", float_gaps = "float_gaps" }
local ws_str_keys = { monitor = "monitor", ["on-created-empty"] = "on_created_empty", on_created_empty = "on_created_empty", defaultName = "default_name", default_name = "default_name", animation = "animation", layout = "layout" }

local function load_custom_workspaces(filepath)
    each_clean_line(filepath, function(clean)
        local ws_args = clean:match("^workspace%s*=%s*(.+)$")
        if not ws_args then return end
        local parts = {}
        for part in (ws_args .. ","):gmatch("([^,]*),") do table.insert(parts, trim(part)) end
        local ws_id = parts[1]
        if not ws_id or ws_id == "" or #parts < 2 then return end
        local spec, has_opts = { workspace = ws_id }, false
        for i = 2, #parts do
            local k, v = parts[i]:match("^([^:]+):(.*)$")
            if k and v then
                k, v = trim(k), trim(v)
                if k == "default" or k == "persistent" or k == "decorate" then
                    local b = parse_bool(v); if b ~= nil then spec[k] = b; has_opts = true end
                elseif ws_inv_bool[k] then
                    local b = parse_bool(v); if b ~= nil then spec[ws_inv_bool[k]] = not b; has_opts = true end
                elseif ws_gap_keys[k] then
                    local g = parse_css_gap(v); if g ~= nil then spec[ws_gap_keys[k]] = g; has_opts = true end
                elseif (k == "bordersize" or k == "border_size") and tonumber(v) then
                    spec.border_size = tonumber(v); has_opts = true
                elseif ws_str_keys[k] and v ~= "" then
                    spec[ws_str_keys[k]] = v; has_opts = true
                elseif k == "layoutopt" then
                    local lk, lv = v:match("^([^:]+):(.*)$")
                    if lk and lv then
                        spec.layout_opts = spec.layout_opts or {}
                        spec.layout_opts[lk] = lv
                        has_opts = true
                    end
                end
            end
        end
        if has_opts then pcall(function() hl.workspace_rule(spec) end) end
    end)
end

for _, p in ipairs({
    home .. "/.config/hypr/workspaces.conf",
    home .. "/.config/hypr/UserConfigs/WorkSpaceRules.conf",
    home .. "/.config/hypr/userprefs.conf",
}) do
    load_custom_workspaces(p)
end

--------------------------------------------------------------------------------
-- 4. AUTOSTART DAEMONS & SUPERVISOR
--------------------------------------------------------------------------------
hl.on("hyprland.start", function()
    for _, cmd in ipairs({
        "dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE",
        "systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE",
        "if [ -x '" .. scriptsDir .. "/launch-daemons.sh' ]; then '" .. scriptsDir .. "/launch-daemons.sh'; else pidof swww-daemon >/dev/null 2>&1 || swww-daemon --format xrgb & pidof waybar >/dev/null 2>&1 || waybar & pidof swaync >/dev/null 2>&1 || swaync & pidof hypridle >/dev/null 2>&1 || hypridle & fi",
        "qs -c overview",
        "fcitx5 -d --replace",
        scriptsDir .. "/Dropterminal.sh kitty &",
        "nm-applet --indicator",
        "blueman-applet",
        "wl-paste --type text --watch cliphist store",
        "wl-paste --type image --watch cliphist store",
        scriptsDir .. "/Polkit.sh",
        scriptsDir .. "/PortalHyprland.sh",
        scriptsDir .. "/Hyprsunset.sh init",
        scriptsDir .. "/ChangeLayout.sh init",
        "([ -d /sys/class/power_supply/BAT0 ] || ls /sys/class/power_supply/BAT* >/dev/null 2>&1) && " .. scriptsDir .. "/power-optimizer.sh --daemon &",
    }) do
        hl.exec_cmd(cmd)
    end

    for _, filepath in ipairs({
        home .. "/.config/hypr/UserConfigs/Startup_Apps.conf",
        home .. "/.config/hypr/userprefs.conf",
    }) do
        each_clean_line(filepath, function(clean)
            local cmd = clean:match("^exec%-once%s*=%s*(.+)$") or clean:match("^exec%s*=%s*(.+)$")
            if cmd then pcall(function() hl.exec_cmd(cmd) end) end
        end)
    end
end)

hl.on("config.reloaded", function()
    hl.exec_cmd(scriptsDir .. "/ChangeLayout.sh init")
    hl.exec_cmd("if [ -f '" .. userScripts .. "/RainbowBorders.sh' ]; then bash '" .. userScripts .. "/RainbowBorders.sh' & elif [ -f '" .. scriptsDir .. "/RainbowBorders.sh' ]; then bash '" .. scriptsDir .. "/RainbowBorders.sh' & fi")
end)

hl.on("workspace.created", function(ws)
    if ws.name == "special:music" and ws.is_empty then hl.exec_cmd("spotify")
    elseif ws.name == "special:monitor" and ws.is_empty then hl.exec_cmd("kitty -e btop") end
end)

--------------------------------------------------------------------------------
-- 5. GENERAL & CORE SETTINGS
--------------------------------------------------------------------------------
hl.config({
    general = {
        gaps_in = 2, gaps_out = 4, border_size = 2,
        resize_on_border = true, allow_tearing = true, layout = "dwindle",
        col = {
            active_border   = palette.color12 or palette.primary or "rgb(975836)",
            inactive_border = palette.color10 or palette.outline or "rgb(45292A)",
        },
    },
    decoration = {
        rounding = 10, rounding_power = 2,
        active_opacity = 0.9, inactive_opacity = 0.9, fullscreen_opacity = 1.0,
        dim_inactive = true, dim_strength = 0.1, dim_special = 0.8,
        shadow = {
            enabled = true, range = 3, render_power = 1,
            color = palette.color12 or "rgb(975836)",
            color_inactive = palette.color10 or "rgb(45292A)",
        },
        blur = {
            enabled = true, size = 5, passes = 2, vibrancy = 0.1696,
            xray = true, ignore_opacity = true, special = true, popups = true, new_optimizations = true,
        },
    },
    group = {
        col = { border_active = palette.color15 or "rgb(DEEBE6)" },
        groupbar = { col = { active = palette.color0 or "rgb(080000)" } },
    },
    animations = { enabled = true },
    input = {
        kb_layout = "us", repeat_rate = 50, repeat_delay = 300,
        numlock_by_default = true, left_handed = false, follow_mouse = 1,
        sensitivity = 0, float_switch_override_focus = false,
        touchpad = {
            natural_scroll = true, tap_to_click = true, disable_while_typing = true,
            clickfinger_behavior = false, middle_button_emulation = false, drag_lock = false,
        },
        touchdevice = { enabled = true },
        tablet = { transform = 0, left_handed = 0 },
    },
    dwindle = { preserve_split = true },
    master = { new_status = "master", new_on_top = true, mfact = 0.5 },
    misc = {
        disable_hyprland_logo = true, disable_splash_rendering = true, disable_watchdog_warning = true,
        force_default_wallpaper = 0, vrr = 0, mouse_move_enables_dpms = true, key_press_enables_dpms = true,
        enable_swallow = true, swallow_regex = "^(kitty|Alacritty)$", focus_on_activate = true,
        initial_workspace_tracking = 0, middle_click_paste = false, enable_anr_dialog = true,
        anr_missed_pings = 15, allow_session_lock_restore = true, on_focus_under_fullscreen = 1,
    },
    ecosystem = { no_update_news = true, no_donation_nag = true },
    xwayland = { enabled = true, force_zero_scaling = true },
    binds = { workspace_back_and_forth = true, allow_workspace_cycles = true, pass_mouse_when_bound = false },
    render = { direct_scanout = 0 },
    cursor = { sync_gsettings_theme = true, no_hardware_cursors = 0, enable_hyprcursor = true, warp_on_change_workspace = 2, no_warps = true, zoom_factor = 1.0 },
    gestures = {
        workspace_swipe_distance = 500, workspace_swipe_invert = true,
        workspace_swipe_min_speed_to_force = 30, workspace_swipe_cancel_ratio = 0.5,
        workspace_swipe_create_new = true, workspace_swipe_forever = true,
    },
})

hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
hl.gesture({ fingers = 3, direction = "up", action = function() hl.exec_cmd(scriptsDir .. "/OverviewToggle.sh") end })
hl.gesture({ fingers = 4, direction = "up", action = function() hl.exec_cmd(scriptsDir .. "/ZoomCursor.sh in") end })
hl.gesture({ fingers = 4, direction = "down", action = function() hl.exec_cmd(scriptsDir .. "/ZoomCursor.sh out") end })
hl.device({ name = "dell0ab2:00-27c6:0d43-touchpad", enabled = true })

--------------------------------------------------------------------------------
-- 6. ANIMATIONS & CURVES (dynamic bridge for animations.conf & UserAnimations.conf)
--------------------------------------------------------------------------------
for _, c in ipairs({
    { "wind", {0.05, 0.9}, {0.1, 1.05} },
    { "winIn", {0.1, 1.1}, {0.1, 1.1} },
    { "winOut", {0.3, -0.3}, {0, 1} },
    { "liner", {1, 1}, {1, 1} },
    { "overshot", {0.05, 0.9}, {0.1, 1.05} },
    { "smoothOut", {0.5, 0}, {0.99, 0.99} },
    { "smoothIn", {0.5, -0.5}, {0.68, 1.5} },
    { "expressive", {0.05, 0.9}, {0.1, 1.05} },
    { "snappy", {0.35, 0.0}, {0.15, 1.0} },
    { "standard", {0.2, 0.0}, {0.0, 1.0} },
}) do
    hl.curve(c[1], { type = "bezier", points = { c[2], c[3] } })
end

for _, a in ipairs({
    { leaf = "global",           enabled = true, speed = 10,  bezier = "default" },
    { leaf = "windows",          enabled = true, speed = 4.5, bezier = "wind",       style = "popin 75%" },
    { leaf = "windowsIn",        enabled = true, speed = 5,   bezier = "winIn",      style = "slide" },
    { leaf = "windowsOut",       enabled = true, speed = 3.5, bezier = "snappy",     style = "popin 80%" },
    { leaf = "windowsMove",      enabled = true, speed = 4,   bezier = "wind",       style = "slide" },
    { leaf = "border",           enabled = true, speed = 1,   bezier = "liner" },
    { leaf = "borderangle",      enabled = true, speed = 100, bezier = "liner",      style = "loop" },
    { leaf = "fade",             enabled = true, speed = 3,   bezier = "smoothOut" },
    { leaf = "workspaces",       enabled = true, speed = 5,   bezier = "overshot",   style = "slide" },
    { leaf = "specialWorkspace", enabled = true, speed = 4.5, bezier = "expressive", style = "slidevert" },
}) do
    hl.animation(a)
end
hl.animation({ leaf = "fadeDpms", enabled = false })

local function load_custom_animations(filepath, depth, state)
    depth = depth or 0
    if depth > 3 then return end
    local dir = filepath:match("^(.*)/[^/]+$") or (home .. "/.config/hypr")
    each_clean_line(filepath, function(clean)
        local src = clean:match("^source%s*=%s*(.+)$")
        if src then
            src = src:gsub("^~", home):gsub("%$HOME", home)
            if src:sub(1, 2) == "./" then src = dir .. "/" .. src:sub(3)
            elseif src:sub(1, 1) ~= "/" then src = dir .. "/" .. src end
            load_custom_animations(src, depth + 1, state)
            return
        end
        local anim_en = clean:match("^enabled%s*=%s*(%S+)")
        if anim_en then
            local b = parse_bool(anim_en)
            if b ~= nil then pcall(function() hl.config({ animations = { enabled = b } }) end) end
            return
        end
        local bez_name, x1, y1, x2, y2 = clean:match("^bezier%s*=%s*([%w_%-]+)%s*,%s*([%d%.%-]+)%s*,%s*([%d%.%-]+)%s*,%s*([%d%.%-]+)%s*,%s*([%d%.%-]+)")
        if bez_name then
            pcall(function() hl.curve(bez_name, { type = "bezier", points = { {tonumber(x1), tonumber(y1)}, {tonumber(x2), tonumber(y2)} } }) end)
            return
        end
        local leaf, en, spd, bez, extra = clean:match("^animation%s*=%s*([%w_%-]+)%s*,%s*([%d%a]+)%s*,%s*([%d%.]+)%s*,%s*([%w_%-]+)%s*,?%s*(.*)")
        if leaf then
            local style = extra and extra ~= "" and trim(extra) or nil
            local is_en = (parse_bool(en) == true)
            if state and leaf == "fadeDpms" then state.fade_dpms_enabled = is_en end
            pcall(function()
                local spd_num = math.max(0.1, math.min(100, tonumber(spd) or 5))
                local def = { leaf = leaf, enabled = is_en, speed = spd_num, bezier = bez }
                if style and style ~= "" then def.style = style end
                hl.animation(def)
            end)
            return
        end
        local leaf_dis, en_dis = clean:match("^animation%s*=%s*([%w_%-]+)%s*,%s*(%w+)%s*$")
        if leaf_dis then
            local is_en = (parse_bool(en_dis) == true)
            if state and leaf_dis == "fadeDpms" then state.fade_dpms_enabled = is_en end
            if parse_bool(en_dis) == false then
                pcall(function() hl.animation({ leaf = leaf_dis, enabled = false }) end)
            end
        end
    end)
end

local anim_state = {}
load_custom_animations(home .. "/.config/hypr/animations.conf", 0, anim_state)
load_custom_animations(home .. "/.config/hypr/UserConfigs/UserAnimations.conf", 0, {})
if anim_state.fade_dpms_enabled ~= true then
    pcall(function() hl.animation({ leaf = "fadeDpms", enabled = false }) end)
end

--------------------------------------------------------------------------------
-- 7. KEYBINDINGS
--------------------------------------------------------------------------------
local mainMod = "SUPER"

local function bindCommand(keys, command, flags)
    hl.bind(keys, hl.dsp.exec_cmd(command), flags)
end

-- Core Applications and menus
bindCommand(mainMod .. " + Return", scriptsDir .. "/Dropterminal.sh kitty")
bindCommand(mainMod .. " + SHIFT + Return", terminal)
bindCommand(mainMod .. " + D", rofiMenu, { release = true })
bindCommand(mainMod .. " + B", "xdg-open 'https://'")
bindCommand(mainMod .. " + A", scriptsDir .. "/OverviewToggle.sh")
bindCommand(mainMod .. " + E", fileManager)
bindCommand(mainMod .. " + T", scriptsDir .. "/ThemeChanger.sh", { release = true })
bindCommand(mainMod .. " + H", scriptsDir .. "/KeyHints.sh")
bindCommand(mainMod .. " + ALT + R", scriptsDir .. "/Refresh.sh")
bindCommand(mainMod .. " + ALT + E", scriptsDir .. "/RofiEmoji.sh", { release = true })
bindCommand(mainMod .. " + S", scriptsDir .. "/RofiSearch.sh", { release = true })
bindCommand(mainMod .. " + CTRL + S", "rofi -show window", { release = true })
bindCommand(mainMod .. " + ALT + O", scriptsDir .. "/ChangeBlur.sh")
bindCommand(mainMod .. " + SHIFT + G", scriptsDir .. "/GameMode.sh")
bindCommand(mainMod .. " + ALT + L", scriptsDir .. "/ChangeLayout.sh")
bindCommand(mainMod .. " + ALT + V", scriptsDir .. "/ClipManager.sh", { release = true })
bindCommand(mainMod .. " + CTRL + R", scriptsDir .. "/RofiThemeSelector.sh", { release = true })
bindCommand(mainMod .. " + CTRL + SHIFT + R", "pkill -x rofi || true; " .. scriptsDir .. "/RofiThemeSelector-modified.sh", { release = true })
bindCommand(mainMod .. " + SHIFT + Y", "yusei-settings")

-- Media, Wallpapers & Tools
bindCommand(mainMod .. " + CTRL + M", userScripts .. "/RofiBeats.sh", { release = true })
bindCommand(mainMod .. " + SHIFT + O", userScripts .. "/ZshChangeTheme.sh", { release = true })
bindCommand(mainMod .. " + W", userScripts .. "/WallpaperSelect.sh", { release = true })
bindCommand(mainMod .. " + SHIFT + W", userScripts .. "/WallpaperEffects.sh", { release = true })
bindCommand("CTRL + ALT + W", userScripts .. "/WallpaperRandom.sh")
bindCommand(mainMod .. " + ALT + C", userScripts .. "/RofiCalc.sh", { release = true })

-- Screen Recording & OCR Grabber (v1.5.0 Power Tools)
bindCommand(mainMod .. " + SHIFT + R", scriptsDir .. "/ScreenRecord.sh --toggle")
bindCommand(mainMod .. " + SHIFT + ALT + R", scriptsDir .. "/ScreenRecord.sh --region")
bindCommand(mainMod .. " + ALT + T", scriptsDir .. "/OcrGrab.sh")

-- Window & Layout Controls
hl.bind(mainMod .. " + SHIFT + F", hl.dsp.window.fullscreen({ action = "toggle" }))
hl.bind(mainMod .. " + CTRL + F", hl.dsp.window.fullscreen({ action = "toggle", mode = "maximized" }))
hl.bind(mainMod .. " + Space", hl.dsp.window.float({ action = "toggle" }))
bindCommand(mainMod .. " + ALT + Space", scriptsDir .. "/ToggleAllFloating.sh")
bindCommand(mainMod .. " + CTRL + ALT + B", "pkill -SIGUSR1 waybar")
bindCommand(mainMod .. " + CTRL + B", scriptsDir .. "/WaybarStyles.sh", { release = true })
bindCommand(mainMod .. " + ALT + B", scriptsDir .. "/WaybarLayout.sh", { release = true })
bindCommand(mainMod .. " + N", scriptsDir .. "/Hyprsunset.sh toggle")
hl.bind(mainMod .. " + CTRL + O", hl.dsp.window.set_prop({ prop = "opaque", value = "toggle" }))
bindCommand(mainMod .. " + CTRL + SHIFT + O", scriptsDir .. "/ToggleOpacity.sh")
bindCommand(mainMod .. " + SHIFT + K", scriptsDir .. "/KeyBinds.sh", { release = true })
bindCommand(mainMod .. " + SHIFT + A", scriptsDir .. "/Animations.sh", { release = true })

-- Screenshots
bindCommand("ALT + Print", scriptsDir .. "/ScreenShot.sh --active")
bindCommand(mainMod .. " + Print", scriptsDir .. "/ScreenShot.sh --now")
bindCommand(mainMod .. " + SHIFT + Print", scriptsDir .. "/ScreenShot.sh --area")
bindCommand(mainMod .. " + CTRL + Print", scriptsDir .. "/ScreenShot.sh --in5")
bindCommand(mainMod .. " + CTRL + SHIFT + Print", scriptsDir .. "/ScreenShot.sh --in10")
bindCommand(mainMod .. " + F6", scriptsDir .. "/ScreenShot.sh --now")
bindCommand(mainMod .. " + SHIFT + F6", scriptsDir .. "/ScreenShot.sh --area")
bindCommand(mainMod .. " + CTRL + F6", scriptsDir .. "/ScreenShot.sh --in5")
bindCommand(mainMod .. " + ALT + F6", scriptsDir .. "/ScreenShot.sh --in10")
bindCommand("ALT + F6", scriptsDir .. "/ScreenShot.sh --active")
bindCommand(mainMod .. " + SHIFT + S", scriptsDir .. "/ScreenShot.sh --swappy")

-- Magnifier
bindCommand(mainMod .. " + ALT + mouse_down", scriptsDir .. "/ZoomCursor.sh in")
bindCommand(mainMod .. " + ALT + mouse_up", scriptsDir .. "/ZoomCursor.sh out")

-- Audio, Brightness, Laptop Controls
hl.bind("ALT_L + SHIFT_L", hl.dsp.exec_cmd(scriptsDir .. "/KeyboardLayout.sh switch"), { locked = true, non_consuming = true, description = "switch keyboard layout globally" })
hl.bind("SHIFT_L + ALT_L", hl.dsp.exec_cmd(scriptsDir .. "/KeyboardLayout.sh switch"), { locked = true, non_consuming = true, description = "switch keyboard layout globally" })
hl.bind(mainMod .. " + ALT + K", hl.dsp.exec_cmd(scriptsDir .. "/Tak0-Per-Window-Switch.sh"), { locked = true, description = "switch keyboard layout per-window" })
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(scriptsDir .. "/Volume.sh --inc"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(scriptsDir .. "/Volume.sh --dec"), { locked = true, repeating = true })
hl.bind("ALT + XF86AudioRaiseVolume", hl.dsp.exec_cmd(scriptsDir .. "/Volume.sh --inc-precise"), { locked = true, repeating = true })
hl.bind("ALT + XF86AudioLowerVolume", hl.dsp.exec_cmd(scriptsDir .. "/Volume.sh --dec-precise"), { locked = true, repeating = true })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd(scriptsDir .. "/Volume.sh --toggle-mic"), { locked = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd(scriptsDir .. "/Volume.sh --toggle"), { locked = true })
hl.bind("XF86Sleep", hl.dsp.exec_cmd(scriptsDir .. "/LockScreen.sh --lock-and-wait && systemctl suspend"), { locked = true })
hl.bind("XF86RFKill", hl.dsp.exec_cmd(scriptsDir .. "/AirplaneMode.sh"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd(scriptsDir .. "/MediaCtrl.sh --pause"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd(scriptsDir .. "/MediaCtrl.sh --pause"), { locked = true })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd(scriptsDir .. "/MediaCtrl.sh --nxt"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd(scriptsDir .. "/MediaCtrl.sh --prv"), { locked = true })
hl.bind("XF86AudioStop", hl.dsp.exec_cmd(scriptsDir .. "/MediaCtrl.sh --stop"), { locked = true })
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd(scriptsDir .. "/Brightness.sh --inc"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(scriptsDir .. "/Brightness.sh --dec"), { locked = true, repeating = true })
hl.bind("XF86KbdBrightnessUp", hl.dsp.exec_cmd(scriptsDir .. "/BrightnessKbd.sh --inc"), { locked = true, repeating = true })
hl.bind("XF86KbdBrightnessDown", hl.dsp.exec_cmd(scriptsDir .. "/BrightnessKbd.sh --dec"), { locked = true, repeating = true })
hl.bind("XF86TouchpadToggle", hl.dsp.exec_cmd(scriptsDir .. "/TouchPad.sh"), { locked = true })
hl.bind("XF86Launch1", hl.dsp.exec_cmd("rog-control-center"))
hl.bind("XF86Launch3", hl.dsp.exec_cmd("asusctl led-mode -n"))
hl.bind("XF86Launch4", hl.dsp.exec_cmd("asusctl profile -n"))

-- Session & Power Management
hl.bind("CTRL + ALT + Delete", hl.dsp.exit())
hl.bind(mainMod .. " + Q", hl.dsp.window.close())
hl.bind(mainMod .. " + C", hl.dsp.window.close())
bindCommand(mainMod .. " + SHIFT + Q", scriptsDir .. "/KillActiveProcess.sh")
bindCommand("CTRL + ALT + L", scriptsDir .. "/LockScreen.sh")
bindCommand("CTRL + ALT + P", scriptsDir .. "/Wlogout.sh")
bindCommand(mainMod .. " + SHIFT + N", "swaync-client -t -sw")
bindCommand(mainMod .. " + SHIFT + E", scriptsDir .. "/Kool_Quick_Settings.sh", { release = true })
bindCommand(mainMod .. " + SHIFT + P", scriptsDir .. "/power-optimizer.sh --toggle-hz")

-- Layout Dispatches
hl.bind(mainMod .. " + CTRL + D", hl.dsp.layout("removemaster"))
hl.bind(mainMod .. " + I", hl.dsp.layout("addmaster"))
hl.bind(mainMod .. " + CTRL + Return", hl.dsp.layout("swapwithmaster"))
hl.bind(mainMod .. " + SHIFT + I", hl.dsp.layout("togglesplit"))
hl.bind(mainMod .. " + P", hl.dsp.window.pseudo())
hl.bind(mainMod .. " + M", hl.dsp.layout("splitratio 0.3"))
hl.bind("ALT + TAB", function()
    hl.dispatch(hl.dsp.window.cycle_next())
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top" }))
end)

-- Window Movement, Groups & Focus
for _, d in ipairs({"left", "right", "up", "down"}) do
    local delta = ({left={x=-50,y=0}, right={x=50,y=0}, up={x=0,y=-50}, down={x=0,y=50}})[d]
    hl.bind(mainMod .. " + SHIFT + " .. d, hl.dsp.window.resize({ x = delta.x, y = delta.y, relative = true }))
    hl.bind(mainMod .. " + CTRL + " .. d, hl.dsp.window.move({ direction = d }))
    hl.bind(mainMod .. " + ALT + " .. d, hl.dsp.window.swap({ direction = d }))
    hl.bind(mainMod .. " + " .. d, hl.dsp.focus({ direction = d }))
end
hl.bind(mainMod .. " + G", hl.dsp.group.toggle())
hl.bind(mainMod .. " + CTRL + TAB", hl.dsp.group.next())
hl.bind(mainMod .. " + CTRL + SHIFT + TAB", hl.dsp.group.prev())
hl.bind(mainMod .. " + CTRL + K", hl.dsp.window.move({ into_group = "left" }))
hl.bind(mainMod .. " + CTRL + L", hl.dsp.window.move({ into_group = "right" }))
hl.bind(mainMod .. " + CTRL + H", hl.dsp.window.move({ out_of_group = true }))

-- Workspace Navigation
hl.bind(mainMod .. " + TAB", hl.dsp.focus({ workspace = "m+1" }))
hl.bind(mainMod .. " + SHIFT + TAB", hl.dsp.focus({ workspace = "m-1" }))

-- Scratchpads (JaKooLit 'special' on U and Custom 'magic' on Z)
hl.bind(mainMod .. " + U", hl.dsp.workspace.toggle_special())
hl.bind(mainMod .. " + SHIFT + U", hl.dsp.window.move({ workspace = "special" }))
hl.bind(mainMod .. " + Z", hl.dsp.workspace.toggle_special("magic"))
hl.bind(mainMod .. " + SHIFT + Z", hl.dsp.window.move({ workspace = "special:magic" }))
hl.bind(mainMod .. " + SHIFT + M", hl.dsp.workspace.toggle_special("music"))
hl.bind(mainMod .. " + SHIFT + B", hl.dsp.workspace.toggle_special("monitor"))

-- Workspace Numbered Binds (1..10)
for i = 1, 10 do
    local code = i + 9
    hl.bind(mainMod .. " + code:" .. code, hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + code:" .. code, hl.dsp.window.move({ workspace = i }))
    hl.bind(mainMod .. " + CTRL + code:" .. code, hl.dsp.window.move({ workspace = i, follow = false }))
end
hl.bind(mainMod .. " + SHIFT + bracketleft", hl.dsp.window.move({ workspace = "-1" }))
hl.bind(mainMod .. " + SHIFT + bracketright", hl.dsp.window.move({ workspace = "+1" }))
hl.bind(mainMod .. " + CTRL + bracketleft", hl.dsp.window.move({ workspace = "-1", follow = false }))
hl.bind(mainMod .. " + CTRL + bracketright", hl.dsp.window.move({ workspace = "+1", follow = false }))
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mainMod .. " + period", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + comma", hl.dsp.focus({ workspace = "e-1" }))
for key, direction in pairs({F9="left", F10="right", F11="up", F12="down"}) do
    hl.bind(mainMod .. " + CTRL + " .. key, hl.dsp.workspace.move({ monitor = direction }))
end

-- Mouse Window Drag / Resize
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

--------------------------------------------------------------------------------
-- 8. WINDOW RULES & LAYER RULES
--------------------------------------------------------------------------------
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
    { name = "Picture-in-Picture", match = { title = "^(Picture-in-Picture)$" }, float = true, move = "72% 7%", opacity = "0.95 override 0.75 override", pin = true, keep_aspect_ratio = true, size = "(monitor_w*0.3) (monitor_h*0.3)" },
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

--------------------------------------------------------------------------------
-- 9. USER OVERRIDES (nvidia.conf / UserDecorations.conf / userprefs.conf / userprefs.lua)
--------------------------------------------------------------------------------
local function coerce_setting_value(raw)
    local v = trim(raw)
    if v == "" then return nil end
    if v:find("%$") then
        local resolved = v:gsub("%$([%w_]+)", function(name) return palette[name] or ("$" .. name) end)
        if resolved:find("%$") then return nil end
        v = resolved
    end
    local b = parse_bool(v)
    if b ~= nil and v ~= "0" and v ~= "1" then return b end
    local num = tonumber(v)
    if num ~= nil then return num end
    return v
end

local function assign_nested_key(tbl, dotted_key, val)
    local cur, parts = tbl, {}
    for seg in dotted_key:gmatch("[^:%.]+") do table.insert(parts, seg) end
    if #parts == 0 then return end
    for i = 1, #parts - 1 do
        if type(cur[parts[i]]) ~= "table" then cur[parts[i]] = {} end
        cur = cur[parts[i]]
    end
    cur[parts[#parts]] = val
end

local skip_directives = {
    env = true, monitor = true, workspace = true, source = true,
    exec = true, ["exec-once"] = true, bezier = true, animation = true,
    bind = true, bindd = true, bindl = true, bindld = true, bindln = true,
    bindlnd = true, binde = true, binded = true, bindel = true, bindeld = true,
    bindm = true, bindmd = true, bindr = true, bindrd = true,
    windowrule = true, windowrulev2 = true, layerrule = true,
}

local function load_custom_settings(filepath)
    local stack = {}
    each_clean_line(filepath, function(clean)
        if clean == "}" then
            if #stack > 0 then table.remove(stack) end
            return
        end
        local open_blk = clean:match("^([%w_%.:%-]+)%s*{$")
        if open_blk then
            table.insert(stack, open_blk)
            return
        end
        local kw_target, kw_val = clean:match("^keyword%s*=%s*([^,]+)%s*,%s*(.+)$")
        if not kw_target then kw_target, kw_val = clean:match("^keyword%s+([%w_]+:[%w_:%.%-]+)%s+(.+)$") end
        if kw_target and kw_val then
            local v = coerce_setting_value(kw_val)
            if v ~= nil then
                local patch = {}
                assign_nested_key(patch, trim(kw_target), v)
                pcall(function() hl.config(patch) end)
            end
            return
        end
        local key, raw_val = clean:match("^([^=%s]+)%s*=%s*(.+)$")
        if key and raw_val and key:sub(1, 1) ~= "$" and not skip_directives[key] then
            local val = coerce_setting_value(raw_val)
            if val ~= nil and (#stack > 0 or key:find(":")) then
                local patch = {}
                local cur = patch
                for _, blk in ipairs(stack) do
                    cur[blk] = cur[blk] or {}
                    cur = cur[blk]
                end
                assign_nested_key(cur, key, val)
                pcall(function() hl.config(patch) end)
            end
        end
    end)
end

if nvidia_enabled then load_custom_settings(home .. "/.config/hypr/nvidia.conf") end
for _, p in ipairs({
    home .. "/.config/hypr/UserConfigs/UserDecorations.conf",
    home .. "/.config/hypr/UserConfigs/UserSettings.conf",
    home .. "/.config/hypr/userprefs.conf",
}) do
    load_custom_settings(p)
end

for _, lua_path in ipairs({
    home .. "/.config/hypr/UserConfigs/yusei-decorations.lua",
    home .. "/.config/hypr/userprefs.lua",
}) do
    if file_exists(lua_path) then pcall(dofile, lua_path) end
end
