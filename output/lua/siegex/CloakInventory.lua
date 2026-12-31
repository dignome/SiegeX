-- The Ninja Cloak's own picture in the weapon bar (source/models/make_ninja_icon.py). TEH's weapons do it the same
-- way (lua/BI9/GUIInventory.lua): the game sets its sheet of icons on a slot only once, so a slot that gets a
-- picture of its own must get the sheet back when something else lies in it. Only slots marked here are put back.
local kIcon=PrecacheAsset("ui/siegex_ninja_icon.dds")

local function isCloak(hudSlot,techId)
    if techId~=nil and techId==rawget(kTechId,"NinjaCloak") then return true end
    local player=Client.GetLocalPlayer()
    local weapon=player and hudSlot and player.GetWeaponInHUDSlot and player:GetWeaponInHUDSlot(hudSlot)
    return weapon~=nil and weapon:isa("NinjaCloak")
end

local function draw(item,hudSlot,techId)
    local graphic=item and item.Graphic
    if not graphic then return end
    if isCloak(hudSlot,techId) then
        graphic:SetTexture(kIcon)
        graphic:SetTexturePixelCoordinates(0,0,128,64)
        item.customIconTexture=kIcon
    elseif item.customIconTexture==kIcon then
        graphic:SetTexture(kInventoryIconsTexture)
        graphic:SetTexturePixelCoordinates(GetTexCoordsForTechId(techId))
        item.customIconTexture=nil
    end
end

local adjust=GUIInventory.LocalAdjustSlot
function GUIInventory:LocalAdjustSlot(index,hudSlot,techId,...)
    adjust(self,index,hudSlot,techId,...)
    draw(self.inventoryIcons[index],hudSlot,techId)
end

local update=GUIInventory.Update
function GUIInventory:Update(deltaTime,parameters)
    -- The bar only comes up for a change to a weapon that is in this table.
    local cloak=rawget(kTechId,"NinjaCloak")
    if cloak and gTechIdPosition and not gTechIdPosition[cloak] then gTechIdPosition[cloak]=kDeathMessageIcon.Welder end
    update(self,deltaTime,parameters)
    -- Again at the end: TEH's icons for its own weapons are painted there too.
    local slots=parameters and parameters[2]
    if not slots or not self.inventoryIcons or GUIInventory.kInventoryMode==1 then return end
    for index,slot in ipairs(slots) do draw(self.inventoryIcons[index],slot.HUDSlot,slot.TechId) end
end
