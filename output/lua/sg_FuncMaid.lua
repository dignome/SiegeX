-- Derived from ns2siege+ Custom Game Mode, ZycaR (c) 2016. MIT License,
-- Copyright (c) 2012 LoDC. The full notice and all credits are in CREDITS.txt.
--
-- siegex for build 347: the cleanup volume (ns2siege_funcmaid).
--
-- While the door for its timer is still shut, the volume removes cysts, contamination, gorge
-- tunnels and drifter eggs placed inside it, so nothing can be pushed through a shut door.
--
-- Level properties:
--   type            0 = front, 1 = first siege, 3 = second siege (requires SiegeDoor2Time)
--   scale           size of the volume
--   listenMessage   signal that kills everything alive inside the volume (default "maid_kill")
--   blockInfestation  false: the volume only cleans up. Otherwise infestation is kept out of it
--                   as well while it is active (see sg_InfestationBlock.lua), which is why the
--                   volume is known to the clients too.

Script.Load("lua/sg_Config.lua")
Script.Load("lua/Trigger.lua")
Script.Load("lua/Mixins/SignalListenerMixin.lua")

class 'FuncMaid' (Trigger)

FuncMaid.kMapName = "ns2siege_funcmaid"

-- What gets removed when it is placed inside an active volume.
FuncMaid.kCleanedClasses = { "Cyst", "Contamination", "TunnelEntrance", "DrifterEgg" }

local networkVars =
{
    type = "integer (0 to 3)",
    blockInfestation = "boolean",
}

local function Kill(self, entity)

    -- Power nodes are part of the map.
    if entity:isa("PowerPoint") then
        return
    end

    if Server and HasMixin(entity, "Live") and entity:GetIsAlive() and entity:GetCanDie() then
        local direction = GetNormalizedVector(entity:GetModelOrigin() - self:GetOrigin())
        entity:Kill(self, self, self:GetOrigin(), direction)
    end

end

-- Placement cleanup and infestation blocking follow the same door clock.
local function BeforeOpening(self)
    if not SiegeGetRoundStarted() then return false end
    if self.type == kSecondSiegeDoorType then
        local info = GetGameInfoEntity()
        return (info:GetSecondSiegeDoorLeft() or 0) > 0
    end
    local front, siege = SiegeGetTimes()
    return (self.type == kFrontDoorType and (front or 0) > 0)
        or (self.type == kSiegeDoorType and (siege or 0) > 0)
end

-- Something that reports to the volumes was placed somewhere on the map.
function FuncMaid:CheckPlacement(entity)
    if kSiegeConfig.maidCleanup and BeforeOpening(self) and self:GetIsPointInside(entity:GetOrigin()) then
        Kill(self,entity)
    end
end

local function OnPlacedSignal(self)

    if not kSiegeConfig.maidCleanup or not BeforeOpening(self) then
        return
    end

    for _, className in ipairs(FuncMaid.kCleanedClasses) do
        for _, entity in ientitylist(Shared.GetEntitiesWithClassname(className)) do
            if self:GetIsPointInside(entity:GetOrigin()) then
                Kill(self, entity)
            end
        end
    end

end

-- The map asked for everything alive inside the volume to be killed.
local function OnKillSignal(self)

    -- Match TriggerMixin:SetBox. The map origin is at the bottom of the box.
    local half = self.scale * 0.2395
    local center = Vector(self:GetOrigin())
    center.y = center.y + half.y
    local radius = half:GetLength() + 0.01

    for _, entity in ipairs(GetEntitiesWithMixinWithinRange("Live", center, radius)) do
        if not entity:isa("Weapon") and self:GetIsPointInside(entity:GetOrigin()) then
            Kill(self, entity)
        end
    end

end

function FuncMaid:OnCreate()

    Trigger.OnCreate(self)

    if Server then
        InitMixin(self, SignalListenerMixin)
    end

    -- The clients leave infestation out of the volume, so they have to know it.
    self:SetPropagate(Entity.Propagate_Always)
    self.listenMessage = self.listenMessage or "maid_kill"
    self.type = self.type or 0
    self.blockInfestation = true        -- a map that says false overrides this when its properties load

end

function FuncMaid:OnInitialized()

    Trigger.OnInitialized(self)
    SiegeXMaidRevision=(SiegeXMaidRevision or 0)+1

    self:SetUpdates(false)

    if Server then

        self:SetTriggerCollisionEnabled(true)
        -- Catch moves and missed notifications without rescanning every chain link.
        if kSiegeConfig.maidCleanup then
            self:AddTimedCallback(function(volume)
                OnPlacedSignal(volume)
                return true
            end,2+(self:GetId()%10)*.1)
        end

        self:RegisterSignalListener(function() OnPlacedSignal(self) end, kSignalFuncMaid)
        self:RegisterSignalListener(function() OnKillSignal(self) end, self.listenMessage)

    end

end

function FuncMaid:OnDestroy()
    SiegeXMaidRevision=(SiegeXMaidRevision or 0)+1
    if Trigger.OnDestroy then Trigger.OnDestroy(self) end
end

-- Does the volume keep infestation out right now? (Server and client.)
function FuncMaid:GetBlocksInfestation()
    return self.blockInfestation ~= false and BeforeOpening(self)
end

if Server then

    function FuncMaid:OnTriggerEntered(entity, triggerEnt)
    end

    function FuncMaid:OnTriggerExited(entity, triggerEnt)
    end

end

-- TEH gives a Prowler the kill for a marine it reeled in the last seconds before a DeathTrigger killed him: kill feed,
-- score, bounty and resources all ask this one function. A maid_kill volume counts as one there. Nowhere else.
local reelCredit = Server and rawget(_G, "GetProwlerReelKillCredit")
if reelCredit and not SiegeXMaidReelCredit then
    SiegeXMaidReelCredit = true
    local pit = { isa = function(_, name) return name == "DeathTrigger" end }
    function GetProwlerReelKillCredit(target, attacker, ...)
        if attacker and attacker.isa and attacker:isa("FuncMaid") then attacker = pit end
        return reelCredit(target, attacker, ...)
    end
end

Shared.LinkClassToMap("FuncMaid", FuncMaid.kMapName, networkVars)
