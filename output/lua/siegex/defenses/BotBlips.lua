-- Keep the stock bot threat categories.
local original = GetBotMapBlipType
if not original then return end
function GetBotMapBlipType(entity)
    local kind = original(entity)
    if kind == kMinimapBlipType.ShieldGenerator then return kMinimapBlipType.Observatory end
    if kind == kMinimapBlipType.TeslaCoil then return kMinimapBlipType.Sentry end
    if kind == kMinimapBlipType.DroneCarrier then return kMinimapBlipType.MAC end
    return kind
end
