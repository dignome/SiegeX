"""Drone Carrier: factory files (not loaded by SiegeX), tech data, what a pilot's client may send, doors, drones on their pads, !sxspawn drone."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output"
read = lambda p: (root / "lua" / p).read_text(encoding="utf-8")
def vm(body):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.globals().settings = read("siegex/carrier/Settings.lua")
    lua.execute("""function noop() end now=100 Server={} ents={} nextId=0 V={} V.__index=V
    function Vector(x,y,z) if type(x)=="table" then x,y,z=x.x,x.y,x.z end return setmetatable({x=x,y=y,z=z},V) end
    V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
    V.__mul=function(a,k) if type(a)=="number" then a,k=k,a end return Vector(a.x*k,a.y*k,a.z*k) end V.__div=function(a,k) return a*(1/k) end
    function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:DotProduct(b) return self.x*b.x+self.y*b.y+self.z*b.z end
    function V:Normalize() local l=self:GetLength() self.x,self.y,self.z=self.x/l,self.y/l,self.z/l end
    function Clamp(x,a,b) return math.max(a,math.min(b,x)) end
    Script={Load=function(f) if f:find("Settings") then assert(loadstring(settings))() end end}
    function class(n) return function(base) _G[n]=setmetatable({},{__index=base}) end end
    kTechId={DroneCarrierTech=1,DroneCarrier=2,SiegeDrone=3,None=0,Move=8,Stop=9,RoboticsFactory=4} kDamageType={Normal=1}
    messages={} Shared={GetTime=function() return now end,GetEntity=function(i) return ents[i] end,LinkClassToMap=noop,Message=function(m) messages[#messages+1]=m end}""")
    lua.execute(body); return lua
# --- the files for the Robotics Factory: SiegeX does not load them, MANUAL.txt section 10 describes them
for f in (root / "lua").rglob("*"):
    if f.is_file():
        t = f.read_text(encoding="utf-8", errors="replace")
        assert not any("siegex/carrier/" + n in t for n in ("Factory.lua", "FactoryTree.lua", "Bot.lua")) and "SiegeXCarrierInFactory" not in t, f
lua = vm("""TechTree={SetComplete=function(t) t.done=true end} tree=setmetatable({nodes={},GetTechNode=function(t,i) return t.nodes[i] end,
 AddResearchNode=function(t,i) t.nodes[i]=1 end,AddManufactureNode=function(t,i) t.nodes[i]=1 end},{__index=TechTree})
MarineTeam={InitTechTree=function(self) tree:SetComplete() return 5 end}
RoboticsFactory={GetTechButtons=function() return {11,12,0,0,13,0,0,0} end,GetTechAllowed=function() return true,true end,OverrideCreateManufactureEntity=noop}
function GetEntitiesForTeam() return list end list={}""")
lua.execute(read("siegex/carrier/FactoryTree.lua")); lua.execute(read("siegex/carrier/Factory.lua"))
lua.execute("""assert(MarineTeam:InitTechTree()==5 and tree.done and tree.nodes[1] and tree.nodes[2]) local b=RoboticsFactory:GetTechButtons() assert(b[6]==1 and b[7]==2 and b[5]==13)
RoboticsFactory.GetTeamNumber=function() return 1 end assert(RoboticsFactory:GetTechAllowed(2)) list={1,2} assert(not RoboticsFactory:GetTechAllowed(2))""")
lua = vm("BuildTechData=function() return {{old=1}} end setmetatable(_G,{__index=function(_,k) if type(k)=='string' and k:find('^kTechData') then return k end end})")
lua.execute(read("siegex/carrier/TechData.lua"))
lua.execute("""local r=BuildTechData() assert(#r==4 and r[3].kTechDataMapName=="siege_dronecarrier" and r[3].kTechDataSupply==20 and r[4].kTechDataMaxHealth==60 and r[2].kTechDataCostKey==25)""")
# --- the ship and its drones, with the game's parts left empty
mix = "PrecacheAsset=function(n) return n end enum=function(l) local o={} for i,v in ipairs(l) do o[v]=i end return o end AddMixinNetworkVars=noop InitMixin=noop HasMixin=function() return true end GetFileExists=function() return false end kRealTimeUpdateRate=0 PhysicsType={} PhysicsGroup={} kMinimapBlipType={DroneCarrier=7,MAC=5}"
PARTS = """
setmetatable(_G,{__index=function(_,k) if type(k)=='string' and k:find('Mixin$') then return {} end end}) Entity={invalidId=-1,OnDestroy=noop} CollisionRep={} PhysicsMask={} SoundEffect={kMapName="s"}
ScriptActor={OnCreate=noop,OnInitialized=noop,OnUpdate=noop,OnDestroy=noop,SetUpdates=noop,SetLagCompensated=noop,SetPhysicsType=noop,SetPhysicsGroup=noop,SetModel=noop,TriggerEffects=noop,
 GetIsAlive=function(s) return not s.dead end,GetId=function(s) return s.id end,GetTeamNumber=function() return 1 end,GetOrigin=function(s) return s.at end,SetOrigin=function(s,v) assert(v.x==v.x and v.y==v.y) s.at=v end,
 SetCoords=function(s,c) s.at=c.origin end,SetAngles=noop,isa=function(s,n) return s.cls==n end,GetCoords=function(s) return {origin=s.at,xAxis=Vector(1,0,0),yAxis=Vector(0,1,0),zAxis=Vector(0,0,1)} end}
Coords={GetIdentity=function() return {} end} Angles=function(p,y) return {pitch=p,yaw=y,GetCoords=function() return {xAxis=Vector(1,0,0),yAxis=Vector(0,1,0),zAxis=Vector(0,0,1)} end} end GetYawFromVector=function() return 0 end GetPitchFromVector=GetYawFromVector
function make(cls,at) nextId=nextId+1 local e=setmetatable({id=nextId,at=at,cls=cls},{__index=_G[cls]}) ents[nextId]=e e:OnCreate() e:OnInitialized() return e end
function CreateEntity(map,at) return make(map=="siege_drone" and "SiegeDrone" or "DroneCarrier",at) end
function DestroyEntity(e) if e.gone then return end e.gone=true if e.OnDestroy then e:OnDestroy() end ents[e.id or 0]=nil end
Server.CreateEntity=function() return {SetAsset=noop,SetParent=noop,Stop=function() stopped=true end,Start=noop,GetIsPlaying=function() return false end} end
wall=nil Shared.TraceRay=function(a,b,_,_,filter) if wall and not filter(wall) then return {fraction=.5,normal=Vector(0,0,-1)} end return {fraction=1} end
aliens={} function GetEntitiesForTeamWithinRange() return aliens end GetEnemyTeamNumber=function() return 2 end function GetEntitiesWithMixinForTeamWithinRange() return {} end GetAreEnemies=function() return true end RadiusDamage=noop GetNormalizedVector=function(v) return v end"""
lua = vm(mix + PARTS)
lua.execute(read("siegex/carrier/DroneCarrier.lua"))
lua.execute("""ship=make("DroneCarrier",Vector(0,1,0)) ship:UpdateDrones(now) local a,b=ship:GetDrone(1),ship:GetDrone(2) assert(a and b and not ship:GetDrone(3) and a.carrierId==ship.id)
a:OnUpdate(.03) assert(a.ready)
pilot={siegeDroneId=nil,GetId=function() return 900 end,GetOrigin=function() return Vector(0,0,0) end,isa=function(_,n) return n=="Marine" end,GetIsAlive=function() return true end,GetTeamNumber=function() return 1 end,ConfigureRelevancy=noop} ents[900]=pilot
local d=ship:GivePilotDrone(pilot) assert(d==a and d.flying and ship:GetHasPilotedDrone() and not ship:GivePilotDrone(pilot)) now=now+1
-- Only real numbers from a client get through.
for _,bad in ipairs({0/0,1/0,-1/0,1e30}) do d:SetPilotControl(0,bad,0,0,0) assert(not d.pilotControl) d:SetPilotControl(0,0,0,bad,0) assert(not d.pilotControl) end d:SetPilotControl(nil,0,0,0,0) assert(not d.pilotControl)
d:SetPilotControl(0,99,0,0,0) assert(d.pilotControl.forward==1) local z=d.at.z d:OnUpdate(.1) assert(d.at.z>z and d.at.z-z<=.91,d.at.z-z)
-- Every sort of shut door stops it; a building or a player does not.
for name,stops in pairs({FuncDoor=true,SiegeBreakableDoor=true,SXBreakable=true,Door=true,Armory=false}) do wall={isa=function(_,n) return n==name end} z=d.at.z d:SetPilotControl(0,1,0,0,0) d:OnUpdate(.1) assert((d.at.z==z)==stops,name) end wall=nil
-- Set off: gone, its marine is free, and a new one is on the pad after a while.
pilot.AddTimedCallback=noop d:PilotUse() assert(d.armed and not d.fusing) d:PilotUse() assert(d.fusing) now=now+1.1 d:OnUpdate(.03) assert(d.gone and pilot.siegeDroneId==nil)
ship:UpdateDrones(now) assert(not ship:GetDrone(1)) now=now+13 ship:UpdateDrones(now) assert(ship:GetDrone(1))
-- By themselves they go for a Lerk in the air, not for one behind a door.
lerk={isa=function(_,n) return n=="Lerk" or n=="Player" end,GetIsAlive=function() return true end,GetOrigin=function() return Vector(0,2,20) end,GetIsOnGround=function() return false end,GetId=function() return 901 end} ents[901]=lerk aliens={lerk}
for _,s in ipairs({1,2}) do ship:GetDrone(s).readyAt=0 end now=now+1 wall={isa=function(_,n) return n=="SXBreakable" end} ship:UpdateDrones(now) assert(not ship:GetDrone(1).flying) wall=nil now=now+1 ship:UpdateDrones(now) assert(ship:GetDrone(1).flying)
local id=ship:GetDrone(1).id DestroyEntity(ship) assert(stopped and not ents[id])""")
# --- the way home: walls as boxes, a drone flown out by hand comes back by itself
lua = vm(mix + PARTS)
lua.execute(read("siegex/carrier/DroneCarrier.lua"))
lua.execute("""
boxes={}
local axes={"x","y","z"}
Shared.TraceRay=function(a,b)
    local first,hit,normal=1
    for _,box in ipairs(boxes) do
        local t0,t1,n=0,1
        for k,axis in ipairs(axes) do
            local d,lo,hi=b[axis]-a[axis],box[k],box[k+3]
            if math.abs(d)<1e-9 then if a[axis]<lo or a[axis]>hi then t0=2 end
            else local u,v=(lo-a[axis])/d,(hi-a[axis])/d if u>v then u,v=v,u end if u>t0 then t0=u n={k,d>0 and -1 or 1} end t1=math.min(t1,v) end
        end
        if t0<=t1 and n and t0<first then first,hit=t0,box normal=Vector(n[1]==1 and n[2] or 0,n[1]==2 and n[2] or 0,n[1]==3 and n[2] or 0) end
    end
    return {fraction=first,normal=normal,entity=hit and hit.door}
end
local dt=1/30
function fly(walls,legs,after)
    boxes=walls aliens={} now=now+100
    local ship=make("DroneCarrier",Vector(0,1,0)) ship:UpdateDrones(now) ship:GetDrone(1).readyAt=0
    local man={GetId=function() return 900 end,GetOrigin=function() return Vector(0,0,0) end,isa=function(_,n) return n=="Marine" end,GetIsAlive=function() return true end,GetTeamNumber=function() return 1 end} ents[900]=man
    local d=ship:GivePilotDrone(man) for i=1,30 do now=now+dt d:OnUpdate(dt) end
    for _,leg in ipairs(legs) do for i=1,300 do
        local at=d:GetOrigin() local way=Vector(leg[1],leg[2],leg[3])-at if way:GetLength()<.4 then break end
        now=now+dt d:FlyTowards(at+way*(5/way:GetLength()),9,dt,true) d:NoteTrail(ship) end end
    local reached=Vector(d:GetOrigin()) if after then after(ship) end d:EndPilot()
    local start,docked,worst=now d.Dock=function(s,c) docked=(s.landing~=nil) SiegeDrone.Dock(s,c) end
    for i=1,1800 do now=now+dt local was=Vector(d:GetOrigin()) d:OnUpdate(dt) if docked~=nil then break end worst=math.max(worst or 0,(d:GetOrigin()-was):GetLength()) end
    return docked,now-start,reached,worst
end
-- open air
local ok,time=fly({},{{0,3,20}}) assert(ok and time<4,time)
-- a pocket: straight home runs into its back wall
local pocket={{-6,-1,10,6,8,10.5},{-6,-1,10,-5.5,8,22},{5.5,-1,10,6,8,22},{-6,7.5,10,6,8,22}}
local ok,time,at,step=fly(pocket,{{9,3,5},{9,3,26},{0,3,26},{0,3,12}}) assert((at-Vector(0,3,12)):GetLength()<.6 and ok and time<9 and step<.5,time)
-- rooms with doorways 1.2 m wide, one behind the other and out of line, and a hole in a ceiling
local rooms={{-20,-1,5,3,8,5.4},{4.2,-1,5,20,8,5.4},{-20,-1,12,-8,8,12.4},{-6.8,-1,12,20,8,12.4},{-20,4,12.4,8,4.4,30},{9.2,4,12.4,20,4.4,30},{8,4,12.4,9.2,4.4,20},{8,4,21.2,9.2,4.4,30}}
local ok,time,at,step=fly(rooms,{{3.6,2.5,3},{3.6,2.5,8},{-7.4,2.5,9},{-7.4,2.5,14},{8.6,2.5,20.6},{8.6,6,20.6},{-10,6,28}}) assert((at-Vector(-10,6,28)):GetLength()<.6 and ok and time<16 and step<.5,time)
-- the carrier has gone round a corner meanwhile
local corner={{-20,-1,-6,3,8,-5.6}}
local ok,time=fly(corner,{{0,3,8}},function(ship) for _,p in ipairs({{3,-3},{6,-5},{6,-8},{2,-9},{-4,-9}}) do for i=1,10 do ship.at=ship.at+(Vector(p[1],1,p[2])-ship.at)*(i/10) ship:GetDrone(1):NoteTrail(ship) end end end) assert(ok and time<9,time)
-- a door has shut behind it: no way, so it is put on its pad after a while, and never flies through
local ok,time=fly({},{{0,3,20}},function() boxes={{-30,-30,8,30,30,8.4,door={}}} end) assert(ok==false and time<8,time)
""")
# --- on its pad a drone rises and falls with its own carrier, and eases out of it when it takes off
text = read("siegex/carrier/DroneCarrier.lua")
cut = lambda a, b: text[text.index(a):text.index(b, text.index(a))]
lua = vm("Client={} Entity={invalidId=-1} SiegeDrone={} DroneCarrier={}")
lua.execute(cut("local function GetCarrierBob", "class 'SiegeDrone'") + cut("if Client then\n\n    -- On its pad", "function SiegeDrone:GetReceives") +
            "if Client then\n" + cut("    function DroneCarrier:OnAdjustModelCoords", "if Server then") + """
ship=setmetatable({GetId=function() return 7 end},{__index=DroneCarrier}) a=setmetatable({carrierId=7},{__index=SiegeDrone}) stray=setmetatable({carrierId=-1},{__index=SiegeDrone})
local function up(e) return e:OnAdjustModelCoords({origin=Vector(0,0,0)}).origin.y end
local far=0 for i=1,200 do now=now+.03 local y=up(ship) far=math.max(far,math.abs(y)) assert(up(a)==y and up(a)==y and up(stray)==0) end assert(far>.034)
a.flying=true local last=up(a) for i=1,30 do now=now+.02 local y=up(a) assert(math.abs(y-last)<.004) last=y end assert(last==0)
a.flying=false for i=1,30 do now=now+.02 local y=up(a) assert(math.abs(y-last)<.004) last=y end assert(up(a)==up(ship))""")
# --- !sxspawn drone
lua = vm("""json={} io={} GetFileExists=noop SiegeXServerConfig={pickups={}} CollisionRep={} PhysicsMask={} EntityFilterOne=noop EntityFilterAll=noop kTeam1Index=1 list={} kept={} Script.Load("Settings")
Shared.GetMapName=function() return "sg_x" end blocked,box=false,false Shared.TraceRay=function(a,b) if b.y<a.y-1 then return {fraction=.01,endPoint=Vector(a.x,0,a.z)} end return {fraction=blocked and .5 or 1} end Shared.CollideBox=function() return box end
function GetEntitiesForTeam() return list end DroneCarrier={kMapName="siege_dronecarrier"} used=0 function SiegeXKeepOnce(e) kept[#kept+1]=e end
function CreateEntity(map,at,team) assert(map=="siege_dronecarrier" and team==1) used=used+20 local e={at=at,supplyAdded=true,supplyCost=20,GetTeam=function() return {RemoveSupplyUsed=function(_,n) used=used-n end} end} list[#list+1]=e return e end
view=Vector(0,-.5,1) who="Marine" player={GetOrigin=function() return Vector(5,0,5) end,GetViewCoords=function() return {zAxis=view} end,isa=function(_,n) return n==who end} say=function(w) return SiegeXServerConfig.spawn(player,w)[1] end""")
lua.execute(read("siegex/AdminSpawn.lua"))
lua.execute("""assert(say("drone"):find("for this round") and #kept==1 and used==0 and not kept[1].supplyAdded and kept[1].at.z==7.5 and kept[1].at.y==.6)
assert(say("drone save"):find("only for the running") and say("drone 90"):find("only")) blocked=true assert(say("drone"):find("No room")) blocked=false box=true assert(say("drone"):find("in the way")) box=false
view=Vector(0,-1,0) assert(say("drone"):find("Look ahead")) view=Vector(1,0,0) who="Commander" assert(say("drone"):find("Leave")) who="Marine" assert(#kept==1)
for i=1,3 do say("drone") end assert(#kept==4 and say("drone"):find("already have 4") and #kept==4)""")
for name in ("materials/siege/drone_carrier.material", "materials/siege/drone_carrier.dds", "materials/siege/drone_carrier_normal.dds", "materials/siege/drone_carrier_spec.dds", "materials/siege/drone_carrier_emissive.dds", "materials/siege/siege_drone.material", "materials/siege/siege_drone.dds", "materials/siege/siege_drone_normal.dds", "materials/siege/siege_drone_spec.dds", "materials/siege/siege_drone_emissive.dds", "models/siege/drone_carrier.model", "models/siege/siege_drone.model", "models/siege/siege_drone.animation_graph", "ui/siegex_carrier.dds", "ui/siegex_carrier_button.dds", "materials/siege/drone_light_red.material", "materials/siege/drone_light_green.material"):
    assert (root / name).exists(), name
print("Drone Carrier: factory files, tech data, pilot input, doors, drones, their way home, their bob and the admin command passed")
