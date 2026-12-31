-- sounds and effects of the Drone Carrier and its drones
-- (DroneCarrier.lua). All of them are the game's own.

Script.Load("lua/siegex/carrier/Settings.lua")



local kSiegeDroneEffects =
{
    siege_drone_launch =
    {
        siegeDroneLaunchEffects =
        {
            { sound = "sound/NS2.fev/marine/structures/mac/confirm", done = true },
        },
    },

    siege_drone_dock =
    {
        siegeDroneDockEffects =
        {
            { sound = "sound/NS2.fev/marine/structures/mac/weld_start", done = true },
        },
    },

    -- A marine who flies it arms its warhead.
    siege_drone_arm =
    {
        siegeDroneArmEffects =
        {
            { sound = "sound/NS2.fev/marine/common/mine_warmup", done = true },
        },
    },

    -- The drone goes off by its target.
    siege_drone_explode =
    {
        siegeDroneExplodeEffects =
        {
            { sound = "sound/NS2.fev/marine/common/mine_explode" },
            { cinematic = "cinematics/materials/metal/grenade_explosion.cinematic", done = true },
        },
    },

    -- The drone is shot down.
    siege_drone_death =
    {
        siegeDroneDeathEffects =
        {
            { sound = "sound/NS2.fev/marine/structures/mac/death" },
            { cinematic = "cinematics/marine/mac/death.cinematic", done = true },
        },
    },

    siege_carrier_death =
    {
        siegeCarrierDeathEffects =
        {
            { sound = "sound/NS2.fev/marine/structures/generic_death" },
            { cinematic = "cinematics/marine/structures/death_large.cinematic", done = true },
        },
    },
}

GetEffectManager():AddEffectData("kSiegeDroneEffects", kSiegeDroneEffects)
