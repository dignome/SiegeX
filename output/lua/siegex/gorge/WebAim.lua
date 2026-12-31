-- A Gorge that points a building at a Web: the game then asks the building's ability for its map name without saying
-- which ability (structureAbility.GetDropMapName(), for the Clog). TEH's Whip, Harvester and their like need to know, so
-- that was a script error every frame on the Gorge's screen, and one on the server when it was dropped there. Without
-- an ability the answer is now "none", so it is no Clog and the place is refused, as for the other buildings.
if not Class_ReplaceMethod then return end
for _, name in ipairs({ "AdvancedStructureAbility", "AttachStructureAbility" }) do
    local class = rawget(_G, name)
    local mapName = class and class.GetDropMapName
    if mapName then
        Class_ReplaceMethod(name, "GetDropMapName", function(self, ...)
            if self == nil then return nil end
            return mapName(self, ...)
        end)
    end
end
