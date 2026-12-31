-- Where the marine bot commander puts the bigger buildings. The game takes any place where the building
-- fits. A building is a hole in the floor bots walk on, so one in the middle of a bridge or a passage
-- cuts off all that is behind it, and in a raised base the place can be on the floor below.
-- Here a place has to leave room to walk past and be on the floor that was asked for.
Script.Load("lua/sg_Config.lua")
if not Server or not GetRandomBuildPosition or not Pathing or kSiegeConfig.botBuildRoom == false then return end

-- Half the width of each, about.
local kSizes = {}
for name, size in pairs({ ArmsLab = 1.2, PrototypeLab = 1.4, RoboticsFactory = 2, ARCRoboticsFactory = 2, Armory = 1.1, PhaseGate = 1.2,
    Observatory = 1, CommandStation = 2.4, InfantryPortal = 1.1 }) do
    local id = rawget(kTechId, name)
    if id then kSizes[id] = size end
end

local kPass = 2.3           -- metres free beside the building, on one side at least
local kStep = 0.5
local kLevel = 2.5
local kTries = 8
local kKeep = 1             -- seconds an answer is used again: the commander asks often
local kMiss = 1.5           -- the same for "no place found". Short, so that a place that comes free is soon found
local kNearBase = 17.5      -- SiegeX counts an Armory and a Phase Gate as the base's up to 18 m off
local stock = GetRandomBuildPosition
local kept = {}

local function walkable(x, y, z)
    local at = Vector(x, y + 0.3, z)
    local floor = Pathing.GetClosestPoint(at)
    return floor and (floor - at):GetLength() > 0.001 and (floor - at):GetLengthXZ() < 0.3 and math.abs(floor.y - y) < 1.5
end

local function reach(pos, dx, dz, enough)
    for d = kStep, enough, kStep do
        if not walkable(pos.x + dx * d, pos.y, pos.z + dz * d) then return d - kStep end
    end
    return enough
end

-- Four lines across the place: on each of them one side has to stay open.
local function leavesRoom(pos, size)
    local enough = math.ceil((size + kPass) / kStep) * kStep
    for i = 0, 3 do
        local dx, dz = math.cos(i * math.pi / 4), math.sin(i * math.pi / 4)
        if reach(pos, dx, dz, enough) < enough and reach(pos, -dx, -dz, enough) < enough then return false end
    end
    return true
end

SiegeXLeavesRoom = leavesRoom

-- On stairs or a ramp, or right at the end of one? The floor is followed outwards in eight directions: one that
-- keeps rising or falling over a metre is a slope, a single step or kerb is not.
local kSteep = 0.35         -- metres of height in a metre
local kStairs = 2           -- metres kept clear beside the building
local function onStairs(pos, size)
    if kSiegeConfig.botBuildOffStairs == false then return false end
    local floor = Pathing.GetClosestPoint(Vector(pos.x, pos.y, pos.z))
    if not floor or math.abs(floor.y - pos.y) > 1.6 then return false end
    for i = 0, 7 do
        local dx, dz = math.cos(i * math.pi / 4) * kStep, math.sin(i * math.pi / 4) * kStep
        local before, last = nil, floor.y
        for n = 1, math.ceil((size + kStairs) / kStep) do
            local at = Vector(pos.x + dx * n, last + 0.1, pos.z + dz * n)
            local near = Pathing.GetClosestPoint(at)
            if not near or (near - at):GetLength() < 0.001 or (near - at):GetLengthXZ() > 0.3 or math.abs(near.y - last) > 0.9 then break end
            local rise = near.y - last
            if before and rise * before > 0 and math.abs(rise + before) > kSteep and math.min(math.abs(rise), math.abs(before)) > 0.1 then return true end
            before, last = rise, near.y
        end
    end
    return false
end
SiegeXOnStairs = onStairs

-- What a building would cut off. The floor round the place asked for is walked once in 0.8 m squares, ramps and
-- all; a building takes its squares out, and what can then no longer be walked to from the rest is cut off
-- (sg_supersiege9001: factory, armory and gate shut the marines in beside their own Command Station).
local kCell = 0.8
local kReach = 45
local kMostCells = 3500
local kSmallLoss = 6        -- squares that may go: a corner behind the building
local kMostLoss = 40        -- more than this (25 square metres) is never built shut, room or no room
local kFresh = 60          -- seconds a walked floor is used; new buildings are taken out of it in the meantime
local kRewalk = 10         -- seconds at least between two walks because a building was lost
local kForget = 120        -- seconds without a question
local kPatience = 8        -- seconds a first walk may take. After that the place is not checked for what it cuts off

-- A walk takes some ten thousand mesh queries. It runs as a coroutine, a small part of it each server tick. The floor
-- walked before stays in use until the new one is there. For a place never asked about before there is no answer yet.
local kBudget = 300        -- mesh queries a tick
local spread = rawget(_G, "Event") ~= nil
local working, spent = false, 0
local function pay(cost)
    if not working then return end
    spent = spent + cost
    if spent >= kBudget then coroutine.yield() end
end

local function cellKey(ix, iz, y) return ix * 4096 + iz + math.floor(y / 1.5 + 0.5) * 16777216 end

-- Floor all the way between two squares?
local function joined(a, b)
    local at = Vector((a.x + b.x) / 2, (a.y + b.y) / 2 + 0.05, (a.z + b.z) / 2)
    local floor = Pathing.GetClosestPoint(at)
    return floor and (floor - at):GetLength() > 0.001 and (floor - at):GetLengthXZ() < 0.35 and math.abs(floor.y - at.y) < 0.9
end

local function buildGrid(around)
    local cells, list = {}, {}
    local function add(x, y, z)
        local ix, iz = math.floor(x / kCell + 0.5), math.floor(z / kCell + 0.5)
        for _, shift in ipairs({ 0, 1.5, -1.5 }) do
            local old = cells[cellKey(ix, iz, y + shift)]
            if old and math.abs(old.y - y) < 1.1 then return old end
        end
        -- On a slope the nearest floor lies to one side, so it is asked for lower and higher too.
        local floor
        for _, shift in ipairs({ 0.05, -0.5, 0.55 }) do
            local at = Vector(ix * kCell, y + shift, iz * kCell)
            pay(1)
            local near = Pathing.GetClosestPoint(at)
            if near and (near - at):GetLength() > 0.001 and (near - at):GetLengthXZ() <= 0.45 and math.abs(near.y - y) <= 1.1 then floor = near break end
        end
        if not floor then return end
        -- Where the floor really is: a ledge can be narrower than a square.
        local cell = { x = floor.x, y = floor.y, z = floor.z, ix = ix, iz = iz, links = {} }
        cells[cellKey(ix, iz, floor.y)] = cell
        list[#list + 1] = cell
        return cell
    end
    -- Asked from above the floor (the first portals: two metres over the Command Station, which is a hole in it), it
    -- is looked for lower down. An empty floor would let every place pass.
    for _, down in ipairs({ 0, 1, 2, 3 }) do
        for _, radius in ipairs({ 2.5, 4, 6, 8 }) do
            for step = 0, 7 do
                local angle = step * math.pi / 4
                add(around.x + math.cos(angle) * radius, around.y - down, around.z + math.sin(angle) * radius)
            end
        end
        if #list > 0 then break end
    end
    -- Outwards from the place asked for, till the floor ends or is far enough off.
    local i = 1
    local function walk()
    while i <= #list and #list < kMostCells do
        local cell = list[i]
        if (Vector(cell.x, 0, cell.z) - Vector(around.x, 0, around.z)):GetLength() < kReach then
            for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                local other = add((cell.ix + d[1]) * kCell, cell.y, (cell.iz + d[2]) * kCell)
                pay(1)
                if other and not cell.links[other] and joined(cell, other) then cell.links[other], other.links[cell] = true, true end
            end
        else cell.edge = true end
        i = i + 1
    end
    end
    walk()
    -- On from there, past the buildings that cut the floor on a narrow strip.
    local F = SiegeXFieldBots
    local links = {}
    if F and F.passes then
        -- Looking for the gaps past one building takes about a hundred queries and some paths.
        local late = working
        for _ = 1, 200 do
            if not late then break end
            _, late = F.passes(around, kReach, 1)
            pay(150)
        end
        links = F.passes(around, kReach, working and 0 or 100)
    end
    local more = true
    local function has(p)
        for _, cell in ipairs(list) do
            if math.abs(cell.y - p.y) < 1.2 and (cell.x - p.x) ^ 2 + (cell.z - p.z) ^ 2 < 2.6 then return true end
        end
        return false
    end
    while more and #list < kMostCells do
        more = false
        for _, link in ipairs(links) do
            pay(5)
            local a, b = has(link.a), has(link.b)
            if a ~= b then
                local p = a and link.b or link.a
                local before = #list
                for _, d in ipairs({ { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                    if #list == before then add(p.x + d[1] * kCell, p.y, p.z + d[2] * kCell) end
                end
                if #list > before then more = true walk() end
            end
        end
    end
    while i <= #list do list[i].edge = true i = i + 1 end
    return list
end

-- Marks what is linked to the outside: the squares where the walk stopped for its length, not at a wall. A bridge
-- can leave the base close by that edge, so what counts is not how much floor lies on each side of a building but
-- what loses its way out (sg_supersiege9001: a Prototype Lab on the strip that is the platform's only exit).
local function outside(list, gone)
    local seen, queue = {}, {}
    for _, cell in ipairs(list) do
        if cell.edge and not gone[cell] then seen[cell] = true queue[#queue + 1] = cell end
    end
    if #queue == 0 then
        -- The whole floor is within reach: its largest part is the outside.
        local most = {}
        local done = {}
        for _, start in ipairs(list) do
            if not done[start] and not gone[start] then
                local part, n = { start }, 1
                done[start] = true
                while n <= #part do
                    for other in pairs(part[n].links) do
                        if not done[other] and not gone[other] then done[other] = true part[#part + 1] = other end
                    end
                    n = n + 1
                end
                if #part > #most then most = part end
            end
        end
        for _, cell in ipairs(most) do seen[cell] = true end
        return seen
    end
    local n = 1
    while n <= #queue do
        for other in pairs(queue[n].links) do
            if not seen[other] and not gone[other] then seen[other] = true queue[#queue + 1] = other end
        end
        n = n + 1
    end
    return seen
end

local function cover(list, gone, pos, radius, owner)
    local any = false
    for _, cell in ipairs(list) do
        if cell.owner ~= (owner or false) and math.abs(cell.y - pos.y) < 1.5 and (cell.x - pos.x) ^ 2 + (cell.z - pos.z) ^ 2 < radius * radius then gone[cell], any = true, true end
    end
    return any
end

-- The gaps past buildings that Walk.lua takes marines through join squares too. Ladders do not count: Exos and MACs
-- on the ground cannot use them, so a base has to keep its walk.
-- Returns whether some of them have still to be looked for.
local function addLinks(grid, around)
    local F = SiegeXFieldBots
    for i = #grid.list, grid.walked + 1, -1 do
        for other in pairs(grid.list[i].links) do other.links[grid.list[i]] = nil end
        grid.list[i] = nil
    end
    if not F or not F.passes then return end
    -- To all the squares about each end: the nearest one may be part of the building's hole.
    local function ends(point, cell)
        for i = 1, grid.walked do
            local other = grid.list[i]
            if not grid.taken[other] and math.abs(other.y - point.y) < 1.2 and (other.x - point.x) ^ 2 + (other.z - point.z) ^ 2 < 2.6 then
                other.links[cell], cell.links[other] = true, true
            end
        end
    end
    local function join(a, points, b, owner)
        local last
        for i = 0, #points do
            local p = points[i] or a
            local cell = { x = p.x, y = p.y, z = p.z, links = {}, owner = owner }
            if last then last.links[cell], cell.links[last] = true, true end
            grid.list[#grid.list + 1] = cell
            if i == 0 then ends(a, cell) end
            last = cell
        end
        ends(b, last)
    end
    local links, late = F.passes(around, kReach, spread and 0 or 100)
    for _, link in ipairs(links) do join(link.a, link.points, link.b, link.id) end
    return late
end

-- The floors walked: { around, list, walked, at, count, taken, open }.
local floors, queue, job, floorRound = {}, {}, nil, nil

local function walkFloor(floor)
    local at, count = Shared.GetTime(), #GetEntitiesWithMixinForTeam("Construct", kTeam1Index)
    local list = buildGrid(floor.around)
    -- Its stairs and ramps: squares between a higher and a lower one.
    local stairs = {}
    for _, cell in ipairs(list) do
        for _, axis in ipairs({ "ix", "iz" }) do
            local up, down
            for other in pairs(cell.links) do
                if other[axis] ~= cell[axis] then
                    if other[axis] > cell[axis] then up = other else down = other end
                end
            end
            if up and down and math.abs(up.y - down.y) > kSteep * kCell * 2 and (up.y - cell.y) * (cell.y - down.y) > 0 then stairs[#stairs + 1] = cell break end
        end
    end
    floor.stairs = stairs
    floor.list, floor.walked, floor.at, floor.count = list, #list, at, count
    floor.settled, floor.lost, floor.linked, floor.failed = false, false, false, false
end
-- The gaps past the buildings that came since the walk.
local function linkFloor(floor)
    local F = SiegeXFieldBots
    for _ = 1, 200 do
        local _, late = F.passes(floor.around, kReach, 1)
        if not late then break end
        pay(150)
    end
    floor.settled, floor.linked = false, true
end
local function enqueue(floor, work)
    if floor.queued then return end
    floor.queued = true
    queue[#queue + 1] = { floor = floor, work = work }
end

-- Before a round starts the game places the first Infantry Portals, and it asks only once (TEH) or again after ten
-- seconds: they have to get their place at once, whatever it costs. Nobody plays yet.
local function firstPortal(techId)
    if techId ~= rawget(kTechId, "InfantryPortal") then return false end
    local rules = GetGamerules and GetGamerules()
    return rules ~= nil and not rules:GetGameStarted()
end

-- The floor round a place. nil: still being walked for the first time, ask again. false: it cannot be had.
local function floorOf(around, atOnce)
    local now = Shared.GetTime()
    -- Asked from above the floor (the game does so for the first portals): the walk has to start on it.
    local base = Pathing.GetClosestPoint(around)
    if base and (base - around):GetLengthXZ() < 4 and math.abs(base.y - around.y) < 3 then around = Vector(around.x, base.y, around.z) end
    local round = SiegeXLifetime and SiegeXLifetime.round or 0
    if round ~= floorRound then floors, queue, job, floorRound = {}, {}, nil, round end
    local floor
    for i = #floors, 1, -1 do
        local f = floors[i]
        if math.abs(f.around.x - around.x) < 2 and math.abs(f.around.z - around.z) < 2 and math.abs(f.around.y - around.y) < 1.5 then floor = floor or f
        elseif not f.queued and now - f.used > kForget then table.remove(floors, i) end
    end
    if not floor then
        floor = { around = Vector(around), since = now }
        floors[#floors + 1] = floor
    end
    floor.used = now
    -- A building that is gone leaves its hole in the walked floor, so that calls for a new walk.
    if floor.list and #GetEntitiesWithMixinForTeam("Construct", kTeam1Index) < floor.count then floor.lost = true end
    if not floor.list or now - floor.at > kFresh or floor.lost and (not spread or now - floor.at > kRewalk) then
        if not spread then walkFloor(floor)
        elseif atOnce and not floor.list then
            local ok, problem = pcall(walkFloor, floor)
            if not ok then
                floor.failed, floor.retry = true, now + 30
                Shared.Message("[SiegeX bots] Floor for buildings: " .. tostring(problem))
            end
        elseif now >= (floor.retry or 0) then enqueue(floor, walkFloor) end
    end
    if floor.list then return floor end
    if floor.failed or now - floor.since > kPatience then return false end
end

if spread then
    Event.Hook("UpdateServer", function()
        if not job then
            job = table.remove(queue, 1)
            if not job then return end
            job.run = coroutine.create(job.work)
        end
        local current = job
        working, spent = true, 0
        local ok, problem = coroutine.resume(current.run, current.floor)
        working = false
        if ok and coroutine.status(current.run) ~= "dead" then return end
        job, current.floor.queued = nil, false
        if not ok then
            current.floor.failed, current.floor.retry = true, Shared.GetTime() + 30
            Shared.Message("[SiegeX bots] Floor for buildings: " .. tostring(problem))
        end
    end)
end

-- The open squares right beside a building: from there it is built, used and mended.
local kSide = 1.3
local function sideOf(floor, pos, radius, open)
    local side, far = {}, (radius + kSide) ^ 2
    for i = 1, floor.walked do
        local cell = floor.list[i]
        if open[cell] and math.abs(cell.y - pos.y) < 1.5 and (cell.x - pos.x) ^ 2 + (cell.z - pos.z) ^ 2 < far then side[#side + 1] = cell end
    end
    return side
end

-- Does what a building covers (gone) part the floor beside it? The squares round it are looked for from one another
-- first: found close by, nothing is parted and the whole floor need not be walked.
-- "Outside" alone does not tell: asked from a Phase Gate outside the base, the 45 m end inside the base too, and both
-- halves counted as open (sg_isolation: an Armory in Crossing right behind the only door of Marine Start; the bots
-- stood in their base for the rest of the round).
local kNearby = 260        -- squares looked at for that
local function rimOf(floor, gone)
    local rims, done = {}, {}
    for start in pairs(gone) do
        if not floor.taken[start] and not done[start] then
            local part, rim, seen, n = { start }, {}, {}, 1
            done[start] = true
            while n <= #part do
                for other in pairs(part[n].links) do
                    if gone[other] then
                        if not floor.taken[other] and not done[other] then done[other] = true part[#part + 1] = other end
                    elseif floor.open[other] and not seen[other] then seen[other] = true rim[#rim + 1] = other end
                end
                n = n + 1
            end
            if #rim > 1 then rims[#rims + 1] = rim end
        end
    end
    return rims
end
local function flood(start, gone, seen, most, wanted)
    local queue, n, left = { start }, 1, wanted and #wanted or 0
    local want = {}
    for _, cell in ipairs(wanted or {}) do want[cell] = true end
    seen[start] = true
    if want[start] then left = left - 1 end
    while n <= #queue and n <= most and (not wanted or left > 0) do
        for other in pairs(queue[n].links) do
            if not seen[other] and not gone[other] then
                seen[other] = true
                queue[#queue + 1] = other
                if want[other] then left = left - 1 end
            end
        end
        n = n + 1
    end
    return #queue, left == 0
end
-- Where the squares beside a place do not meet close by, the whole floor has to be walked to tell what is cut off:
-- 1.5 ms of script on a big floor. In a full base every try of a search came to that, close to 30 ms in one tick. So a
-- search does it for so many places only; the others count as bad, and the next search tries other places.
local kFullLooks = 5
local kOtherLooks = 2       -- and so many more on the other floor of the room
local looks                 -- left in this search. nil: no limit
local function parted(floor, gone)
    local lost, whole = 0, true
    for _, rim in ipairs(rimOf(floor, gone)) do
        local _, near = flood(rim[1], gone, {}, kNearby, rim)
        if not near then
            if whole and looks then
                if looks <= 0 then return end
                looks = looks - 1
            end
            whole = false
            -- All but the largest of the parts is what the others cannot walk to any more.
            local seen, sum, most = {}, 0, 0
            for _, cell in ipairs(rim) do
                if not seen[cell] then
                    local size = flood(cell, gone, seen, math.huge)
                    sum, most = sum + size, math.max(most, size)
                end
            end
            lost = math.max(lost, sum - most)
        end
    end
    return lost, whole
end

-- Squares of floor that would lose their way out with a building of this radius at pos, and whether it or another
-- building could then no longer be walked up to. nil: not known yet. Endless: not looked at (kFullLooks).
local function cutOff(pos, radius, around)
    local floor = floorOf(around)
    if not floor then return floor == false and 0 or nil end
    local built = GetEntitiesWithMixinForTeam("Construct", kTeam1Index)
    if floor.count ~= #built or not floor.settled then
        if floor.count ~= #built then floor.linked = false end
        floor.count, floor.settled, floor.taken = #built, true, {}
        local function take()
            for _, ent in ipairs(built) do
                local hole = ent.GetTechId and LookupTechData(ent:GetTechId(), kTechDataObstacleRadius, nil)
                if hole and ent:GetIsAlive() then cover(floor.list, floor.taken, ent:GetOrigin(), hole + 0.4, ent:GetId()) end
            end
        end
        take()
        local late = addLinks(floor, floor.around)
        take()
        floor.open = outside(floor.list, floor.taken)
        -- Where each building can be walked up to now.
        floor.sides = {}
        for _, ent in ipairs(built) do
            local hole = ent.GetTechId and LookupTechData(ent:GetTechId(), kTechDataObstacleRadius, nil)
            local side = hole and ent:GetIsAlive() and sideOf(floor, ent:GetOrigin(), hole + 0.4, floor.open)
            if side and #side > 0 then floor.sides[#floor.sides + 1] = side end
        end
        -- Until those are found a building counts as shutting more than it does, never less.
        if late and spread and not floor.linked then enqueue(floor, linkFloor) end
    end
    local gone = {}
    for cell in pairs(floor.taken) do gone[cell] = true end
    if not cover(floor.list, gone, pos, radius) then return 0, false end
    local split, whole = parted(floor, gone)
    if not split then return math.huge, true, math.huge end
    local open, lost = nil, 0
    if whole then
        open = setmetatable({}, { __index = function(_, cell) return not gone[cell] and floor.open[cell] or nil end })
    else
        open = outside(floor.list, gone)
        for cell in pairs(floor.open) do
            if not open[cell] and not gone[cell] then lost = lost + 1 end
        end
    end
    local inside = lost
    lost = math.max(lost, split)
    local own, shuts = #sideOf(floor, pos, radius, open) == 0, false
    for _, side in ipairs(floor.sides) do
        if shuts then break end
        shuts = true
        for _, cell in ipairs(side) do if open[cell] then shuts = false break end end
    end
    return lost, shuts or own, inside, shuts
end

-- Can this place be walked to from the station, with what stands now?
local function fromStation(floor, pos, radius, around)
    local seen = {}
    for i = 1, floor.walked do
        local cell = floor.list[i]
        if not seen[cell] and not floor.taken[cell] and math.abs(cell.y - around.y) < 1.5 and (cell.x - around.x) ^ 2 + (cell.z - around.z) ^ 2 < 25 then
            flood(cell, floor.taken, seen, math.huge)
        end
    end
    return #sideOf(floor, pos, radius, seen) > 0
end

function SiegeXCutOff(pos, radius, around)
    looks = nil
    local lost = cutOff(pos, radius, around)
    return lost
end

-- Beside the stairs of a walked floor? The look along eight lines (onStairs) can miss a narrow flight.
local kClear = 1.4          -- metres between a building and the nearest square of the stairs
local function byStairs(floor, pos, size)
    if kSiegeConfig.botBuildOffStairs == false or not floor or not floor.stairs then return false end
    for _, cell in ipairs(floor.stairs) do
        if math.abs(cell.y - pos.y) < 1.8 and (cell.x - pos.x) ^ 2 + (cell.z - pos.z) ^ 2 < (size + kClear) ^ 2 then return true end
    end
    return false
end

-- Is the floor round this place known? Asking has it walked.
function SiegeXFloorReady(around, atOnce) return floorOf(around, atOnce) ~= nil end

-- The floor of a free tech point is kept for a Command Station.
local function onTechPoint(techId, pos, size)
    if techId == kTechId.CommandStation then return false end
    for _, point in ipairs(GetEntitiesWithinRange("TechPoint", pos, size + 2.8)) do
        if not point:GetAttached() then return true end
    end
    return false
end

-- The way into the pre-combat arena stands in the base until the front doors open.
local kPortalOffPad = 3.6   -- an Infantry Portal keeps farther away: marines spawn at it
local function onPad(pos, size, techId)
    local room = SiegeXPractice and SiegeXPractice.room
    local pad = room and room.blue
    return pad ~= nil and math.abs(pad.y - pos.y) < 2 and (pad - pos):GetLengthXZ() < (techId and techId == rawget(kTechId, "InfantryPortal") and kPortalOffPad or size + 1.5)
end

-- A place on this square of the floor. The game's own search starts half a metre over the walking mesh, which can
-- lie another 0.4 m over the floor, with a capsule 2.5 m high: under a ceiling of 3.3 m it finds nothing. It also
-- wants a clear line to the point asked round, and a Command Station's can lie a centimetre under the floor
-- (sg_isolation: both, so only the stairs and the floor below were ever offered). Here the capsule is the same but
-- stands on the real floor, and there is no line. Answers like the game's: one capsule radius over the floor.
local function pickOn(techId, x, y, z)
    if not Shared.TraceRay or not Shared.CollideCapsule then return end
    local extents = GetExtents and GetExtents(techId) or Vector(0.5, 0.5, 0.5)
    local radius, height = extents.x + 0.5, extents.y
    local down = Shared.TraceRay(Vector(x, y + 1, z), Vector(x, y - 1.5, z), CollisionRep.Move, PhysicsMask.AllButPCsAndRagdolls, EntityFilterAll())
    if down.fraction >= 1 or down.fraction <= 0 or down.normal.y < 0.9 then return end
    local floor = down.endPoint
    if Shared.CollideCapsule(Vector(x, floor.y + 0.1 + height * 0.5 + radius, z), radius, height, CollisionRep.Default, PhysicsMask.AllButPCs, nil) then return end
    return Vector(x, floor.y + radius, z)
end
local function pickIn(techId, cell)
    return pickOn(techId, cell.x + (math.random() - 0.5) * kCell, cell.y, cell.z + (math.random() - 0.5) * kCell)
end

local function isFactory(techId)
    return techId == kTechId.RoboticsFactory or techId == rawget(kTechId, "ARCRoboticsFactory")
end

-- A factory looks to +z, and MACs and ARCs drive out that way: open floor there, and not in front of another one.
local function drivesOut(pos)
    if reach(pos, 0, 1, 6) < 6 then return false end
    for _, other in ipairs(GetEntitiesForTeam("RoboticsFactory", kTeam1Index)) do
        local at = other:GetOrigin()
        if math.abs(at.y - pos.y) < 2 and math.abs(at.x - pos.x) < 4 and math.abs(at.z - pos.z) < 9 then return false end
    end
    return true
end

-- The game adds free portals during a round too (players join, Shine's ExtraIps), several in one moment, and TEH does
-- not look whether one stands there. The distance is the standard game's own between two.
local kPortalSpacing = 3
local function isPortal(techId) return techId == rawget(kTechId, "InfantryPortal") end
local function portalNear(pos) return #GetEntitiesForTeamWithinRange("InfantryPortal", kTeam1Index, pos, kPortalSpacing) > 0 end

-- The marines' own Command Station is what is built round?
local function atStation(around)
    return #GetEntitiesForTeamWithinRange("CommandStation", kTeam1Index, around, 5) > 0
end

local function roomName(pos)
    local room = GetLocationForPoint and GetLocationForPoint(pos)
    return room and room:GetName() or ""
end

-- The floor of the Command Station is full: a place on another floor of the same room, one that can be walked to
-- (sg_isolation: a small platform with a wide floor below it). Not for portals, which have to stay by the station.
local function opens(pos, radius, around)
    local cut, shuts = cutOff(pos, radius, around)
    return (cut or 0) <= kSmallLoss and not shuts
end
local kOtherTries = 14
local notedAt
local function otherFloor(techId, around, distance, size, radius, ...)
    if distance < 10 or techId == kTechId.InfantryPortal or techId == kTechId.CommandStation or not atStation(around) then return end
    local floor = floorOf(around)
    if not floor or not floor.list then return end
    if looks then looks = looks + kOtherLooks end
    local room, cells = roomName(around), {}
    for i = 1, floor.walked do
        local cell = floor.list[i]
        if math.abs(cell.y - around.y) >= kLevel and (Vector(cell.x, cell.y, cell.z) - around):GetLength() < kNearBase - 1.5 then cells[#cells + 1] = cell end
    end
    for _ = 1, #cells > 0 and kOtherTries or 0 do
        local cell = cells[math.random(#cells)]
        local at = Vector(cell.x, cell.y + 0.5, cell.z)
        if roomName(at) == room and not onStairs(at, size) then
            local pos = stock(techId, at, 2, ...) or pickIn(techId, cell)
            if pos and math.abs(pos.y - at.y) < 1.5 and (pos - around):GetLength() < kNearBase and roomName(pos) == room
                and not byStairs(floor, pos, size) and not onStairs(pos, size) and leavesRoom(pos, size) and not onTechPoint(techId, pos, size)
                and #GetEntitiesWithinRange("ResourcePoint", pos, size + 2) == 0
                and (not isFactory(techId) or drivesOut(pos)) and opens(pos, radius, around) then
                if notedAt ~= floorRound then
                    notedAt = floorRound
                    Shared.Message("[SiegeX bots] The floor of the Command Station is full; building goes on on another floor of the room")
                end
                return pos
            end
        end
    end
end

-- Is this place, on another floor than the station's, one of those?
function SiegeXOtherFloor(pos, around)
    return kSiegeConfig.botBuildOtherFloor ~= false and atStation(around) and roomName(pos) ~= "" and roomName(pos) == roomName(around)
end

-- A place away from the base can be all slope: after this many tries without one it may be used.
local kSlopeMisses = 25
local kFullKeep = 30        -- seconds a floor counts as full
local slopes = {}
local narrow = 0            -- the same for a front Phase Gate where every place shuts the passage it stands in

-- In a corner or a dead end of the base nobody has to walk past a building. There it is enough that it cuts nothing
-- off, also with this much more round it (sg_isolation: "room to walk past" left hardly a place on a platform of
-- 23 x 10 m, with three pockets of 4 to 5 m empty).
local kSpare = 0.9
local kGood = 4             -- good places looked at before one is chosen
local function aside(pos, radius, around) return (cutOff(pos, radius + kSpare, around) or kMostLoss) <= kSmallLoss end
function SiegeXAside(techId, pos, around)
    looks = nil
    return atStation(around) and aside(pos, LookupTechData(techId, kTechDataObstacleRadius, 1) + 0.5, around)
end

-- The map's own places and the floor to leave free (botMarineBuildSpots). Only for the commander's own plans for the
-- base: what a player asks for is looked for within 6 m of him.
local kOwnFrom = 8
local kSpotRefusals = 3     -- so many orders for a place the game turned down
local kSpotRest = 60        -- then it rests this long
-- Only orders count, not how often a place was asked for: TEH's commander asks for one again and again while it still
-- weighs what to do (sg_supersiege9001: the balcony was passed over for three Prototype Labs in a row).
local turnedDown = {}
function SiegeXSpotOrdered(techId, pos, done)
    local set = pos and kSiegeConfig.botMarineBuildSpots
    local spots = set and Shared.GetMapName and set[Shared.GetMapName()]
    if not spots then return end
    for _, list in ipairs({ spots[EnumToString(kTechId, techId)] or {}, spots.any or {} }) do
        for _, at in ipairs(list) do
            if math.abs(at[1] - pos.x) < 0.6 and math.abs(at[3] - pos.z) < 0.6 and math.abs(at[2] - pos.y) < 2 then
                local bad = turnedDown[at] or { count = 0 }
                if done then bad = nil
                else
                    bad.count = bad.count + 1
                    if bad.count >= kSpotRefusals then bad.count, bad.rests = 0, Shared.GetTime() + kSpotRest end
                end
                turnedDown[at] = bad
                return
            end
        end
    end
end
if CommanderBrain and CommanderBrain.ExecuteTechId then
    local execute = CommanderBrain.ExecuteTechId
    function CommanderBrain:ExecuteTechId(commander, techId, position, host, ...)
        if not kSizes[techId] or not position or commander:GetTeamNumber() ~= kTeam1Index then return execute(self, commander, techId, position, host, ...) end
        -- Not for a place that only lacks money, technology or supply. Asked before: the order changes the answers.
        local node = commander:GetTechTree():GetTechNode(techId)
        local allowed, afford = false, false
        if node and host and host.GetTechAllowed then allowed, afford = host:GetTechAllowed(techId, node, commander) end
        local need = LookupTechData(techId, kTechDataSupply, 0) or 0
        local full = need > 0 and GetSupplyUsedByTeam and GetSupplyUsedByTeam(kTeam1Index) + need > GetMaxSupplyForTeam(kTeam1Index)
        local result, more = execute(self, commander, techId, position, host, ...)
        if result or allowed and afford and not full then SiegeXSpotOrdered(techId, position, result) end
        return result, more
    end
end
local function mapSpots(techId, distance)
    local set = kSiegeConfig.botMarineBuildSpots
    local spots = set and Shared.GetMapName and set[Shared.GetMapName()] or nil
    if not spots or distance < kOwnFrom or techId == kTechId.CommandStation then return end
    -- keepClearOfAll: portals and factories keep off that floor too. Not the first portals: without them no marine comes back.
    if isPortal(techId) then return spots.keepClearOfAll and not firstPortal(techId) and { keepClear = spots.keepClear } or nil end
    return spots
end
local function keptClear(spots, x, y, z)
    for _, box in ipairs(spots and spots.keepClear or {}) do
        if x > box[1] and x < box[3] and z > box[2] and z < box[4] and math.abs(y - box[5]) < 1.8 then return true end
    end
    return false
end
-- Said in the bot log, unless a building simply stands there already.
local function passedOver(techId, at, why)
    if not SiegeXBotDebug or not SiegeXBotDebug.reject then return end
    for _, ent in ipairs(GetEntitiesWithMixinForTeam("Construct", kTeam1Index)) do
        local pos = ent:GetOrigin()
        if math.abs(pos.x - at[1]) < 1.5 and math.abs(pos.z - at[3]) < 1.5 and math.abs(pos.y - at[2]) < 2 then return end
    end
    SiegeXBotDebug.reject(string.format("%s at the map's spot %.1f %.1f", EnumToString(kTechId, techId), at[1], at[3]), why)
end
local function ownSpot(techId, around, size, spots)
    if not spots or isFactory(techId) or not atStation(around) then return end
    local radius, now = LookupTechData(techId, kTechDataObstacleRadius, 1) + 0.5, Shared.GetTime()
    for _, list in ipairs({ spots[EnumToString(kTechId, techId)] or {}, spots.any or {} }) do
        for _, at in ipairs(list) do
            local bad = turnedDown[at]
            local rests = bad and bad.rests
            if rests and now < rests and rests - now <= kSpotRest then passedOver(techId, at, "the game refused it three times")
            else
                local why = "no room for the building"
                -- The place itself, else a little beside it.
                for try = 0, 4 do
                    local dx, dz = try > 0 and math.cos(try * math.pi / 2) * 0.4 or 0, try > 0 and math.sin(try * math.pi / 2) * 0.4 or 0
                    local pos = pickOn(techId, at[1] + dx, at[2], at[3] + dz)
                    if pos and not onPad(pos, size, techId) then
                        -- The map's portals can shut off the platform and the balcony behind it by themselves. Marines
                        -- come back at those portals, so there it is enough that the way from the station is open.
                        local cut, shuts, _, others = cutOff(pos, radius, around)
                        local floor = shuts and not others and floorOf(around)
                        if (cut or 0) <= kSmallLoss and (not shuts or floor and floor.list and fromStation(floor, pos, radius, around)) then
                            return pos
                        end
                        why = (cut or 0) > kSmallLoss and string.format("would cut off %.0f squares", cut) or others and "would shut in another building" or "no way there from the station"
                        break       -- it would cut something off; a little beside it too
                    end
                end
                passedOver(techId, at, why)
            end
        end
    end
end

local function search(techId, around, distance, size, ...)
    local spots = mapSpots(techId, distance)
    local own = ownSpot(techId, around, size, spots)
    if own then return own end
    if looks then looks = kFullLooks end
    if isFactory(techId) and not (spots and spots.keepClearOfAll) then spots = nil end
    local first, best, bestCut, bestInside, steep
    local radius = LookupTechData(techId, kTechDataObstacleRadius, 1) + 0.5
    local wide = distance * 1.5
    if techId == kTechId.PhaseGate or techId == kTechId.Armory then wide = math.max(distance, math.min(wide, kNearBase)) end
    if techId == kTechId.InfantryPortal then wide = distance end         -- has to stay by its Command Station
    local known = floorOf(around)
    -- In the base: every other try goes to a square of the station's own floor, where the game's pick, anywhere in
    -- a wide circle, seldom comes. Of the good places the one most tucked away is taken, so that more fit.
    local home, cells = atStation(around) or firstPortal(techId), {}
    if home and known and known.list then
        for i = 1, known.walked do
            local cell = known.list[i]
            if math.abs(cell.y - around.y) < kLevel and not (known.taken and known.taken[cell]) and not keptClear(spots, cell.x, cell.y, cell.z) and (Vector(cell.x, cell.y, cell.z) - around):GetLength() < distance - 0.5 then
                cells[#cells + 1] = cell
            end
        end
    end
    local found, tucked, count = nil, -1, 0
    -- Found full a moment ago: a few tries, then on to the other floor.
    local full = known and known.fullAt and Shared.GetTime() - known.fullAt < kFullKeep
    for try = 1, full and 6 or #cells > 0 and kTries * 3 or kTries * 2 do
        local pos
        if #cells > 0 and (try % 3 > 0) then
            local cell = cells[math.random(#cells)]
            pos = pickIn(techId, cell)
            if pos and (pos - around):GetLength() > distance then pos = nil end
        else pos = stock(techId, around, try > kTries and wide or distance, ...) end
        if pos and (isPortal(techId) and portalNear(pos) or onPad(pos, size, techId) or keptClear(spots, pos.x, pos.y - 1, pos.z)) then pos = nil end
        if pos and not onTechPoint(techId, pos, size) then
            local level = math.abs(pos.y - around.y) < kLevel
            local cut, shuts, inside
            if level then cut, shuts, inside = cutOff(pos, radius, around) cut = (cut or 0) + (shuts and home and 20 or 0) end
            local good = level and cut <= kSmallLoss and (leavesRoom(pos, size) or home and aside(pos, radius, around))
                and (not isFactory(techId) or drivesOut(pos))
            -- The look for stairs costs the most, so only a place that would be used gets it.
            if good or not first or level and (not best or cut < bestCut) then
                if byStairs(known, pos, size) or onStairs(pos, size) then steep = steep or pos
                else
                    if good and not home then
                        if techId == kTechId.PhaseGate then narrow = 0 end
                        return pos
                    end
                    if good then
                        local walls = 0
                        for i = 0, 7 do
                            local dx, dz = math.cos(i * math.pi / 4), math.sin(i * math.pi / 4)
                            if reach(pos, dx, dz, size + 1.5) < size + 1.5 then walls = walls + 1 end
                        end
                        if walls > tucked then found, tucked = pos, walls end
                        count = count + 1
                        if count >= kGood then break end
                    end
                    first = first or pos
                    if level and (not best or cut < bestCut) then best, bestCut, bestInside = pos, cut, inside or 0 end
                end
            end
        end
    end
    if found then return found end
    if kSiegeConfig.botBuildOtherFloor ~= false then
        local other = otherFloor(techId, around, distance, size, radius, ...)
        if other then
            if known then known.fullAt = Shared.GetTime() end
            return other
        end
    end
    if not first and steep then
        -- Only stairs or a slope. The first portals are asked for once, so they take it.
        if firstPortal(techId) then return steep end
        slopes[techId] = (slopes[techId] or 0) + 1
        if slopes[techId] > kSlopeMisses and not atStation(around) then slopes[techId] = 0 return steep end
        if SiegeXBotDebug and SiegeXBotDebug.reject then SiegeXBotDebug.reject(EnumToString(kTechId, techId) .. " position", "on stairs") end
        return nil
    end
    -- Nothing with room to spare: on the right floor, and where it cuts off least. Rather nothing for now than a
    -- base in two halves: the commander asks again.
    -- In the base also rather nothing than a building nobody can walk up to any more.
    if best and bestCut > (home and 19 or kMostLoss) and techId ~= kTechId.CommandStation and not firstPortal(techId) then
        if techId == kTechId.PhaseGate and not home and bestInside <= kMostLoss then
            narrow = narrow + 1
            if narrow > kSlopeMisses then narrow = 0 return best end
        end
        if SiegeXBotDebug and SiegeXBotDebug.reject then SiegeXBotDebug.reject(EnumToString(kTechId, techId) .. " position", home and "would cut the base in two" or "would shut a passage") end
        return nil
    end
    return best or first
end

-- A Command Station has to stand on a free tech point. TEH's commander also looks for a place beside every
-- Phase Gate without one in its room; with no tech point there the game refused each try, 333 times in
-- one round.
local function freeTechPoint(around, distance)
    if LookupTechData(kTechId.CommandStation, kStructureAttachClass) ~= "TechPoint"
        or LookupTechData(kTechId.CommandStation, kTechDataAttachOptional, false) then return true end
    for _, point in ipairs(GetEntitiesWithinRange("TechPoint", around, distance)) do
        if not point:GetAttached() then return true end
    end
    return false
end

-- The map's own place for factories, for a base ARCs cannot drive out of.
function SiegeXFactorySpot(around)
    local set = kSiegeConfig.botMarineFactorySpot
    local at = set and set[Shared.GetMapName()]
    local spot = at and Vector(at[1], at[2], at[3])
    return spot and (spot - around):GetLength() < 40 and spot or nil
end

-- The answers lie one capsule radius over the floor, a metre for an Infantry Portal. The standard game looks for the
-- floor below before it puts a free one there. TEH takes off 0.6 m without looking, so on a map without portal points
-- of its own they hung 0.4 m in the air (sg_isolation). At 0.6 m both end on the floor.
local kPortalLift = 0.6
local function lowered(pos)
    if not pos or not Shared.TraceRay then return pos end
    local down = Shared.TraceRay(pos, pos - Vector(0, 3, 0), CollisionRep.Default, PhysicsMask.AllButPCs, EntityFilterAll())
    if down.fraction <= 0 or down.fraction >= 1 then return pos end
    return Vector(pos.x, down.endPoint.y + kPortalLift, pos.z)
end

local spotMisses = 0
-- The commander can ask for the same building at many places in one tick: five searches for a Phase Gate took 37 ms on
-- sg_atcs (2026-12-30). So kAsks of a kind are looked for in a tick, the others are "not found" for now; meanwhile a place
-- where nothing was found is remembered longer, or he would never get to the later ones. urgent: a player waits.
-- On sg_undermine one search takes 6 to 10 ms, and two or three of them, for different things, 20 ms: once kSpent
-- milliseconds went into searches in a tick, whatever is asked for next waits as well.
local kAsks, kCrowdedMiss, kSpent = 2, 8, 5
local asksAt, asks, spent, crowded, urgent = -1, {}, 0, {}, false
local function clock() return Shared.GetSystemTimeReal and Shared.GetSystemTimeReal() or 0 end

function GetRandomBuildPosition(techId, around, distance, ...)
    local own = false
    if isFactory(techId) and around and distance then
        local spot = SiegeXFactorySpot(around)
        -- Not for ever, should the game refuse the place: any factory is better than none.
        if spot and spotMisses < 20 then
            own = true
            around, distance = spot + Vector(0, 0.5, 0), 3
        end
    end
    if techId == kTechId.CommandStation and around and distance and not freeTechPoint(around, distance) then return nil end
    local size = kSizes[techId]
    if not around or not distance then return stock(techId, around, distance, ...) end
    if not size then
        -- Smaller things of the marines' base keep off the stairs and shut nothing in either.
        local home = atStation(around)
        local function pick(...)
            local pos = stock(techId, around, distance, ...)
            local floor = not pos and home and floorOf(around)
            if floor and floor.list and floor.walked > 0 then
                for _ = 1, 6 do
                    local cell = floor.list[math.random(floor.walked)]
                    if math.abs(cell.y - around.y) < kLevel and (Vector(cell.x, cell.y, cell.z) - around):GetLength() < distance then
                        pos = pickIn(techId, cell)
                        if pos then return pos end
                    end
                end
            end
            return pos
        end
        local pos = pick(...)
        if pos and home then
            local radius = LookupTechData(techId, kTechDataObstacleRadius, 0.5) + 0.5
            local function bad(at)
                if onPad(at, 0.8) or onStairs(at, 0.8) or byStairs(floorOf(around), at, 0.8) then return true end
                local cut, shuts = cutOff(at, radius, around)
                return shuts or (cut or 0) > kSmallLoss
            end
            looks = kFullLooks
            for _ = 1, 6 do
                if not pos or not bad(pos) then return pos end
                pos = pick(...)
            end
            return nil
        end
        return pos
    end
    local now = Shared.GetTime()
    local key = string.format("%d:%d/%d/%d/%d", techId, math.floor(around.x), math.floor(around.y), math.floor(around.z), math.floor(distance))
    local last = kept[key]
    -- A portal never gets a place that was given out in this moment or has one on it by now. Nor does it wait for the
    -- floor: the game may not ask again. Until the floor is known the place only has to leave room to walk past.
    local first, portal = firstPortal(techId), isPortal(techId)
    if portal and last and (last.at == now or last.pos and portalNear(last.pos)) then last = nil end
    if not first and last and now >= last.at and now - last.at < (last.pos and kKeep
        or crowded[techId] and now >= crowded[techId] and now - crowded[techId] < kCrowdedMiss and kCrowdedMiss or kMiss) then return last.pos and Vector(last.pos) or nil end
    if not SiegeXFloorReady(around, first) and not portal then return nil end
    if not first and not portal and not urgent then
        if asksAt ~= now then asksAt, asks, spent = now, {}, 0 end
        asks[techId] = (asks[techId] or 0) + 1
        if asks[techId] > kAsks or spent > kSpent then crowded[techId] = now return nil end
    end
    -- The first portals and a Command Station take the best there is, so for them every place is looked at.
    looks = not first and techId ~= kTechId.CommandStation and kFullLooks or nil
    local start = clock()
    local pos = search(techId, around, distance, size, ...)
    looks = nil
    if asksAt == now then spent = spent + 1000 * (clock() - start) end
    if portal then pos = lowered(pos) end
    if own then spotMisses = pos and 0 or spotMisses + 1 end
    kept[key] = { at = now, pos = pos }
    return pos and Vector(pos)
end

-- For a player who waits for his building: while the floor is still being walked, a place that leaves room to walk
-- past, without the look at what it cuts off.
function SiegeXBuildPositionNow(techId, around, distance)
    local size = kSizes[techId]
    if not size or SiegeXFloorReady(around) then
        urgent = true
        local ok, pos = pcall(GetRandomBuildPosition, techId, around, distance)
        urgent = false
        if not ok then error(pos, 0) end
        return pos
    end
    local first
    for _ = 1, kTries do
        local pos = stock(techId, around, distance)
        if pos and math.abs(pos.y - around.y) < kLevel and not onTechPoint(techId, pos, size) then
            if not onStairs(pos, size) then
                if leavesRoom(pos, size) and (not isFactory(techId) or drivesOut(pos)) then return pos end
                first = first or pos
            end
        end
    end
    return first
end
