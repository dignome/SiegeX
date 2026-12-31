-- Supply limit of each team: a fixed part and a part for every built command station or hive.
-- TEH counts it this way (120 and 40), and its team and HUD code read these two values. The
-- standard game has one fixed limit instead and is left alone.
Script.Load("lua/sg_Config.lua")

if kStartSupply and kSupplyEachTechPoint then
    kStartSupply = tonumber(kSiegeConfig.teamSupply) or kStartSupply
    kSupplyEachTechPoint = tonumber(kSiegeConfig.teamSupplyPerBase) or kSupplyEachTechPoint
end
