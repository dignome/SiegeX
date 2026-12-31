-- the Drone Carrier's minimap blip is kept up to date as often as a MAC's
-- (the carrier moves; the game does this for the types on a list of its own). Loaded after
-- lua/MapBlip.lua. The blip types: sg_BlipTypes.lua; their pictures: sg_MinimapIcons.lua.

Script.Load("lua/siegex/carrier/Settings.lua")

if not Client or type(kMinimapBlipType) ~= "table" or not MapBlip or not MapBlip.InitActivityDefaults or gSiegeXCarrierActivityWrapped then return end

gSiegeXCarrierActivityWrapped = true

local stockDefaults = MapBlip.InitActivityDefaults
function MapBlip:InitActivityDefaults()

    stockDefaults(self)

    local carrier = rawget(kMinimapBlipType, "DroneCarrier")
    if carrier and self.mapBlipType == carrier and kMinimapActivity then
        self.defaultActivity = kMinimapActivity.Low
        self.movingActivity = kMinimapActivity.Medium
    end

end
