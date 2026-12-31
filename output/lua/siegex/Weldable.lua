Script.Load("lua/ScriptActor.lua")
Script.Load("lua/Mixins/BaseModelMixin.lua")
Script.Load("lua/Mixins/ClientModelMixin.lua")
Script.Load("lua/LiveMixin.lua")
Script.Load("lua/TeamMixin.lua")
Script.Load("lua/WeldableMixin.lua")
Script.Load("lua/EntityChangeMixin.lua")
Script.Load("lua/UnitStatusMixin.lua")
Script.Load("lua/SelectableMixin.lua")

class 'SXWeldable' (ScriptActor)

SXWeldable.kMapName = "ns2siege_weldable"
SXWeldable.kDefaultWeldTime = 180

SXWeldable.kMaxHealth = 1000

PrecacheAsset("models/siegex/map_assets/weld_panel.model")

local networkVars =
{
    weldFraction = "float (0 to 1 by 0.001)",
    weldedAt = "time",
    scale="vector", sxHalf="vector", sxCenter="vector",
}

AddMixinNetworkVars(BaseModelMixin, networkVars)
AddMixinNetworkVars(ClientModelMixin, networkVars)
AddMixinNetworkVars(LiveMixin, networkVars)
AddMixinNetworkVars(TeamMixin, networkVars)
AddMixinNetworkVars(SelectableMixin, networkVars)

SXWeldable.OnAdjustModelCoords=SXAdjustModelCoords
SXWeldable.OnUpdateAnimationInput=SXControlAnimationInput
SXWeldable.GetPhysicsModelAllowedOverride=SXControlNoPhysics

function SXWeldable:OnCreate()

    ScriptActor.OnCreate(self)
    SXInitControl(self)

    InitMixin(self, BaseModelMixin)
    InitMixin(self, ClientModelMixin)
    InitMixin(self, LiveMixin)
    InitMixin(self, TeamMixin)
    InitMixin(self, WeldableMixin)
    if Server then
        InitMixin(self,SignalEmitterMixin)
        self.emitChannel,self.emitMessage,self.signalRange=0,"",1000
        self.emitOnce,self.coolDownTime=true,33
    end
    InitMixin(self, EntityChangeMixin)
    InitMixin(self, UnitStatusMixin)
    InitMixin(self, SelectableMixin)

    -- The HUD only shows the name and bar of the crosshair target if it is "selectable" by the
    -- looking player's team (GUIUnitStatus FindUnitsToDisplayStatusFor). Without this the panel's
    -- status vanished as soon as you looked at it. Commanders keep the map's own hover label instead
    -- of selecting it (PanelHUD.lua).
    self.GetIsSelectable = SXSelectableForHud

    self.weldFraction = 0
    self.weldedAt = 0

end

local function createPanelBox(self)
    local h=self.sxHalf
    if h.x<=0 or h.y<=0 or h.z<=0 then return true end
    SXCreateCollisionBox(self,nil,h,self.sxCenter)
    return false
end

function SXWeldable:OnInitialized()

    ScriptActor.OnInitialized(self)

    if not SXInstallWelderHook() then
        Shared.Message("[siegex] welder hook: Welder class not loaded")
    end

    if Server then
        SXConfigureControl(self,"models/siegex/map_assets/weld_panel.model")

        -- Health shows the weld progress (1 = not welded, 1000 = done): the stock Welder only welds
        -- things below full health, and the unit-status bar and percentage show it to everyone.
        self:SetMaxHealth(SXWeldable.kMaxHealth)
        self:SetHealth(1)
        self:SetMaxArmor(0)
        self:SetArmor(0)

        self:SetTeamNumber(kTeam1Index)
    end
    if createPanelBox(self) then self:AddTimedCallback(createPanelBox,.05) end

end

local function GetWeldTime(self)
    local t = tonumber(self.weldTime) or SXWeldable.kDefaultWeldTime
    return t > 0 and t or SXWeldable.kDefaultWeldTime
end

-- Cannot be hurt: only welded.
function SXWeldable:GetCanTakeDamageOverride()
    return false
end

-- Only an assigned panel can emit. Its listener determines what happens.
-- Second value true: skip the stock checks (it is never "damaged").
function SXWeldable:GetCanBeWeldedOverride(doer)

    if self.weldFraction >= 1 then
        return false, true
    end

    if Server and GetGamerules then
        local rules = GetGamerules()
        if not rules or not rules:GetGameStarted() then
            return false, true
        end
        if not self.emitMessage or self.emitMessage=="" then return false, true end
    end
    return true, true

end

function SXWeldable:GetWeldPercentageOverride()
    return self.weldFraction
end

if Server then

    local function rearm(self)
        if self.weldFraction<1 or Shared.GetTime()+.001<self.weldedAt+math.max(.1,self.coolDownTime or 0) then return false end
        self.weldFraction,self.weldedAt=0,0
        SXRestoreControl(self,false)
        self:SetHealth(1)
        return false
    end

    function SXWeldable:OnWeldOverride(doer, elapsedTime)

        if not self:GetCanBeWeldedOverride(doer) then
            return
        end

        local before = math.floor(self.weldFraction * 10)
        self.weldFraction = math.min(1, self.weldFraction + (elapsedTime or 0) / GetWeldTime(self))
        if math.floor(self.weldFraction * 10) ~= before then
            Shared.Message(string.format("[siegex] panel welded %d%%", math.floor(self.weldFraction * 100)))
        end
        self:SetHealth(math.max(1, self.weldFraction * SXWeldable.kMaxHealth))

        if self.weldFraction >= 1 then
            self.weldedAt = Shared.GetTime()
            SXActivateControl(self,self.emitOnce==false and math.max(.1,self.coolDownTime or 0) or math.huge)
            self:EmitSignal(self.emitChannel,self.emitMessage)
            if self.emitOnce==false then
                self:AddTimedCallback(rearm,math.max(.1,self.coolDownTime or 0))
            end
        end
    end

    function SXWeldable:Reset()

        if ScriptActor.Reset then
            ScriptActor.Reset(self)
        end

        self.weldFraction = 0
        self.weldedAt = 0
        SXRestoreControl(self,true)
        self:SetHealth(1)

    end

end

-- What the unit-status display (crosshair, commander mouse-over) calls it; shown to both teams.
function SXWeldable:GetUnitNameOverride(forEntity)
    if self.weldFraction >= 1 then
        return "Weld Panel (welded)"
    end
    return string.format("Weld Panel - weld %d%%", math.floor(self.weldFraction * 100))
end

function SXWeldable:GetShowUnitStatusForOverride(forEntity)
    return true
end

-- Not "used" with E (ScriptActor's default made the HUD show the use key on it).
function SXWeldable:GetCanBeUsed(player, useSuccessTable)
    useSuccessTable.useSuccess = false
end

function SXWeldable:OnDestroy()
    SXDestroyCollisionBox(self)
    ScriptActor.OnDestroy(self)
end

-- The stock welder only welds what its ray (or melee capsule) reports as the hit entity. If that
-- fails for the panel, this finds a panel within welder range along the marine's view and welds it
-- directly (server), returning the point so the welder's sparks show (client and server).
local function FindPanelInView(player, range)
    local eye = player:GetEyePos()
    local dir = player:GetViewAngles():GetCoords().zAxis
    for _, panel in ipairs(GetEntities("SXWeldable")) do
        local centre = SXBoxCenter(panel,panel.sxCenter)
        local along = Math.DotProduct(centre - eye, dir)
        local half=panel.sxHalf
        if along > 0 and along < range + half:GetLength() then
            local closest = eye + dir * math.min(range,along)
            local offset=closest-centre
            local axes=panel:GetAngles():GetCoords()
            if math.abs(offset:DotProduct(axes.xAxis))<=half.x+.1
                and math.abs(offset:DotProduct(axes.yAxis))<=half.y+.1
                and math.abs(offset:DotProduct(axes.zAxis))<=half.z+.1 then
                local trace=Shared.TraceRay(eye,closest,CollisionRep.Damage,
                    PhysicsMask.AllButPCsAndRagdolls,EntityFilterOneAndIsa(player,"Weapon"))
                if trace.fraction==1 or trace.entity==panel then return panel, closest end
            end
        end
    end
end

function SXInstallWelderHook()
    if SXWeldable.welderHooked then
        return true
    end
    if not Welder or not Welder.PerformWeld then
        return false
    end
    SXWeldable.welderHooked = true
    local original = Welder.PerformWeld
    function Welder:PerformWeld(player)
        local timeSinceLastWeld = self.welding and Shared.GetTime() - self.timeLastWeld or 0
        local result = original(self, player)
        if result or not player then
            return result
        end
        local panel, point = FindPanelInView(player, self:GetRange())
        if panel and player:GetTeamNumber() == panel:GetTeamNumber() and panel:GetCanBeWelded(self) then
            if Server then
                panel:OnWeld(self, timeSinceLastWeld, player)
            end
            return point
        end
        return result
    end
    Shared.Message("[siegex] welder hook installed")
    return true
end
SXInstallWelderHook()

Shared.LinkClassToMap("SXWeldable", SXWeldable.kMapName, networkVars)
