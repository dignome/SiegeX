-- Derived from ns2siege+ Custom Game Mode, ZycaR (c) 2016. MIT License,
-- Copyright (c) 2012 LoDC. The full notice and all credits are in CREDITS.txt.
--
-- siegex for build 347: an entity that supplies GetObstaclePathingInfo (the siege door) decides its
-- own pathing obstacle. Everything else keeps the stock obstacle.

local stockGetPathingInfo = ObstacleMixin._GetPathingInfo
function ObstacleMixin:_GetPathingInfo()

    if self.GetObstaclePathingInfo then
        return self:GetObstaclePathingInfo()
    end

    return stockGetPathingInfo(self)

end

-- TEH ships its own ObstacleMixin, which only knows the round obstacle. A shut siege door then
-- blocked a small circle in the middle of its doorway, and ARCs, MACs and Drifters drove past it
-- at the sides. Doors put their full box on the mesh here, whichever ObstacleMixin is running.
local addToMesh = ObstacleMixin.AddToMesh
function ObstacleMixin:AddToMesh()

    local box = self.GetObstaclePathingInfo and self.GetObstacleBox and Pathing.AddBoxObstacleWithArea
    local centre, half, yaw
    if box and GetIsPathingMeshInitialized() then
        centre, half, yaw = self:GetObstacleBox()
    end

    if not centre then
        return addToMesh(self)
    end

    self:RemoveFromMesh()
    -- Area 0 cuts a hole. A refused box returns -1, and the door then asks again for the circle.
    self.obstacleId = box(centre, half, yaw, 0)

    if self.obstacleId ~= -1 then

        table.insert(gAllObstacles, self)

        if self.GetResetsPathing and self:GetResetsPathing() then
            for _, ent in ipairs(GetEntitiesWithMixinWithinRange("Pathing", self:GetOrigin(), 25)) do
                ent:OnObstacleChanged()
            end
        end

    end

end
