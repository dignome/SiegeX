-- Use the same icon on the death screen.
local texture = PrecacheAsset("ui/siegex_lerk_breath.dds")
local update = GUIDeathScreen2.UpdateContentsFromKillerInfo
function GUIDeathScreen2:UpdateContentsFromKillerInfo()
    local ready = update(self)
    if ready then
        if self.killedWithLabel2:GetText() == "SiegeXLerkBreath" then
            self.killedWithLabel2:SetText("Dragon Breath")
            self.weaponIcon:SetPosition(self.killedWithLabel2:GetSize().x, 0)
            self.weaponIcon:SetTexture(texture)
            self.weaponIcon:SetTexturePixelCoordinates(0, 0, 128, 64)
        else
            self.weaponIcon:SetTexture(kInventoryIconsTexture)
        end
    end
    return ready
end
