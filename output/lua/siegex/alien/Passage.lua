-- What alien bots build leaves the passages open.
-- A building is a hole in the floor the bots walk on. On sg_cave a tunnel entrance of the commander's and a Whip of a
-- Gorge bot's, each with room beside it, closed the hive room's exit together. From then on there was no way on foot
-- from the hives to anything: the front never moved up and no marine building was "the nearest" to attack.
-- So the floor round a place is walked, with the holes of all that stands there already, and the building may not cut
-- it in two. Commander bots (every order goes through here with its final place) and Gorge bots.
local A = SiegeXAlienBots
if not Server or kSiegeConfig.botAlienPassage == false then return end

local kCell = 0.6           -- metres. A gap narrower than that counts as shut
local kReach = 7
local kEdge = 0.95          -- the pathing floor ends 0.6 from a building; the rest is to spare
local kPart = 6             -- squares: a smaller corner may go
local kKeep, kMostChecks, kWindow = 20, 2, 0.5      -- an answer is kept; so many new ones at most in half a second
local kNames = { "Crag", "Shift", "Shade", "Whip", "Shell", "Spur", "Veil",
    "BuildTunnelEntryOne", "BuildTunnelEntryTwo", "BuildTunnelEntryThree", "BuildTunnelEntryFour",
    "BuildTunnelExitOne", "BuildTunnelExitTwo", "BuildTunnelExitThree", "BuildTunnelExitFour", "TunnelRelocate" }
local ids = {}
for _, name in ipairs(kNames) do
    local id = rawget(kTechId, name)
    if id then ids[id] = name end
end

local kAround = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
local function splits(position, radius)
    local start = Pathing.GetClosestPoint(Vector(position.x, position.y + 0.3, position.z))
    if not start or (start - position):GetLengthXZ() > 1 or math.abs(start.y - position.y) > 2 then return false end
    local n = math.floor(kReach / kCell)
    local cells, list = {}, {}
    local function key(i, j) return (i + n) * 100 + j + n end
    local first = { i = 0, j = 0, y = start.y }
    cells[key(0, 0)], list[1] = first, first
    local at = 1
    while list[at] do
        local cell = list[at]
        at = at + 1
        for _, d in ipairs(kAround) do
            local i, j = cell.i + d[1], cell.j + d[2]
            if math.abs(i) <= n and math.abs(j) <= n and cells[key(i, j)] == nil then
                local query = Vector(position.x + i * kCell, cell.y + 0.2, position.z + j * kCell)
                local floor = Pathing.GetClosestPoint(query)
                local good = floor and (floor - query):GetLength() > 0.001 and (floor - query):GetLengthXZ() < 0.3 and math.abs(floor.y - cell.y) < 1
                local new = good and { i = i, j = j, y = floor.y } or false
                cells[key(i, j)] = new
                if new then list[#list + 1] = new end
            end
        end
    end
    local hole = ((radius + kEdge) / kCell) ^ 2
    local parts = 0
    for _, from in ipairs(list) do
        if not from.done and from.i ^ 2 + from.j ^ 2 >= hole then
            local part = { from }
            from.done = true
            local next = 1
            while part[next] do
                local cell = part[next]
                next = next + 1
                for _, d in ipairs(kAround) do
                    local i, j = cell.i + d[1], cell.j + d[2]
                    local other = math.abs(i) <= n and math.abs(j) <= n and cells[key(i, j)]
                    if other and not other.done and i * i + j * j >= hole and math.abs(other.y - cell.y) < 1 then
                        other.done = true
                        part[#part + 1] = other
                    end
                end
            end
            if #part >= kPart then parts = parts + 1 end
        end
    end
    return parts > 1
end

local answers, purged, windowAt, checks = {}, 0, 0, 0
-- True: may be built. False: would close a passage. Nil: too many asked for just now, ask again.
-- atOnce: always an answer, for an order that is being given. There are few of those.
function A.leavesPassage(techId, position, atOnce)
    if not position then return true end
    local now = Shared.GetTime()
    if now - purged > 30 or now < purged then answers, purged = {}, now end
    local radius = LookupTechData(techId, kTechDataObstacleRadius, 1) or 1
    local key = string.format("%d/%d/%d/%.1f", math.floor(position.x * 2), math.floor(position.y), math.floor(position.z * 2), radius)
    local last = answers[key]
    if last and now - last.at < (last.open and 2 or kKeep) then return last.open end
    if now - windowAt >= kWindow or now < windowAt then windowAt, checks = now, 0 end
    if checks >= kMostChecks and not atOnce then return nil end
    checks = checks + 1
    local open = not splits(position, radius)
    answers[key] = { at = now, open = open }
    return open
end

local lastNote = -100
if AlienCommanderBrain and AlienCommanderBrain.ExecuteTechId then
    local execute = AlienCommanderBrain.ExecuteTechId
    function AlienCommanderBrain:ExecuteTechId(commander, techId, position, ...)
        if position and ids[techId] and A.active(commander) then
            -- The search for the place has often used up the looks of this moment. "Ask again" was a refusal without a word here,
            -- and the next order fared the same (sg_bumrush, 2026-12-30: 30 orders for a tunnel, none placed).
            local open = A.leavesPassage(techId, position, true)
            if not open then
                if open == false and Shared.GetTime() - lastNote > 20 and SiegeXBotDebug then
                    lastNote = Shared.GetTime()
                    SiegeXBotDebug.note(2, string.format("%s is not put down at %.0f %.0f %.0f: it would close a passage", ids[techId], position.x, position.y, position.z))
                end
                return false
            end
        end
        return execute(self, commander, techId, position, ...)
    end
end

-- A Gorge bot looks for a place with the same question a player's Gorge asks. Players are not held to this.
local supported = DropStructureAbility and DropStructureAbility.kSupportedStructures
for id in pairs(ids) do
    local structure = type(supported) == "table" and supported[id]
    if type(structure) == "table" and structure.GetIsPositionValid and not rawget(structure, "sxPassage") then
        local valid = structure.GetIsPositionValid
        structure.sxPassage = true
        structure.GetIsPositionValid = function(self, position, player, ...)
            local result, more = valid(self, position, player, ...)
            if result and player and player.GetIsVirtual and player:GetIsVirtual() and not A.leavesPassage(id, position) then return false end
            return result, more
        end
    end
end
