Script.Load("lua/siegex/Lifetime.lua")
local life=SiegeXLifetime
Script.Load("lua/siegex/precombat/Arenas.lua")
SiegeXPractice = { sessions={}, models={} }
-- Room plan shared by every arena, in metres from its centre. Keep in step with
-- source/precombat/arenas.py. Marines hold -X, aliens +X.
local plan={safe=23.5, spawn=25, pad=29, shop=29, x=32, z=22}
SiegeXPractice.plan=plan
local P = SiegeXPractice
for _,name in ipairs({"blue","amber","return",
    "blue_orbit","blue_signal","amber_orbit","amber_signal","return_orbit","return_signal"}) do
    P.models[name]=PrecacheAsset("models/siegex/precombat/"..name..".model")
end
-- Each room names its own mesh, stock dressing, effects and ambience.
for _,room in ipairs(SiegeXRooms) do
    local name=string.lower(room.name)
    P.models[name]=PrecacheAsset("models/siegex/precombat/"..name..".model")
    for _,list in ipairs({room.props or {},room.fx or {},room.sounds or {}}) do
        for _,item in ipairs(list) do PrecacheAsset(item[1]) end
    end
end

class 'SXCombatPad' (Entity)
SXCombatPad.kMapName="ns2siege_combat_teleport"
function SXCombatPad:OnCreate()
    Entity.OnCreate(self)
    if Server then self:SetPropagate(Entity.Propagate_Never) end
end
Shared.LinkClassToMap("SXCombatPad",SXCombatPad.kMapName,{})

-- All gameplay coordinates remain local to the room. A quarter turn
-- puts the long combat axis along Z instead of X.
function P.yaw()
    return P.room.turned and math.pi*.5 or 0
end
local function turn(v)
    return P.room.turned and Vector(v.z,v.y,-v.x) or v
end
function P.world(v)
    return P.room:GetOrigin()+turn(v)
end
-- Coords for a piece of the room. Tilt lifts its local +X, then yaw turns it.
function P.coords(x,y,z,yaw,tilt)
    local cy,sy,ct,st=math.cos(yaw or 0),math.sin(yaw or 0),math.cos(tilt or 0),math.sin(tilt or 0)
    local coords=Coords.GetIdentity()
    coords.xAxis=turn(Vector(ct*cy,st,-ct*sy))
    coords.yAxis=turn(Vector(-st*cy,ct,st*sy))
    coords.zAxis=turn(Vector(sy,0,cy))
    coords.origin=P.world(Vector(x,y,z))
    return coords
end
local function localPoint(pos)
    local d=pos-P.room:GetOrigin()
    return P.room.turned and Vector(-d.z,d.y,d.x) or d
end

function P.offset(p)
    return localPoint(p:GetOrigin())
end
local function buildable(pos)
    local d=localPoint(pos)
    return math.abs(d.x)<plan.safe and math.abs(d.z)<plan.z and d.y>=-0.1 and d.y<12
end

class 'SXPracticeRoom' (Entity)
SXPracticeRoom.kMapName="sx_practice_room"
function SXPracticeRoom:OnCreate()
    Entity.OnCreate(self)
    if Server then
        self:SetPropagate(Entity.Propagate_Always)
        self:SetRelevancyDistance(Math.infinity)
    end
end
function SXPracticeRoom:OnInitialized()
    Entity.OnInitialized(self)
    if not SiegeXRooms[self.layout] then return end
    P.room=self
    self.bodies={}
    for _,b in ipairs(SiegeXRooms[self.layout].boxes) do
        local coords=Coords.GetTranslation(P.world(Vector(b[1],b[2],b[3])))
        local size=self.turned and Vector(b[6],b[5],b[4]) or Vector(b[4],b[5],b[6])
        if b[7] then
            coords=P.coords(b[1],b[2],b[3],b[7],b[8])
            size=Vector(b[4],b[5],b[6])
        end
        local body=Shared.CreatePhysicsBoxBody(true,size*.5,0,coords)
        table.insert(self.bodies,body)
        body:SetPhysicsType(CollisionObject.Kinematic)
        body:SetGroup(PhysicsGroup.BigStructuresGroup)
        -- Leave static arena boxes unowned so Gorge traces see level surfaces.
    end
    if Client and not life.try("practice portals",P.show,self) then
        self.sxVisualFailure=true
        life.try("release practice portals",P.hide,self)
    end
end
function SXPracticeRoom:OnDestroy()
    if P.room==self then P.room=nil end
    if Client then life.try("release practice visuals",P.hide,self) end
    local bodies=self.bodies
    self.bodies=nil
    for _,body in ipairs(bodies or {}) do
        life.try("release practice collision",Shared.DestroyCollisionObject,body)
    end
    Entity.OnDestroy(self)
end
Shared.LinkClassToMap("SXPracticeRoom",SXPracticeRoom.kMapName,{
    turned="boolean", layout="integer (0 to 63)", blue="vector", amber="vector",
    blueFull="boolean", amberFull="boolean", ends="time"
})

-- The Crag at the aliens' end: its model, animation and healing mist, and nothing else of a Crag. A real one would be
-- one of the team's: bots go and heal at it and count it, TEH's commander too. It has no health, so nothing can hurt or
-- burn it. Server.lua does the healing (nurse).
if Crag then
    Script.Load("lua/ScriptActor.lua")
    Script.Load("lua/Mixins/BaseModelMixin.lua")
    Script.Load("lua/Mixins/ClientModelMixin.lua")
    class 'SXPracticeCrag' (ScriptActor)
    SXPracticeCrag.kMapName="sx_practice_crag"
    local graph=PrecacheAsset("models/alien/crag/crag.animation_graph")
    local vars={healing="boolean"}
    AddMixinNetworkVars(BaseModelMixin,vars)
    AddMixinNetworkVars(ClientModelMixin,vars)
    function SXPracticeCrag:OnCreate()
        ScriptActor.OnCreate(self)
        InitMixin(self,BaseModelMixin)
        InitMixin(self,ClientModelMixin)
        self.healing=false
        self:SetPhysicsType(PhysicsType.Kinematic)
        self:SetPhysicsGroup(PhysicsGroup.MediumStructuresGroup)
    end
    function SXPracticeCrag:OnInitialized()
        ScriptActor.OnInitialized(self)
        self:SetModel(Crag.kModelName,graph)
    end
    function SXPracticeCrag:OnAdjustModelCoords(coords)
        local size=Crag.kModelScale or 1
        coords.xAxis,coords.yAxis,coords.zAxis=coords.xAxis*size,coords.yAxis*size,coords.zAxis*size
        return coords
    end
    function SXPracticeCrag:OnUpdateAnimationInput(model)
        model:SetAnimationInput("built",true)
        model:SetAnimationInput("active",true)
        model:SetAnimationInput("alive",true)
        model:SetAnimationInput("heal",self.healing)
    end
    function SXPracticeCrag:OnUpdatePoseParameters()
        self:SetPoseParam("grow",1)
    end
    function SXPracticeCrag:GetCanBeUsed(_,use)
        use.useSuccess=false
    end
    if Client then
        function SXPracticeCrag:OnUpdate(dt)
            ScriptActor.OnUpdate(self,dt)
            local now=Shared.GetTime()
            if self.healing and now>=(self.nextMist or 0) then
                self.nextMist=now+(Crag.kHealEffectInterval or 1)
                self:TriggerEffects("crag_heal")
            end
        end
    end
    Shared.LinkClassToMap("SXPracticeCrag",SXPracticeCrag.kMapName,vars)
end

function P.inside(p)
    if not P.room or not p or type(p)=="number" or not p.GetOrigin then return false end
    local d=P.offset(p)
    -- Canals and channels reach below the floor. Placement keeps this box clear.
    return math.abs(d.x)<plan.x and math.abs(d.z)<plan.z and d.y>=-3.3 and d.y<12.2
end
-- For commanders: a place in the arena, on its roof or right beside it.
function P.near(pos)
    if not P.room or not pos then return false end
    local d=localPoint(pos)
    return math.abs(d.x)<plan.x+2 and math.abs(d.z)<plan.z+2 and d.y>=-5.3 and d.y<14.2
end
-- No commander builds in here, whatever the ground and the settings of other mods say: the building he holds over it is
-- red too. Server.lua refuses him the rest.
local legal=GetIsBuildLegal
if legal then
    function GetIsBuildLegal(tech,pos,angle,snap,player,...)
        if P.room and P.near(pos) and (not player or player.isa and player:isa("Commander")) then
            return false,pos,nil,"COMMANDERERROR_INVALID_PLACEMENT"
        end
        return legal(tech,pos,angle,snap,player,...)
    end
end
function P.onPad(pos,center,r)
    local d=pos-center
    return math.abs(d.y)<1.6 and d.x*d.x+d.z*d.z<=r*r
end
function P.side(team) return team==1 and -1 or 1 end
function P.pad(team) return team==1 and P.room.blue or P.room.amber end
function P.full(team) return (team==1 and P.room.blueFull or team==2 and P.room.amberFull) and true or false end
function P.safe(p)
    return P.offset(p).x*P.side(p:GetTeamNumber())>=plan.safe
end
P.splitLabs=kPrototypeExoCombos and kPrototypeSpecialityForTrack and true or false
P.forms={}
for _,name in ipairs({"Skulk","Gorge","Lerk","Fade","Onos","Prowler","Vokex","Spider"}) do      -- (Spider: SiegeX++'s Scansor)
    if _G[name] and _G[name].kMapName and kTechId[name] then P.forms[kTechId[name]]=name end
end
P.chambers={}
-- AlienTeam is server-only. Use the three personal chambers on all VMs.
for i,group in ipairs({
    {kTechId.Vampirism,kTechId.Carapace,kTechId.Regeneration},
    {kTechId.Camouflage,kTechId.Aura,kTechId.Focus},
    {kTechId.Crush,kTechId.Celerity,kTechId.Adrenaline}
}) do
    for _,id in ipairs(group) do P.chambers[id]=i end
end

-- Keep the native two-click web, collision and surface checks on both peers.
P.toys={}
-- Who may put down what in here: a Gorge all of it, TEH's Prowler its webs.
function P.mayBuild(p,id)
    return p:isa("Gorge") or id==kTechId.Web and p:isa("Prowler")
end
for _,name in ipairs({"HydraStructureAbility","ClogAbility","WebsAbility","BabblerEggAbility","SporeMineAbility","WhipAbility"}) do
    local ability=_G[name]
    if ability then
        P.toys[ability:GetDropStructureId()]=ability
        local allowed=ability.IsAllowed
        function ability:IsAllowed(player,...)
            if P.inside(player) and P.mayBuild(player,ability:GetDropStructureId()) then return true end
            return allowed(self,player,...)
        end
    end
end
-- TEH wants a nest above ground that a commander could build on. That is read from the level's walking map, which the
-- arena, made while the round runs, does not have. The standard game only asks for room, which works there.
local nest=DropTeamStructureAbility and BabblerEggAbility and BabblerEggAbility.GetIsPositionValid
if nest then
    function BabblerEggAbility:GetIsPositionValid(pos,player,...)
        if P.inside(player) and player:isa("Gorge") and buildable(pos) then return true end
        return nest(self,pos,player,...)
    end
end
-- TEH's second build weapon (Whip, Egg, Cyst, Harvester) and the Prowler's webs are classes of their own with copies of
-- these functions.
for _,name in ipairs({"DropStructureAbility","DropTeamStructureAbility","ProwlerStructureAbility"}) do
    local cls=_G[name]
    local position=cls and cls.GetPositionForStructure
    if position then
        function cls:GetPositionForStructure(origin,dir,ability,first,...)
            local coords,valid,entity,normal=position(self,origin,dir,ability,first,...)
            if valid and P.inside(self:GetParent()) then
                valid=not P.safe(self:GetParent()) and buildable(coords.origin) and (ability:GetDropStructureId()~=kTechId.Web or not first or buildable(first))
            end
            return coords,valid,entity,normal
        end
    end
end
-- Of that weapon only the Whip can be used in the arena, so its menu shows nothing else there.
local teamList=Client and DropTeamStructureAbility and DropTeamStructureAbility.GetAvailableStructureTechIds
if teamList then
    function DropTeamStructureAbility:GetAvailableStructureTechIds(...)
        if P.inside(self:GetParent()) then return {kTechId.Whip} end
        return teamList(self,...)
    end
end

local scoreFields={count="integer (0 to 10)"}
for i=1,10 do
    scoreFields["name"..i]=string.format("string (%d)",kMaxNameLength*4)
    scoreFields["kills"..i]="integer (0 to 65535)"
    scoreFields["marine"..i]="boolean"
end
Shared.RegisterNetworkMessage("SXPracticeScores",scoreFields)
Shared.RegisterNetworkMessage("SXPracticeBurned",{})
Shared.RegisterNetworkMessage("SXPracticeWait",{ends="time"})
Shared.RegisterNetworkMessage("SXPracticeGone",{id="entityid",ends="time"})
Shared.RegisterNetworkMessage("SXPracticeIdle",{ends="time",out="boolean"})
Shared.RegisterNetworkMessage("SXPracticeShield",{id="entityid",ends="time"})

-- Override only personal queries, never the team's tech tree.
local function override(cls,key,value)
    local original=cls and cls[key]
    if not original then return end
    cls[key]=function(self,...)
        if P.inside(self) then return value,value end
        return original(self,...)
    end
end
for _,cls in ipairs({Marine,JetpackMarine,Exo}) do
    override(cls,"GetArmorLevel",3)
    override(cls,"GetWeaponLevel",3)
    override(cls,"GetCanDropWeapon",false)
    override(cls,"GetCanEject",false)
    override(cls,"EjectExo",false)
    override(cls,"PerformEject",false)
    if Server and cls.ProcessBuyAction then
        local normal=cls.ProcessBuyAction
        function cls:ProcessBuyAction(ids,...)
            if P.inside(self) then return P.buyMarine(self,ids) end
            return normal(self,ids,...)
        end
    end
    if Server and cls.ProcessExoModularBuyAction then
        local normal=cls.ProcessExoModularBuyAction
        function cls:ProcessExoModularBuyAction(message,...)
            if P.inside(self) then return P.buyExo(self,message) end
            return normal(self,message,...)
        end
    end
    override(cls,"AttemptToBuy",false)
end
for _,name in pairs(P.forms) do
    local cls=_G[name]
    local level=cls.GetUpgradeLevel
    function cls:GetUpgradeLevel(key)
        if P.inside(self) then
            local n=key=="bioMassLevel" and 12 or 3
            return n,n
        end
        return level(self,key)
    end
    override(cls,"GetBioMassLevel",12)
    for _,key in ipairs({"GetHasOneHive","GetHasTwoHives","GetHasThreeHives","GetHasFourHives"}) do
        override(cls,key,true)
    end
    if Server then
        local normal=cls.ProcessBuyAction
        function cls:ProcessBuyAction(ids,...)
            if P.inside(self) then return P.buyAlien(self,ids) end
            return normal(self,ids,...)
        end
    elseif Client then
        override(cls,"GetResources",100)
        local buy=cls.Buy
        function cls:Buy(...)
            if P.inside(self) and not P.safe(self) and not self.buyMenu then
                return self:PlayEvolveErrorSound()
            end
            return buy(self,...)
        end
    end
    override(cls,"AttemptToBuy",false)
end
-- Devour makes a new player of the marine. What keeps his place in the arena through that is in Devour.lua, for TEH's;
-- SiegeX++ says so for its own (P.devours). One that nobody looks after is off in here: the marine would die for real or
-- stay behind. The Onos has no slot for it then, so it is not in his bar and cannot be picked.
P.devours={Devour=true}
for _,name in ipairs({"Devour","SiegeDevour"}) do
    local cls=rawget(_G,name)
    for key,value in pairs(cls and {GetHUDSlot=kNoWeaponSlot or 0,OnPrimaryAttack=false,Attack=false,BotBite=false} or {}) do
        local original=cls[key]
        if original then
            cls[key]=function(self,...)
                if P.room and not P.devours[name] and P.inside(self:GetParent()) then return value end
                return original(self,...)
            end
        end
    end
end
local hasTech=GetHasTech
function GetHasTech(player,id,...)
    if P.room and (id==kTechId.Weapons1 or id==kTechId.Weapons2 or id==kTechId.Weapons3 or
         id==kTechId.Armor1 or id==kTechId.Armor2 or id==kTechId.Armor3) and
        P.inside(player) and player:isa("Player") and player:GetTeamNumber()==1 then return true end
    return hasTech(player,id,...)
end
-- TEH's grenade, cartridge and fire mode choices wait for the live team's research.
local modes=NS2BalancerWeaponModes
if modes and modes.GetRequirementMet and modes.GetWeaponsLevel then
    local met,level=modes.GetRequirementMet,modes.GetWeaponsLevel
    function modes.GetRequirementMet(list,player)
        if P.inside(player) then return true end
        return met(list,player)
    end
    function modes.GetWeaponsLevel(player)
        if P.inside(player) then return 3 end
        return level(player)
    end
end
local unlocked=GetIsTechUnlocked
function GetIsTechUnlocked(player,id)
    if P.inside(player) and player:isa("Alien") then return true end
    return unlocked(player,id)
end
if Server then Script.Load("lua/siegex/precombat/Server.lua") end
if Client then Script.Load("lua/siegex/precombat/Client.lua") end
