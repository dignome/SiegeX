if not Client or not GUIMinimap then return end
local sheet = PrecacheAsset("ui/siegex_defenses.dds")
local cells = {
    [kMinimapBlipType.ShieldGenerator] = 1,
    [kMinimapBlipType.TeslaCoil] = 2
}

-- The plain marine HUD uses the same square as other structures.
local grid = GetSpriteGridByClass
function GetSpriteGridByClass(name, lookup, ...)
    if (name == "ShieldGenerator" or name == "TeslaCoil") and not lookup[name] then
        return 1, 4
    end
    return grid(name, lookup, ...)
end

local function draw(map, item)
    local x = cells[item.blipType]
    if x and (not map.iconFileName or map.iconFileName == "ui/minimap_blip.dds") then
        item:SetTexture(sheet)
        item:SetTexturePixelCoordinates(x * 32, 0, (x + 1) * 32, 32)
    end
end

local init = GUIMinimap.InitMinimapIcon
function GUIMinimap:InitMinimapIcon(item, kind, ...)
    local result = init(self, item, kind, ...)
    if cells[kind] then draw(self, item) end
    return result
end

local change = GUIMinimap.SetIconFileName
function GUIMinimap:SetIconFileName(fileName)
    local result = change(self, fileName)
    for _, item in self.iconMap:Iterate() do
        if cells[item.blipType] then
            init(self, item, item.blipType, item.blipTeam)
            draw(self, item)
        end
    end
    return result
end
