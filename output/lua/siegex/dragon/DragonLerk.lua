-- SiegeX optional module: the dragon Lerk. A larger Lerk with a tail.
--
-- Size: the Lerk's model is drawn lerkScale times its stock size. The game places a model's hit
-- shapes with the same coordinates it draws the model with, so the hitbox is given the same scale;
-- the server does this too. The capsule the Lerk moves with (what collides with walls, doors and
-- vents) keeps its stock size, and so does the height of the eyes.
--
-- Tail: drawn by every client for every Lerk it sees, out of the pieces made by
-- the SiegeX++ tail model generator: a row of segments, each 0.88 times the size of the one before,
-- and a spade at the end. The pieces are not part of the Lerk's model and have no hitbox. The tail
-- starts at the Lerk's root bone, so it follows the body through every animation, and from there
-- each joint trails after the one before it: the tail swings behind a Lerk that turns and streams
-- out behind one that flies. It wears the material of the Lerk's skin and fades with a cloaked
-- Lerk. The Lerk's own player does not see it in first person.

Script.Load("lua/siegex/dragon/Settings.lua")


-- Precached by the server, the clients and the prediction VM alike, so that all of them number
-- their models the same way.
local kSegmentModels =
{
    PrecacheAsset("models/siege/lerk_tail_a.model"),
    PrecacheAsset("models/siege/lerk_tail_b.model"),
    PrecacheAsset("models/siege/lerk_tail_c.model"),
    PrecacheAsset("models/siege/lerk_tail_d.model"),
}
local kTipModel = PrecacheAsset("models/siege/lerk_tail_tip.model")
local kAnchorModel = PrecacheAsset("models/siege/lerk_tail_anchor.model")
local kShadowMaterial = PrecacheAsset("models/alien/lerk/lerk_shadow.material")

-- ---------------------------------------------------------------------------------------------
-- Size
-- ---------------------------------------------------------------------------------------------

-- A mixin, so that it is merged in after the stock adjustments of the model's coordinates
-- (WallMovementMixin turns the model about its middle, CrouchMoveMixin lowers it): the Lerk grows
-- from its feet, whatever they did. All of them change the same Coords object in place.
SiegeXDragonScaleMixin = CreateMixin(SiegeXDragonScaleMixin)
SiegeXDragonScaleMixin.type = "SiegeXDragonScale"

function SiegeXDragonScaleMixin:__initmixin()
end

function SiegeXDragonScaleMixin:OnAdjustModelCoords(modelCoords)

    local scale = SiegeXDragon.scale()
    if scale ~= 1 then
        modelCoords.xAxis = modelCoords.xAxis * scale
        modelCoords.yAxis = modelCoords.yAxis * scale
        modelCoords.zAxis = modelCoords.zAxis * scale
    end

    return modelCoords

end

local stockOnCreate = Lerk.OnCreate
function Lerk:OnCreate()

    stockOnCreate(self)

    InitMixin(self, SiegeXDragonScaleMixin)

end

if not Client then return end

-- ---------------------------------------------------------------------------------------------
-- Tail
-- ---------------------------------------------------------------------------------------------

if not SiegeXDragon.lerkTail then return end

-- Where the tail leaves the body, in the frame of the Lerk's root bone (Spine_00). In the model's
-- own frame this is inside the rump, 0.735 m above the feet and 0.315 m behind them, pointing
-- backwards and 38 degrees down: the line of the Lerk's back, which falls away there. The rounded
-- start of the first segment stays inside the body and the tail comes out from under the last
-- bone plates of the back, its own plates carrying on their row (at lerkTailLength 0.7; a thicker
-- tail stands proud of the back). The numbers below are that, seen from the bone as it stands in
-- the model's reference pose (the bone's x axis points forwards and up, its y axis down, its z
-- axis to the Lerk's right).
local kBasePoint = Vector(-0.0114, 0.0079, 0)
local kBaseDirection = Vector(-0.8662, 0.4997, 0)
local kBaseUp = Vector(-0.4997, -0.8662, 0)

local kSegmentLength = 0.2      -- of the segment model, see make_lerk_tail.py
local kTaper = 0.88             -- size of each segment compared to the one before
local kMaxStep = 0.05           -- longest time step the tail is moved by at once
local kTeleportDistance = 4     -- a Lerk that moved this far in one frame: the tail starts again

-- One entry for every Lerk with a tail, by entity id:
-- { models (segments, then the tip), points (the joints), variant, lastTime, hidden }
local tails = { }

local anchorAttachPoint         -- index of the attach point "tail" in the anchor model

-- The Lerk's root bone in the world. The anchor model has one bone and an attach point on it;
-- asked about the Lerk's bones, that attach point is the Lerk's bone 0. Nil while the Lerk has no
-- bones yet.
local function GetRootBoneCoords(lerk)

    local boneCoords = lerk.boneCoords
    local modelCoords = lerk._modelCoords
    if not boneCoords or not modelCoords or boneCoords:GetSize() < 1 then
        return nil
    end

    local anchor = Shared.GetModel(Shared.GetModelIndex(kAnchorModel))
    if not anchor then
        return nil
    end

    if not anchorAttachPoint then
        anchorAttachPoint = anchor:GetAttachPointIndex("tail")
    end
    if anchorAttachPoint < 0 or not anchor:GetAttachPointExists(anchorAttachPoint) then
        return nil
    end

    return modelCoords * anchor:GetAttachPointCoords(anchorAttachPoint, boneCoords)

end

local function CreateModel(modelName)

    local model = Client.CreateRenderModel(RenderScene.Zone_Default)
    model:SetModel(Shared.GetModelIndex(modelName))
    model:SetIsVisible(false)
    return model

end

local function CreateTail(count)

    local tail = { models = { }, points = { }, hidden = true }

    for i = 1, count do
        tail.models[i] = CreateModel(kSegmentModels[(i - 1) % #kSegmentModels + 1])
    end
    tail.models[count + 1] = CreateModel(kTipModel)

    return tail

end

local function RemoveTail(lerkId)

    local tail = tails[lerkId]
    if tail then

        for _, model in ipairs(tail.models) do
            Client.DestroyRenderModel(model)
        end
        tails[lerkId] = nil

    end

end

local function HideTail(tail)

    if not tail.hidden then

        for _, model in ipairs(tail.models) do
            model:SetIsVisible(false)
        end
        tail.hidden = true

    end

    -- It starts again from the body when it is shown the next time.
    tail.lastTime = nil

end

-- The tail wears what the Lerk wears. The stock skins are material swaps on the Lerk's model,
-- except Shadow, which is a model of its own with its material built in.
local function UpdateSkin(lerk, tail)

    local variant = lerk.lerkVariant
    if tail.variant == variant then
        return
    end

    for _, model in ipairs(tail.models) do
        if not model:GetReadyForOverrideMaterials() then
            return      -- still loading: next frame
        end
    end

    local material
    if variant == kLerkVariants.shadow then
        material = kShadowMaterial
    elseif variant ~= kDefaultLerkVariant and variant ~= nil then
        local ok, found = pcall(GetPrecachedCosmeticMaterial, "Lerk", variant)
        if ok and type(found) == "string" then
            material = found
        end
    end

    for _, model in ipairs(tail.models) do
        if material then
            model:SetOverrideMaterial(0, material)
        else
            model:ClearOverrideMaterials()
        end
    end

    tail.variant = variant

end

-- How much of a Lerk's model is drawn while it cloaks, as CloakableMixin works it out.
local function GetShownAmount(lerk)

    local cloak = lerk.GetCloakFraction and lerk:GetCloakFraction() or 0
    return 1 - Clamp(cloak / 0.125, 0, 1)

end

local function UpdateLerk(lerk, now, localPlayer)

    local lerkId = lerk:GetId()
    local tail = tails[lerkId]

    local shown = 0
    if lerk:GetIsAlive() and lerk:GetIsVisible() and not (lerk == localPlayer and localPlayer:GetIsFirstPerson()) then
        shown = GetShownAmount(lerk)
    end

    local root = shown > 0 and GetRootBoneCoords(lerk) or nil
    if not root then

        if tail then
            HideTail(tail)
        end
        return

    end

    local count = math.max(2, math.min(16, math.floor(SiegeXDragon.lerkTailSegments or 8)))
    if tail and #tail.models ~= count + 1 then
        RemoveTail(lerkId)
        tail = nil
    end
    if not tail then
        tail = CreateTail(count)
        tails[lerkId] = tail
    end

    -- The root bone carries the Lerk's size: its axes are as long as the Lerk is scaled.
    local size = root.xAxis:GetLength()
    if size < 0.01 then
        HideTail(tail)
        return
    end

    local base = root:TransformPoint(kBasePoint)
    local out = GetNormalizedVector(root:TransformVector(kBaseDirection))
    local up = GetNormalizedVector(root:TransformVector(kBaseUp))
    local side = GetNormalizedVector(up:CrossProduct(out))

    local points = tail.points
    local length = kSegmentLength * size * (SiegeXDragon.lerkTailLength or 1)

    local restart = not tail.lastTime or not points[0] or (points[0] - base):GetLength() > kTeleportDistance
    local step = restart and 0 or math.min(kMaxStep, math.max(0, now - tail.lastTime))
    tail.lastTime = now

    -- How far a joint moves towards where the tail would be at rest, this frame.
    local follow = 1 - math.exp(-(SiegeXDragon.lerkTailStiffness or 9) * step)
    local sway = SiegeXDragon.lerkTailSway or 0.12
    local droop = SiegeXDragon.lerkTailDroop or 0.1
    local maxBendCos = math.cos(math.rad(SiegeXDragon.lerkTailMaxBend or 28))
    local curl = math.tan(math.rad(SiegeXDragon.lerkTailCurl or 7))

    points[0] = base

    local previous = out        -- the direction of the segment before
    local segment = length

    for i = 1, count do

        -- At rest a segment carries on where the one before points, turned a little towards the
        -- Lerk's back (the tail leaves the body pointing down and curves up again), hangs a
        -- little, and swings slowly from side to side, more towards the end.
        local phase = now * 1.7 - i * 0.55
        local rest = previous + side * (math.sin(phase) * sway * i / count) - Vector(0, droop * i / count, 0)
        if i > 1 then
            rest = rest + up * curl
        end
        rest = GetNormalizedVector(rest)

        local from = points[i - 1]
        local target = from + rest * segment

        local point = points[i]
        if restart or not point then
            point = target
        else
            point = point + (target - point) * follow
        end

        -- A segment keeps its length and bends only so far against the one before.
        local direction = point - from
        if direction:GetLengthSquared() < 0.000001 then
            direction = rest
        else
            direction = GetNormalizedVector(direction)
        end

        local cos = direction:DotProduct(previous)
        if cos < maxBendCos then

            local across = direction - previous * cos
            if across:GetLengthSquared() < 0.000001 then
                across = side
            else
                across = GetNormalizedVector(across)
            end
            direction = previous * maxBendCos + across * math.sqrt(1 - maxBendCos * maxBendCos)

        end

        points[i] = from + direction * segment

        previous = direction
        segment = segment * kTaper

    end

    UpdateSkin(lerk, tail)

    -- Place the pieces: each from its joint towards the next, its back towards the Lerk's back.
    local scale = size * (SiegeXDragon.lerkTailLength or 1)
    local hidden = Clamp(1 - shown, 0, 1)

    for i = 1, count + 1 do

        local from = points[i - 1]
        local direction
        if i <= count then
            direction = GetNormalizedVector(points[i] - from)
        else
            direction = GetNormalizedVector(points[count] - points[count - 1])
        end

        local coords = Coords.GetLookIn(from, direction, up)
        coords.xAxis = coords.xAxis * scale
        coords.yAxis = coords.yAxis * scale
        coords.zAxis = coords.zAxis * scale

        local model = tail.models[i]
        model:SetCoords(coords)
        model:SetMaterialParameter("hiddenAmount", hidden)
        model:SetIsVisible(true)

        if i <= count then
            scale = scale * kTaper
        end

    end

    tail.hidden = false

end

local function UpdateTails()

    local now = Shared.GetTime()
    local localPlayer = Client.GetLocalPlayer()
    local seen = { }

    for _, lerk in ientitylist(Shared.GetEntitiesWithClassname("Lerk")) do
        seen[lerk:GetId()] = true
        UpdateLerk(lerk, now, localPlayer)
    end

    -- A Lerk that left without Lerk:OnDestroy having been here (it should not happen).
    for lerkId in pairs(tails) do
        if not seen[lerkId] then
            RemoveTail(lerkId)
        end
    end

end

local broken = false

Event.Hook("UpdateRender", function()

    if broken then
        return
    end

    -- One failure must not stop the rest of the frame, nor repeat every frame.
    local ok, err = pcall(UpdateTails)
    if not ok then

        broken = true
        Shared.Message("Siege dragon Lerk tail stopped: " .. tostring(err))

        for lerkId in pairs(tails) do
            pcall(RemoveTail, lerkId)
        end

    end

end)

local stockOnDestroy = Lerk.OnDestroy
function Lerk:OnDestroy()

    pcall(RemoveTail, self:GetId())

    stockOnDestroy(self)

end
