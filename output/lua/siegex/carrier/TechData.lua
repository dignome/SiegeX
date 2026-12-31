-- Tech data of the carrier and its drones. Names and models are written out, so it does not matter what loads first.
Script.Load("lua/siegex/carrier/Settings.lua")
local kA = SiegeXCarrier
local build = BuildTechData
function BuildTechData(...)
    local records = build(...)
    if not rawget(kTechId, "DroneCarrier") then return records end
    table.insert(records, {
        [kTechDataId] = kTechId.DroneCarrierTech,
        [kTechDataDisplayName] = "Drone Carrier",
        [kTechDataResearchName] = "Drone Carrier",
        [kTechDataTooltipInfo] = "Lets the Robotics Factory build Drone Carriers. Their drones fly at Lerks and Fades in the air and blow up beside them.",
        [kTechDataCostKey] = kA.carrierResearchCost,
        [kTechDataResearchTimeKey] = kA.carrierResearchTime,
    })
    table.insert(records, {
        [kTechDataId] = kTechId.DroneCarrier,
        [kTechDataSupply] = kA.carrierSupply,
        [kTechDataMapName] = "siege_dronecarrier",
        [kTechDataDisplayName] = "Drone Carrier",
        [kTechDataTooltipInfo] = "Hovering air defence. Its drones go for Lerks and Fades in the air and are replaced as they are lost. A marine beside it can fly one.",
        [kTechDataHint] = "Move it to where the Lerks and Fades are",
        [kTechDataCostKey] = kA.carrierCost,
        [kTechDataResearchTimeKey] = kA.carrierBuildTime,
        [kTechDataMaxHealth] = kA.carrierHealth,
        [kTechDataMaxArmor] = kA.carrierArmor,
        [kTechDataModel] = "models/siege/drone_carrier.model",
        [kTechDataPointValue] = kA.carrierPointValue or 5,
        [kTechDataMenuPriority] = 2,
    })
    table.insert(records, {
        [kTechDataId] = kTechId.SiegeDrone,
        [kTechDataMapName] = "siege_drone",
        [kTechDataDisplayName] = "Drone",
        [kTechDataTooltipInfo] = "A Drone Carrier's drone",
        [kTechDataMaxHealth] = kA.droneHealth,
        [kTechDataMaxArmor] = kA.droneArmor,
        [kTechDataModel] = "models/siege/siege_drone.model",
        [kTechDataDamageType] = kDamageType.Normal,
        [kTechDataPointValue] = 0,
    })
    return records
end
