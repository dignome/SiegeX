Script.Load("lua/sg_Config.lua")

local damage = DamageMixin.DoDamage
function DamageMixin:DoDamage(amount, target, ...)
    if Server and target and SiegeXPractice then
        SiegeXPractice.strike = damage      -- the game's own, for the hit sounds, numbers and effects
        if SiegeXPractice.damage(self, amount, target, ...) then return false end
    end
    -- (In the arena the client has to go on too: it draws the blood of his own hits.)
    if target and not target:isa("Babbler") and not target:isa("Whip") and SiegeGetTruce(target)
        and not (target.GetIgnoresTruce and target:GetIgnoresTruce()) then
        return false
    end
    if amount and target and target.GetOrigin and self.isa and self:isa("XenocideLeap")
        and self.xenocideTimeLeft == 0 and SiegeShieldCovers(target:GetOrigin()) then
        amount = amount * 0.667
    end
    return damage(self, amount, target, ...)
end
