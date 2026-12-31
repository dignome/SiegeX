-- ns2siege_crouchspot: a box over a low passage. Bots duck in it; those too big for it take another way
-- (field/CrouchSpots.lua). Players are not touched. Only the server knows it.
SiegeXCrouchSpots = {}
local kBox = 0.2395         -- TriggerMixin's: half size for each unit of scale

class 'SiegeCrouchSpot' (Entity)
SiegeCrouchSpot.kMapName = "ns2siege_crouchspot"
function SiegeCrouchSpot:OnCreate()
    Entity.OnCreate(self)
    self.scale = Vector(4, 4, 4)
    self.goAround = true
    if Server then self:SetPropagate(Entity.Propagate_Never) end
end
function SiegeCrouchSpot:OnInitialized()
    Entity.OnInitialized(self)
    if not Server then return end
    local yaw, origin = self:GetAngles().yaw, self:GetOrigin()
    SiegeXCrouchSpots[self:GetId()] = {
        origin = Vector(origin),        -- bottom centre, like a location box
        x = Vector(math.cos(yaw), 0, -math.sin(yaw)), z = Vector(math.sin(yaw), 0, math.cos(yaw)),
        halfX = math.abs(self.scale.x) * kBox, halfZ = math.abs(self.scale.z) * kBox, height = math.abs(self.scale.y) * kBox * 2,
        goAround = self.goAround ~= false
    }
end
function SiegeCrouchSpot:OnDestroy()
    SiegeXCrouchSpots[self:GetId()] = nil
    Entity.OnDestroy(self)
end
Shared.LinkClassToMap("SiegeCrouchSpot", SiegeCrouchSpot.kMapName, {})
