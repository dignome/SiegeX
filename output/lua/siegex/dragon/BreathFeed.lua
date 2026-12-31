-- Stock AddMessage sets the inventory texture every time it reuses a row.
-- Override only this newly appended row, leaving the shared atlas alone.
local texture = PrecacheAsset("ui/siegex_lerk_breath.dds")
local add = GUIDeathMessages.AddMessage
function GUIDeathMessages:AddMessage(kc, kn, tc, tn, icon, player)
    local breath = icon == kDeathMessageIcon.SiegeXLerkBreath
    local result = add(self, kc, kn, tc, tn, breath and kDeathMessageIcon.None or icon, player)
    if breath then
        local row = self.messages[#self.messages]
        if not row or not row.Weapon then return result end
        row.Weapon:SetTexture(texture)
        row.Weapon:SetTexturePixelCoordinates(0, 0, 128, 64)
    end
    return result
end
