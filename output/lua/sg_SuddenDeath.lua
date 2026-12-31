-- Some commander bots bypass the placement preview.
if not Server or not CreateEntityForCommander then return end
local create = CreateEntityForCommander
function CreateEntityForCommander(techId, ...)
    if (techId == kTechId.Hive or techId == kTechId.CommandStation) and SiegeGetSuddenDeath() then
        return nil
    end
    return create(techId, ...)
end
