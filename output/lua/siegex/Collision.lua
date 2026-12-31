kSXCollisionSizes =
{
    ["models/siegex/map_assets/hatch.model"] = { 1.626, 0.406, 1.626 },
    ["models/siegex/map_assets/siege_wall.model"] = { 4.4704, 4.4704, 0.4064 },
    ["models/siegex/map_assets/vent_grate.model"] = { 1.626, 1.626, 0.406 },
    ["models/siegex/map_assets/weld_panel.model"] = { 0.813, 1.626, 0.813 },
}

function SXBoxCenter(self, offset)
    local axes = self:GetAngles():GetCoords()
    return self:GetOrigin() + axes.xAxis * offset.x + axes.yAxis * offset.y + axes.zAxis * offset.z
end

function SXCreateCollisionBox(self, modelName, half, offset)
    if self.sxBody or self.sxBodyFailed then return end
    if not half then
        local size = kSXCollisionSizes[modelName]
        if not size then
            self.sxBodyFailed=true
            Shared.Message("[siegex] no collision size for "..tostring(modelName))
            return
        end
        half = Vector(size[1] * .5, size[2] * .5, size[3] * .5)
        offset = Vector(0, half.y, 0)
    end
    local coords = self:GetAngles():GetCoords()
    coords.origin = SXBoxCenter(self, offset)
    local body = Shared.CreatePhysicsBoxBody(true, half, 0, coords)
    body:SetPhysicsType(CollisionObject.Kinematic)
    body:SetGroup(PhysicsGroup.BigStructuresGroup)
    body:SetEntity(self)
    self.sxBody = body
end

function SXDestroyCollisionBox(self)
    if self.sxBody then
        Shared.DestroyCollisionObject(self.sxBody)
        self.sxBody = nil
    end
end

-- Used as GetIsSelectable by the grates and the weld panel: players of either team see their name
-- and health bar when looking at them (the HUD shows a crosshair target only if it is selectable).
-- Commanders do not select them (they get the map's own hover label for the panel).
function SXSelectableForHud(self, byTeamNumber)
    if HasMixin(self, "Live") and not self:GetIsAlive() then
        return false
    end
    if Client then
        local player = Client.GetLocalPlayer()
        return player ~= nil and not player:isa("Commander")
    end
    return false
end


function SXLoadMapModel(path)
    if not path or path=="" then return nil end
    if path:lower():match("%.model$") and GetFileExists(path) then
        local index=Shared.GetModelIndex(path)
        if index and index~=0 then return Shared.GetModel(index) end
    end
    Shared.Message("[siegex] Missing map model "..tostring(path))
end

-- Keep one solid box through every visual change. Use the intact model's local
-- bounds, including its pivot, unless the mapper supplies explicit dimensions.
function SXConfigureBounds(self,model,button)
    local s=self.scale
    self.scale=Vector(s.x>0 and s.x or 1,s.y>0 and s.y or 1,s.z>0 and s.z or 1)
    local size=kSXCollisionSizes[self.sxModelName]
    local center=Vector(0,0,0)
    if button then
        -- Original button face is centred on its pivot and slightly padded for Use.
        size=Vector(1.82,1.44,.2032)
    elseif size then
        size=Vector(size[1],size[2],size[3])
        center=Vector(0,size.y*.5,0)
    else
        local lo,hi
        if model then lo,hi=model:GetExtents() end
        if lo and hi then
            size=hi-lo
            center=(hi+lo)*.5
        else
            size=Vector(1,1,1)
            Shared.Message("[siegex] No bounds for "..self.sxModelName..", using a unit box")
        end
    end
    local box=self.collisionSize
    if box and box.x>0 and box.y>0 and box.z>0 then
        size=box
        center=self.collisionCenter or Vector(0,0,0)
    end
    self.sxHalf=Vector(math.max(.02,size.x*s.x*.5),math.max(.02,size.y*s.y*.5),math.max(.02,size.z*s.z*.5))
    self.sxCenter=Vector(center.x*s.x,center.y*s.y,center.z*s.z)
end

function SXAdjustModelCoords(self,coords)
    if coords and self.scale then
        coords.xAxis=coords.xAxis*self.scale.x
        coords.yAxis=coords.yAxis*self.scale.y
        coords.zAxis=coords.zAxis*self.scale.z
    end
    return coords
end

