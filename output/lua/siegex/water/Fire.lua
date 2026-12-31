-- Check current eye position before each burn tick, including the first
-- movement into the water. Do not wait for the replicated air timer.
if not Server then return end
local function submerged(ent)
    return SiegeXWater and SiegeXWater.active() and ent:isa("Player")
        and SiegeXWater.surface(ent:GetEyePos())~=nil
end

local canIgnite=FireMixin.GetCanBeSetOnFire
function FireMixin:GetCanBeSetOnFire()
    if submerged(self) then return false end
    return canIgnite(self)
end

local update=FireMixin.UpdateFireState
function FireMixin:UpdateFireState()
    if self:GetIsOnFire() and submerged(self) then
        -- TEH's replacement FireMixin names this PutOutFire.
        local putOut=self.Extinguish or self.PutOutFire
        if putOut then putOut(self) end
        return false
    end
    return update(self)
end
