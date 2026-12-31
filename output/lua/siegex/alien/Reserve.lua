-- Siege for build 347: a bot alien commander keeps the resources for its harvesters.
--
-- The stock commander bot spends on research and hives first (200 resources are gone in the
-- first forty seconds) and has nothing left for the resource room. While free resource nodes on
-- the aliens' side still wait for a harvester (Basics.lua counts them), anything else
-- the bot wants to buy is refused unless the team keeps enough for those harvesters and their
-- cysts afterwards. Harvesters and cysts themselves, and things that cost nothing, always go
-- through. botAlienBasicsHold = false in sg_Config.lua switches it off.

local A = SiegeXAlienBots

if not Server or not AlienCommanderBrain or not AlienCommanderBrain.ExecuteTechId then
    return
end

local function heldFunds()
    return kSiegeConfig.botAlienBasicsHold ~= false and A.AlienReserve and A.AlienReserve() or 0
end

local function allowed(com, id, sudden, reserve)
    if sudden then
        return id ~= kTechId.Hive and id ~= kTechId.Harvester and id ~= kTechId.Shell
            and id ~= kTechId.Spur and id ~= kTechId.Veil
    end
    if reserve <= 0 or id == kTechId.Harvester or id == kTechId.Cyst then return true end
    local cost = LookupTechData(id, kTechDataCostKey, 0) or 0
    if cost <= 0 or com:GetTeamResources() >= cost + reserve then return true end
    if id ~= kTechId.Hive then return false end
    local live, critical = 0, false
    for _, hive in ipairs(GetEntitiesForTeam("Hive", kTeam2Index)) do
        if hive:GetIsAlive() then
            live = live + 1
            critical = hive:GetIsInCombat() and hive:GetHealthScalar() < 0.5
        end
    end
    return live == 1 and critical
end

local choices = AlienCommanderBrain.GetDoableTechIds
if choices then
    function AlienCommanderBrain:GetDoableTechIds(com, ...)
        local actions = choices(self, com, ...)
        if A.active(com) then
            local _, _, sudden = SiegeXBotPhase(GetGamerules())
            local reserve = heldFunds()
            for id in pairs(actions) do
                if not allowed(com, id, sudden, reserve) then actions[id] = nil end
            end
        end
        return actions
    end
end

local stockExecute = AlienCommanderBrain.ExecuteTechId

function AlienCommanderBrain:ExecuteTechId(commander, techId, position, hostEntity, targetId, trace)
    if not A.active(commander) then
        return stockExecute(self, commander, techId, position, hostEntity, targetId, trace)
    end

    local _, _, sudden = SiegeXBotPhase(GetGamerules())
    if not allowed(commander, techId, sudden, heldFunds()) then return false end
    return stockExecute(self, commander, techId, position, hostEntity, targetId, trace)

end
