-- Marine bots get into Exos only once the marines' front position is built (botMarineExosAfterFront, bots.exosAfterFront
-- in SiegeX.json). An Exo cannot build: on sg_bumrush all four bots had one before a single building stood at the front
-- (2026-12-30). When the front is not done shortly before the front doors open they get them all the same: up to then
-- TEH puts a bot into one where it stands, afterwards it has to walk to a Prototype Lab.
-- Only with a bot commander who builds a front, and only before the front doors open. Human marines are not touched.
local config = kSiegeConfig
if not Server then return end

local E = {}
SiegeXExoAfterFront = E
local kBefore = 10          -- seconds before the front doors open that they need not wait any longer
local kNear = 14            -- metres round the front position, as in MarineBots.lua
local kOptional = { "PrototypeLab", "Extractor", "MAC", "ARC" }     -- the front lab comes last, long after the rest
local round, done           -- the round, and whether they may in it
local holds = false

-- What the front still lacks, or nil when it is built.
local function lacks(front, rules)
    if not front then return "no front position yet" end
    local built, unbuilt, battery = {}, nil, nil
    for _, ent in ipairs(GetEntitiesWithMixinForTeamWithinRange("Construct", kTeam1Index, front, kNear)) do
        local optional = not ent:GetIsAlive()
        for _, class in ipairs(kOptional) do optional = optional or ent:isa(class) end
        if not optional then
            local class = ent:GetClassName()
            if ent:GetIsBuilt() then
                built[class] = (built[class] or 0) + 1
                if class == "SentryBattery" then battery = ent end
            else unbuilt = class end
        end
    end
    if not built.PhaseGate then return "PhaseGate" end
    if not built.Armory and not built.AdvancedArmory then return "Armory" end
    if unbuilt then return unbuilt end
    local home = rules:GetTeam1().startTechPoint
    local portals = config.botMarineFrontPortals or 0
    -- The same conditions as in MarineBots.lua: only TEH lets a portal stand without a Command Station beside it.
    if (built.InfantryPortal or 0) < portals and home and (front - home:GetOrigin()):GetLength() > 25
        and not LookupTechData(kTechId.InfantryPortal, kStructureBuildNearClass, false) then return "InfantryPortal" end
    if config.botMarineFrontDefenses and (config.botMarineFrontSentries or 0) > 0 then
        if not battery then return "SentryBattery" end
        local guns = 0
        for _, gun in ipairs(GetEntitiesForTeam("Sentry", kTeam1Index)) do
            if gun:GetIsAlive() and gun:GetIsBuilt() and gun:GetLocationName() == battery:GetLocationName() then guns = guns + 1 end
        end
        if guns < math.min(config.botMarineFrontSentries, 3) then return "Sentry" end
    end
    -- The extra positions need builders too (phaseGates in SiegeX.json).
    return SiegeXMarineExtras and SiegeXMarineExtras.lacks() or nil
end

local function note(text)
    if SiegeXBotDebug then SiegeXBotDebug.note(1, text) end
    if config.botMarineLog then Shared.Message("[SiegeX bots] " .. text) end
end

local function look(rules, now)
    if config.botMarineExosAfterFront == false or not rules or not rules.GetSiegeDoorTimes or not rules:GetGameStarted() then return false end
    local start = rules:GetGameStartTime()
    if round ~= start then round, done = start, false end
    if done or SiegeXBotPhase(rules) then return false end
    -- A human commander builds what he likes, and a map with a plan of its own has its own front.
    if not SiegeXMarineCommander or not SiegeXMarineCommander() or config.botMarineFront == false then return false end
    local missing = lacks(SiegeXMarineFrontSpot(), rules)
    if not missing then
        done = true
        note("the front position is built: marine bots may get into Exos")
        return false
    end
    local left = rules:GetSiegeDoorTimes() - (now - start)
    if left <= kBefore then
        done = true
        note(string.format("the front doors open in %d s and the front position is not done (%s): marine bots get into Exos anyway", math.max(0, math.ceil(left)), missing))
        return false
    end
    return true
end

-- Do marine bots leave Exos alone now?
function E.holds() return holds end

local function isBot(player)
    local client = player and Server.GetOwner(player)
    return client and client:GetIsVirtual() or false
end
-- Whatever makes a bot press Use beside an Exo that the commander dropped, it does not get in. On sg_descent one had an
-- Exo half a minute before the front was built, though its brain no longer chose to (2026-12-30).
local function shut()
    local suit = rawget(_G, "Exosuit")
    if not suit or not suit.GetIsValidRecipient or suit.sxExoAfter then return end
    suit.sxExoAfter = true
    local stock = suit.GetIsValidRecipient
    function suit:GetIsValidRecipient(recipient, ...)
        if holds and recipient and isBot(recipient) then return false end
        return stock(self, recipient, ...)
    end
end
-- TEH's money pass (CNBalance/PlayingTeam.lua, every four seconds) buys a bot what it saves for, wherever it stands: two had
-- an Exo at the front on sg_atcs, a second after the tech (2026-12-30). It is asked again later, so only the purchase waits.
local function sells()
    local class = rawget(_G, "Marine")
    if not class or class.sxExoShop or not class.ProcessBuyAction or not rawget(_G, "Class_ReplaceMethod") then return end
    class.sxExoShop = true
    local stock = class.ProcessBuyAction
    Class_ReplaceMethod("Marine", "ProcessBuyAction", function(self, ids, ...)
        if holds and type(ids) == "table" and isBot(self) then
            for _, id in ipairs(ids) do
                local ok, name = pcall(EnumToString, kTechId, id)
                if ok and name and string.find(name, "Exo", 1, true) then return false end
            end
        end
        return stock(self, ids, ...)
    end)
end
-- For the log: a bot that has one all the same, and what gave it to him.
local told = {}
local function trace()
    local class = rawget(_G, "Marine")
    if not class or class.sxExoTrace or not rawget(_G, "Class_ReplaceMethod") or not debug or not debug.traceback then return end
    class.sxExoTrace = true
    for _, name in ipairs({ "GiveExo", "GiveDualExo", "GiveClawRailgunExo", "GiveDualRailgunExo", "GivePrototypeExo" }) do
        local stock = class[name]
        if stock then
            Class_ReplaceMethod("Marine", name, function(self, ...)
                if holds and isBot(self) then
                    local way = {}
                    for file, line in debug.traceback("", 2):gmatch("([%w_]+%.lua):(%d+)") do if #way < 6 then way[#way + 1] = file .. ":" .. line end end
                    pcall(note, string.format("marines: %s is given an Exo by %s", self:GetName(), table.concat(way, " < ")))
                end
                return stock(self, ...)
            end)
        end
    end
end
local function tell()
    if told.round ~= round then told = { round = round } end
    for _, exo in ipairs(GetEntitiesForTeam("Exo", kTeam1Index)) do
        if exo:GetIsAlive() and isBot(exo) and not (SiegeXPractice and SiegeXPractice.inside(exo)) and not told[exo:GetName()] then
            told[exo:GetName()] = true
            local at = exo:GetOrigin()
            note(string.format("marines: %s has an Exo at %.1f %.1f %.1f before the front is built", exo:GetName(), at.x, at.y, at.z))
        end
    end
end
local function wrap(list, name)
    if type(list) ~= "table" or list.sxExoAfter then return end
    list.sxExoAfter = true
    for i, evaluate in ipairs(list) do
        list[i] = function(bot, brain, player, ...)
            local action = evaluate(bot, brain, player, ...)
            if holds and type(action) == "table" and action.name == name and (action.weight or 0) > 0 and isBot(player) then
                return { name = name, weight = 0 }
            end
            return action
        end
    end
end

-- TEH hands Exos out once a second (CNBalance/SiegeBotOnosRush.lua), after its opening phase in which bots build.
-- To that file, and to no other, the phase lasts as long as the bots wait.
local wrapped
local function install()
    wrap(rawget(_G, "kMarineBrainObjectiveActions"), "BuyExo")
    wrap(rawget(_G, "kMarineBrainActions"), "MountExosuit")
    shut()
    sells()
    trace()
    pcall(tell)
    local phase = rawget(_G, "SiegeTEHGetMarineBuildPhase")
    if not phase or phase == wrapped or not debug or not debug.getinfo then return end
    wrapped = function(...)
        if holds then
            local caller = debug.getinfo(2, "S")
            if caller and string.find(caller.source or "", "SiegeBotOnosRush", 1, true) then return true end
        end
        return phase(...)
    end
    SiegeTEHGetMarineBuildPhase = wrapped
end

local nextLook, failed = 0, nil
Event.Hook("UpdateServer", function()
    local now = Shared.GetTime()
    if now < nextLook and nextLook - now < 2 then return end
    nextLook = now + 0.5
    local rules = GetGamerules()
    if failed and rules and failed == rules:GetGameStartTime() then return end
    local ok, result = pcall(look, rules, now)
    holds = ok and result or false
    if not ok then
        failed = rules and rules:GetGameStartTime()
        Shared.Message("[SiegeX bots] Exos after the front switched off for this round: " .. tostring(result))
    elseif holds then install() end
end)
