-- Server only. Delay installation until the active game and map have loaded their bot classes.
if not Server or SiegeXAlienBots then return end
local A = { updates = {} }
SiegeXAlienBots = A

function A.mapPlan()
    local map = Shared.GetMapName()
    if rawget(_G, "kSiegeMapHasBotLogic") or rawget(_G, "kSiegeMapHasAlienPlan") then return true end
    local plan = rawget(_G, "SlopsiegeAlienCommander")
    if plan and (type(plan) ~= "table" or not plan.mapName or plan.mapName == map) then return true end
    for _, name in ipairs(kSiegeConfig.botAlienPlanMaps or {}) do
        if name == map then return true end
    end
    return false
end

function A.practice(entity)
    return SiegeXPractice and SiegeXPractice.inside(entity)
end

function A.brain(commander)
    for _, bot in ipairs(gCommanderBots or {}) do
        if bot:GetPlayer() == commander then return bot.brain end
    end
end

function A.commander()
    local com = GetGamerules():GetTeam2():GetCommander()
    return com, A.brain(com)
end

function A.active(candidate)
    if not kSiegeConfig.botAlienEnabled or A.mapPlan() then return false end
    local rules = GetGamerules()
    if not rules or not rules:GetGameStarted() or not rules.GetSiegeDoorTimes then return false end
    local team = rules:GetTeam2()
    if not team or (team.IsOriginForm and team:IsOriginForm()) then return false end
    local com = team:GetCommander()
    if not com or (candidate and candidate ~= com) or not com:isa("AlienCommander") or not com:GetIsAlive() then return false end
    local owner = Server.GetOwner(com)
    return owner and owner:GetIsVirtual() and A.brain(com) ~= nil
end

-- Reserve capacity for player requests and the configured front even during RT expansion.
-- TEH rechecks each purchase itself. Do not bypass that validation.
local window,used,byKind
function A.cystProbe(kind,pos)
    local now=Shared.GetTime()
    if not window or now<window or now-window>=.1 then
        window,used,byKind=now,0,{}
    end
    local count=byKind[kind] or 0
    if used>=10 or count>=(kind=="front" and 2 or 4) then return nil,nil,true end
    used,byKind[kind]=used+1,count+1
    local points,parent=GetCystPoints(pos)
    return points,parent,false
end

local loading, names, rests, told = nil, {}, {}, {}
function A.onUpdate(callback)
    table.insert(A.updates, callback)
    names[callback] = loading
end

function A.mark(tech, position)
    local com = A.commander()
    if com:GetIsTechOnCooldown(tech) then return end
    local cost = LookupTechData(tech, kTechDataCostKey, 0) or 0
    if cost > 0 and GetGamerules():GetTeam2():GetTeamResources() < cost + (A.AlienReserve and A.AlienReserve() or 0) then return end
    local marker = CreatePheromone(tech, position, kTeam2Index)
    local cooldown = LookupTechData(tech, kTechDataCooldown, 0) or 0
    if marker and cooldown > 0 then com:SetTechCooldown(tech, cooldown, Shared.GetTime()) end
    return marker
end

function A.IsSiegeRoomName(name)
    return SiegeXIsSiegeRoomName(name)
end

function A.ResearchBusy(structure)

    if not structure then
        return false
    end

    if structure.researchingId ~= nil and structure.researchingId ~= kTechId.None then
        return true
    end

    return structure.GetIsResearching ~= nil and structure:GetIsResearching() == true

end

function A.blocked(point)
    return SiegeGetInfestationBlocked and SiegeGetInfestationBlocked(point)
end

function A.blockedChain(points)
    if not SiegeGetInfestationBlocked then return false end
    for _, point in ipairs(points) do
        if SiegeGetInfestationBlocked(point) then return true end
    end
    return false
end

-- Stock and TEH can choose their own cyst action independently of Basics and
-- Front. Reject it during scoring so another action can win the same tick.
local function installCystFilter()
    local original = AlienCommanderBrain.GetActions
    if not original then return end
    local wrappers = setmetatable({}, { __mode = "kv" })
    local function wrap(evaluate)
        return function(bot, brain, com)
            local action = evaluate(bot, brain, com)
            -- The game's own commander contaminates the marines' tech points. Under a Shield Generator each try is refused,
            -- and it tried again at once, twelve minutes long, and did little else.
            if action.techId == kTechId.Contamination and action.weight > 0 and action.targetPos and SiegeShieldCovers
                and SiegeShieldCovers(action.targetPos) then
                return { name = action.name, weight = 0, perform = function() end }
            end
            if action.techId and action.weight > 0 and A.tunnelMuted and A.tunnelMuted(action.techId) then
                return { name = action.name, weight = 0, perform = function() end }
            end
            if action.techId and action.weight > 0 and A.tunnelPointless and A.tunnelPointless(com, action.techId, action.targetPos) then
                return { name = action.name, weight = 0, perform = function() end }
            end
            if action.techId == kTechId.Cyst and action.weight > 0 and action.targetPos and SiegeHasInfestationBlocks and SiegeHasInfestationBlocks() then
                local target = action.targetPos
                if A.blocked(target) or A.blockedChain(GetCystPoints(target) or {}) then
                    return { name = action.name, weight = 0, perform = function() end }
                end
            end
            return action
        end
    end
    function AlienCommanderBrain:GetActions(...)
        local actions = original(self, ...)
        if not A.active() then
            return actions
        end
        local filtered = {}
        for key, evaluate in pairs(actions) do
            if type(key) == "number" and type(evaluate) == "function" then
                wrappers[evaluate] = wrappers[evaluate] or wrap(evaluate)
                filtered[key] = wrappers[evaluate]
            else
                filtered[key] = evaluate
            end
        end
        return filtered
    end
end

local installed, nextUpdate = false, 0
Event.Hook("UpdateServer", function()
    local now = Shared.GetTime()
    if now < nextUpdate then return end
    nextUpdate = now + 0.1
    if not A.active() then return end
    if not installed then
        if not AlienCommanderBrain or not AlienCommanderBrain.ExecuteTechId then return end
        installed = true
        installCystFilter()
        -- The safety filter relocates the point before the tunnel filter checks it. Passage is asked last, with the final one.
        for _, name in ipairs({"Passage", "Reserve", "TunnelRooms", "SiegeSafe", "Basics", "Research", "Front", "SiegeGorges", "Siege", "Attack", "Flank", "Assault", "AutoFront"}) do
            loading = name
            Script.Load("lua/siegex/alien/" .. name .. ".lua")
        end
        loading = nil
    end
    if A.advanceSiegeFloor and now>=(A.floorRetry or 0) then
        local ok,err=pcall(A.advanceSiegeFloor)
        if not ok then
            A.floorRetry=now+5
            Shared.Message("[SiegeX] Siege floor scan retry: "..tostring(err))
        end
    end
    for _, update in ipairs(A.updates) do
        -- Each by itself: an error in one does not stop those after it. That one rests ten seconds.
        if now >= (rests[update] or 0) then
            local ok, err
            if SiegeXBotDebug then
                SiegeXBotDebug.about = names[update]
                ok, err = SiegeXBotDebug.time("SiegeX alien rules", pcall, update)
            else ok, err = pcall(update) end
            if not ok then
                rests[update] = now + 10
                err = tostring(err)
                if not told[err] then
                    told[err] = true
                    Shared.Message("[SiegeX bots] Alien rules, " .. tostring(names[update]) .. ", tried again every 10 s: " .. err)
                end
            end
        end
    end
end)
