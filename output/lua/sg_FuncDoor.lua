-- Derived from ns2siege+ Custom Game Mode, ZycaR (c) 2016. MIT License,
-- Copyright (c) 2012 LoDC. The full notice and all credits are in CREDITS.txt.
--
-- siegex for build 347: the siege door entity (ns2siege_funcdoor).
--
-- A door is placed in the level in its SHUT position. During warm-up it stands open; when the
-- round starts it shuts, and the gamerules open it again when the timer for its type runs out.
--
-- Level properties:
--   type         0 = front door, 1 = siege door (other values are left to the map's own code)
--   model        model file; the siege glass door is used when this is empty or missing
--   scale        model scale
--   direction    0 up, 1 down, 2 left, 3 right, 4 front, 5 back (in the door's own axes)
--   distance     how far the door slides, in metres
--   speed        slide speed, in metres per second
--   emitMessage  optional signal sent when the door starts to open

Script.Load("lua/sg_Config.lua")
Script.Load("lua/ScriptActor.lua")
Script.Load("lua/ObstacleMixin.lua")
Script.Load("lua/MapBlipMixin.lua")
Script.Load("lua/Mixins/SignalEmitterMixin.lua")

class 'FuncDoor' (ScriptActor)

FuncDoor.kMapName = "ns2siege_funcdoor"

-- Closer than this to the open position counts as open.
FuncDoor.kOpenDelta = 0.001

FuncDoor.kDefaultDistance = 10
FuncDoor.kDefaultSpeed = 3

-- This mod's two doors, then a stock door if the mod's models are not installed.
FuncDoor.kGlassDoorModel = "models/siege/siege_glass_door.model"      -- the skull door
FuncDoor.kWindowDoorModel = "models/siege/siege_window_door.model"    -- one big round window
FuncDoor.kStockDoorModel = "models/props/eclipse/eclipse_wallmodsE_02_door.model"

local kDoorStyles = { skull = FuncDoor.kGlassDoorModel, window = FuncDoor.kWindowDoorModel }

local function GetModelExists(fileName)
    return type(fileName) == "string" and fileName ~= "" and GetFileExists(fileName)
end

-- The file a map's model name stands for. A Linux server tells capital and small letters apart
-- in file names and Windows does not, and maps are made on Windows: sg_tachihata, sg_veil, sg_cave
-- and sg_supersiege9001 all write "eclipse_wallmodse_02_door.model" for the game's
-- "eclipse_wallmodsE_02_door.model". On a Linux server that name finds no file, so the door could
-- not be measured (and with the map's own model it would have had no collision at all). Returns
-- the name as the file is really spelt, or nil if there is no such file in any spelling.
local resolvedModels = { }

local function ResolveModel(fileName)

    if type(fileName) ~= "string" or fileName == "" then
        return nil
    end

    if resolvedModels[fileName] ~= nil then
        return resolvedModels[fileName] or nil
    end

    local found = false

    if GetFileExists(fileName) then
        found = fileName
    else

        local lower = string.lower(fileName)

        for _, known in ipairs({ FuncDoor.kStockDoorModel, FuncDoor.kGlassDoorModel, FuncDoor.kWindowDoorModel }) do
            if not found and string.lower(known) == lower and GetFileExists(known) then
                found = known
            end
        end

        -- Any other model: look through its folder for the same name in another spelling.
        if not found and Shared.GetMatchingFileNames then

            local folder = string.match(fileName, "^(.*/)") or ""
            local files = { }
            pcall(Shared.GetMatchingFileNames, folder .. "*.model", false, files)

            for _, name in ipairs(files) do

                local full = (string.find(name, "/", 1, true) and name) or (folder .. name)
                if string.lower(full) == lower and GetFileExists(full) then
                    found = full
                    break
                end

            end

        end

        if found then
            Shared.Message("Siege door: the map writes " .. fileName .. " for " .. found)
        end

    end

    resolvedModels[fileName] = found
    return found or nil

end

local function GetFallbackModel()
    if GetModelExists(FuncDoor.kGlassDoorModel) then
        return FuncDoor.kGlassDoorModel
    end
    return FuncDoor.kStockDoorModel
end

-- The model kSiegeConfig asks for, for this kind of door, if it is installed.
-- None where the map's own doors are to stay (doorLook, server only).
local function GetConfiguredModel(doorType)

    if ((kSiegeConfig.doorLookMaps or {})[Shared.GetMapName()] or kSiegeConfig.doorLook) == "map" then
        return nil
    end

    local style
    if doorType == kSiegeDoorType then
        style = kSiegeConfig.doorModelSiege
    elseif doorType == kSuddenDeathDoorType then
        style = kSiegeConfig.doorModelSuddenDeath
    elseif doorType == kFrontDoorType or doorType == nil then
        style = kSiegeConfig.doorModelFront
    end

    local fileName = style and kDoorStyles[style]
    if fileName and GetModelExists(fileName) then
        return fileName
    end
    return nil

end

-- This mod's doors at scale 1: 4 m wide (x), 4 m tall (y, from the bottom edge), 0.3 m thick (z).
local kOwnDoorSize = Vector(4, 4, 0.3)
local kOwnDoorCentre = Vector(0, 2, 0)

-- Is this the door every siege map gets when its maker picks none (the stock Eclipse wall door,
-- or another listed in doorDefaultModels)? Only those are shown as one of this mod's doors; a map
-- that picked a door model of its own keeps it (doorKeepMapModel).
local function IsDefaultMapModel(fileName)

    local name = string.lower(ToString(fileName or ""))

    if name == string.lower(FuncDoor.kStockDoorModel) then
        return true
    end

    for _, other in ipairs(kSiegeConfig.doorDefaultModels or {}) do
        if name == string.lower(other) then
            return true
        end
    end

    return false

end

local function IsOwnModel(fileName)
    return fileName == FuncDoor.kGlassDoorModel or fileName == FuncDoor.kWindowDoorModel
end

local function GetMapScale(self)

    local scale = self.scale
    if scale and scale:GetLength() ~= 0 then
        return scale
    end
    return Vector(1, 1, 1)

end

local function Component(v, axis)
    return (axis == 1 and v.x) or (axis == 2 and v.y) or v.z
end

local function Axis(axis, length)
    return Vector(axis == 1 and length or 0, axis == 2 and length or 0, axis == 3 and length or 0)
end

-- Works out how to place one of this mod's doors so that it fills the box the map's own door
-- model filled at the map's scale: which way it faces, how much it is stretched and where its
-- middle goes. Returns false when the map's model cannot be measured.
local function FitToMapModel(self, mapModel)

    if not GetModelExists(mapModel) or IsOwnModel(mapModel) then
        return false
    end

    local model = Shared.GetModel(Shared.GetModelIndex(mapModel))
    if not model then
        return false
    end

    local min, max = model:GetExtents()
    if not min or not max then
        return false
    end

    local scale = GetMapScale(self)
    local size = Vector((max.x - min.x) * scale.x, (max.y - min.y) * scale.y, (max.z - min.z) * scale.z)
    local centre = Vector((max.x + min.x) * 0.5 * scale.x, (max.y + min.y) * 0.5 * scale.y, (max.z + min.z) * 0.5 * scale.z)
    if size.x <= 0.01 or size.y <= 0.01 or size.z <= 0.01 then
        return false
    end

    -- Which side of the map's door is its height, which its width and which its thickness.
    --
    -- The height is the side that stands upright in the world, as the map turned the door: a
    -- map's door model may lie on its side or on its back and be stood up by the entity's angles,
    -- and a map may stretch a door into a block that plugs a whole passage (sg_tachihata: 19 m
    -- wide, 10 m deep and only 5 m high), so neither the model nor "the thinnest side" says. Of
    -- the other two sides the thinner one is the thickness.
    --
    -- A door that lies flat (a hatch in a floor: its upright side is thin, under 1.5 m and less
    -- than half of either other side), or one with no upright side at all, is taken as before:
    -- the thinnest side is the thickness and the height is y, or else z, as modelled.
    local worldAxes = self:GetCoords()
    local function Upright(axis)
        local world = (axis == 1 and worldAxes.xAxis) or (axis == 2 and worldAxes.yAxis) or worldAxes.zAxis
        local length = world:GetLength()
        return length > 0.0001 and world.y / length or 0
    end

    local thin, up, across

    local standing, most = nil, 0.7
    for axis = 1, 3 do
        if math.abs(Upright(axis)) > most then
            standing, most = axis, math.abs(Upright(axis))
        end
    end

    if standing then

        local a = (standing == 1) and 2 or 1
        local b = 6 - standing - a
        local height = Component(size, standing)
        local isHatch = height < 1.5 and height < 0.5 * math.min(Component(size, a), Component(size, b))

        if not isHatch then
            up = standing
            thin = (Component(size, a) <= Component(size, b)) and a or b
        end

    end

    if not up then

        thin = 1
        if size.y < Component(size, thin) then thin = 2 end
        if size.z < Component(size, thin) then thin = 3 end

        up = (thin == 2) and 3 or 2

    end

    across = 6 - thin - up

    -- Top to the top: a side that points down in the world is used the other way up.
    local upSign = (Upright(up) < -0.2) and -1 or 1

    local wide = Component(size, across) / kOwnDoorSize.x
    local tall = Component(size, up) / kOwnDoorSize.y
    local deep = math.sqrt(wide * tall)         -- the relief keeps its proportion to the face

    -- A map door stretched into a plug (deeper than doorPlugDepth metres) is no door leaf: a thin
    -- door in its middle would not shut every way round that the plug shuts, and this mod's door
    -- stretched to that depth is all relief. The map keeps its own block there.
    local plugDepth = tonumber(kSiegeConfig.doorPlugDepth) or 2.5
    if plugDepth > 0 and Component(size, thin) > plugDepth then

        if kSiegeConfig.doorFitLog then
            Shared.Message(string.format("Siege door: %s  size %.2f x %.2f x %.2f  is %.2f m deep: a plug, the map's model is kept",
                ToString(mapModel), size.x, size.y, size.z, Component(size, thin)))
        end

        return false, "plug"

    end

    -- Where this door's own x, y and z axes point in the map door's space, stretch included.
    -- The thickness points whichever way keeps the door from being mirrored, which would turn
    -- its faces inside out (both faces of the door are the same).
    self.fitX = Axis(across, wide)
    self.fitY = Axis(up, tall * upSign)

    local normal = self.fitX:CrossProduct(self.fitY)
    local deepSign = (Component(normal, thin) < 0) and -1 or 1
    self.fitZ = Axis(thin, deep * deepSign)

    if kSiegeConfig.doorFitLog then
        Shared.Message(string.format("Siege door: %s  size %.2f x %.2f x %.2f  thickness on %s, height on %s%s, stretched %.2f wide x %.2f tall",
            ToString(mapModel), size.x, size.y, size.z, ({ "x", "y", "z" })[thin], upSign < 0 and "-" or "", ({ "x", "y", "z" })[up], wide, tall))
    end

    self.fitOffset = centre - self.fitY * kOwnDoorCentre.y
    self.fitted = true

    -- What the map's own model would have given the pathing obstacle and the minimap.
    self.fitCentre = centre
    self.fitExtents = Vector(max.x * 0.5 * scale.x, max.y * 0.5 * scale.y, max.z * 0.5 * scale.z)
    -- Half the real size of the map's own model at the map's scale (for the pathing obstacle box).
    self.fitHalf = Vector(size.x * 0.5, size.y * 0.5, size.z * 0.5)

    return true

end

-- The original model is needed for fitting even if a replacement is drawn.
if Server then
    Event.Hook("MapLoadEntity",function(name,group,values)
        if name==FuncDoor.kMapName then
            local model=ResolveModel(values.model)
            if model then Shared.PrecacheModel(model) end
        end
    end)
end

PrecacheAsset(FuncDoor.kStockDoorModel)
for _, fileName in ipairs({ FuncDoor.kGlassDoorModel, FuncDoor.kWindowDoorModel }) do
    if GetFileExists and GetFileExists(fileName) then
        PrecacheAsset(fileName)
    end
end

local networkVars =
{
    scale = "vector",
    -- a door shown as one of this mod's models in place of the map's (see FitToMapModel)
    fitted = "boolean",
    fitX = "vector",
    fitY = "vector",
    fitZ = "vector",
    fitOffset = "vector",
    isOpened = "boolean",
    isMoving = "boolean",
    -- a slow door that has begun to open and still stands in the way (see GetBlocksMesh)
    slowShut = "boolean",
    mapblip = "vector"
}

AddMixinNetworkVars(BaseModelMixin, networkVars)
AddMixinNetworkVars(ClientModelMixin, networkVars)
AddMixinNetworkVars(ObstacleMixin, networkVars)

-- Open, or on its way to open.
function FuncDoor:GetIsOpened()
    return self.isOpened or self.isMoving
end

-- The slide, as a vector in world space.
local function GetSlide(self)

    local axes = self.waypoint.close.rotation:GetCoords()
    local direction = tonumber(self.direction) or 0
    local slide

    if direction == 1 then
        slide = -axes.yAxis
    elseif direction == 2 then
        slide = axes.xAxis
    elseif direction == 3 then
        slide = -axes.xAxis
    elseif direction == 4 then
        slide = -axes.zAxis
    elseif direction == 5 then
        slide = axes.zAxis
    else
        slide = axes.yAxis
    end

    return GetNormalizedVector(slide) * self.distance

end

-- Remembers the shut and open positions. The door has to stand at its shut position.
local function SetupWaypoints(self)

    self.distance = tonumber(self.distance) or FuncDoor.kDefaultDistance
    self.speed = tonumber(self.speed) or FuncDoor.kDefaultSpeed

    self.waypoint = { }

    self.waypoint.close =
    {
        position = Vector(self:GetOrigin()),
        rotation = Angles(self:GetAngles())
    }

    local slide = GetSlide(self)

    self.waypoint.open =
    {
        position = self.waypoint.close.position + slide,
        rotation = self.waypoint.close.rotation
    }

    self.waypoint.momentum = GetNormalizedVector(slide) * self.speed

    -- The pathing obstacle stays where the shut door stands.
    self:SetOrigin(self.waypoint.close.position)
    self:SetAngles(self.waypoint.close.rotation)

    self.waypoint.obstacle =
    {
        origin = Vector(self:GetDoorCentre()),
        radius = self:GetScaledModelExtents():GetLengthXZ()
    }

end

function FuncDoor:OnCreate()

    ScriptActor.OnCreate(self)

    self.mapblip = Vector(self:GetOrigin())

    InitMixin(self, BaseModelMixin)
    InitMixin(self, ClientModelMixin)
    InitMixin(self, ObstacleMixin)
    InitMixin(self, SignalEmitterMixin)

    self:SetLagCompensated(true)
    self:SetPhysicsType(PhysicsType.Kinematic)
    self:SetPhysicsGroup(PhysicsGroup.BigStructuresGroup)

    self.emitMessage = ""
    self.slowShut = false

    self.fitted = false
    self.fitX = Vector(1, 0, 0)
    self.fitY = Vector(0, 1, 0)
    self.fitZ = Vector(0, 0, 1)
    self.fitOffset = Vector(0, 0, 0)

end

function FuncDoor:OnInitialized()

    ScriptActor.OnInitialized(self)

    if Server then

        local configured = GetConfiguredModel(tonumber(self.type))

        -- The map's model under the name its file really has (see ResolveModel).
        self.model = ResolveModel(self.model) or self.model

        -- A door model the map's maker chose is kept as the map has it.
        if configured and kSiegeConfig.doorKeepMapModel ~= false and GetModelExists(self.model)
            and not IsOwnModel(self.model) and not IsDefaultMapModel(self.model) then

            if kSiegeConfig.doorFitLog then
                Shared.Message("Siege door: " .. ToString(self.model) .. " is the map's own choice of door and is kept")
            end
            configured = nil

        end

        if configured and configured ~= self.model then

            if not GetModelExists(self.model) or IsOwnModel(self.model) then
                -- Nothing to measure: the map's scale is used as it is.
                if not IsOwnModel(self.model) then
                    Shared.Message("Siege door: the map's model " .. ToString(self.model) .. " is not on this server; "
                        .. configured .. " is shown at the map's scale, which may not fit")
                end
                self.model = configured
            else
                -- Shown as one of this mod's doors, fitted to the space the map's door filled.
                -- If the map's model cannot be measured the door keeps it, so it still fits.
                local ok, fitted, why = pcall(FitToMapModel, self, self.model)
                if ok and fitted then
                    self.model = configured
                elseif ok and why == "plug" then
                    self.fitted = false
                else
                    self.fitted = false
                    Shared.Message("Siege door: could not fit " .. configured .. " in place of " .. ToString(self.model)
                        .. (ok and "" or (": " .. ToString(fitted))) .. "; the map's model is kept")
                end
            end

        elseif not GetModelExists(self.model) then
            self.model = GetFallbackModel()
        end

        if GetModelExists(self.model) then

            self:SetModel(self.model)

            self:SetLagCompensated(true)
            self:SetPhysicsType(PhysicsType.Kinematic)
            self:SetPhysicsGroup(PhysicsGroup.BigStructuresGroup)

            -- Has to be set up here, once the entity has its place in the world.
            if kSiegeConfig.doorMinimapBlip and not HasMixin(self, "MapBlip") then
                InitMixin(self, MapBlipMixin)
            end

        else
            Shared.Message("Siege door: no usable model for a door at " .. ToString(self:GetOrigin()))
        end

        SetupWaypoints(self)

        -- isOpened starts as nil, so this places the door at its shut position.
        self:SetIsOpened(false)
        self.closeWhenGameStarts = false

        self.mapblip = Vector(self:GetDoorCentre())

    elseif Client then
        self.outline = false
    end

end

-- Round reset: stand open through warm-up and shut when the round starts.
function FuncDoor:Reset()

    ScriptActor.Reset(self)

    if Server then
        self:SetIsOpened(true)
        self.closeWhenGameStarts = true
    end

end

function FuncDoor:OnAdjustModelCoords(modelCoords)

    local coords = modelCoords
    if not coords then
        return coords
    end

    if self.fitted then

        -- Turned, stretched and moved to fill the space of the map's own door model.
        local x, y, z = coords.xAxis, coords.yAxis, coords.zAxis
        local fitX, fitY, fitZ, offset = self.fitX, self.fitY, self.fitZ, self.fitOffset

        coords.origin = coords.origin + x * offset.x + y * offset.y + z * offset.z
        coords.xAxis = x * fitX.x + y * fitX.y + z * fitX.z
        coords.yAxis = x * fitY.x + y * fitY.y + z * fitY.z
        coords.zAxis = x * fitZ.x + y * fitZ.y + z * fitZ.z

    elseif self.scale and self.scale:GetLength() ~= 0 then

        coords.xAxis = coords.xAxis * self.scale.x
        coords.yAxis = coords.yAxis * self.scale.y
        coords.zAxis = coords.zAxis * self.scale.z

    end

    return coords

end

-- Half the size of the scaled model (of the map's own model, for a door shown as another).
function FuncDoor:GetScaledModelExtents()

    if self.fitted and self.fitExtents then
        return Vector(self.fitExtents)
    end

    local min, max = self:GetModelExtents()
    local extents = (max or min or Vector(1, 1, 1)) * 0.5

    if self.scale and self.scale:GetLength() ~= 0 then
        extents.x = extents.x * self.scale.x
        extents.y = extents.y * self.scale.y
        extents.z = extents.z * self.scale.z
    end

    return extents

end

-- The middle of the door in the world.
function FuncDoor:GetDoorCentre()

    if self.fitted and self.fitCentre then
        local coords = self:GetCoords()
        local centre = self.fitCentre
        return coords.origin + coords.xAxis * centre.x + coords.yAxis * centre.y + coords.zAxis * centre.z
    end

    -- A client that has only just been told about the door has no model yet, so no model origin.
    return self:GetModelOrigin() or self:GetOrigin()

end

-- Moves the collision to where the door is drawn.
function FuncDoor:SyncPhysicsModel()

    -- Build 347 applies OnAdjustModelCoords and the real pose in this path.
    if self:GetPhysicsModel() then
        self:MarkPhysicsDirty()
        self:OnUpdatePhysics()
    end

end

-- The door's pathing obstacle: a cylinder where the shut door stands. Used by sg_ObstacleMixin.lua.
function FuncDoor:GetObstaclePathingInfo()

    local origin, radius

    local obstacle = self.waypoint and self.waypoint.obstacle
    if obstacle then
        origin = obstacle.origin
        radius = obstacle.radius
        if self.slowShut and self.placedAt then
            origin = origin + (self.placedAt - self.waypoint.close.position)
        end
    else
        origin = self:GetDoorCentre()
        radius = self:GetScaledModelExtents():GetLengthXZ()
    end

    return origin + Vector(0, -3, 0), Clamp(radius, 1.5, 24.0), 5

end

-- The door's pathing obstacle as a box the size of the shut door (ObstacleMixin asks for this
-- first and only falls back to the cylinder above when it gets nil).
--
-- The cylinder's radius comes from GetScaledModelExtents, which is a quarter of the door's width
-- (at least 1.5 m): enough for this mod's own 4 m door, but a map's wide door (sg_siege2k4: 4.9,
-- 7.3 and 11.8 m) was left open at both ends on the pathing mesh, and Drifters and ARCs went
-- round the shut door. A cylinder as wide as such a door would close the passage for metres in
-- front of it and behind it, so the door gets a box, as the game's Bone Wall does.
--
-- Only for a door that stands upright: its own up axis is the world's, either way up. A door a
-- map placed upside down (rolled half a turn: sg_trimsiege's siege door, 6.9 m wide, which the
-- cylinder left open for 1.7 m at each end) stands as upright in its doorway as any other. A
-- door that is tilted, or lies flat like a hatch, keeps the cylinder.
--
-- Heights: from 3 m under the door's middle to 2 m over it, as the cylinder, and down to 1 m
-- under the door's bottom edge where that is lower. For a door up to 4 m tall that is the old
-- span; a taller door's middle is more than 3 m over the floor, and the box ended above the
-- floor it was to cut (sg_trimsiege's front door, 7.5 m tall: the box began 0.5 m over it).
local kObstacleBoxMinHalf = 0.5         -- a thin door still cuts the mesh
local kObstacleBoxPad = 0.25            -- reaches into the walls beside the door

-- Half size and middle of the door in its own axes, or nil when it cannot be measured.
local function GetLeaf(self)

    local half, middle

    if self.fitted then

        -- Shown as one of this mod's doors in place of the map's: the space the map's door filled.
        -- Only the server knows it; a client keeps the cylinder for such a door.
        if not self.fitHalf or not self.fitCentre then
            return nil
        end
        half = Vector(self.fitHalf)
        middle = Vector(self.fitCentre)

    else

        local min, max = self:GetModelExtents()
        if not min or not max then
            return nil
        end

        local scale = (self.scale and self.scale:GetLength() ~= 0) and self.scale or Vector(1, 1, 1)
        half = Vector((max.x - min.x) * 0.5 * scale.x, (max.y - min.y) * 0.5 * scale.y, (max.z - min.z) * 0.5 * scale.z)
        middle = Vector((max.x + min.x) * 0.5 * scale.x, (max.y + min.y) * 0.5 * scale.y, (max.z + min.z) * 0.5 * scale.z)

    end

    if half.x <= 0.01 or half.z <= 0.01 then
        return nil
    end

    return half, middle

end

function FuncDoor:GetObstacleBox()

    if self.obstacleBoxFailed or kSiegeConfig.doorObstacleBox == false then
        return nil
    end

    local shut = self.waypoint and self.waypoint.close
    local angles = shut and shut.rotation or self:GetAngles()
    local coords = angles:GetCoords()

    -- Upright: the door's own up axis points straight up or straight down.
    if math.abs(coords.yAxis.y) < 0.9999 then
        return nil
    end

    local half, middle = GetLeaf(self)
    if not half then
        return nil
    end

    local origin = self.slowShut and self.placedAt or shut and shut.position or self:GetOrigin()
    local centre = origin + coords.xAxis * middle.x + coords.yAxis * middle.y + coords.zAxis * middle.z

    -- The same heights as the cylinder (from 3 m under the door's middle, 5 m high), and down to
    -- 1 m under the door's bottom edge for a door taller than that reaches.
    local top = centre.y + 2
    local bottom = math.min(centre.y - 3, centre.y - half.y - 1)

    local boxCentre = Vector(centre.x, (top + bottom) * 0.5, centre.z)
    local boxHalf = Vector(math.max(half.x, kObstacleBoxMinHalf) + kObstacleBoxPad, (top - bottom) * 0.5, math.max(half.z, kObstacleBoxMinHalf) + kObstacleBoxPad)

    -- The way the door's own x axis lies on the ground: its yaw for a door the right way up, and
    -- the same line for one upside down (the box is the same both ways round).
    local yaw = math.atan2(-coords.xAxis.z, coords.xAxis.x)

    return boxCentre, boxHalf, yaw

end

-- Slow doors. Some maps open a door at 1 or 2 centimetres a second (sg_geothermal's Marine Res
-- doors, sg_atcs, sg_fort_siege_v2's front gates). It stands in the way for minutes after its time,
-- and bots and ARCs that took it for open walked up to it and stuck. Such a door stays on the
-- pathing mesh until there is room to walk through:
--   one that rises until kSlowHeadroom is free under it, one that sinks until kSlowStep is left of it;
--   one that slides aside takes its obstacle along, so the way opens where the leaf has left.
-- GetIsOpened is not touched: timers, sounds and TEH's bots still see the door open on time.
local kSlowHeadroom = 2.2
local kSlowStep = 0.4
local kSlowAside = 1.5              -- metres of sideways travel that count as room to walk through
local kSlowMove = 0.5               -- a sideways leaf's obstacle moves on in steps this long

-- What a door about to open has to do before it is out of the way, or nil for one that is quick about
-- it (doorSlowSeconds) and leaves the mesh at once. clear is the travel needed; a sideways leaf has none.
local function GetSlowSlide(self)

    local limit = tonumber(kSiegeConfig.doorSlowSeconds) or 0
    if limit <= 0 or not self.speed or self.speed <= 0 then
        return nil
    end

    local half = GetLeaf(self)
    if not half then
        return nil
    end

    local slide = self.waypoint.open.position - self.waypoint.close.position
    local length = slide:GetLength()
    if length <= FuncDoor.kOpenDelta then
        return nil
    end

    local needed, clear = math.min(kSlowAside, length), nil
    if math.abs(slide.y) > 0.7 * length then

        if slide.y > 0 then
            clear = kSlowHeadroom
        else
            local axes = self.waypoint.close.rotation:GetCoords()
            local height = 2 * (math.abs(axes.xAxis.y) * half.x + math.abs(axes.yAxis.y) * half.y + math.abs(axes.zAxis.y) * half.z)
            clear = math.max(0, height - kSlowStep)
        end
        clear = math.min(clear, length)
        needed = clear

    end

    if needed / self.speed <= limit then
        return nil
    end
    return { clear = clear }

end

-- Does the door stand in the way of bots, ARCs and orders right now?
function FuncDoor:GetBlocksMesh()

    if self.isOpened or self.noPathingObstacle then
        return false
    end

    if not self.isMoving then
        return true
    end

    if Server then

        local slow = not self.closing and self.slowSlide
        local blocks = false
        if slow then
            blocks = not slow.clear or (self:GetOrigin() - self.waypoint.close.position):GetLength() < slow.clear
        end
        if self.slowShut and not blocks then
            Shared.Message(string.format("Siege door: the slow door at %.1f %.1f %.1f can be walked through now",
                self.waypoint.close.position.x, self.waypoint.close.position.y, self.waypoint.close.position.z))
        end
        self.slowShut = blocks

    end

    return self.slowShut == true

end

-- On the pathing mesh while shut, off it while open or opening (a slow door later, see above).
--
-- A door with noPathingObstacle set (by a map's own code, on the server) never goes on the mesh:
-- a door that opens for whoever walks up to it (sg_siege2k4's touch door) is no wall, and as an
-- obstacle it left the bots without a way through, so they never walked up to it.
function FuncDoor:SyncToObstacleMesh()

    if not self:GetBlocksMesh() then
        if self.obstacleId ~= -1 then
            self:RemoveFromMesh()
        end
    elseif self.obstacleId ~= -1 then

        -- A slow leaf on its way to the side.
        if self.slowShut then
            local origin = self:GetOrigin()
            if not self.placedAt then
                self.placedAt = Vector(origin)
            elseif (origin - self.placedAt):GetLengthXZ() >= kSlowMove then
                self.placedAt = Vector(origin)
                self:AddToMesh()
            end
        end

    else

        self.placedAt = Vector(self:GetOrigin())
        self:AddToMesh()

        if GetIsPathingMeshInitialized and GetIsPathingMeshInitialized() then

            if self.obstacleId == -1 and not self.obstacleBoxFailed and self:GetObstacleBox() then

                -- The mesh did not take the box: the cylinder from now on.
                self.obstacleBoxFailed = true
                Shared.Message("Siege door: the pathing mesh did not take a box obstacle for " .. ToString(self.model or self:GetModelName())
                    .. "; it gets the cylinder")
                self:AddToMesh()

            elseif Server and not self.obstacleTold and self.obstacleId ~= -1 then

                self.obstacleTold = true
                local centre, half, yaw = self:GetObstacleBox()
                if centre then
                    Shared.Message(string.format("Siege door: %s blocks the pathing mesh with a box %.1f x %.1f m at %.1f %.1f %.1f (yaw %.0f)",
                        ToString(self.model), half.x * 2, half.z * 2, centre.x, centre.y, centre.z, math.deg(yaw)))
                else
                    local _, radius = self:GetObstaclePathingInfo()
                    Shared.Message(string.format("Siege door: %s blocks the pathing mesh with a cylinder of radius %.1f m", ToString(self.model), radius))
                end

            end

        end

    end

end

function FuncDoor:OnUpdate(deltaTime)

    ScriptActor.OnUpdate(self, deltaTime)

    if Server then
        self:OnUpdatePosition(deltaTime)
        self:SyncToObstacleMesh()
    elseif Client then
        self:OnUpdateOutline()
        -- The client has a pathing mesh of its own, and the door puts its obstacle on that one
        -- too (ObstacleMixin does so on both sides). It was only ever taken off on the server:
        -- to a commander's client an open door stayed shut, and no cyst chain could be laid
        -- through it (the chain's way is worked out on the client first).
        self:SyncToObstacleMesh()
    end

end

if Server then

    -- Puts the door at its open or shut position at once.
    function FuncDoor:SetIsOpened(state)

        local open = (state ~= false)

        if self.isOpened ~= open then

            self.isOpened = open
            self.isMoving = false
            self.closing = false
            self.slowShut = false
            self:SetUpdateRate(kDefaultUpdateRate)

            local waypoint = open and self.waypoint.open or self.waypoint.close
            self:SetAngles(waypoint.rotation)
            self:SetOrigin(waypoint.position)

            self:SyncPhysicsModel()
            self:SyncToObstacleMesh()

        end

    end

    -- Starts the slide if this door is of the given type and still shut (or sliding shut).
    --
    -- While it slides the door is updated every server tick. At the stock rate for an entity that
    -- asks for nothing else (kDefaultUpdateRate: four times a second on the server) it moved in
    -- jerks: over a metre at a time for a fast door.
    function FuncDoor:BeginOpenDoor(doorType)

        if self.type == doorType and not self.isOpened then

            -- Measured while still shut. One turned round on its way (a touch door) is off the mesh already.
            if not self.isMoving then
                -- Not measurable: it opens like a quick one.
                local measured, slide = pcall(GetSlowSlide, self)
                self.slowSlide = measured and slide or nil
                self.placedAt = Vector(self.waypoint.close.position)
            end
            self.isMoving = true
            self.closing = false
            self:SetUpdateRate(kRealTimeUpdateRate)

            if self.emitMessage and self.emitMessage ~= "" then
                self:SetSignalRange(1000)
                self:EmitSignal(0, self.emitMessage)
            end

        end

    end

    -- Starts the slide back to the shut position, at the door's own speed (a map's own door that
    -- shuts again, such as sg_siege2k4's touch door). The door counts as open (off the pathing
    -- mesh) until it is shut; BeginOpenDoor turns it round on the way. Nothing here looks for
    -- players in the doorway: the caller only shuts a door nobody stands at.
    function FuncDoor:BeginCloseDoor()

        if self.isOpened or (self.isMoving and not self.closing) then

            self.isOpened = false
            self.isMoving = true
            self.closing = true
            self.slowSlide = nil
            self:SetUpdateRate(kRealTimeUpdateRate)

        end

    end

    -- For doors, countdown and the end-of-round states count as a running game.
    local function GetRoundRunning()
        local rules = GetGamerules()
        return rules ~= nil and rules:GetGameState() > kGameState.PreGame
    end

    function FuncDoor:OnUpdatePosition(deltaTime)

        if not GetRoundRunning() then
            return
        end

        -- Shut once the round starts.
        if self.closeWhenGameStarts then
            self:SetIsOpened(false)
            self.closeWhenGameStarts = false
            return
        end

        if self.isOpened or not self.isMoving then
            return
        end

        local closing = self.closing == true
        local from = Vector(self:GetOrigin())
        local to = closing and self.waypoint.close.position or self.waypoint.open.position
        local left = (to - from):GetLength()

        if left <= FuncDoor.kOpenDelta then

            self.isOpened = not closing
            self.isMoving = false
            self.closing = false
            self.slowShut = false
            self:SetUpdateRate(kDefaultUpdateRate)

            if closing then
                -- Shut: exactly in place, and back on the pathing mesh.
                self:SetOrigin(to)
                self:SyncPhysicsModel()
                self:SyncToObstacleMesh()
            end

            return

        end

        local distance = self.speed * deltaTime
        if left > distance then
            self:SetOrigin(from + (to - from) * (distance / left))
        else
            self:SetOrigin(to)
        end

        self:SyncToObstacleMesh()
        self:SyncPhysicsModel()

    end

end

if Client then

    local function RemoveOutline(model)
        EquipmentOutline_RemoveModel(model)
        HiveVision_RemoveModel(model)
    end

    function FuncDoor:OnDestroy()
        -- Both outlines are masks on the render model itself. Model teardown
        -- releases them. Do not touch a model that may already be destroyed.
        self.outline=false
        if ScriptActor.OnDestroy then ScriptActor.OnDestroy(self) end
    end

    function FuncDoor:OnModelChanged()
        self.outline = false
    end

    -- Outlined while shut, and before the round starts.
    function FuncDoor:OnUpdateOutline()

        local model = self:GetRenderModel()
        if model == nil then
            self.outline=false
            return
        end

        local outline = false
        if kSiegeConfig.doorOutline then
            local info = GetGameInfoEntity()
            outline = not self:GetIsOpened() or (info ~= nil and info:GetState() <= kGameState.PreGame)
        end

        if outline ~= self.outline then

            self.outline = outline
            RemoveOutline(model)

            if outline then
                EquipmentOutline_AddModel(model, kEquipmentOutlineColor.Fuchsia)
                HiveVision_AddModel(model)
            end

        end

    end

end

function FuncDoor:GetCanBeUsed(player, useSuccessTable)
    useSuccessTable.useSuccess = false
end

function FuncDoor:OnGetMapBlipInfo()
    -- success, blip type, team, attacked, parasited
    return true, kMinimapBlipType.EtherealGate, -1, false, false
end

function FuncDoor:GetPositionForMinimap()
    return self.mapblip
end

Shared.LinkClassToMap("FuncDoor", FuncDoor.kMapName, networkVars, true)
