-- Only alter the display index. Keep the actual killer and doer for gameplay.
if not Server then return end
local message = TeamDeathMessageMixin.GetDeathMessage
function TeamDeathMessageMixin:GetDeathMessage(killer, icon, victim)
    if killer and victim and victim.siegeBreathHit == killer and not victim.consumed then
        icon = kDeathMessageIcon.SiegeXLerkBreath
    end
    return message(self, killer, icon, victim)
end
