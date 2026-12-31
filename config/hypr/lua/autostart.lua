-- ==============================================================================
-- yusei-hypr: Autostart Daemons & Lifecycle Hooks (lua/autostart.lua)
-- ==============================================================================
local C = ...

local rainbow_cmd = "if [ -x '" .. C.userScripts .. "/RainbowBorders.sh' ]; then bash '" .. C.userScripts .. "/RainbowBorders.sh'; elif [ ! -f '" .. C.userScripts .. "/RainbowBorders.sh.bak' ] && [ ! -f '" .. C.userScripts .. "/RainbowBorders.bak.sh' ] && [ -x '" .. C.scriptsDir .. "/RainbowBorders.sh' ]; then bash '" .. C.scriptsDir .. "/RainbowBorders.sh'; fi"

hl.on("hyprland.start", function()
    for _, cmd in ipairs({
        "dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE XDG_SESSION_DESKTOP HYPRLAND_INSTANCE_SIGNATURE DISPLAY PATH XDG_DATA_DIRS QT_QPA_PLATFORM GDK_BACKEND",
        "systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE XDG_SESSION_DESKTOP HYPRLAND_INSTANCE_SIGNATURE DISPLAY PATH XDG_DATA_DIRS QT_QPA_PLATFORM GDK_BACKEND",
        "if [ -x '" .. C.scriptsDir .. "/launch-daemons.sh' ]; then '" .. C.scriptsDir .. "/launch-daemons.sh'; else pidof swww-daemon >/dev/null 2>&1 || swww-daemon --format xrgb & pidof waybar >/dev/null 2>&1 || waybar & pidof swaync >/dev/null 2>&1 || swaync & pidof hypridle >/dev/null 2>&1 || hypridle & fi",
        "qs -c overview",
        "fcitx5 -d --replace",
        C.scriptsDir .. "/Dropterminal.sh kitty &",
        "nm-applet --indicator",
        "blueman-applet",
        "wl-paste --type text --watch cliphist store",
        "wl-paste --type image --watch cliphist store",
        C.scriptsDir .. "/Polkit.sh",
        C.scriptsDir .. "/PortalHyprland.sh",
        C.scriptsDir .. "/Hyprsunset.sh init",
        C.scriptsDir .. "/ChangeLayout.sh init",
        "([ -d /sys/class/power_supply/BAT0 ] || ls /sys/class/power_supply/BAT* >/dev/null 2>&1) && " .. C.scriptsDir .. "/power-optimizer.sh --daemon &",
        "(sleep 0.6; " .. rainbow_cmd .. ") &",
    }) do
        hl.exec_cmd(cmd)
    end

    for _, filepath in ipairs({
        C.home .. "/.config/hypr/UserConfigs/Startup_Apps.conf",
        C.home .. "/.config/hypr/userprefs.conf",
    }) do
        C.each_clean_line(filepath, function(clean)
            local cmd = clean:match("^exec%-once%s*=%s*(.+)$") or clean:match("^exec%s*=%s*(.+)$")
            if cmd then pcall(function() hl.exec_cmd(cmd) end) end
        end)
    end
end)

hl.on("config.reloaded", function()
    hl.exec_cmd(C.scriptsDir .. "/ChangeLayout.sh init")
    hl.exec_cmd(rainbow_cmd .. " &")
end)

hl.on("workspace.created", function(ws)
    if ws.name == "special:music" and ws.is_empty then hl.exec_cmd("spotify")
    elseif ws.name == "special:monitor" and ws.is_empty then hl.exec_cmd("kitty -e btop") end
end)
