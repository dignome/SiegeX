local F = SiegeXFieldBots
if not Server or not PlayerBot or not PlayerBot.GenerateMove then
    return
end

local kSampleInterval = 0.25    -- seconds between two looks at where the bot is
local kStuckTime = 1.0          -- seconds without getting anywhere
local kStuckDistance = 0.5      -- metres: less than this in kStuckTime is "not getting anywhere"
local kMinTargetDistance = 2.5  -- metres: nearer to its goal than this, standing still is what it wants
local kStepTime = 1.0           -- seconds of walking sideways
local kAgainTime = 4            -- stuck again within this many seconds: the other side
local kProbe = 2.0              -- metres looked at to either side for room

local function GetFlat(vector)

    local flat = Vector(vector.x, 0, vector.z)
    local length = flat:GetLength()
    if length < 0.01 then
        return nil
    end

    return flat * (1 / length)

end

-- How far it is free to one side, up to kProbe, at chest height.
local function GetRoom(player, side)

    local from = player:GetOrigin() + Vector(0, 0.8, 0)
    local trace = Shared.TraceRay(from, from + side * kProbe, CollisionRep.Move, PhysicsMask.AllButPCsAndRagdolls,
        EntityFilterOneAndIsa(player, "Babbler"))

    return trace.fraction * kProbe

end

-- Is there floor to step onto on that side? Looked for kFloorSide metres to the side, from knee
-- height down to kFloorDrop under the feet. Without this a bot held up on a staircase or a
-- walkway with open sides stepped off it (sg_siege2k4, Lava Room: both sides equally free, so it
-- always went right, off the spiral stairs).
local kFloorSide = 1.2
local kFloorDrop = 0.9

local function GetHasFloor(player, side, distance)

    local from = player:GetOrigin() + side * (distance or kFloorSide) + Vector(0, 0.5, 0)
    local trace = Shared.TraceRay(from, from - Vector(0, 0.5 + kFloorDrop, 0), CollisionRep.Move, PhysicsMask.AllButPCsAndRagdolls,
        EntityFilterOneAndIsa(player, "Babbler"))

    return trace.fraction < 1

end

local function Update(bot, player, move)

    local now = Shared.GetTime()
    local state = bot.siegeSidestep
    if not state or state.playerId ~= player:GetId() then
        state = { playerId = player:GetId(), samples = { } }
        bot.siegeSidestep = state
    end

    local yielding = bot.siegeOnosYield and bot.siegeOnosYield.playerId == player:GetId()
        and (bot.siegeOnosYield.yieldUntil or 0) > now
    if not bot:GetMotion().desiredMoveTarget then
        state.stepUntil, state.samples = nil, {}
        return
    end
    if yielding then
        state.samples = { }
        state.stepUntil = nil
        return
    end

    -- Stands on purpose, before a passage it does not fit through (CrouchSpots.lua), or striking a structure (AtStructure.lua).
    local stands, met = bot:GetMotion().sxStands, player.sxInReach
    if stands and now >= stands and now - stands < 0.3 or met and now >= met.at and now - met.at < 0.6 then
        state.samples = { }
        state.stepUntil = nil
        return
    end

    local origin = player:GetOrigin()

    local function SetMove(direction)

        -- The same arithmetic the bot's own move uses: the direction, seen from where it looks.
        local yaw = move.yaw + player:GetBaseViewAngles().yaw
        local forward = Vector(math.sin(yaw), 0, math.cos(yaw))
        local right = forward:CrossProduct(Vector(0, -1, 0))

        move.move = GetNormalizedVector(Vector(direction:DotProduct(right), 0, direction:DotProduct(forward)))

    end

    if state.stepUntil then

        if now < state.stepUntil then
            SetMove(state.stepDirection)
            return
        end

        state.stepUntil = nil
        state.samples = { }

    end

    -- Does it want to go somewhere?
    local motion = bot:GetMotion()
    local target = motion and motion.desiredMoveTarget
    if not target or (target - origin):GetLengthXZ() < kMinTargetDistance then
        state.samples = { }
        return
    end

    local samples = state.samples
    if #samples == 0 or now - samples[#samples].time >= kSampleInterval then
        table.insert(samples, { time = now, origin = Vector(origin) })
    end
    while #samples > 0 and now - samples[1].time > kStuckTime + kSampleInterval do
        table.remove(samples, 1)
    end

    local oldest = samples[1]
    if not oldest or now - oldest.time < kStuckTime or (origin - oldest.origin):GetLengthXZ() >= kStuckDistance then
        return
    end

    local forward = (motion.currMoveDir and GetFlat(motion.currMoveDir)) or GetFlat(target - origin)
    if not forward then
        return
    end

    local right = forward:CrossProduct(Vector(0, -1, 0))

    -- The side with more room; the other one if the last step did not help.
    local sign
    if state.lastStepTime and now - state.lastStepTime < kAgainTime and state.lastSign then
        sign = -state.lastSign
    else
        sign = GetRoom(player, right) >= GetRoom(player, right * -1) and 1 or -1
    end

    -- Never off an edge: a side without floor is not taken; with none on either side the bot
    -- hops forwards instead (a step or lip it does not get up is the usual cause there).
    if not GetHasFloor(player, right * sign) then
        if GetHasFloor(player, right * -sign) then
            sign = -sign
        else
            state.samples = { }
            if player:GetIsOnGround() and not player:isa("Exo") then
                move.commands = AddMoveCommand(move.commands, Move.Jump)
            end
            return
        end
    end

    state.lastSign = sign
    state.lastStepTime = now
    state.stepUntil = now + kStepTime
    state.stepDirection = GetNormalizedVector(right * sign + forward * 0.35)
    state.samples = { }

    SetMove(state.stepDirection)

end

-- Walking bots keep off edges (2026-12-11, from the trace of sg_siege2k4's Lava Room stairs).
--
-- The path a bot follows never leads over a drop (the pathing mesh joins floors at most 0.9 m
-- apart), but the bot does not keep to it exactly: it cuts the inside of a turn at a run, and a
-- sidestep or the stock "stuck" walk (BotMotion, unstuckUntil) sends it off sideways or at
-- random. On stairs and walkways with open sides that walked marines over the edge, again and
-- again. So an edge works like a rail that only bots feel: a walking bot on the ground that is
-- about to move where, kLedgeAhead metres on, there is no floor within kLedgeDrop under its feet
-- is turned along the edge instead (the nearest direction to either side that has floor), or
-- stands still for that move if there is none; it does not jump there, and a sidestep ends.
-- Players are not touched. Not for Skulk, Lerk, Fade or Jetpack. botLedgeGuard = false in
-- sg_Config.lua switches it off.
local kLedgeAhead = 0.7
local kLedgeDrop = 1.3
local kLedgeTurns = { 35, -35, 70, -70, 105, -105 }     -- degrees tried, nearest first

-- lift: how far over the feet the look down starts (more for a look further on, so that stairs
-- going up are not taken for "no floor").
-- Reuse only negative ledge probes for nearly identical stationary moves.
-- Never trust a cached positive when stepping off a moving floor.
local misses=setmetatable({},{__mode="k"})
local function GetHasFloorAhead(player, direction, distance, lift, slot)

    lift = lift or 0.5
    local from = player:GetOrigin() + direction * (distance or kLedgeAhead) + Vector(0, lift, 0)
    local cache,now
    if slot then
        now=Shared.GetTime()
        cache=misses[player]
        if not cache then cache={} misses[player]=cache end
        local old=cache[slot]
        if old and now>=old.at and now-old.at<.08 and (from-old.from):GetLength()<.025 then return false end
    end
    local trace = Shared.TraceRay(from, from - Vector(0, lift + kLedgeDrop, 0), CollisionRep.Move, PhysicsMask.AllButPCsAndRagdolls,
        EntityFilterOneAndIsa(player, "Babbler"))

    if cache then cache[slot]=trace.fraction>=1 and {from=from,at=now} or nil end
    return trace.fraction < 1

end

local function GuardLedge(bot, player, move)

    if kSiegeConfig.botLedgeGuard == false then
        return
    end

    if not (player:isa("Marine") or player:isa("Exo") or player:isa("Onos") or player:isa("Gorge")) or player:isa("JetpackMarine") then
        return
    end

    if player.GetIsOnGround and not player:GetIsOnGround() then
        return
    end

    local x, z = move.move.x, move.move.z
    if x ~= x or z ~= z or (x == 0 and z == 0) then     -- nothing pressed (or the stock code's NaN)
        return
    end

    local yaw = move.yaw + player:GetBaseViewAngles().yaw
    local forward = Vector(math.sin(yaw), 0, math.cos(yaw))
    local right = forward:CrossProduct(Vector(0, -1, 0))
    local direction = GetFlat(right * x + forward * z)
    if not direction then
        return
    end

    if GetHasFloorAhead(player, direction) then

        -- A jump carries further than a step: none unless there is floor 1.5 m and 2.3 m on too
        -- (the stock stuck-walk jumps in a random direction; on the stairs that was over the side).
        if bit.band(move.commands, Move.Jump) ~= 0
            and not (GetHasFloorAhead(player, direction, 1.5, 1.5) and GetHasFloorAhead(player, direction, 2.3, 1.5)) then
            move.commands = RemoveMoveCommand(move.commands, Move.Jump)
            bot.siegeLedgeTime = Shared.GetTime()
        end

        return

    end

    move.commands = RemoveMoveCommand(move.commands, Move.Jump)

    local state = bot.siegeSidestep
    if state and state.stepUntil then
        state.stepUntil = nil
        state.samples = { }
    end

    bot.siegeLedgeTime = Shared.GetTime()       -- for sg_BotTrace.lua

    for _, degrees in ipairs(kLedgeTurns) do

        local angle = math.rad(degrees)
        local cos, sin = math.cos(angle), math.sin(angle)
        local turned = Vector(direction.x * cos - direction.z * sin, 0, direction.x * sin + direction.z * cos)

        if GetHasFloorAhead(player, turned,nil,nil,degrees) then
            move.move = GetNormalizedVector(Vector(turned:DotProduct(right), 0, turned:DotProduct(forward)))
            return
        end

    end

    move.move = Vector(0, 0, 0)

end

-- Down from a building. A finished power node takes the place of its low socket and can lift the bot that built it on
-- top (sg_siege2k4, Southeast Hall, 2026-12-29). Every step from there is a drop, so the ledge guard held him for a
-- minute, until he was respawned. A marine who stands on a building, gets nowhere and has the floor within kOffDrop
-- under him on some side steps off to that side; marines take no harm from it. Real ledges are not touched: there he
-- stands on the map. The same for an Onos or Gorge, which the ledge guard holds too (Front Door Approach, an Onos in the
-- middle of the fight for half a minute). botStepOff = false in sg_Config.lua switches it off.
local kOffWatch, kOffStill = 2, 1               -- seconds in which he came no further than so many metres
local kOffLow, kOffDrop = 1, 3.5                -- metres down to the floor, at least and at most
local kOffTime, kOffJump = 2.5, 1               -- seconds a try takes; from the second one on he also jumps
local kOffAhead = { 0.7, 1.2, 1.8, 2.5, 3.2 }
local kOffGoal = 3                              -- seconds a goal still counts: in a fight it comes and goes

local function DownFrom(player, from, depth)
    return Shared.TraceRay(from, from - Vector(0, depth, 0), CollisionRep.Move, PhysicsMask.AllButPCsAndRagdolls, EntityFilterOneAndIsa(player, "Babbler"))
end
local function MayStepOff(player) return player:GetTeamNumber() == kTeam1Index or player:isa("Onos") or player:isa("Gorge") end
local function IsBuilding(ent) return ent ~= nil and HasMixin(ent, "Construct") end

-- The side to step off to, the one nearest to where he wants to go. Nil when he can simply walk down, or not at all.
local function SideOff(player, goal)
    local origin = player:GetOrigin()
    local yaw = player:GetBaseViewAngles().yaw
    local want = GetFlat(goal - origin) or Vector(math.sin(yaw), 0, math.cos(yaw))        -- right under him: any side
    local best, bestScore
    for step = 0, 7 do
        local angle = step * math.pi / 4
        local side = Vector(want.x * math.cos(angle) - want.z * math.sin(angle), 0, want.x * math.sin(angle) + want.z * math.cos(angle))
        for _, ahead in ipairs(kOffAhead) do
            local waist = origin + Vector(0, 0.8, 0)
            local wall = Shared.TraceRay(waist, waist + side * (ahead + 0.4), CollisionRep.Move, PhysicsMask.AllButPCsAndRagdolls, EntityFilterOneAndIsa(player, "Babbler"))
            if wall.fraction < 1 then break end
            local floor = DownFrom(player, origin + side * ahead + Vector(0, 0.5, 0), 0.5 + kOffDrop)
            if floor.fraction >= 1 then break end                      -- too deep that way
            if not IsBuilding(floor.entity) then
                if origin.y - floor.endPoint.y < kOffLow then return end
                local score = side:DotProduct(want) - ahead * 0.2
                if not best or score > bestScore then best, bestScore = side, score end
                break
            end
        end
    end
    return best
end

local function StepOff(bot, player, move)
    if kSiegeConfig.botStepOff == false or not MayStepOff(player) then return false end
    local now, origin, state = Shared.GetTime(), player:GetOrigin(), bot.sxOff
    -- An Onos that strikes a structure from up there stands still on purpose (AtStructure.lua).
    local met = player.sxInReach
    if met and now >= met.at and now - met.at < 0.6 then bot.sxOff = nil return false end
    if state and (state.id ~= player:GetId() or now < state.at) then state = nil end

    if state and state.side then
        if now - state.at <= kOffTime and (state.top - origin.y) < 0.6 then
            local yaw = move.yaw + player:GetBaseViewAngles().yaw
            local forward = Vector(math.sin(yaw), 0, math.cos(yaw))
            local right = forward:CrossProduct(Vector(0, -1, 0))
            move.move = GetNormalizedVector(Vector(state.side:DotProduct(right), 0, state.side:DotProduct(forward)))
            move.commands = RemoveMoveCommand(move.commands, Move.Jump)
            if now - state.at > kOffJump then move.commands = AddMoveCommand(move.commands, Move.Jump) end
            return true
        end
        state = nil
    end

    local goal, goalAt = bot.GetMotion and bot:GetMotion().desiredMoveTarget, now
    if goal then goal = Vector(goal) elseif state and state.goal and now - state.goalAt < kOffGoal then goal, goalAt = state.goal, state.goalAt end
    -- A goal beside his feet counts when it is on the floor below.
    if not goal or ((goal - origin):GetLengthXZ() < 1.5 and origin.y - goal.y < kOffLow) or not state or (origin - state.origin):GetLength() > kOffStill then
        bot.sxOff = { id = player:GetId(), at = now, origin = Vector(origin), goal = goal, goalAt = goalAt }
        return false
    end
    state.goal, state.goalAt = goal, goalAt
    if now - state.at < kOffWatch then return false end

    bot.sxOff = { id = player:GetId(), at = now, origin = Vector(origin), goal = goal, goalAt = goalAt }
    if player.GetIsOnGround and not player:GetIsOnGround() then return false end
    local under = DownFrom(player, origin + Vector(0, 0.3, 0), 0.8).entity
    local side = IsBuilding(under) and SideOff(player, goal)
    if not side then return false end
    bot.sxOff.side, bot.sxOff.top = side, origin.y
    F.note(string.format("%s: %s stood on top of the %s at %.1f %.1f %.1f; steps off", player:GetTeamNumber() == kTeam1Index and "marines" or "aliens", player:GetName(), under:GetClassName(), origin.x, origin.y, origin.z))
    return false
end

local stockGenerateMove = PlayerBot.GenerateMove
function PlayerBot:GenerateMove(player)

    local move = stockGenerateMove(self, player)

    local ent = self:GetPlayer()
    local climbing = self.sxClimb and Shared.GetTime() - self.sxClimb < 0.2     -- on a ladder: Walk.lua has it
    if move and not climbing and F.walker(ent) and not ent:isa("Lerk") and ent.GetBaseViewAngles then
        if kSiegeConfig.botSidestep then
            local ok, err = pcall(Update, self, ent, move)
            if not ok and not self.siegeSidestepFailed then
                self.siegeSidestepFailed = true
                Shared.Message("[SiegeX field] sidestep failed " .. tostring(err))
            end
        end
        local ok, off = pcall(StepOff, self, ent, move)
        if kSiegeConfig.botLedgeGuard and not (ok and off) then GuardLedge(self, ent, move) end
    end
    return move
end
