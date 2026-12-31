-- A bot commander researches, builds and moves carriers. Not active: nothing in SiegeX loads this file.
-- How to integrate it: MANUAL.txt, section 10.
Script.Load("lua/sg_Config.lua")
Script.Load("lua/siegex/carrier/Settings.lua")

if not Server or not rawget(kTechId, "DroneCarrier") then
    return
end

local function SiegeResearchBusy(structure)

    if not structure then
        return false
    end

    if structure.researchingId ~= nil and structure.researchingId ~= kTechId.None then
        return true
    end

    return structure.GetIsResearching ~= nil and structure:GetIsResearching() == true

end

local kCheckInterval = 5
local nextCheck = 0

local function GetBotCommander(team)

    local commander = team.GetCommander and team:GetCommander()
    local owner = commander and Server.GetOwner(commander)
    if owner and owner:GetIsVirtual() then
        return commander
    end
    return nil

end

local function GetBrain(commander)

    for _, bot in ipairs(rawget(_G, "gCommanderBots") or {}) do
        if bot:GetPlayer() == commander then
            return bot.brain
        end
    end

    return nil

end

local function Note(text)
    if SiegeXCarrier.botLog then
        Shared.Message("[siege bots] marines: " .. text)
    end
end

local function Request(team, commander, tree, teamNumber, id)

    local node = tree:GetTechNode(id)
    local cost = LookupTechData(id, kTechDataCostKey, 0)

    if not node or not node:GetAvailable() or team:GetTeamResources() < cost + (SiegeXCarrier.botMarineResearchReserve or 0) then
        return
    end

    local brain = GetBrain(commander)
    if not brain or not brain.ExecuteTechId then
        return
    end

    for _, factory in ipairs(GetEntitiesForTeam("RoboticsFactory", teamNumber)) do

        if factory:GetIsAlive() and factory:GetIsBuilt() and not SiegeResearchBusy(factory) and not factory.open
            and (not factory.GetIsPowered or factory:GetIsPowered()) then

            local legal, affordable = factory:GetTechAllowed(id, node, commander)
            if legal and affordable then
                local ok, result = pcall(brain.ExecuteTechId, brain, commander, id, factory:GetOrigin(), factory)
                if ok and (result or SiegeResearchBusy(factory)) then
                    Note("Requested " .. EnumToString(kTechId, id))
                    return
                end
            end

        end

    end

end

-- The middle of the marines on foot who are away from their Command Stations.
local function GetMarineMiddle(teamNumber)

    local stations = GetEntitiesForTeam("CommandStation", teamNumber)
    local sum, count = Vector(0, 0, 0), 0

    for _, marine in ipairs(GetEntitiesForTeam("Marine", teamNumber)) do

        if marine:GetIsAlive() then

            local atHome = false
            for _, station in ipairs(stations) do
                if (station:GetOrigin() - marine:GetOrigin()):GetLength() < 20 then
                    atHome = true
                    break
                end
            end

            if not atHome then
                sum = sum + marine:GetOrigin()
                count = count + 1
            end

        end

    end

    if count == 0 then
        return nil
    end

    local middle = sum / count

    -- A place a marine stands on, not the air between them: the marine nearest the middle.
    local best, bestDistance
    for _, marine in ipairs(GetEntitiesForTeam("Marine", teamNumber)) do
        if marine:GetIsAlive() then
            local distance = (marine:GetOrigin() - middle):GetLength()
            if not best or distance < bestDistance then
                best, bestDistance = marine, distance
            end
        end
    end

    return best and best:GetOrigin() or nil

end

local function SendCarriers(teamNumber, carriers)

    local middle

    for _, carrier in ipairs(carriers) do

        if carrier:GetIsAlive() and not carrier.rolloutSourceFactory and not carrier:GetHasOrder() then

            middle = middle or GetMarineMiddle(teamNumber)
            if not middle then
                return
            end

            if (carrier:GetOrigin() - middle):GetLength() > 12 then
                carrier:GiveOrder(kTechId.Move, nil, middle, nil, true, true)
            end

        end

    end

end

local function UpdateTeam(team)

    local commander = GetBotCommander(team)
    local tree = team.GetTechTree and team:GetTechTree()
    local wanted = tonumber(SiegeXCarrier.botDroneCarriers) or 1

    if not commander or not tree or wanted <= 0 then
        return
    end

    local teamNumber = team:GetTeamNumber()
    local carriers = GetEntitiesForTeam("DroneCarrier", teamNumber)

    local research = tree:GetTechNode(kTechId.DroneCarrierTech)
    if research and not research:GetResearched() then
        Request(team, commander, tree, teamNumber, kTechId.DroneCarrierTech)
    elseif research and #carriers < math.min(wanted, SiegeXCarrier.carrierMax) then
        Request(team, commander, tree, teamNumber, kTechId.DroneCarrier)

    end

    SendCarriers(teamNumber, carriers)

end

Event.Hook("UpdateServer", function()

    local now = Shared.GetTime()
    if now < nextCheck then
        return
    end
    nextCheck = now + kCheckInterval

    local rules = GetGamerules and GetGamerules()
    if not rules or not rules.GetGameStarted or not rules:GetGameStarted() then
        return
    end

    if rules.GetFrontDoorsOpen and not rules:GetFrontDoorsOpen() then
        return
    end

    local team = rules.GetTeam1 and rules:GetTeam1()
    if team then
        -- One failure must not stop the server's other updates, nor repeat every tick.
        local ok, err = pcall(UpdateTeam, team)
        if not ok then
            Shared.Message("Siege drone carrier bot stopped: " .. tostring(err))
            nextCheck = math.huge
        end
    end

end)
