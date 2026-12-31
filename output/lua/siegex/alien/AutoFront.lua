-- A forward position for the alien bot commander on maps that have none set (alienFront in SiegeX.json, botAlienFrontSpot).
--
-- Without one Front.lua waits for two aliens to hold a room, and before the front doors open they stand by the hives
-- (sg_tachihata: no position all round). So a place is worked out at the start of the round, while the doors are shut and
-- the walkable floor ends at them:
--   * the front door with the shortest way from the hives to it and on to the marines' Command Station. Doors nobody can
--     walk to (vents) drop out;
--   * around it, on the aliens' side: open floor best 15 metres from the door, 9 to 36, within a short walk of it, at
--     least botAlienFrontMin metres from the hives (less where there is no such place), out of ARC range of the siege room
--     and where infestation is allowed.
-- Front.lua then treats it like a position set for the map. Spread over some seconds: a few path queries at a time. The bot
-- log names the place, so that it can be moved with alienFront. botAlienAutoFront = false switches it off.
local A = SiegeXAlienBots
if not Server or kSiegeConfig.botAlienAutoFront == false then return end

local kQueries = 5                      -- path queries a step (0.1 s)
local kNear, kBest, kFar = 9, 15, 36    -- metres from the door
local kStep = 2.5
local kTries = 40

local state = { }

local function Note(text)
    if SiegeXBotDebug then SiegeXBotDebug.note(2, text) end
end

local function Floor(point, reach)
    for _, dy in ipairs({ 0, -1.5, -3, -4.5, 1.5, 3 }) do
        local query = Vector(point.x, point.y + dy + 0.37, point.z)
        local found = Pathing.GetClosestPoint(query)
        if found and (found - query):GetLength() > 0.001 and (found - query):GetLengthXZ() < (reach or 0.6) and math.abs(found.y - query.y) < 1.2 then
            return found
        end
    end
end

-- Beside a hive or a Command Station: they stand in a hole of the floor.
local function Beside(structure)
    local attached = structure.GetAttached and structure:GetAttached()
    local origin = attached and attached:GetOrigin() or structure:GetOrigin()
    for _, radius in ipairs({ 5, 7, 9 }) do
        for step = 1, 8 do
            local angle = step * math.pi / 4
            local floor = Floor(Vector(origin.x + math.cos(angle) * radius, origin.y, origin.z + math.sin(angle) * radius))
            if floor then return floor end
        end
    end
end

local spent = 0
local function Way(from, to)
    spent = spent + 1
    if spent > kQueries then
        coroutine.yield()
        spent = 1
    end
    local points = PointArray()
    if not Pathing.GetPathPoints(from, to, points) then return end
    local count = #points
    if count == 0 then return (from - to):GetLengthXZ() < 1.5 and 0 or nil end
    if (points[count] - to):GetLengthXZ() > 1.5 or math.abs(points[count].y - to.y) > 2 then return end
    local length = (points[1] - from):GetLength()
    for i = 2, count do length = length + (points[i] - points[i - 1]):GetLength() end
    return length
end

-- The nearest floor by the door that can be walked to from there, and how long the way is.
local function DoorSide(door, from)
    for _, radius in ipairs({ 4, 6, 8, 11, 14 }) do
        local best, bestLength
        for step = 1, 12 do
            local angle = step * math.pi / 6
            local floor = Floor(Vector(door.x + math.cos(angle) * radius, door.y, door.z + math.sin(angle) * radius))
            local length = floor and Way(from, floor)
            if length and (not bestLength or length < bestLength) then best, bestLength = floor, length end
        end
        if best then return best, bestLength end
    end
end

-- Share of the floor round a point that is there and level with it.
local function Open(point)
    local good = 0
    for _, radius in ipairs({ 2.5, 5 }) do
        for step = 1, 8 do
            local angle = step * math.pi / 4
            local query = Vector(point.x + math.cos(angle) * radius, point.y + 0.37, point.z + math.sin(angle) * radius)
            local found = Pathing.GetClosestPoint(query)
            if found and (found - query):GetLength() > 0.001 and (found - query):GetLengthXZ() < 0.4 and math.abs(found.y - point.y) < 1 then good = good + 1 end
        end
    end
    return good / 16
end

local function Search(hives, station)

    local home, base = Beside(hives[1]), station and Beside(station)
    if not home then return nil, "no floor by the hive" end

    -- Doors of several parts are one.
    local doors = { }
    for _, door in ipairs(GetEntities("FuncDoor")) do
        if tonumber(door.type) == (kFrontDoorType or 0) then
            local centre = door.GetDoorCentre and door:GetDoorCentre() or door:GetOrigin()
            local known = false
            for _, other in ipairs(doors) do known = known or (other - centre):GetLength() < 5 end
            if not known then doors[#doors + 1] = Vector(centre.x, centre.y, centre.z) end
        end
    end
    if #doors == 0 then return nil, "the map has no front doors" end

    local best
    for _, door in ipairs(doors) do
        local side, there = DoorSide(door, home)
        if side then
            local beyond
            if base then
                local _, length = DoorSide(door, base)
                beyond = length
            end
            local length = there + (beyond or 1000)
            if not best or length < best.length then best = { door = door, side = side, there = there, length = length } end
        end
    end
    if not best then return nil, "no way from the hives to a front door" end

    -- Open floor near it.
    local places, seen = { }, { }
    for x = -kFar, kFar, kStep do
        for z = -kFar, kFar, kStep do
            local far = math.sqrt(x * x + z * z)
            if far >= kNear and far <= kFar then
                for _, dy in ipairs({ 0, 4, -4 }) do
                    local floor = Floor(Vector(best.door.x + x, best.side.y + dy, best.door.z + z))
                    local key = floor and string.format("%.0f/%.0f/%.0f", floor.x, floor.y, floor.z)
                    if floor and not seen[key] then
                        seen[key] = true
                        local straight, clear = 100000, true
                        for _, hive in ipairs(hives) do straight = math.min(straight, (hive:GetOrigin() - floor):GetLength()) end
                        for _, door in ipairs(doors) do clear = clear and (door - floor):GetLength() >= kNear end
                        local location = GetLocationForPoint(floor + Vector(0, 0.5, 0))
                        if clear and not A.blocked(floor) then
                            local open = Open(floor)
                            if open >= 0.3 then
                                places[#places + 1] = { point = floor, open = open, straight = straight, far = far, inRange = A.IsInArcRange and A.IsInArcRange(floor) or false,
                                    room = location and location:GetName() ~= "" and location:GetName() or "a room without a name", score = open * 10 - math.abs(far - kBest) * 0.3 - math.abs(floor.y - best.side.y) * 0.3 }
                            end
                        end
                    end
                end
            end
        end
        coroutine.yield()
    end
    table.sort(places, function(a, b) return a.score > b.score end)

    local least = kSiegeConfig.botAlienFrontMin or 40
    -- Metres from the hives, ARC range or not, how open.
    for _, rule in ipairs({ { least, false, 0.6 }, { least, false, 0.3 }, { least * 0.7, false, 0.5 }, { least, true, 0.5 }, { least * 0.6, true, 0.3 } }) do
        local tries = 0
        for _, place in ipairs(places) do
            if place.straight >= rule[1] and (rule[2] or not place.inRange) and place.open >= rule[3] and not place.shut then
                tries = tries + 1
                if tries > kTries then break end
                place.walk = place.walk or Way(best.side, place.point)
                -- (On the hives' side of the door: not beyond it, where a door does not close the floor.)
                if place.walk and place.walk <= place.far * 1.5 + 8 then
                    local way = Way(home, place.point)
                    if way and way <= best.there + 8 then return place end
                end
                place.shut = true
            end
        end
    end
    return nil, "no open floor by the front door"

end

-- The position, { x, y, z }, or nil: not known yet, or none found.
function A.autoFront()
    return state.spot
end

A.onUpdate(function()

    local rules = GetGamerules()
    local map, round = Shared.GetMapName(), rules:GetGameStartTime()
    if state.map ~= map or state.round ~= round then
        state = { map = map, round = round, spots = state.map == map and state.spots or { } }
    end
    if state.done or kSiegeConfig.botAlienFrontSpot and kSiegeConfig.botAlienFrontSpot[map] then return end
    if A.siegeFloorPending and A.siegeFloorPending() then return end
    -- With the doors open the floor no longer tells which side is whose.
    if not rules.GetFrontDoorsOpen or rules:GetFrontDoorsOpen() then
        state.done = true
        return
    end

    if not state.search then
        local hives, station = { }, nil
        for _, hive in ipairs(GetEntitiesForTeam("Hive", kTeam2Index)) do
            if hive:GetIsAlive() and hive:GetIsBuilt() then hives[#hives + 1] = hive end
        end
        for _, chair in ipairs(GetEntitiesForTeam("CommandStation", kTeam1Index)) do
            if chair:GetIsAlive() then station = station or chair end
        end
        if #hives == 0 then return end
        local at = hives[1]:GetOrigin()
        state.key = string.format("%.0f/%.0f/%.0f", at.x, at.y, at.z)
        if state.spots[state.key] then
            state.spot, state.done = state.spots[state.key], true
            return
        end
        state.search = coroutine.create(function() return Search(hives, station) end)
    end

    spent = 0
    local ok, place, why = coroutine.resume(state.search)
    if not ok then
        state.done = true
        Note("no forward position worked out: " .. tostring(place))
    elseif coroutine.status(state.search) == "dead" then
        state.done = true
        if place then
            local p = place.point
            state.spot = { p.x, p.y, p.z }
            state.spots[state.key] = state.spot
            Note(string.format("works out its own forward position: %.1f %.2f %.1f in %s, %.0f m from the front door, %.0f m from the hive (alienFront in SiegeX.json sets another)",
                p.x, p.y, p.z, place.room, place.far, place.straight))
        else
            Note("works out no forward position: " .. tostring(why))
        end
    end

end)
