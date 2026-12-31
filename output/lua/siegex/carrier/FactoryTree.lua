-- The carrier in the marine tech tree. Not active: nothing in SiegeX loads this file.
-- How to integrate it: MANUAL.txt, section 10.
Script.Load("lua/siegex/carrier/Settings.lua")
if not Server or not rawget(kTechId, "DroneCarrier") then return end
local init = MarineTeam.InitTechTree
function MarineTeam:InitTechTree(...)
    -- The tree is closed at the end of the original function, so the nodes go in just before that.
    local complete = TechTree.SetComplete
    TechTree.SetComplete = function(tree, ...)
        TechTree.SetComplete = complete
        if not tree:GetTechNode(kTechId.DroneCarrierTech) then
            tree:AddResearchNode(kTechId.DroneCarrierTech, kTechId.RoboticsFactory, kTechId.None)
            tree:AddManufactureNode(kTechId.DroneCarrier, kTechId.DroneCarrierTech, kTechId.None, true)
        end
        return complete(tree, ...)
    end
    local ok, result = pcall(init, self, ...)
    TechTree.SetComplete = complete
    if not ok then error(result, 0) end
    return result
end
