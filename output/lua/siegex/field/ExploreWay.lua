-- A marine bot with nothing to do "explores": the game picks a room beside the one he is in and has him walk there,
-- without asking whether a way leads there. With the siege doors shut that can be the siege room: on sg_bumrush
-- (2026-12-30) an Exo walked at the wall of the base from 6:03 to the end of the round. Here such a room is dropped.
-- He goes to the front position when he can get there, otherwise the game picks another room.
local F = SiegeXFieldBots
if not Server or not F or not F.goes or kSiegeConfig.botExploreWay == false then return end

local kAsk = 2              -- seconds between two looks at the way
local kAtFront = 45         -- seconds he keeps to the front before he looks round again
local kNear = 5             -- metres from it that will do

-- Explore points can hang in the air.
local function onFloor(point)
    local trace = Shared.TraceRay(point + Vector(0, 0.5, 0), point - Vector(0, 12, 0), CollisionRep.Move, PhysicsMask.Movement, EntityFilterAll())
    return trace.fraction > 0 and trace.fraction < 1 and trace.endPoint or point
end

local function toFront(bot, player, spot)
    local motion = bot:GetMotion()
    if (spot - player:GetOrigin()):GetLengthXZ() < kNear and math.abs(spot.y - player:GetOrigin().y) < 2.5 then
        motion:SetDesiredMoveTarget(nil)
    else motion:SetDesiredMoveTarget(spot) end
end

local function frontSpot()
    local _, siege, sudden
    if SiegeXBotPhase then _, siege, sudden = SiegeXBotPhase(GetGamerules()) end
    return not siege and not sudden and SiegeXMarineFrontSpot and SiegeXMarineFrontSpot() or nil
end

-- True when the game's own walk to the room is to be left out this time.
local function redirect(bot, brain, player)
    local now, goal = Shared.GetTime(), brain.exploreTargetPos
    local state = brain.sxExplore
    if not state or state.id ~= player:GetId() or now < state.at then
        state = { id = player:GetId(), at = now, asked = -100 }
        brain.sxExplore = state
    end
    if state.front and now < state.front then
        local spot = frontSpot()
        if spot then
            if now - state.asked > kAsk then
                state.asked = now
                if F.goes(player, spot) == false then state.front = nil end
            end
            if state.front then toFront(bot, player, spot) return true end
        end
        state.front = nil
    end
    if not goal then return false end
    if state.goal == goal and now - state.asked <= kAsk then return false end
    state.goal, state.asked = goal, now
    if F.goes(player, onFloor(goal)) ~= false then return false end
    local room, spot = tostring(brain.exploreTarget), frontSpot()
    local front = spot and F.goes(player, spot)
    if now - (state.noted or -100) > 20 then
        state.noted = now
        F.note(string.format("marines: %s has no way to %s; %s", player:GetName(), room, front and "goes to the front" or "looks for another room"))
    end
    if front then
        state.front = now + kAtFront
        toFront(bot, player, spot)
    else
        -- Counts as seen, so that the game takes another one next.
        if brain.AddVisitedLocation and brain.exploreTarget then brain:AddVisitedLocation(brain.exploreTarget) end
        brain.exploreTargetPos = nil
        bot:GetMotion():SetDesiredMoveTarget(nil)
    end
    return true
end

local failed = false
local function wrap(evaluate)
    return function(bot, brain, player, ...)
        local goal = evaluate(bot, brain, player, ...)
        if type(goal) ~= "table" or goal.name ~= "explore" or not goal.perform then return goal end
        local perform = goal.perform
        goal.perform = function(move, b, br, p, ...)
            if not failed and p and (p:isa("Exo") or p:isa("Marine") and not p:isa("JetpackMarine")) and F.walker(p) then
                local ok, done = pcall(redirect, b, br, p)
                if not ok then
                    failed = true
                    Shared.Message("[SiegeX] Exploring bots are left to the game: " .. tostring(done))
                elseif done then return end
            end
            return perform(move, b, br, p, ...)
        end
        return goal
    end
end

for _, name in ipairs({ "kMarineBrainObjectiveActions", "kExoBrainObjectives" }) do
    local list = rawget(_G, name)
    for i, evaluate in ipairs(list or {}) do
        if type(evaluate) == "function" then list[i] = wrap(evaluate) end
    end
end
