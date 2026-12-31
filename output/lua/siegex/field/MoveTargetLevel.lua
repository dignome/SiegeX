local F = SiegeXFieldBots
if not Server or not BotMotion or not BotMotion.SetDesiredMoveTarget or kSiegeConfig.botMoveTargetLevel == false then
    return
end

local kLevelGap = 2.5           -- metres between the target and the floor found for it
local kRings = { 1, 2, 3.5, 5, 7 }
local kDirections = 8
local kCacheTime = 2            -- seconds a corrected target is reused for the same goal
local kSharedTime = 3           -- seconds one bot's corrected target is good for the others too
local sharedBest = { }
local kNoteEvery = 10
local kNearDistance = 10         -- metres: closer than this the target is left alone
local kPlayerAtTarget = 1.5      -- metres: a player this close to the target point is the target

local cache = { }               -- key -> { time = , point = }
local lastNote = 0
local nextPurge,lastRound=0,nil
function F.cleanMoves()
    local now=Shared.GetTime()
    local rules=GetGamerules()
    local round=rules and rules:GetGameStarted() and rules:GetGameStartTime()
    if round~=lastRound or now<nextPurge-1 then
        cache,sharedBest,lastRound,nextPurge={},{},round,now+1
    elseif now>=nextPurge then
        nextPurge=now+1
        for key,v in pairs(cache) do if now-v.time>=kCacheTime then cache[key]=nil end end
        for key,v in pairs(sharedBest) do if now-v.time>=kSharedTime then sharedBest[key]=nil end end
    end
end

local function Closest(player, point)
    local found
    if BotPathing_GetClosestPoint then
        found = BotPathing_GetClosestPoint(player, point)
    else
        found = Pathing.GetClosestPoint(point)
    end
    if not found or (found - point):GetLength() < 0.001 then
        return nil      -- no mesh near: the engine gives the query point back
    end
    return found
end

local function Room(point)
    local location = GetLocationForPoint and GetLocationForPoint(point)
    return location and location:GetName() ~= "" and location:GetName() or "no room"
end

-- Does the bot's way to this point end with a jump straight up or down? The path finder gives
-- such a way when the point itself has no floor it can stand on: it goes to the floor it takes
-- for nearest, which can be the one a storey under the point, and then lists the point itself
-- (2026-12-11, sg_siege2k4 Marine Start: an unbuilt Extractor on the upper ring, and structures
-- on the crowded platform by the Command Station; the marines stood under them on the lower
-- floor or on the stairs). The closest-point query above does not show this: for the same point
-- it answers with floor on the point's own level.
local function GetWayEndsOffLevel(player, target)

    -- Asked the way the bot itself asks (2026-12-11): for a bot its own team's structures are
    -- holes in the mesh, for the plain query they are not, so a point a metre beside the Marine
    -- Start Phase Gate of sg_siege2k4 (on the narrow bridge) passed here and still sent the
    -- bots to the floor under the bridge.
    local points = PointArray()
    if BotPathing_GetPathPoints then
        BotPathing_GetPathPoints(player, player:GetOrigin(), target, points)
    else
        Pathing.GetPathPoints(player:GetOrigin(), target, points)
    end

    local count = #points
    if count == 0 then
        return false
    end

    -- The way's last point itself a storey off (path points lie about a metre over the floor).
    -- Storeys can be as low as 3.8 m (sg_supersiege9001).
    if math.abs(points[count].y - 1 - target.y) > kLevelGap then
        return true
    end

    for i = count, math.max(2, count - 3), -1 do
        local a, b = points[i - 1], points[i]
        local rise = math.abs(b.y - a.y)
        if rise > kLevelGap and (b - a):GetLengthXZ() < rise * 1.5 then
            return true
        end
    end

    return false

end

local function GetLevelTarget(player, target)

    local key = string.format("%d:%d/%d/%d", player:GetId(), math.floor(target.x), math.floor(target.y), math.floor(target.z))
    local now = Shared.GetTime()
    local kept = cache[key]
    if kept and now - kept.time < kCacheTime then
        return kept.point
    end

    -- Out of path queries: the last answer, a little old, is better than the point itself.
    if not F.probe(player,1) then return kept and kept.point or target end
    local below = Closest(player, target)

    -- The way there is looked at whatever level the bot is on (2026-12-11, sg_siege2k4 Marine
    -- Start: only a bot more than kLevelGap under or over its goal was checked. A marine on the
    -- upper level, sent to an unbuilt structure on the same level, got the way that ends under
    -- it and went down the spiral stairs; 2.5 m down the check sent it up again; back up, it was
    -- sent down again. The bots went to and fro on the upper steps).
    if below then
        if math.abs(below.y - target.y) <= kLevelGap and not GetWayEndsOffLevel(player, target) then
            cache[key] = { time = now, point = target }
            return target
        end
    elseif not GetWayEndsOffLevel(player, target) then
        -- No floor at the goal itself, but the way ends on its level: nothing to mend.
        cache[key] = { time = now, point = target }
        return target
    end

    -- What another bot found for the same goal a moment ago will do.
    local cell = string.format("%d/%d/%d", math.floor(target.x), math.floor(target.y), math.floor(target.z))
    local shared = sharedBest[cell]
    if shared and now - shared.time < kSharedTime then
        cache[key] = { time = now, point = shared.point }
        return shared.point
    end

    local best, bestDistance
    local waysLeft = 14         -- path queries spent on candidates, at most
    local tried = { }
    for _, radius in ipairs(kRings) do
        for step = 0, kDirections - 1 do
            local angle = step * 2 * math.pi / kDirections
            for _, lift in ipairs({ 0, -1.2, 1.2 }) do
                local probe = Vector(target.x + math.cos(angle) * radius, target.y + lift, target.z + math.sin(angle) * radius)
                local floor = Closest(player, probe)
                if floor and math.abs(floor.y - target.y) <= kLevelGap then
                    local distance = (floor - target):GetLengthXZ()
                    local spot = string.format("%d/%d/%d", math.floor(floor.x * 3), math.floor(floor.y), math.floor(floor.z * 3))
                    if (not bestDistance or distance < bestDistance) and waysLeft > 0 and not tried[spot] then
                        if not F.probe(player,1) then return best or target end
                        tried[spot] = true
                        waysLeft = waysLeft - 1
                        if not GetWayEndsOffLevel(player, floor) then
                            best, bestDistance = floor, distance
                        end
                    end
                end
            end
        end
        if best then
            break
        end
    end

    local result = best or target
    cache[key] = { time = now, point = result }
    if best then
        sharedBest[cell] = { time = now, point = best }
    end

    if best and now - lastNote > kNoteEvery then
        lastNote = now
        local team = player:GetTeamNumber() == kTeam2Index and "aliens" or "marines"
        if below and math.abs(below.y - target.y) <= kLevelGap then
            F.note(string.format("%s: the way of %s to %.1f %.1f %.1f (%s) ends a storey under or over it; sent to the floor by it at %.1f %.1f %.1f (%s)",
                team, player:GetClassName(), target.x, target.y, target.z, Room(target), best.x, best.y, best.z, Room(best)))
        elseif below then
            F.note(string.format("%s: move target of %s at %.1f %.1f %.1f (%s) has floor %.1f m under it; lifted to %.1f %.1f %.1f (%s)",
                team, player:GetClassName(), target.x, target.y, target.z, Room(target), target.y - below.y, best.x, best.y, best.z, Room(best)))
        else
            F.note(string.format("%s: move target of %s at %.1f %.1f %.1f (%s) stands on no walkable floor (a structure's own footprint); sent to the floor by it at %.1f %.1f %.1f (%s)",
                team, player:GetClassName(), target.x, target.y, target.z, Room(target), best.x, best.y, best.z, Room(best)))
        end
    end

    return result

end

-- Is this a move the hook should leave alone? (a fight, not a trip)
local function GetIsFight(player, target)

    if player:isa("Lerk") or player:isa("Fade") then
        -- On the push for a structure they are on a trip like the others (PushTarget.lua).
        local push = player.sxPushAt
        if push and Shared.GetTime() - push < 0.3 and Shared.GetTime() >= push then return false end
        return true
    end

    -- A Jetpack marine is left alone unless its goal lies a floor above it (2026-12-10, seen on
    -- sg_siege2k4). The stock bot does not really fly: it walks to the floor nearest the goal,
    -- which is the floor straight under a platform, and there holds Jump (its "probably stuck"
    -- jump within 1.5 m), burning its fuel against the underside of the platform over and over.
    -- For such a goal it gets the same help as a marine on foot, at any distance: the floor on
    -- the goal's level, reached by the stairs.
    -- 2026-12-11: no longer left alone when its goal is on its level or under it either. A
    -- Jetpack marine on Marine Start's upper level, sent to the base Phase Gate on the same
    -- level, got the way that ends under the gate, walked down the spiral, was sent up again
    -- from below (the rule above) and down again from the top. Its way is checked like a
    -- walking marine's; a goal whose way is in order is not touched anyway.

    -- Of the marines: those on foot only.
    if player:GetTeamNumber() ~= kTeam2Index and not (player:isa("Marine") or player:isa("Exo")) then
        return true
    end

    -- "Near the target, leave it alone" is for a Skulk only (2026-12-11): it climbs to an enemy
    -- on a ledge. For the others it undid the help at the very end. A marine sent to build on the
    -- upper ring of sg_siege2k4's Marine Start is given a use position a metre or two beside the
    -- structure, which can lie past the edge, in the air over the lower floor. From far away it
    -- was sent to the ledge; within 10 m the point was left as it was, the nearest floor to it was
    -- the lower one, and the bot walked off the ledge and went on "building" from below.
    if player:isa("Skulk") and (player:GetOrigin() - target):GetLength() < kNearDistance then
        return true
    end

    for _, other in ipairs(GetEntitiesWithinRange("Player", target, kPlayerAtTarget)) do
        if other ~= player and other.GetIsOnGround and not other:GetIsOnGround() then
            return true
        end
    end

    return false

end

-- A move target that hangs in the air over walkable floor is put on that floor (2026-12-11,
-- sg_siege2k4, Lava Room: marine bots were sent to 75.2 7.0 166.8, a point 2.3 m over the middle
-- of the spiral stairs; where the stock bot code gets it from was not found). A walking bot can
-- never be at such a point. Right under it the stock code takes the bot for stuck ("target more
-- above than away") and has it walk off in a random direction, here off the stairs, and the bot
-- came back and did the same again. Only for bots that walk, only when the floor is straight
-- under the point, and not when a player is in the air there (a fight).
local kFloatGap = 1.2           -- metres over the floor from which a target counts as hanging
local kFloatMax = 3.5           -- more than this is another floor: GetLevelTarget's business
local kFloatSide = 0.75         -- metres the floor found may lie to the side of the target
local lastFloatNote = 0

local function GetFloatTarget(player, target)

    if player:isa("JetpackMarine") or not (player:isa("Marine") or player:isa("Exo") or player:isa("Onos") or player:isa("Gorge")) then
        return nil
    end

    local below = Closest(player, target)
    if not below then
        return nil
    end

    local drop = target.y - below.y
    if drop <= kFloatGap or drop > kFloatMax or (below - target):GetLengthXZ() > kFloatSide then
        return nil
    end

    for _, other in ipairs(GetEntitiesWithinRange("Player", target, kPlayerAtTarget)) do
        if other ~= player and other.GetIsOnGround and not other:GetIsOnGround() then
            return nil
        end
    end

    local now = Shared.GetTime()
    if now - lastFloatNote > kNoteEvery then
        lastFloatNote = now
        F.note(string.format("%s: move target of %s at %.1f %.1f %.1f (%s) hangs %.1f m over the floor; put on the floor",
            player:GetTeamNumber() == kTeam2Index and "aliens" or "marines", player:GetClassName(), target.x, target.y, target.z, Room(target), drop))
    end

    return below

end
F.levelTarget, F.wayEndsOffLevel = GetLevelTarget, GetWayEndsOffLevel

local function GetGateAt(player, point)
    for _, gate in ipairs(GetEntitiesForTeamWithinRange("PhaseGate", player:GetTeamNumber(), point, 1.5)) do
        if gate:GetIsAlive() and gate:GetIsLinked() then
            return gate
        end
    end
end

local stockSetTarget = BotMotion.SetDesiredMoveTarget
function BotMotion:SetDesiredMoveTarget(toPoint)
    local player = self.bot and self.bot:GetPlayer()
    if toPoint and kSiegeConfig.botMoveTargetLevel and F.walker(player) then
        toPoint = GetFloatTarget(player, toPoint) or toPoint
        -- A point at one of the team's Phase Gates is noted for PhaseGateWalkIn.lua, which takes the
        -- bot in from close by. There the point is left as it is.
        local gate = kSiegeConfig.botPhaseGateWalkIn and player:isa("Marine") and GetGateAt(player, toPoint)
        local atGate = false
        if gate then
            self.siegeGateId, self.siegeGateTime = gate:GetId(), Shared.GetTime()
            local toGate = gate:GetOrigin() - player:GetOrigin()
            atGate = math.abs(toGate.y) < 1.5 and toGate:GetLengthXZ() < (F.gateWalkIn or 0)
        end
        if not atGate and not GetIsFight(player, toPoint) then
            toPoint = GetLevelTarget(player, toPoint) or toPoint
        end
    end
    return stockSetTarget(self, toPoint)
end
