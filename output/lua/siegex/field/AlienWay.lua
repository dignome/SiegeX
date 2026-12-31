-- Alien bots that walk into walls (sg_cave, an Onos for minutes in the hive room).
--   * While the front doors are shut TEH's group play sends them at marine buildings behind them. There is no way on
--     foot, and the game's walker then goes straight at the goal, into the wall. They go to the commander's forward
--     position instead, or stay where they are when there is none.
--   * An Onos between a hive's roots and another building: the pathing floor does not know how wide either is, so the
--     same route leads into the same gap again and again. After a few seconds it is led out to a side from where the
--     route is wide enough, and if that does not help it is put there. The same for a Gorge, which ends up on top of what
--     is built under it (sg_sorrow_siege: one stood on a Veil in the resource room for five and a half minutes).
local F = SiegeXFieldBots
if not Server or not BotMotion or not BotMotion.SetDesiredMoveTarget or not PlayerBot or not PlayerBot.GenerateMove
    or kSiegeConfig.botAlienWay == false then return end

local kHome = 15            -- metres from an own hive: such a goal is never doubted
local kNearGoal = 8
local kStageNear = 6        -- this near the forward position is there

local function hiveFloor(hive)
    local origin = hive:GetOrigin()
    for _, radius in ipairs({ 6, 8 }) do
        for i = 0, 7 do
            local a = i * math.pi / 4
            local at = Vector(origin.x + math.cos(a) * radius, origin.y - 2.2, origin.z + math.sin(a) * radius)
            local floor = Pathing.GetClosestPoint(at)
            if floor and (floor - at):GetLength() > 0.001 and (floor - at):GetLengthXZ() < 1 and math.abs(floor.y - at.y) < 1.5 then return floor end
        end
    end
end

local home, homeAt = nil, -10
local function homes()
    local now = Shared.GetTime()
    if home and now >= homeAt and now - homeAt < 5 then return home end
    home, homeAt = {}, now
    for _, hive in ipairs(GetEntitiesForTeam("Hive", kTeam2Index)) do
        if hive:GetIsAlive() then home[#home + 1] = { at = hive:GetOrigin(), floor = hiveFloor(hive) } end
    end
    return home
end

local function shut()
    local rules = GetGamerules()
    return rules and rules.GetFrontDoorsOpen and rules:GetGameStarted() and not rules:GetFrontDoorsOpen()
end

-- No way on foot, neither from him nor from the hives? From him alone would not do: he may stand in a hole of the mesh.
-- Nil while there are no path queries left to find out.
local function closedOff(player, goal)
    if (goal - player:GetOrigin()):GetLengthXZ() < kNearGoal then return false end
    local floors = homes()
    if #floors == 0 or not F.canReach then return false end
    for _, h in ipairs(floors) do if (h.at - goal):GetLength() < kHome then return false end end
    local starts = {}
    for _, h in ipairs(floors) do if h.floor and #starts < 2 then starts[#starts + 1] = h.floor end end
    if #starts == 0 then return false end
    starts[#starts + 1] = player:GetOrigin()
    for _, from in ipairs(starts) do
        for _, drop in ipairs({ 0, 2.5 }) do
            local open = F.canReach(player, from, goal - Vector(0, drop, 0))
            if open then return false elseif open == nil then return end
        end
    end
    return true
end

local function stage(player)
    local A = rawget(_G, "SiegeXAlienBots")
    local point = A and A.frontPoint and A.frontPoint()
    if not point then return end
    local a = player:GetId() * 2.4
    local at = point + Vector(math.cos(a) * 3, 0, math.sin(a) * 3)
    local floor = Pathing.GetClosestPoint(at)
    if floor and (floor - at):GetLength() > 0.001 and (floor - at):GetLengthXZ() < 1 and math.abs(floor.y - point.y) < 1.5 then return floor end
    return point
end

local told, toldRound = {}, nil
local function note(player, text)
    local round = GetGamerules():GetGameStartTime()
    if toldRound ~= round then told, toldRound = {}, round end
    local key = player:GetId() .. text:sub(1, 12)
    if told[key] then return end
    told[key] = true
    F.note("aliens: " .. player:GetName() .. " (" .. player:GetClassName() .. ") " .. text)
end

local setTarget = BotMotion.SetDesiredMoveTarget
function BotMotion:SetDesiredMoveTarget(goal)
    local player = goal and self.bot and self.bot.GetPlayer and self.bot:GetPlayer()
    if player and player:GetTeamNumber() == kTeam2Index and F.alien(player) and shut() then
        local now = Shared.GetTime()
        local last = self.sxClosed
        if not last or now < last.at or now - last.at >= 1 or (last.goal - goal):GetLength() > 2 then
            local closed = closedOff(player, goal)
            if closed == nil then closed = last ~= nil and last.closed and (last.goal - goal):GetLength() <= 2 end
            last = { at = now, goal = Vector(goal), closed = closed }
            self.sxClosed = last
        end
        if last.closed then
            local there = stage(player)
            if there and (there - player:GetOrigin()):GetLengthXZ() <= kStageNear then there = nil end
            note(player, string.format("has no way to %.0f %.0f %.0f while the front doors are shut; %s", goal.x, goal.y, goal.z,
                there and "goes to the forward position" or "stays"))
            return setTarget(self, there)
        end
    end
    return setTarget(self, goal)
end

-- The Onos that is held up.
local kHeld = 5             -- seconds within kCircle before it is led out
local kCircle = 3
local kPut = 20             -- seconds before it is put there
local kWide = 0.7           -- half its width
local kRoute = 6            -- metres of the route that have to be wide enough

local function clear(player, from, to)
    local up = Vector(0, 1.65, 0)       -- the lower end 0.45 m over the floor: small steps do not count
    return Shared.TraceCapsule(from + up, to + up, kWide, 1, CollisionRep.Move, PhysicsMask.AllButPCsAndRagdolls, EntityFilterOne(player)).fraction
end

-- Metres of the way from here to the goal that an Onos fits through, up to kRoute. Nil without a way.
local function wide(player, from, goal)
    local points = PointArray()
    if not Pathing.GetPathPoints(from, goal, points) or #points == 0 then return end
    local last, done = from, 0
    for i = 1, #points do
        local at = Vector(points[i].x, points[i].y - 0.9, points[i].z)
        local step = (at - last):GetLengthXZ()
        if step > 0.3 then
            local free = clear(player, last, at)
            if free < 1 then return done + step * free end
            last, done = at, done + step
            if done >= kRoute then return kRoute end
        end
    end
    return kRoute
end

-- Somewhere near from which the route is wide enough. reach: he has to be able to walk there in a straight line.
local function wayOut(player, goal, reach, used)
    local origin = player:GetOrigin()
    local best, most
    for _, radius in ipairs(reach and { 2.5, 4, 6 } or { 3, 5, 7, 10 }) do
        for i = 0, 11 do
            local a = i * math.pi / 6
            local at = Vector(origin.x + math.cos(a) * radius, origin.y, origin.z + math.sin(a) * radius)
            local floor = Pathing.GetClosestPoint(at)
            if floor and (floor - at):GetLength() > 0.001 and (floor - at):GetLengthXZ() < 0.8 and math.abs(floor.y - origin.y) < 2.2 then
                local tried = false
                for _, old in ipairs(used) do tried = tried or (old - floor):GetLengthXZ() < 1.5 end
                if not tried and (not reach or clear(player, origin, floor) >= 1)
                    and (reach or GetHasRoomForCapsule(Vector(kWide, 1, kWide), floor + Vector(0, 1.35, 0), CollisionRep.Move, PhysicsMask.AllButPCsAndRagdolls, player)) then
                    if not F.probe(player, 1) then return best, most end
                    local free = wide(player, floor, goal)
                    if free and (not most or free > most + 0.5) then best, most = Vector(floor), free end
                    if most and most >= kRoute then return best, most end
                end
            end
        end
    end
    return best, most
end

local function lead(move, player, to)
    local direction = to - player:GetOrigin()
    direction.y = 0
    local yaw = move.yaw + player:GetBaseViewAngles().yaw
    local forward = Vector(math.sin(yaw), 0, math.cos(yaw))
    local right = forward:CrossProduct(Vector(0, -1, 0))
    move.move = GetNormalizedVector(Vector(direction:DotProduct(right), 0, direction:DotProduct(forward)))
end

local function held(bot, player, move)
    local now, origin, motion = Shared.GetTime(), player:GetOrigin(), bot:GetMotion()
    local s = bot.sxHeld
    local goal = motion and motion.desiredMoveTarget
    local stands = motion and motion.sxStands
    local fights = player.GetIsInCombat and player:GetIsInCombat()
    -- A Gorge that heals or spits from where it stands has something to do there.
    local gorge = player:isa("Gorge")
    local met = player.sxInReach
    if met and now >= met.at and now - met.at < 0.6 then goal = nil end        -- it strikes a structure (AtStructure.lua)
    if gorge and bit.band(move.commands, bit.bor(Move.PrimaryAttack, Move.SecondaryAttack)) ~= 0 then goal = nil end
    if not goal or (goal - origin):GetLengthXZ() < (gorge and 2.5 or 4) or fights or stands and now >= stands and now - stands < 0.3 then
        if s and s.to and goal and not fights and now < s.untilTime then return lead(move, player, s.to) end
        bot.sxHeld = nil
        return
    end
    if not s or s.id ~= player:GetId() or now < s.since or (origin - s.at):GetLengthXZ() > kCircle and not s.to then
        bot.sxHeld = { id = player:GetId(), at = Vector(origin), since = now, look = now + kHeld, used = {} }
        return
    end
    if s.to then
        if now < s.untilTime and (s.to - origin):GetLengthXZ() > 0.7 then return lead(move, player, s.to) end
        s.to = nil
        if (origin - s.at):GetLengthXZ() > kCircle then bot.sxHeld = nil end
        return
    end
    if now < s.look then return end
    s.look = now + 2
    if now - s.since < kPut then
        local to = wayOut(player, goal, true, s.used)
        if to then
            s.used[#s.used + 1] = to
            s.to, s.untilTime = to, now + 2
            note(player, string.format("held up at %.1f %.1f %.1f, led out over %.1f %.1f", origin.x, origin.y, origin.z, to.x, to.z))
            return lead(move, player, to)
        end
        return
    end
    for _, marine in ipairs(GetEntitiesForTeamWithinRange("Player", kTeam1Index, origin, 25)) do
        if marine:GetIsAlive() and not marine:isa("Commander") then return end
    end
    local to, free = wayOut(player, goal, false, {})
    if to and free >= (gorge and math.min(3, (goal - to):GetLengthXZ() - 2.5) or 3) then
        note(player, string.format("put free from %.1f %.1f %.1f to %.1f %.1f %.1f after %.0f s", origin.x, origin.y, origin.z, to.x, to.y, to.z, now - s.since))
        player:SetOrigin(to + Vector(0, 0.2, 0))
        player:SetVelocity(Vector(0, 0, 0))
        bot.sxHeld = nil
    end
end

local generate = PlayerBot.GenerateMove
function PlayerBot:GenerateMove(player)
    local move = generate(self, player)
    local onos = move and self:GetPlayer()
    if onos and (onos:isa("Onos") or onos:isa("Gorge")) and F.alien(onos) and not ((self.siegeOnosYield and self.siegeOnosYield.yieldUntil or 0) > Shared.GetTime()) then
        local ok, problem = pcall(held, self, onos, move)
        if not ok and not F.heldFailed then
            F.heldFailed = true
            Shared.Message("[SiegeX field] leading out an Onos failed: " .. tostring(problem))
        end
    end
    return move
end
