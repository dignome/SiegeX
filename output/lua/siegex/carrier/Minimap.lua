if not Client or not GUIMinimap then return end
local texture = PrecacheAsset("ui/siegex_carrier.dds")
local id = kMinimapBlipType.DroneCarrier
local grid = GetSpriteGridByClass
function GetSpriteGridByClass(name, lookup, ...)
    if name == "DroneCarrier" and not lookup[name] then return 1, 4 end
    return grid(name, lookup, ...)
end

local function draw(map, icon)
    if not map.iconFileName or map.iconFileName == "ui/minimap_blip.dds" then
        icon:SetTexture(texture)
        icon:SetTexturePixelCoordinates(0, 0, 32, 32)
    end
    local mac = map.blipInfoTable[kMinimapBlipType.MAC]
    local colors = map.blipColorTable[icon.blipTeam]
    if mac and colors and colors[mac[2]] then
        icon.blipColor = colors[mac[2]]
        icon:SetColor(icon.blipColor)
    end
end

local init = GUIMinimap.InitMinimapIcon
function GUIMinimap:InitMinimapIcon(icon, kind, ...)
    local result = init(self, icon, kind, ...)
    if kind == id then draw(self, icon) end
    return result
end

local change = GUIMinimap.SetIconFileName
function GUIMinimap:SetIconFileName(name)
    local result = change(self, name)
    for _, icon in self.iconMap:Iterate() do
        if icon.blipType == id then
            init(self, icon, id, icon.blipTeam)
            draw(self, icon)
        end
    end
    return result
end
