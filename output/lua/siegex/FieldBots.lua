-- Install after TEH and map hooks. Field movement stays independent of commander ownership.
if not Server or SiegeXFieldBots then return end
local F = {}
SiegeXFieldBots = F

local checked,allowed
function F.enabled()
    if not kSiegeConfig.botFieldEnabled or rawget(_G, "kSiegeMapHasBotLogic") then return false end
    if rawget(_G,"SlopsiegeBotLastHopeExit") or rawget(_G,"SlopsiegeBotFrontDoorCalm") then return false end
    local map=Shared.GetMapName()
    if not map or map=="" then return false end
    if checked~=map then
        checked,allowed=map,true
        for _,name in ipairs(kSiegeConfig.botFieldPlanMaps or {}) do
            if name==map then allowed=false break end
        end
    end
    if not allowed then return false end
    local rules = GetGamerules()
    return rules and rules.GetSiegeDoorTimes and rules:GetGameStarted()
end

-- A bot that evolves is still a player to the game, and nothing but its own moves keeps it in place. It still has the
-- goal it had before, so the sidestep took the egg for one that is stuck and walked it about.
function F.alien(player)
    return player and player.GetTeamNumber and player:GetTeamNumber() == kTeam2Index
        and not player:isa("Commander") and not player:isa("Embryo") and player:GetIsAlive()
        and not (SiegeXPractice and SiegeXPractice.inside(player)) and F.enabled()
end

-- Any bot of either team that the movement fixes may steer. Not a marine an Onos has swallowed.
function F.walker(player)
    return player and player.GetTeamNumber and player.isa
        and (player:GetTeamNumber() == kTeam1Index or player:GetTeamNumber() == kTeam2Index)
        and not player:isa("Commander") and not player:isa("DevouredPlayer") and not player:isa("Embryo") and player:GetIsAlive()
        and not (SiegeXPractice and SiegeXPractice.inside(player)) and F.enabled()
end

function F.note(text)
    if SiegeXBotDebug then SiegeXBotDebug.note(text:sub(1, 6) == "aliens" and 2 or 1, text) end
    if kSiegeConfig.botFieldLog then Shared.Message("[SiegeX field] " .. text) end
end

-- Only charge supplemental path queries. The native move always runs. Each team has its own share,
-- so a crowd of marines cannot use up the aliens'.
local windows,backoff={},setmetatable({},{__mode="k"})
function F.probe(player,n)
    local now=Shared.GetTime()
    local team=player:GetTeamNumber()
    local budget=windows[team]
    if not budget or now<budget.at or now-budget.at>=.1 then
        budget={at=now,left=24}
        windows[team]=budget
    end
    if backoff[player] and now<backoff[player] and backoff[player]-now<.25 then return false end
    if budget.left<n then
        backoff[player]=now+.1+.015*(player:GetId()%7)
        return false
    end
    budget.left=budget.left-n
    return true
end
local installed = false
Event.Hook("UpdateServer", function()
    if not installed then
        if not F.enabled() or not PlayerBot or not BotMotion or not TeamBrain then return end
        installed = true
        for _, name in ipairs({"RetreatHeal", "OnosYield", "PhaseGateWalkIn", "Sidestep", "MoveTargetLevel",
                "LevelStuck", "PathStart", "Walk", "MacPaths", "MacBuild", "GateQueue", "PushTarget", "WorkLevel", "Doors", "DoorTarget", "BreakDoor", "RoomNames", "CrouchSpots", "DrifterBuild", "AlienWay", "AtStructure", "LerkFight", "ExploreWay", "BuildUse", "CystSeeds"}) do
            Script.Load("lua/siegex/field/" .. name .. ".lua")
        end
    end
    if F.updateDoors then F.updateDoors() end
    if F.cleanMoves then F.cleanMoves() end
    if F.updateCrouchSpots and F.enabled() then F.updateCrouchSpots() end
end)
