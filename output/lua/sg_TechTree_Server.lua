-- Derived from ns2siege+ Custom Game Mode, ZycaR (c) 2016. MIT License,
-- Copyright (c) 2012 LoDC. The full notice and all credits are in CREDITS.txt.
--
-- siegex for build 347: some tech stays unavailable until the front doors open, because it
-- reaches through shut doors.

Script.Load("lua/sg_Config.lua")

local kLockedUntilDoorsOpen =
{
    [kTechId.Contamination] = true,
    [kTechId.TeleportEgg] = true
}

local stockSetTechNodeChanged = TechTree.SetTechNodeChanged
function TechTree:SetTechNodeChanged(node, logMsg)

    if kSiegeConfig.lockEarlyTech and kLockedUntilDoorsOpen[node:GetTechId()] and SiegeGetDoorsShut() then
        node.available = false
        return
    end

    stockSetTechNodeChanged(self, node, logMsg)

end
