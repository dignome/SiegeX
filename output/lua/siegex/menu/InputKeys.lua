-- Loaded after lua/InputHandler.lua: the game then follows these keys too (Input_GetIsBindingDown). The defaults count
-- until the player's own choice is read, see Bindings.lua.
local keys = debug.getupvaluex and debug.getupvaluex(Input_SyncInputOptions, "_keyBinding")
if keys then
    keys.SiegeXGroupAssign = InputKey.G
    keys.SiegeXGroupWaypoint = InputKey.H
end
