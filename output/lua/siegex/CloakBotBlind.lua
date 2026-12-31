-- SiegeX: bots know nothing of a marine under the Ninja Cloak.
--
-- The cloak takes him out of the alien team's line of sight (Cloak.lua), but that is
-- not all a bot knows of the enemy by. The bots' team memory (TeamBrain) also
--   * keeps what it knew when he was last seen ("lost sight: we still have the memory"), and the
--     bots go on hunting that memory, which follows him;
--   * takes him in again by sound (footsteps, weapons, the Jump Pack's boost), by parasite and
--     when he hits something.
-- So a cloaked marine was still hunted, creeping or not (seen in game: Onos bots went for him).
-- Here, while the cloak is on:
--   * the enemy team's memory of him is dropped the moment the cloak goes on (SiegeNinjaForget,
--     called by Cloak.lua);
--   * nothing of him is added by sight or parasite;
--   * SOUND still gives him away, as the game has it: a sound he makes that an alien is near
--     enough to hear (each sound has its own reach; a weapon's is 22 m), or hitting something of
--     theirs, puts him back in the bots' memory. They know of him while he goes on making noise
--     and for ninjaHeardTime seconds (3) after the last of it, then he is forgotten again.
-- When the cloak is off he is seen and heard again as anybody. Human players are not affected.
-- Runs after lua/bots/TeamBrain.lua.

if not Server or not TeamBrain then return end

local function GetIsCloakedEnemy(brain, ent)

    if not ent or not ent.isa or not ent:isa("Player") then
        return false
    end

    if not SiegeNinjaGetIsCloaked or not SiegeNinjaGetIsCloaked(ent) then
        return false
    end

    return ent.GetTeamNumber ~= nil and ent:GetTeamNumber() ~= brain.teamNumber

end

local stockAddKnownEntity = TeamBrain.AddKnownEntity
function TeamBrain:AddKnownEntity(entId)

    if GetIsCloakedEnemy(self, Shared.GetEntity(entId)) then
        return
    end
    return stockAddKnownEntity(self, entId)

end

local stockUpdateMemoryOfEntity = TeamBrain.UpdateMemoryOfEntity
function TeamBrain:UpdateMemoryOfEntity(ent, fromSound)

    -- (By sight: not while cloaked. By sound or by being hit, fromSound: as ever.)
    if not fromSound and GetIsCloakedEnemy(self, ent) then
        return
    end
    return stockUpdateMemoryOfEntity(self, ent, fromSound)

end

-- The enemy team's bots forget him.
function SiegeNinjaForget(player, heardWithin)

    if not player or not GetTeamBrain or not GetEnemyTeamNumber then
        return
    end

    local enemy = GetEnemyTeamNumber(player:GetTeamNumber())
    if enemy ~= kTeam1Index and enemy ~= kTeam2Index then
        return
    end

    local brain = GetTeamBrain(enemy)
    local entId = player:GetId()

    local mem = brain and brain.entId2memory and brain.entId2memory[entId]

    if mem and brain.DeleteKnownEntity then

        -- (Heard a moment ago: still known.)
        if heardWithin and mem.lastSeenTime and Shared.GetTime() - mem.lastSeenTime < heardWithin then
            return false
        end

        brain:DeleteKnownEntity(entId)
        return true

    end

    return false

end

local nextCheck = 0
local failed = false

Event.Hook("UpdateServer", function()

    local now = Shared.GetTime()
    if failed == (SiegeXLifetime and SiegeXLifetime.round or 0) or now < nextCheck then
        return
    end
    nextCheck = now + 0.5

    local ok, err = pcall(function()
        for _, marine in ientitylist(Shared.GetEntitiesWithClassname("Marine")) do
            if SiegeNinjaGetIsCloaked and SiegeNinjaGetIsCloaked(marine) then
                SiegeNinjaForget(marine, 3)
            end
        end
    end)

    if not ok then
        failed = (SiegeXLifetime and SiegeXLifetime.round or 0)
        Shared.Message("Siege ninja cloak: hiding him from the bots stopped for this round: " .. tostring(err))
    end

end)
