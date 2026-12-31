local F = SiegeXFieldBots
-- Build 347 exposes path area metadata. TEH instead builds plain point arrays.
if BotPathing_FindPathBlocker then
    local kDoorRange = 4.0

    local stockFindPathBlocker = BotPathing_FindPathBlocker

    local function GetArea(info, index)
        local pointInfo = BotPathing_GetPathPointInfo and BotPathing_GetPathPointInfo(info, index)
        return pointInfo and bit.band(pointInfo, Pathing.PathInfo_AreaMask)
    end

    local told = { }

    local function FindDoor(player, points, info, firstIndex, maxDist)

        local team = player:GetTeamNumber()
        local enemyTeam = GetEnemyTeamNumber(team)
        local area = team == kTeam1Index and Pathing.PolyArea_StructureTeam2 or Pathing.PolyArea_StructureTeam1
        local origin = player:GetOrigin()
        local numPoints = #points

        for i = firstIndex, numPoints do

            local point = points[i]
            if point:GetDistance(origin) > maxDist then
                return nil
            end

            if GetArea(info, i) == area then

                local nearest, nearestDist
                for _, door in ipairs(GetEntitiesWithinRange("SiegeBreakableDoor", point, kDoorRange)) do
                    if door:GetTeamNumber() == enemyTeam and door:GetIsLocked() and door:GetHealth() > 0 and door:GetIsBotTarget() and not F.hidden(door) then
                        local dist = (door:GetOrigin() - point):GetLengthXZ()
                        if not nearest or dist < nearestDist then
                            nearest, nearestDist = door, dist
                        end
                    end
                end

                if nearest then

                    -- The bots attack what their team knows of.
                    local brain = GetTeamBrain and GetTeamBrain(team)
                    if brain and brain.AddKnownEntity then
                        brain:AddKnownEntity(nearest:GetId())
                    end

                    local id = nearest:GetId()
                    local now = Shared.GetTime()
                    if kSiegeConfig.botFieldLog and now - (told[id] or -1000) > 30 then
                        told[id] = now
                        Shared.Message(string.format("[SiegeX field] %s: a locked door at %s (%d of %d health) stands in the way of %s; it is attacked",
                            team == kTeam2Index and "aliens" or "marines", ToString(nearest:GetOrigin()), nearest:GetHealth(), nearest:GetMaxHealth(), player:GetName()))
                    end

                end

                return nearest

            end

        end

        return nil

    end

    function BotPathing_FindPathBlocker(player, points, info, firstIndex, maxDist)

        local blocker = stockFindPathBlocker(player, points, info, firstIndex, maxDist)
        if blocker or not kSiegeConfig.botDoorTarget or not F.alien(player) or not points or not info or (tonumber(kSiegeConfig.breakableDoorTargetBelow) or 1000) <= 0 then
            return blocker
        end

        local ok, door = pcall(FindDoor, player, points, info, firstIndex or 1, maxDist or kDoorRange)
        if ok then
            return door
        end

        return nil

    end
    return
end

-- TEH has no path blocker attack memory. Only consider a door physically
-- blocking the next step. Leave existing combat and retreat choices alone.
local function eligible(door)
    return door and door:isa("SiegeBreakableDoor") and door:GetTeamNumber() == kTeam1Index
        and door:GetIsLocked() and door:GetHealth() > 0 and door:GetIsBotTarget() and not F.hidden(door)
end

local function blockingDoor(bot, player)
    local motion = bot:GetMotion()
    local now = Shared.GetTime()
    if motion.sxDoorCheck and now < motion.sxDoorCheck then
        local door = motion.sxDoor and Shared.GetEntity(motion.sxDoor)
        if eligible(door) then return door end
        return
    end
    motion.sxDoorCheck, motion.sxDoor = now + 0.25, nil
    local path = motion.currPathPoints
    local goal = motion.desiredMoveTarget
    if not goal then return end
    local from = player:GetOrigin()
    local index = motion.currPathPointsIt or 1
    local nextPoint = path and index >= 1 and index <= #path and path[index]
    local delta = (nextPoint or goal) - from
    delta = Vector(delta.x, 0, delta.z)
    if delta:GetLength() < 0.2 then return end
    local start = from + Vector(0, 0.55, 0)
    local trace = Shared.TraceRay(start, start + delta:GetUnit() * math.min(4, delta:GetLength()+0.5),
        CollisionRep.Move, PhysicsMask.AllButPCsAndRagdolls, EntityFilterOne(player))
    if eligible(trace.entity) then
        motion.sxDoor = trace.entity:GetId()
        return trace.entity
    end
end

local function wrap(create)
    return function(bot, brain, ...)
        local action = create(bot, brain, ...)
        if not kSiegeConfig.botDoorTarget or type(action) ~= "table" or action == kNilAction or not action.perform
            or (action.name ~= "attack" and action.name ~= "Attack") or action.weight ~= 0
            or action.bestMem or (brain.goalAction and brain.goalAction.name == "Retreat") then return action end
        local player = bot:GetPlayer()
        if (TEHBotHasHumanOrder and TEHBotHasHumanOrder(bot)) or not F.alien(player) or player:GetHealthScalar() < 0.65 or not player:GetActiveWeapon() then return action end
        local door = blockingDoor(bot, player)
        if door then
            action.bestMem = { entId = door:GetId(), lastSeenPos = door:GetOrigin(), threat = 0 }
            action.weight = 0.01
            local perform = action.perform
            action.perform = function(move, b, br, p, a)
                if not kSiegeConfig.botDoorTarget or not F.alien(p) or not eligible(Shared.GetEntity(a.bestMem.entId)) then return true end
                return perform(move, b, br, p, a)
            end
        end
        return action
    end
end

for _, name in ipairs({"Skulk","Fade","Lerk","Onos"}) do
    local actions = rawget(_G, "k" .. name .. "BrainActions")
    for index, create in ipairs(actions or {}) do
        if type(create) == "function" then actions[index] = wrap(create) end
    end
end
