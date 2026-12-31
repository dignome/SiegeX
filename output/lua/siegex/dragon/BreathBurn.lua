-- SiegeX optional module: Lerk dragon breath, what keeps burning afterwards.
--
-- The marine flamethrower leaves fire behind: flames on the ground where it hit, and its targets
-- burn on for a moment. The breath does the same.
--
--   Ground      the game's own Flame (lua/Weapons/Marine/Flame.lua), the one the flamethrower
--               leaves: it burns for 3 seconds and hurts the Lerk's enemies standing in it.
--               Made by the server in DragonBreath.lua, with a smaller damage.
--   Targets     what can burn in the game (marines, in build 345) is set on fire the game's way.
--               Everything else the breath damages (marine structures, exosuits, MACs, ARCs)
--               cannot burn in the game, so here the server tells the clients to show the
--               same burning effect on it for a few seconds. That part is only to look at; the
--               damage is the breath's and the ground fire's.

Script.Load("lua/siegex/dragon/Settings.lua")

Shared.RegisterNetworkMessage("SiegeXDragonBurn",
{
    entityId = "entityid",
    duration = "float (0 to 10 by 0.1)"
})

if Server then

    local kResendInterval = 1

    -- Shows the target burning to every client for breathBurnTime seconds from now.
    function SiegeXDragon.showBurning(target)

        local duration = SiegeXDragon.breathBurnTime or 0
        if duration <= 0 or not target or target:GetIsDestroyed() then
            return
        end

        -- The breath comes five times a second; the clients are told once a second.
        local now = Shared.GetTime()
        if now - (target.siegeBurnSent or -100) < kResendInterval then
            return
        end
        target.siegeBurnSent = now

        Server.SendNetworkMessage("SiegeXDragonBurn", { entityId = target:GetId(), duration = math.min(10, duration + kResendInterval) }, true)

    end

end

if Client then

    local kSmall = PrecacheAsset("cinematics/marine/flamethrower/burn_small.cinematic")
    local kMedium = PrecacheAsset("cinematics/marine/flamethrower/burn_med.cinematic")
    local kBig = PrecacheAsset("cinematics/marine/flamethrower/burn_big.cinematic")
    local kHuge = PrecacheAsset("cinematics/marine/flamethrower/burn_huge.cinematic")

    -- The size of the fire, as the game picks it for things that can burn. Anything else: medium.
    local kCinematics =
    {
        CommandStation = kHuge,
        RoboticsFactory = kBig, ARCRoboticsFactory = kBig, Armory = kBig, AdvancedArmory = kBig, PrototypeLab = kBig,
        ArmsLab = kBig, InfantryPortal = kBig, Extractor = kBig, PhaseGate = kBig, Observatory = kBig,
        Exo = kBig, Exosuit = kBig, ARC = kBig,
        Sentry = kSmall, SentryBattery = kSmall, MAC = kSmall, Mine = kSmall, PowerPoint = kSmall
    }

    local kEffectInterval = 0.5     -- the game's own burning effect is played again this often

    local burning = { }             -- by entity id: { untilTime, nextEffect }

    Client.HookNetworkMessage("SiegeXDragonBurn", function(message)

        local entry = burning[message.entityId] or { nextEffect = 0 }
        entry.untilTime = Shared.GetTime() + message.duration
        burning[message.entityId] = entry

    end)

    local function UpdateBurning()

        local now = Shared.GetTime()

        for entityId, entry in pairs(burning) do

            local entity = Shared.GetEntity(entityId)
            local alive = entity and (not entity.GetIsAlive or entity:GetIsAlive())

            if not alive or now >= entry.untilTime then
                burning[entityId] = nil
            elseif now >= entry.nextEffect then

                entry.nextEffect = now + kEffectInterval

                if not entity.GetIsVisible or entity:GetIsVisible() then
                    local cinematic = kCinematics[entity:GetClassName()] or kMedium
                    Shared.CreateEffect(nil, cinematic, entity, entity:GetAngles():GetCoords())
                end

            end

        end

    end

    local broken = false

    Event.Hook("UpdateRender", function()

        if broken then
            return
        end

        -- One failure must not stop the rest of the frame, nor repeat every frame.
        local ok, err = pcall(UpdateBurning)
        if not ok then
            broken = true
            Shared.Message("Siege burning effect stopped: " .. tostring(err))
        end

    end)

    -- For tests.
    function SiegeXDragon.getBurning()
        return burning
    end

end
