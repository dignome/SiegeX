-- Alien bots break a shut door (ns2siege_breakabledoor) that stands between them and what they are after.
--
-- A shut door is a hole in the pathing floor. A marine behind it was still seen by the bots: they went on "attacking"
-- him from the wrong side of it and never touched the door, as DoorTarget.lua leaves a bot that has a target alone
-- (sg_trimsiege, 2026-12-30). Here: when no way on foot leads to what a bot wants, a marine or a place, the engine is
-- asked for the way through structures. If that goes through a shut door of the marines the bot walks up to it and
-- strikes it until it is open. Only doors under breakableDoorTargetBelow health; not a hurt bot, not one ordered about
-- by a player, and not while a marine stands on the bot's own side of the door.
-- botDoorTarget = false in sg_Config.lua switches it off.
local F = SiegeXFieldBots
if not Server or not F or not Pathing.GetPathPointsForTeam or not PathInfoArray then return end

local kWeight = 1010            -- over attacking (TEH's attack order: 1000), under building (2000) and a player's orders
local kLook = 1                 -- seconds between two looks for a door in the way
local kHealthy = 0.65           -- as in DoorTarget.lua: below it an Onos goes home to heal
local kMarineNear = 15
local kGiveUp = 120             -- seconds at one door ...
local kLeave = 30               -- ... and then not again for this long
local kNear = 10                -- metres to the door: no charge and no flight from here on
local kDoors = 3                -- doors tried when the engine knows no way
local kHeights = { 1.2, 0.6, 1.8 }
local kSides = { 0, 0.5, -0.5, 1, -1 }

-- weapon: its class; reach: a little under its own, from the eye.
local kKinds = {
    { class = "Onos", weapon = "Gore", reach = 1.6, down = 0.9 },
    { class = "Skulk", weapon = "BiteLeap", reach = 1.3 },
    { class = "Lerk", weapon = "LerkBite", reach = 1.4 },
    { class = "Fade", weapon = "SwipeBlink", reach = 1.4 },
    { class = "Vokex", weapon = "SwipeShadowStep", reach = 1.4 },
    { class = "Prowler", weapon = "VolleyRappel", reach = 5 },
    { class = "Gorge", weapon = "SpitSpray", reach = 6 },
}
local function kindOf(player)
    for _, kind in ipairs(kKinds) do
        if player:isa(kind.class) then return kind end
    end
end

local function eligible(door)
    return door and door:isa("SiegeBreakableDoor") and door:GetTeamNumber() ~= kTeam2Index and door:GetIsLocked()
        and door:GetHealth() > 0 and door:GetIsBotTarget() and not F.hidden(door)
end

-- The door's box, and its directions: across (through it) and along (its width).
local function boxOf(door)
    local centre, half = door:GetDoorObstacleBox()
    if not centre then return end
    local coords = door:GetAngles():GetCoords()
    local box = { door = door, centre = centre, half = half, x = coords.xAxis, z = coords.zAxis }
    if half.x < half.z then box.across, box.along, box.thick = box.x, box.z, half.x
    else box.across, box.along, box.thick = box.z, box.x, half.z end
    return box
end

local function shutDoors()
    local found = {}
    for _, door in ientitylist(Shared.GetEntitiesWithClassname("SiegeBreakableDoor")) do
        if eligible(door) then
            found[#found + 1] = boxOf(door)
        end
    end
    return found
end

local function inside(box, point)
    local off = point - box.centre
    return math.abs(off.y) <= box.half.y + 0.5 and math.abs(off:DotProduct(box.x)) <= box.half.x
        and math.abs(off:DotProduct(box.z)) <= box.half.z
end

local function arrives(points, to)
    local last = #points > 0 and points[#points]
    return last and (last - to):GetLengthXZ() <= 3 and math.abs(last.y - to.y) <= 3
end

-- Without an answer from the engine: a door with a walk from here to its one side and from its other side to the goal.
local function doorBetween(player, from, to, doors)
    local function walk(a, b)
        local points = PointArray()
        return a and b and Pathing.GetPathPoints(a, b, points) and arrives(points, b)
    end
    table.sort(doors, function(a, b) return (a.centre - from):GetLength() < (b.centre - from):GetLength() end)
    for i = 1, math.min(kDoors, #doors) do
        if not F.probe(player, 3) then return nil, nil, false end
        local box = doors[i]
        local floor = Vector(box.centre.x, box.centre.y - 1, box.centre.z)
        local out = box.across * (box.thick + 0.4)
        local here, there = Pathing.GetClosestPoint(floor + out), Pathing.GetClosestPoint(floor - out)
        if not walk(from, here) then here, there = there, here end
        if walk(from, here) and walk(there, to) then return box.door, Vector(here) end
    end
end

-- The first shut door on the way, and the floor before it on this side. Nothing when there is a way round.
-- The last result is false when there were no path queries left to find out.
local function doorOnWay(player, goal, doors)
    if not F.probe(player, 2) then return nil, nil, false end
    local from, to = Pathing.GetClosestPoint(player:GetOrigin()), Pathing.GetClosestPoint(goal)
    if not from or not to then return end
    local points = PointArray()
    if Pathing.GetPathPoints(from, to, points) and arrives(points, to) then return end
    points = PointArray()
    if not Pathing.GetPathPointsForTeam(Pathing.Agent_Default, player:GetTeamNumber(), from, to, points, PathInfoArray())
        or not arrives(points, to) then return doorBetween(player, from, to, doors) end
    local prev = from
    for i = 1, #points do
        local delta = points[i] - prev
        local steps = math.max(1, math.ceil(delta:GetLength() / 0.3))
        for step = 1, steps do
            local at = prev + delta * (step / steps)
            for _, box in ipairs(doors) do
                if inside(box, at) then
                    -- Back the way it came, clear of the hole.
                    local side = (from - box.centre):DotProduct(box.across) >= 0 and 1 or -1
                    if i > 1 or step > 1 then
                        local before = step > 1 and prev + delta * ((step - 1) / steps) or prev
                        side = (before - box.centre):DotProduct(box.across) >= 0 and 1 or -1
                    end
                    local out = (at - box.centre):DotProduct(box.across) * side
                    local spot = at + box.across * (side * (box.thick + 0.4 - out))
                    return box.door, Vector(Pathing.GetClosestPoint(spot) or spot)
                end
            end
        end
        prev = points[i]
    end
    return doorBetween(player, from, to, doors)
end

-- Where the bot was going before this file had a say.
local function goalOf(bot, brain)
    local action = brain.lastAction
    local target = action and (action.name == "attack" or action.name == "Attack") and action.bestMem
        and Shared.GetEntity(action.bestMem.entId)
    if target and target.GetOrigin then return target:GetOrigin() end
    return bot:GetMotion().desiredMoveTarget
end

-- A marine on this side of the door comes first.
local function marineHere(player)
    local origin = player:GetOrigin()
    for _, marine in ipairs(GetEntitiesForTeamWithinRange("Player", kTeam1Index, origin, kMarineNear)) do
        if marine:GetIsAlive() and not marine:isa("Commander") and F.canReach(player, origin, marine:GetOrigin(), 3) then return true end
    end
    return false
end

local function choose(bot, brain, player)
    local now, s = Shared.GetTime(), bot.sxBreak
    if not s or s.playerId ~= player:GetId() or now < s.look - 5 then
        s = { playerId = player:GetId(), look = 0, left = {} }
        bot.sxBreak = s
    end
    local door = s.door and Shared.GetEntity(s.door)
    if door and not eligible(door) then door = nil end
    if door and now - s.since > kGiveUp then
        s.left[s.door] = now + kLeave
        F.note(string.format("aliens: %s leaves the shut door alone, %d health left", player:GetName(), door:GetHealth()))
        door = nil
    end
    if not door then s.door = nil end
    if now < s.look then return door and not s.marine and s or nil end
    s.look = now + kLook
    if door then
        s.marine = marineHere(player)
        if s.marine then s.door = nil return end
        return s
    end

    local doors = shutDoors()
    for i = #doors, 1, -1 do
        if now < (s.left[doors[i].door:GetId()] or 0) then table.remove(doors, i) end
    end
    if #doors == 0 then return end
    local goal = goalOf(bot, brain)
    if not goal then return end
    local found, spot, known = doorOnWay(player, goal, doors)
    if known == false then s.look = now + 0.2 end       -- asked again soon
    if not found or marineHere(player) then return end
    s.door, s.spot, s.since, s.marine = found:GetId(), spot, now, false
    local o = found:GetOrigin()
    F.note(string.format("aliens: a shut door at %.1f %.1f %.1f (%d health) is in the way of %s (%s); it goes to break it",
        o.x, o.y, o.z, found:GetHealth(), player:GetName(), player:GetClassName()))
    return s
end

local function passes(player, door)
    return function(ent)
        return ent ~= nil and ent ~= door and (ent == player or ent:isa("Player") or ent:isa("Weapon") or ent:isa("Babbler"))
    end
end

-- The point of the door that a blow from here meets; the second result is where to look when none does.
local function aimAt(player, kind, door, floor)
    local eye, box = player:GetEyePos(), boxOf(door)
    local origin, right = box and box.centre or door:GetOrigin(), box and box.along or door:GetAngles():GetCoords().xAxis
    local along = Clamp((eye - origin):DotProduct(right), -1, 1)
    for _, side in ipairs(kSides) do
        for _, height in ipairs(kHeights) do
            local point = origin + right * (along + side)
            point = Vector(point.x, floor + height, point.z)
            local way = point - eye
            if way:GetLength() > 0.05 then
                way = way:GetUnit()
                local reach = kind.reach + math.max(0, -way.y) * (kind.down or 0)
                local trace = Shared.TraceRay(eye, eye + way * reach, CollisionRep.Damage, PhysicsMask.Melee, passes(player, door))
                if trace.entity == door then return point end
            end
        end
    end
    local middle = origin + right * along
    return nil, Vector(middle.x, floor + kHeights[1], middle.z)
end

local function perform(move, bot, brain, player, action)
    local s, motion = action.state, bot:GetMotion()
    local door = s.door and Shared.GetEntity(s.door)
    if not eligible(door) then return end
    local kind, eye, origin = kindOf(player), player:GetEyePos(), player:GetOrigin()
    local away = (s.spot - origin):GetLengthXZ()
    if brain.teamBrain then brain.teamBrain:UnassignBot(bot) end

    if away > kNear or math.abs(s.spot.y - origin.y) > 4 then
        motion:SetDesiredViewTarget(nil)
        if brain.sxMove then brain.sxMove(eye, s.spot, bot, brain, move)        -- MoveOf.lua
        else motion:SetDesiredMoveTarget(s.spot) end
        return
    end

    local class = rawget(_G, kind.weapon)
    local name = class and class.kMapName
    local active = player:GetActiveWeapon()
    if name and (not active or active:GetMapName() ~= name) and player:GetWeapon(name) then player:SetActiveWeapon(name, true) end

    local aim, view = aimAt(player, kind, door, s.spot.y)
    if aim then
        local now = Shared.GetTime()
        motion:SetDesiredMoveTarget(nil)
        motion:SetDesiredViewTarget(aim)
        player.sxFacing, player.sxInReach = s.door, { id = s.door, at = now }   -- it stands there on purpose (Sidestep.lua, AtStructure.lua)
        move.commands = AddMoveCommand(move.commands, Move.PrimaryAttack)
        if s.struck ~= s.door then
            s.struck = s.door
            F.note(string.format("aliens: %s (%s) strikes the shut door, %d health left", player:GetName(), kind.class, door:GetHealth()))
        end
        return
    end
    if away > 1 then
        motion:SetDesiredViewTarget(nil)
        motion:SetDesiredMoveTarget(s.spot)
        return
    end
    -- At the edge of the hole: the last bit straight at the door, striking.
    local flat = Vector(view.x - origin.x, 0, view.z - origin.z)
    motion:SetDesiredMoveTarget(nil)
    if flat:GetLength() > 0.3 then motion:SetDesiredMoveDirection(flat:GetUnit()) end
    motion:SetDesiredViewTarget(view)
    move.commands = AddMoveCommand(move.commands, Move.PrimaryAttack)
end

local function evaluate(bot, brain, player)
    local none = { name = "siegex_break_door", weight = 0, perform = perform }
    player = player or bot:GetPlayer()
    if kSiegeConfig.botDoorTarget == false or not F.alien(player) or player.isHallucination or not kindOf(player)
        or player:GetHealthScalar() < kHealthy or (TEHBotHasHumanOrder and TEHBotHasHumanOrder(bot))
        or brain.goalAction and brain.goalAction.name == "Retreat" then
        bot.sxBreak = nil
        return none
    end
    local s = choose(bot, brain, player)
    if not s then return none end
    return { name = none.name, weight = kWeight, fastUpdate = true, state = s, perform = perform }
end

for _, kind in ipairs(kKinds) do
    local actions = rawget(_G, "k" .. kind.class .. "BrainActions")
    if type(actions) == "table" and not actions.sxBreakDoor then
        actions.sxBreakDoor = true
        actions[#actions + 1] = evaluate
    end
end
