-- ==============================================================================
-- yusei-hypr: Environment Variables & PATH Priority (lua/env.lua)
-- ==============================================================================
local C = ...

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
    { "SDL_IM_MODULE", "fcitx" },
    { "GLFW_IM_MODULE", "ibus" },
    { "HYPRCURSOR_THEME", "Bibata-Modern-Ice" },
    { "XCURSOR_THEME", "Bibata-Modern-Ice" },
    { "HYPRCURSOR_SIZE", "24" },
    { "XCURSOR_SIZE", "24" },
}) do
    hl.env(pair[1], pair[2])
end

-- PATH priority: ensure ~/.local/bin is first for wrappers and yusei CLI tools
local current_path = os.getenv("PATH") or "/usr/local/bin:/usr/bin:/bin"
local local_bin = C.home .. "/.local/bin"
if current_path ~= local_bin and current_path:sub(1, #local_bin + 1) ~= (local_bin .. ":") then
    hl.env("PATH", local_bin .. ":" .. current_path)
end

-- Ensure XDG_DATA_DIRS includes Flatpak exports and standard system dirs for desktop portals
do
    local existing = os.getenv("XDG_DATA_DIRS") or ""
    local dirs, seen = {}, {}
    local function add_dir(d)
        if d and d ~= "" and not seen[d] then
            seen[d] = true
            dirs[#dirs + 1] = d
        end
    end
    for d in existing:gmatch("[^:]+") do add_dir(d) end
    add_dir(C.home .. "/.local/share/flatpak/exports/share")
    add_dir("/var/lib/flatpak/exports/share")
    add_dir("/usr/local/share")
    add_dir("/usr/share")
    hl.env("XDG_DATA_DIRS", table.concat(dirs, ":"))
end

local function load_custom_env(filepath)
    C.each_clean_line(filepath, function(clean)
        local k, v = clean:match("^env%s*=%s*([^,]+)%s*,%s*(.+)$")
        if k and v then pcall(function() hl.env(C.trim(k), C.trim(v)) end) end
    end)
end

load_custom_env(C.home .. "/.config/hypr/UserConfigs/ENVariables.conf")
if C.nvidia_enabled then load_custom_env(C.home .. "/.config/hypr/nvidia.conf") end
load_custom_env(C.home .. "/.config/hypr/userprefs.conf")
