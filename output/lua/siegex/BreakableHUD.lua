-- The stock name and health/armor bars share the fifth return value.
-- Leave the physical origin and aim point alone.
if not Client then return end
local original = PlayerUI_GetPositionalInfo
function PlayerUI_GetPositionalInfo(player, unit)
    local dot, origin, world, distance, bar = original(player, unit)
    if bar and distance and distance < 7 and unit:isa("SXBreakable")
        and not player:isa("Commander") then
        -- Enforce the upper limit inside 4 m and fade back to stock by 7 m.
        local t = math.min(1, (7 - distance) / 3)
        local limit = Client.GetScreenHeight() * 0.33
        if bar.y < limit then
            bar = Vector(bar.x, bar.y + (limit - bar.y) * t * t * (3 - 2 * t), bar.z)
        end
    end
    return dot, origin, world, distance, bar
end
