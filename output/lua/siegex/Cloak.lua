-- SiegeX map-only cloak. The device uses slot 4 and has no purchase path.
local kA = {}

-- What a server may set: ninjaCloak in SiegeX.json, for all maps or one. The server alone decides with these. A marine's
-- own game needs the two times for the bars on the device, and gets them through the game info entity.
local kSet = {
    duration = { "ninjaDuration", 30, "NinjaDuration" },        -- seconds the cloak lasts
    recharge = { "ninjaRecharge", 15, "NinjaRecharge" },        -- seconds after its end before it works again
    touchRange = { "ninjaTouchRange", 1.7 },                    -- metres: an alien or Drifter this near ends it
    limitWeapons = { "ninjaLimitWeapons", true }                -- see "What goes with the device" below
}
function SiegeNinjaSetting(name)

    local entry = kSet[name]
    if Server then
        local map = (kSiegeConfig.ninjaMaps or { })[Shared.GetMapName()]
        local value = map and map[name]
        if value == nil then value = kSiegeConfig[entry[1]] end
        if value == nil then value = entry[2] end
        return value
    end

    local info = GetGameInfoEntity and GetGameInfoEntity()
    local value = info and entry[3] and info[entry[3]] or 0
    return value > 0 and value or entry[2]

end

if Server then

    local nextTell = 0
    Event.Hook("UpdateServer", function()

        local now = Shared.GetTime()
        if now < nextTell and nextTell - now <= 1 then return end
        nextTell = now + 1

        local info = GetGameInfoEntity and GetGameInfoEntity()
        if not info then return end
        for name, entry in pairs(kSet) do
            local value = entry[3] and math.floor(SiegeNinjaSetting(name) * 10 + 0.5) / 10
            if value and info[entry[3]] ~= value then info[entry[3]] = value end
        end

    end)

end

-- ---------------------------------------------------------------------------------------------
-- What goes with the device (limitWeapons, server only)
-- ---------------------------------------------------------------------------------------------

-- By map name. The starting weapons of the game and of TEH, the welder and the hand grenades. builder and combatbuilder are what a
-- marine builds with.
local kAllowedWeapons = { rifle = true, SubMachineGun = true, LightMachineGun = true, pistol = true, revolver = true,
                          axe = true, knife = true, welder = true, ninjacloak = true, builder = true, combatbuilder = true,
                          clustergrenade = true, gasgrenade = true, pulsegrenade = true, gravgrenade = true }
-- What he can buy with the device on him.
local kAllowedBuys = { "NinjaCloak", "Jetpack", "Rifle", "SubMachineGun", "LightMachineGun", "LightMachineGunAcquire",
                       "Pistol", "Revolver", "Axe", "Knife", "Welder", "CombatBuilder", "ClusterGrenade", "GasGrenade", "PulseGrenade", "GravGrenade" }

local function CanBuyWithDevice(techId)
    for _, name in ipairs(kAllowedBuys) do
        if techId ~= nil and techId == rawget(kTechId, name) then return true end
    end
    return false
end

-- Is this marine held to it now? Not in pre-combat, where the arena hands out the gear, and not inside an Onos.
local function GetIsLimited(player)
    return Server ~= nil and SiegeNinjaSetting("limitWeapons") == true and player:GetIsAlive() and SiegeNinjaHasDevice(player)
        and not player:isa("DevouredPlayer") and not (SiegeXPractice and SiegeXPractice.inside and SiegeXPractice.inside(player))
end

local function TellLimit(player, text)

    local now = Shared.GetTime()
    if now < (player.siegeNinjaNextWord or 0) then return end
    player.siegeNinjaNextWord = now + 4
    Server.SendNetworkMessage(player, "Chat", BuildChatMessage(false, "Ninja Cloak", -1, kTeam1Index, kMarineTeamType, text), true)

end
class 'NinjaCloak' (Welder)

NinjaCloak.kMapName = "ninjacloak"

-- The device's own models (source/models/make_ninja_device.py): what lies on the floor and is
-- seen in another marine's hand, and what the marine sees in his own hands. The two for his own
-- hands are the game's welder view models with the device in the welder's place: the arms and
-- all their movements are the welder's (they are taken from the game's files, by name), so the
-- welder's animation graph still serves. There is one for the male arms and one for the female;
-- the robot marine's arms keep the welder (there is no device made for them), and a marine's arm
-- skin is not shown while he holds it (the plain arms are).
NinjaCloak.kModelName = PrecacheAsset("models/siege/ninja_device.model")
local kDeviceViewMale = PrecacheAsset("models/siege/ninja_device_view.model")
local kDeviceViewFemale = PrecacheAsset("models/siege/ninja_device_view_female.model")

function NinjaCloak:GetViewModelName(sex, variant)

    if sex == "female" then
        return kDeviceViewFemale
    elseif sex == "male" then
        return kDeviceViewMale
    end

    return Welder.GetViewModelName(self, sex, variant)

end

-- A welder skin the player owns is the welder's, not the device's: none is put on it.
function NinjaCloak:UpdateWeaponSkins(client)
end

-- Nobody picks the device up by walking over it: it limits what a marine can carry, so it is
-- taken on purpose - bought, or picked up with the key for that while looking at it.
-- The game's automatic pick-up asks every weapon on the floor nearby whether this marine may
-- have it (GetIsValidRecipient); while that search runs, the device says no. The pick-up key
-- asks the same question outside that search and gets the usual answer.
local autoSearch = 0

function NinjaCloak:GetIsValidRecipient(recipient)

    if autoSearch > 0 then
        return false
    end

    return recipient ~= nil and recipient:isa("Marine") and self.weaponWorldState == true
        and not recipient:GetWeaponInHUDSlot(4)

end

if MarineActionFinderMixin and MarineActionFinderMixin.FindNearbyAutoPickupWeapon and not gSiegeNinjaAutoPickupWrapped then

    gSiegeNinjaAutoPickupWrapped = true        -- (not a field of the mixin: those are copied into entities)

    local function WrapSearch(class)

    local stockFind = class and class.FindNearbyAutoPickupWeapon
    if not stockFind then return end
    function class:FindNearbyAutoPickupWeapon()

        autoSearch = autoSearch + 1
        local ok, weapon = pcall(stockFind, self)
        autoSearch = autoSearch - 1

        if not ok then
            error(weapon, 0)
        end

        -- (Should one be named all the same, it is not taken.)
        if weapon and weapon.isa and weapon:isa("NinjaCloak") then
            return nil
        end

        -- Nor is one that does not go with the device: it would only be put down again.
        if weapon and not kAllowedWeapons[weapon:GetMapName()] and GetIsLimited(self) then
            return nil
        end

        return weapon

    end
    end

    -- TEH gives the Marine a search of his own, which comes before the mixin's.
    WrapSearch(MarineActionFinderMixin)
    WrapSearch(Marine)
    WrapSearch(JetpackMarine)

    -- Taking one with the use key.
    local stockNearby = MarineActionFinderMixin.GetNearbyPickupableWeapon
    if Server and stockNearby then
        function MarineActionFinderMixin:GetNearbyPickupableWeapon()

            local weapon = stockNearby(self)
            if weapon and not kAllowedWeapons[weapon:GetMapName()] and GetIsLimited(self) then
                TellLimit(self, "Drop the cloak first to pick that weapon up.")
                return nil
            end
            return weapon

        end
    end

end

function NinjaCloak:GetHUDSlot()
    return 4
end

-- No welding: the attack button switches the cloak on.
function NinjaCloak:GetPrimaryAttackRequiresPress() return true end

function NinjaCloak:OnPrimaryAttack(player)

    if Server and player and SiegeNinjaActivate then
        SiegeNinjaActivate(player)
    end

end

function NinjaCloak:OnPrimaryAttackEnd(player)
end

-- (The welder's alt-fire, sg_ab_Welder.lua, is not the device's.)
function NinjaCloak:GetHasSecondary(player)
    return false
end

function NinjaCloak:OnSecondaryAttack(player)
end

function NinjaCloak:PerformWeld(player)
end

function NinjaCloak:GetIsWelding()
    return false
end

function NinjaCloak:GetDeathIconIndex()
    return kDeathMessageIcon.None
end

Shared.LinkClassToMap("NinjaCloak", NinjaCloak.kMapName, { })

-- The pictures that go by tech id (the weapon bar, the kill feed): it borrows the welder's.
if GetMaterialXYOffset then

    local stockOffset = GetMaterialXYOffset
    function GetMaterialXYOffset(techId)
        return stockOffset(techId == kTechId.NinjaCloak and kTechId.Welder or techId)
    end

end

if GetTexCoordsForTechId then

    local stockCoords = GetTexCoordsForTechId
    function GetTexCoordsForTechId(techId)
        return stockCoords(techId == kTechId.NinjaCloak and kTechId.Welder or techId)
    end

end

-- ---------------------------------------------------------------------------------------------
-- What everybody can ask
-- ---------------------------------------------------------------------------------------------

function SiegeNinjaHasDevice(player)
    return player ~= nil and player.GetWeapon ~= nil and player:GetWeapon(NinjaCloak.kMapName) ~= nil
end

function SiegeNinjaGetIsCloaked(player)
    return player ~= nil and (player.siegeCloakUntil or 0) > Shared.GetTime()
end

-- How much of the cloak is on, 0 to 1: it comes on quickly and fades off over ninjaFade seconds.
function SiegeNinjaGetStrength(player)

    local now = Shared.GetTime()
    local left = (player.siegeCloakUntil or 0) - now

    if left <= 0 then
        return 0
    end

    local fade = tonumber(kA.ninjaFade) or 1.5
    return Clamp(left / math.max(0.01, fade), 0, 1)

end

-- ---------------------------------------------------------------------------------------------
-- Server
-- ---------------------------------------------------------------------------------------------

if Server then

    local function Hidden()
        return false
    end

    local function EndCloak(player, now, why)

        if (player.siegeCloakUntil or 0) > now then
            player.siegeCloakUntil = now
        end

        -- The recharge counts from the moment the cloak is off.
        if player.siegeNinjaOn then
            player.siegeCloakReadyAt = math.max(player.siegeCloakUntil or now, now) + SiegeNinjaSetting("recharge")
        end

        player.siegeNinjaOn = false
        player.OverrideCheckVisibilty = player.sxPreviousVisibility
        player.sxPreviousVisibility = nil       -- (the alien team's sight asks this of what it looks at)

        player:TriggerEffects("siege_ninja_off")

    end

    function SiegeNinjaActivate(player)

        local now = Shared.GetTime()

        if not player:GetIsAlive() or not SiegeNinjaHasDevice(player) or player.siegeNinjaOn then
            return false
        end

        if now < (player.siegeCloakReadyAt or 0) then
            return false
        end

        local time = SiegeNinjaSetting("duration")

        player.siegeNinjaOn = true
        player.siegeNinjaFireHeld = true
        player.siegeNinjaFrom = now
        player.siegeCloakUntil = now + time
        player.siegeCloakReadyAt = now + time + SiegeNinjaSetting("recharge")

        -- Out of the alien team's sight, and off their map at once.
        player.sxPreviousVisibility = player.OverrideCheckVisibilty
        player.OverrideCheckVisibilty = Hidden
        if player.OnCloak then
            player:OnCloak()
        end

        -- ... and out of what the alien bots remember and hear (sg_nc_BotBlind.lua).
        if SiegeNinjaForget then
            pcall(SiegeNinjaForget, player)
        end

        player:TriggerEffects("siege_ninja_on")

        return true

    end

    -- What does not go with the device is put down, or lost if it cannot be put down. A main weapon, a pistol or an axe
    -- comes in the place of one that went: his own starting one, if it may stay.
    local kSlots = { { "primaryRespawn", "rifle" }, { "secondaryRespawn", "pistol" }, { "meleeRespawn", "axe" } }

    local function StripWeapons(player)

        local emptied, active = { }, nil

        for i = player:GetNumChildren() - 1, 0, -1 do

            local child = player:GetChildAtIndex(i)
            if child and child:isa("Weapon") and child.GetMapName and not kAllowedWeapons[child:GetMapName()] then

                local slot = child:GetHUDSlot()
                emptied[slot] = child.GetReplacementWeaponMapName and child:GetReplacementWeaponMapName() or true
                if child == player:GetActiveWeapon() then active = slot end

                if not player:Drop(child, true, true) then
                    player:RemoveWeapon(child)
                    DestroyEntity(child)
                end

            end

        end

        if not next(emptied) then return end

        for slot, names in ipairs(kSlots) do
            if emptied[slot] and not player:GetWeaponInHUDSlot(slot) then
                local name = kAllowedWeapons[emptied[slot]] and emptied[slot] or player[names[1]]
                player:GiveItem(kAllowedWeapons[name or ""] and name or names[2], active == slot)
            end
        end

        TellLimit(player, "Only a rifle, pistol, axe, welder and hand grenades go with it. Your other weapons were put down. Drop the cloak to carry them again.")

    end

    local function UpdateLimit(player)

        local now = Shared.GetTime()
        if now < (player.siegeNinjaNextStrip or 0) then return end
        player.siegeNinjaNextStrip = now + 0.5
        if GetIsLimited(player) then StripWeapons(player) end

    end

    local function GetIsTouched(player)

        local origin = player:GetOrigin() + Vector(0, 0.8, 0)
        local enemyTeam = GetEnemyTeamNumber(player:GetTeamNumber())

        for _, alien in ipairs(GetEntitiesForTeamWithinRange("Player", enemyTeam, origin, SiegeNinjaSetting("touchRange"))) do
            if alien:GetIsAlive() then
                return "an alien touched you"
            end
        end

        if #GetEntitiesForTeamWithinRange("Drifter", enemyTeam, origin, SiegeNinjaSetting("touchRange")) > 0 then
            return "a Drifter touched you"
        end

        for _, cyst in ipairs(GetEntitiesForTeamWithinRange("Cyst", enemyTeam, origin, tonumber(kA.ninjaTouchCyst) or 1.3)) do
            if cyst:GetIsAlive() then
                return "you touched a Cyst"
            end
        end

        return nil

    end

    -- Once a move, for every marine: the cloak's rules.
    local function UpdateNinja(player, input)

        local now = Shared.GetTime()

        -- A fresh press of the attack button with the device in hand (not the button held down).
        local held = player:GetActiveWeapon()
        local fire = held and held:isa("NinjaCloak") and bit.band(input.commands, Move.PrimaryAttack) ~= 0
        local pressed = fire and not player.siegeNinjaFireHeld
        player.siegeNinjaFireHeld = fire

        if player.siegeNinjaOn then

            local why

            if now >= (player.siegeCloakUntil or 0) then

                EndCloak(player, now)
                return

            elseif not player:GetIsAlive() or not SiegeNinjaHasDevice(player) then

                why = "the device is gone"

            else

                -- Attacking with anything.
                local weapon = player:GetActiveWeapon()
                local attacks = bit.band(input.commands, Move.PrimaryAttack) ~= 0 or bit.band(input.commands, Move.SecondaryAttack) ~= 0

                if pressed and now - (player.siegeNinjaFrom or now) > 0.3 then
                    why = "you switched it off"
                elseif attacks and weapon and not weapon:isa("NinjaCloak") and now - (player.siegeNinjaFrom or now) > 0.3 then
                    why = "you attacked"
                elseif player.GetTimeLastDamageTaken and player:GetTimeLastDamageTaken() > (player.siegeNinjaFrom or now) then
                    why = "you were hit"
                elseif player.lastTakenDamageTime and player.lastTakenDamageTime > (player.siegeNinjaFrom or now) then
                    why = "you were hit"
                elseif now >= (player.siegeNinjaNextTouch or 0) then

                    player.siegeNinjaNextTouch = now + 0.15
                    why = GetIsTouched(player)

                end

            end

            if why then
                EndCloak(player, now, why)

            end

        end

    end

    -- JetpackMarine is made from Marine before this file runs and keeps its own copy of what
    -- Marine had then, so each class gets the wrapper; "inside" keeps it to once a move.
    local inside = false

    local function WrapMove(class)

        if not class or not class.OnProcessMove then
            return
        end

        local stock = class.OnProcessMove

        function class:OnProcessMove(input)

            if self.siegeNinjaOn and not inside then

                inside = true
                local ok, err = pcall(UpdateNinja, self, input)
                inside = false

                if not ok and not self.siegeNinjaErrorTold then
                    self.siegeNinjaErrorTold = true
                    Shared.Message("Siege ninja cloak failed: " .. tostring(err))
                end

            end

            if not inside and Shared.GetTime() >= (self.siegeNinjaNextStrip or 0) then

                inside = true
                local ok, err = pcall(UpdateLimit, self)
                inside = false

                if not ok and not self.siegeNinjaErrorTold then
                    self.siegeNinjaErrorTold = true
                    Shared.Message("Siege ninja cloak: weapon limit failed: " .. tostring(err))
                end

            end

            return stock(self, input)

        end

    end

    -- Buying, at the Armory and the Prototype Lab, and an exosuit in the standard game's own menu.
    local function WrapBuy(class)

        for _, name in ipairs({ "AttemptToBuy", "ProcessExoModularBuyAction" }) do

            local stock = class and class[name]
            if stock then
                class[name] = function(self, what, ...)

                    if not (name == "AttemptToBuy" and CanBuyWithDevice(what and what[1])) and GetIsLimited(self) then
                        TellLimit(self, "Drop the cloak first to buy that.")
                        return false
                    end
                    return stock(self, what, ...)

                end
            end

        end

    end

    local function WrapAll()

        WrapMove(Marine)
        WrapMove(JetpackMarine)
        WrapBuy(Marine)
        WrapBuy(JetpackMarine)

    end

    -- The marine classes are loaded before the welder in the game's own order: the wrappers go
    -- on now. Should that order ever be the other way round, CloakMarine.lua puts them on.
    if Marine and JetpackMarine then
        WrapAll()
    else
        SiegeNinjaWrapMarine = WrapAll
    end

end

-- ---------------------------------------------------------------------------------------------
-- Client: how a cloaked marine is drawn, and the line on his own screen
-- ---------------------------------------------------------------------------------------------

if Client then

    SiegeNinja = SiegeNinja or { }

    local drawn = { }       -- entity id -> true: marines whose look is in our hands
    local screenOn = false  -- the cloaked look is on his own screen
    local screen            -- the line of text (siegex/GUISiegeNinja.lua)

    -- The look of the game's own cloak, as aliens have it: with the body faded out, a shimmer
    -- for the marine's own team (the "cloaked" material) or a bending of the light where he
    -- stands for the enemy (the "distort" material), laid over his model.
    local kCloakedMaterial = PrecacheAsset("cinematics/vfx_materials/cloaked.material")
    local kDistortMaterial = PrecacheAsset("cinematics/vfx_materials/distort.material")

    -- The same bending of the light at fixed strengths (99 % to 94 % hidden, and one for his team), for a marine's body (materials of
    -- this mod, materials/siege/ninja_cloak_*.material: the game's distort shader with its
    -- strength written in, because a strength set from here did not reach a replaced material
    -- and he was drawn at the shader's own setting, the strongest). From the faintest to the
    -- plainest; each says up to which 'shows' it is used.
    local kBodyMaterials =
    {
        { upTo = 0.015, material = PrecacheAsset("materials/siege/ninja_cloak_99.material") },
        { upTo = 0.025, material = PrecacheAsset("materials/siege/ninja_cloak_98.material") },
        { upTo = 0.035, material = PrecacheAsset("materials/siege/ninja_cloak_97.material") },
        { upTo = 0.045, material = PrecacheAsset("materials/siege/ninja_cloak_96.material") },
        { upTo = 0.055, material = PrecacheAsset("materials/siege/ninja_cloak_95.material") },
        { upTo = 0.090, material = PrecacheAsset("materials/siege/ninja_cloak_94.material") },
        -- (plain enough for his own team to follow him)
        { upTo = 9.990, material = PrecacheAsset("materials/siege/ninja_cloak_team.material") },
    }

    local function GetBodyLevel(shows)

        for level, entry in ipairs(kBodyMaterials) do
            if shows <= entry.upTo then
                return level
            end
        end

        return #kBodyMaterials

    end

    local layers = { }      -- entity id -> what was put on that marine's model (see SetLayers)
    local viewLayer         -- the same for his own hands and weapon

    -- Takes off whatever an entry put on its model. 'current' is the model as the game hands it
    -- out now: the object kept from when the layers went on can have gone stale (the game makes a
    -- new one for the same model), and taking the layers off through a stale object fails and
    -- leaves them on for good. So each is tried on the current object first, then on the kept one.
    local function DropLayers(entry, current)

        if not entry then
            return
        end

        local function Try(action)

            if current and pcall(action, current) then
                return
            end

            if entry.model then
                pcall(action, entry.model)
            end

        end

        if entry.cloaked then
            local material = entry.cloaked
            Try(function(model) RemoveMaterial(model, material) end)
        end

        if entry.distort then
            local material = entry.distort
            Try(function(model) RemoveMaterial(model, material) end)
        end

        for _, index in ipairs(entry.slots or { }) do
            Try(function(model) model:RemoveOverrideMaterial(index) end)
        end

        -- The jetpack on his back.
        local pack = entry.pack
        if pack and pack.slots then

            local wearer = pack.id and Shared.GetEntity(pack.id)
            local packNow = wearer and wearer.GetRenderModel and wearer:GetRenderModel()

            for _, index in ipairs(pack.slots) do
                if not (packNow and pcall(function() packNow:RemoveOverrideMaterial(index) end)) and pack.model then
                    pcall(function() pack.model:RemoveOverrideMaterial(index) end)
                end
            end

        end

        entry.cloaked, entry.distort, entry.slots, entry.pack = nil, nil, nil, nil

    end

    -- How a cloaked marine is drawn. kind: "team", "enemy" or nil (as he is).
    --
    --   team    his body as it is, under a faint blue shimmer (one layer of the "cloaked" material).
    --   enemy   his body is not drawn as a body at all: every material of his model is replaced,
    --           for as long as the cloak lasts, by the "distort" material, which draws nothing
    --           but a bending of the light behind him. A marine's own materials cannot be faded
    --           (an alien's can, which is how the game hides a cloaked alien). How strong the
    --           bending is says how much of him shows: 'shows' of 0.01 is the faintest ripple,
    --           0.5 a plain moving outline.
    --
    -- An entry is kept per marine and per kind, not per model object: the game hands out a new
    -- object for the same model on every asking, and telling them apart would stack a new layer
    -- on the model every frame.
    local function SetLayers(marine, kind, strength, shows)

        local id = marine:GetId()
        local entry = layers[id]
        local model = marine.GetRenderModel and marine:GetRenderModel()

        if entry and entry.kind ~= kind then
            DropLayers(entry, model)
            layers[id] = nil
            entry = nil
        end

        if not kind or kA.ninjaShimmer == false then
            return
        end

        if not model then
            return
        end

        if not entry then
            entry = { kind = kind }
            layers[id] = entry
        end

        -- His team sees the same glass figure, plainer (ninjaTeamVisible) and with a blue
        -- shimmer over it, so that they can tell him from an enemy's trick of the light.
        if kind == "team" then

            if not entry.cloaked then
                entry.model = model
                entry.cloaked = AddMaterial(model, kCloakedMaterial)
            end

            entry.cloaked:SetParameter("cloakAmount", strength * (tonumber(kA.ninjaTeamShimmer) or 0.35))

        end

        -- The body comes back for the last of the fade.
        local hide = strength > 0.3
        local level = GetBodyLevel(shows or 0.01)

        if hide and (not entry.slots or entry.level ~= level) then

            if not model.GetReadyForOverrideMaterials or model:GetReadyForOverrideMaterials() then

                entry.model = model
                entry.level = level
                entry.slots = { }

                for index = 0, (tonumber(kA.ninjaMaterialSlots) or 4) - 1 do
                    if pcall(function() model:SetOverrideMaterial(index, kBodyMaterials[level].material) end) then
                        entry.slots[#entry.slots + 1] = index
                    end
                end

            end

        elseif not hide and entry.slots then

            for _, index in ipairs(entry.slots) do
                pcall(function() model:RemoveOverrideMaterial(index) end)
            end
            entry.slots = nil
            entry.level = nil

        end

        -- A jetpack on his back is a model of its own and goes the same way as his body. Its
        -- flames, its smoke and its sound are not part of that model: they show and sound as
        -- ever when he flies.
        local wearer
        for i = 0, marine:GetNumChildren() - 1 do
            local child = marine:GetChildAtIndex(i)
            if child and (child:isa("JetpackOnBack") or child:isa("JumpPackOnBack")) then
                wearer = child
                break
            end
        end

        local packModel = wearer and wearer.GetRenderModel and wearer:GetRenderModel()
        local pack = entry.pack

        if hide and packModel and (not pack or pack.level ~= level or pack.id ~= wearer:GetId()) then

            if not packModel.GetReadyForOverrideMaterials or packModel:GetReadyForOverrideMaterials() then

                pack = { id = wearer:GetId(), model = packModel, level = level, slots = { } }

                for index = 0, (tonumber(kA.ninjaMaterialSlots) or 4) - 1 do
                    if pcall(function() packModel:SetOverrideMaterial(index, kBodyMaterials[level].material) end) then
                        pack.slots[#pack.slots + 1] = index
                    end
                end

                entry.pack = pack

            end

        elseif pack and (not hide or not packModel) then

            if packModel then
                for _, index in ipairs(pack.slots) do
                    pcall(function() packModel:RemoveOverrideMaterial(index) end)
                end
            end
            entry.pack = nil

        end

    end

    local function SetViewLayer(viewModel, strength)

        local wanted = strength > 0 and viewModel ~= nil and kA.ninjaShimmer ~= false
        local current = viewModel and viewModel.GetRenderModel and viewModel:GetRenderModel() or nil
        local model = wanted and current or nil

        -- (Which weapon's hands these are: another weapon is another model.)
        local which = wanted and (tostring(viewModel:GetId()) .. ":" .. tostring(viewModel.modelIndex)) or nil

        if viewLayer and viewLayer.which ~= which then
            DropLayers(viewLayer, current)
            viewLayer = nil
        end

        if not model then
            return
        end

        -- His hands and weapon stay as they are (their materials cannot be faded either, and he
        -- has to see what he holds): the cloak shows on them as the blue shimmer and a ripple.
        if not viewLayer then
            viewLayer = { which = which, model = model,
                          cloaked = AddMaterial(model, kCloakedMaterial), distort = AddMaterial(model, kDistortMaterial) }
        end

        viewLayer.cloaked:SetParameter("cloakAmount", strength * (tonumber(kA.ninjaViewShimmer) or 0.3))
        -- (The ripple is strongest at a low "distortAmount": 1 would be none at all.)
        viewLayer.distort:SetParameter("distortAmount", 1 - strength * (tonumber(kA.ninjaViewRipple) or 0.6))
        viewLayer.distort:SetParameter("maxRange", 0)

    end

    local function UpdateMarine(marine, localPlayer)

        local strength = marine:GetIsAlive() and SiegeNinjaGetStrength(marine) or 0
        local id = marine:GetId()

        if strength <= 0 then

            if drawn[id] then
                SetLayers(marine, nil, 0)
                drawn[id] = nil
            end
            return

        end

        drawn[id] = marine

        local shows
        local kind = "team"

        -- ("siegeninjaview" in the console: his own body is drawn to him as the enemy sees it,
        -- for looking at oneself with the thirdperson command.)
        local asEnemy = SiegeNinja.previewEnemy and marine == localPlayer

        if localPlayer and (asEnemy or GetAreEnemies(marine, localPlayer)) then

            kind = "enemy"

            -- The enemy: faintest when he creeps, plainer the faster he goes.
            local quiet = tonumber(kA.ninjaQuietSpeed) or 2.8
            local loud = tonumber(kA.ninjaLoudSpeed) or 5.5
            local speed = marine.GetVelocity and marine:GetVelocity():GetLength() or 0
            local haste = Clamp((speed - quiet) / math.max(0.1, loud - quiet), 0, 1)

            local least = tonumber(kA.ninjaMinVisible) or 0.01
            local most = tonumber(kA.ninjaMaxVisible) or 0.04

            -- An alien with Aura (the old "Scent of Fear") makes him out a little better, still
            -- and moving (ninjaAuraVisible, ninjaAuraMaxVisible).
            if not asEnemy and GetHasAuraUpgrade and localPlayer:isa("Alien") and GetHasAuraUpgrade(localPlayer) then
                least = math.max(least, tonumber(kA.ninjaAuraVisible) or 0.02)
                most = math.max(most, least, tonumber(kA.ninjaAuraMaxVisible) or 0.06)
            end

            shows = least + (most - least) * haste

        else
            shows = tonumber(kA.ninjaTeamVisible) or 0.4
        end

        SetLayers(marine, kind, strength, shows)

        if marine == localPlayer then

            -- (His hands and weapon: SetViewLayer below.)

        end

    end

    -- What a cloaked marine holds: a weapon's own material cannot be faded as his body can, so
    -- to the enemy it is not drawn at all while the cloak is on (a rifle hanging in the air would
    -- give him away). His own team sees it as it is.
    local function WrapWeaponVisible(class)

        if not class or not class.OnGetIsVisible or class.siegeNinjaVisibleWrapped == class.OnGetIsVisible then
            return
        end

        local stock = class.OnGetIsVisible

        function class:OnGetIsVisible(visTable, ...)

            stock(self, visTable, ...)

            if visTable.Visible then

                local parent = self:GetParent()
                local localPlayer = Client.GetLocalPlayer()

                if parent and localPlayer and (parent.siegeCloakUntil or 0) > Shared.GetTime()
                    and SiegeNinjaGetStrength(parent) > 0.5
                    and (GetAreEnemies(parent, localPlayer) or (SiegeNinja.previewEnemy and parent == localPlayer)) then
                    visTable.Visible = false
                end

            end

        end

        class.siegeNinjaVisibleWrapped = class.OnGetIsVisible

    end

    -- (A class made from another keeps its own copy of what that one had when it was made.)
    local function wrapEquipment()
    for _, name in ipairs({ "Weapon", "ClipWeapon", "Rifle", "Pistol", "Axe", "Welder", "NinjaCloak", "JumpPackOnBack", "JetpackOnBack", "Shotgun", "HeavyMachineGun", "GrenadeLauncher", "Flamethrower" }) do
        WrapWeaponVisible(rawget(_G, name))
    end

    end
    wrapEquipment()
    local equipmentReady = false
    local checkAt=0

    Event.Hook("Console_siegeninjaview", function()

        SiegeNinja.previewEnemy = not SiegeNinja.previewEnemy
        Shared.Message("Siege ninja cloak: your own body is now drawn to you as " ..
            (SiegeNinja.previewEnemy and "the ENEMY sees it (type siegeninjaview again for your team's view)" or "your TEAM sees it"))

    end)

    Event.Hook("UpdateClient", function()

        local ok, err = pcall(function()

            if not equipmentReady then wrapEquipment() equipmentReady = true end
            local localPlayer = Client.GetLocalPlayer()
            local now=Shared.GetTime()
            -- Active cloaks animate every frame. Discover new remote users at 10 Hz.
            for id,marine in pairs(drawn) do
                if rawequal(Shared.GetEntity(id),marine) then
                    UpdateMarine(marine,localPlayer)
                else
                    drawn[id],layers[id]=nil,nil
                end
            end
            if now>=checkAt or now<checkAt-.1 then
                checkAt=now+.1
                for _,marine in ientitylist(Shared.GetEntitiesWithClassname("Marine")) do
                    if not drawn[marine:GetId()] and SiegeNinjaGetIsCloaked(marine) then
                        UpdateMarine(marine,localPlayer)
                    end
                end
            elseif localPlayer and localPlayer:isa("Marine") and not drawn[localPlayer:GetId()]
                and SiegeNinjaGetIsCloaked(localPlayer) then
                UpdateMarine(localPlayer,localPlayer)
            end

            -- His own screen: the cloaked look aliens have, and the line that says where the cloak is.
            local mine = localPlayer and localPlayer:isa("Marine") and localPlayer:GetIsAlive()
            local cloaked = mine and SiegeNinjaGetIsCloaked(localPlayer)

            if Player.screenEffects and Player.screenEffects.cloaked and (cloaked or screenOn) then
                Player.screenEffects.cloaked:SetActive(cloaked == true)
                screenOn = cloaked == true
            end

            do
                local viewModel = mine and localPlayer.GetViewModelEntity and localPlayer:GetViewModelEntity()
                SetViewLayer(viewModel, mine and SiegeNinjaGetStrength(localPlayer) or 0)
            end

            local has = mine and SiegeNinjaHasDevice(localPlayer)
            local now = Shared.GetTime()

            SiegeNinja.has = has == true
            SiegeNinja.left = cloaked and ((localPlayer.siegeCloakUntil or 0) - now) or 0
            SiegeNinja.wait = has and not cloaked and math.max(0, (localPlayer.siegeCloakReadyAt or 0) - now) or 0

            local weapon = has and localPlayer:GetActiveWeapon()
            SiegeNinja.inHand = weapon ~= nil and weapon ~= false and weapon:isa("NinjaCloak")

            -- The device's display (materials/siege/ninja_device_view.surface_shader). The bars go out
            -- as the cloak runs down and come back as it recharges. The star is lit while the cloak
            -- is on or can be used, and out from its end, whatever ended it, until it is recharged.
            if SiegeNinja.inHand and localPlayer.GetViewModelEntity then
                local hands = localPlayer:GetViewModelEntity()
                local model = hands and hands.GetRenderModel and hands:GetRenderModel()
                if model then
                    local charge = 1
                    if SiegeNinja.left > 0 then
                        charge = SiegeNinja.left / SiegeNinjaSetting("duration")
                    elseif SiegeNinja.wait > 0 then
                        charge = 1 - SiegeNinja.wait / SiegeNinjaSetting("recharge")
                    end
                    model:SetMaterialParameter("charge", Clamp(charge, 0, 1))
                    model:SetMaterialParameter("ready", (SiegeNinja.left > 0 or SiegeNinja.wait <= 0) and 1 or 0)
                end
            end

            if has and not screen then
                screen = GetGUIManager():CreateGUIScriptSingle("siegex/GUISiegeNinja")
            end

        end)

        if not ok and not SiegeNinja.errorTold then
            SiegeNinja.errorTold = true
            Shared.Message("Siege ninja cloak (client) failed: " .. tostring(err))
        end

    end)

end
