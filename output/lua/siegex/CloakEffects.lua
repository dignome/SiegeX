-- SiegeX: the Ninja Cloak's sounds (Cloak.lua): the game's own cloak
-- sounds, for the marine's own ears only (a sound for all would give him away). Runs after lua/MarineWeaponEffects.lua.




GetEffectManager():AddEffectData("kSiegeNinjaEffects",
{
    siege_ninja_on =
    {
        siegeNinjaOnEffects =
        {
            { private_sound = "sound/NS2.fev/alien/structures/shade/cloak_start", done = true },
        },
    },

    siege_ninja_off =
    {
        siegeNinjaOffEffects =
        {
            { private_sound = "sound/NS2.fev/alien/structures/shade/cloak_triggered", done = true },
        },
    },
})
