local F = SiegeXFieldBots
if not Server or not PlayerBot or not PlayerBot.GenerateMove then
    return
end

local kSampleInterval = 0.5     -- seconds between two looks at where the Onos is
local kStuckTime = 1.5          -- seconds without getting anywhere
local kStuckDistance = 1.0      -- metres: less than this in kStuckTime is "not getting anywhere"
local kTeammateRange = 3.5      -- metres: a teammate this close ...
local kTeammateAhead = 0.3      -- ... and this much in front (cosine of the angle to where it is going)
local kRetreatHealth = 0.65     -- the stock Onos bot starts its retreat below this share of health

local function GetIsRetreating(bot, onos)

    local brain = bot.brain
    if brain then

        local action = brain.goalAction or brain.lastAction
        local name = action and action.name
        if type(name) == "string" and string.lower(name) == "retreat" then
            return true
        end

    end

    return onos.GetHealthScalar ~= nil and onos:GetHealthScalar() < kRetreatHealth

end

-- A living teammate right in front of the Onos, in the direction it is going.
local function GetTeammateAhead(onos, direction)

    local origin = onos:GetOrigin()

    for _, mate in ipairs(GetEntitiesForTeamWithinRange("Player", onos:GetTeamNumber(), origin, kTeammateRange)) do

        if mate ~= onos and mate:GetIsAlive() then

            local toMate = mate:GetOrigin() - origin
            toMate.y = 0

            local distance = toMate:GetLength()
            if distance > 0.01 and (toMate * (1 / distance)):DotProduct(direction) > kTeammateAhead then
                return mate
            end

        end

    end

    return nil

end

local function GetFlat(vector)

    local flat = Vector(vector.x, 0, vector.z)
    local length = flat:GetLength()
    if length < 0.01 then
        return nil
    end

    return flat * (1 / length)

end

local function Update(bot, onos, move)

    local now = Shared.GetTime()
    local state = bot.siegeOnosYield
    if not state or state.playerId ~= onos:GetId() then
        state = { playerId = onos:GetId(), samples = { } }
        bot.siegeOnosYield = state
    end

    local origin = onos:GetOrigin()

    -- Backing off: walk away from where it wanted to go, without sprinting or jumping.
    if not bot:GetMotion().desiredMoveTarget or not GetIsRetreating(bot, onos) then
        state.samples, state.yieldUntil = {}, nil
        return
    end
    if state.yieldUntil then

        if now >= state.yieldUntil then

            state.yieldUntil = nil
            state.samples = { }

        else

            local backedOff = (origin - state.yieldFrom):GetLengthXZ()
            local limit = kSiegeConfig.botOnosYieldDistance or 6

            if backedOff >= limit then
                move.move = Vector(0, 0, 0)
            else

                -- The same arithmetic the bot's own move uses: the direction, seen from where it looks.
                local yaw = move.yaw + onos:GetBaseViewAngles().yaw
                local forward = Vector(math.sin(yaw), 0, math.cos(yaw))
                local right = forward:CrossProduct(Vector(0, -1, 0))
                local direction = state.yieldDirection

                move.move = GetNormalizedVector(Vector(direction:DotProduct(right), 0, direction:DotProduct(forward)))

            end

            move.commands = RemoveMoveCommand(move.commands, Move.MovementModifier)
            move.commands = RemoveMoveCommand(move.commands, Move.Jump)
            return

        end

    end



    -- Where it has been during the last kStuckTime seconds.
    local samples = state.samples
    if #samples == 0 or now - samples[#samples].time >= kSampleInterval then
        table.insert(samples, { time = now, origin = Vector(origin) })
    end
    while #samples > 0 and now - samples[1].time > kStuckTime + kSampleInterval do
        table.remove(samples, 1)
    end

    local oldest = samples[1]
    if not oldest or now - oldest.time < kStuckTime then
        return
    end

    if (origin - oldest.origin):GetLengthXZ() >= kStuckDistance then
        return
    end

    -- Hardly moved. Is it going somewhere, and is a teammate in the way?
    local motion = bot:GetMotion()
    local target = motion and motion.desiredMoveTarget
    local direction = (motion and motion.currMoveDir and GetFlat(motion.currMoveDir))
        or (target and GetFlat(target - origin))

    if not direction or (target and (target - origin):GetLengthXZ() < 3) then
        return      -- standing where it wanted to be (healing at the hive)
    end

    if not GetTeammateAhead(onos, direction) then
        return
    end

    state.yieldUntil = now + (kSiegeConfig.botOnosYieldTime or 4)
    state.yieldDirection = direction * -1
    state.yieldFrom = Vector(origin)
    state.samples = { }

end

local stockGenerateMove = PlayerBot.GenerateMove
function PlayerBot:GenerateMove(player)

    local move = stockGenerateMove(self, player)

    if kSiegeConfig.botOnosYield and move then

        local onos = self:GetPlayer()
        if F.alien(onos) and onos:isa("Onos") then

            local ok, err = pcall(Update, self, onos, move)
            if not ok and not self.siegeOnosYieldFailed then
                self.siegeOnosYieldFailed = true
                Shared.Message("Siege Onos give-way failed for a bot: " .. tostring(err))
            end

        end

    end

    return move

end
