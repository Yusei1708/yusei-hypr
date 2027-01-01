-- ==============================================================================
-- yusei-hypr: Shared Helpers, Palette & Hardware Detection (lua/helpers.lua)
-- ==============================================================================

local C = {}

C.home        = os.getenv("HOME")
C.scriptsDir  = C.home .. "/.config/hypr/scripts"
C.userScripts = C.home .. "/.config/hypr/UserScripts"

C.terminal    = "kitty"
C.fileManager = "thunar"
C.rofiMenu    = C.scriptsDir .. "/RofiToggle.sh drun -show drun -modi drun,filebrowser,run,window"

function C.trim(s)
    return s:match("^%s*(.-)%s*$")
end

function C.each_clean_line(path, fn)
    local f = io.open(path, "r")
    if not f then return end
    for line in f:lines() do
        local clean = C.trim(line:gsub("#.*$", ""))
        if clean ~= "" and fn(clean) == false then break end
    end
    f:close()
end

function C.file_exists(path)
    local f = io.open(path, "r")
    if f then f:close() return true end
    return false
end

function C.parse_bool(val)
    local l = val:lower()
    if l == "true" or l == "1" or l == "yes" or l == "on" then return true end
    if l == "false" or l == "0" or l == "no" or l == "off" then return false end
    return nil
end

C.palette = {}
for _, path in ipairs({
    C.home .. "/.config/hypr/colors.conf",
    C.home .. "/.config/hypr/wallust/wallust-hyprland.conf",
}) do
    C.each_clean_line(path, function(line)
        local k, v = line:match("^%$(color%d+)%s*=%s*(rgb%([^%)]+%))")
        if not k then k, v = line:match("^%$(%w+)%s*=%s*(rgba?%([^%)]+%))") end
        if k and v then C.palette[k] = v end
    end)
end

local function should_load_nvidia()
    -- On hybrid Intel/AMD + NVIDIA laptops, let the integrated GPU drive the
    -- Wayland display & DMA-BUF screencopy cleanly without forcing GBM_BACKEND=nvidia-drm.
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
    if C.file_exists(C.home .. "/.config/hypr/nvidia.enabled") then
        return true
    end
    local sourced = false
    for _, conf_path in ipairs({
        C.home .. "/.config/hypr/legacy/hyprland.conf",
        C.home .. "/.config/hypr/hyprland.conf",
    }) do
        C.each_clean_line(conf_path, function(clean)
            local src = clean:match("^source%s*=%s*(.+)$")
            if src and src:match("nvidia%.conf") then
                sourced = true
                return false
            end
        end)
        if sourced then return true end
    end
    return C.file_exists("/proc/driver/nvidia/version")
end

C.nvidia_enabled = should_load_nvidia()

return C
