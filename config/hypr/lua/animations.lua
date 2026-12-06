-- ==============================================================================
-- yusei-hypr: Animations & Curves (lua/animations.lua)
-- ==============================================================================
local C = ...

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
    local dir = filepath:match("^(.*)/[^/]+$") or (C.home .. "/.config/hypr")
    C.each_clean_line(filepath, function(clean)
        local src = clean:match("^source%s*=%s*(.+)$")
        if src then
            src = src:gsub("^~", C.home):gsub("%$HOME", C.home)
            if src:sub(1, 2) == "./" then src = dir .. "/" .. src:sub(3)
            elseif src:sub(1, 1) ~= "/" then src = dir .. "/" .. src end
            load_custom_animations(src, depth + 1, state)
            return
        end
        local anim_en = clean:match("^enabled%s*=%s*(%S+)")
        if anim_en then
            local b = C.parse_bool(anim_en)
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
            local style = extra and extra ~= "" and C.trim(extra) or nil
            local is_en = (C.parse_bool(en) == true)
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
            local is_en = (C.parse_bool(en_dis) == true)
            if state and leaf_dis == "fadeDpms" then state.fade_dpms_enabled = is_en end
            if C.parse_bool(en_dis) == false then
                pcall(function() hl.animation({ leaf = leaf_dis, enabled = false }) end)
            end
        end
    end)
end

local anim_state = {}
local user_animations = C.home .. "/.config/hypr/UserConfigs/UserAnimations.conf"
local base_animations = C.home .. "/.config/hypr/animations.conf"
if C.file_exists(user_animations) then
    load_custom_animations(user_animations, 0, anim_state)
else
    load_custom_animations(base_animations, 0, anim_state)
end
if anim_state.fade_dpms_enabled ~= true then
    pcall(function() hl.animation({ leaf = "fadeDpms", enabled = false }) end)
end
