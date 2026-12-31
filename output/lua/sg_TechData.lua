Script.Load("lua/sg_Config.lua")

-- Build rule for Command Stations and Hives. Returns whether the spot is allowed and, if not,
-- the message for the commander.
function SiegeCanCommandStructureBeBuilt(techId, origin, normal, commander)

    if not kSiegeConfig.commandStructureRules or not SiegeGetRoundStarted() then
        return true
    end

    local front, _, suddenDeath = SiegeGetTimes()
    if not front then
        return true
    end

    if suddenDeath <= 0 then
        return false, "Sudden death: no new command structures!"
    end

    if front > 0 and commander and commander.GetTeamNumber then

        local enemyTeam = GetEnemyTeamNumber(commander:GetTeamNumber())
        local nearby = GetEntitiesForTeamWithinRange("CommandStructure", enemyTeam, origin, kSiegeConfig.commandStructureSafeRadius)
        if nearby and #nearby > 0 then
            return false, "Too close to the enemy base until the front doors open!"
        end

    end

    return true

end

local function AddCommandStructureRule(record)

    local previousMethod = record[kTechDataBuildRequiresMethod]

    record[kTechDataBuildRequiresMethod] = function(techId, origin, normal, commander)

        if previousMethod then
            local legal, message = previousMethod(techId, origin, normal, commander)
            if not legal then
                return legal, message
            end
        end

        return SiegeCanCommandStructureBeBuilt(techId, origin, normal, commander)

    end

end

-- Preserve every TEH tech record and its original placement predicate.
local build = BuildTechData
function BuildTechData(...)
    local records = build(...)
    for _, record in ipairs(records) do
        local id = record[kTechDataId]
        if id == kTechId.Hive or id == kTechId.CommandStation then
            AddCommandStructureRule(record)
        elseif id == kTechId.Contamination then
            local previous = record[kTechDataBuildRequiresMethod]
            record[kTechDataBuildRequiresMethod] = function(buildId, origin, ...)
                if SiegeShieldCovers(origin) then return false end
                if previous then return previous(buildId, origin, ...) end
                return true
            end
        end
    end
    -- Weapon metadata only. No buy node, research or commander drop.
    table.insert(records, {
        [kTechDataId] = kTechId.NinjaCloak,
        [kTechDataMaxHealth] = kMarineWeaponHealth,
        [kTechDataMapName] = "ninjacloak",
        [kTechDataDisplayName] = "Ninja Cloak",
        [kTechDataTooltipInfo] = "Use primary attack to cloak.",
        [kTechDataModel] = "models/siege/ninja_device.model"
    })
    if SiegeXGrav and SiegeXGrav.active then
        table.insert(records, {
            [kTechDataId] = kTechId.GravGrenade,
            [kTechDataMapName] = "gravgrenade",
            [kTechDataDisplayName] = "Grav Grenade",
            [kTechDataTooltipInfo] = "Pulls nearby aliens into a gravity well."
        })
        table.insert(records, {
            [kTechDataId] = kTechId.GravGrenadeProjectile,
            [kTechDataMapName] = "gravgrenadeprojectile",
            [kTechDataDisplayName] = "Grav Grenade"
        })
    end
    -- Metadata for the starting structures only. Neither is a tech tree node.
    table.insert(records, {
        [kTechDataId] = kTechId.ShieldGenerator,
        [kTechDataMapName] = "siege_shieldgenerator",
        [kTechDataDisplayName] = "Shield Generator",
        [kTechDataTooltipInfo] = "Blocks Contamination and advancing Whips and reduces Xenocide damage.",
        [kTechDataRequiresPower] = false,
        [kVisualRange] = 12,
        [kTechDataCostKey] = 0,
        [kTechDataBuildTime] = 10,
        [kTechDataMaxHealth] = 300,
        [kTechDataMaxArmor] = 0,
        [kTechDataModel] = "models/siege/shield_generator.model",
        [kTechDataEngagementDistance] = kObservatoryEngagementDistance or 1,
        [kTechDataPointValue] = kObservatoryPointValue or 10,
        [kTechDataObstacleRadius] = 0.8
    })
    table.insert(records, {
        [kTechDataId] = kTechId.TeslaCoil,
        [kTechDataMapName] = "siege_teslacoil",
        [kTechDataDisplayName] = "Tesla Coil",
        [kTechDataTooltipInfo] = "Zaps and electrifies up to three nearby enemies.",
        [kTechDataRequiresPower] = false,
        [kVisualRange] = 10,
        [kTechDataCostKey] = 0,
        [kTechDataBuildTime] = 12,
        [kTechDataMaxHealth] = 600,
        [kTechDataMaxArmor] = 150,
        [kTechDataModel] = "models/siege/tesla_coil.model",
        [kTechDataDamageType] = kDamageType.Normal,
        [kTechDataEngagementDistance] = 1.5,
        [kTechDataPointValue] = 10,
        [kTechDataObstacleRadius] = 0.7
    })
    return records
end
