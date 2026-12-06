-- ==============================================================================
-- yusei-hypr: Keybindings (lua/keybinds.lua)
-- ==============================================================================
local C = ...
local scriptsDir  = C.scriptsDir
local userScripts = C.userScripts
local terminal    = C.terminal
local fileManager = C.fileManager
local rofiMenu    = C.rofiMenu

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

--- Magnifier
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

-- Workspaces
hl.bind(mainMod .. " + TAB", hl.dsp.focus({ workspace = "m+1" }))
hl.bind(mainMod .. " + SHIFT + TAB", hl.dsp.focus({ workspace = "m-1" }))

-- Scratchpads (JaKooLit 'special' on U and Custom 'magic' on Z)
hl.bind(mainMod .. " + U", hl.dsp.workspace.toggle_special())
hl.bind(mainMod .. " + SHIFT + U", hl.dsp.window.move({ workspace = "special" }))
hl.bind(mainMod .. " + Z", hl.dsp.workspace.toggle_special("magic"))
hl.bind(mainMod .. " + SHIFT + Z", hl.dsp.window.move({ workspace = "special:magic" }))
hl.bind(mainMod .. " + SHIFT + M", hl.dsp.workspace.toggle_special("music"))
hl.bind(mainMod .. " + SHIFT + B", hl.dsp.workspace.toggle_special("monitor"))

--- Workspace Numbered Binds (1..10)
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
