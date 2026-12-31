-- Once the siege doors are open the fighters go for the siege room or the marines' Command Station, and for nothing else.
-- Markers alone do not do it. A brain walks to one only when nothing it knows of within 50 m can be attacked, and not
-- while an older goal is still valid. On sg_cave the Onos spent the last three minutes at a front the marines had long
-- lost, on Extractors that were put down again and again, and none came near the siege room.
--   * One more action in each brain, under every other one but over all standing goals: walk to the goal Siege.lua has
--     for this bot (siege room squad, Command Station, or a hive in danger).
--   * Its attack action does not count while the target is off the way: buildings elsewhere, marines further off than
--     they need to be fought. At the goal everything is fair game.
-- Retreating and evolving come first, as ever. Gorges are left alone, they have their own work.
local A = SiegeXAlienBots
if not Server or kSiegeConfig.botAlienAssault == false then return end

local kAtGoal = 25              -- metres round the goal in which everything is attacked
local kThreat, kFight = 15, 22  -- a marine, a sentry or an ARC this near is fought on the way; the second while in combat
local kTouch = 4                -- whatever this near may be in the way
local kHome, kHomeReach = 25, 45    -- marines at an own hive are fought by those who are near
local kStand, kArrive = 4, 10
local kLook = 1.5               -- seconds between looks for a reason to retreat or evolve
local kFirst = { retreat = true, evolve = true }
local kTables = { "kSkulkBrainActions", "kLerkBrainActions", "kFadeBrainActions", "kOnosBrainActions", "kProwlerBrainActions", "kVokexBrainActions" }
local kNone = { name = "siegex_assault", weight = 0, perform = function() end }

local function goalOf(bot, player)
    if not A.siegeGoal or not player or player.isHallucination or not player:GetIsAlive() or player:GetTeamNumber() ~= kTeam2Index then return end
    if player:isa("Commander") or player:isa("Embryo") or A.practice(player) then return end
    if TEHBotHasHumanOrder and TEHBotHasHumanOrder(bot) then return end
    return A.siegeGoal(bot)
end

-- Something his brain should do first: then that is made its goal and the assault waits.
local function busy(bot, brain, player)
    local goal = brain.goalAction
    if goal and kFirst[string.lower(goal.name or "")] then return true end
    local now = Shared.GetTime()
    if bot.sxAssaultLook and now < bot.sxAssaultLook and bot.sxAssaultLook - now <= kLook then return false end
    bot.sxAssaultLook = now + kLook
    for _, objective in ipairs(brain.GetObjectiveActions and brain:GetObjectiveActions() or {}) do
        local action = objective(bot, brain, player)
        if action and action.weight and action.weight > 0 and kFirst[string.lower(action.name or "")] then
            brain.goalAction = action
            return true
        end
    end
    return false
end

local function perform(move, bot, brain, player, action)
    local motion, goal = bot:GetMotion(), action.goal
    local origin = player:GetOrigin()
    brain.goalAction = nil          -- whatever it was at before is looked at afresh afterwards
    brain.teamBrain:UnassignBot(bot)
    motion:SetDesiredViewTarget(nil)
    if (origin - goal.point):GetLengthXZ() <= kStand and math.abs(origin.y - goal.point.y) < 3 then
        motion:SetDesiredMoveTarget(nil)
        return
    end
    local walk = brain.sxMove           -- MoveOf.lua; known since busy() has looked at the objectives
    if walk then return walk(origin, goal.point, bot, brain, move) end
    if type(HandleAlienTunnelMove) == "function" then
        local wait, _, target = HandleAlienTunnelMove(origin, goal.point, bot, brain, move)
        if not wait and target then motion:SetDesiredMoveTarget(target) end
        return
    end
    motion:SetDesiredMoveTarget(goal.point)
end

local function assault(bot, brain, player)
    local goal = goalOf(bot, player)
    if not goal or busy(bot, brain, player) then return kNone end
    -- At the Command Station the brain goes on by itself: it is attacked like anything else there.
    if goal.station and (player:GetOrigin() - goal.point):GetLength() <= kArrive then return kNone end
    return { name = "siegex_assault", weight = 0.01, goal = goal, perform = perform }
end

local function offTheWay(bot, player, memory)
    local goal = goalOf(bot, player)
    if not goal then return false end
    local target = memory.entId and Shared.GetEntity(memory.entId)
    local at = target and target.GetOrigin and target:GetOrigin() or memory.lastSeenPos
    if not at then return false end
    local distance = (player:GetOrigin() - at):GetLength()
    if distance <= kTouch or (at - goal.point):GetLength() <= kAtGoal then return false end
    if target and (target:isa("Player") or target:isa("Sentry") or target:isa("ARC")) then
        if distance <= (player.GetIsInCombat and player:GetIsInCombat() and kFight or kThreat) then return false end
        if distance <= kHomeReach and target:isa("Player") then
            for _, hive in ipairs(GetEntitiesForTeam("Hive", kTeam2Index)) do
                if hive:GetIsAlive() and (hive:GetOrigin() - at):GetLength() <= kHome then return false end
            end
        end
    end
    return true
end

-- Loaded once the round runs: every brain's list is there, with all that others have added to it.
SiegeXAlienAssaultIn = SiegeXAlienAssaultIn or {}
for _, name in ipairs(kTables) do
    local actions = rawget(_G, name)
    if type(actions) == "table" and not SiegeXAlienAssaultIn[name] then
        SiegeXAlienAssaultIn[name] = true
        for i, evaluate in ipairs(actions) do
            actions[i] = function(bot, brain, player, ...)
                local action = evaluate(bot, brain, player, ...)
                local memory = action and action.weight and action.weight > 0 and action.bestMem
                if memory and offTheWay(bot, player or bot:GetPlayer(), memory) then
                    return { name = action.name, weight = 0, perform = function() end }
                end
                return action
            end
        end
        actions[#actions + 1] = assault
    end
end
