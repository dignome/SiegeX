-- SiegeX: the Ninja Cloak's hooks on the marine, if Cloak.lua (loaded
-- with the welder) ran before the marine classes existed and could not put them on itself.
-- Runs after lua/JetpackMarine.lua.


if not rawget(kTechId, "NinjaCloak") then return end

if Server and SiegeNinjaWrapMarine then
    SiegeNinjaWrapMarine()
    SiegeNinjaWrapMarine = nil
end
