-- A tunnel behind the marines' front, when the attack on that front gets nowhere (bot commander, between the front
-- doors and the siege doors).
--   1. Stalled: for botAlienFlankAfter seconds the marines' front was neither pushed back nor lost a good part of its
--      buildings, and the aliens' own front did not move up. Buildings lost and put up again can go on for a whole
--      round (sg_supersiege9001, 2026-12-30), so they hold it up for one and a half times that at most.
--   2. A quiet room is looked for that is nearer to a Command Station on foot than the marines' front is. Quiet goes by
--      what the aliens have seen, as with their attack targets (Attack.lua): a room can turn out not to be.
--      In it, or in the next one, a place is taken away from power nodes, from resource nodes (everybody knows where those
--      are, and an extractor stands on most) and from the marines' buildings the aliens know of: infestation at one of those shows at once, and the bile of a contamination raises the alarm there. With no
--      such place it is the one furthest from them; the tunnel is not left out for that.
--   3. A tunnel end by the hive has to be ready. Then the commander contaminates the room, puts the exit on that
--      infestation and contaminates again until the exit is grown. The commander needs nobody there for it.
--   4. A Crag and a Shade go beside the exit. Off infestation they would not grow and would die, and the exit has none of
--      its own until it is mature (75 s), so the commander goes on contaminating until then.
--   5. Half of the fighters go for what is near the exit, the others go on at the front.
-- Whatever goes wrong, the next try is in another room, until all have had their turn.
-- botAlienFlank = false (bots.flankTunnel in SiegeX.json) switches it off.
local A = SiegeXAlienBots
if not Server or not A.AlienTunnelTo then return end

local kEvery = 0.5
local kFrontRange = 25          -- what stands this near the marines' front belongs to it
local kPushed = 15              -- metres further from the hives: pushed back
local kLost = 3                 -- buildings fewer than there were: progress
local kClearPlayers, kClearGuns, kClearBase = 22, 25, 30
local kPrepare = 120            -- seconds for the end by the hive
local kInfest = 12              -- seconds between contaminations. One lasts 20
local kMostSpread, kMostGrow = 4, 7     -- contaminations before the exit is down, and in all
local kAgain, kPause = 30, 180  -- seconds after a failure, and after three
local kRenew = 12
local kHold, kMostHold = 15, 10         -- the exit is up but not mature: seconds between contaminations, and how many
local kBeside = 9               -- a Crag or Shade this near the exit is its own
local kHidden = 16              -- metres from a power node, resource node or building: 7.5 the infestation, 3 where it is put, and the exit aside of it
local kRing, kRings = 8, { 10, 19 }      -- places looked at round a power node, resource node or room name
local kStep = 40                -- of those at a time
local kEnough = 12              -- hidden places that can be walked to are plenty to choose from
local kMostEach = 3             -- of each in all: what marines clear away again and again is not worth more

local state = {}

local function Note(text)
    if SiegeXBotDebug then SiegeXBotDebug.note(2, text) end
    if kSiegeConfig.botAlienLog then Shared.Message("[SiegeX bots] aliens: SiegeX " .. text) end
end

local function floorAt(point)
    for _, drop in ipairs({ 0, 1.5, 3 }) do
        local at = Vector(point.x, point.y + 0.37 - drop, point.z)
        local floor = Pathing.GetClosestPoint(at)
        if floor and (floor - at):GetLength() > 0.001 and (floor - at):GetLengthXZ() < 1.5 and math.abs(floor.y - at.y) < 1.5 then return floor end
    end
end
local function floorBeside(point)
    for i = 0, 7 do
        local a = i * math.pi / 4
        local floor = floorAt(Vector(point.x + math.cos(a) * 3, point.y, point.z + math.sin(a) * 3))
        if floor then return floor end
    end
    return floorAt(point)
end
-- All round it at several distances, the nearest first. The floor right at a Command Station can be a corner between
-- buildings with no way out.
local function floorsRound(point, radii)
    local out = {}
    for _, radius in ipairs(radii) do
        for i = 0, 3 do
            local a = (i + (radius == radii[1] and 0 or 0.5)) * math.pi / 2
            local floor = floorAt(Vector(point.x + math.cos(a) * radius, point.y, point.z + math.sin(a) * radius))
            for _, old in ipairs(out) do if floor and (old - floor):GetLength() < 1.5 then floor = nil end end
            if floor then out[#out + 1] = Vector(floor) end
        end
    end
    return out
end
local function walk(from, to)
    local points = PointArray()
    if not Pathing.GetPathPoints(from, to, points) or #points == 0 then return end
    local last = points[#points]
    if (last - to):GetLengthXZ() > 3 or math.abs(last.y - to.y) > 3 then return end
    local length, before = 0, from
    for i = 1, #points do length, before = length + (points[i] - before):GetLength(), points[i] end
    return length, points
end
local function roomOf(point)
    local location = GetLocationForPoint and GetLocationForPoint(point + Vector(0, 0.5, 0))
    return location and location:GetName() or ""
end
local function standing(class, team)
    local out = {}
    for _, ent in ipairs(GetEntitiesForTeam(class, team)) do
        if ent:GetIsAlive() and (not ent.GetIsBuilt or ent:GetIsBuilt()) then out[#out + 1] = ent end
    end
    return out
end

-- The marines' buildings the aliens know of.
local function buildings()
    local out = {}
    for _, ent in ipairs(GetEntitiesWithMixinForTeam("Construct", kTeam1Index)) do
        if not ent:isa("PowerPoint") and A.knowsMarine and A.knowsMarine(ent) then out[#out + 1] = ent end
    end
    return out
end
local function nearHive(point, hives)
    local best = math.huge
    for _, hive in ipairs(hives) do best = math.min(best, (hive:GetOrigin() - point):GetLength()) end
    return best
end
-- Where the marines hold the line: their forward position while anything stands there, else what is nearest the hives.
local function marineFront(known, hives)
    local own = kSiegeConfig.botMarineFrontSpot and kSiegeConfig.botMarineFrontSpot[Shared.GetMapName()]
    local spot = SiegeXMarineFrontSpot and SiegeXMarineFrontSpot() or own and Vector(own[1], own[2], own[3])
    if spot then
        for _, ent in ipairs(known) do if (ent:GetOrigin() - spot):GetLength() <= kFrontRange then return Vector(spot) end end
    end
    local best, distance
    for _, ent in ipairs(known) do
        local d = nearHive(ent:GetOrigin(), hives)
        if not best or d < distance then best, distance = ent, d end
    end
    return best and Vector(best:GetOrigin())
end

local function stalled(now, known, hives)
    local at = marineFront(known, hives)
    local own = A.frontPoint and A.frontPoint()
    local ownFar = own and nearHive(own, hives) or 0
    local s = state.stall
    if not at then state.stall = nil return end
    local count, far = 0, nearHive(at, hives)
    for _, ent in ipairs(known) do if (ent:GetOrigin() - at):GetLength() <= kFrontRange then count = count + 1 end end
    if not s or far >= s.far + kPushed or ownFar >= s.own + kPushed or count <= s.count - kLost then
        -- since: no progress at all. held: neither front has moved.
        local moved = not s or far >= s.far + kPushed or ownFar >= s.own + kPushed
        state.stall = { since = now, held = moved and now or s.held, count = count, far = far, own = ownFar }
        if moved then return nil, at end
        s = state.stall
    end
    s.count, s.far, s.own = math.max(s.count, count), math.min(s.far, far), math.min(s.own, ownFar)
    local after = tonumber(kSiegeConfig.botAlienFlankAfter) or 120
    return now - s.since >= after or now - s.held >= after * 1.5, at
end

-- How far the nearest power node, resource node or building is that infestation here would show at. Another storey does not count.
local function gapAt(point, known)
    local best = 40
    local function look(ent)
        local at = ent:GetOrigin()
        if math.abs(at.y - point.y) < 6 then best = math.min(best, (at - point):GetLengthXZ()) end
    end
    for _, class in ipairs({ "PowerPoint", "ResourcePoint" }) do
        for _, node in ientitylist(Shared.GetEntitiesWithClassname(class)) do look(node) end
    end
    for _, ent in ipairs(known) do look(ent) end
    return best
end

local function quiet(point, known)
    if A.blocked(point) or SiegeShieldCovers and SiegeShieldCovers(point) then return false end
    if A.IsInArcRange and A.IsInArcRange(point) or A.IsSiegeRoomName(roomOf(point)) then return false end
    local nearest = 60
    for _, ent in ipairs(known) do
        local d = (ent:GetOrigin() - point):GetLength()
        if d < 8 or d < kClearGuns and (ent:isa("Sentry") or ent:isa("Observatory") or ent:isa("PhaseGate") or ent:isa("InfantryPortal"))
            or d < kClearBase and ent:isa("CommandStation") then return false end
        nearest = math.min(nearest, d)
    end
    for _, marine in ipairs(GetEntitiesForTeamWithinRange("Player", kTeam1Index, point, kClearPlayers)) do
        if marine:GetIsAlive() and not marine:isa("Commander") and not A.practice(marine)
            and (kSiegeConfig.botAlienAttackSightedOnly == false or marine.GetIsSighted and marine:GetIsSighted()) then return false end
    end
    return true, nearest
end

-- Places to look at: by the power nodes, the resource nodes and the room names, and along the way from the marines'
-- base to their front. What costs nothing is asked first; the ways on foot follow, a few each time.
local function startSearch(at, known, hives)
    -- From where to where the marines walk: tried a few at a time until there is a way.
    local stations, ways = standing("CommandStation", kTeam1Index), {}
    table.sort(stations, function(a, b) return (a:GetOrigin() - at):GetLength() < (b:GetOrigin() - at):GetLength() end)
    local ends = floorsRound(at, { 3, 6 })
    for _, station in ipairs(stations) do
        for i, from in ipairs(floorsRound(station:GetOrigin(), { 3, 6, 9, 12 })) do
            if #ends > 0 and #ways < 32 then ways[#ways + 1] = { from = from, to = ends[(i - 1) % #ends + 1] } end
        end
    end
    if #ways == 0 then return end
    local search = { ways = ways, w = 1, at = at, list = {}, points = {}, p = 1, i = 1, found = 0 }
    local seen = {}
    function search.add(point)
        local floor = floorBeside(point)
        if not floor or nearHive(floor, hives) <= (kSiegeConfig.botAlienFrontMin or 40) + 5 or (floor - at):GetLength() < kFrontRange then return end
        for _, old in ipairs(seen) do if (old - floor):GetLength() < 6 then return end end
        seen[#seen + 1] = floor
        local room = roomOf(floor)
        local key = room ~= "" and room or string.format("%d %d", math.floor(floor.x / 15), math.floor(floor.z / 15))
        local ok, clear = quiet(floor, known)
        if ok then
            local gap = gapAt(floor, known)
            search.list[#search.list + 1] = { point = Vector(floor), room = room ~= "" and room or "no room", key = key, clear = clear, gap = gap, hidden = gap >= kHidden, chance = math.random() }
        end
    end
    local function add(point) search.points[#search.points + 1] = Vector(point) end
    for _, class in ipairs({ "PowerPoint", "ResourcePoint", "Location" }) do
        for _, ent in ientitylist(Shared.GetEntitiesWithClassname(class)) do
            local at = ent:GetOrigin()
            add(at)
            for _, away in ipairs(kRings) do
                for i = 0, kRing - 1 do
                    local a = (i + (away == kRings[1] and 0 or 0.5)) * 2 * math.pi / kRing
                    add(Vector(at.x + math.cos(a) * away, at.y, at.z + math.sin(a) * away))
                end
            end
        end
    end
    function search.along(from, line, route)
        search.from, search.line = from, line
        local since = 0
        for i = 2, #route do
            since = since + (route[i] - route[i - 1]):GetLength()
            if since >= 8 then since = 0 add(route[i]) end
        end
    end
    return search
end
-- First what each place is like, then the ways on foot: the hidden ones first, in no order.
local function continueSearch(search)
    if not search.line then
        for _ = 1, 2 do
            local way = search.ways[search.w]
            if not way then return true end
            search.w = search.w + 1
            local line, route = walk(way.from, way.to)
            if line then search.along(way.from, line, route) return end
        end
        return
    end
    if search.p <= #search.points then
        for i = search.p, math.min(#search.points, search.p + kStep - 1) do search.add(search.points[i]) end
        search.p = search.p + kStep
        if search.p > #search.points then
            table.sort(search.list, function(a, b)
                if a.hidden ~= b.hidden then return a.hidden end
                return a.chance < b.chance
            end)
        end
        return
    end
    for _ = 1, 4 do
        local c = search.list[search.i]
        if not c or not c.hidden and search.found > 0 or search.found >= kEnough then return true end
        search.i = search.i + 1
        c.walk = walk(search.from, c.point)
        if c.hidden and not state.used[c.key] and c.walk and c.walk < search.line - 10 then search.found = search.found + 1 end
    end
end
local function choose(search)
    local function pick(fresh, hidden)
        local best, most
        for _, c in ipairs(search.list) do
            -- Behind the front: on foot nearer to their base than the front is.
            if c.walk and c.walk < search.line - 10 and not (fresh and state.used[c.key]) and not (hidden and not c.hidden) then
                local score = c.clear - math.abs(c.walk - search.line / 2) * 0.3 + math.random() * 10 + math.min(c.gap, 30) * (hidden and 1 or 4)
                if not most or score > most then best, most = c, score end
            end
        end
        return best
    end
    local best = pick(true, true) or pick(true)
    if best then return best end
    state.used = {}         -- every room has had its turn
    return pick(false, true) or pick(false)
end

local function nodeReady(team, id)
    local tree = team:GetTechTree()
    local node = tree and tree:GetTechNode(id)
    return node ~= nil and node:GetAvailable()
end
local function contaminate(commander, brain, team, point, now)
    local id = kTechId.Contamination
    local cost = LookupTechData(id, kTechDataCostKey, 0) or 0
    if not nodeReady(team, id) or commander:GetIsTechOnCooldown(id) or team:GetTeamResources() < cost then return false end
    -- Of a few places the one that is furthest from what it would show at.
    local spot, most = point, nil
    local known = GetRandomBuildPosition and buildings() or {}
    for _ = 1, GetRandomBuildPosition and 4 or 0 do
        local at = GetRandomBuildPosition(kTechId.Crag, point + Vector(0, 1, 0), 3)
        local gap = at and gapAt(at, known)
        if gap and (not most or gap > most) then spot, most = at, gap end
    end
    if SiegeShieldCovers and SiegeShieldCovers(spot) then return false end
    local ok, made = pcall(brain.ExecuteTechId, brain, commander, id, spot, commander)
    if ok and made then return true end
    return false
end

local function give(now, why)
    local try = state.try
    state.try, state.search = nil, nil
    state.failed = (state.failed or 0) + 1
    state.nextTry = now + (state.failed % 3 == 0 and kPause or kAgain)
    Note(string.format("gives up the tunnel behind the marines in %s: %s", try.room, why))
end

-- Who goes through. The markers are as in Siege.lua: each group sees its own.
local deciding, wrapped
local function flankers() return state.open and state.open.bots end
local function closeOpen()
    local marker = state.open and state.open.marker and Shared.GetEntity(state.open.marker)
    if marker and marker:isa("Pheromone") then DestroyEntity(marker) end
    state.open = nil
end
local function restrict(marker, mine)
    if not marker or not marker.GetType then return end
    if not wrapped and PlayerBot and PlayerBot.GenerateMove then
        wrapped = true
        local native = PlayerBot.GenerateMove
        function PlayerBot:GenerateMove(...)
            if not flankers() then return native(self, ...) end
            local before = deciding
            deciding = self
            local ok, result = pcall(native, self, ...)
            deciding = before
            if not ok then error(result, 0) end
            return result
        end
    end
    local original = marker.GetType
    function marker:GetType()
        local group = deciding and flankers()
        if group then
            if (group[deciding] == true) ~= mine then return kTechId.None end
            if mine then return kTechId.ThreatMarker end
        end
        return original(self)
    end
end
-- Attack.lua: its marker at the marines' front is not for those who go through the tunnel.
function A.flankOthers(marker) if marker then restrict(marker, false) end end

local function chooseBots()
    local able, old = {}, state.open.bots or {}
    for _, bot in ipairs(rawget(_G, "gServerBots") or {}) do
        local p = not bot:isa("CommanderBot") and bot.GetPlayer and bot:GetPlayer()
        if p and p:GetTeamNumber() == kTeam2Index and p:GetIsAlive() and not A.practice(p) and not p:isa("Gorge") and not p:isa("Embryo")
            and not p:isa("Commander") and not p:isa("AlienSpectator") then able[#able + 1] = { bot = bot, player = p } end
    end
    local home = state.open.home
    table.sort(able, function(a, b)
        if (old[a.bot] == true) ~= (old[b.bot] == true) then return old[a.bot] == true end
        return (a.player:GetOrigin() - home):GetLength() < (b.player:GetOrigin() - home):GetLength()
    end)
    local group, count = {}, 0
    for i = 1, #able > 1 and math.max(1, math.floor(#able / 2)) or 0 do group[able[i].bot], count = true, count + 1 end
    state.open.bots = group
    return count
end
-- What stands by the exit: a Crag heals who comes out, a Shade hides them. Crag first.
local function support(now, commander, brain, team, exit)
    local open, origin = state.open, exit:GetOrigin()
    local infested = exit.GetIsInfested and exit:GetIsInfested()
    if not infested and open.held < kMostHold and now - open.infestedAt >= kHold and contaminate(commander, brain, team, origin, now) then
        open.infestedAt, open.held = now, open.held + 1
    end
    if kSiegeConfig.botAlienFlankSupport == false or not A.AlienBuyAt or now < (open.buyAt or 0) then return end
    open.buyAt = now + 2
    -- On an infestation that lasts: the exit's own, or one that is renewed.
    if not GetIsPointOnInfestation(origin) or not infested and open.held >= kMostHold then return end
    -- Not under the eyes of more marines than there are aliens.
    local marines, aliens = 0, 0
    for _, p in ipairs(GetEntitiesForTeamWithinRange("Player", kTeam1Index, origin, 15)) do
        if p:GetIsAlive() and not p:isa("Commander") and not A.practice(p)
            and (kSiegeConfig.botAlienAttackSightedOnly == false or p.GetIsSighted and p:GetIsSighted()) then marines = marines + 1 end
    end
    for _, p in ipairs(GetEntitiesForTeamWithinRange("Player", kTeam2Index, origin, 15)) do
        if p:GetIsAlive() and not p:isa("Commander") and not A.practice(p) then aliens = aliens + 1 end
    end
    if marines > aliens then return end
    local target = { point = origin, room = open.room, what = "by the tunnel behind the marines in ", key = "Flank", radii = { 4, 6 } }
    for _, class in ipairs({ "Crag", "Shade" }) do
        local stands = false
        for _, ent in ipairs(GetEntitiesForTeamWithinRange(class, kTeam2Index, origin, kBeside)) do stands = stands or ent:GetIsAlive() end
        if not stands and (open[class] or 0) < kMostEach
            and A.AlienBuyAt(commander, team, target, kTechId[class], class, "a " .. class, now) then
            open[class] = (open[class] or 0) + 1
            return
        end
    end
end

local function useTunnel(now, known, commander, brain, team)
    local open = state.open
    local exit = Shared.GetEntity(open.id)
    if not exit or not exit:isa("TunnelEntrance") or not exit:GetIsAlive() then
        Note("lost its tunnel behind the marines in " .. open.room)
        closeOpen()
        state.stall, state.nextTry = nil, now + kAgain
        return
    end
    support(now, commander, brain, team, exit)
    if open.marker and now - open.markedAt < kRenew then
        local marker = Shared.GetEntity(open.marker)
        if marker and marker:isa("Pheromone") and marker.visitedBy then marker.visitedBy = {} end      -- they do not leave it
        return
    end
    local count = chooseBots()
    if count == 0 then open.bots = nil return end
    local origin, goal, distance = exit:GetOrigin(), nil, nil
    for _, ent in ipairs(known) do
        local d = (ent:GetOrigin() - origin):GetLength()
        if not goal or d < distance then goal, distance = ent, d end
    end
    goal = goal or standing("CommandStation", kTeam1Index)[1]
    if not goal then open.bots = nil return end
    local marker = A.mark(kTechId.ExpandingMarker, floorBeside(goal:GetOrigin()) or goal:GetOrigin())
    if not marker then return end
    restrict(marker, true)
    local old = open.marker and Shared.GetEntity(open.marker)
    if old and old ~= marker and old:isa("Pheromone") then DestroyEntity(old) end
    open.marker, open.markedAt = marker:GetId(), now
    if open.goal ~= goal:GetId() then
        open.goal = goal:GetId()
        Note(string.format("sends %d through the tunnel in %s at the %s, the others go on at the front", count, open.room, goal:GetClassName()))
    end
end

local function step(now, commander, brain, team, hives, known)
    local try = state.try
    if now >= try.checkAt then
        try.checkAt = now + 2
        if not try.exit and not quiet(try.point, known) then return give(now, "marines are there") end
        if try.hidden and not try.infestedAt and gapAt(try.point, known) < kHidden then return give(now, "marines have built beside it") end
    end
    local target = { point = try.point, room = try.room, what = "behind the marines in ", key = "FlankTunnel" }

    if try.exit then
        local exit = Shared.GetEntity(try.exit)
        if not exit or not exit:isa("TunnelEntrance") or not exit:GetIsAlive() then return give(now, "the exit was destroyed") end
        if exit:GetIsBuilt() and exit:GetIsConnected() then
            local other = exit:GetOtherEntrance()
            state.open = { id = try.exit, room = try.room, home = other and other:GetOrigin() or hives[1]:GetOrigin(),
                infestedAt = try.infestedAt, held = 0 }
            state.try, state.failed = nil, 0
            Note("has its tunnel behind the marines in " .. try.room)
            return
        end
        if now - try.putAt > 120 then return give(now, "the exit does not grow") end
        if now - try.infestedAt >= kInfest and try.count < kMostGrow and contaminate(commander, brain, team, exit:GetOrigin(), now) then
            try.infestedAt, try.count = now, try.count + 1
        end
        return
    end

    if not try.infestedAt then
        -- First the end by the hive, so that the exit can follow at once.
        target.prepare = true
        if A.AlienTunnelTo(commander, brain, team, hives, now, target) ~= "ready" then
            if now - try.since > kPrepare then give(now, "no tunnel to spare") end
            return
        end
        local cost = (LookupTechData(kTechId.Contamination, kTechDataCostKey, 0) or 0) * 2 + (LookupTechData(kTechId.BuildTunnelExitOne, kTechDataCostKey, 0) or 0)
        if team:GetTeamResources() < cost + (A.AlienReserve and A.AlienReserve() or 0) then
            if now - try.since > kPrepare then give(now, "not enough resources") end
            return
        end
        if contaminate(commander, brain, team, try.point, now) then
            try.infestedAt, try.count = now, 1
            Note(string.format("contaminates %s behind the marines (%.1f %.1f %.1f), a tunnel exit follows", try.room, try.point.x, try.point.y, try.point.z))
        elseif now - try.since > kPrepare then give(now, "no place for the contamination") end
        return
    end

    -- Then the exit, as soon as the infestation is there.
    if GetIsPointOnInfestation(try.point) then
        local before = {}
        for _, ent in ipairs(GetEntitiesForTeam("TunnelEntrance", kTeam2Index)) do before[ent:GetId()] = true end
        if A.AlienTunnelTo(commander, brain, team, hives, now, target) then
            for _, ent in ipairs(GetEntitiesForTeam("TunnelEntrance", kTeam2Index)) do
                if not before[ent:GetId()] and (ent:GetOrigin() - try.point):GetLength() < 20 then try.exit, try.putAt = ent:GetId(), now end
            end
            if try.exit then return end
        end
    end
    if now - try.infestedAt >= kInfest then
        if try.count >= kMostSpread then return give(now, "no place for the exit") end
        if contaminate(commander, brain, team, try.point, now) then try.infestedAt, try.count = now, try.count + 1
        elseif now - try.infestedAt > 40 then give(now, "no place for the contamination") end
    end
end

local function Update(now)
    local rules = GetGamerules()
    local round = rules:GetGameStartTime()
    if state.round ~= round then state = { round = round, used = {}, nextTry = 0 } end
    if kSiegeConfig.botAlienFlank == false then closeOpen() state.try, state.search, state.stall = nil, nil, nil return end
    local open, siege, sudden = SiegeXBotPhase(rules)
    if not open or siege or sudden then closeOpen() state.try, state.search = nil, nil return end
    local commander, brain = A.commander()
    local team = rules:GetTeam2()
    local hives = standing("Hive", kTeam2Index)
    if not commander or not brain or #hives == 0 then return end
    if state.search and now >= (state.lookAt or 0) then
        state.lookAt = now + 0.2
        if not continueSearch(state.search) then return end
        if not state.search.line then
            state.search, state.nextTry = nil, now + 60
            if not state.toldWay then state.toldWay = true Note("gets nowhere at the front, but finds no way on foot from the marines' base to it: no tunnel behind them yet") end
            return
        end
        local found = choose(state.search)
        state.search = nil
        if found then
            state.used[found.key] = true
            state.try = { point = found.point, room = found.room, since = now, checkAt = now, hidden = found.hidden }
            Note(string.format("gets nowhere at the front: tries a tunnel behind the marines in %s, %s", found.room, found.gap >= 40 and "no power node, resource node or building near"
                or string.format("%.0f m from the nearest power node, resource node or building%s", found.gap, found.hidden and "" or " (no better place)")))
        else
            state.nextTry = now + 60
            if not state.toldNone then state.toldNone = true Note("finds no quiet room behind the marines for a tunnel") end
        end
        return
    end
    local known = buildings()
    local stuck, at = stalled(now, known, hives)
    if state.open then return useTunnel(now, known, commander, brain, team) end
    if state.try then return step(now, commander, brain, team, hives, known) end
    if not stuck or now < state.nextTry then return end
    if not nodeReady(team, kTechId.Contamination) then
        if not state.toldTech then state.toldTech = true Note("gets nowhere at the front, but cannot contaminate yet: no tunnel behind the marines") end
        state.nextTry = now + 5
        return
    end
    -- The front has its own tunnel first.
    local own = A.frontPoint and A.frontPoint()
    if own and kSiegeConfig.botAlienFrontTunnel ~= false and now - state.stall.since < (tonumber(kSiegeConfig.botAlienFlankAfter) or 120) + 60 then
        local has = false
        for _, ent in ipairs(GetEntitiesForTeamWithinRange("TunnelEntrance", kTeam2Index, own, 14)) do has = has or ent:GetIsAlive() end
        if not has then
            if not state.toldOwn then state.toldOwn = true Note("gets nowhere at the front, but its own front has no tunnel yet: that one first, for a minute") end
            return
        end
    end
    state.search = startSearch(at, known, hives)
    if not state.search then
        state.nextTry = now + 60
        if not state.toldFloor then state.toldFloor = true Note("gets nowhere at the front, but the marines have no Command Station or no floor beside it: no tunnel behind them yet") end
    end
end

local nextUpdate = 0
A.onUpdate(function()
    local now = Shared.GetTime()
    if now < nextUpdate and nextUpdate - now < 60 then return end
    nextUpdate = now + (state.search and 0.2 or kEvery)
    local ok, problem = pcall(Update, now)
    if not ok then
        Shared.Message("[SiegeX bots] tunnel behind the marines, tried again: " .. tostring(problem))
        state = {}
        nextUpdate = now + 15
    end
end)
