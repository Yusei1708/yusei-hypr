-- ==============================================================================
-- yusei-hypr: Universal Hyprland 0.57+ Lua Entrypoint (hyprland.lua)
-- Modular architecture in ~/.config/hypr/lua/*.lua
-- ==============================================================================

local this_file = debug.getinfo(1, "S").source:gsub("^@", "")
local hypr_dir  = this_file:match("^(.*)/[^/]+$") or (os.getenv("HOME") .. "/.config/hypr")
local lua_dir   = hypr_dir .. "/lua"

local ctx = dofile(lua_dir .. "/helpers.lua")
ctx.hyprDir = hypr_dir

for _, mod in ipairs({
    "env",
    "monitors",
    "autostart",
    "decorations",
    "animations",
    "keybinds",
    "rules",
    "overrides",
}) do
    local chunk, err = loadfile(lua_dir .. "/" .. mod .. ".lua")
    if not chunk then
        print("[yusei-hypr] failed to load lua/" .. mod .. ".lua: " .. tostring(err))
    else
        local ok, run_err = pcall(chunk, ctx)
        if not ok then
            print("[yusei-hypr] error in lua/" .. mod .. ".lua: " .. tostring(run_err))
        end
    end
end
