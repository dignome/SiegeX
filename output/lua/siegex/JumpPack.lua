-- siegex map pickup. Crouch and jump while running to boost.
Script.Load("lua/ScriptActor.lua")
Script.Load("lua/Mixins/BaseModelMixin.lua")
Script.Load("lua/Mixins/ModelMixin.lua")
Script.Load("lua/TeamMixin.lua")

local kAttachPoint = "JetPack"      -- Jetpack.kAttachPoint

class 'JumpPackOnBack' (ScriptActor)

JumpPackOnBack.kMapName = "siegejumppack"
JumpPackOnBack.kModelName = PrecacheAsset("models/siege/jump_pack.model")
local kAnimationGraph = PrecacheAsset("models/marine/jetpack/jetpack.animation_graph")

local networkVars = { }
AddMixinNetworkVars(BaseModelMixin, networkVars)
AddMixinNetworkVars(ModelMixin, networkVars)
AddMixinNetworkVars(TeamMixin, networkVars)

function JumpPackOnBack:OnCreate()

    ScriptActor.OnCreate(self)

    InitMixin(self, BaseModelMixin)
    InitMixin(self, ModelMixin)
    InitMixin(self, TeamMixin)

    self:SetTeamNumber(kTeam1Index)
    self:SetModel(JumpPackOnBack.kModelName, kAnimationGraph)

end

function JumpPackOnBack:GetTechId()
    return kTechId.Jetpack
end

-- Only visible when the marine is (and not to the marine himself in first person: the stock
-- jetpack is drawn the same way).
function JumpPackOnBack:OnGetIsVisible(visibleTable, viewerTeamNumber)

    local parent = self:GetParent()
    if parent then
        visibleTable.Visible = parent:GetIsVisible()
    end

end

Shared.LinkClassToMap("JumpPackOnBack", JumpPackOnBack.kMapName, networkVars)

-- ---------------------------------------------------------------------------------------------
-- Energy
-- ---------------------------------------------------------------------------------------------

local settings = {
    jumpPackSound = "sound/NS2.fev/marine/heavy/jump",
    jumpPackEmptySound = "sound/NS2.fev/marine/common/jetpack_empty"
}
local function Setting(name, default)
    local value = settings[name]
    if value == nil then
        return default
    end
    return value
end

-- What a server may set: jumpPackBoost in SiegeX.json, for all maps or one. The marine's own game works out the boost
-- too, so the server tells the clients through the game info entity.
local kBoost = {
    speed = { "jumpPackSpeed", "JumpPackSpeed", 13 },               -- metres a second forward
    lift = { "jumpPackLift", "JumpPackLift", 7 },                   -- metres a second upward
    count = { "jumpPackCount", "JumpPackCount", 3 },                -- boosts in a full pack
    recharge = { "jumpPackRecharge", "JumpPackRecharge", 12 }       -- seconds from empty to full
}
function SiegeJumpPackBoost(name)

    local entry = kBoost[name]
    if Server then
        local map = (kSiegeConfig.jumpPackMaps or { })[Shared.GetMapName()]
        local value = tonumber(map and map[name] or kSiegeConfig[entry[1]]) or entry[3]
        return math.floor(value * 10 + 0.5) / 10        -- as exact as the clients get it
    end

    local info = GetGameInfoEntity and GetGameInfoEntity()
    local value = info and info[entry[2]] or 0
    return value > 0 and value or entry[3]

end

if Server then

    local nextTell = 0
    Event.Hook("UpdateServer", function()

        local now = Shared.GetTime()
        if now < nextTell and nextTell - now <= 1 then return end
        nextTell = now + 1

        local info = GetGameInfoEntity and GetGameInfoEntity()
        if not info then return end
        for name, entry in pairs(kBoost) do
            local value = SiegeJumpPackBoost(name)
            if info[entry[2]] ~= value then info[entry[2]] = value end
        end

    end)

end

-- What one boost takes: just under its share, 0.33 with three. What the last one leaves counts as none (kEmpty).
local function GetCost()
    return 0.99 / math.max(1, SiegeJumpPackBoost("count"))
end

local function HasPack(player)
    return player.siegeJumpPack == true and not player:isa("JetpackMarine") and not player:isa("Exo")
end

-- A bot (no Jump Packs for bots for now: they neither buy nor pick one up). On a client a player
-- has no client object and counts as no bot.
function SiegeJumpPackIsBot(player)
    local client = player and player.GetClient and player:GetClient()
    return client ~= nil and client.GetIsVirtual ~= nil and client:GetIsVirtual() == true
end

function SiegeJumpPackHas(player)
    return player ~= nil and HasPack(player)
end

-- 0 to 1: the energy he has now (it recharges from jumpPackRechargeDelay seconds after the last
-- long jump).
function SiegeJumpPackEnergy(player)

    if not player or not player.siegeJumpPack then
        return 0
    end

    local since = Shared.GetTime() - (player.siegeJumpEnergyAt or 0) - Setting("jumpPackRechargeDelay", 1.5)
    local gain = since > 0 and since / math.max(0.1, SiegeJumpPackBoost("recharge")) or 0

    return math.min(1, (player.siegeJumpEnergy or 1) + gain)

end

-- True while the pack was emptied and has not recharged to full yet (no long jump).
function SiegeJumpPackExhausted(player)
    return player ~= nil and player.siegeJumpExhausted == true and SiegeJumpPackEnergy(player) < 1
end

-- ---------------------------------------------------------------------------------------------
-- The long jump and the easier bunny hop (on the server and in the marine's own prediction)
-- ---------------------------------------------------------------------------------------------

-- The sounds in the settings, made known to the game when it loads (an unknown sound does not play).
local kSounds = { }
for _, setting in ipairs({ "jumpPackSound", "jumpPackEmptySound" }) do
    local sound = Setting(setting, nil)
    if type(sound) == "string" and sound ~= "" then
        kSounds[setting] = PrecacheAsset(sound)
    end
end

local soundFailed = false

-- On the marine: on the server for everyone else, and in his own prediction for himself (the
-- server leaves him out, as the game does with its own jump sounds).
local function PlaySound(player, setting)

    local sound = kSounds[setting]
    if not sound or not StartSoundEffectOnEntity then
        return
    end

    local ok, err = pcall(StartSoundEffectOnEntity, sound, player, 1, player)
    if not ok and not soundFailed then
        soundFailed = true
        Shared.Message("Siege jump pack: the sound " .. tostring(sound) .. " did not play: " .. tostring(err))
    end

end

local kEmpty = 0.03       -- energy below this counts as none

local stockModifyJump = Marine.ModifyJump
function Marine:ModifyJump(input, velocity, jumpVelocity)

    if stockModifyJump then
        stockModifyJump(self, input, velocity, jumpVelocity)
    end

    if not HasPack(self) then
        return
    end

    local now = Shared.GetTime()

    -- Crouch pressed a moment ago (and still held), and moving.
    local crouched = self.GetCrouching and self:GetCrouching()
    if not crouched or now - (self.timeOfCrouchChange or 0) > Setting("jumpPackCrouchWindow", 0.5) then
        return
    end

    if velocity:GetLengthXZ() < Setting("jumpPackMinSpeed", 1.3) then
        return
    end

    local energy = SiegeJumpPackEnergy(self)
    local cost = GetCost()
    if energy < kEmpty or SiegeJumpPackExhausted(self) then
        PlaySound(self, "jumpPackEmptySound")
        return
    end

    -- Along the view, level.
    local view = self:GetViewCoords().zAxis
    local forward = Vector(view.x, 0, view.z)
    if forward:GetLength() < 0.01 then
        forward = Vector(velocity.x, 0, velocity.z)
    end
    forward:Normalize()

    local speed = SiegeJumpPackBoost("speed")

    -- (DoJump adds the x and z of the jump to the velocity and sets its y.)
    jumpVelocity.x = forward.x * speed - velocity.x
    jumpVelocity.z = forward.z * speed - velocity.z
    jumpVelocity.y = SiegeJumpPackBoost("lift")

    -- What it shows is what it has: a jump takes its cost (or what is left), and only at 0 is
    -- the pack exhausted (until full again). A crumb under kEmpty counts as 0 (three jumps of
    -- 0.33 leave 0.01).
    local left = energy - cost
    if left < kEmpty then
        left = 0
    end
    self.siegeJumpEnergy = left
    self.siegeJumpExhausted = left <= 0
    self.siegeJumpEnergyAt = now

    PlaySound(self, "jumpPackSound")

end

-- Hit by the enemy (a lerk's spikes, a skulk's bite, a hydra: anything of the other team that
-- hurts him): for jumpPackHitTime seconds the pack gives no easier hopping (full landing slowdown,
-- ground friction from the first moment, no hopping on held jump), so the hop he is in ends when
-- he lands. And at the hit, in the air, his speed over his running speed is cut to
-- jumpPackHitSlow of itself. (siegeJumpHitAt is networked, so his own prediction agrees.)
local function GetHopBroken(player)
    return Shared.GetTime() - (player.siegeJumpHitAt or 0) < Setting("jumpPackHitTime", 1.0)
end

-- The easier hopping: only within jumpPackHopWindow seconds of his last long jump
-- (siegeJumpEnergyAt, networked, is set by each long jump), and not while hit.
local function GetHopHelp(player)

    if GetHopBroken(player) then
        return false
    end

    local window = Setting("jumpPackHopWindow", 6)
    if window <= 0 then
        return true
    end

    local boostedAt = player.siegeJumpEnergyAt or 0
    return boostedAt > 0 and Shared.GetTime() - boostedAt < window

end

-- Landing slows a marine down; with the pack only a little.
local stockLandSlowDown = Marine.ModifyJumpLandSlowDown
function Marine:ModifyJumpLandSlowDown(slowdownScalar)

    if stockLandSlowDown then
        slowdownScalar = stockLandSlowDown(self, slowdownScalar)
    end

    if HasPack(self) and GetHopHelp(self) then
        slowdownScalar = slowdownScalar * Setting("jumpPackLandSlowScale", 0.25)
    end

    return slowdownScalar

end

-- A marine is on the ground at once when he lands (full ground friction from the first move).
-- With the pack the first moments still count as air, so a hop straight away keeps the speed.
local stockGroundFraction = Marine.ModifyGroundFraction
function Marine:ModifyGroundFraction(groundFraction)

    if stockGroundFraction then
        groundFraction = stockGroundFraction(self, groundFraction)
    end

    if groundFraction > 0 and HasPack(self) and GetHopHelp(self) and self.timeGroundTouched
            and Shared.GetTime() - self.timeGroundTouched < Setting("jumpPackHopGrace", 0.15) then

        local velocity = self:GetVelocity()
        if velocity and velocity:GetLengthXZ() <= Setting("jumpPackHopMaxSpeed", 9) then
            return 0
        end

    end

    return groundFraction

end

-- Holding jump hops again as soon as he is on the ground (the stock code wants jump let go and
-- pressed again).
local stockHandleButtons = Marine.HandleButtons
function Marine:HandleButtons(input)

    if HasPack(self) and GetHopHelp(self) and Setting("jumpPackHoldToHop", true) and self.jumpHandled
            and bit.band(input.commands, Move.Jump) ~= 0 and self.GetIsOnGround and self:GetIsOnGround()
            and Shared.GetTime() - (self.timeOfLastJump or 0) > 0.2 then
        self.jumpHandled = false
    end

    return stockHandleButtons(self, input)

end

-- ---------------------------------------------------------------------------------------------
-- Server: equipping and losing the pack
-- ---------------------------------------------------------------------------------------------

if Server then

    function SiegeJumpPackTake(marine)

        if not marine then
            return
        end

        marine.siegeJumpPack = false

        local back = marine.siegeJumpPackId and marine.siegeJumpPackId ~= Entity.invalidId and Shared.GetEntity(marine.siegeJumpPackId)
        marine.siegeJumpPackId = Entity.invalidId
        if back and back:isa("JumpPackOnBack") and back:GetParent() == marine then
            DestroyEntity(back)
        end

    end

    function SiegeJumpPackGive(marine)

        SiegeJumpPackTake(marine)

        marine.siegeJumpPack = true
        marine.siegeJumpEnergy = 1
        marine.siegeJumpExhausted = false
        marine.siegeJumpEnergyAt = 0

        local back = CreateEntity(JumpPackOnBack.kMapName, marine:GetAttachPointOrigin(kAttachPoint), marine:GetTeamNumber())
        if back then
            back:SetParent(marine)
            back:SetAttachPoint(kAttachPoint)
            marine.siegeJumpPackId = back:GetId()
        end

    end

    if Marine.OnKill then
        local stockOnKill = Marine.OnKill
        function Marine:OnKill(...)
            SiegeJumpPackTake(self)
            return stockOnKill(self, ...)
        end
    end

    -- Hit by the enemy: the hop ends (see GetHopBroken above).
    local stockOnTakeDamage = Marine.OnTakeDamage
    function Marine:OnTakeDamage(damage, attacker, doer, point, direction, damageType, preventAlert)

        if HasPack(self) and (damage or 0) > 0 and attacker and attacker.GetTeamNumber
                and attacker:GetTeamNumber() == GetEnemyTeamNumber(self:GetTeamNumber()) then

            self.siegeJumpHitAt = Shared.GetTime()

            local onGround = self.GetIsOnGround and self:GetIsOnGround()
            local velocity = self:GetVelocity()
            if not onGround and velocity then

                local speed = velocity:GetLengthXZ()
                local run = Marine.kRunMaxSpeed or 5.75

                if speed > run then
                    local wanted = math.max(run, speed * Setting("jumpPackHitSlow", 0.5))
                    local scale = wanted / speed
                    self:SetVelocity(Vector(velocity.x * scale, velocity.y, velocity.z * scale))
                end

            end

        end

        if stockOnTakeDamage then
            return stockOnTakeDamage(self, damage, attacker, doer, point, direction, damageType, preventAlert)
        end

    end

    local stockOnDestroy = Marine.OnDestroy
    function Marine:OnDestroy()
        pcall(SiegeJumpPackTake, self)
        return stockOnDestroy(self)
    end

end

-- ---------------------------------------------------------------------------------------------
-- Client: the energy line on his screen (siegex/GUISiegeJumpPack.lua)
-- ---------------------------------------------------------------------------------------------

if Client then

    SiegeJumpPack = SiegeJumpPack or { }

    local screen
    local hadPack = false
    local lastJumpAt = 0

    Event.Hook("UpdateClient", function()

        local ok, err = pcall(function()

            local player = Client.GetLocalPlayer()
            local has = player ~= nil and player:isa("Marine") and player:GetIsAlive() and HasPack(player)

            SiegeJumpPack.has = has == true
            SiegeJumpPack.energy = has and SiegeJumpPackEnergy(player) or 0
            SiegeJumpPack.cost = GetCost()
            SiegeJumpPack.exhausted = has and SiegeJumpPackExhausted(player) or false

            -- The hint (how to long jump) for his first few jumps with a new pack.
            if has and not hadPack then
                SiegeJumpPack.hintLeft = math.max(0, math.floor(tonumber(Setting("jumpPackHintJumps", 4)) or 0))
                lastJumpAt = player.timeOfLastJump or 0
            end
            hadPack = has == true

            if has and (SiegeJumpPack.hintLeft or 0) > 0 then
                local jumpedAt = player.timeOfLastJump or 0
                -- (One jump, however often the prediction goes over it.)
                if jumpedAt > lastJumpAt + 0.3 then
                    SiegeJumpPack.hintLeft = SiegeJumpPack.hintLeft - 1
                end
                if jumpedAt > lastJumpAt then
                    lastJumpAt = jumpedAt
                end
            end

            if has and not screen then
                screen = GetGUIManager():CreateGUIScriptSingle("siegex/GUISiegeJumpPack")
            end

        end)

        if not ok and not SiegeJumpPack.errorTold then
            SiegeJumpPack.errorTold = true
            Shared.Message("Siege jump pack (client) failed: " .. tostring(err))
        end

    end)

end
