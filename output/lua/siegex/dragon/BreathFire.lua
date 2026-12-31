-- FireMixin reuses the original ability as the damage source. Mark just the
-- burn tick and forget the previous source when a new ignition takes over.
if not Server then return end

local ignite = FireMixin.SetOnFire
function FireMixin:SetOnFire(attacker, doer, ...)
    local result = ignite(self, attacker, doer, ...)
    if self.siegeBreathBurnId and self.fireAttackerId ~= self.siegeBreathBurnId then
        self.siegeBreathBurnId = nil
    end
    return result
end

local tick = FireMixin.UpdateFireState
function FireMixin:UpdateFireState()
    if not self.siegeBreathBurnId then
        return tick(self)
    end
    if self.fireAttackerId == self.siegeBreathBurnId then
        self.siegeBreathHit = Shared.GetEntity(self.siegeBreathBurnId)
    end
    local keep = tick(self)
    self.siegeBreathHit = nil
    if not keep then self.siegeBreathBurnId = nil end
    return keep
end
