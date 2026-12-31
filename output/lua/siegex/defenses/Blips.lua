-- Add these before MapBlip defines its network fields on both peers.
for _, name in ipairs({"ShieldGenerator", "TeslaCoil", "DroneCarrier"}) do
    if not rawget(kMinimapBlipType, name) then
        local id = #kMinimapBlipType + 1
        rawset(kMinimapBlipType, id, name)
        rawset(kMinimapBlipType, name, id)
    end
end
