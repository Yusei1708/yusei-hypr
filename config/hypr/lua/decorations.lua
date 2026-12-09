-- ==============================================================================
-- yusei-hypr: General, Decorations, Input & Gestures (lua/decorations.lua)
-- ==============================================================================
local C = ...

hl.config({
    general = {
        gaps_in = 2, gaps_out = 4, border_size = 2,
        resize_on_border = true, allow_tearing = true, layout = "dwindle",
        col = {
            active_border   = { colors = { C.palette.color15 or C.palette.primary or "rgb(B5DCE8)", C.palette.color14 or C.palette.secondary or "rgb(7BCAE2)" }, angle = 45 },
            inactive_border = C.palette.color10 or C.palette.outline or "rgb(45292A)",
        },
    },
    decoration = {
        rounding = 10, rounding_power = 2,
        active_opacity = 0.9, inactive_opacity = 0.9, fullscreen_opacity = 1.0,
        dim_inactive = true, dim_strength = 0.1, dim_special = 0.8,
        shadow = {
            enabled = true, range = 3, render_power = 1,
            color = C.palette.color14 or C.palette.color12 or "rgb(7BCAE2)",
            color_inactive = C.palette.color10 or "rgb(45292A)",
        },
        blur = {
            enabled = true, size = 5, passes = 2, vibrancy = 0.1696,
            xray = true, ignore_opacity = true, special = true, popups = true, new_optimizations = true,
        },
    },
    group = {
        col = { border_active = C.palette.color15 or "rgb(DEEBE6)" },
        groupbar = { col = { active = C.palette.color0 or "rgb(080000)" } },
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
hl.gesture({ fingers = 3, direction = "up", action = function() hl.exec_cmd(C.scriptsDir .. "/OverviewToggle.sh") end })
hl.gesture({ fingers = 4, direction = "up", action = function() hl.exec_cmd(C.scriptsDir .. "/ZoomCursor.sh in") end })
hl.gesture({ fingers = 4, direction = "down", action = function() hl.exec_cmd(C.scriptsDir .. "/ZoomCursor.sh out") end })

-- Apply hardware-specific touchpad device block only when that hardware is detected
local input_devs = io.open("/proc/bus/input/devices", "r")
if input_devs then
    local devs_text = input_devs:read("*a") or ""
    input_devs:close()
    if devs_text:lower():find("dell0ab2:00") then
        pcall(function() hl.device({ name = "dell0ab2:00-27c6:0d43-touchpad", enabled = true }) end)
    end
end
