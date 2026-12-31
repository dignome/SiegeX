-- Marine bots that stand at a building, weapon in hand, and only look at it (user, 2026-12-30). Two causes:
-- * TEH and the game send a bot with a build order on until he is within 1.35 m of the building's side, but let him walk
--   only while he is more than 2 m from its middle. At a small one (a Sentry) he stops in between and does neither.
-- * With a place to walk to, the bot's view target is dropped every tick until his next decision. MarineBots.lua gives such
--   a place for the first seconds of an order and when a builder gets nowhere, so the use key met nothing most of the time
--   and the weapon came back each time.
-- Here: as soon as the use trace meets the building he stands still, looks at the spot it meets and holds the use key.
local F = SiegeXFieldBots
if not Server or not F or kSiegeConfig.botBuildUse == false then return end

local kLook = 5             -- metres from the building within which it is looked at
local kNear = 2.6           -- metres beside it that count as standing at it, for the bot log
local kIdle = 4             -- seconds there without progress before the log says so
local kHeights = { 0.3, 0.9, 1.4 }

local function meets(player, ent, eye, aim)
    local hit = Shared.TraceRay(eye, aim, CollisionRep.Damage,
        PhysicsMask.AllButPCsAndRagdollsAndBabblers or PhysicsMask.AllButPCsAndRagdolls, EntityFilterOneAndIsa(player, "Weapon"))
    if hit.entity ~= ent then return false, hit.entity end
    local way = hit.endPoint - eye
    local reach = ent.GetUseMaxRange and ent:GetUseMaxRange(player)
    if reach then return way:GetLength() <= reach end
    -- The game's reach is longer for something low.
    return way:GetLength() <= kPlayerUseRange or way.y < 0 and -way.y <= 2.2 and way:GetLengthXZ() <= kPlayerUseRange
end

-- The spot to look at, or nil and what is in the way.
local function spotOn(player, ent)
    local eye, aim = player:GetEyePos(), ent:GetEngagementPoint()
    local ok, other = meets(player, ent, eye, aim)
    if ok then return aim end
    local origin = ent:GetOrigin()
    for _, height in ipairs(kHeights) do
        local at = origin + Vector(0, height, 0)
        if meets(player, ent, eye, at) then return at end
    end
    return nil, other
end

local function targetOf(action)
    if action.name == "BuildNearbyStructure" then
        local target, original = action.target, action.originalTarget
        return target and original and target:GetIsBuilt() and original or target
    end
    local order = action.order
    local kind = order and order:GetType()
    if kind and (kind == kTechId.Construct or kind == kTechId.AutoConstruct or kind == kTechId.Build) then
        return Shared.GetEntity(order:GetParam())
    end
end

-- For the log: he has a spot to use, and still no tool in his hand. What the game makes of it.
local kArmed = 3
-- Away for a while, by a Distress Beacon for example: the seconds in between are not spent at the building.
local kAway = 1
local function armed(brain, player, ent, spot, now)
    local weapon = player:GetActiveWeapon()
    local class = weapon and weapon:GetClassName() or "nothing"
    local state = brain.sxArmed
    if not spot or class == "Builder" or class == "Welder" or not state or state.id ~= ent:GetId() or now - state.seen > kAway then
        brain.sxArmed = { id = ent:GetId(), at = now, seen = now }
        return
    end
    state.seen = now
    if state.told or now - state.at < kArmed then return end
    state.told = true
    local target = player.PerformUseTrace and player:PerformUseTrace()
    local view = player:GetViewCoords().zAxis
    local way = spot - player:GetEyePos()
    F.note(string.format("marines: %s uses the %s from %.1f m with his %s in hand for %d s: the use key meets %s, he looks %d degrees past it, using %s, attacked last tick %s",
        player:GetName(), ent:GetClassName(), way:GetLength(), class, math.floor(now - state.at),
        target and target:GetClassName() or "nothing",
        math.floor(math.deg(math.acos(math.max(-1, math.min(1, view:DotProduct(way) / math.max(way:GetLength(), 0.01)))))),
        tostring(player.GetIsUsing and player:GetIsUsing()), tostring(player.primaryAttackLastFrame or player.secondaryAttackLastFrame or false)))
end

local function watch(brain, player, ent, spot, other, now)
    local state, done = brain.sxBuildUse, ent:GetBuiltFraction()
    if not state or state.id ~= ent:GetId() or state.done ~= done or now - state.seen > kAway then
        brain.sxBuildUse = { id = ent:GetId(), done = done, at = now, seen = now }
        return
    end
    state.seen = now
    if state.told or now - state.at < kIdle or (ent:GetOrigin() - player:GetOrigin()):GetLengthXZ() > kNear then return end
    state.told = true
    local weapon = player:GetActiveWeapon()
    F.note(string.format("marines: %s stands at the %s with his %s for %d s and it does not grow: %s", player:GetName(), ent:GetClassName(),
        weapon and weapon:GetClassName() or "hands", math.floor(now - state.at), spot and "he uses it" or
        "out of reach of the use key" .. (other and other.GetClassName and ", a " .. other:GetClassName() .. " is in the way" or "")))
end

-- Another marine builds already and this one stands behind him, half a step out of reach: the use key goes through a mate, but
-- nobody walks through one, and the help for builders who get nowhere (MarineBots.lua) waits for a building that does not
-- grow at all (user, 2026-12-30). He goes to a free side of it, or, when there is none, does something else.
local kHeld = 0.5           -- seconds behind a mate without getting on
local kWalk = 4             -- seconds to get to the side before another one is tried
local kSides = 12
local kBody = 0.9           -- metres between two marines beside each other
local kLeave = 30           -- seconds he is not sent there again

local function flat(v) return Vector(v.x, 0, v.z) end

-- How close the straight way from a to b comes to p, seen from above.
local function passes(a, b, p)
    local way, to = flat(b - a), flat(p - a)
    local length = way:GetLength()
    if length < 0.01 then return to:GetLength() end
    local t = math.max(0, math.min(1, (to.x * way.x + to.z * way.z) / (length * length)))
    return (to - Vector(way.x * t, 0, way.z * t)):GetLength()
end

local function matesBy(player, pos, range)
    local mates = {}
    for _, mate in ipairs(GetEntitiesForTeamWithinRange("Player", player:GetTeamNumber(), pos, range)) do
        if mate ~= player and mate:GetIsAlive() and not mate:isa("Commander") then mates[#mates + 1] = mate:GetOrigin() end
    end
    return mates
end

local function behindMate(from, pos, mates)
    local gap = flat(pos - from):GetLength()
    for _, at in ipairs(mates) do
        if math.abs(at.y - from.y) < 1.5 and flat(at - from):GetLength() < 1.8 and flat(pos - at):GetLength() < gap
            and passes(from, pos, at) < 0.7 then return true end
    end
    return false
end

-- The nearest free side, those he gets to without walking through a mate first. Second: no path queries left, ask again.
local function freeSide(player, ent, mates, tried)
    local from, pos = player:GetOrigin(), ent:GetOrigin()
    local up = player:GetEyePos() - from
    local size = LookupTechData(ent:GetTechId(), kTechDataObstacleRadius, 1) or 1
    local list = {}
    for ring = 1, 2 do
        for i = 0, kSides - 1 do
            local key, angle = ring * 100 + i, i * 2 * math.pi / kSides
            local at = pos + Vector(math.cos(angle) * (size + ring * 0.5), 0.5, math.sin(angle) * (size + ring * 0.5))
            local free, cost = not tried[key], flat(at - from):GetLength()
            for _, mate in ipairs(mates) do
                if flat(at - mate):GetLength() < kBody then free = false break end
                if passes(from, at, mate) < 0.7 then cost = cost + 3 end
            end
            if free then list[#list + 1] = { at = at, key = key, cost = cost } end
        end
    end
    table.sort(list, function(a, b) return a.cost < b.cost end)
    for _, side in ipairs(list) do
        local floor = Pathing.GetClosestPoint(side.at)
        if floor and flat(floor - side.at):GetLength() < 0.35 and math.abs(floor.y - pos.y) < 1.2
            and meets(player, ent, floor + up, ent:GetEngagementPoint()) then
            if not F.probe(player, 1) then return nil, true end
            tried[side.key] = true
            local points, _, off = F.route(player, from, floor)
            if points and not off and F.routeReaches(points, floor) then
                local length, last = 0, from
                for i = 1, #points do length, last = length + (points[i] - last):GetLength(), points[i] end
                if length < 10 then return floor end
            end
        end
    end
end

local function aside(bot, brain, player, ent, now)
    local state, from, pos = brain.sxAside, player:GetOrigin(), ent:GetOrigin()
    if not state or state.id ~= ent:GetId() or now - state.seen > 2 then
        state = { id = ent:GetId(), at = now, from = Vector(from), tried = {} }
        brain.sxAside = state
    end
    state.seen = now
    if not state.goal then
        local mates = matesBy(player, pos, 7)
        if not behindMate(from, pos, mates) or (from - state.from):GetLengthXZ() > 0.5 then
            state.at, state.from = now, Vector(from)
            return
        end
        if now - state.at < kHeld then return end
        local goal, later = freeSide(player, ent, mates, state.tried)
        if later then return end
        if not goal then
            -- His own order only; the bots' rules find him other work. The one in front goes on building.
            if player.sxBuild and rawequal(player.sxBuild, player:GetCurrentOrder()) then
                ent.sxFailed = ent.sxFailed or {}
                ent.sxFailed[player:GetId()] = now + kLeave
                player:ClearCurrentOrder()
                player.sxBuild, player.sxApproach = nil, nil
                F.note(string.format("marines: no free side at the %s for %s behind another marine; he does something else", ent:GetClassName(), player:GetName()))
            end
            brain.sxAside = nil
            return
        end
        state.goal, state.till = goal, now + kWalk
        F.note(string.format("marines: %s stands behind another marine at the %s; goes round to %.1f %.1f %.1f", player:GetName(), ent:GetClassName(), goal.x, goal.y, goal.z))
    end
    if now >= state.till or (from - state.goal):GetLengthXZ() < 0.3 then
        state.goal, state.at, state.from = nil, now, Vector(from)
        return
    end
    player.sxApproach = nil
    bot:GetMotion():SetDesiredMoveTarget(state.goal)
end

-- A dead power node is repaired with the use key as well.
local function repairs(action)
    local order = action.order
    if not order or order:GetType() ~= kTechId.Weld and order:GetType() ~= kTechId.AutoWeld then return end
    local ent = Shared.GetEntity(order:GetParam())
    return ent and ent:isa("PowerPoint") and ent or nil
end

local function build(move, bot, brain, player, action)
    local ent = repairs(action)
    if ent then
        if (ent:GetOrigin() - player:GetOrigin()):GetLength() <= kLook and not player:GetIsInCombat() and not spotOn(player, ent) then
            aside(bot, brain, player, ent, Shared.GetTime())
        end
        return
    end
    ent = targetOf(action)
    if not ent or not ent.GetIsBuilt or not ent.GetCanConstruct or not ent.GetEngagementPoint or ent:GetIsBuilt() then return end
    if (ent:GetOrigin() - player:GetOrigin()):GetLength() > kLook or player:GetIsInCombat() or not ent:GetCanConstruct(player) then return end
    local spot, other = spotOn(player, ent)
    if SiegeXBotDebug then pcall(armed, brain, player, ent, spot, Shared.GetTime()) end
    if ent.GetBuiltFraction then watch(brain, player, ent, spot, other, Shared.GetTime()) end
    if not spot then return aside(bot, brain, player, ent, Shared.GetTime()) end
    brain.sxAside = nil
    local motion = bot:GetMotion()
    player.sxApproach = nil
    motion:SetDesiredMoveTarget(nil)
    motion:SetDesiredViewTarget(spot)
    -- The game takes no use key right after an attack.
    move.commands = RemoveMoveCommand(RemoveMoveCommand(move.commands, Move.PrimaryAttack), Move.MovementModifier)
    move.commands = AddMoveCommand(move.commands, Move.Use)
end

-- The game draws the build tool only when a marine begins to use, and a building grows only with that tool in hand. A brain
-- that takes the Rifle out while the key is held (SwitchToPrimary) thus left the bot looking at his building for good, Rifle
-- in hand (sg_atcs, 2026-12-30: 3 s and more at an Extractor). Then he begins to use anew, and the game draws the tool.
local function redraw()
    local class = rawget(_G, "Marine")
    if not class or class.sxRedraw or not class.OnUseTarget or not rawget(_G, "Class_ReplaceMethod") then return end
    class.sxRedraw = true
    local stock = class.OnUseTarget
    Class_ReplaceMethod("Marine", "OnUseTarget", function(self, target, ...)
        if target and self.GetIsVirtual and self:GetIsVirtual() and self:GetIsUsing() then
            local weapon = self:GetActiveWeapon()
            local name = weapon and weapon:GetMapName()
            if name and name ~= Builder.kMapName and name ~= Welder.kMapName then self:SetIsUsing(false) end
        end
        return stock(self, target, ...)
    end)
end
redraw()

local failed = false
local function wrap(evaluate)
    return function(bot, brain, player, ...)
        local action = evaluate(bot, brain, player, ...)
        if type(action) ~= "table" or not action.perform or action.name ~= "FollowOrders" and action.name ~= "BuildNearbyStructure" then return action end
        local perform = action.perform
        action.perform = function(move, b, br, p, ...)
            local result = perform(move, b, br, p, ...)
            if not failed and p and p:isa("Marine") and F.walker(p) then
                local ok, problem = pcall(build, move, b, br, p, action)
                if not ok then
                    failed = true
                    Shared.Message("[SiegeX] Building bots are left to the game: " .. tostring(problem))
                end
            end
            return result
        end
        return action
    end
end

for _, name in ipairs({ "kMarineBrainActions", "kMarineBrainObjectiveActions" }) do
    local list = rawget(_G, name)
    for i, evaluate in ipairs(list or {}) do
        if type(evaluate) == "function" then list[i] = wrap(evaluate) end
    end
end
