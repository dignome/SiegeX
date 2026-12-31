Script.Load("lua/sg_Config.lua")

local damage = DamageMixin.DoDamage
function DamageMixin:DoDamage(amount, target, ...)
    if Server and target and SiegeXPractice and SiegeXPractice.damage(self,amount,target,...) then return false end
    if kSiegeConfig.truce and target and not target:isa("Babbler") and not target:isa("Whip")
        and SiegeGetDoorsShut() then
        return false
    end
    if amount and target and target.GetOrigin and self.isa and self:isa("XenocideLeap")
        and self.xenocideTimeLeft == 0 and SiegeShieldCovers(target:GetOrigin()) then
        amount = amount * 0.667
    end
    return damage(self, amount, target, ...)
end
