-- siegex for build 347: the breakable door (func_door).
--
-- The door of the older Siege mod (Kyle Abent's "SiegeMod", 2015, itself from JimWest's Extra
-- Entities Mod), for maps made for it (sg_trimsiege). It is the game's own sliding door
-- (models/misc/door/door.model) with health:
--
--   * it belongs to a team (the marines unless the map says otherwise) and stands locked;
--   * a player of that team opens it for a few seconds with the use key, and it opens for a
--     bot of that team that comes within 3 m (breakableDoorBotsPass); bots of the other team
--     find it locked;
--   * the other team breaks it open: at 0 health it opens and stays open; the other team's bots
--     do so too when it is locked, in their way, and has less than breakableDoorTargetBelow
--     health (sg_BotDoorTarget.lua);
--   * after breakableDoorWeldDelay seconds its own team can weld it, and with health again it
--     locks;
--   * it stands open in warm-up and, during a round, until the front doors open;
--   * each round it starts whole.
--
-- Level properties:
--   health                 health of the door (150 when missing; at most LiveMixin.kMaxHealth)
--   armorHealth            armor, given as the damage it takes before the health is touched (0 when
--                          missing). The game's own armor ends at 2045 points of 2 damage each;
--                          here each point takes as much as the number asks for. The armor
--                          is whole again each round; welding repairs health only.
--   scaleHealthOnTeamSize  true: health times the number of players of the other team, worked
--                          out when the round starts
--   scale                  model scale
--   teamNumber             1 marines (default), 2 aliens
--   opensAtSuddenDeath     true: when sudden death starts the door opens, if it is not broken or
--                          open already, and stays open until the round is reset (no use key,
--                          no damage, no welding shut, off the pathing mesh).
--   suddenDeathLead        with opensAtSuddenDeath: the door opens this many seconds before
--                          sudden death starts (0 when missing: as it starts)
--   openMessage            with opensAtSuddenDeath: a chat line (from "Siege") for the other team
--                          when the door opens that way, e.g. "The Garage Door has opened".
--                          Only if the door was locked at that moment.
--   brokenMessage          a chat line (from "Siege") for the door's own team when the other
--                          team breaks it open, e.g. "The Hive Room door has been broken open".
--                          Without one nothing is said.
--   weldable               false: the door cannot be welded, so once it is broken open it stays
--                          open until the round is reset, and damage to it is not repaired
--                          (true when missing)
--   startsOpen             true: each round the door stands open, also after the front doors
--                          have opened, until a player of its team shuts it with the use key.
--                          From then on it is the locked door described above. (Standing open
--                          it takes no damage and is no hole in the pathing mesh.)
--
-- The Lua class is SiegeBreakableDoor: "FuncDoor" is this mod's timed door (ns2siege_funcdoor).
--
-- Pathing: while it is locked the door is a hole in the pathing mesh (a box the size of the
-- door, belonging to no team), so Drifters, MACs, ARCs and the bots of both teams find no way
-- through it. Open or broken, it is off the mesh. (The older mod left its obstacle on the mesh
-- for good.) The obstacle is the door's own, not ObstacleMixin's: that one would tag the mesh
-- as a marine structure, and it goes on the mesh by itself whenever the model changes.

Script.Load("lua/sg_Config.lua")
Script.Load("lua/ScriptActor.lua")
Script.Load("lua/Door.lua")
Script.Load("lua/Mixins/ModelMixin.lua")
Script.Load("lua/LiveMixin.lua")
Script.Load("lua/TeamMixin.lua")
Script.Load("lua/WeldableMixin.lua")
Script.Load("lua/MapBlipMixin.lua")
Script.Load("lua/UnitStatusMixin.lua")
Script.Load("lua/PathingUtility.lua")

class 'SiegeBreakableDoor' (ScriptActor)

SiegeBreakableDoor.kMapName = "func_door"

SiegeBreakableDoor.kDefaultHealth = 150
SiegeBreakableDoor.kStateUpdateRate = 0.3
SiegeBreakableDoor.kBotOpenRange = 3

-- The hole in the pathing mesh: the door's box, at least this thick, reaching this far into the
-- walls beside it; pathing units within this range look for a new way when it comes or goes.
SiegeBreakableDoor.kObstacleMinHalf = 0.5
SiegeBreakableDoor.kObstaclePad = 0.25
SiegeBreakableDoor.kObstacleInformRange = 25

local kModelName = PrecacheAsset("models/misc/door/door.model")
local kAnimationGraph = PrecacheAsset("models/misc/door/door.animation_graph")
local kWeldedSound = PrecacheAsset("sound/NS2.fev/common/door_welded")

local networkVars =
{
    scale = "vector",
    -- Door.kState.Open or Door.kState.Welded (locked)
    state = "enum Door.kState",
    -- broken open: at 0 health until it has been welded
    broken = "boolean",
    -- startsOpen and not shut by its team yet this round
    standsOpen = "boolean",
    -- the map says weldable = false
    notWeldable = "boolean"
}

AddMixinNetworkVars(BaseModelMixin, networkVars)
AddMixinNetworkVars(ModelMixin, networkVars)
AddMixinNetworkVars(LiveMixin, networkVars)
AddMixinNetworkVars(TeamMixin, networkVars)

local function GetConfig(name, default)
    local value = kSiegeConfig and kSiegeConfig[name]
    if value == nil then
        return default
    end
    return value
end

function SiegeBreakableDoor:OnCreate()

    ScriptActor.OnCreate(self)

    InitMixin(self, BaseModelMixin)
    InitMixin(self, ModelMixin)
    InitMixin(self, LiveMixin)
    InitMixin(self, TeamMixin)

    self.state = Door.kState.Open
    self.broken = false
    self.standsOpen = false
    self.notWeldable = false
    self.scale = Vector(1, 1, 1)

    -- The door's leaves are animated, as the game's own door.
    self:SetUpdateRate(kRealTimeUpdateRate)

end

if Server then

    local function GetRoundStarted()
        local rules = GetGamerules()
        return rules ~= nil and rules:GetGameStarted() == true
    end

    local function GetHeldOpen()

        if not GetRoundStarted() then
            return true
        end

        if GetConfig("breakableDoorOpenBeforeFront", true) then
            local rules = GetGamerules()
            if rules.GetFrontDoorsOpen and not rules:GetFrontDoorsOpen() then
                return true
            end
        end

        return false

    end

    local function GetBotNear(self)

        if not GetConfig("breakableDoorBotsPass", true) then
            return false
        end

        for _, player in ipairs(GetEntitiesWithinRange("Player", self:GetOrigin(), SiegeBreakableDoor.kBotOpenRange)) do

            -- Only a bot of the door's own team: it opens for the bot as it would for a player
            -- of that team who uses it. To any other bot it is a locked door.
            if player:GetIsAlive() and player:GetTeamNumber() == self:GetTeamNumber() then
                local client = player.GetClient and player:GetClient()
                if client and client:GetIsVirtual() then
                    return true
                end
            end

        end

        return false

    end

    -- Full health for a new round (times the other team's size, for a door that asks for it).
    local function RestoreHealth(self)

        local health = self.doorHealth or SiegeBreakableDoor.kDefaultHealth

        if self.scaleHealthOnTeamSize == true then

            local rules = GetGamerules()
            local team = rules and rules:GetTeam(GetEnemyTeamNumber(self:GetTeamNumber()))
            local players = team and team.GetNumPlayers and team:GetNumPlayers() or 1
            health = health * math.max(1, players)

        end

        health = Clamp(math.floor(health), 1, LiveMixin.kMaxHealth)

        self:SetMaxHealth(health)
        self:SetHealth(health)

        -- The armor: all the points the game allows, each worth its share of armorHealth.
        local armor = self.armorPointWorth and LiveMixin.kMaxArmor or 0
        self:SetMaxArmor(armor)
        self:SetArmor(armor, true)

        self.broken = false
        self.timeOfDestruction = nil
        self.openUntil = nil

    end

    local function UpdateState(self)

        local started = GetRoundStarted()

        if started and not self.roundSeen then
            RestoreHealth(self)
            self.standsOpen = self.startsOpen == true
            self.suddenOpen = false
        end

        -- Sudden death: a door the map marks for it opens for the rest of the round.
        if started and not self.suddenOpen and self.opensAtSuddenDeath == true and SiegeGetTimes then

            local _, _, left = SiegeGetTimes()
            local lead = math.max(0, tonumber(self.suddenDeathLead) or 0)

            if left ~= nil and left <= lead then

                -- The other team is told, if the door was shut until now.
                local message = self.openMessage
                if self.state ~= Door.kState.Open and type(message) == "string" and message ~= "" then

                    local teamNumber = GetEnemyTeamNumber(self:GetTeamNumber())
                    for _, player in ientitylist(Shared.GetEntitiesWithClassname("Player")) do
                        if player:GetTeamNumber() == teamNumber then
                            Server.SendNetworkMessage(player, "Chat", BuildChatMessage(false, "Siege", -1, kTeamReadyRoom, kNeutralTeamType, message), true)
                        end
                    end

                    Shared.Message(string.format("Siege breakable door: team %d is told \"%s\"", teamNumber, message))

                end

                self.suddenOpen = true
                self.openUntil = nil
                Shared.Message(string.format("Siege breakable door: %s, open for the rest of the round at %s",
                    left > 0 and string.format("%d seconds before sudden death", math.floor(left + 0.5)) or "sudden death", ToString(self:GetOrigin())))
            end

        end

        self.roundSeen = started

        local open

        if GetHeldOpen() or self.standsOpen or self.suddenOpen then
            open = true
        elseif self:GetHealth() <= 0 then

            open = true

            if not self.broken then
                self.broken = true
                self.timeOfDestruction = Shared.GetTime()

                -- Its own team is told, if the map gives the door a line for it.
                local message = self.brokenMessage
                if type(message) == "string" and message ~= "" then

                    local teamNumber = self:GetTeamNumber()
                    for _, player in ientitylist(Shared.GetEntitiesWithClassname("Player")) do
                        if player:GetTeamNumber() == teamNumber then
                            Server.SendNetworkMessage(player, "Chat", BuildChatMessage(false, "Siege", -1, kTeamReadyRoom, kNeutralTeamType, message), true)
                        end
                    end

                end

                Shared.Message(string.format("Siege breakable door: broken open at %s", ToString(self:GetOrigin())))
            end

        else

            if self.broken then
                self.broken = false
                self.weldedSound = true         -- the next time it shuts, it sounds welded
                Shared.Message(string.format("Siege breakable door: welded shut at %s", ToString(self:GetOrigin())))
            end

            open = (self.openUntil ~= nil and self.openUntil > Shared.GetTime()) or GetBotNear(self)

        end

        self:SetState(open and Door.kState.Open or Door.kState.Welded)
        self:SyncDoorObstacle()

        return true

    end

    function SiegeBreakableDoor:OnInitialized()

        ScriptActor.OnInitialized(self)

        self:SetModel(kModelName, kAnimationGraph)

        self:SetPhysicsType(PhysicsType.Kinematic)
        self:SetPhysicsGroup(PhysicsGroup.BigStructuresGroup)

        if not self.scale or self.scale:GetLength() == 0 then
            self.scale = Vector(1, 1, 1)
        end

        -- A map may name the team; anything else is the marines' door.
        local team = tonumber(self.teamNumber)
        if team ~= kTeam1Index and team ~= kTeam2Index then
            team = kTeam1Index
        end
        self:SetTeamNumber(team)

        -- The level's health arrives in the same field the game keeps the health in.
        self.doorHealth = Clamp(tonumber(self.health) or SiegeBreakableDoor.kDefaultHealth, 1, LiveMixin.kMaxHealth)
        local armorHealth = tonumber(self.armorHealth) or 0
        self.armorPointWorth = armorHealth > 0 and armorHealth / LiveMixin.kMaxArmor or nil
        self.notWeldable = self.weldable == false
        RestoreHealth(self)
        self.standsOpen = self.startsOpen == true

        InitMixin(self, WeldableMixin)

        if not HasMixin(self, "MapBlip") then
            InitMixin(self, MapBlipMixin)
        end

        self:AddTimedCallback(UpdateState, SiegeBreakableDoor.kStateUpdateRate)

        Shared.Message(string.format("Siege breakable door: %d health, armor for %d damage, team %d, at %s", self:GetMaxHealth(), math.max(0, armorHealth), team, ToString(self:GetOrigin())))

    end

    function SiegeBreakableDoor:Reset()

        ScriptActor.Reset(self)

        RestoreHealth(self)
        self.standsOpen = self.startsOpen == true
        self.suddenOpen = false
        self.roundSeen = false
        self:SetState(Door.kState.Open)
        self:SyncDoorObstacle()

    end

    function SiegeBreakableDoor:GetCanSkipPhysics()
        return self:GetAnimationSettled()
    end

    -- A player of the door's team opens it for a few seconds.
    function SiegeBreakableDoor:OnUse(player, elapsedTime, useSuccessTable)

        if self:GetHealth() > 0 and not GetHeldOpen() and not self.suddenOpen then

            if self.standsOpen then

                -- A door that started open: its team shuts it, and it is the locked door from now on.
                self.standsOpen = false
                self.openUntil = nil
                self:SetState(Door.kState.Welded)
                self:SyncDoorObstacle()
                Shared.Message(string.format("Siege breakable door: shut by %s at %s", player and player.GetName and player:GetName() or "?", ToString(self:GetOrigin())))

            else
                self.openUntil = Shared.GetTime() + (tonumber(GetConfig("breakableDoorUseOpenTime", 3)) or 3)
                self:SetState(Door.kState.Open)
            end

        end

    end

else

    function SiegeBreakableDoor:OnInitialized()

        ScriptActor.OnInitialized(self)

        InitMixin(self, WeldableMixin)

        if Client then
            InitMixin(self, UnitStatusMixin)
        end

    end

end

function SiegeBreakableDoor:GetState()
    return self.state
end

-- The box of the shut door on the pathing mesh: centre, half size and yaw; nil for a door that
-- does not stand upright or whose model is not known yet.
function SiegeBreakableDoor:GetDoorObstacleBox()

    local angles = self:GetAngles()
    if math.abs(angles.pitch) > 0.01 or math.abs(angles.roll) > 0.01 then
        return nil
    end

    local min, max = self:GetModelExtents()
    if not min or not max then
        return nil
    end

    local scale = (self.scale and self.scale:GetLength() ~= 0) and self.scale or Vector(1, 1, 1)
    local half = Vector((max.x - min.x) * 0.5 * scale.x, (max.y - min.y) * 0.5 * scale.y, (max.z - min.z) * 0.5 * scale.z)
    local middle = Vector((max.x + min.x) * 0.5 * scale.x, (max.y + min.y) * 0.5 * scale.y, (max.z + min.z) * 0.5 * scale.z)
    if half.x <= 0.01 or half.z <= 0.01 then
        return nil
    end

    local coords = angles:GetCoords()
    local centre = self:GetOrigin() + coords.xAxis * middle.x + coords.yAxis * middle.y + coords.zAxis * middle.z

    -- As this mod's timed door: from 3 m under the door's middle, 5 m high.
    local boxCentre = Vector(centre.x, centre.y - 0.5, centre.z)
    local boxHalf = Vector(
        math.max(half.x, SiegeBreakableDoor.kObstacleMinHalf) + SiegeBreakableDoor.kObstaclePad,
        2.5,
        math.max(half.z, SiegeBreakableDoor.kObstacleMinHalf) + SiegeBreakableDoor.kObstaclePad)

    return boxCentre, boxHalf, angles.yaw

end

local function InformPathing(self)

    for _, entity in ipairs(GetEntitiesWithMixinWithinRange("Pathing", self:GetOrigin(), SiegeBreakableDoor.kObstacleInformRange)) do
        if entity.OnObstacleChanged then
            entity:OnObstacleChanged()
        end
    end

end

function SiegeBreakableDoor:RemoveDoorObstacle()

    if self.doorObstacleId ~= nil and self.doorObstacleId ~= -1 then
        Pathing.RemoveObstacle(self.doorObstacleId)
        InformPathing(self)
    end
    self.doorObstacleId = nil

end

-- On the pathing mesh while locked, off it while open. Runs on the server and on the client
-- (each has a pathing mesh of its own; a commander's client works out cyst chains on its own).
function SiegeBreakableDoor:SyncDoorObstacle()

    local wanted = self.state ~= Door.kState.Open and kSiegeConfig.breakableDoorObstacle ~= false

    if not wanted then
        self:RemoveDoorObstacle()
        return
    end

    if not Pathing or not GetIsPathingMeshInitialized or not GetIsPathingMeshInitialized() then
        return
    end

    -- Area 0: a hole for everyone. A door the other team's bots are to break (GetIsBotTarget)
    -- lies there as a structure of its team instead: a hole for its own team's bots, and for
    -- the other team's a way through where there is no way round, so they come up to it and
    -- attack it (sg_BotDoorTarget.lua).
    local area = 0
    if self:GetIsBotTarget() then
        area = self:GetTeamNumber() == kTeam2Index and Pathing.PolyArea_StructureTeam2 or Pathing.PolyArea_StructureTeam1
        area = area or 0
    end

    if self.doorObstacleId ~= nil then
        if self.doorObstacleArea == area then
            return
        end
        self:RemoveDoorObstacle()       -- its health changed sides of the limit
    end

    local id = -1
    local centre, half, yaw = self:GetDoorObstacleBox()

    if centre and Pathing.AddBoxObstacleWithArea then
        id = Pathing.AddBoxObstacleWithArea(centre, half, yaw, area)
    end

    if (id == nil or id == -1) and Pathing.AddObstacleWithArea then
        -- No box (a tilted door, no model yet, or the mesh refused it): a cylinder at the door.
        local radius = half and math.max(half.x, half.z) or 1.5
        id = Pathing.AddObstacleWithArea(self:GetOrigin() + Vector(0, -1.5, 0), Clamp(radius, 1.0, 6.0), 5, area)
    end

    if id ~= nil and id ~= -1 then

        self.doorObstacleId = id
        self.doorObstacleArea = area
        InformPathing(self)

        if Server and not self.doorObstacleTold then
            self.doorObstacleTold = true
            if centre then
                Shared.Message(string.format("Siege breakable door: blocks the pathing mesh while locked with a box %.1f x %.1f m at %.1f %.1f %.1f (yaw %.0f)",
                    half.x * 2, half.z * 2, centre.x, centre.y, centre.z, math.deg(yaw)))
            else
                Shared.Message(string.format("Siege breakable door: blocks the pathing mesh while locked with a cylinder at %s", ToString(self:GetOrigin())))
            end
        end

    end

end

function SiegeBreakableDoor:OnUpdate(deltaTime)

    ScriptActor.OnUpdate(self, deltaTime)

    -- The server's is kept by its state callback.
    if Client then
        self:SyncDoorObstacle()
    end

end

function SiegeBreakableDoor:OnDestroy()

    if ScriptActor.OnDestroy then
        ScriptActor.OnDestroy(self)
    end

    self:RemoveDoorObstacle()

end

function SiegeBreakableDoor:SetState(state)

    if self.state ~= state then

        self.state = state

        if Server and self.PlaySound then
            local sound = Door.kStateSound[state]
            if state ~= Door.kState.Open and self.weldedSound then
                self.weldedSound = nil
                sound = kWeldedSound
            end
            if sound and sound ~= "" then
                self:PlaySound(sound)
            end
        end

    end

end

-- What a hit on it sounds and looks like (see sg_BreakableDoorEffects.lua).
function SiegeBreakableDoor:GetSurfaceOverride()
    return "door"
end

function SiegeBreakableDoor:GetIsLocked()
    return self.state ~= Door.kState.Open
end

-- A door with less than breakableDoorTargetBelow health is one the other team's bots break when
-- it is locked and in their way (0 switches that off).
function SiegeBreakableDoor:GetIsBotTarget()
    local limit = tonumber(kSiegeConfig.breakableDoorTargetBelow) or 4500
    return limit > 0 and self:GetMaxHealth() < limit
end

function SiegeBreakableDoor:OnUpdateAnimationInput(modelMixin)

    local open = self.state == Door.kState.Open

    modelMixin:SetAnimationInput("open", open)
    modelMixin:SetAnimationInput("lock", not open)

end

function SiegeBreakableDoor:OnAdjustModelCoords(modelCoords)

    local coords = modelCoords
    local scale = self.scale

    if coords and scale and scale:GetLength() ~= 0 then
        coords.xAxis = coords.xAxis * scale.x
        coords.yAxis = coords.yAxis * scale.y
        coords.zAxis = coords.zAxis * scale.z
    end

    return coords

end

-- It never dies: at 0 health it is broken open, and can be welded back.
function SiegeBreakableDoor:GetCanDieOverride()
    return false
end

function SiegeBreakableDoor:GetCanTakeDamageOverride()
    return self.state ~= Door.kState.Open and self:GetHealth() > 0
end

function SiegeBreakableDoor:GetReceivesStructuralDamage()
    return true
end

-- With armorHealth: the armor takes all of a hit until it is gone, each point its share.
function SiegeBreakableDoor:GetArmorUseFractionOverride(damageType, armorFractionUsed)
    return self.armorPointWorth and 1 or armorFractionUsed
end

function SiegeBreakableDoor:GetHealthPerArmorOverride(damageType, healthPerArmor)
    return self.armorPointWorth or healthPerArmor
end

function SiegeBreakableDoor:GetSendDeathMessageOverride()
    return false
end

function SiegeBreakableDoor:GetCanBeUsed(player, useSuccessTable)

    local mine = HasMixin(player, "Team") and player:GetTeamNumber() == self:GetTeamNumber()

    -- An open door has nothing to use, except one that started open and can be shut.
    if not mine or self:GetHealth() <= 0 or (self.state == Door.kState.Open and not self.standsOpen) then
        useSuccessTable.useSuccess = false
    end

end

-- Not while it has only just been broken open.
function SiegeBreakableDoor:GetCanBeWeldedOverride(doer)

    -- A door the map marks as not weldable: never.
    if self.notWeldable then
        return false, true
    end

    if Server and self.timeOfDestruction then
        local delay = tonumber(GetConfig("breakableDoorWeldDelay", 10)) or 10
        if Shared.GetTime() < self.timeOfDestruction + delay then
            return false, true
        end
    end

    return true, false

end

function SiegeBreakableDoor:GetWeldPercentageOverride()
    -- Nothing to weld on a door that cannot be welded (a MAC would keep trying).
    if self.notWeldable then
        return 1
    end
    local max = self:GetMaxHealth()
    return max > 0 and self:GetHealth() / max or 1
end

function SiegeBreakableDoor:GetUnitNameOverride(viewer)

    if self.broken then
        return "Broken Door"
    elseif self.state == Door.kState.Open then
        return "Open Door"
    end

    return "Locked Door"

end

function SiegeBreakableDoor:GetHealthbarOffset()
    return 0.45
end

function SiegeBreakableDoor:OnGetMapBlipInfo()
    -- success, blip type, team, attacked, parasited
    return true, kMinimapBlipType.Door, -1, false, false
end

Shared.LinkClassToMap("SiegeBreakableDoor", SiegeBreakableDoor.kMapName, networkVars, true)
