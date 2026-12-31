-- The keys of the Gorge's attack group (siegex/gorge/Group.lua), set by each player in Options, Mods, SiegeX
-- (ModsMenu.lua). Loaded after lua/BindingsDialog.lua: gives the game their defaults.
local defaults = debug.getupvaluex and debug.getupvaluex(GetDefaultInputValue, "defaults")
if defaults then
    table.insert(defaults, { "SiegeXGroupAssign", "G" })
    table.insert(defaults, { "SiegeXGroupWaypoint", "H" })
end
