-- siegex for build 347: a breakable door sounds like a door when it is hit.
--
-- The game picks the sound and the sparks of a hit by the surface of what was hit, and it has a
-- "door" surface with sounds of its own: the Onos' gore on a door (alien/onos/gore_hit_door) and
-- bullets off a door (materials/door/ricochet) are in the stock hit effects, the Skulk's bite on
-- a door (alien/skulk/bite_hit_door) is in the sound bank but nothing plays it. A breakable door
-- counted as any marine structure ("thin_metal" or "metal").
--
--   * A hit on a SiegeBreakableDoor is a hit on the "door" surface.
--   * The bite of a Skulk and of a Lerk on that surface plays bite_hit_door.

Script.Load("lua/sg_Config.lua")

if kSiegeConfig.breakableDoorHitSounds == false then
    return
end

local kBiteHitDoor = PrecacheAsset("sound/NS2.fev/alien/skulk/bite_hit_door")
PrecacheAsset("sound/NS2.fev/alien/onos/gore_hit_door")
PrecacheAsset("sound/NS2.fev/materials/door/ricochet")

if HandleHitEffect then

    local stockHandleHitEffect = HandleHitEffect

    function HandleHitEffect(position, doer, surface, target, showtracer, altMode, damage, direction)

        if target and target.isa and target:isa("SiegeBreakableDoor") then
            surface = "door"
        end

        return stockHandleHitEffect(position, doer, surface, target, showtracer, altMode, damage, direction)

    end

end

-- The bites: put before the stock bite sounds, so that the stock "any other surface" bite does
-- not sound as well. If the stock table cannot be found, they stay a block of their own.
local function AddBiteSounds()

    local manager = GetEffectManager and GetEffectManager()
    if not manager or not manager.AddEffectData then
        return
    end

    local blocks = manager.data and manager.data["damage_sound"]
    local before = blocks and #blocks or 0

    manager:AddEffectData("SiegeDoorDamageEffects",
    {
        damage_sound =
        {
            siegeDoorSounds =
            {
                { sound = kBiteHitDoor, surface = "door", doer = "BiteLeap", world_space = true, done = true },
                { sound = kBiteHitDoor, surface = "door", doer = "LerkBite", alt_mode = false, world_space = true, done = true },
            },
        },
    })

    blocks = manager.data and manager.data["damage_sound"]
    if not blocks or #blocks ~= before + 1 or before == 0 then
        return
    end

    local mine = blocks[#blocks]

    for index = 1, before do

        local block = blocks[index]
        local found = false
        for _, component in ipairs(block) do
            if type(component) == "table" and component.doer == "BiteLeap" then
                found = true
                break
            end
        end

        if found then
            for at = #mine, 1, -1 do
                table.insert(block, 1, mine[at])
            end
            table.remove(blocks)
            return
        end

    end

end

local ok, err = pcall(AddBiteSounds)
if not ok then
    Shared.Message("Siege breakable door: the bite sound could not be added: " .. tostring(err))
end
