-- Half of the marine bots hold the front gate. TEH sends every marine bot with nothing to do to the shut front
-- door, to wait there and then push for the hives: when it opens the whole team stands in front of the Onos.
-- From shortly before the front doors open until the siege doors do, this share of the bots keeps to the
-- ground round the front gate instead: they build, heal, buy and weld there, shoot what they can see, and
-- do not chase. The others are left as they were.
-- Extra positions (phaseGates in SiegeX.json, MarineBots.lua) are not guarded unless the aliens' front is near one. Then
-- the guards are shared out evenly, and what is left over goes to the front gate. When one is under fire without
-- guards, up to two of the bots that hold nothing go there until it has been quiet for a while. Exo bots would not by
-- themselves: their brain knows no such goal.
-- Exos too (sg_sorrow_siege, 2026-12-30: by then every marine bot was one, and all of them walked into the aliens'
-- front together). Their brain has lists of its own and knows no gates, so they walk to the post.
local config = kSiegeConfig
if not Server then return end

local G = {}
SiegeXMarineGuard = G
local kLeash = 14           -- metres round the front position, less when the door is close
local kSight = 25           -- a visible enemy this near is shot at from the post
local kSightExo = 40        -- an Exo shoots further, and stays where it is
local kPosts = 4.5
local kFrontNear = 50       -- metres from the aliens' front in which an extra position is guarded, 10 more until it no longer is
local kQuiet = 15           -- seconds without fire until those who came to help leave again
local kHelpers, kHelpRange = 2, 100
local places = {}           -- { spot, door, radius }, the front gate first
local started               -- the round the guard was first posted in

-- What a guard may still set out to do. Always within the leash.
local kGoals = { FollowOrders = true, FollowOrder = true, HealByNearestArmory = true, Retreat = true, DefendNearbyStructures = true,
    RespondToThreats = true, BuildStructure = true, RepairPower = true, PlaceMines = true }
local kBuys = { BuyWeapons = true, BuyWelder = true, BuyHandGrenades = true, BuyMines = true }

local function near(pos, place)
    return (pos - place.spot):GetLengthXZ() <= place.radius and math.abs(pos.y - place.spot.y) < 6
end
local function placeOf(bot)
    return type(bot.sxGuard) == "table" and bot.sxGuard or places[1]
end

local function guardBot(player)
    if not places[1] or not player or not player.GetControllingBot then return end
    local bot = player:GetControllingBot()
    return bot and bot.sxGuard and player:GetIsAlive() and not (SiegeXPractice and SiegeXPractice.inside(player)) and bot or nil
end

-- Used by the builder dispatcher: is this work too far off for this bot?
function G.keeps(player, pos)
    local bot = guardBot(player)
    return bot ~= nil and not near(pos, placeOf(bot))
end

local function vector(value)
    local kind = type(value)
    if kind ~= "table" and kind ~= "userdata" and kind ~= "cdata" then return end
    local ok, pos = pcall(function()
        if type(value.x) == "number" and type(value.z) == "number" then return value end
    end)
    if ok and pos then return pos end
    ok, pos = pcall(function() return value:GetOrigin() end)
    return ok and pos or nil
end

-- Where an action wants to go, and the enemy it is about.
local function aimOf(action)
    local threat = action.threat
    if threat then
        local memory = threat.memory or threat
        return action.threatPos or memory.lastSeenPos, memory.entId and Shared.GetEntity(memory.entId)
    end
    if action.order then
        local ent = action.order:GetParam() and Shared.GetEntity(action.order:GetParam())
        return ent and ent.GetOrigin and ent:GetOrigin() or action.order:GetLocation(), ent
    end
    if action.tehPoint then return vector(action.tehPoint) end
    for key, value in pairs(action) do
        local pos = key ~= "perform" and key ~= "validate" and vector(value)
        if pos then return pos, value end
    end
end

-- Runs an action, then takes back any step that leaves the ground to be held.
local function held(action, post)
    local perform = action.perform
    if not perform then return action end
    local copy = {}
    for key, value in pairs(action) do copy[key] = value end
    copy.perform = function(move, bot, brain, player, current)
        local result = perform(move, bot, brain, player, current)
        if guardBot(player) then
            local motion, place = bot:GetMotion(), placeOf(bot)
            local inside = near(player:GetOrigin(), place)
            if motion.desiredMoveTarget and not near(motion.desiredMoveTarget, place) then
                motion:SetDesiredMoveTarget(not inside and post or nil)
            end
            if motion.desiredMoveDirection then
                local ahead = player:GetOrigin() + motion.desiredMoveDirection * 2
                if not near(ahead, place) then motion:SetDesiredMoveDirection(nil) end
            end
        end
        return result
    end
    return copy
end

local function sees(bot, player, enemy)
    if not enemy or not enemy.GetOrigin or (enemy.GetIsAlive and not enemy:GetIsAlive()) then return false end
    return (enemy:GetOrigin() - player:GetOrigin()):GetLength() <= (player:isa("Exo") and kSightExo or kSight) and bot:GetBotCanSeeTarget(enemy)
end

local function wrapAction(evaluate)
    return function(bot, brain, player, ...)
        local action = evaluate(bot, brain, player, ...)
        if type(action) ~= "table" or (action.weight or 0) <= 0 or not guardBot(player) then return action end
        local pos, target = aimOf(action)
        -- Reloading and the like have no place.
        if not pos then return action.name == "AttackStructures" and { name = action.name, weight = 0 } or action end
        if near(pos, placeOf(bot)) or (action.threat and sees(bot, player, target)) then return held(action, bot.sxPost or placeOf(bot).spot) end
        return { name = action.name, weight = 0 }
    end
end

local function wrapGoal(evaluate)
    return function(bot, brain, player, ...)
        local goal = evaluate(bot, brain, player, ...)
        if type(goal) ~= "table" or (goal.weight or 0) <= 0 or not guardBot(player) then return goal end
        local place = placeOf(bot)
        if kBuys[goal.name] then
            for _, armory in ipairs(GetEntitiesForTeamWithinRange("Armory", kTeam1Index, place.spot, place.radius)) do
                if armory:GetIsAlive() and armory:GetIsBuilt() and near(player:GetOrigin(), place) then return goal end
            end
        elseif kGoals[goal.name] then
            local pos = aimOf(goal)
            if pos and near(pos, place) then return goal end
        end
        return { name = goal.name, weight = 0 }
    end
end

local function standGuard(move, bot, brain, player)
    if not guardBot(player) then return end
    local motion, post, origin = bot:GetMotion(), bot.sxPost or placeOf(bot).spot, player:GetOrigin()
    if (post - origin):GetLengthXZ() > 1.2 or math.abs(post.y - origin.y) > 2 then
        -- TEH's own walk takes the Phase Gates.
        if gTEHMarinePerformMove and not player:isa("Exo") then gTEHMarinePerformMove(origin, post, bot, brain, move)
        else motion:SetDesiredMoveTarget(post) end
        return
    end
    motion:SetDesiredMoveTarget(nil)
    local view = bot.sxView or placeOf(bot).door
    if view then motion:SetDesiredViewTarget(Vector(view.x, player:GetEyePos().y, view.z)) end
end

local function guardGoal(bot, _, player)
    if not guardBot(player) then return { name = "SiegeXGuard", weight = 0 } end
    -- Below anything useful it may do at the front. No validate: weighed again each time.
    return { name = "SiegeXGuard", weight = 50, perform = standGuard }
end

local function wrapLists(actions, goals)
    if not actions or not goals then return false end
    if not actions.sxGuard then
        actions.sxGuard = true
        for i, evaluate in ipairs(actions) do actions[i] = wrapAction(evaluate) end
    end
    if not goals.sxGuard then
        goals.sxGuard = true
        for i, evaluate in ipairs(goals) do goals[i] = wrapGoal(evaluate) end
        goals[#goals + 1] = guardGoal
    end
    return true
end

local exosToo
local function install()
    exosToo = config.botMarineGuardExos ~= false and wrapLists(rawget(_G, "kExoBrainActions"), rawget(_G, "kExoBrainObjectives"))
    return wrapLists(kMarineBrainActions, kMarineBrainObjectiveActions)
end

local function fit(player)
    return exosToo or not player:isa("Exo")
end

-- Where the enemy comes into view on his way from the front door to this place: the door itself, or the corner he
-- comes round when something stands between.
local function outlook(from, door)
    if not door then return end
    local eye = from + Vector(0, 1.4, 0)
    local function open(at)
        return Shared.TraceRay(eye, at + Vector(0, 1.2, 0), CollisionRep.Move, PhysicsMask.Bullets, EntityFilterAll()).fraction >= 0.95
    end
    local goal, points, best = Pathing.GetClosestPoint(door), PointArray(), nil
    if open(door) or not goal or not Pathing.GetPathPoints(from, goal, points) then return door end
    for i = 1, #points do
        if (points[i] - from):GetLengthXZ() > 3 then
            if open(points[i]) then best = Vector(points[i]) elseif best then break end
        end
    end
    return best or door
end

-- A place by the gate on the door's side, the guards side by side.
local function findPost(index, count, place)
    local spot = place.spot
    local view = outlook(spot, place.door)
    local angle = view and math.atan2(view.z - spot.z, view.x - spot.x) or 0
    angle = angle + (index - (count + 1) / 2) * math.rad(45)
    for _, distance in ipairs({ kPosts, 3.5, 2.6 }) do
        for _, turn in ipairs({ 0, 0.4, -0.4, 0.9, -0.9, 1.6, -1.6, math.pi }) do
            local at = Vector(spot.x + math.cos(angle + turn) * distance, spot.y + 0.4, spot.z + math.sin(angle + turn) * distance)
            local floor = Pathing.GetClosestPoint(at)
            if floor and (floor - at):GetLength() > 0.001 and (floor - at):GetLengthXZ() < 0.6 and math.abs(floor.y - spot.y) < 1.2 then
                return floor
            end
        end
    end
    return Pathing.GetClosestPoint(spot + Vector(0, 0.4, 0)) or spot
end

local function release()
    if not places[1] then return end
    for _, bot in ipairs(gServerBots or {}) do bot.sxGuard, bot.sxPost, bot.sxView = nil, nil, nil end
    places = {}
end

local function wanted(rules, now)
    if (config.botMarineGuardShare or 0) <= 0 then return end
    local com = SiegeXMarineCommander and SiegeXMarineCommander()
    local front = com and SiegeXMarineFrontSpot()
    if not front then return end
    local open, siege, sudden = SiegeXBotPhase(rules)
    if siege or sudden then return end
    local start = rules:GetGameStartTime()
    if not open and rules:GetSiegeDoorTimes() - (now - start) > (config.botMarineGuardLead or 60) then return end
    for _, station in ipairs(GetEntitiesForTeam("CommandStation", kTeam1Index)) do
        if station:GetIsAlive() and station:GetIsInCombat() and station:GetHealthScalar() < 0.5 then return end
    end
    if started ~= start then
        -- Not before the gate stands: until then everyone builds.
        local gate
        for _, ent in ipairs(GetEntitiesForTeamWithinRange("PhaseGate", kTeam1Index, front, 14)) do
            if ent:GetIsAlive() and ent:GetIsBuilt() then gate = true end
        end
        if not gate then return end
        started = start
    end
    return front
end

local function newPlace(spot)
    local door = SiegeXFrontDoor and SiegeXFrontDoor(spot)
    return { spot = spot, door = door, guards = {}, radius = door and math.max(8, math.min(kLeash, (door - spot):GetLengthXZ() - 3)) or kLeash }
end

local function underFire(at)
    for _, ent in ipairs(GetEntitiesWithMixinForTeamWithinRange("Construct", kTeam1Index, at, kLeash)) do
        if ent:GetIsAlive() and ent.GetIsUnderFire and ent:GetIsUnderFire() then return true end
    end
    return false
end

-- The front gate, then the extra positions with a working gate that the aliens' front is near (help is nil) or that are
-- under fire (help). A place that stays keeps its table: guards hold on to it.
local function findPlaces(front, time)
    local now = { places[1] or newPlace(front) }
    local alien = SiegeXAlienBots and SiegeXAlienBots.frontPoint and SiegeXAlienBots.frontPoint()
    for _, at in ipairs(SiegeXMarineExtras and SiegeXMarineExtras.standing() or {}) do
        local place
        for i = 2, #places do if (places[i].spot - at):GetLength() < 0.5 then place = places[i] end end
        local close = alien and (alien - at):GetLength() <= kFrontNear + (place and not place.help and 10 or 0)
        local hot = underFire(at) and time + kQuiet or place and place.hot
        if close or hot and time < hot then
            place = place or newPlace(at)
            place.hot, place.help = hot, not close or nil
            now[#now + 1] = place
        end
    end
    places = now
end

function G.update(rules, now)
    local front = wanted(rules, now)
    if not front or not install() then release() return end
    findPlaces(front, now)
    local known, others, all = {}, {}, 0
    for i, place in ipairs(places) do known[place], place.guards = i, {} end
    for _, bot in ipairs(gServerBots or {}) do
        local player = bot:GetPlayer()
        if player and player:GetTeamNumber() == kTeam1Index and not bot:isa("CommanderBot") and not player:isa("Commander") then
            all = all + 1
            local place = bot.sxGuard and fit(player) and placeOf(bot)
            if place and known[place] then
                bot.sxGuard = place
                table.insert(place.guards, bot)
            else
                bot.sxGuard, bot.sxPost = nil, nil
                others[#others + 1] = bot
            end
        end
    end
    local want = math.ceil(all * config.botMarineGuardShare)
    -- First those too many somewhere are let go, then every place takes the nearest it lacks.
    local held, turn, free = 0, 0, all - want
    for _, place in ipairs(places) do if not place.help then held = held + 1 end end
    for _, place in ipairs(places) do
        if place.help then
            place.want = math.min(kHelpers, free)
            free = free - place.want
        else
            turn = turn + 1
            place.want = math.floor(want / held) + (turn <= want % held and 1 or 0)
        end
        place.changed = false
        while #place.guards > place.want do
            local bot = table.remove(place.guards)
            bot.sxGuard, bot.sxPost, place.changed = nil, nil, true
            others[#others + 1] = bot
        end
    end
    for _, place in ipairs(places) do
        if #place.guards < place.want then
            table.sort(others, function(a, b)
                local p, q = a:GetPlayer(), b:GetPlayer()
                return (p:GetOrigin() - place.spot):GetLength() < (q:GetOrigin() - place.spot):GetLength()
            end)
            for _, bot in ipairs(others) do
                local player = bot:GetPlayer()
                if #place.guards < place.want and not bot.sxGuard and fit(player)
                    and not (place.help and (player:GetOrigin() - place.spot):GetLength() > kHelpRange) then
                    bot.sxGuard, place.changed = place, true
                    table.insert(place.guards, bot)
                    if bot.brain then bot.brain.goalAction = nil end
                    -- Work already handed out elsewhere goes back to the others.
                    local order = player.GetCurrentOrder and player:GetCurrentOrder()
                    if order and player.sxBuild and rawequal(order, player.sxBuild) and not near(order:GetLocation(), place) then
                        player:ClearCurrentOrder()
                        player.sxBuild, player.sxApproach = nil, nil
                    end
                end
            end
        end
    end
    for i, place in ipairs(places) do
        if place.changed then
            local names = {}
            for k, bot in ipairs(place.guards) do
                bot.sxPost = findPost(k, #place.guards, place)
                bot.sxView = outlook(bot.sxPost, place.door)
                names[k] = bot:GetPlayer():GetName()
            end
            local text = string.format("%d of %d marine bots %s %s: %s", #place.guards, all, place.help and "help at" or "hold", i == 1 and "the front gate"
                or string.format("the extra position at %.1f %.1f %.1f", place.spot.x, place.spot.y, place.spot.z), table.concat(names, ", "))
            if SiegeXBotDebug then SiegeXBotDebug.note(1, text) end
            if config.botMarineLog then Shared.Message("[SiegeX bots] " .. text) end
        end
    end
end

local nextUpdate, failed = 0, false
Event.Hook("UpdateServer", function()
    local now = Shared.GetTime()
    if failed == (SiegeXLifetime and SiegeXLifetime.round or 0) or (now < nextUpdate and nextUpdate - now < 2) then return end
    nextUpdate = now + 1
    local rules = GetGamerules()
    if not rules or not rules.GetSiegeDoorTimes or not rules:GetGameStarted() then release() return end
    local ok, err = pcall(G.update, rules, now)
    if not ok then
        failed = (SiegeXLifetime and SiegeXLifetime.round or 0)
        pcall(release)
        Shared.Message("[SiegeX bots] Front guard switched off for this round: " .. tostring(err))
    end
end)
