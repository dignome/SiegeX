-- Low passages the mapper marked with ns2siege_crouchspot (CrouchSpot.lua).
--   * Marine, Fade and Vokex bots duck while they go through.
--   * Exo and Onos bots go round. The pathing mesh has no such setting for one kind of player, so once per round a
--     few places are looked for from which the other side of the passage is reached without it, and a route that
--     leads through the passage is led over one of them instead.
local F = SiegeXFieldBots
if not Server or not PlayerBot or not PlayerBot.GenerateMove or not BotMotion or kSiegeConfig.botCrouchSpots == false then return end

local kLift = 1             -- path points lie about this far over the floor
local kLevel = 1.7
local kReach = 0.5          -- metres round the box in which a bot is ducked already
local kLead = 0.45          -- seconds of its way looked ahead: ducking takes a moment
local kHold = 0.25          -- seconds it stays ducked afterwards
local kKeep = 8             -- places kept for each passage
local kApart = 3            -- metres between them
local kAgain = 60           -- seconds before a passage without another way is looked at again

local function spots() return SiegeXCrouchSpots or {} end

local function big(player)
    return player:isa("Exo") or player:isa("Onos")
end

local function ducks(player)
    return player:isa("Marine") or player:isa("Fade") or player:isa("Vokex")
end

-- Where the line a-b enters the box (0 to 1), or nil. grow: metres added on all four sides.
local function enters(spot, a, b, grow)
    local from, to = a - spot.origin, b - spot.origin
    local first, last = 0, 1
    local function slab(p, q, low, high)
        local d = q - p
        if math.abs(d) < 1e-6 then return p >= low and p <= high end
        local s, e = (low - p) / d, (high - p) / d
        if s > e then s, e = e, s end
        first, last = math.max(first, s), math.min(last, e)
        return first <= last
    end
    if slab(from:DotProduct(spot.x), to:DotProduct(spot.x), -spot.halfX - grow, spot.halfX + grow)
        and slab(from:DotProduct(spot.z), to:DotProduct(spot.z), -spot.halfZ - grow, spot.halfZ + grow)
        and slab(from.y, to.y, -0.5, spot.height + 0.5) then return first end
end

-- The first passage a route leads through: the spot, the index of the point after its edge, the place of the edge.
-- One that the walker stands in does not count: he has to get out.
local function crossing(from, points)
    local a = from + Vector(0, kLift, 0)
    local best, index, edge
    for _, spot in pairs(spots()) do
        if spot.goAround and not enters(spot, a, a, 0) then
            local p = a
            for i = 1, #points do
                if index and i > index then break end
                local t = enters(spot, p, points[i], 0)
                if t then
                    local at = p + (points[i] - p) * t
                    if not index or i < index or (at - p):GetLength() < (edge - p):GetLength() then best, index, edge = spot, i, at end
                    break
                end
                p = points[i]
            end
        end
    end
    return best, index, edge
end

local function query(from, to)
    local points = PointArray()
    if not Pathing.GetPathPoints(from, to, points) or not F.routeReaches(points, to) then return end
    return points
end

local function length(from, points)
    local sum, a = 0, from
    for i = 1, #points do sum = sum + (points[i] - a):GetLength() a = points[i] end
    return sum
end

-- Floor near a place, on its level. With none about the game gives the place itself back.
local function floorAt(at, off)
    local over = Vector(at.x, at.y + 0.37, at.z)
    local floor = Pathing.GetClosestPoint(over)
    if floor and (floor - over):GetLength() > 0.001 and (floor - over):GetLengthXZ() < off and math.abs(floor.y - at.y) < kLevel then return Vector(floor) end
end

-- The two sides of the passage, where one walks through it.
local function sides(spot)
    for _, way in ipairs({ { spot.z, spot.halfZ }, { spot.x, spot.halfX } }) do
        local out = way[1] * (way[2] + 1.2)
        local a, b = floorAt(spot.origin + out, 0.8), floorAt(spot.origin - out, 0.8)
        local points = a and b and query(a, b)
        if points and length(a, points) < (a - b):GetLength() * 1.5 + 2 then
            local p = a + Vector(0, kLift, 0)
            for i = 1, #points do
                if enters(spot, p, points[i], 0) then return a, b end
                p = points[i]
            end
        end
    end
end

local function candidates(spot)
    local list = {}
    for _, radius in ipairs({ 6, 9, 12, 16, 21, 27 }) do
        for step = 0, 15 do
            local angle = step * math.pi / 8
            list[#list + 1] = { spot.origin + Vector(math.cos(angle) * radius, 0, math.sin(angle) * radius), 0.6 }
        end
    end
    -- Farther ways round, also over another floor.
    for _, name in ipairs({ "ResourcePoint", "TechPoint", "PowerPoint" }) do
        for _, ent in ientitylist(Shared.GetEntitiesWithClassname(name)) do list[#list + 1] = { ent:GetOrigin(), 2.5, true } end
    end
    return list
end

-- A small part of the search for one passage. Its results are in spot.ways, nearest way round first.
local function look(spot, now)
    if not spot.search then
        local a, b = sides(spot)
        if not a then
            spot.ways, spot.lookedAt = {}, now
            F.note(string.format("marines: nobody walks through the crouch spot at %.1f %.1f %.1f", spot.origin.x, spot.origin.y, spot.origin.z))
            return
        end
        spot.search = { a = a, b = b, list = candidates(spot), next = 1, found = {} }
    end
    local s = spot.search
    local tries = 2
    while tries > 0 and s.next <= #s.list do
        local item = s.list[s.next]
        if item[3] and #s.found > 0 then s.next = #s.list + 1 break end
        s.next = s.next + 1
        local at = floorAt(item[1], item[2])
        if at then
            tries = tries - 1
            local first = query(s.a, at)
            local second = first and not crossing(s.a, first) and query(at, s.b)
            if second and not crossing(at, second) then
                s.found[#s.found + 1] = { at = at, far = length(s.a, first) + length(at, second) }
            end
        end
    end
    if s.next <= #s.list then return end
    table.sort(s.found, function(p, q) return p.far < q.far end)
    local ways = {}
    for _, item in ipairs(s.found) do
        local near = false
        for _, other in ipairs(ways) do near = near or (other - item.at):GetLength() < kApart end
        if not near then ways[#ways + 1] = item.at end
        if #ways == kKeep then break end
    end
    spot.ways, spot.search, spot.lookedAt = ways, nil, now
    F.note(string.format(#ways > 0 and "marines: big bots go round the crouch spot at %.1f %.1f %.1f, %.0f m from side to side"
        or "marines: there is no way round the crouch spot at %.1f %.1f %.1f; big bots stop before it",
        spot.origin.x, spot.origin.y, spot.origin.z, #ways > 0 and s.found[1].far or 0))
end

local round
function F.updateCrouchSpots()
    local now = Shared.GetTime()
    local this = SiegeXLifetime and SiegeXLifetime.round or 0
    if round ~= this then
        round = this
        for _, spot in pairs(spots()) do spot.ways, spot.search, spot.told = nil, nil, nil end
    end
    for _, spot in pairs(spots()) do
        if spot.goAround and (not spot.ways or #spot.ways == 0 and (now - spot.lookedAt > kAgain or now < spot.lookedAt)) then
            local ok, err = pcall(look, spot, now)
            if not ok then
                spot.ways, spot.search, spot.lookedAt = {}, nil, now
                Shared.Message("[SiegeX field] crouch spot search failed " .. tostring(err))
            end
            return              -- one passage at a time
        end
    end
end

-- The route up to a step before the passage.
local function cut(from, points, index, edge)
    local short, last = {}, index > 1 and points[index - 1] or from + Vector(0, kLift, 0)
    for i = 1, index - 1 do short[i] = points[i] end
    local way = edge - last
    local far = way:GetLength()
    if far > 0.8 then short[#short + 1] = last + way * ((far - 0.8) / far) end
    if #short == 0 then short[1] = last end
    return short
end

-- A route for someone who does not fit through the marked passages. Gives the route and nil when it is fine,
-- "around", "later" (not known yet: stand for a moment) or "blocked" (no other way: it ends before the passage).
-- keep: a table the way last taken is remembered in.
function F.aroundSpots(player, from, to, points, keep, depth)
    if not points or #points == 0 then return points end
    local spot, index, edge = crossing(from, points)
    if not spot then return points end
    if not spot.ways then return cut(from, points, index, edge), "later" end
    local ways = {}
    for _, at in ipairs(spot.ways) do ways[#ways + 1] = { at = at, far = (from - at):GetLength() + (at - to):GetLength() } end
    if keep.sxAround then
        for _, way in ipairs(ways) do if (way.at - keep.sxAround):GetLength() < 0.1 then way.far = way.far - 4 end end
    end
    table.sort(ways, function(p, q) return p.far < q.far end)
    for _, way in ipairs(ways) do
        if not F.probe(player, 2) then return cut(from, points, index, edge), "later" end
        local first = query(from, way.at)
        local second = first and not crossing(from, first) and query(way.at, to)
        if second then
            local other = crossing(way.at, second)
            local how
            if other and other ~= spot and (depth or 0) < 2 then second, how = F.aroundSpots(player, way.at, to, second, {}, (depth or 0) + 1) end
            if how == "later" then return cut(from, points, index, edge), "later" end
            if other ~= spot and how ~= "blocked" and (not other or how) then
                local joined = {}
                for i = 1, #first do joined[#joined + 1] = Vector(first[i]) end
                for i = 1, #second do joined[#joined + 1] = Vector(second[i]) end
                keep.sxAround = way.at
                return joined, "around"
            end
        end
    end
    return cut(from, points, index, edge), "blocked"
end

function F.tooBig(player) return big(player) end

-- Onos bots use the game's own steering (Exos: Walk.lua). Each new path of theirs is looked at once.
local stockDirection = BotMotion.GetOptimalMoveDirection
if stockDirection then
    local function around(motion, player, from, to)
        local now = Shared.GetTime()
        local points, how = motion.currPathPoints, nil
        if points and points ~= motion.sxSeen then
            local stopped = motion.sxStopped
            if stopped and now >= stopped and now - stopped < 1 then
                local spot, index, edge = crossing(from, points)
                if spot then points, how = cut(from, points, index, edge), "blocked" else motion.sxStopped = nil end
            else
                points, how = F.aroundSpots(player, from, to, points, motion)
                motion.sxStopped = how == "blocked" and now or nil
            end
            if how == "later" then
                motion.currPathPoints = nil
                motion.currMoveDir = Vector(0, 0, 0)
                return
            end
            if how then
                motion.currPathPoints, motion.currPathInfo, motion.currPathPointsIt = points, nil, 1
            end
            motion.sxSeen = points
            motion.sxStopAt = how == "blocked" and points[#points] or nil
        end
        -- Cut short: to its end and no farther. The game would run at the goal itself from there.
        local stopped, last = motion.sxStopped, motion.sxStopAt
        if last and stopped and now >= stopped and now - stopped < 3 then
            local left = (last - from):GetLengthXZ()
            if left < 0.5 then motion.currMoveDir, motion.sxStands = Vector(0, 0, 0), now return end
            if left < 4 then motion.currMoveDir = Vector(last.x - from.x, 0, last.z - from.z):GetUnit() return end
        end
        if not how then return end
        local aim
        for i = 1, #points do
            aim = points[i]
            if (aim - from):GetLengthXZ() >= 0.4 then break end
        end
        local flat = Vector(aim.x - from.x, 0, aim.z - from.z)
        motion.currMoveDir = flat:GetLengthXZ() >= 0.4 and flat:GetUnit() or Vector(0, 0, 0)
    end
    local failed = false
    function BotMotion:GetOptimalMoveDirection(from, to, ...)
        stockDirection(self, from, to, ...)
        if failed or not next(spots()) then return end
        local player = self.bot and self.bot:GetPlayer()
        if player and player:isa("Onos") and F.alien(player) then
            local ok, err = pcall(around, self, player, from, to)
            if not ok then
                failed = true
                Shared.Message("[SiegeX field] Onos bots no longer go round crouch spots " .. tostring(err))
            end
        end
    end

    -- The game takes one that stands for stuck and sends it off at random, with a jump.
    local stockMove = BotMotion.OnGenerateMove
    function BotMotion:OnGenerateMove(player, ...)
        local stands, now = self.sxStands, Shared.GetTime()
        if not stands or now < stands or now - stands > 0.5 or not player:isa("Onos") then return stockMove(self, player, ...) end
        local ignore = self.ignoreStuck
        self.ignoreStuck, self.unstuckUntil = true, 0
        local ok, view, move, jump = pcall(stockMove, self, player, ...)
        self.ignoreStuck = ignore
        if not ok then error(view, 0) end
        return view, move, jump
    end
end

local function goesThrough(player, move)
    local origin = player:GetOrigin() + Vector(0, 0.5, 0)
    local velocity = player:GetVelocity()
    local ahead = origin + Vector(velocity.x, 0, velocity.z) * kLead
    local yaw = move.yaw + player:GetBaseViewAngles().yaw
    local wish = Vector(math.cos(yaw), 0, -math.sin(yaw)) * move.move.x + Vector(math.sin(yaw), 0, math.cos(yaw)) * move.move.z
    if wish.x ~= wish.x or wish.z ~= wish.z then wish = Vector(0, 0, 0) end     -- the stock code's NaN
    for _, spot in pairs(spots()) do
        if enters(spot, origin, origin, 0) or enters(spot, origin, ahead, kReach) and velocity:GetLengthXZ() > 0.5
            or enters(spot, origin, origin + wish * 0.6, kReach) then return true, spot end
    end
    return false
end

-- For the bot log: each bot's first time under each passage in a round. Whether he is really down is the engine's word.
local function tell(player, spot, now)
    if not player.GetCrouching or not enters(spot, player:GetOrigin() + Vector(0, 0.5, 0), player:GetOrigin() + Vector(0, 0.5, 0), 0) then return end
    local down = player:GetCrouching()
    spot.told = spot.told or {}
    local key = player:GetName() .. player:GetClassName() .. tostring(down)
    if spot.told[key] then return end
    spot.told[key] = true
    F.note(string.format("%s: %s (%s) goes through the crouch spot at %.1f %.1f %.1f, %s", F.alien(player) and "aliens" or "marines",
        player:GetName(), player:GetClassName(), spot.origin.x, spot.origin.y, spot.origin.z, down and "ducked" or "NOT ducked"))
end

local stockGenerateMove = PlayerBot.GenerateMove
function PlayerBot:GenerateMove(player)
    local move = stockGenerateMove(self, player)
    if not move or not next(spots()) then return move end
    local ent = self:GetPlayer()
    if F.walker(ent) and ducks(ent) and ent.GetVelocity and ent.GetBaseViewAngles then
        local now = Shared.GetTime()
        local through, spot = goesThrough(ent, move)
        if through then self.sxDuck = now pcall(tell, ent, spot, now) end
        if self.sxDuck and now >= self.sxDuck and now - self.sxDuck < kHold then
            move.commands = AddMoveCommand(move.commands, Move.Crouch)
            -- No hop against the lintel, and no Blink: it lifts a Fade off the floor.
            move.commands = RemoveMoveCommand(move.commands, Move.Jump)
            if ent:isa("Fade") then move.commands = RemoveMoveCommand(move.commands, Move.SecondaryAttack) end
        end
    end
    return move
end
