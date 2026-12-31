-- Sudden death: no new Hives or Command Stations, whoever drops them. sg_TechData.lua holds the commanders to
-- it. Gorges and Combat Engineers place structures without that check, and TEH lets an Origin Form Gorge drop
-- Hives in sudden death, so their own switch (IsAllowed) is used here. It greys the button out for the player,
-- refuses the drop on the server and keeps the bots from planning it.
-- Eggs are left to TEH: its commander may spawn them in sudden death, its Gorges may not drop them.
Script.Load("lua/sg_Config.lua")

local guarded=0
local function guard(ability)
    if not ability or not ability.IsAllowed then return end
    guarded=guarded+1
    local allowed=ability.IsAllowed
    function ability:IsAllowed(...)
        if kSiegeConfig.commandStructureRules and SiegeGetSuddenDeath() then return false end
        return allowed(self,...)
    end
end

-- Each class by name: a class keeps its own copy of the methods it got from its parent.
for _,name in ipairs({"CragHiveAbility","ShadeHiveAbility","ShiftHiveAbility"}) do guard(_G[name]) end
for _,ability in pairs(CombatBuilder and CombatBuilder.kSupportedStructures or {}) do
    if ability.GetDropStructureId and ability:GetDropStructureId()==kTechId.CommandStation then guard(ability) end
end

if Server then Shared.Message("[siegex] Sudden death: "..guarded.." Hive and Command Station drops held to the rule") end
