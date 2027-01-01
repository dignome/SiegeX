-- The bot commander drops no medpack and no Area Heal for a marine in the pre-combat arena (precombat/Server.lua has its own,
-- at no cost) nor any other support pack, and none for a marine inside an Onos: it only drags his death out. TEH's
-- bot took him for a hurt marine. All else is TEH's: what a person drops, and a drop meant for a marine beside the
-- Onos, may heal him too.
-- A post hook on MedPack.lua (whom a drop would reach, which only the bot commander asks) and on bots/CommanderBrain.lua.
local function practising(player)
    local arena = SiegeXPractice
    return arena ~= nil and arena.room ~= nil and player ~= nil and player.GetOrigin ~= nil and arena.inside(player)
end
local function swallowed(player)
    return player ~= nil and player.isa ~= nil and (player:isa("DevouredPlayer") or player:isa("SiegeDevouredPlayer") or practising(player))
end

local reached = rawget(_G, "MedPack_GetColumnTargets")
if reached and MedPack and not MedPack.sxReached then
    MedPack.sxReached = reached
    function MedPack_GetColumnTargets(...)
        local list = {}
        for _, player in ipairs(reached(...) or {}) do if not swallowed(player) then list[#list + 1] = player end end
        return list
    end
end

if Server and CommanderBrain and CommanderBrain.ExecuteTechId and not CommanderBrain.sxNoDevoured then
    CommanderBrain.sxNoDevoured = true
    local execute = CommanderBrain.ExecuteTechId
    function CommanderBrain:ExecuteTechId(commander, techId, position, hostEntity, targetId, ...)
        if (techId == kTechId.AmmoPack or techId == kTechId.CatPack or techId == kTechId.NanoShield)
                and practising(targetId and Shared.GetEntity(targetId)) then return false end
        if techId == kTechId.MedPack then
            local target = targetId and Shared.GetEntity(targetId)
            if swallowed(target) then return false end
            -- Nobody else where it would go?
            local spot = target and target.GetOrigin and target:GetOrigin() or position
            if spot and MedPack and MedPack.sxReached and kMultiMedRadius then
                local team = commander:GetTeamNumber()
                if #MedPack_GetColumnTargets(team, spot, kMultiMedRadius) == 0 and #MedPack.sxReached(team, spot, kMultiMedRadius) > 0 then return false end
            end
        end
        return execute(self, commander, techId, position, hostEntity, targetId, ...)
    end
end
