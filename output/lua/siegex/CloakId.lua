-- SiegeX: how this mod adds a tech id (the sg_*_TechIds.lua files use it).
--
-- kTechId ends in 'Max'. Mods add their ids in two ways that do not agree about where the end
-- of the list is:
--
--   * the game's debug.appendtoenum puts a new id after the highest number in the list, that is
--     ABOVE Max, and leaves Max where it was;
--   * the other way takes Max's own number for the new id and moves Max one up, without
--     looking whether that next number is already somebody's.
--
-- This mod did the second. With a mod loaded before it that does the first (the gorge's
-- toys of TheDudes Server Files, the TEH pack), Max climbed onto the other mod's numbers one
-- by one and this mod's ids became the same numbers as theirs: the gorge's build menu showed
-- "Tesla Coil" and "Shield Generator" where its cyst and egg belong.
--
-- So: the new id takes Max's number only when nothing else has that number; otherwise it goes
-- above everything. Max then moves above everything too. Whatever the other mods do and
-- whichever loads first, no two ids share a number, and a mod that comes later finds Max on
-- top with free numbers above it.

local function SiegeAppendTechId(name)

    if rawget(kTechId, name) ~= nil then
        return
    end

    -- The highest number in use.
    local highest = 0
    for key, value in next, kTechId do
        if type(key) == "number" and key > highest then
            highest = key
        end
        if type(value) == "number" and value > highest then
            highest = value
        end
    end

    -- Has Max its number to itself?
    local max = rawget(kTechId, "Max")
    local maxIsFree = type(max) == "number"

    if maxIsFree then
        for key, value in next, kTechId do
            if value == max and key ~= "Max" then
                maxIsFree = false
                break
            end
        end
    end

    local id
    if maxIsFree then
        id = max
    else
        id = highest + 1
        highest = id
    end

    rawset(kTechId, name, id)
    rawset(kTechId, id, name)

    if type(max) == "number" then

        rawset(kTechId, "Max", highest + 1)

        -- (The number Max leaves stays the name of whoever has it: only a number nobody else
        -- holds gets the name "Max".)
        rawset(kTechId, highest + 1, "Max")

        kTechIdMax = highest + 1

    end

end

SiegeAppendTechId("NinjaCloak")
SiegeAppendTechId("ShieldGenerator")
SiegeAppendTechId("TeslaCoil")
SiegeAppendTechId("DroneCarrierTech")
SiegeAppendTechId("DroneCarrier")
SiegeAppendTechId("SiegeDrone")

-- Do not take ownership of a grenade already defined by another mod.
if SiegeXGrav and not rawget(kTechId, "GravGrenade") and not rawget(kTechId, "GravGrenadeProjectile")
    and not GravGrenade and not GravGrenadeThrower then
    SiegeAppendTechId("GravGrenade")
    SiegeAppendTechId("GravGrenadeProjectile")
    SiegeXGrav.active = true
end
