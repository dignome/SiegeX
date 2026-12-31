-- Siege for build 347: a bot alien commander sets up forward positions where its team holds ground.
--
-- The stock commander bot keeps its whips, crags and tunnels in the hive room. Here, for an alien
-- team commanded by a bot, on a map without a commander plan of its own:
--
--   * Before opening, prepare the configured front even when no aliens are there. On a map without one AutoFront.lua
--     works out a place.
--   * The front is the room furthest from the hives in which at least botAlienFrontPlayers
--     aliens stand and outnumber the marines, at least botAlienFrontMin metres from any hive and
--     out of ARC range of the siege room. It has to stay that way for botAlienFrontHold seconds.
--     Rooms behind the marines' front do not count while that stands: a few aliens get there (through the tunnel of
--     Flank.lua, or past it), and with such a room as its position the team could never move up to the marines' front.
--     Once nothing but Extractors is left of the marines' front and the aliens are there, that is the next position,
--     whatever it was before, and nothing further on until a tunnel stands there.
--     When the team takes a room further on (botAlienFrontAdvance metres further from the
--     hives, measured on foot), the front moves there (what stands at the old position stays).
--   * At the front, while the aliens there are not outnumbered:
--       - cysts are laid to it until it is infested; a position taken in the attack is contaminated as well, until the
--         tunnel there is mature, as a chain of cysts takes long and may not get there at all;
--       - a Crag (the forward heal), botAlienFrontWhips Whips, and a tunnel entrance are put
--         down on the infestation. The tunnel is the other end of a commander tunnel that
--         stands without a partner, or a new tunnel started at the front whose base end then
--         goes by the nearest hive (see BuyTunnel).
--     The same structure is bought at most every botAlienFrontRebuy seconds, and the resources
--     kept for harvesters (Basics.lua) are left alone.
--   * The front is lost when the marines outnumber the aliens there for botAlienFrontLost
--     seconds. The commander then falls back to the position it held before that one (if the
--     marines do not hold it too) and builds it up again; with none to fall back to, the next
--     room the team holds becomes the front.
--
-- A human commander is never touched. botAlienFront = false in sg_Config.lua switches it off.

local A = SiegeXAlienBots

if not Server or kSiegeConfig.botAlienFront == false then
    return
end

local kCheckInterval = 2
local kNear = 14            -- a structure this near the spot belongs to the position

local function Note(text)
    if SiegeXBotDebug then SiegeXBotDebug.note(2,text) end

    if kSiegeConfig.botAlienLog then
        Shared.Message("[SiegeX bots] aliens: SiegeX " .. text)
    end

end

local function GetFloor(point)

    local query = Vector(point.x, point.y + 0.37, point.z)
    local found = Pathing.GetClosestPoint(query)

    if not found or (found - query):GetLength() < 0.001 or (found - query):GetLengthXZ() > 1.5 or math.abs(found.y - point.y) > 2 then
        return nil
    end
    return found

end

-- The length of the way on foot from one point to the other, or nil if there is none.
local function GetWayLength(from, to)

    local points = PointArray()
    if not Pathing.GetPathPoints(from, to, points) then
        return nil
    end

    local count = #points
    if count == 0 then
        return (from - to):GetLengthXZ() < 1.5 and 0 or nil
    end

    if (points[count] - to):GetLengthXZ() > 2.5 or math.abs(points[count].y - to.y) > 3 then
        return nil
    end

    local length = (points[1] - from):GetLength()
    for index = 2, count do
        length = length + (points[index] - points[index - 1]):GetLength()
    end

    return length

end

-- A point on the floor by a hive (the hive itself hangs over its tech point).
local hiveFloors = { }

local function GetHiveFloor(hive)

    local id = hive:GetId()
    if hiveFloors[id] == nil then

        local attached = hive.GetAttached and hive:GetAttached()
        local origin = attached and attached:GetOrigin() or (hive:GetOrigin() - Vector(0, 2.5, 0))

        hiveFloors[id] = false
        for step = 1, 8 do
            local angle = step * math.pi / 4
            local floor = GetFloor(Vector(origin.x + math.cos(angle) * 6, origin.y, origin.z + math.sin(angle) * 6))
            if floor then
                hiveFloors[id] = floor
                break
            end
        end

    end

    return hiveFloors[id] or nil

end

-- How far a point is from the hives: on foot where there is a way (rooms wind round each other,
-- so the straight line says little about which room is further on), else in a straight line.
local function GetDistanceFromHives(point, hives)

    local straight, walk = 100000, nil

    for _, hive in ipairs(hives) do

        straight = math.min(straight, (hive:GetOrigin() - point):GetLength())

        local floor = GetHiveFloor(hive)
        local length = floor and GetWayLength(floor, point)
        if length and (not walk or length < walk) then
            walk = length
        end

    end

    return walk or straight, straight, walk ~= nil

end

local lastTunnelNote = 0

local function TunnelNote(now, text)

    if now - lastTunnelNote < 60 and now >= lastTunnelNote then return end
    lastTunnelNote = now
    if SiegeXBotDebug then SiegeXBotDebug.note(2, "forward tunnel: " .. text) end
    if kSiegeConfig.botAlienLog then
        Shared.Message("[SiegeX bots] aliens: SiegeX forward tunnel: " .. text)
    end

end

local front                 -- { point = , room = , distance = } or nil
local earlier = { }         -- the forward positions before this one, the last one last
local avoidRoom, avoidUntil -- the room just lost is not taken again right away
local candidate             -- { room = , since = }
local lostSince
local frontRound
local lastBought = { }
local ownedExits = setmetatable({}, { __mode = "k" })      -- forward exits built here, and the how manieth each was
local exitCount = 0
local lastCystAt = 0

local function CountNear(className, teamNumber, point)

    local count = 0
    for _, structure in ipairs(GetEntitiesForTeamWithinRange(className, teamNumber, point, kNear)) do
        if structure:GetIsAlive() then
            count = count + 1
        end
    end
    return count

end

local function CountPlayers(teamNumber, point, range)

    local count = 0
    for _, player in ipairs(GetEntitiesForTeamWithinRange("Player", teamNumber, point, range)) do
        if not A.practice(player) and player:GetIsAlive() and not player:isa("Commander") then
            count = count + 1
        end
    end
    return count

end

-- While the front doors are shut, is this point on the marines' side of them? Shut doors cut
-- the walkable floor in two: from the marines' side there is a way on foot to a marine Command
-- Station and none to a hive. (Aliens get there through vents, and a room there was taken as
-- the front: the bots sent to it were slain over and over for standing on the wrong side.)
local function GetIsOnEnemySide(point, teamNumber, hives)

    local rules = GetGamerules and GetGamerules()
    if not rules or not rules.GetFrontDoorsOpen or rules:GetFrontDoorsOpen() then
        return false
    end

    for _, hive in ipairs(hives) do
        local floor = GetHiveFloor(hive)
        if floor and GetWayLength(floor, point) then
            return false
        end
    end

    for _, station in ipairs(GetEntitiesForTeam("CommandStation", GetEnemyTeamNumber(teamNumber))) do
        if station:GetIsAlive() then
            local attached = station.GetAttached and station:GetAttached()
            local floor = Pathing.GetClosestPoint(attached and attached:GetOrigin() or station:GetOrigin())
            if floor and GetWayLength(floor, point) then
                return true
            end
        end
    end

    return false

end

local function BuiltHives()
    local hives = {}
    for _, hive in ipairs(GetEntitiesForTeam("Hive", kTeam2Index)) do
        if hive:GetIsAlive() and hive:GetIsBuilt() then hives[#hives + 1] = hive end
    end
    return hives
end

-- For !sxset map.alienFront (AdminSet.lua): what speaks against a front position there, or nil.
function A.frontProblem(point)
    local floor = GetFloor(point)
    if not floor then return "there is no floor the bots can walk on" end
    if A.blocked(floor) then return "the map allows no infestation there" end
    if GetIsOnEnemySide(floor, kTeam2Index, BuiltHives()) then return "it is on the marines' side of the front doors" end
end

-- What he should know of it all the same.
function A.frontNotes(point)
    local notes, near = {}, nil
    for _, hive in ipairs(BuiltHives()) do
        local gap = (hive:GetOrigin() - point):GetLength()
        if not near or gap < near then near = gap end
    end
    local best = kSiegeConfig.botAlienFrontMin or 40
    if near and near < best then notes[1] = string.format("It is only %.0f m from a hive. %.0f m or more is better.", near, best) end
    local rules = GetGamerules and GetGamerules()
    if rules and rules.GetFrontDoorsOpen and rules:GetFrontDoorsOpen() then
        notes[#notes + 1] = "The front doors are open, so nobody checked which side of them it is on."
    end
    return notes
end

-- The marines' front: where, how far from the hives, whether it stands. Measured again when the hives change.
local marineLine
local marineHeld = false        -- it has stood this round, and was not taken since
local function MarineLine(hives, key)
    local spot, stands = nil, nil
    if A.marineFront then spot, stands = A.marineFront() end
    if not spot then marineLine = nil return end
    if not marineLine or marineLine.key ~= key or (marineLine.point - spot):GetLength() > 1 then
        local floor = GetFloor(spot) or spot
        local distance, straight, walked = GetDistanceFromHives(floor, hives)
        local location = GetLocationForPoint and GetLocationForPoint(floor)
        marineLine = { point = floor, key = key, distance = distance, straight = straight, walked = walked, room = location and location:GetName() or "" }
    end
    marineLine.stands = stands
    if stands then marineHeld = true end
    return marineLine
end

local function IsBehindMarines(distance, straight, walked)
    local line = marineLine
    if not line or not line.stands then return false end
    if walked and line.walked then return distance > line.distance + 10 end
    return straight > line.straight + 10
end

-- The marines' front as the next position: they had it, lost it, and the aliens are there.
local function TakenFront(teamNumber)
    local line = marineLine
    if not marineHeld or not line or line.stands or A.blocked(line.point) or front and front.taken then return end
    if line.straight < (kSiegeConfig.botAlienFrontMin or 40) or A.IsInArcRange and A.IsInArcRange(line.point) then return end
    local aliens = CountPlayers(teamNumber, line.point, 25)
    if aliens < (kSiegeConfig.botAlienFrontPlayers or 2) or aliens <= CountPlayers(GetEnemyTeamNumber(teamNumber), line.point, 25) then return end
    return { point = line.point, room = line.room, distance = line.distance, straight = line.straight, walked = line.walked, taken = true }
end

-- The room furthest from the hives that the aliens hold.
local function FindCandidate(teamNumber, hives, staging)

    local config = kSiegeConfig
    local rooms = { }

    for _, player in ipairs(GetEntitiesForTeam("Player", teamNumber)) do
        if not A.practice(player) and player:GetIsAlive() and not player:isa("Commander") and not player:isa("Embryo") then
            local name = player:GetLocationName()
            if name and name ~= "" then
                rooms[name] = rooms[name] or { aliens = { }, marines = 0 }
                table.insert(rooms[name].aliens, player)
            end
        end
    end

    for _, player in ipairs(GetEntitiesForTeam("Player", GetEnemyTeamNumber(teamNumber))) do
        if not A.practice(player) and player:GetIsAlive() and not player:isa("Commander") then
            local room = rooms[player:GetLocationName()]
            if room then
                room.marines = room.marines + 1
            end
        end
    end

    -- Evaluate the configured room before ranking other rooms by walk length.
    -- A long trip to the back of Alien Res can otherwise beat the main door.
    local own = config.botAlienFrontSpot and config.botAlienFrontSpot[Shared.GetMapName()] or A.autoFront and A.autoFront()
    if own and (staging or not front) then
        local point = GetFloor(Vector(own[1], own[2], own[3]))
        local location = point and GetLocationForPoint(point)
        local name = location and location:GetName() or ""
        local room = rooms[name]
        if name == "" then name = "a room without a name" end
        -- (Chosen for the map, so neither the distance from a hive nor the siege room's ARC range counts against it: the
        -- siege doors are shut as long as this is asked. sg_siege2k4: 20 m from a siege room, 36 m from the second hive,
        -- and without a word it was never taken.)
        if point and not A.blocked(point)
            and not GetIsOnEnemySide(point, teamNumber, hives) then
            local distance, straight, walked = GetDistanceFromHives(point, hives)
            local target = { point = point, room = name, distance = distance, straight = straight, walked = walked, own = true }
            if room and #room.aliens >= (config.botAlienFrontPlayers or 2) and #room.aliens > room.marines then
                return target, staging and target or nil
            end
            -- Staging alone does not count as holding the room after opening.
            if staging then return nil, target end
        end
    end

    local best

    for name, room in pairs(rooms) do

        if #room.aliens >= (config.botAlienFrontPlayers or 2) and #room.aliens > room.marines then

            -- Where they stand: the floor under the alien nearest their middle.
            local middle = Vector(0, 0, 0)
            for _, alien in ipairs(room.aliens) do
                middle = middle + alien:GetOrigin()
            end
            middle = middle / #room.aliens

            local nearest, nearestDistance
            for _, alien in ipairs(room.aliens) do
                local distance = (alien:GetOrigin() - middle):GetLength()
                if not nearestDistance or distance < nearestDistance then
                    nearest, nearestDistance = alien, distance
                end
            end

            local point = GetFloor(nearest:GetOrigin())

            if point then

                local distance, straight, walked = GetDistanceFromHives(point, hives)

                if straight >= (config.botAlienFrontMin or 40)
                    and not (A.IsInArcRange and A.IsInArcRange(point))
                    and (not best or distance > best.distance)
                    and not IsBehindMarines(distance, straight, walked)
                    and not GetIsOnEnemySide(point, teamNumber, hives) then
                    best = { point = point, room = name, distance = distance, straight = straight, walked = walked }
                end

            end

        end

    end

    return best

end

-- Buys a structure at the front. True when it was put down.
-- A free spot for a structure round a point of the floor. The game looks for spots it can see
-- from the point it is given, and from floor level on stairs or a slope the floor itself hides
-- them all (2026-12-12, sg_trimsiege: the map's own spot is on the U-Stairs; the position was
-- taken and infested, and in fifteen minutes no Crag, Whip or tunnel found a spot there). So it
-- is asked from a metre over the floor first, then from the floor.
local function GetSpotAround(techId, point, radius)

    return GetRandomBuildPosition(techId, point + Vector(0, 1, 0), radius)
        or GetRandomBuildPosition(techId, point, radius)
        or A.floorSpot and A.floorSpot(techId, point, radius)       -- a low ceiling (SiegeSafe.lua)

end

local lastNoSpotNote = -1000

-- Passage.lua: would it close a passage? Nil (asked too often just now) is no as well; the next look follows soon.
local function LeavesPassage(techId, position)
    return not A.leavesPassage or A.leavesPassage(techId, position) == true
end

local function Buy(commander, team, target, techId, className, what, now)

    local key = (target.key or "") .. className
    if lastBought[key] and now - lastBought[key] < (kSiegeConfig.botAlienFrontRebuy or 30) then
        return false
    end

    local tree = team:GetTechTree()
    local node = tree and tree:GetTechNode(techId)
    local cost = LookupTechData(techId, kTechDataCostKey, 0)
    local reserve = A.AlienReserve and A.AlienReserve() or 0

    if not node or not node:GetAvailable() or team:GetTeamResources() < cost + reserve then
        return false
    end

    local position
    local where = target.what or "at the forward position in "
    for _, radius in ipairs(target.radii or { 6, 9 }) do
        for _ = 1, 3 do
            position = GetSpotAround(techId, target.point, radius)
            if not position or LeavesPassage(techId, position) then break end
            position = nil
        end
        if position then
            break
        end
    end
    if not position then
        if now - lastNoSpotNote > 60 then
            lastNoSpotNote = now
            Note(string.format("finds no spot for %s %s%s (%.1f %.1f %.1f)",
                what, where, target.room, target.point.x, target.point.y, target.point.z))
        end
        return false
    end

    local brain = A.brain(commander)
    if not brain or not brain:ExecuteTechId(commander, techId, position, commander) then return false end
    lastBought[key] = now

    Note(string.format("put down %s %s%s (cost %d)", what, where, target.room, cost))
    return true

end

-- The commander's tunnel to the front. Every tunnel has one end by a hive. Three cases:
--   * an end stands by a hive without a partner: its other end goes to the front;
--   * an end stands forward (at this front or an earlier one) without a partner: its other end
--     goes by the hive nearest the front;
--   * every tunnel has both ends: a new one is started by the hive nearest the front;
--   * the team has all the tunnels it may have: the oldest forward exit moves (MoveExit).
-- The Gorges' own tunnels (Gorge Toys) are entrances too, but not the commander's: the tunnel
-- manager does not know them, and they are passed over.
local kEmptyPairs =
{
    { "entryOne", "exitOne", "BuildTunnelEntryOne" },
    { "entryTwo", "exitTwo", "BuildTunnelEntryTwo" },
    { "entryThree", "exitThree", "BuildTunnelEntryThree" },
    { "entryFour", "exitFour", "BuildTunnelEntryFour" },
}

-- As many tunnels stand as the team may have: the oldest forward exit moves to the new place. Its entrance by the
-- hive and the tunnel itself stay. Only exits this file built are taken, never one by a hive, and not the one the
-- team would fall back to: at the last position before this one that has an exit, else the newest there is. The
-- siege room's exit spares the current front's.
-- It goes as when a player relocates an exit: the new one is put down first, then the old one goes without the
-- tunnel falling in, so nothing is given up when there is no place, and nobody inside is hurt.
local function MoveExit(commander, team, manager, hives, isByHive, now, target, key)

    if not target.recycle and kSiegeConfig.botAlienFrontTunnelMove == false then
        TunnelNote(now, "every tunnel the team may have is in use")
        return false
    end

    local exits = {}
    for _, exit in ipairs(GetEntitiesForTeam("TunnelEntrance", team:GetTeamNumber())) do
        local number = ownedExits[exit]
        local other = number and exit:GetIsAlive() and not exit.killWithoutCollapse and exit:GetOtherEntrance()
        if other and other:GetIsAlive() and other:GetIsBuilt() and isByHive(other:GetOrigin())
            and not isByHive(exit:GetOrigin(), exit) and (exit:GetOrigin() - target.point):GetLength() > kNear then
            exits[#exits + 1] = { exit = exit, other = other, number = number }
        end
    end
    table.sort(exits, function(a, b) return a.number < b.number end)

    local places, spared = {}, nil
    for i = 1, #earlier do places[i] = earlier[i] end
    if front and front ~= target then places[#places + 1] = front end
    for i = #places, 1, -1 do
        for _, entry in ipairs(exits) do
            if (entry.exit:GetOrigin() - places[i].point):GetLength() <= kNear then spared = entry end
        end
        if spared then break end
    end
    spared = spared or exits[#exits]

    local give
    for _, entry in ipairs(exits) do
        if entry ~= spared then give = entry break end
    end
    if not give then
        TunnelNote(now, "every tunnel the team may have is in use, and none can be moved but the one to fall back to")
        return false
    end

    if target.prepare then return "ready" end

    local techId = kTechId.TunnelRelocate
    local cost = LookupTechData(techId, kTechDataCostKey, 0)
    local reserve = A.AlienReserve and A.AlienReserve() or 0
    if team:GetTeamResources() < cost + reserve then return false end

    local position
    for _, radius in ipairs({ 6, 9, 12 }) do
        local spot = GetSpotAround(manager:GetComplimentaryBuildTechIdForTunnelEntrance(give.other:GetId()), target.point, radius)
        if spot and LeavesPassage(techId, spot) and (target.allowArcRange or target.own or not (A.IsInArcRange and A.IsInArcRange(spot))) then
            local legal, at = GetIsBuildLegal(techId, spot, 0, kStructureSnapRadius, commander)
            if legal then position = at or spot break end
        end
    end
    if not position then
        TunnelNote(now, "no spot found in " .. target.room .. " to move an exit to")
        return false
    end

    lastBought[key] = now
    local placed = manager:CreateTunnelEntrance(position, nil, give.other)
    if not placed then
        TunnelNote(now, "the exit could not be moved to " .. target.room)
        return false
    end
    team:AddTeamResources(-cost)
    if not target.allowArcRange then
        exitCount = exitCount + 1
        ownedExits[placed] = exitCount
    end

    local from = GetLocationForPoint and GetLocationForPoint(give.exit:GetOrigin())
    ownedExits[give.exit] = nil
    give.exit.killWithoutCollapse = true
    if not pcall(give.exit.KillWithoutCollapse, give.exit) and give.exit:GetIsAlive() then give.exit:Kill() end
    Note(string.format("moves its oldest tunnel exit from %s to %s (cost %d)%s", from and from:GetName() or "no room", target.room, cost,
        spared and "; the one to fall back to stays" or ""))
    return true

end

local function BuyTunnel(commander, brain, team, hives, now, target)

    target = target or front
    local key = target.key or "TunnelEntrance"

    if lastBought[key] and now - lastBought[key] < (kSiegeConfig.botAlienFrontRebuy or 30) then
        return false
    end

    local teamNumber = team:GetTeamNumber()
    local teamInfo = GetTeamInfoEntity(teamNumber)
    local manager = teamInfo and teamInfo.GetTunnelManager and teamInfo:GetTunnelManager()
    if not manager then
        TunnelNote(now, "no tunnel manager")
        return false
    end

    manager:GetTechButtons()        -- the stock bot does the same: the manager only updates when asked

    -- Is the place by a hive (the base end of a tunnel) or forward?
    local homeRange = kSiegeConfig.botAlienFrontMin or 40
    local function GetIsByHive(point, entrance)
        -- (The map's own forward position can be nearer to a hive than that.)
        for _, place in ipairs({ target, front or target, unpack(earlier) }) do
            if place.own and (place.point - point):GetLength() <= kNear then return false end
        end
        -- (A siege room can be beside the hive behind a wall. An end in there is a forward one.)
        local location = GetLocationForPoint and GetLocationForPoint(point)
        if location and A.IsSiegeRoomName and A.IsSiegeRoomName(location:GetName()) then
            local own = false
            for _, hive in ipairs(hives) do
                local at = GetLocationForPoint(hive:GetOrigin())
                own = own or at and at:GetName() == location:GetName()
            end
            if not own then return false end
        end
        for _, hive in ipairs(hives) do
            if (hive:GetOrigin() - point):GetLength() <= homeRange then
                return true
            end
        end
        -- Where SiegeSafe.lua moves the ends by the hive to: the resource room. Taken for a forward
        -- end, a second one by the hive was asked for all round and never one at the front (sg_geeksiege_v332, 69 m off).
        if not (entrance and ownedExits[entrance]) and A.IsHomeRoom and A.IsHomeRoom(teamNumber, point) then return true end
        -- In the room of a hive it is a base end, however large that room is, unless it was put down as a forward one.
        -- (sg_siege2k4: 43 m from the hive in Hive Cavern. It was taken for a forward end, and the base end it was to get
        -- was refused all round, being in the same room.)
        local name = location and location:GetName() or ""
        if entrance and not ownedExits[entrance] and name ~= "" then
            for _, hive in ipairs(hives) do
                local at = GetLocationForPoint(hive:GetOrigin())
                if at and at:GetName() == name then return true end
            end
        end
        return false
    end

    local function GetHiveFloorNearest(point)
        local nearest, nearestDistance
        for _, hive in ipairs(hives) do
            local floor = GetHiveFloor(hive)
            local distance = floor and (floor - point):GetLength()
            if distance and (not nearestDistance or distance < nearestDistance) then
                nearest, nearestDistance = floor, distance
            end
        end
        return nearest
    end

    local lonelyFar, lonelyNear, unbuilt
    for _, entrance in ipairs(GetEntitiesForTeam("TunnelEntrance", teamNumber)) do

        local otherEnd = entrance:GetIsAlive() and manager:GetComplimentaryBuildTechIdForTunnelEntrance(entrance:GetId())

        if otherEnd and otherEnd ~= kTechId.None and not (entrance:GetIsBuilt() and entrance:GetIsConnected()
            and not entrance.killWithoutCollapse and entrance:GetOtherEntrance() ~= nil) then

            local other = entrance.GetOtherEntrance and entrance:GetOtherEntrance()

            if other then
                -- Both ends stand; one of them is still growing.
                unbuilt = true
            elseif not GetIsByHive(entrance:GetOrigin(), entrance) then
                -- A forward end, here or at an earlier front: it wants its end by the hive.
                lonelyNear = lonelyNear or { entrance = entrance, techId = otherEnd }
            elseif entrance:GetIsBuilt() then
                -- The base end is up: its other end goes to the front.
                lonelyFar = lonelyFar or { entrance = entrance, techId = otherEnd }
            else
                unbuilt = true
            end

        end

    end

    local techId, around, what

    -- The team may have fewer than four, by its number of hives.
    local function mayBuild(id)
        if not manager.GetTechAllowed then return true end
        return manager:GetTechAllowed(id) ~= false
    end

    if lonelyFar and not mayBuild(lonelyFar.techId) then

        return MoveExit(commander, team, manager, hives, GetIsByHive, now, target, key)

    elseif lonelyFar then

        if target.prepare then return "ready" end
        techId, around, what = lonelyFar.techId, target.point, "the forward end of the tunnel"

    elseif lonelyNear then

        -- By the hive nearest the front.
        local nearest = GetHiveFloorNearest(target.point)

        if not nearest then
            TunnelNote(now, "no floor found by a hive for the base end")
            return false
        end

        techId, around, what = lonelyNear.techId, nearest, "the base end of the tunnel"

    elseif unbuilt then

        return false        -- wait for it

    else

        for _, pair in ipairs(kEmptyPairs) do
            if manager[pair[1]] == Entity.invalidId and manager[pair[2]] == Entity.invalidId then
                techId = kTechId[pair[3]]
                break
            end
        end

        if not techId or not mayBuild(techId) then

            return MoveExit(commander, team, manager, hives, GetIsByHive, now, target, key)

        end

        -- A new tunnel starts with its end by the hive; the forward end follows when that is up.
        around = GetHiveFloorNearest(target.point)
        what = "the base end of a new tunnel"

        if not around then
            TunnelNote(now, "no floor found by a hive for the base end")
            return false
        end

    end

    local tree = team:GetTechTree()
    local node = tree and tree:GetTechNode(techId)
    local cost = LookupTechData(techId, kTechDataCostKey, 0)
    local reserve = A.AlienReserve and A.AlienReserve() or 0

    if not node or not node:GetAvailable() then
        TunnelNote(now, string.format("%s cannot be built yet (%s)", what, EnumToString(kTechId, techId)))
        return false
    end

    if team:GetTeamResources() < cost + reserve then
        return false
    end

    local atFront = around == target.point
    local position
    for _, radius in ipairs(atFront and { 6, 9, 12 } or { 10, 14 }) do
        for _ = 1, atFront and 3 or 1 do
            position = GetSpotAround(techId, around, radius)
            if not position or not atFront or LeavesPassage(techId, position) then break end
            position = nil
        end
        if position then
            break
        end
    end
    if not position then
        TunnelNote(now, string.format("no spot found for %s", what))
        return false
    end

    local before = {}
    for _, ent in ipairs(GetEntitiesForTeam("TunnelEntrance", teamNumber)) do before[ent] = true end

    lastBought[key] = now
    -- (In the siege room the tunnel is wanted within ARC range; SiegeSafe.lua lets it be.)
    A.allowArcRange = atFront and (target.allowArcRange == true or target.own == true)
    A.frontTunnel = target.own == true
    A.tunnelForward = atFront
    pcall(brain.ExecuteTechId, brain, commander, techId, position, commander)
    A.allowArcRange, A.frontTunnel, A.tunnelForward = false, false, false

    local placed
    for _, ent in ipairs(GetEntitiesForTeam("TunnelEntrance", teamNumber)) do
        if not before[ent] then
            placed = ent
            if atFront and not target.allowArcRange then
                exitCount = exitCount + 1
                ownedExits[ent] = exitCount
            end
        end
    end
    if placed then
        Note(string.format("put down %s %s (cost %d)", what,
            atFront and ((target.what or "at the forward position in ") .. target.room) or "by the hive", cost))
        return true
    end

    TunnelNote(now, string.format("%s was refused at %.1f %.1f %.1f", what, position.x, position.y, position.z))
    return false

end

-- For Siege.lua: the same, to a place of its own choosing.
-- target = { point = , room = , what = , key = , recycle = , allowArcRange = , prepare = }
-- prepare: only see to it that an exit can be put down at once. "ready" when one can, nothing is put down there.
function A.AlienTunnelTo(commander, brain, team, hives, now, target)
    return BuyTunnel(commander, brain, team, hives, now, target)
end

-- For Flank.lua: a structure by its tunnel exit. target = { point = , room = , what = , key = , radii = }
A.AlienBuyAt = Buy

-- The forward position, held or being set up, for AlienWay.lua.
function A.frontPoint()
    if front then return front.point end
    local rules = GetGamerules and GetGamerules()
    local team = rules and rules.GetTeam2 and rules:GetTeam2()
    local staged = team and team.sxStagedFront
    return staged and staged.round == rules:GetGameStartTime() and staged.target.point or nil
end

local frontSample=0
local function CystFront(commander, team, target, now, config)
    if now - lastCystAt >= (config.botAlienFrontCystWait or 20) and commander.BuildCystChain then

        local reserve = A.AlienReserve and A.AlienReserve() or 0

        for step=frontSample,4 do
            local spot = target.point
            if step > 0 then
                local angle = step * math.pi / 2
                spot = GetFloor(Vector(target.point.x + math.cos(angle) * 2, target.point.y, target.point.z + math.sin(angle) * 2))
            end

            if spot and not A.blocked(spot) then

                local points, parent, deferred = A.cystProbe("front",spot)
                if deferred then frontSample=step return end
                if points and #points > 0 and parent and not A.blockedChain(points)
                    and team:GetTeamResources() >= #points * (kCystCost or 1) + reserve then

                    if commander:BuildCystChain(spot) then
                        lastCystAt = now
                        Note(string.format("laid %d cysts to the forward position in %s", #points, target.room))
                    end
                    break

                end

            end

        end

        frontSample=0
        lastCystAt = math.max(lastCystAt, now - (config.botAlienFrontCystWait or 20) + 6)

    end

end

-- Contamination on a position taken in the attack, renewed until the tunnel there has infestation of its own.
local kInfestEvery, kInfestMost, kInfestRest = 15, 14, 90
local function ContaminateFront(commander, brain, team, target, now)
    if (target.infests or 0) >= kInfestMost then
        if now - target.infestAt < kInfestRest then return end
        target.infests = 0
    end
    if now - (target.infestAt or -1000) < kInfestEvery or now < (target.infestTry or 0) then return end
    local id = kTechId.Contamination
    local tree = team:GetTechTree()
    local node = tree and tree:GetTechNode(id)
    local cost = LookupTechData(id, kTechDataCostKey, 0) or 0
    if not node or not node:GetAvailable() or commander.GetIsTechOnCooldown and commander:GetIsTechOnCooldown(id)
        or team:GetTeamResources() < cost + (A.AlienReserve and A.AlienReserve() or 0)
        or SiegeShieldCovers and SiegeShieldCovers(target.point) then return end
    -- Beside what stands there by now: on the very same spot the game takes only the first one.
    local spot = GetSpotAround(kTechId.Crag, target.point, 3) or target.point
    target.infestTry = now + 5
    local ok, made = pcall(brain.ExecuteTechId, brain, commander, id, spot, commander)
    if not ok or not made then return end
    if not target.infestAt then Note(string.format("contaminates its new forward position in %s, a tunnel follows", target.room)) end
    target.infestAt, target.infests = now, (target.infests or 0) + 1
end

local function ExitAt(teamNumber, point)
    for _, exit in ipairs(GetEntitiesForTeamWithinRange("TunnelEntrance", teamNumber, point, kNear)) do
        if exit:GetIsAlive() then return exit, exit.GetIsInfested and exit:GetIsInfested() end
    end
end

local function BuildFront(commander, brain, team, hives, target, now, config)
    local teamNumber = team:GetTeamNumber()
    if A.blocked(target.point) then return end

    local exit, mature
    if not target.own then
        exit, mature = ExitAt(teamNumber, target.point)
        if not mature then ContaminateFront(commander, brain, team, target, now) end
    end

    -- Infestation first.
    if not GetIsPointOnInfestation(target.point) then

        CystFront(commander, team, target, now, config)
        return

    end

    -- A position taken in the attack: first the tunnel, so that the others come after.
    local function Tunnel()
        return config.botAlienFrontTunnel ~= false and CountNear("TunnelEntrance", teamNumber, target.point) == 0
            and BuyTunnel(commander, brain, team, hives, now, target)
    end
    if not target.own and Tunnel() then return end
    -- On contamination alone nothing lasts: the rest waits for the tunnel.
    if not target.own and not exit and target.infestAt and now - target.infestAt < 40 then return end

    if CountNear("Crag", teamNumber, target.point) == 0 then
        if Buy(commander, team, target, kTechId.Crag, "Crag", "a Crag", now) then
            return
        end
    end

    if CountNear("Whip", teamNumber, target.point) < (config.botAlienFrontWhips or 2) then
        if Buy(commander, team, target, kTechId.Whip, "Whip", "a Whip", now) then
            return
        end
    end

    if target.own then Tunnel() end
end

local function Update(now)

    local rules = GetGamerules and GetGamerules()
    if not rules or not rules.GetGameStarted or not rules:GetGameStarted() then
        return
    end


    local commander, brain = A.commander()
    local team = rules.GetTeam2 and rules:GetTeam2()
    if not commander or not brain or not team then
        return
    end

    local roundStart = rules:GetGameStartTime()
    if frontRound ~= roundStart then
        ownedExits, exitCount = setmetatable({}, { __mode = "k" }), 0
        front, candidate, lostSince, frontRound = nil, nil, nil, roundStart
        marineLine, marineHeld = nil, false
        earlier, avoidRoom, avoidUntil = { }, nil, nil
        frontSample=0
        lastBought, lastCystAt = { }, 0
        hiveFloors = { }
    end

    local config = kSiegeConfig
    local teamNumber = team:GetTeamNumber()
    local enemyNumber = GetEnemyTeamNumber(teamNumber)

    local hives = { }
    for _, hive in ipairs(GetEntitiesForTeam("Hive", teamNumber)) do
        if hive:GetIsAlive() and hive:GetIsBuilt() then
            hives[#hives + 1] = hive
        end
    end
    if #hives == 0 then
        return
    end

    -- A hive won or lost: how far the front lies is measured again. Against the way from the old hives no room near a
    -- new one would ever have counted as further on.
    local ids = {}
    for i, hive in ipairs(hives) do ids[i] = hive:GetId() end
    table.sort(ids)
    local key = table.concat(ids, " ")
    if front and front.hives ~= key then
        if front.hives then front.distance, front.straight, front.walked = GetDistanceFromHives(front.point, hives) end
        front.hives = key
    end

    -- A new front, or one further on.
    local open, siege, sudden = SiegeXBotPhase(rules)
    if sudden or siege then return end
    local staging = not open
    if open then MarineLine(hives, key) end
    local found, planned = FindCandidate(teamNumber, hives, staging)
    local taken = open and TakenFront(teamNumber)
    if taken then found = taken
    elseif found and front and front.taken and now - front.takenAt < 90 then
        -- Not on from here before the tunnel stands.
        local exit = ExitAt(teamNumber, front.point)
        if not exit or not exit:GetIsBuilt() then found = nil end
    end
    -- Promote an uncontested staged outpost at opening even without a garrison.
    -- Existing loss and advance rules take over from here.
    if staging then
        team.sxStagedFront = planned and { round = roundStart, target = planned } or nil
    elseif team.sxStagedFront then
        local staged = team.sxStagedFront
        team.sxStagedFront = nil
        if staged.round == roundStart and not front and not A.blocked(staged.target.point)
            and CountPlayers(enemyNumber, staged.target.point, 15) == 0 then
            front, candidate, lostSince = staged.target, nil, nil
        end
    end
    if found and avoidRoom == found.room and now < (avoidUntil or 0) then
        found = nil
    end

    -- A held map position can supersede an incidental front. Once the
    -- doors open, allow normal advances without pulling the team back.
    local prefer = found and front and found.own and not front.own and staging
    -- With no way on foot to one of the two (a building in a passage is a hole in the pathing floor) the straight lines
    -- are compared. Mixed, a walk of 85 m to the old front beat 90 m in a straight line to the marines' (sg_cave, hive room closed).
    local advance = false
    if found and front and not (front.own and staging) then
        local step = config.botAlienFrontAdvance or 20
        if found.walked and front.walked then advance = found.distance > front.distance + step
        else advance = found.straight > (front.straight or 0) + step / 2 end
    end
    if found and (not front or found.taken or (found.room ~= front.room and (prefer or advance))) then

        if not candidate or candidate.room ~= found.room then
            candidate = { room = found.room, since = now }
        elseif now - candidate.since >= (config.botAlienFrontHold or 10) then

            if front then
                earlier[#earlier + 1] = front
            end

            local alreadyStaging = not front and planned and found.own
            front, candidate, lostSince = found, nil, nil
            if front.taken then front.takenAt, marineHeld = now, false end
            if not alreadyStaging then lastBought, lastCystAt = {}, 0 end
            Note(string.format("takes %s as its forward position (%.1f %.1f %.1f, %.0f m from the hive)",
                front.room, front.point.x, front.point.y, front.point.z, front.distance))

        end

    else
        candidate = nil
    end

    if not front then
        -- Use the same spending limits and timers as a held front. Do this
        -- after promotion so only one build pass can run per update.
        if planned and not (avoidRoom == planned.room and now < (avoidUntil or 0))
            and CountPlayers(enemyNumber, planned.point, 15) == 0 then
            BuildFront(commander, brain, team, hives, planned, now, config)
        end
        return
    end

    local aliens = CountPlayers(teamNumber, front.point, 15)
    local marines = CountPlayers(enemyNumber, front.point, 15)

    -- Given up: outnumbered for a while with nothing left standing.
    if marines > aliens then

        lostSince = lostSince or now

        if now - lostSince >= (config.botAlienFrontLost or 20) then

            -- Lost: back to the position before it, if the marines do not hold that one too;
            -- otherwise to whatever room the team holds next (looked for from the next check on).
            avoidRoom, avoidUntil = front.room, now + 30

            local lost = front
            front, lostSince = nil, nil
            lastBought, lastCystAt = { }, 0

            while #earlier > 0 and not front do

                local before = table.remove(earlier)
                if CountPlayers(enemyNumber, before.point, 15) <= CountPlayers(teamNumber, before.point, 15) then
                    front = before
                end

            end

            if front then
                Note(string.format("loses the forward position in %s and falls back to %s", lost.room, front.room))
            else
                Note(string.format("loses the forward position in %s", lost.room))
            end

        end

        return

    end

    lostSince = nil

    -- (At a map's own spot the aliens who took the room need not stand at the spot itself.)
    if aliens == 0 and not front.own and CountPlayers(teamNumber, front.point, 35) == 0 then
        return
    end

    BuildFront(commander, brain, team, hives, front, now, config)

end

local nextCheck = 0

A.onUpdate(function()

    local now = Shared.GetTime()
    if now < nextCheck then
        return
    end
    nextCheck = now + kCheckInterval

    local ok, err = pcall(Update, now)
    if not ok then
        Shared.Message("Siege bot alien forward position retrying: " .. tostring(err))
        nextCheck = Shared.GetTime() + 15
    end

end)
