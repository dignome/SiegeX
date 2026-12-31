-- siegex for build 347: once sudden death starts, command structures no longer heal.

Script.Load("lua/sg_Config.lua")

local previousOverride = CommandStructure.GetCanBeHealedOverride
function CommandStructure:GetCanBeHealedOverride()

    -- One placed before sudden death still gains its health while it is built.
    if kSiegeConfig.suddenDeathNoRepair and SiegeGetSuddenDeath() and self:GetIsBuilt() then
        return false
    end

    if previousOverride then
        return previousOverride(self)
    end

    return self:GetIsAlive()

end
