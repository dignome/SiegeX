local kSiegeTeslaEffects =
{
    -- Built: it deploys.
    siege_tesla_built =
    {
        siegeTeslaBuiltEffects =
        {
            { sound = "sound/NS2.fev/marine/structures/sentry_deploy", done = true },
        },
    },

    siege_tesla_death =
    {
        siegeTeslaDeathEffects =
        {
            { sound = "sound/NS2.fev/marine/structures/generic_death" },
            { cinematic = "cinematics/marine/structures/death_small.cinematic", done = true },
        },
    },
}

GetEffectManager():AddEffectData("kSiegeTeslaEffects", kSiegeTeslaEffects)

local kSiegeShieldEffects =
{
    -- Built: it deploys.
    siege_shield_built =
    {
        siegeShieldBuiltEffects =
        {
            { sound = "sound/NS2.fev/marine/structures/observatory_deploy", done = true },
        },
    },

    siege_shield_death =
    {
        siegeShieldDeathEffects =
        {
            { sound = "sound/NS2.fev/marine/structures/generic_death" },
            { cinematic = "cinematics/marine/structures/death_small.cinematic", done = true },
        },
    },
}

GetEffectManager():AddEffectData("kSiegeShieldEffects", kSiegeShieldEffects)
