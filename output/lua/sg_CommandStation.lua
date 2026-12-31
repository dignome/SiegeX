-- siegex for build 347: once sudden death starts, Command Stations can no longer be welded.

Script.Load("lua/sg_Config.lua")

local previousOverride = CommandStation.GetCanBeWeldedOverride
function CommandStation:GetCanBeWeldedOverride(doer)

    if kSiegeConfig.suddenDeathNoRepair and SiegeGetSuddenDeath() then
        -- Not weldable, and skip the stock checks.
        return false, true
    end

    if previousOverride then
        return previousOverride(self, doer)
    end

    -- Weldable; the stock checks (alive, same team, damaged) still apply.
    return true, false

end
