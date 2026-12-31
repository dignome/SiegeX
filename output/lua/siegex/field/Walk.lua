-- How marine and Exo bots walk. This takes the place of the game's own steering for them.
--
-- The game's walker (BotMotion) has three habits that throw marines off stairs and raised floors:
--   * more above or below the goal than beside it counts as "stuck": a random direction and a jump;
--   * the direction is worked out 6 times a second, over a metre of blind sprint each time;
--   * a new short path query each time, whose ends can land on the floor of another storey.
-- Here one route is kept and followed: it starts and stays on the bot's own floor, and the bot aims a
-- step ahead along it on every move. No random walks: Sidestep.lua frees a held up bot and keeps it off ledges.
local F = SiegeXFieldBots
if not Server or not BotMotion or not BotMotion.GetOptimalMoveDirection or not BotMotion.OnGenerateMove then return end

local kLift = 1             -- path points lie about this far over the floor
local kLevel = 1.7          -- a path point this near the bot's height is on its floor
local kStorey = 2.5
local kOff = 2              -- metres beside the route that call for a new one
local kEvery = 2.5          -- seconds a route is used (structures come and go)
local kSoonest = 0.4        -- seconds between two routes
local kGiveUp = 60          -- seconds without leaving a 3 m circle: respawn, as in the game's own walker
local kNoteEvery = 20

local function query(from, to, flying)
    if flying then return GeneratePath(from, to, false, 0.5, 2, true) end
    local points = PointArray()
    return Pathing.GetPathPoints(from, to, points) and points or nil
end

local function startsOff(points, from)
    local first = points[1]
    local rise = math.abs(first.y - kLift - from.y)
    return rise > kLevel and (first - from):GetLengthXZ() < rise * 1.5
end

-- Where along the route it drops or climbs a storey at once, if it does.
local function breakAt(points)
    local j = 1
    for i = 2, #points do
        local rise = math.abs(points[i].y - points[i - 1].y)
        if rise > kStorey and (points[i] - points[i - 1]):GetLengthXZ() < rise * 1.5 then return i end
        -- The same leap in small steps.
        while j < i - 1 and (points[i] - points[j]):GetLengthXZ() > 1 do j = j + 1 end
        if math.abs(points[i].y - points[j].y) > 2 and (points[i] - points[j]):GetLengthXZ() <= 1 then return i end
    end
end

-- Floor near a point on the point's own level, nearest first.
local kRings = { 0.8, 1.6, 2.6 }
local kWide = { 0.8, 1.6, 2.6, 3.8 }
local kAround = { 1.6, 3, 4.6 }
local kSteps = { 0, 4, 2, 6, 1, 5, 3, 7 }     -- opposite sides first: one may be cut off
local function floors(point, rings, fn)
    for _, radius in ipairs(rings) do
        for _, step in ipairs(kSteps) do
            local angle = step * math.pi / 4
            local at = point + Vector(math.cos(angle) * radius, 0, math.sin(angle) * radius)
            local floor = Pathing.GetClosestPoint(at)
            if floor and (floor - at):GetLength() > 0.001 and math.abs(floor.y - point.y) < kLevel and (floor - at):GetLengthXZ() < 1 then
                local result = fn(floor)
                if result ~= nil then return result end
            end
        end
    end
end

-- A route that starts on the floor the walker stands on. When there is none from there, the game answers with
-- one from another floor close by: the third result says so, and that route is not to be walked.
function F.route(who, from, to, flying)
    local points = query(from, to, flying)
    if not points or #points == 0 then return end
    if startsOff(points, from) then
        local tries = 3
        local other = floors(from, flying and kWide or kRings, function(floor)
            tries = tries - 1
            if tries < 0 or not F.probe(who, 1) then return false end
            local p = query(floor, to, flying)
            if p and #p > 0 and not startsOff(p, floor) then return p end
        end)
        if other then return other, true end
        return points, nil, true
    end
    return points
end

-- Does a route really get to the goal?
local function reaches(points, to)
    if not points or #points == 0 or breakAt(points) then return false end
    local last = points[#points]
    if (last - to):GetLengthXZ() > 2.5 or math.abs(last.y - kLift - to.y) > kStorey then return false end
    -- An answer to an impossible question can end with a leap to the goal itself.
    if #points > 1 and (last - points[#points - 1]):GetLengthXZ() > 2.5 then
        local middle = (last + points[#points - 1]) * 0.5
        local floor = Pathing.GetClosestPoint(middle)
        if floor and (floor - middle):GetLengthXZ() > 0.6 then return false end
    end
    return true
end

-- The nearest place on the goal's own floor that a route really leads to. Used for MACs; the goals of
-- marines are seen to in MoveTargetLevel.lua.
function F.reach(who, from, to, flying)
    -- On foot one question for each place: the start has been seen to already. With a new start looked for each
    -- time, one search asked more than a team may ask at once, was put off for ever, and nobody ever got as far
    -- as the ladder.
    local tries, deferred = flying and 4 or 8, false
    local found = floors(to, kAround, function(floor)
        tries = tries - 1
        if tries < 0 then return false end
        if not F.probe(who, 1) then deferred = true return false end
        local p, off
        local _
        if flying then p, _, off = F.route(who, from, floor, flying)
        else p = query(from, floor) off = p and #p > 0 and startsOff(p, from) end
        if not off and reaches(p, floor) then return p end
    end)
    return found or nil, deferred
end
F.routeBreak, F.routeReaches = breakAt, reaches

-- Can one walk from here to that building at all? True, false, or nil while there are no path queries left to
-- find out. An answer is shared by all who stand about there and kept a few seconds.
local answers, purged = {}, 0
function F.canReach(who, from, to, tries)
    local now = Shared.GetTime()
    if now - purged > 30 or now < purged then answers, purged = {}, now end
    local key = string.format("%d/%d/%d:%d/%d/%d", math.floor(from.x / 4), math.floor(from.y / 2), math.floor(from.z / 4),
        math.floor(to.x), math.floor(to.y), math.floor(to.z))
    local last = answers[key]
    if last and now >= last.at and now - last.at < 5 then return last.open end
    tries = tries or 8
    local unknown = false
    local open = floors(to, kAround, function(floor)
        tries = tries - 1
        if tries < 0 then return false end
        if not F.probe(who, 1) then unknown = true return false end
        local p = query(from, floor)
        if reaches(p, floor) and not startsOff(p, from) then return true end
    end)
    if open then answers[key] = { at = now, open = true } return true end
    if unknown then return nil end
    answers[key] = { at = now, open = false }
    return false
end

if kSiegeConfig.botWalk == false then return end

-- Ladders. The pathing floor does not know them, so a floor joined by a ladder alone, or whose other way
-- is built shut, was out of reach. A marine takes one only when no walk leads to his goal.
local kLadderRange = 60
local kClimbTime = 9        -- seconds for a climb before the ladder is given up ...
local kLadderBan = 90       -- ... for this long
local links

-- The two floors each ladder joins, and where to climb it. A ladder's box stands on its origin
-- (TriggerMixin) and a marine is on it while he touches the box. The floor above can hang over the one below
-- right behind the ladder, so he climbs on the outer side, just touching the box, clear of its edge.
local kBox = 0.2395         -- TriggerMixin's: half size for each unit of scale
local function ladders()
    if links then return links end
    links = {}
    for _, ladder in ientitylist(Shared.GetEntitiesWithClassname("Ladder")) do
        local origin, scale = ladder:GetOrigin(), ladder.scale
        local top = origin.y + scale.y * kBox * 2
        local found = {}
        for y = origin.y - 1, top + 0.5, 0.5 do
            for _, radius in ipairs({ 0.3, 0.8, 1.3, 1.9 }) do
                for step = 0, 7 do
                    local angle = step * math.pi / 4
                    local at = Vector(origin.x + math.cos(angle) * radius, y, origin.z + math.sin(angle) * radius)
                    local floor = Pathing.GetClosestPoint(at)
                    if floor and (floor - at):GetLength() > 0.001 and (floor - at):GetLengthXZ() < 0.5 and math.abs(floor.y - at.y) < 0.6 then
                        found[#found + 1] = Vector(floor)
                    end
                end
            end
        end
        local function nearest(point, low, high)
            local best, distance
            for _, floor in ipairs(found) do
                local d = (floor - point):GetLengthXZ()
                if floor.y > low and floor.y < high and (not best or d < distance) then best, distance = floor, d end
            end
            return best
        end
        local highest = -math.huge
        for _, floor in ipairs(found) do if floor.y < top + 0.3 then highest = math.max(highest, floor.y) end end
        local head = nearest(origin, highest - 0.5, highest + 0.1)
        if head and head.y - origin.y > 1.5 then
            -- The thin side of the box is the one climbed.
            local coords = ladder:GetAngles():GetCoords()
            local thin = scale.x <= scale.z and coords.xAxis or coords.zAxis
            local out = Vector(thin.x, 0, thin.z):GetUnit()
            if out:DotProduct(head - origin) > 0 then out = out * -1 end
            local hold = origin + out * (math.min(scale.x, scale.z) * kBox + 0.08)
            local foot = nearest(hold, origin.y - 1.3, math.min(origin.y + 1.3, head.y - 1.5))
            if foot then links[#links + 1] = { foot = foot, head = head, origin = Vector(origin), hold = hold } end
        end
    end
    return links
end

local function length(points)
    local sum = 0
    for i = 2, #points do sum = sum + (points[i] - points[i - 1]):GetLength() end
    return sum
end

-- A ledge to drop from. Structures can shut a marine in on a raised floor with the floor below open to him:
-- he walks to an edge with nothing in the way and steps off. Marines take no harm from a fall.
local kDropLevels = { 2.5, 4.5, 6.5 }
local banned = {}
local function byDrop(player, from, to, now)
    local lower, seen = {}, {}
    -- An Exo is wider and taller. It is let down the same way: its boosters do not lift it back, but it has no other way.
    local exo = player:isa("Exo")
    local wide, tall, middle = exo and 0.6 or 0.35, exo and 1.2 or 0.6, exo and 1.3 or 1
    for _, radius in ipairs({ 2, 4, 6, 8, 10, 13 }) do
        for step = 0, 15 do
            local angle = step * math.pi / 8
            for _, down in ipairs(kDropLevels) do
                local at = Vector(from.x + math.cos(angle) * radius, from.y - down, from.z + math.sin(angle) * radius)
                local floor = Pathing.GetClosestPoint(at)
                if floor and (floor - at):GetLength() > 0.001 and (floor - at):GetLengthXZ() < 0.8 and math.abs(floor.y - at.y) < 1.2
                    and from.y - floor.y > 1.5 then
                    local key = string.format("%d/%d/%d", math.floor(floor.x / 1.5), math.floor(floor.y), math.floor(floor.z / 1.5))
                    if not seen[key] and now >= (banned[key] or 0) then
                        seen[key] = true
                        lower[#lower + 1] = { floor = Vector(floor), key = key }
                    end
                end
            end
        end
    end
    local tries, tops = 4, 8
    local good                      -- the first lower place the goal can be reached from
    for _, low in ipairs(lower) do
        local L = low.floor
        for _, out in ipairs({ 1.2, 2, 2.8 }) do
            for step = 0, 7 do
                local angle = step * math.pi / 4
                local at = Vector(L.x + math.cos(angle) * out, from.y + 0.3, L.z + math.sin(angle) * out)
                local T = Pathing.GetClosestPoint(at)
                if T and (T - at):GetLength() > 0.001 and (T - at):GetLengthXZ() < 0.4 and math.abs(T.y - from.y) < 1.7 then
                    local over = Vector(L.x, T.y + middle, L.z)
                    local filter = EntityFilterOneAndIsa(player, "Player")
                    if Shared.TraceCapsule(T + Vector(0, middle, 0), over, wide, tall, CollisionRep.Move, PhysicsMask.Movement, filter).fraction >= 1
                        and Shared.TraceCapsule(over, L + Vector(0, middle + 0.1, 0), wide, tall, CollisionRep.Move, PhysicsMask.Movement, filter).fraction >= 1 then
                        if not good or (good - L):GetLength() > 6 then
                            if tries == 0 then return end
                            tries = tries - 1
                            local onward = query(L, to)
                            if not reaches(onward, to) or startsOff(onward, L) then break end
                            good = L
                        end
                        tops = tops - 1
                        local first = query(from, T)
                        if first and #first == 0 and (T - from):GetLengthXZ() < 1.5 then first[1] = T + Vector(0, kLift, 0) end
                        if reaches(first, T) and not startsOff(first, from) then
                            return { points = first, a = Vector(T), b = L, up = false, drop = low.key, link = { origin = Vector(T), hold = L, head = Vector(T) } }
                        end
                        if tops == 0 then return end
                    end
                end
            end
        end
    end
end

-- Past a building where the pathing floor is cut. A building's hole is wider than the building, and the floor ends
-- short of a ledge: an Extractor on a narrow strip shuts it for the paths, with a metre and a half left to walk on
-- (sg_supersiege9001: the only way off the Command Station's platform). The places on both sides of the cut and
-- the steps between them round the building, each tried with a marine's own width and floor under it.
local kArc = 24

-- Right up to the point, with floor all the way: "reaches" lets a route end some metres short.
local function walks(points, from, to)
    if not points or #points == 0 or breakAt(points) or startsOff(points, from) then return false end
    local last = points[#points]
    if (last - to):GetLengthXZ() > 0.8 or math.abs(last.y - kLift - to.y) > kLevel then return false end
    local a = from + Vector(0, kLift, 0)
    for i = 1, #points + 1 do
        local b = points[i] or to + Vector(0, kLift, 0)
        local far = (b - a):GetLengthXZ()
        for k = 1, math.floor(far / 0.6) do
            local at = a + (b - a) * (k * 0.6 / far) - Vector(0, kLift - 0.3, 0)
            local floor = Pathing.GetClosestPoint(at)
            if not floor or (floor - at):GetLengthXZ() > 0.4 then return false end
        end
        a = b
    end
    return true
end
local passes = {}           -- building -> { at, links }
local function findPasses(ent, hole)
    local o, found = ent:GetOrigin(), {}
    local spots, any = {}, false
    for i = 0, kArc - 1 do
        local angle = i * math.pi * 2 / kArc
        for _, out in ipairs({ 0.6, 0.95, 1.3 }) do
            local at = Vector(o.x + math.cos(angle) * (hole + out), o.y + 0.3, o.z + math.sin(angle) * (hole + out))
            local floor = Pathing.GetClosestPoint(at)
            if floor and (floor - at):GetLength() > 0.001 and (floor - at):GetLengthXZ() < 0.3 and math.abs(floor.y - o.y) < 0.9 then
                spots[i], any = Vector(floor), true
                break
            end
        end
    end
    if not any then return found end
    local filter = EntityFilterOneAndIsa(nil, "Player")
    local function fits(a, b, exo)
        return Shared.TraceCapsule(a + Vector(0, exo and 1.3 or 1, 0), b + Vector(0, exo and 1.3 or 1, 0), exo and 0.6 or 0.35, exo and 1.2 or 0.6, CollisionRep.Move, PhysicsMask.Movement, filter).fraction >= 1
    end
    for i = 0, kArc - 1 do
        if spots[i] and not spots[(i + 1) % kArc] then
            local n = 1
            while n < kArc and not spots[(i + n) % kArc] do n = n + 1 end
            local a, b = spots[i], spots[(i + n) % kArc]
            local direct = n < kArc and n <= kArc * 0.8 and query(a, b)
            if direct and not (length(direct) < 12 and walks(direct, a, b)) then
                for _, off in ipairs({ 0.3, 0.1, 0.5, -0.1, -0.3 }) do
                    local points, last, good = {}, a, true
                    for k = 0, n do
                        local angle = (i + k) * math.pi * 2 / kArc
                        local p = Vector(o.x + math.cos(angle) * (hole + off), o.y, o.z + math.sin(angle) * (hole + off))
                        local under = Shared.TraceRay(p + Vector(0, 1, 0), p - Vector(0, 0.7, 0), CollisionRep.Move, PhysicsMask.Movement, EntityFilterAll())
                        if under.fraction >= 1 or under.fraction <= 0 then good = false break end
                        p.y = under.endPoint.y
                        if not fits(last, p) then good = false break end
                        points[#points + 1], last = p, p
                    end
                    if good and fits(last, b) then
                        points[#points + 1] = b
                        local wide, from = true, a
                        for _, p in ipairs(points) do wide = wide and fits(from, p, true) from = p end
                        found[#found + 1] = { a = a, b = b, points = points, wide = wide, origin = a, id = ent:GetId() }
                        break
                    end
                end
            end
        end
    end
    return found
end

-- All of them near a place, and whether some buildings were left for the next call.
function F.passes(near, range, most)
    local now, all, left, late = Shared.GetTime(), {}, most or 4, false
    for _, ent in ipairs(GetEntitiesWithMixinForTeam("Construct", kTeam1Index)) do
        local hole = ent.GetTechId and not ent:isa("MAC") and not ent:isa("ARC") and LookupTechData(ent:GetTechId(), kTechDataObstacleRadius, nil)
        if hole and ent:GetIsAlive() and (ent:GetOrigin() - near):GetLength() < range then
            local id = ent:GetId()
            local kept = passes[id]
            if not kept or now < kept.at or now - kept.at > 20 then
                if left > 0 then
                    left = left - 1
                    local old = kept and kept.links
                    kept = { at = now, links = findPasses(ent, hole) }
                    -- A pass that was given up stays given up.
                    for _, link in ipairs(kept.links) do
                        for _, was in ipairs(old or {}) do
                            if (was.a - link.a):GetLength() < 1 then link.banned = was.banned end
                        end
                    end
                    passes[id] = kept
                else late = true end
            end
            for _, link in ipairs(kept and kept.links or {}) do all[#all + 1] = link end
        end
    end
    return all, late
end
F.ladders = ladders

-- Gives the way, or nil and whether to ask again in a moment.
local nextSearch = 0
local function byLadder(motion, player, from, to, now)
    local exo = player:isa("Exo")
    if not exo and not player:isa("Marine") then return end
    local last = motion.sxLadderWay
    if last and now >= last.at and now - last.at < (last.way and 15 or 5) and (last.goal - to):GetLength() < 2 then
        if not last.way or now < (last.way.link.banned or 0) then return end
        local first = query(from, last.way.a)
        if last.way.pass and walks(first, from, last.way.a) or not last.way.pass and reaches(first, last.way.a) then
            last.way.points = first
            return last.way
        end
    end
    -- One bot at a time.
    if now < nextSearch and nextSearch - now < 1 then return nil, true end
    nextSearch = now + 0.15
    local best, shortest
    for _, link in ipairs((exo or player:isa("JetpackMarine")) and {} or ladders()) do
        if now >= (link.banned or 0) and (link.origin - from):GetLength() < kLadderRange then
            for up = 0, 1 do
                local a, b = up == 1 and link.foot or link.head, up == 1 and link.head or link.foot
                local first = query(from, a)
                local second = reaches(first, a) and not startsOff(first, from) and query(b, to)
                if second and reaches(second, to) then
                    local far = length(first) + length(second)
                    if not best or far < shortest then best, shortest = { points = first, a = a, b = b, up = up == 1, link = link }, far end
                end
            end
        end
    end
    local tight, late = F.passes(from, 50)
    for _, link in ipairs(tight) do
        if now >= (link.banned or 0) and (link.wide or not exo) then
            for side = 0, 1 do
                local a, b = side == 0 and link.a or link.b, side == 0 and link.b or link.a
                local first = query(from, a)
                local second = walks(first, from, a) and query(b, to)
                if second and reaches(second, to) and not startsOff(second, b) then
                    local far = length(first) + length(second) + 3
                    if not best or far < shortest then
                        local points = link.points
                        if side == 1 then
                            points = {}
                            for i = #link.points - 1, 1, -1 do points[#points + 1] = link.points[i] end
                            points[#points + 1] = link.a
                        end
                        best, shortest = { points = first, a = a, b = b, pass = points, link = link }, far
                    end
                    break
                end
            end
        end
    end
    -- The nearer of the two. A drop from here beats a long way round by a ladder.
    if (not exo or kSiegeConfig.botExoDrop ~= false) and (not best or shortest > (from - to):GetLength() + 25) then best = byDrop(player, from, to, now) or best end
    if not best and late then return nil, true end
    motion.sxLadderWay = { at = now, goal = Vector(to), way = best }
    return best
end

-- Can this marine get there, by a walk or one of the ways above? True, false, or nil: not known yet.
function F.goes(player, to)
    local from = player:GetOrigin()
    local open = F.canReach(player, from, to)
    if open ~= false or not player:isa("Marine") and not player:isa("Exo") then return open end
    local floor = floors(to, kAround, function(at) return at end)
    if not floor then return false end
    player.sxGoes = player.sxGoes or {}
    -- Crowded in by a building: on from the floor beside him that ways start from.
    local points, mended = F.route(player, from, floor)
    if mended then
        from = points[1] - Vector(0, kLift, 0)
        if reaches(points, floor) then return true end
    end
    local way, later = byLadder(player.sxGoes, player, from, floor, Shared.GetTime())
    if way then return true end
    if later then return nil end
    return false
end

local function climb(motion, player, from, state, now)
    local way = state.ladder
    if not state.climbing then
        if (way.a - from):GetLengthXZ() > 0.7 or math.abs(way.a.y - from.y) > kLevel then return false end
        state.climbing = now
        state.step = 1
        F.note(string.format(way.pass and "marines: %s squeezes past a building at %.1f %.1f %.1f%s; no other way is open" or way.drop and "marines: %s drops off the ledge at %.1f %.1f %.1f%s; no other way is open"
            or "marines: %s takes the ladder at %.1f %.1f %.1f %s; no other way is open", player:GetName(),
            way.link.origin.x, way.link.origin.y, way.link.origin.z, (way.drop or way.pass) and "" or way.up and "up" or "down"))
    end
    if way.pass then
        local point = way.pass[state.step]
        while point and (point - from):GetLengthXZ() < 0.3 do state.step = state.step + 1 point = way.pass[state.step] end
        local lost = point and (math.abs(from.y - point.y) > 1.5 and player:GetIsOnGround() or now - state.climbing > kClimbTime)
        if not point or lost then
            if lost then
                way.link.banned = now + kLadderBan
                F.note("marines: " .. player:GetName() .. " did not get past the building; it is left alone for a while")
            end
            motion.sxWalk, motion.sxLadderWay = nil, nil
            return false
        end
        motion.currMoveDir = Vector(point.x - from.x, 0, point.z - from.z):GetUnit()
        motion.bot.sxClimb = now
        motion.sxClimbJump = false
        motion.sxClimbView = Vector(motion.currMoveDir.x, -0.05, motion.currMoveDir.z):GetUnit()
        return true
    end
    local there = math.abs(from.y - way.b.y) < 0.6 and player:GetIsOnGround()
    local fell = player:GetIsOnGround() and from.y < way.a.y - 1.5
    if there or fell or now - state.climbing > kClimbTime then
        if not there and (way.up or not fell) then
            way.link.banned = now + kLadderBan
            if way.drop then banned[way.drop] = now + kLadderBan end
            F.note("marines: " .. player:GetName() .. (way.drop and " did not get off the ledge" or " did not get up or down the ladder") .. "; it is left alone for a while")
        end
        motion.sxWalk, motion.sxLadderWay = nil, nil
        return false
    end
    -- On a ladder any look upwards climbs at full speed and any look down descends (LadderMoveMixin).
    local hold, inward = way.link.hold, way.link.head - way.link.hold
    local target, jump, look = hold, false, -0.4
    if way.up then
        look = 2
        if from.y > way.b.y - 0.35 then
            target, look = way.b, 0.3               -- high enough: over the edge
        elseif (hold - from):GetLengthXZ() < 0.12 then
            target = from + inward
        end
        -- A ladder that ends short of the floor: a jump from its top.
        if not state.highest or from.y > state.highest + 0.1 then state.highest, state.roseAt = from.y, now end
        if now - state.roseAt > 1 then
            if from.y > way.a.y + 1 then target, look = way.b, 0.3 end
            jump = math.floor(now * 4) % 2 == 0
        end
    elseif way.drop then
        look, jump = -0.1, player:GetIsOnGround() and now - state.climbing > 1 and math.floor(now * 4) % 2 == 0   -- a low rail
    elseif from.y < way.a.y - 0.3 and (hold - from):GetLengthXZ() < 0.12 then
        target = from + inward
    end
    local flat = Vector(target.x - from.x, 0, target.z - from.z)
    if flat:GetLengthXZ() > 0.05 then state.flat = flat:GetUnit() end
    motion.currMoveDir = state.flat or Vector(1, 0, 0)
    motion.bot.sxClimb = now                -- Sidestep.lua and its ledge guard stand back
    motion.sxClimbJump = jump
    motion.sxClimbView = Vector(motion.currMoveDir.x, look, motion.currMoveDir.z):GetUnit()
    return true
end

local function plan(motion, player, from, to, now)
    local old = motion.sxWalk
    if old and now - old.at < kSoonest and now >= old.at then return old.points and old end
    local state = { at = now, goal = Vector(to), id = player:GetId(), index = 1 }
    local points, mended, off = F.route(player, from, to)
    if off or not reaches(points, to) then
        -- Go on from the start that was found to be good.
        if mended then from = points[1] - Vector(0, kLift, 0) end
        -- First any floor by the goal that can be walked to. That is no more than a few queries each 2.5 seconds.
        local near, later = F.reach(player, from, to)
        local way
        if not near and not later then way, later = byLadder(motion, player, from, to, now) end
        -- Not known yet: stand for a moment rather than set off below or beside the goal.
        if later and not way and (motion.sxWaits or 0) >= 3 then way = byLadder(motion, player, from, to, now) end
        motion.sxWaits = later and not way and (motion.sxWaits or 0) + 1 or 0
        state.wait = later and not way and motion.sxWaits <= 6 or nil
        if near then points = near
        elseif way then points, state.ladder = way.points, way end
    end
    -- An Exo does not fit through a low passage the mapper marked (CrouchSpots.lua).
    if points and not state.ladder and F.aroundSpots and F.tooBig(player) then
        local how
        points, how = F.aroundSpots(player, from, to, points, motion)
        state.wait = state.wait or how == "later" or nil
        state.stops = how == "blocked" or nil
    end
    state.points = points
    motion.sxWalk = state
    motion.forcePathRegen = nil
    motion.currPathPoints, motion.currPathPointsIt = points, 1      -- read by the brain and DoorTarget.lua
    if mended and now - (motion.sxWalkNote or -100) > kNoteEvery then
        motion.sxWalkNote = now
        F.note(string.format("marines: the way of %s at %.1f %.1f %.1f began on another floor; started on its own instead",
            player:GetName(), from.x, from.y, from.z))
    end
    return points and state
end

-- The route point the bot is at: near the last one, on the bot's floor.
local function locate(state, from, level)
    local points = state.points
    local best, bestDistance
    for i = math.max(1, state.index - 4), math.min(#points, state.index + 12) do
        if math.abs(points[i].y - kLift - from.y) < level then
            local d = (points[i] - from):GetLengthXZ()
            if not bestDistance or d < bestDistance then best, bestDistance = i, d end
        end
    end
    return best, bestDistance
end

-- Is the straight line to a route point close to the route all the way?
local function straight(points, from, first, last)
    local line = points[last] - from
    local length = line:GetLengthXZ()
    if length < 0.05 then return true end
    for i = first, last - 1 do
        local x, z = points[i].x - from.x, points[i].z - from.z
        local along = (x * line.x + z * line.z) / length
        if along > 0 and math.abs(x * line.z - z * line.x) / length > 0.35 then return false end
    end
    return true
end

local function steer(motion, player, from, to)
    local now = Shared.GetTime()
    local state = motion.sxWalk
    if state and (state.id ~= player:GetId() or not state.points) then state = nil end
    -- In the air (a jump, a Jetpack) only the place over the route counts.
    local level = player.GetIsOnGround and not player:GetIsOnGround() and 8 or kLevel
    local index, off
    if state then
        index, off = locate(state, from, level)
        local drift = (state.goal - to):GetLength()
        local sidestep = motion.bot.siegeSidestep
        if state.climbing then
            if climb(motion, player, from, state, now) then return true end
            state = nil
        elseif not index or off > kOff or now - state.at > (state.ladder and 12 or kEvery) or drift > math.max(0.5, (to - from):GetLength() * 0.1)
            or (sidestep and sidestep.lastStepTime and sidestep.lastStepTime > state.at) then
            state = nil
        end
    end
    if not state then
        state = plan(motion, player, from, to, now)
        if not state then return false end
        index = locate(state, from, level) or 1
    end
    if state.ladder and climb(motion, player, from, state, now) then return true end
    if state.wait then
        if now - state.at > 0.3 then state.at = now - kEvery - 0.1 end
        motion.currMoveDir = Vector(0, 0, 0)
        return true
    end
    local points = state.points
    state.index = math.max(index, 1)
    motion.currPathPointsIt = math.min(state.index + 2, #points)

    local velocity = player.GetVelocity and player:GetVelocity():GetLengthXZ() or 0
    local ahead = math.min(math.max(velocity * 0.2, 0.9), 1.5)
    local aim
    for i = state.index, #points do
        local d = (points[i] - from):GetLengthXZ()
        if d >= 0.4 and (i > state.index or #points == 1) then
            if aim and not straight(points, from, state.index, i) then break end
            aim = points[i]
            if d >= ahead then break end
        end
    end
    -- No way but a passage he does not fit through: he stands before it, and is not taken for lost there.
    if state.stops and not aim then
        motion.sxHeld, motion.sxStands = nil, now
        motion.currMoveDir = Vector(0, 0, 0)
        return true
    end
    -- Past the last point: the goal itself, when it is on this floor.
    if state.ladder then aim = aim or state.ladder.a end
    if not aim then aim = math.abs(to.y - from.y) < kStorey and to or points[#points] end
    local direction = Vector(aim.x - from.x, 0, aim.z - from.z)
    if direction:GetLengthXZ() < 0.05 then motion.currMoveDir = Vector(0, 0, 0) return true end
    motion.currMoveDir = direction:GetUnit()
    return true
end

local function mine(motion, player)
    return player and motion.bot and (player:isa("Marine") or player:isa("Exo")) and F.walker(player)
end

local failed = false
local stockDirection = BotMotion.GetOptimalMoveDirection
function BotMotion:GetOptimalMoveDirection(from, to, ...)
    local player = self.bot and self.bot:GetPlayer()
    if failed ~= (SiegeXLifetime and SiegeXLifetime.round or 0) and mine(self, player) then
        local ok, done = pcall(steer, self, player, from, to)
        if ok and done then return end
        if not ok then
            failed = (SiegeXLifetime and SiegeXLifetime.round or 0)
            Shared.Message("[SiegeX] Marine bot walking switched off for this round: " .. tostring(done))
        end
        -- No route at all: the game's own fallbacks, no more often than the game asks for them.
        local now = Shared.GetTime()
        if self.sxStockAt and now - self.sxStockAt < kPlayerBrainTickFrametime and now >= self.sxStockAt then return end
        self.sxStockAt = now
        self.currPathPoints = nil
    end
    return stockDirection(self, from, to, ...)
end

-- One that waits at a shut door which opens soon is not lost: on sg_atcs an Exo was respawned eleven seconds before the
-- front doors opened (2026-12-30).
local kDoorNear, kDoorSoon = 6, 90
local function doorSoon(player)
    local rules = GetGamerules()
    if not rules or not rules.GetSiegeDoorTimes or not rules.GetGameStartTime then return false end
    local front, siege = rules:GetSiegeDoorTimes()
    local since, origin = Shared.GetTime() - rules:GetGameStartTime(), player:GetOrigin()
    for _, door in ientitylist(Shared.GetEntitiesWithClassname("FuncDoor")) do
        if not (door.GetIsOpened and door:GetIsOpened()) and (door:GetOrigin() - origin):GetLength() <= kDoorNear then
            local left = ((tonumber(door.type) or 1) == 0 and front or siege) - since
            if left > -10 and left <= kDoorSoon then return true end
        end
    end
    return false
end
-- A bot that gets nowhere at all for a minute starts over.
local function giveUp(motion, player, target)
    local now, origin = Shared.GetTime(), player:GetOrigin()
    local held = motion.sxHeld
    if not held or held.id ~= player:GetId() or now < held.at or now - held.seen > 2
        or (origin - target):GetLength() <= 1 or (origin - held.origin):GetLength() > 3 then
        motion.sxHeld = { id = player:GetId(), at = now, seen = now, origin = Vector(origin) }
        return
    end
    held.seen = now
    if now - held.at > kGiveUp then
        motion.sxHeld = nil
        if doorSoon(player) then return end
        F.note(string.format("marines: %s could not get away from %.1f %.1f %.1f for a minute; respawned", player:GetName(), origin.x, origin.y, origin.z))
        player:Kill(nil, nil, origin)
    end
end

-- Up onto a ledge the route leads over. The pathing mesh joins floors up to 0.9 m or so apart and mappers lay it over low
-- walls, but a player walks up no more than 0.5 m. The game's own walker hops at random when it gets nowhere; without that
-- a bot stood at the wall (sg_sorrow_siege, Approach, 2026-12-30: two Exos for the rest of the round). A bot that gets
-- nowhere before such a step jumps. An Exo has no jump: it holds the button, and its boosters lift it at up to 1.5 m/s for
-- 1.5 s. Held until it stands on top. botHopLedge = false switches it off.
local kHopSlow, kHopWait = 0.3, 0.35        -- no more than so many metres in so many seconds is getting nowhere
local kHopLow, kHopMarine, kHopExo = 0.4, 1, 1.2    -- metres the step may be high
local kHopAhead = { 0.8, 1.1, 1.5, 2 }
local kHopTime, kHopAgain = 1.7, 2.5        -- seconds a try takes, and from one to the next (an Exo's fuel comes back in that)

local function traceFor(player, from, to)
    return Shared.TraceRay(from, to, CollisionRep.Move, PhysicsMask.AllButPCsAndRagdolls, EntityFilterOneAndIsa(player, "Babbler"))
end

-- The height of the step in that direction, when there is one he can get onto.
local function stepAhead(player, origin, direction, highest)
    for _, ahead in ipairs(kHopAhead) do
        local over = origin + direction * ahead + Vector(0, highest + 0.3, 0)
        local floor = traceFor(player, over, over - Vector(0, highest + 0.3 - kHopLow, 0))
        if floor.fraction < 1 and floor.fraction > 0 then
            if floor.entity then return end                         -- a building or somebody: not a ledge
            local top = floor.endPoint.y
            if top - origin.y > highest then return end
            local tall = player:isa("Exo") and 2.6 or 1.9
            local up = traceFor(player, floor.endPoint + Vector(0, 0.1, 0), floor.endPoint + Vector(0, tall, 0))
            local back = Vector(origin.x, top + 0.4, origin.z)
            if up.fraction < 1 or traceFor(player, back, back + direction * (ahead + 0.3)).fraction < 1 then return end
            return top
        end
    end
end

local function routeRises(state, origin)
    for i = state.index, math.min(#state.points, state.index + 10) do
        local point = state.points[i]
        if (point - origin):GetLengthXZ() > 4 then return false end
        if point.y - kLift - origin.y > kHopLow - 0.1 then return true end
    end
    return false
end

-- Gives the direction while he is on his way up.
local function hop(motion, player, move)
    if kSiegeConfig.botHopLedge == false or player:isa("JetpackMarine") then return end
    local now, origin, state = Shared.GetTime(), player:GetOrigin(), motion.sxHop
    if not state or state.id ~= player:GetId() or now < state.seen or now - state.seen > 1 then
        state = { id = player:GetId(), seen = now, slowSince = now, tried = -100 }
        motion.sxHop = state
    end
    state.seen = now
    local ground = not player.GetIsOnGround or player:GetIsOnGround()
    if state.top then
        local below = traceFor(player, origin + Vector(0, 0.3, 0), origin - Vector(0, 2, 0))
        local up = origin.y > state.top - 0.1 and below.fraction < 1 and below.endPoint.y > state.top - 0.15
        if up or now - state.tried > kHopTime or ground and now - state.tried > 0.6 and origin.y < state.top - 0.3 then
            state.top, state.slowSince = nil, now
            motion.sxWalk = nil                                     -- a route from where he is now
            return
        end
        motion.bot.sxClimb = now                                    -- Sidestep.lua and its ledge guard stand back
        return state.direction
    end
    local walk = motion.sxWalk
    local flat = Vector(move.x, 0, move.z)
    if not ground or flat:GetLengthXZ() < 0.1 or not state.from or (origin - state.from):GetLengthXZ() > kHopSlow then
        state.slowSince, state.from = now, Vector(origin)
        return
    end
    if now - state.slowSince < kHopWait or now - state.tried < kHopAgain or not walk or not walk.points or walk.ladder then return end
    state.slowSince = now
    if not routeRises(walk, origin) then return end
    local direction = flat:GetUnit()
    local top = stepAhead(player, origin, direction, player:isa("Exo") and kHopExo or kHopMarine)
    if not top then return end
    state.top, state.direction, state.tried = top, direction, now
    motion.bot.sxClimb = now
    F.note(string.format("marines: %s %s onto the ledge at %.1f %.1f %.1f, %.1f m up", player:GetName(),
        player:isa("Exo") and "boosts" or "jumps", origin.x, origin.y, origin.z, top - origin.y))
    return direction
end

-- Arrived: he stands and keeps his look. The game's walker stops only within a centimetre of the goal, and TEH's pushes to
-- a door or hive go on asking for the same point. So a bot stepped over it and turned back without end, here on every
-- move: 15 turns a second, with an Exo's light on (2026-12-30). A goal that moves is not one to wait at (following,
-- stepping aside in a fight). Others stand on the place already: beside them will do. botStandAtGoal = false switches it off.
local kArrive, kLeave = 0.5, 0.9            -- metres from the goal: stands from, walks again from
local kSame, kSettled = 0.3, 0.3            -- metres a goal may shift, and seconds since it last did more
local kCrowd, kBeside, kHeldUp = 2.5, 2.2, 1    -- metres from the goal and between the two, seconds without 0.4 m of progress

-- Somebody of the team stands between him and the goal, or on it.
local function isTaken(player, origin, goal, distance)
    for _, other in ipairs(GetEntitiesForTeamWithinRange("Player", player:GetTeamNumber(), origin, kBeside)) do
        if other ~= player and other:GetIsAlive() and (other:GetOrigin() - goal):GetLengthXZ() < distance - 0.2 then return true end
    end
    return false
end

local function stands(motion, player)
    local now, goal, origin = Shared.GetTime(), motion.desiredMoveTarget, player:GetOrigin()
    local state = motion.sxGoal
    if not state or state.id ~= player:GetId() or now < state.at or now - state.seen > 1 or (state.goal - goal):GetLength() > kSame then
        motion.sxGoal = { id = player:GetId(), goal = Vector(goal), at = now, seen = now, from = Vector(origin), fromAt = now }
        return false
    end
    state.seen = now
    if kSiegeConfig.botStandAtGoal == false or now - state.at < kSettled then return false end
    if player.GetIsOnGround and not player:GetIsOnGround() then return false end
    if motion.sxWalk and motion.sxWalk.climbing then return false end
    -- Into a Phase Gate he goes all the way (PhaseGateWalkIn.lua).
    if motion.siegeGateId and now - (motion.siegeGateTime or -1) <= 0.3 then return false end
    local distance = (goal - origin):GetLengthXZ()
    if math.abs(goal.y - origin.y) > 1.5 then state.on = nil return false end
    if distance <= (state.on and kLeave or kArrive) then state.on = true return true end
    state.on = nil
    if (origin - state.from):GetLengthXZ() > 0.4 or distance > kCrowd then
        state.from, state.fromAt, state.taken = Vector(origin), now, nil
        return false
    end
    if now - state.fromAt < kHeldUp then return false end
    if state.taken == nil or now - state.askedAt > 1 then state.taken, state.askedAt = isTaken(player, origin, goal, distance), now end
    return state.taken
end

local stockMove = BotMotion.OnGenerateMove
function BotMotion:OnGenerateMove(player)
    if failed == (SiegeXLifetime and SiegeXLifetime.round or 0) or self.desiredMoveDirection or not self.desiredMoveTarget or not mine(self, player) then
        return stockMove(self, player)
    end
    local ignore, target = self.ignoreStuck, self.desiredMoveTarget
    local still = stands(self, player)
    if still then
        self.sxHeld, self.lastMovedPos = nil, player:GetOrigin()
        -- TEH has an Exo that gets nowhere walk 3 m aside every few seconds. This one has arrived.
        local stuck = self.bot.brain and self.bot.brain.siegeExoStuck
        if type(stuck) == "table" and not stuck.sidestepUntil then stuck.checkTime = Shared.GetTime() end
        if not self.desiredViewTarget then
            self.currMoveDir = Vector(0, 0, 0)
            return player:GetViewCoords().zAxis, Vector(0, 0, 0), false
        end
    end
    self.ignoreStuck, self.unstuckUntil, self.nextMoveUpdate, self.sxClimbView = true, 0, 0, nil
    local ok, view, move, jump = pcall(stockMove, self, player)
    self.ignoreStuck = ignore
    if not ok then error(view, 0) end
    if still then return view, Vector(0, 0, 0), false end
    if player:GetIsAlive() then giveUp(self, player, target) end
    if self.sxClimbView then return self.sxClimbView, move, self.sxClimbJump or false end
    local direction = hop(self, player, move)
    if direction then return view, direction, true end
    return view, move, jump
end
