-- ==============================================================================
-- yusei-hypr: Monitors & Dynamic Workspace Rules (lua/monitors.lua)
-- ==============================================================================
local C = ...

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "1",
})

local function load_custom_monitors(filepath)
    C.each_clean_line(filepath, function(clean)
        local mon_args = clean:match("^monitor%s*=%s*(.+)$")
        if not mon_args then return end
        local parts = {}
        for part in (mon_args .. ","):gmatch("([^,]*),") do table.insert(parts, C.trim(part)) end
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
    C.home .. "/.config/hypr/monitors.conf",
    C.home .. "/.config/hypr/Monitors.conf",
    C.home .. "/.config/hypr/UserConfigs/LaptopDisplay.conf",
    C.home .. "/.config/hypr/userprefs.conf",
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
    C.each_clean_line(filepath, function(clean)
        local ws_args = clean:match("^workspace%s*=%s*(.+)$")
        if not ws_args then return end
        local parts = {}
        for part in (ws_args .. ","):gmatch("([^,]*),") do table.insert(parts, C.trim(part)) end
        local ws_id = parts[1]
        if not ws_id or ws_id == "" or #parts < 2 then return end
        local spec, has_opts = { workspace = ws_id }, false
        for i = 2, #parts do
            local k, v = parts[i]:match("^([^:]+):(.*)$")
            if k and v then
                k, v = C.trim(k), C.trim(v)
                if k == "default" or k == "persistent" or k == "decorate" then
                    local b = C.parse_bool(v); if b ~= nil then spec[k] = b; has_opts = true end
                elseif ws_inv_bool[k] then
                    local b = C.parse_bool(v); if b ~= nil then spec[ws_inv_bool[k]] = not b; has_opts = true end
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
    C.home .. "/.config/hypr/workspaces.conf",
    C.home .. "/.config/hypr/UserConfigs/WorkSpaceRules.conf",
    C.home .. "/.config/hypr/userprefs.conf",
}) do
    load_custom_workspaces(p)
end
