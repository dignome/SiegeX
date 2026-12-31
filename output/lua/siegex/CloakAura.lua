-- SiegeX: the Ninja Cloak hides a marine from Aura (Cloak.lua).
--
-- Aura ("Scent of Fear") draws a heart on every enemy player near and in front of the alien,
-- through walls. The display asks the game for the enemy players in range and draws them all;
-- here a marine under the cloak is taken out of that answer, for that one question only. With
-- the cloak off he is shown like any other marine. Runs after lua/GUIAuraDisplay.lua.


if not Client
    or not GUIAuraDisplay or not GUIAuraDisplay.Update then
    return
end

local stockUpdate = GUIAuraDisplay.Update

function GUIAuraDisplay:Update(deltaTime)

    local stockInRange = GetEntitiesForTeamWithinRange

    GetEntitiesForTeamWithinRange = function(className, teamNumber, origin, range)

        local found = stockInRange(className, teamNumber, origin, range)
        local now = Shared.GetTime()

        for i = #found, 1, -1 do
            if (found[i].siegeCloakUntil or 0) > now then
                table.remove(found, i)
            end
        end

        return found

    end

    local ok, err = pcall(stockUpdate, self, deltaTime)

    GetEntitiesForTeamWithinRange = stockInRange

    if not ok then
        error(err, 0)
    end

end
