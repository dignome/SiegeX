-- SiegeX++ marine structure requests. Register the same schema on every VM.
local choices =
{
    { techName = "Extractor", name = "Resource Tower", className = "Extractor" },
    { techName = "PhaseGate", name = "Phase Gate", className = "PhaseGate" },
    { techName = "Armory", name = "Armory", className = "Armory" },
    { techName = "Observatory", name = "Observatory", className = "Observatory" },
}

Shared.RegisterNetworkMessage("SiegeXStructureMenu", { token = "integer (1 to 65535)" })
Shared.RegisterNetworkMessage("SiegeXStructureChoice", { token = "integer (1 to 65535)", choice = "integer (1 to 4)" })
Shared.RegisterNetworkMessage("SiegeXStructureClose", {})

if Client then
    local menu
    Client.HookNetworkMessage("SiegeXStructureMenu", function(message)
        local token = message.token
        if not menu or not menu.background then
            menu = GetGUIManager():CreateGUIScript("GUISiegeXStructureRequest")
        end
        if menu then
            local options = {}
            for i, choice in ipairs(choices) do options[i] = choice.name end
            menu:Open("Request which structure?", options, function(index)
                Client.SendNetworkMessage("SiegeXStructureChoice", {token=token, choice=index}, true)
            end)
        end
    end)
    Client.HookNetworkMessage("SiegeXStructureClose", function()
        if menu then menu:Close() end
    end)
end
if not Server then return end

local config = kSiegeConfig
local function enabled()
    if not config.structureRequest or rawget(_G, "kSiegeMapHasBotLogic")
        or rawget(_G, "kSiegeMapHasMarinePlan") or rawget(_G, "kSiegeMapHasStructureRequests") then return false end
    local map = Shared.GetMapName()
    for _, name in ipairs(config.structureRequestPlanMaps or {}) do
        if name == map then return false end
    end
    local plan = rawget(_G, "SlopsiegeSiegeCommander")
    if plan and (type(plan) ~= "table" or not plan.mapName or plan.mapName == map) then return false end
    return not rawget(_G, "SlopsiegeCommanderOpening")
end

local kNearby = 15          -- one of the team's this near counts as "at your position"
local kNodeRange = 12

local lastChoiceAt = { }    -- player id -> time
local waiting = { }         -- requests a bot commander is saving up for

local function Tell(player, text)

    if player and text then
        Server.SendNetworkMessage(player, "Chat", BuildChatMessage(false, "Commander", -1, kTeam1Index, kMarineTeamType, text), true)
    end

end

local function GetArticle(name)
    return string.find(name, "^[AEIOUaeiou]") and "an" or "a"
end

local function GetBotBrain(commander)

    for _, bot in ipairs(rawget(_G, "gCommanderBots") or {}) do
        if bot:GetPlayer() == commander then
            return bot.brain
        end
    end

    return nil

end

local function GetRoom(point)

    local location = GetLocationForPoint and GetLocationForPoint(point)
    local name = location and location:GetName()
    return name and name ~= "" and name or nil

end

local function botSeat(team)
    local commander = team:GetCommander()
    local owner = commander and Server.GetOwner(commander)
    if not owner or not owner:GetIsVirtual() or not commander:isa("MarineCommander")
        or not commander:GetIsAlive() then return end
    local brain = GetBotBrain(commander)
    if brain and brain.ExecuteTechId then return commander, brain end
end

local function requester(team, player)
    if not player or not player:isa("Player") or player:isa("Commander") or not player:GetIsAlive()
        or player:GetTeamNumber() ~= kTeam1Index or player:GetTeam() ~= team
        or (SiegeXPractice and SiegeXPractice.inside(player))
        or (GetIsPointInGorgeTunnel and GetIsPointInGorgeTunnel(player:GetOrigin())) then return end
    local client = player:GetClient()
    if client and not client:GetIsVirtual() and client:GetControllingPlayer() == player then return client end
end

-- These limits apply only to requested buildings. Autonomous plans keep their own rules.
local function roomRefusal(choice, origin)
    local gate = choice.className == "PhaseGate"
    if not gate and choice.className ~= "Armory" then return end
    local room = GetRoom(origin)
    local unique = (gate and config.structureRequestGatePerRoom) or (not gate and config.structureRequestArmoryPerRoom)
    local count = 0
    for _, ent in ipairs(GetEntitiesForTeam(choice.className, kTeam1Index)) do
        if ent:GetIsAlive() and not (SiegeXPractice and SiegeXPractice.inside(ent)) then
            count = count + 1
            if unique and room and GetRoom(ent:GetOrigin()) == room then
                return "There is already " .. GetArticle(choice.name) .. " " .. choice.name .. " in this room."
            end
        end
    end
    local limit = config.structureRequestGateMax or 4
    if gate and limit > 0 and count >= limit then
        return string.format("The team already has %d Phase Gates.", count)
    end
end

local function Check(team, choice, techId, origin)

    local teamNumber = team:GetTeamNumber()
    local position

    if choice.className == "Extractor" then

        local node, nodeDistance, taken

        for _, point in ipairs(GetEntitiesWithinRange("ResourcePoint", origin, kNodeRange)) do

            if point:GetAttached() then
                taken = true
            else
                local distance = (point:GetOrigin() - origin):GetLength()
                if not nodeDistance or distance < nodeDistance then
                    node, nodeDistance = point, distance
                end
            end

        end

        if not node then
            return taken and "There is already a Resource Tower at your position." or "There is no resource node near you."
        end

        position = node:GetOrigin()

    else

        for _, structure in ipairs(GetEntitiesForTeamWithinRange(choice.className, teamNumber, origin, kNearby)) do
            if structure:GetIsAlive() and not (SiegeXPractice and SiegeXPractice.inside(structure)) then
                return string.format("There is already %s %s at your position.", GetArticle(choice.name), choice.name)
            end
        end

        local refusal = roomRefusal(choice, origin)
        if refusal then return refusal end
    end

    local tree = team:GetTechTree()
    local node = tree and tree:GetTechNode(techId)
    if not node or not node:GetAvailable() then
        return "The " .. choice.name .. " is not available yet."
    end
    return nil, position
end

local function Drop(commander, brain, team, choice, techId, origin, position)
    local function Try(place)
        if not place or (not position and roomRefusal(choice, place)) then return false end
        local before = #GetEntitiesForTeam(choice.className, kTeam1Index)
        local previous = commander.isBotRequestedAction
        local ok, result = pcall(brain.ExecuteTechId, brain, commander, techId, place, commander)
        commander.isBotRequestedAction = previous
        if not ok then error(result, 0) end
        return result or #GetEntitiesForTeam(choice.className, kTeam1Index) > before
    end
    if position then
        return Try(position)
    end

    if Try(origin) then
        return true
    end

    local find = SiegeXBuildPositionNow or GetRandomBuildPosition
    if find then

        for _, radius in ipairs({ 2.5, 4, 6 }) do
            for _ = 1, 2 do
                if Try(find(techId, origin, radius)) then
                    return true
                end
            end
        end

    end

    return false

end

local granted = { }         -- user id -> { times }
local coolUntil = { }       -- user id -> time

local function GetCoolOffLeft(userId, now)

    if coolUntil[userId] and now < coolUntil[userId] then
        return math.ceil(coolUntil[userId] - now)
    end

    return 0

end

local function NoteGranted(userId, now)

    local limit = tonumber(kSiegeConfig.structureRequestLimit) or 3
    if limit <= 0 then
        return
    end

    local window = tonumber(kSiegeConfig.structureRequestWindow) or 120
    local times = { }

    for _, at in ipairs(granted[userId] or { }) do
        if now - at < window then
            times[#times + 1] = at
        end
    end

    times[#times + 1] = now

    if #times >= limit then
        coolUntil[userId] = now + (tonumber(kSiegeConfig.structureRequestCoolOff) or 90)
        times = { }
    end

    granted[userId] = times

end

-- A menu belongs to one live marine, seat and round. Consume each token once.
local menus, token, round, roundTeam = {}, 0
local function reset(team, start)
    if roundTeam == team and round == start then return end
    roundTeam, round = team, start
    menus, waiting, lastChoiceAt, granted, coolUntil = {}, {}, {}, {}, {}
end

local function valid(request, team, commander)
    local player = Shared.GetEntity(request.id)
    if commander and commander == request.commander and player == request.player
        and requester(team, player) == request.client then return player end
end

-- Both the stock voice menu and TEH dispatch this alert after handling sound and rate limits.
-- Do not wrap CreateVoiceMessage or replace TEH's support requests.
local originalAlert = MarineTeam.TriggerAlert
function MarineTeam:TriggerAlert(tech, player, ...)
    if tech == kTechId.MarineAlertNeedStructure and enabled() then
        local rules = GetGamerules()
        local client = rules and rules:GetGameStarted() and rules:GetTeam1() == self and requester(self, player)
        local commander = client and botSeat(self)
        -- TEH's Combat Engineers: the commander may not build, the marine does it himself.
        if commander and commander.GetIsCombatEngineersActionAllowed and not commander:GetIsCombatEngineersActionAllowed(kTechId.Armory) then
            Tell(player, "Combat Engineers: marines build here. Use your Combat Builder.")
            return true
        end
        if commander then
            reset(self, rules:GetGameStartTime())
            local id = player:GetId()
            token = token % 65535 + 1
            -- He mostly stays where he is: have the floor there looked at while he chooses.
            if SiegeXFloorReady then SiegeXFloorReady(player:GetOrigin()) end
            menus[id] = { id=id, player=player, client=client, commander=commander,
                token=token, expires=Shared.GetTime()+9 }
            Server.SendNetworkMessage(player, "SiegeXStructureMenu", {token=token}, true)
            return true
        end
    end
    return originalAlert(self, tech, player, ...)
end

local function refund(team, request)
    if request.saved > 0 then
        team:AddTeamResources(request.saved)
        request.saved = 0
    end
end

local function place(player, commander, brain, team, request, position)
    local name = request.choice.name
    if Drop(commander, brain, team, request.choice, request.techId, player:GetOrigin(), position) then
        Tell(player, "Dropping " .. GetArticle(name) .. " " .. name .. " at your position.")
        return true
    end
    Tell(player, "No valid spot for the " .. name .. " here. Move a few steps and request it again.")
    return false
end

local function reserve(team, request)
    local cost = GetCostForTech(request.techId)
    local take = math.min(cost - request.saved, math.floor(team:GetTeamResources()))
    if take > 0 then
        team:AddTeamResources(-take)
        request.saved = request.saved + take
    end
    return request.saved >= cost
end

local function onChoice(client, message)
    local player = client and client:GetControllingPlayer()
    local request = player and menus[player:GetId()]
    local choice = choices[message.choice]
    if not request or request.client ~= client or message.token ~= request.token or not choice then return end
    menus[request.id] = nil
    local now = Shared.GetTime()
    local rules = GetGamerules()
    if now >= request.expires or not enabled() or not rules or not rules:GetGameStarted()
        or rules:GetTeam1() ~= roundTeam or rules:GetGameStartTime() ~= round then return end
    local commander, brain = botSeat(roundTeam)
    if not valid(request, roundTeam, commander) then return end
    local user = client:GetUserId()
    if lastChoiceAt[user] and now - lastChoiceAt[user] < 3 then return end
    lastChoiceAt[user] = now
    local cool = GetCoolOffLeft(user, now)
    if cool > 0 then
        Tell(player, string.format("You can request another structure in %d seconds.", cool))
        return
    end
    for _, pending in ipairs(waiting) do
        if pending.client == client and pending.choice == choice then
            Tell(player, "I am already saving for your " .. choice.name .. ".")
            return
        end
    end
    local tech = kTechId[choice.techName]
    local answer, position = Check(roundTeam, choice, tech, player:GetOrigin())
    if answer then Tell(player, answer) return end
    request.choice, request.techId, request.saved = choice, tech, 0
    local missing = math.ceil(GetCostForTech(tech) - roundTeam:GetTeamResources())
    if missing > 0 or #waiting > 0 then
        request.untilTime = now + config.structureRequestWait
        waiting[#waiting+1] = request
        if #waiting == 1 then reserve(roundTeam, request) end
        if missing > 0 then
            Tell(player, string.format("Saving %d more resources for the %s.", missing, choice.name))
        else
            Tell(player, "Your " .. choice.name .. " is queued behind another request.")
        end
        NoteGranted(user, now)
    elseif place(player, commander, brain, roundTeam, request, position) then
        NoteGranted(user, now)
    end
end

Server.HookNetworkMessage("SiegeXStructureChoice", function(client, message)
    local ok, err = pcall(onChoice, client, message)
    if not ok then Shared.Message("[SiegeX] Structure choice failed " .. tostring(err)) end
end)

local function update(now)
    local rules = GetGamerules()
    local team = rules and rules:GetTeam1()
    if not team or not rules:GetGameStarted() or roundTeam ~= team or rules:GetGameStartTime() ~= round then
        -- The engine resets team funds between rounds. Never refund into the next economy.
        reset(nil, nil)
        return
    end
    local commander, brain
    if enabled() then commander, brain = botSeat(team) end
    for id, menu in pairs(menus) do
        if now >= menu.expires or not valid(menu, team, commander) then
            menus[id] = nil
            local current=Shared.GetEntity(id)
            if now < menu.expires and rawequal(current,menu.player) and requester(team,current)==menu.client then
                Server.SendNetworkMessage(current, "SiegeXStructureClose", {}, true)
            end
        end
    end
    for i = #waiting, 1, -1 do
        local r = waiting[i]
        if now >= r.untilTime or not valid(r, team, commander) then
            refund(team, r)
            table.remove(waiting, i)
            local current=Shared.GetEntity(r.id)
            if rawequal(current,r.player) and requester(team,current)==r.client then
                Tell(current, "Your " .. r.choice.name .. " request was cancelled. Reserved resources returned.")
            end
        end
    end
    local r = waiting[1]
    if not r then return end
    local answer, position = Check(team, r.choice, r.techId, r.player:GetOrigin())
    if not answer and not reserve(team, r) then return end
    -- Release the reservation before the native commander charges the build exactly once.
    refund(team, r)
    table.remove(waiting, 1)
    if answer then Tell(r.player, answer) else place(r.player, commander, brain, team, r, position) end
end

local nextCheck = 0
Event.Hook("UpdateServer", function()
    if #waiting == 0 and not next(menus) then return end
    local now = Shared.GetTime()
    if now < nextCheck then return end
    nextCheck = now + 0.25
    local ok, err = pcall(update, now)
    if not ok then
        local rules = GetGamerules()
        if rules and rules:GetGameStarted() and rules:GetTeam1() == roundTeam and rules:GetGameStartTime() == round then
            for _, request in ipairs(waiting) do pcall(refund, roundTeam, request) end
        end
        menus, waiting = {}, {}
        Shared.Message("[SiegeX] Structure queue failed " .. tostring(err))
    end
end)
