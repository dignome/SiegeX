-- Whips and Hydras take no notice of a marine under the Ninja Cloak who stands still or creeps. They choose their
-- targets themselves and do not ask the alien team's sight, which the cloak takes him out of (Cloak.lua). Faster than
-- kQuiet they find him as ever. A target they have is asked about again before every attack, so slowing down is enough
-- to be left alone. Runs after lua/TargetCache.lua, on the server.
if not Server or not TargetSelector or not TargetSelector._ApplyFilters then return end
local kQuiet = 2.8          -- metres a second. The same as in Cloak.lua, where he is drawn faintest up to this speed. Crouched he walks 2.5

local function hidden(attacker, target)
    if not attacker or not (attacker:isa("Whip") or attacker:isa("Hydra")) or not target:isa("Marine") then return false end
    if not SiegeNinjaGetIsCloaked or not SiegeNinjaGetIsCloaked(target) then return false end
    return not target.GetVelocity or target:GetVelocity():GetLength() <= kQuiet
end

local apply = TargetSelector._ApplyFilters
function TargetSelector:_ApplyFilters(target, ...)
    if target and hidden(self.attacker, target) then return false end
    return apply(self, target, ...)
end
