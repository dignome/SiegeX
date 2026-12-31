-- The dragon Lerk's numbers. Not active: nothing in SiegeX loads this folder. How to integrate it: MANUAL.txt, section 11.
Script.Load("lua/sg_Config.lua")
SiegeXDragon = {
    -- Dragon breath
    breathInterval = 0.2,           -- seconds between damage ticks while the key is held
    breathEnergy = 6,               -- energy per tick
    breathDamage = 7,               -- damage per tick, before the burn
    breathRange = 20,               -- metres the fire reaches (a flamethrower reaches 9)
    breathConeDot = 0.9,            -- cosine of the half angle of the cone (0.9 is about 26 degrees)
    breathWidth = 3,                -- metres from the middle of the jet at most: the cone stops widening there
    breathFlameSpacing = 1.5,       -- metres between the flames of the trail (the flamethrower's are about 1.4 apart)
    breathPitchDown = 15,           -- degrees the jet points below where the Lerk looks (0: straight ahead)
    breathGroundFlames = 2,         -- fires left on the ground per tick at most, where the jet meets the map and under what it burns (0: none)
    breathGroundFlameSpacing = 1.7, -- metres between two of them at least (the flamethrower's own spacing)
    breathGroundFlameDamage = 4,    -- damage of such a fire every 0.3 s to enemies standing in it, for 3 s (the flamethrower's does 8)
    breathBurnTime = 3,             -- seconds a structure or exosuit is shown burning after the breath (marines burn the game's way, 2 s)

    -- Dragon Lerk
    lerkScale = 1.5,                -- size of the Lerk's model and hitbox (1: stock). Its movement capsule and eye height stay stock.
    lerkTail = true,                -- the tail (drawn only, no hitbox)
    lerkTailSegments = 8,           -- pieces before the spade, 2 to 16; each is 0.88 times the size of the one before
    lerkTailLength = 0.7,           -- size of the tail, thickness and length alike (0.7: about 1.4 m long at lerkScale 1.5)
    lerkTailStiffness = 9,          -- how fast the tail swings back in line behind the body (lower: trails longer)
    lerkTailSway = 0.12,            -- how far it swings from side to side by itself (0: not at all)
    lerkTailDroop = 0.05,           -- how much it hangs towards the ground
    lerkTailCurl = 7,               -- degrees each joint turns back up: the tail leaves the body pointing down and levels out (0: straight)
    lerkTailMaxBend = 28,           -- degrees one joint bends at most
    botMinEnergy = 40,
}

function SiegeXDragon.scale()
    return math.max(0.25, math.min(4, SiegeXDragon.lerkScale))
end
