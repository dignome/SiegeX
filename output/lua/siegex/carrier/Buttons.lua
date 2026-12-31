-- The carrier borrows the MAC's pictures. It has one of its own for a commander menu, ui/siegex_carrier_button.dds, to
-- be put into the shared ui/buildmenu.dds by whoever owns that.
local offset = GetMaterialXYOffset
if not offset then return end
function GetMaterialXYOffset(id, ...)
    if id == kTechId.DroneCarrierTech then
        id = rawget(kTechId, "MACEMPTech") or kTechId.MAC
    elseif id == kTechId.DroneCarrier or id == kTechId.SiegeDrone then
        id = kTechId.MAC
    end
    return offset(id, ...)
end
