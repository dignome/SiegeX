-- MACs keep to their own floor. A MAC flies, but its path runs over the walkable floor, and both ends of
-- it can be put on the floor a storey below: the place it wants beside a marine on a walkway or a stair
-- hangs in the air, and so does the MAC when others push it aside. It then flew down and round by the
-- stairs, and up again, over and over (sg_siege2k4: the Lava Room stairs, the raised Marine Start).
local F = SiegeXFieldBots
if not Server or not MAC or not MAC.OnInitialized or not GeneratePath or not PathCursor or not F.route or kSiegeConfig.botMacPaths == false then return end

local kStraight = 7         -- metres flown in a straight line when nothing is in the way
local kStorey = 2.5
local kNoteEvery = 20
local failed = false

local function clear(mac, from, to)
    return Shared.TraceCapsule(from, to, 0.3, 0, CollisionRep.Move, PhysicsMask.AIMovement,
        EntityFilterMixinAndSelf(mac, "Repositioning")).fraction >= 1
end

-- Over what is in the way. Structures can shut in the floor a MAC hovers over, and the paths know only floors;
-- it can fly: up a little, across in the open, down to a floor the goal can be reached from.
local kHopKeep = 5
local function hop(mac, goal)
    local now, origin = Shared.GetTime(), mac:GetOrigin()
    local last = mac.sxHop
    if last and now >= last.at and now - last.at < kHopKeep and (last.goal - goal):GetLength() < 1.5 and (last.from - origin):GetLength() < 1.5 then
        return last.points
    end
    local points, tries = nil, 6
    local function try(at, lift)
        local floor = Pathing.GetClosestPoint(at)
        if not floor or (floor - at):GetLength() < 0.001 or (floor - at):GetLengthXZ() > 0.8 or math.abs(floor.y - at.y) > 1.3 then return end
        local up, over = origin + Vector(0, lift, 0), Vector(floor.x, origin.y + lift, floor.z)
        local down = floor + Vector(0, 0.7, 0)
        if over.y < down.y or not clear(mac, origin, up) or not clear(mac, up, over) or not clear(mac, over, down) then return end
        tries = tries - 1
        local way, _, off = F.route(mac, floor, goal, true)
        if off or not F.routeReaches(way, goal) then return end
        points = { up, over, down }
        for i = 1, #way do points[#points + 1] = way[i] end
        return true
    end
    for _, lift in ipairs({ 1.2, 3.2 }) do
        for _, radius in ipairs({ 3, 6, 9, 13 }) do
            for step = 0, 11 do
                local angle = step * math.pi / 6
                for _, level in ipairs({ 0, -2.5, -4.5, -6.5, 2.5 }) do
                    if tries <= 0 or try(origin + Vector(math.cos(angle) * radius, level, math.sin(angle) * radius), lift) then
                        mac.sxHop = { at = now, goal = Vector(goal), from = Vector(origin), points = points }
                        return points
                    end
                end
            end
        end
    end
    mac.sxHop = { at = now, goal = Vector(goal), from = Vector(origin) }
end

-- For the MAC dispatcher: a length when only a flight gets it there. One such search per tenth of a second.
local hopAt = 0
function F.macWay(mac, goal)
    local now = Shared.GetTime()
    if failed == (SiegeXLifetime and SiegeXLifetime.round or 0) or not F.enabled() then return end
    local last = mac.sxHop
    local known = last and now - last.at < kHopKeep and (last.goal - goal):GetLength() < 1.5 and (last.from - mac:GetOrigin()):GetLength() < 1.5
    if not known then
        if now < hopAt and hopAt - now < 1 then return end
        hopAt = now + 0.1
    end
    local ok, points = pcall(hop, mac, goal)
    if not ok or not points then return end
    local sum = 0
    for i = 2, #points do sum = sum + (points[i] - points[i - 1]):GetLength() end
    return sum
end

local function plan(mac, goal)
    local origin = mac:GetOrigin()
    local flat = goal - origin
    if flat:GetLength() < 0.05 then return end
    if flat:GetLengthXZ() <= kStraight and math.abs(flat.y) < 1.5 and clear(mac, origin, goal) then return {}, goal end
    local points, mended, off = F.route(mac, origin, goal, true)
    if not points or off or (points[#points] - goal):GetLengthXZ() > 3 then
        local over = hop(mac, goal)
        if over then return over, nil, true end
        if not points then return end
    end
    local at = F.routeBreak(points)
    if at or math.abs(points[#points].y - goal.y) > kStorey then
        local other = F.reach(mac, origin, goal, true)
        if not other then return end
        points, mended = other, true
        local last = points[#points]
        if clear(mac, last, goal) then return points, goal, mended end
        return points, nil, mended
    end
    return points, nil, mended
end

local function check(mac, goal)
    if mac.cursor and mac.targetPoint and (mac.targetPoint - goal):GetLengthXZ() <= 0.1 then return true end
    local points, last, mended = plan(mac, goal)
    if not points then return false end
    local way = PointArray()
    Pathing.InsertPoint(way, 1, mac:GetOrigin())
    local n = 1
    for i = 1, #points do
        -- No two points in one place: the cursor divides by their distance.
        if (points[i] - way[n]):GetLength() > 0.02 then n = n + 1 Pathing.InsertPoint(way, n, points[i]) end
    end
    if last and (last - way[n]):GetLength() > 0.02 then Pathing.InsertPoint(way, n + 1, last) end
    if #way < 2 then return false end
    mac.points, mac.targetPoint, mac.cursor = way, goal, PathCursor():Init(way)
    local now = Shared.GetTime()
    if mended and now - (mac.sxPathNote or -100) > kNoteEvery then
        mac.sxPathNote = now
        local o = mac:GetOrigin()
        F.note(string.format("MAC #%d at %.1f %.1f %.1f: its way to %.1f %.1f %.1f led over another floor; mended",
            mac:GetId(), o.x, o.y, o.z, goal.x, goal.y, goal.z))
    end
    return true
end

local function take(self)
    local stock = self.CheckTarget
    if not stock or self.sxPaths then return end
    self.sxPaths = true
    self.CheckTarget = function(mac, goal)
        if failed ~= (SiegeXLifetime and SiegeXLifetime.round or 0) and not mac.rolloutSourceFactory and F.enabled() and not (SiegeXPractice and SiegeXPractice.inside(mac)) then
            local ok, done = pcall(check, mac, goal)
            if ok and done then return true end
            if not ok then
                failed = (SiegeXLifetime and SiegeXLifetime.round or 0)
                Shared.Message("[SiegeX] MAC paths switched off for this round: " .. tostring(done))
            end
        end
        return stock(mac, goal)
    end
end

local initialized = MAC.OnInitialized
function MAC:OnInitialized()
    initialized(self)
    take(self)
end
for _, mac in ientitylist(Shared.GetEntitiesWithClassname("MAC")) do take(mac) end
