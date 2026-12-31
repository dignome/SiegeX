-- From SiegeX++ (sg_BotPhaseGateWalkIn.lua): a marine bot that has reached its Phase Gate walks into it.
--
-- The stock marine brain sends a bot first to the gate's origin, then (within 7 m, when it is
-- its turn) to a point 1.3 m in front of or behind the gate, and only from there straight in.
-- A structure is a hole in the pathing mesh for its own team, and the path finder takes a point
-- in such a hole for the floor straight under it when there is one: on sg_siege2k4 the base
-- Phase Gate stands on a narrow bridge 7 m over the Marine Tunnel, and the marines that wanted to
-- phase to the front went down the spiral stairs and stood under the gate instead (2026-12-11:
-- most marine bots were not at the front when the front doors opened).
--
-- MoveTargetLevel.lua sends such a bot to floor beside the gate and notes the gate on
-- the bot's motion (siegeGateId, siegeGateTime) for as long as the brain keeps asking for a
-- point at the gate. Here: on the gate's level and within kWalkIn metres of it, when it is the
-- bot's turn, the bot walks straight at the gate. Sidestep.lua's ledge guard (run after
-- this) still keeps it from an edge. botPhaseGateWalkIn = false switches it off.

local F = SiegeXFieldBots
if not Server or not PlayerBot or not PlayerBot.GenerateMove or kSiegeConfig.botPhaseGateWalkIn == false then
    return
end

F.gateWalkIn = 4.5              -- metres (level) from the gate; MoveTargetLevel.lua reads it
local kLevel = 1.5
local kFresh = 0.3              -- seconds the brain's last ask for the gate counts
local kNoteEvery = 30
local lastNote = -math.huge

local function WalkIn(bot, player, move)

    if not player:isa("Marine") or (player.GetIsOnGround and not player:GetIsOnGround()) then
        return
    end

    local motion = bot:GetMotion()
    local now = Shared.GetTime()
    if not motion or not motion.siegeGateId or now - (motion.siegeGateTime or -1) > kFresh then
        return
    end

    local gate = Shared.GetEntity(motion.siegeGateId)
    if not gate or not gate:isa("PhaseGate") or not gate:GetIsAlive() or not gate:GetIsLinked() then
        return
    end

    local toGate = gate:GetOrigin() - player:GetOrigin()
    if math.abs(toGate.y) > kLevel or toGate:GetLengthXZ() > F.gateWalkIn then
        return
    end

    -- One at a time, as the stock brain has it.
    local teamBrain = bot.brain and bot.brain.teamBrain
    if teamBrain and teamBrain.GetIsNextForPGQueue and not teamBrain:GetIsNextForPGQueue(player:GetId()) then
        return
    end

    local direction = GetNormalizedVectorXZ(toGate)
    local yaw = move.yaw + player:GetBaseViewAngles().yaw
    local forward = Vector(math.sin(yaw), 0, math.cos(yaw))
    local right = forward:CrossProduct(Vector(0, -1, 0))

    move.move = GetNormalizedVector(Vector(direction:DotProduct(right), 0, direction:DotProduct(forward)))
    move.commands = RemoveMoveCommand(move.commands, Move.Jump)

    if now - lastNote > kNoteEvery then
        lastNote = now
        F.note(string.format("marines: %s walks into the Phase Gate at %.1f %.1f %.1f from %.1f m",
            player:GetName(), gate:GetOrigin().x, gate:GetOrigin().y, gate:GetOrigin().z, toGate:GetLengthXZ()))
    end

end

local stockGenerateMove = PlayerBot.GenerateMove

function PlayerBot:GenerateMove(player)

    local move = stockGenerateMove(self, player)

    if move then
        local botPlayer = self:GetPlayer()
        if botPlayer and F.walker(botPlayer) then
            pcall(WalkIn, self, botPlayer, move)
        end
    end

    return move

end
