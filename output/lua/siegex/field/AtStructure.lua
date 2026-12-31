-- An Onos or Lerk bot at a structure stays there and bites what is in front of it.
--
-- The game's Onos stops only when its eye is within about 2.5 m of the middle of what it attacks. The eye is 2.5 m up, so
-- at a Command Station it never does: it ran on against it, counted as stuck and was thrown about at random with a jump
-- between its blows. The game's Lerk bites only in the last metre and a half and flaps on until then: it shot past,
-- turned and came again (both sg_siege2k4, 2026-12-29).
-- Here, as soon as a blow from where it is meets the structure, it stays and looks at that point; a Lerk brakes. Close to
-- a structure in plain sight a Lerk stops flapping, comes down and walks the rest. As long as no blow gets there both go
-- on as before.
local F = SiegeXFieldBots
if not Server or not F or not BotMotion or not BotMotion.OnGenerateMove or not PlayerBot or not PlayerBot.GenerateMove then return end

-- reach: a little under the weapon's own (Gore.lua 1.7, and 0.9 more looking down; LerkBite.lua 1.5).
local kKinds = {
    { class = "Onos", weapon = "Gore", reach = 1.6, down = 0.9, look = 0.25, setting = "botOnosGore", verb = "gores" },
    { class = "Lerk", weapon = "LerkBite", reach = 1.4, down = 0, look = 0.1, setting = "botLerkBite", verb = "bites", flies = true },
}
local kHeights = { 1, 0.5, 1.6, 2.2 }   -- metres over the structure's foot that are tried after its own aim point
local kSides = { 0.6, -0.6, 1.1, -1.1 } -- metres beside its middle, for an Onos on a ledge of a Command Station
local kNoCharge = 9                     -- an Onos this near to the structure it goes for does not charge, it would slide on
local kLand = 6                         -- a Lerk this near to the aim point stops flapping
local kNoJump = 3                       -- seconds after its last blow could land that an Onos does not jump
local kKeep = 0.6                       -- seconds the target is remembered when the view is let go for a moment
local kSlow = 1.5                       -- metres a second; a Lerk faster than that brakes

local function kindOf(player)
    for _, kind in ipairs(kKinds) do
        if player:isa(kind.class) then return kSiegeConfig[kind.setting] ~= false and kind or nil end
    end
end

-- The enemy structure it looks at: the brain has set the view to that one's aim point.
local function structureAt(player, view)
    local best, bestDistance
    for _, ent in ipairs(GetEntitiesWithMixinForTeamWithinRange("Construct", GetEnemyTeamNumber(player:GetTeamNumber()), player:GetOrigin(), 10)) do
        if ent:GetIsAlive() and ent.GetEngagementPoint then
            local distance = (ent:GetEngagementPoint() - view):GetLength()
            if distance < 0.2 and (not best or distance < bestDistance) then best, bestDistance = ent, distance end
        end
    end
    return best
end

-- For the log: what came of an Onos's blows at a structure, told once it has struck none for a while or is dead.
local kQuiet = 4
local bouts, looked = {}, 0
local function strength(ent) return math.floor((ent.GetHealth and ent:GetHealth() or 0) + (ent.GetArmor and ent:GetArmor() or 0) + 0.5) end
local function tell(bout)
    local ent = Shared.GetEntity(bout.id)
    local left = ent and ent.GetIsAlive and ent:GetIsAlive() and strength(ent)
    F.note(string.format("aliens: %s struck at the %s for %d s: %d of %d blows landed%s, its health and armour went from %d to %s", bout.name, bout.what,
        math.floor(bout.last - bout.from + 0.5), bout.landed, bout.blows, bout.other and string.format(" (%d hit something else: %s)", bout.other, bout.otherWhat) or "", bout.before, left and tostring(left) or "nothing"))
end
local function tellOld(now)
    if now >= looked and now - looked < 1 then return end
    looked = now
    for id, bout in pairs(bouts) do
        if now < bout.last or now - bout.last > kQuiet then bouts[id] = nil tell(bout) end
    end
end
local function struck(player, before, target)
    local now, id = Shared.GetTime(), player:GetId()
    local bout = bouts[id]
    if target and target.GetClassName and HasMixin(target, "Construct") and not target:isa("MAC") and not target:isa("ARC") and target:GetTeamNumber() ~= player:GetTeamNumber() then
        if bout and bout.id ~= target:GetId() then bouts[id] = nil tell(bout) bout = nil end
        if not bout then
            bout = { id = target:GetId(), what = target:GetClassName(), name = player:GetName(), from = now, before = before or strength(target), landed = 0, blows = 0 }
            bouts[id] = bout
        end
        bout.landed = bout.landed + 1
    end
    if bout then
        bout.last, bout.blows = now, bout.blows + 1
        if target and target:GetId() ~= bout.id then
            bout.other = (bout.other or 0) + 1
            local what = (target:GetTeamNumber() == player:GetTeamNumber() and "own " or "") .. target:GetClassName()
            if not bout.otherWhat then bout.otherWhat = what
            elseif not string.find(bout.otherWhat, what, 1, true) then bout.otherWhat = bout.otherWhat .. ", " .. what end
        end
    end
end
-- A blow of the game's ends at the first body in front, a teammate's too, and does nothing then. Two Onos bots at one
-- Command Station stood in each other's way: of the second one's 23 blows one landed (sg_descent, 2026-12-30). A blow of
-- a bot that stands in reach of its structure goes past teammates; its reach and all else stay the game's.
local function pastMates(attack, weapon, player, ...)
    local stock = AttackMeleeCapsule
    local team = player:GetTeamNumber()
    local function filter(ent)
        return ent ~= nil and (ent == player or ent == weapon or ent:isa("Player") and ent:GetTeamNumber() == team)
    end
    AttackMeleeCapsule = function(w, p, damage, range, coords, alt, given, ...)
        return stock(w, p, damage, range, coords, alt, given or filter, ...)
    end
    local results = { pcall(attack, weapon, player, ...) }
    AttackMeleeCapsule = stock
    if not results[1] then error(results[2], 0) end
    return results[2], results[3], results[4]
end
if rawget(_G, "Gore") and Gore.Attack then
    local stockAttack = Gore.Attack
    function Gore:Attack(player, ...)
        local at = player and F.alien(player) and player.sxFacing and Shared.GetEntity(player.sxFacing)
        local before = at and strength(at)
        local met, now = at and player.sxInReach, Shared.GetTime()
        local hit, point, target
        if met and met.id == at:GetId() and now >= met.at and now - met.at < kKeep and rawget(_G, "AttackMeleeCapsule") then
            hit, point, target = pastMates(stockAttack, self, player, ...)
        else hit, point, target = stockAttack(self, player, ...) end
        if player and F.alien(player) then pcall(struck, player, target and at == target and before or nil, target) end
        return hit, point, target
    end
end

-- A MAC that repairs the structure, or a marine, comes and goes in front of it. The Onos stays all the same and strikes
-- what is there: when that counted as out of reach it ran on, jumped, and came to stand on top of the Command Station and
-- struck little (sg_bumrush, 2026-12-30).
local kPassing = { "Player", "MAC", "ARC", "Weapon", "Drifter", "Babbler" }
local function passes(player, target)
    return function(ent)
        if ent == nil or ent == target then return false end
        if ent == player then return true end
        for _, class in ipairs(kPassing) do
            if ent:isa(class) then return true end
        end
        return false
    end
end
local function meets(player, eye, target, point, length)
    local way = point - eye
    if way:GetLength() < 0.05 then return false end
    way = way:GetUnit()
    local trace = Shared.TraceRay(eye, eye + way * length(way), CollisionRep.Damage, PhysicsMask.Melee, passes(player, target))
    return trace.entity == target, trace.entity
end

-- Where to look from here to hit it, or nil when no blow gets there.
local function aimAt(player, kind, target)
    local eye, foot, view = player:GetEyePos(), target:GetOrigin(), target:GetEngagementPoint()
    local function length(way) return kind.reach + math.max(0, -way.y) * kind.down end
    if meets(player, eye, target, view, length) then return view end
    for _, height in ipairs(kHeights) do
        local point = foot + Vector(0, height, 0)
        if meets(player, eye, target, point, length) then return point end
    end
    if kind.flies then return end
    local flat = Vector(foot.x - eye.x, 0, foot.z - eye.z)
    local far = flat:GetLength()
    if far > 4.5 then return end
    if far < 0.05 then
        flat = player:GetViewCoords().zAxis
        flat = Vector(flat.x, 0, flat.z)
        if flat:GetLength() < 0.05 then return end
    end
    flat = flat:GetUnit()
    if far >= 0.05 then
        for _, side in ipairs(kSides) do
            for _, height in ipairs(kHeights) do
                local point = foot + Vector(flat.z * side, height, -flat.x * side)
                if meets(player, eye, target, point, length) then return point end
            end
        end
    end
    -- On top of it: down before its feet, with all of the weapon's reach.
    local point = eye + Vector(flat.x * 0.4, -2.5, flat.z * 0.4)
    if meets(player, eye, target, point, function(way) return length(way) + 0.1 end) then return point end
end

-- Does it go for an enemy structure close by?
local function comesUp(motion, player)
    local goal = motion.desiredMoveTarget
    if not goal or (goal - player:GetOrigin()):GetLength() > kNoCharge then return false end
    local now, last = Shared.GetTime(), motion.sxComes
    if not last or now < last.at or now - last.at >= 0.25 then
        last = { at = now, yes = false }
        for _, ent in ipairs(GetEntitiesWithMixinForTeamWithinRange("Construct", GetEnemyTeamNumber(player:GetTeamNumber()), goal, 3)) do
            last.yes = last.yes or ent:GetIsAlive()
        end
        motion.sxComes = last
    end
    return last.yes
end

-- The point it hits from here; and whether a Lerk should come down.
local function look(motion, player)
    if not F.alien(player) then return end
    local kind = kindOf(player)
    local weapon = kind and player:GetActiveWeapon()
    if not weapon or not weapon:isa(kind.weapon) then return end

    local now, last, view = Shared.GetTime(), motion.sxAt, motion.desiredViewTarget
    if last and (now < last.seen or now - last.seen > kKeep) then last = nil end

    local target
    if view then
        if last and (last.view - view):GetLength() <= 0.2 then target = Shared.GetEntity(last.id)
        elseif last and last.aim and (last.aim - view):GetLength() <= 0.2 then target = Shared.GetEntity(last.id)
        else target = structureAt(player, view) end
    elseif last and kind.flies then
        target = Shared.GetEntity(last.id)
    end
    if not target or not target.GetIsAlive or not target:GetIsAlive() then motion.sxAt = nil return end

    -- A Lerk that is flying away from a shotgun still looks at what it was biting.
    local goal = motion.desiredMoveTarget
    if kind.flies and goal and (goal - target:GetOrigin()):GetLengthXZ() > 6 then return end

    if not last or last.id ~= target:GetId() then last = { id = target:GetId(), at = -1000 } end
    last.view = target:GetEngagementPoint()
    if view then last.seen = now end
    if now - last.at >= kind.look then
        last.at, last.aim, last.land = now, aimAt(player, kind, target), false
        if kind.flies and not last.aim then
            local eye, to = player:GetEyePos(), last.view - player:GetEyePos()
            last.land = to:GetLength() <= kLand and to.y < 1.5 and meets(player, eye, target, last.view, function() return kLand + 1 end)
        end
        if last.aim and motion.sxAtNoted ~= last.id then
            motion.sxAtNoted = last.id
            local at = player:GetOrigin()
            F.note(string.format("aliens: %s (%s) stands at %.1f %.1f %.1f and %s the %s", player:GetName(), kind.class, at.x, at.y, at.z, kind.verb, target:GetClassName()))
        end
    end
    motion.sxAt = last
    player.sxFacing = last.id
    if last.aim then player.sxInReach = { id = last.id, at = now } end     -- PushTarget.lua leaves it its target
    -- Out of reach for a moment: no jump, or it lands on top.
    local met = player.sxInReach
    local near = not kind.flies and not last.aim and met and met.id == last.id and now >= met.at and now - met.at < kNoJump
    if near and motion.sxLostNoted ~= last.id then
        motion.sxLostNoted = last.id
        local at, _, by = player:GetOrigin(), meets(player, player:GetEyePos(), target, last.view, function() return 4 end)
        F.note(string.format("aliens: %s at %.1f %.1f %.1f no longer reaches the %s, %s", player:GetName(), at.x, at.y, at.z, target:GetClassName(),
            by == target and "it is too far off" or by and "a " .. by:GetClassName() .. " is in the way" or "nothing in the way"))
    end
    return last.aim, last.land or near, kind
end

local stockMove = BotMotion.OnGenerateMove
function BotMotion:OnGenerateMove(player, ...)
    pcall(tellOld, Shared.GetTime())
    local ok, aim, land, kind = pcall(look, self, player)
    if not ok then aim, land = nil, nil end
    self.sxHold = aim and kind or nil
    self.sxLand = land or nil
    if not aim then return stockMove(self, player, ...) end

    -- For this move only: the goal itself stays, or the way there would be looked for anew with every move.
    local goal, direction, view = self.desiredMoveTarget, self.desiredMoveDirection, self.desiredViewTarget
    self.desiredMoveTarget, self.desiredMoveDirection, self.desiredViewTarget = nil, nil, aim
    self.unstuckUntil, self.lastStuckPos, self.lastStuckTime, self.lastFlyingPos = 0, nil, nil, nil
    local results = { pcall(stockMove, self, player, ...) }
    self.desiredMoveTarget, self.desiredViewTarget = goal, view
    if not goal then self.desiredMoveDirection = direction end
    if not results[1] then error(results[2], 0) end

    -- Brake: after a charge an Onos slides on for 2 m.
    local velocity = player:GetVelocity()
    local flat = Vector(velocity.x, 0, velocity.z)
    if flat:GetLength() > kSlow then results[3] = flat:GetUnit() * -1 end
    if kind.flies then
        -- The brain bites only when it reckons itself near enough.
        self.sxBite = player:GetViewCoords().zAxis:DotProduct((aim - player:GetEyePos()):GetUnit()) > 0.9
    end
    return unpack(results, 2, 4)
end

-- No charge while an Onos stands there: it would run forward whatever its move says. No flapping for a Lerk.
local stockGenerate = PlayerBot.GenerateMove
function PlayerBot:GenerateMove(...)
    local move = stockGenerate(self, ...)
    local motion = move and self.GetMotion and self:GetMotion()
    if not motion then return move end
    local hold, land, bite = motion.sxHold, motion.sxLand, motion.sxBite
    motion.sxHold, motion.sxLand, motion.sxBite = nil, nil, nil
    if hold then
        move.commands = bit.band(move.commands, bit.bnot(bit.bor(Move.MovementModifier, Move.Jump)))
        -- It stands, whatever the other files make of that. Sidestep.lua took an Onos 2.7 m from the middle of a
        -- Command Station for stuck after a second and walked it aside, up onto the station (sg_bumrush, 2026-12-30).
        local player = self:GetPlayer()
        local velocity = player:GetVelocity()
        local flat = Vector(velocity.x, 0, velocity.z)
        if flat:GetLength() > kSlow then
            local yaw = move.yaw + player:GetBaseViewAngles().yaw
            local forward = Vector(math.sin(yaw), 0, math.cos(yaw))
            local back = flat:GetUnit() * -1
            move.move = Vector(back:DotProduct(forward:CrossProduct(Vector(0, -1, 0))), 0, back:DotProduct(forward))
        else move.move = Vector(0, 0, 0) end
        if bite then move.commands = bit.bor(move.commands, Move.PrimaryAttack) end
    elseif land then
        move.commands = bit.band(move.commands, bit.bnot(Move.Jump))
    end
    if not hold and bit.band(move.commands, Move.MovementModifier) ~= 0 then
        local player = self:GetPlayer()
        if player and F.alien(player) and player:isa("Onos") and kSiegeConfig.botOnosGore ~= false and comesUp(motion, player) then
            move.commands = bit.band(move.commands, bit.bnot(Move.MovementModifier))
        end
    end
    return move
end
