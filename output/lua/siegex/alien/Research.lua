-- Hive and evolution research through the active commander tech tree.
local A = SiegeXAlienBots

if not Server then
    return
end

if not kSiegeConfig.botAbilityResearch then
    return
end

-- The order abilities are bought in when several are available at once.
local kAbilityOrder = { "BileBomb", "Leap", "MetabolizeEnergy", "Umbra", "BoneShield", "Spores",
                        "MetabolizeHealth", "Stab", "Stomp", "Xenocide" }

local kCheckInterval = 2

local function BioMassTech(hive)
    local buttons = hive:GetTechButtons()
    for _, suffix in ipairs({"One", "Two", "Three"}) do
        local recover = rawget(kTechId, "RecoverBiomass" .. suffix)
        local upgrade = rawget(kTechId, "ResearchBioMass" .. suffix)
        for _, id in pairs(buttons or {}) do
            if id == recover or id == upgrade then return id end
        end
    end
end

local lastBioMassAt = 0

local GetBrain = A.brain
local function StartAtHive(team, commander, tree, hive, techId)

    local node = tree:GetTechNode(techId)
    local cost = LookupTechData(techId, kTechDataCostKey, 0) or 0

    if not node or A.ResearchBusy(hive) or team:GetTeamResources() < cost + (A.AlienReserve and A.AlienReserve() or 0) then
        return false
    end

    local brain = GetBrain(commander)
    if not brain then return false end
    local started = brain:ExecuteTechId(commander, techId, hive:GetOrigin(), hive)
    return started or A.ResearchBusy(hive), cost
end

-- Hive types: the stock bot is meant to turn its hives into a Crag, a Shift and a Shade Hive
-- and does not always get to it. Here each plain hive takes the first type the team has not
-- got, one hive at a time. botAlienHiveTypes = false switches it off.
local kHiveTypes =
{
    { upgrade = "UpgradeToCragHive", hive = "CragHive", chamber = "Shell", class = "Shell" },
    { upgrade = "UpgradeToShiftHive", hive = "ShiftHive", chamber = "Spur", class = "Spur" },
    { upgrade = "UpgradeToShadeHive", hive = "ShadeHive", chamber = "Veil", class = "Veil" },
}
local lastHiveTypeAt = 0

local function UpdateHiveTypes(team, commander, tree)

    if kSiegeConfig.botAlienHiveTypes == false or Shared.GetTime() - lastHiveTypeAt < 4 then
        return false
    end

    local taken = { }
    local plain = { }

    for _, hive in ipairs(GetEntitiesForTeam("Hive", team:GetTeamNumber())) do

        if hive:GetIsAlive() then

            local techId = hive:GetTechId()
            local researching = hive.GetResearchingId and hive:GetResearchingId()

            for _, kind in ipairs(kHiveTypes) do
                if techId == rawget(kTechId, kind.hive) or (researching and researching == rawget(kTechId, kind.upgrade)) then
                    taken[kind.hive] = true
                end
            end

            if techId == kTechId.Hive and hive:GetIsBuilt() and not A.ResearchBusy(hive) then
                plain[#plain + 1] = hive
            end

        end

    end

    for _, kind in ipairs(kHiveTypes) do

        local techId = rawget(kTechId, kind.upgrade)

        if techId and not taken[kind.hive] and plain[1] then

            lastHiveTypeAt = Shared.GetTime()
            local started, cost = StartAtHive(team, commander, tree, plain[1], techId)

            if kSiegeConfig.botAlienLog then
                if started then
                    Shared.Message(string.format("[SiegeX bots] aliens: SiegeX started %s at a hive for the bot commander (cost %d)", kind.upgrade, cost or 0))
                elseif team:GetTeamResources() >= (LookupTechData(techId, kTechDataCostKey, 0) or 0) + 20 then
                    -- (With the resources there and still not started: worth a line.)
                    -- ... with what stood in the way, as far as it can be told.
                    local why = ""
                    pcall(function()

                        local hive = plain[1]
                        local node = tree:GetTechNode(techId)
                        local typeNode = tree:GetTechNode(rawget(kTechId, kind.hive))
                        local allowed, canAfford = hive:GetTechAllowed(techId, node, commander)

                        why = string.format(" [tech id %s; allowed %s, can afford %s; node: available %s, researching %s, researched %s, can research %s; hive: can research %s, researching %s; team has %s %s]",
                            tostring(techId), tostring(allowed), tostring(canAfford),
                            tostring(node and node:GetAvailable()), tostring(node and node:GetResearching()),
                            tostring(node and node:GetResearched()), tostring(node and node:GetCanResearch()),
                            tostring(hive:GetCanResearch(techId)), tostring(hive:GetIsResearching()),
                            kind.hive, tostring(typeNode and typeNode:GetHasTech()))

                    end)

                    Shared.Message(string.format("[SiegeX bots] aliens: %s could not be started at a hive (res %d)%s", kind.upgrade, team:GetTeamResources(), why))
                end
            end

            return started

        end

    end

    return false

end

-- Upgrade chambers: botAlienChambers (3) Shells by the Crag Hive, Spurs by the Shift Hive and
-- Veils by the Shade Hive, one at a time, the kind the team has fewest of first. They stand by
-- their hive (SiegeSafe.lua keeps chambers in the hive rooms anyway).
local lastChamberAt = 0

local function UpdateChambers(team, commander, tree)

    local wanted = tonumber(kSiegeConfig.botAlienChambers) or 3
    local now = Shared.GetTime()

    if wanted <= 0 or now - lastChamberAt < (kSiegeConfig.botAlienChamberEvery or 8) then
        return
    end

    local teamNumber = team:GetTeamNumber()
    local best

    for _, kind in ipairs(kHiveTypes) do

        local hiveTechId = rawget(kTechId, kind.hive)
        local chamberTechId = rawget(kTechId, kind.chamber)
        local home

        for _, hive in ipairs(GetEntitiesForTeam("Hive", teamNumber)) do
            if hive:GetIsAlive() and hive:GetIsBuilt() and hive:GetTechId() == hiveTechId then
                home = hive
                break
            end
        end

        if home and chamberTechId then

            local count = #GetEntitiesForTeam(kind.class, teamNumber)
            if count < wanted and (not best or count < best.count) then
                best = { kind = kind, techId = chamberTechId, hive = home, count = count }
            end

        end

    end

    if not best then
        return
    end

    local node = tree:GetTechNode(best.techId)
    local cost = LookupTechData(best.techId, kTechDataCostKey, 0) or 0

    if not node or not node:GetAvailable() or team:GetTeamResources() < cost + (A.AlienReserve and A.AlienReserve() or 0) then
        return
    end

    lastChamberAt = now

    local position
    for _, radius in ipairs({ 8, 11, 14 }) do
        position = GetRandomBuildPosition and GetRandomBuildPosition(best.techId, best.hive:GetOrigin(), radius)
        if position then
            break
        end
    end

    if not position then
        if kSiegeConfig.botAlienLog then
            Shared.Message(string.format("[SiegeX bots] aliens: no spot found by the hive for a %s", best.kind.chamber))
        end
        return
    end

    local before = #GetEntitiesForTeam(best.kind.class, teamNumber)

    local brain = GetBrain(commander)
    if brain and brain.ExecuteTechId then
        pcall(brain.ExecuteTechId, brain, commander, best.techId, position, commander)
    end

    if kSiegeConfig.botAlienLog then

        local count = #GetEntitiesForTeam(best.kind.class, teamNumber)
        if count > before then
            Shared.Message(string.format("[SiegeX bots] aliens: SiegeX put down a %s by its hive (cost %d, %d of %d)", best.kind.chamber, cost, count, wanted))
        else
            Shared.Message(string.format("[SiegeX bots] aliens: a %s could not be put down by its hive", best.kind.chamber))
        end

    end

end

local function UpdateBioMass(team, commander, tree)

    if kSiegeConfig.botAlienBioMass == false or Shared.GetTime() - lastBioMassAt < 4 then
        return
    end

    local brain = GetBrain(commander)
    if not brain or not brain.ExecuteTechId then
        return
    end

    -- The hive that is furthest behind first.
    local hives = { }
    for _, hive in ipairs(GetEntitiesForTeam("Hive", team:GetTeamNumber())) do
        if hive:GetIsAlive() and hive:GetIsBuilt() and hive.GetBioMassLevel and not A.ResearchBusy(hive) then
            hives[#hives + 1] = hive
        end
    end
    table.sort(hives, function(a, b) return a:GetBioMassLevel() < b:GetBioMassLevel() end)

    for _, hive in ipairs(hives) do

        local level = hive:GetBioMassLevel()
        local techId = BioMassTech(hive)
        local node = techId and tree:GetTechNode(techId)
        local cost = techId and LookupTechData(techId, kTechDataCostKey, 0) or 0

        if node and team:GetTeamResources() >= cost + (A.AlienReserve and A.AlienReserve() or 0) then

            lastBioMassAt = Shared.GetTime()

            if StartAtHive(team, commander, tree, hive, techId) then

                if kSiegeConfig.botAlienLog then
                    Shared.Message(string.format("[SiegeX bots] aliens: SiegeX started %s at a hive of biomass %d for the bot commander (cost %d)",
                        EnumToString(kTechId, techId), level, cost))
                end
                return

            end

        end

    end

end

local function UpdateTeam(team)

    local commander = team:GetCommander()
    local tree = team.GetTechTree and team:GetTechTree()
    if not commander or not tree then
        return
    end

    if not UpdateHiveTypes(team, commander, tree) then
        UpdateBioMass(team, commander, tree)
    end
    UpdateChambers(team, commander, tree)

    for _, hive in ipairs(GetEntitiesForTeam("Hive", team:GetTeamNumber())) do

        local chamber = hive:GetIsAlive() and hive:GetIsBuilt() and hive.GetEvolutionChamber and hive:GetEvolutionChamber()

        if chamber and not A.ResearchBusy(chamber) then

            for _, name in ipairs(kAbilityOrder) do

                local techId = rawget(kTechId, name)
                local node = techId and tree:GetTechNode(techId)

                if node and node:GetIsResearch() and node:GetAvailable() and not node:GetResearched() and not node:GetResearching()
                    and StartAtHive(team, commander, tree, chamber, techId) then
                    break

                end

            end

        end

    end

end

local nextCheck = 0

A.onUpdate(function()

    local now = Shared.GetTime()
    if now < nextCheck then
        return
    end
    nextCheck = now + kCheckInterval

    local rules = GetGamerules and GetGamerules()
    if not rules or not rules.GetGameStarted or not rules:GetGameStarted() then
        return
    end

    local _, _, sudden = SiegeXBotPhase(rules)
    if sudden then return end
    local team = rules.GetTeam2 and rules:GetTeam2()
    if team then
        -- One failure must not stop the server's other updates, nor repeat every tick.
        local ok, err = pcall(UpdateTeam, team)
        if not ok then
            Shared.Message("Siege bot ability research retrying: " .. tostring(err))
            nextCheck = Shared.GetTime() + 15
        end
    end

end)

