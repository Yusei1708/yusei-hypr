-- ==============================================================================
-- yusei-hypr: User Overrides Bridge (lua/overrides.lua)
-- ==============================================================================
local C = ...

local function coerce_setting_value(raw)
    local v = C.trim(raw)
    if v == "" then return nil end
    if v:find("%$") then
        local resolved = v:gsub("%$([%w_]+)", function(name) return C.palette[name] or ("$" .. name) end)
        if resolved:find("%$") then return nil end
        v = resolved
    end
    local b = C.parse_bool(v)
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
    C.each_clean_line(filepath, function(clean)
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
                assign_nested_key(patch, C.trim(kw_target), v)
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

if C.nvidia_enabled then load_custom_settings(C.home .. "/.config/hypr/nvidia.conf") end
for _, p in ipairs({
    C.home .. "/.config/hypr/UserConfigs/UserDecorations.conf",
    C.home .. "/.config/hypr/UserConfigs/UserSettings.conf",
    C.home .. "/.config/hypr/userprefs.conf",
}) do
    load_custom_settings(p)
end

for _, lua_path in ipairs({
    C.home .. "/.config/hypr/UserConfigs/yusei-decorations.lua",
    C.home .. "/.config/hypr/userprefs.lua",
}) do
    if C.file_exists(lua_path) then pcall(dofile, lua_path) end
end
