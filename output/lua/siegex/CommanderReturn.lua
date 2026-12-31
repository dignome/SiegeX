-- A commander's chair that stays empty during a round gets a commander bot after a while. When a person sits down in the
-- place of a commander bot the game takes that bot off the server, and nothing brought it back when he left the chair.
-- A person can take the chair back at any time, as from every commander bot.
-- "commanderReturn": { "enabled", "seconds" } in SiegeX.json. The way of seating the bot is that of the comvote in
-- TheDudesServerFiles; with both at work whoever is first adds the bot, never both.
if not Server or SiegeXCommanderReturn then return end
local R = {}
SiegeXCommanderReturn = R

local kNames = { "marines", "aliens" }
local kRetry = 30           -- seconds until the next try when no bot could be added (server full)
local since, addedAt, notBefore = {}, {}, {}
local round

local function log(text) Shared.Message("[SiegeX] Commander bot: " .. text) end

local function tell(teamNumber, text)
    for _, player in ipairs(GetEntitiesForTeam("Player", teamNumber)) do
        local client = Server.GetOwner(player)
        if client and not client:GetIsVirtual() then
            Server.SendNetworkMessage(player, "Chat", BuildChatMessage(false, "Commander", -1, teamNumber, teamNumber == kTeam1Index and kMarineTeamType or kAlienTeamType, text), true)
        end
    end
end

-- Teams that play without a commander by choice, and maps that look after their own. Aliens with nobody in the hive at
-- the countdown start in Origin Form; a commander can also research it, and may leave before that is done. Marines in
-- Combat Engineers build for themselves but still need a commander for scans, the beacon, sentries and the ARCs.
local function chosen(node) return node ~= nil and node.GetResearching ~= nil and node:GetResearching() end
local function wanted(team, teamNumber)
    if teamNumber == kTeam1Index then return type(rawget(_G, "SlopsiegeSiegeCommander")) ~= "table" end
    if type(rawget(_G, "SlopsiegeAlienCommander")) == "table" then return false end
    return not (team.IsOriginForm and team:IsOriginForm() or chosen(team.originTechNode))
end

local function people()
    for _, player in ientitylist(Shared.GetEntitiesWithClassname("Player")) do
        local client = Server.GetOwner(player)
        if client and not client:GetIsVirtual() then return true end
    end
    return false
end

local function chairs(teamNumber, free)
    for _, chair in ipairs(GetEntitiesForTeam("CommandStructure", teamNumber)) do
        if chair:GetIsBuilt() and chair:GetIsAlive() and not (free and chair:GetIsOccupied()) then return chair end
    end
end

local function add(teamNumber)
    -- Made here: TEH's own command for it adds marine commanders only for a vote.
    local bot = Server.CreateEntity(CommanderBot.kMapName)
    if not bot then return end
    local ok, done = pcall(bot.Initialize, bot, teamNumber, true)
    if ok and done and bot:GetPlayer() then return bot end
    pcall(DestroyEntity, bot)
    if not ok then log("could not be added: " .. tostring(done)) end
end

-- Straight into the chair: on its team, alive, logged in. By itself it would wait for its turn to spawn.
local function seat(rules, team, teamNumber, bot)
    local player = bot:GetPlayer()
    if not player then return end
    if player:GetTeamNumber() ~= teamNumber then
        rules:JoinTeam(player, teamNumber, true)
        player = bot:GetPlayer()
        if not player or player:GetTeamNumber() ~= teamNumber then return end
    end
    bot.teamJoined = true           -- without this mark the game never runs its brain
    if player:isa("Commander") then return end
    if not player:GetIsAlive() and team.ReplaceRespawnPlayer then
        team:ReplaceRespawnPlayer(player)
        player = bot:GetPlayer()
    end
    local chair = player and player:GetIsAlive() and not player:isa("Commander") and chairs(teamNumber, true)
    if chair then chair:LoginPlayer(player, true) end
end

local function check(rules, teamNumber, now, seconds)
    local team, controller = rules:GetTeam(teamNumber), rules.botTeamController
    if not team or not controller then return end
    if team:GetHasCommander() then since[teamNumber], addedAt[teamNumber] = nil, nil return end
    local bot = controller:GetCommanderBot(teamNumber)
    if bot then
        since[teamNumber] = nil
        if addedAt[teamNumber] and now - addedAt[teamNumber] >= 1 then seat(rules, team, teamNumber, bot) end
        return
    end
    -- Somebody is just getting in, nobody plays, or there is no chair to sit in.
    if controller:GetTeamHasCommander(teamNumber) or not wanted(team, teamNumber) or not people() or not chairs(teamNumber) then since[teamNumber] = nil return end
    since[teamNumber] = since[teamNumber] or now
    if now - since[teamNumber] < seconds or now < (notBefore[teamNumber] or 0) then return end
    since[teamNumber] = nil
    bot = add(teamNumber)
    if not bot then
        notBefore[teamNumber] = now + kRetry
        log("none could be added for the " .. kNames[teamNumber] .. ", is the server full? Tried again in " .. kRetry .. " seconds")
        return
    end
    rules.removeCommanderBots = true        -- as after the game's own vote: gone at the end of the round
    addedAt[teamNumber] = now
    log(string.format("the %s had no commander for %d seconds, a bot takes over", kNames[teamNumber], seconds))
    tell(teamNumber, string.format("No commander for %d seconds: a bot takes over. You can take the chair back at any time.", seconds))
    seat(rules, team, teamNumber, bot)
end

function R.update(now)
    local rules = GetGamerules and GetGamerules()
    if not kSiegeConfig.commanderReturn or not rules or not rules:GetGameStarted() or not CommanderBot then
        since, addedAt, notBefore, round = {}, {}, {}, nil
        return
    end
    local start = rules:GetGameStartTime()
    if round ~= start then since, addedAt, notBefore, round = {}, {}, {}, start end
    local seconds = math.max(5, tonumber(kSiegeConfig.commanderReturnSeconds) or 30)
    for teamNumber = 1, 2 do check(rules, teamNumber, now, seconds) end
end

local nextAt, failures = 0, 0
Event.Hook("UpdateServer", function()
    local now = Shared.GetTime()
    if now < nextAt and nextAt - now <= 60 then return end
    nextAt = now + 1
    local ok, problem = pcall(R.update, now)
    if not ok then
        failures = failures + 1
        nextAt = now + (failures < 5 and 10 or 60)
        log(tostring(problem))
    end
end)
