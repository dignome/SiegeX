-- How Lerk bots fight players. TEH brings its own copy of the Lerk's brain and aim, older than the game's:
--   * its hit chances are a third to a half of the game's: at the lowest skill 15 % for bites and spikes, not 40 and 46;
--   * it lets a Lerk rise to 24 m in a fight, where it hits little and never comes down to bite. The game: about 2 m;
--   * with a shotgun near, a Lerk is to keep 16 m away and shoot on. A slip in the old code sends it all the way back
--     along its path instead, to the hive.
-- Each has a setting, bots.lerk... in SiegeX.json; 0 leaves that one as the game or TEH has it.
local F = SiegeXFieldBots
if not Server or not F or not PlayerBot or not PlayerBot.GenerateMove then return end

local function setting(name) return tonumber(kSiegeConfig[name]) or 0 end
local function isLerk(player) return player and player.isa and player:isa("Lerk") and F.alien(player) end

-- Aim. The setting is the hit chance at the lowest skill level; it rises with the server's skill as the game's own does.
local kAims = {
    LerkBite = { setting = "botLerkBiteAim", rise = { 0, 2, 9, 12, 16, 19, 21, 21 } },
    LerkSpikes = { setting = "botLerkSpikeAim", rise = { 0, 2, 4, 6, 7, 9, 11, 11 } },
}
if BotAim and BotAim.GetAccuracyGoal and type(BotAim.kAccuracies) == "table" and kBotAccWeaponGroup then
    local groups = {}
    for name, aim in pairs(kAims) do
        local group = kBotAccWeaponGroup[name]
        if group and BotAim.kAccuracies[group] then groups[group] = aim end
    end
    local stock = BotAim.GetAccuracyGoal
    function BotAim:GetAccuracyGoal(group, ...)
        local aim = groups[group]
        local base = aim and setting(aim.setting) or 0
        if base <= 0 or not isLerk(self.owner and self.owner:GetPlayer()) then return stock(self, group, ...) end
        if aim.base ~= base then
            aim.base, aim.list = base, {}
            for i, more in ipairs(aim.rise) do aim.list[i] = math.min(100, base + more) end
        end
        local list = BotAim.kAccuracies[group]
        BotAim.kAccuracies[group] = aim.list
        local ok, result = pcall(stock, self, group, ...)
        BotAim.kAccuracies[group] = list
        if not ok then error(result, 0) end
        return result
    end
end

-- The game of build 347 has the other two right; only TEH's older brain lacks these path functions.
if BotPathing_FindPathBlocker then return end

-- Height. Over the limit it stops flapping, well over it folds its wings, as the game's own brain does.
local kFold = 0.4
local kClimb = 2            -- a goal this much over the limit is one to fly up to
local kBeside = 4           -- floor further to the side than this says nothing about the height
local function comeDown(bot, player, move)
    local limit = setting("botLerkFightHeight")
    if limit <= 0 or not isLerk(player) or not player:GetIsInCombat() or player:GetIsOnGround() then return end
    local origin = player:GetOrigin()
    local floor = Pathing.GetClosestPoint(origin)
    if not floor or (floor - origin):GetLengthXZ() > kBeside then return end
    local goal = bot:GetMotion().desiredMoveTarget
    local up = goal and goal.y - floor.y or 0
    if up > limit + kClimb then limit = up + 1 end
    local height = origin.y - floor.y
    if height <= limit then return end
    move.commands = RemoveMoveCommand(move.commands, Move.Jump)
    if height > limit + kFold then move.commands = AddMoveCommand(move.commands, Move.Crouch) end
end
local stockGenerate = PlayerBot.GenerateMove
function PlayerBot:GenerateMove(...)
    local move = stockGenerate(self, ...)
    if move and self.GetPlayer and self.GetMotion then
        local ok, err = pcall(comeDown, self, self:GetPlayer(), move)
        if not ok and not self.sxLerkFailed then
            self.sxLerkFailed = true
            Shared.Message("[SiegeX field] Lerk height failed " .. tostring(err))
        end
    end
    return move
end

-- Shotguns. TEH's brain has just laid the path to the target (from the hive when it is near): the last place on it that
-- is far enough from the target is where to go.
local kSee, kFly = 35, 3
local kSame = 2             -- a new place this near the last one is no reason for a new path
local function backOff(move, bot, brain, player, action, before, regen)
    local far = setting("botLerkShotgunRange")
    if far <= 0 or not isLerk(player) then return end
    local threats, points = brain:GetSenses():Get("nearbyThreats"), brain.savedPathPoints
    if not threats or (threats.numShotguns or 0) < 1 or not points or #points == 0 then return end
    local target = action.bestMem and Shared.GetEntity(action.bestMem.entId)
    if not target or not target:isa("Player") or not target:GetIsAlive() then return end
    local eye, at = player:GetEyePos(), target:GetOrigin()
    if GetDistanceToTouch(eye, target) >= kSee or not bot:GetBotCanSeeTarget(target) then return end
    local index = #points
    while index > 1 and (points[index] - at):GetLengthXZ() < far do index = index - 1 end
    local point = Vector(points[index])
    if index == 1 and points[2] then point.y = points[2].y end              -- TEH has just lifted the first point by 20 m
    local trace = Shared.TraceRay(point, point + Vector(0, kFly, 0), CollisionRep.Default, PhysicsMask.AllButPCsAndRagdolls, EntityFilterAll())
    point.y = point.y + kFly * trace.fraction * 0.8
    local last = brain.sxBackOff
    if last and before == last and (last - point):GetLength() < kSame then point = last end
    brain.sxBackOff = point
    -- As if the way to the hive had never been asked for, else the bot looks for a new path every time.
    local motion = bot:GetMotion()
    motion:SetDesiredMoveDirection(nil)
    motion.desiredMoveTarget, motion.forcePathRegen = before, regen
    if brain.sxMove then brain.sxMove(eye, point, bot, brain, move)         -- MoveOf.lua: the Lerk's own way of flying
    else motion:SetDesiredMoveTarget(point) end
end

local function wrap(list, name, change)
    for i, evaluate in ipairs(type(list) == "table" and list or {}) do
        list[i] = function(...)
            local action = evaluate(...)
            if type(action) == "table" and action.name == name and action.perform and not action.sxFight then
                action.sxFight = true
                action.perform = change(action.perform)
            end
            return action
        end
    end
end
wrap(rawget(_G, "kLerkBrainActions"), "Attack", function(perform)
    return function(move, bot, brain, player, action, ...)
        local motion = bot:GetMotion()
        local before, regen = motion.desiredMoveTarget, motion.forcePathRegen
        local result = perform(move, bot, brain, player, action, ...)
        backOff(move, bot, brain, player, action, before, regen)
        return result
    end
end)
-- On the push for the Command Station it would take the path of its last fight for the way back.
wrap(rawget(_G, "kLerkBrainObjectives"), "SiegePush", function(perform)
    return function(move, bot, brain, ...)
        if setting("botLerkShotgunRange") > 0 then brain.savedPathPoints, brain.savedPathPointsIt = nil, nil end
        return perform(move, bot, brain, ...)
    end
end)
