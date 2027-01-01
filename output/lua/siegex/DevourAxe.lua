-- What a marine sees while an Onos has him swallowed: the stomach round him, and his own arms with
-- his axe, chopping at it. Loaded after TEH's lua/Combat/DevouredViewModel.lua (not loaded without TEH).
-- TEH's stomach view model still runs, unseen, and its animation still deals every blow. So strike
-- rate and who can be swallowed stay TEH's. The damage of a blow with the axe is devourDamage in sg_Config.lua,
-- and what it costs him himself is devourSelfDamage. Everything here is drawn for the marine himself.
-- Only with "devour": { "mode": "axe" } in SiegeX.json, or by chance with "random", the default. In mode normal TEH's own devour stays as it is. Each swallowed
-- marine keeps the mode he was swallowed with.
Script.Load("lua/sg_Config.lua")
if not DevouredViewModel then return end

-- The choice is the server's, made anew for every marine swallowed, so it goes to the clients with the weapon.
local function withAxe()
    if SiegeXPractice and SiegeXPractice.swallowing then return true end        -- pre-combat: always (precombat/Devour.lua)
    local mode = kSiegeConfig.devourAxe
    if mode == "random" then return math.random() < (tonumber(kSiegeConfig.devourAxeChance) or 0.33) end
    return mode and true or false
end
local create = DevouredViewModel.OnCreate
function DevouredViewModel:OnCreate(...)
    create(self, ...)
    if Server then self.sxNormal = not withAxe() end
end
Shared.LinkClassToMap("DevouredViewModel", DevouredViewModel.kMapName, { sxNormal = "boolean" }, true)

-- TEH reads this global at every blow. With the axe it holds devourDamage for that blow only, so a marine in mode
-- normal always strikes with TEH's own damage, whatever that is.
local baseTag = DevouredViewModel.OnTag

-- What a blow takes from the marine himself is a fixed number inside TEH's OnTag. TEH takes it with DeductHealth and names
-- this weapon as the cause, and nothing else does, so the number is changed there. Digestion names the Onos' weapon.
local function setOwnCost(marine)
    if not Server or not marine or marine.sxBlowCost or not marine.DeductHealth then return end
    marine.sxBlowCost = true
    local deduct = marine.DeductHealth
    marine.DeductHealth = function(player, damage, attacker, doer, ...)
        if doer and doer.isa and doer:isa("DevouredViewModel") and not doer.sxNormal then
            damage = tonumber(kSiegeConfig.devourSelfDamage) or damage
            if damage <= 0 then return false, 0 end
        end
        return deduct(player, damage, attacker, doer, ...)
    end
end

if baseTag then
    function DevouredViewModel:OnTag(...)
        if not self.sxNormal then setOwnCost(self:GetParent()) end
        local damage = not self.sxNormal and tonumber(kSiegeConfig.devourDamage)
        if not damage then return baseTag(self, ...) end
        local own = kDevourPunchDamage
        kDevourPunchDamage = damage
        local ok, result = pcall(baseTag, self, ...)
        kDevourPunchDamage = own
        if not ok then error(result, 0) end
        return result
    end
end

-- An Onos killed from inside was killed with the axe, so the kill message shows that. His own blows cost the marine
-- health too: when one of them ends him, his health is already 0 here, and that death stays the Onos' devour.
local baseIcon = DevouredViewModel.GetDeathIconIndex
function DevouredViewModel:GetDeathIconIndex()
    if self.sxNormal then return baseIcon and baseIcon(self) or kDeathMessageIcon.Devour end
    local marine = self:GetParent()
    if marine and marine.GetHealth and marine:GetHealth() <= 0 then
        return baseIcon and baseIcon(self) or kDeathMessageIcon.Devour
    end
    return kDeathMessageIcon.Axe
end

local kFolder = "models/siegex/devour/"
local kTiming = PrecacheAsset(kFolder.."devoured_timing_view.model")
local baseViewModel = DevouredViewModel.GetViewModelName
function DevouredViewModel:GetViewModelName(...)
    return self.sxNormal and baseViewModel(self, ...) or kTiming
end
local kWall = PrecacheAsset(kFolder.."gut_wall.model")
local kAcid = PrecacheAsset(kFolder.."gut_acid.model")
local kArms = PrecacheAsset("models/marine/axe/axe_view.model")
local kSwing = {
    male = PrecacheAsset("sound/NS2.fev/marine/axe/attack"),
    female = PrecacheAsset("sound/NS2.fev/marine/axe/attack_female"),
    bigmac = PrecacheAsset("sound/NS2.fev/marine/axe/attack_bigmac")
}
local kGulp = PrecacheAsset("sound/Devour.fev/Devour/devour_in")
local kBelly = PrecacheAsset("sound/Devour.fev/Devour/devour_ambience")
if not Client then return end
Script.Load("lua/siegex/DevourWatch.lua")

-- The sounds of a first devour would otherwise be loaded in that very moment, for whoever hears it: they are loaded
-- with the map. Only the sounds: the pictures are not prepared ahead any more (user's wish, 2026-12-29).
for _, name in ipairs({ kGulp, kBelly, "sound/Devour.fev/Devour/devour_out", "sound/Devour.fev/Devour/onos_punch_l", "sound/Devour.fev/Devour/onos_punch_r" }) do
    if Client.PrecacheLocalSound then pcall(Client.PrecacheLocalSound, name) end
end

-- TEH holds his camera 20 m down while he is inside, so its gulp, played at the Onos, hardly reaches him.
-- Its stomach sound is one 7 second clip that never repeats. Both are played here for him instead.
local kBellyTime = 6.9
-- That play comes before his weapon is known here, so it is kept and made up for if he is swallowed in mode normal.
local startForPlayer = StartSoundEffectForPlayer
local kept
if startForPlayer then
    function StartSoundEffectForPlayer(name, ...)
        if name == kBelly then              -- TEH's own single play
            local rest = { ... }
            kept = function() startForPlayer(name, unpack(rest)) end
            return
        end
        return startForPlayer(name, ...)
    end
end

-- The engine may have dropped a sound that has ended, and then any call on it throws.
local function hush(sound)
    if sound then pcall(Client.DestroySoundEffect, sound) end
end

local function playInside(name, volume)
    local sound
    local ok = pcall(function()
        sound = Client.CreateSoundEffect(Shared.GetSoundIndex(name))
        sound:Start()
        sound:SetCoords(Coords.GetIdentity())
        sound:SetPositional(false)
        sound:SetVolume(volume)
    end)
    if ok then return sound end
    hush(sound)
end

-- NS2's own axe swings. hit: seconds into it when the blade lands. roll: how the cut lies, in radians.
local kSide = { clips = { "attack1", "attack1_out" }, hit = 0.15, roll = 0.5 }
local kSlash = { clips = { "attack4" }, hit = 0.20, roll = 0.15 }
local kSlam = { clips = { "attack3" }, hit = 0.57, roll = 1.5 }
local kAttack, kAltAttack = { kSide, kSlash, kSide, kSlam }, { kSlam }
local kStrikes = { struggle3 = kAttack, struggle2 = kAltAttack }     -- clips of the unseen model
local kSwingTime = 0.80         -- just under one of TEH's strikes
local kWounds = 5
local kSize = 1.1

local function lookAngles(player)
    return player.GetViewAnglesForRendering and player:GetViewAnglesForRendering() or player:GetViewAngles()
end

local function newModel(name)
    local model = Client.CreateRenderModel(RenderScene.Zone_ViewModel)
    model:SetModel(Shared.GetModelIndex(name))
    model:InstanceMaterials()
    return { render = model, index = Shared.GetModelIndex(name), params = PoseParams() }
end

local function pose(part, clip, time)
    local model = Shared.GetModel(part.index)
    local index = model and model:GetSequenceIndex(clip) or -1
    if index < 0 then return end
    local poses, bones = PosesArray(), CoordsArray()
    model:GetReferencePose(poses)
    model:AccumulateSequence(index, time, part.params, poses)
    model:GetBoneCoords(poses, bones)
    part.render:SetBoneCoords(bones)
end

local function length(part, clip)
    local model = Shared.GetModel(part.index)
    local index = model and model:GetSequenceIndex(clip) or -1
    return index >= 0 and model:GetSequenceLength(index) or 0
end

local function armsName(self, player)
    local name
    if Axe and Axe.GetViewModelName and player.GetMarineTypeString and player.GetVariant then
        local ok, found = pcall(Axe.GetViewModelName, self, player:GetMarineTypeString(), player:GetVariant())
        name = ok and found
    end
    return name and Shared.GetModelIndex(name) ~= 0 and name or kArms
end

local function remove(self)
    local scene = self.sxScene
    self.sxScene = nil
    if scene then
        for _, part in pairs({ scene.wall, scene.acid, scene.arms }) do
            Client.DestroyRenderModel(part.render)
        end
        hush(scene.gulp)
        hush(scene.belly)
    end
end

local function build(self, player, now)
    local look = lookAngles(player)
    return {
        start = now, last = now, swings = 0, idle = now, hitAt = -10, next = 1, wounds = {}, throb = 0,
        -- The chamber stays put while he looks about. The far mouth is where he looked at first.
        base = Angles(0, look.yaw, 0):GetCoords(),
        wall = newModel(kWall), acid = newModel(kAcid), arms = newModel(armsName(self, player))
    }
end

-- Which of TEH's strikes is running: its clip, a mark that differs for every strike, and its start.
local function strike(view, now)
    local model = view and Shared.GetModel(view.modelIndex or 0)
    local sequence = model and view.animationSequence
    if not sequence or sequence < 0 then return end
    local clip = model:GetSequenceName(sequence)
    if not kStrikes[clip] then return end
    local span = model:GetSequenceLength(sequence) / math.max(view.animationSpeed or 1, 0.01)
    if span <= 0 then return end
    local round = math.max(0, math.floor((now - view.animationStart) / span))
    return clip, clip..tostring(view.animationStart)..":"..round, view.animationStart + round * span
end

local function swing(self, scene, player, now)
    local clip, mark, start = strike(player:GetViewModelEntity(), now)
    if clip and mark ~= scene.mark then
        scene.mark = mark
        scene.swings = scene.swings + 1
        local list = kStrikes[clip]
        local kind = list[(scene.swings - 1) % #list + 1]
        local total = 0
        for _, name in ipairs(kind.clips) do total = total + length(scene.arms, name) end
        -- A late look at a running strike still shows the whole swing.
        scene.swing = { kind = kind, start = math.max(start, now - 0.1), speed = math.max(1, total / kSwingTime), total = total }
        local sound = kSwing[player.GetMarineTypeString and player:GetMarineTypeString()] or kSwing.male
        Shared.PlayPrivateSound(player, sound, nil, 1.0, player:GetViewCoords().origin)
    end
    local current = scene.swing
    if not current then
        local span = length(scene.arms, "idle")
        pose(scene.arms, "idle", span > 0 and (now - scene.idle) % span or 0)
        return
    end
    local time = (now - current.start) * current.speed
    if not current.landed and time >= current.kind.hit then
        current.landed = true
        scene.hitAt = now
        -- Remember the cut by its direction inside the chamber, so it stays there when he looks away.
        local look = lookAngles(player):GetCoords().zAxis
        local base = scene.base
        local x = look:DotProduct(base.xAxis) + (math.random() - 0.5) * 0.30
        local y = look:DotProduct(base.yAxis) + (math.random() - 0.5) * 0.22
        local z = look:DotProduct(base.zAxis)
        local size = math.max(0.01, math.sqrt(x * x + y * y + z * z))
        scene.wounds[scene.next] = { x = x / size, y = y / size, z = z / size, at = now,
            roll = current.kind.roll + (math.random() - 0.5) * 0.5 }
        scene.next = scene.next % kWounds + 1
    end
    for _, name in ipairs(current.kind.clips) do
        local span = length(scene.arms, name)
        if time < span then
            pose(scene.arms, name, time)
            return
        end
        time = time - span
    end
    scene.swing, scene.idle = nil, now
    pose(scene.arms, "idle", 0)
end

local function draw(self, scene, player, now)
    local dt = math.min(now - scene.last, 0.1)
    scene.last = now
    swing(self, scene, player, now)

    local digest = Clamp(1 - player:GetHealthScalar(), 0, 1)
    if not self.sxGulped then
        self.sxGulped = true
        scene.gulp = playInside(kGulp, 1)
    end
    if now >= (scene.bellyAt or 0) then
        scene.bellyAt = now + kBellyTime
        hush(scene.belly)
        scene.belly = playInside(kBelly, 0.6 + 0.4 * digest)
    end
    -- The Onos' heart: two knocks, faster as it digests him.
    scene.throb = (scene.throb + dt * (1.0 + 0.7 * digest)) % 1
    local function knock(at) local d = (scene.throb - at) / 0.055 return math.exp(-d * d) end
    local beat = knock(0.12) + 0.6 * knock(0.36)
    -- A blow makes the wall flinch away and shudder.
    local since = now - scene.hitAt
    local flinch = math.exp(-since * 7) * math.cos(since * 26)
    local size = kSize * (1 - 0.10 * digest) * (1 - 0.008 * beat + 0.035 * flinch)

    -- This zone is drawn from the eye: turn the chamber against his view.
    local eye = lookAngles(player):GetCoords()
    local function turned(axis)
        return Vector(axis:DotProduct(eye.xAxis), axis:DotProduct(eye.yAxis), axis:DotProduct(eye.zAxis))
    end
    local base, coords = scene.base, Coords.GetIdentity()
    coords.xAxis, coords.yAxis, coords.zAxis = turned(base.xAxis) * size, turned(base.yAxis) * size, turned(base.zAxis) * size
    coords.origin = Vector(0, 0.010 * flinch, 0.030 * flinch)
    scene.wall.render:SetCoords(coords)
    local level = -0.46 + 0.17 * digest + 0.012 * flinch
    local pool = Coords.GetIdentity()
    pool.xAxis, pool.yAxis, pool.zAxis = coords.xAxis, coords.yAxis, coords.zAxis
    pool.origin = coords.origin + coords.yAxis * level
    scene.acid.render:SetCoords(pool)
    scene.arms.render:SetCoords(Coords.GetIdentity())
    pose(scene.wall, "idle", (now - scene.start) % math.max(length(scene.wall, "idle"), 0.1))
    pose(scene.acid, "idle", (now - scene.start) % math.max(length(scene.acid, "idle"), 0.1))

    local wall = scene.wall.render
    wall:SetMaterialParameter("level", level)
    wall:SetMaterialParameter("beat", Clamp(beat, 0, 1))
    wall:SetMaterialParameter("digest", digest)
    scene.acid.render:SetMaterialParameter("digest", digest)
    for i = 1, kWounds do
        local wound, name = scene.wounds[i], "w"..(i - 1)
        if wound then
            -- Opens at once, then slowly closes, but never quite.
            local age = now - wound.at
            wall:SetMaterialParameter(name.."x", wound.x)
            wall:SetMaterialParameter(name.."y", wound.y)
            wall:SetMaterialParameter(name.."z", wound.z)
            wall:SetMaterialParameter(name.."r", wound.roll)
            wall:SetMaterialParameter(name.."t", Clamp(age / 0.12, 0, 1) * math.max(0.45, 1 - age * 0.05))
        end
    end
    for _, part in pairs({ scene.wall, scene.acid, scene.arms }) do part.render:SetIsVisible(true) end
end

local baseRender = DevouredViewModel.OnUpdateRender
function DevouredViewModel:OnUpdateRender(...)
    if baseRender then baseRender(self, ...) end
    local player = Client.GetLocalPlayer()
    if not (player and self:GetParent() == player and player:GetIsAlive() and player:GetActiveWeapon() == self)
        or player.isOnosDying or (player.GetIsThirdPerson and player:GetIsThirdPerson()) then
        remove(self)
        return
    end
    local belly = kept
    kept = nil
    if self.sxNormal then
        remove(self)
        if belly then belly() end
        return
    end
    local now = Shared.GetTime()
    self.sxScene = self.sxScene or build(self, player, now)
    draw(self, self.sxScene, player, now)
end

local baseDestroy = DevouredViewModel.OnDestroy or Weapon.OnDestroy
function DevouredViewModel:OnDestroy(...)
    remove(self)
    return baseDestroy(self, ...)
end
