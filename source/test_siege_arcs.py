"""Door obstacles, siege ARC timing and driving, front gate pattern and arena upgrades, in LuaJIT."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1] / "output/lua"
def read(name): return (root / name).read_text(encoding="utf-8-sig")
def part(name, first, last):
    s = read(name)
    start = s.index(first)
    return s[start:s.index(last, start)]
BASE = """
local mt={}
mt.__index=mt
function Vector(x,y,z) if type(x)=="table" then return setmetatable({x=x.x,y=x.y,z=x.z},mt) end return setmetatable({x=x,y=y,z=z},mt) end
function mt.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function mt.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function mt.__eq(a,b) return a.x==b.x and a.y==b.y and a.z==b.z end
function mt:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end
kTechId=setmetatable({}, {__index=function(_,k) return k end})
kTeam1Index,kTeam2Index=1,2
"""

# Doors: a box on TEH's mixin, the circle when refused or for anything that is not a door.
lua = LuaRuntime()
lua.execute(BASE + """
log={} gAllObstacles={}
function table.removevalue(t,v) for i=#t,1,-1 do if t[i]==v then table.remove(t,i) end end end
function GetIsPathingMeshInitialized() return ready end
function GetEntitiesWithMixinWithinRange() return {} end
Pathing={AddBoxObstacleWithArea=function(c,h,y,a) assert(a==0) log[#log+1]="box" return refuse and -1 or 7 end,
 AddObstacle=function() log[#log+1]="circle" return 8 end,RemoveObstacle=function() log[#log+1]="remove" end}
ObstacleMixin={_GetPathingInfo=function() end}
function ObstacleMixin:AddToMesh() if ready then self.obstacleId=Pathing.AddObstacle(self:_GetPathingInfo()) end end
function ObstacleMixin:RemoveFromMesh() if self.obstacleId~=-1 then Pathing.RemoveObstacle() self.obstacleId=-1 table.removevalue(gAllObstacles,self) end end
""" + read("sg_ObstacleMixin.lua") + """
local function ent(box)
 return setmetatable({obstacleId=-1,GetOrigin=function() return Vector(0,0,0) end,
  GetObstaclePathingInfo=function() return Vector(0,0,0),1,5 end,GetObstacleBox=box and function(o) if not o.failed then return Vector(0,0,0),Vector(3,2,1),0 end end},{__index=ObstacleMixin})
end
local door=ent(true)
door:AddToMesh() assert(door.obstacleId==-1 and #log==0)
ready=true door:AddToMesh() door:AddToMesh()
assert(table.concat(log,",")=="box,remove,box" and #gAllObstacles==1)
door:RemoveFromMesh() assert(#gAllObstacles==0)
log={} refuse=true door:AddToMesh() assert(door.obstacleId==-1 and #gAllObstacles==0)
door.failed=true door:AddToMesh() assert(door.obstacleId==8)
local other=ent(false) other:AddToMesh() assert(other.obstacleId==8)
print("Door boxes, refusal and round fallback passed")
""")

# ARCs: nothing before the lead, wait in base, then the siege room.
lua = LuaRuntime()
ARCS = (BASE + read("sg_Config.lua") + """
kTechId.UpgradeRoboticsFactory="UpgradeRoboticsFactory"
now=0 weld=false human=false
Server={}
local world={RoboticsFactory={},ARC={},Hive={},Scan={}}
Shared={GetTime=function() return now end,GetMapName=function() return "sg_test" end,Message=function(t) said=t if t:find("lua") or t:find("attempt") then error(t) end end,
 GetEntity=function(id) for _,l in pairs(world) do for _,e in ipairs(l) do if e.id==id then return e end end end end,
 GetEntitiesWithClassname=function() return {} end,TraceRay=function() return {} end}
Event={Hook=function(_,fn) tick=fn end}
ientitylist=ipairs
CollisionRep,PhysicsMask={},{}
function EntityFilterAllButIsa() end
function GetEntitiesForTeam(c) return world[c] or {} end
function GetEntitiesForTeamWithinRange(c) return world[c] or {} end
function GetIsTargetDetected() return false end
function GetCostForTech(id) return id=="ARC" and 20 or 5 end
paths=0
-- Mesh: a floor at y 0. The siege room is x 80 to 100, behind a door at x 70.
Pathing={GetClosestPoint=function(v) queries=(queries or 0)+1 if v.y>-1 and v.y<=1 then return Vector(v.x,-.3,v.z) end return v end,
 GetPathPoints=function(a,b,p) paths=paths+1 if b.x>70 and not (weld or now>=600) then return false end p[1]=b return true end}
PointArray=function() return {} end
function GetLocationForPoint(p) return {GetName=function() return p.x>=80 and p.x<=100 and math.abs(p.z)<8 and "Siege Room" or "Hall" end} end
SiegeXAlienBots={IsSiegeRoomName=function(n) return n:lower():find("siege")~=nil end}
ARC={kFireRange=26,kMinFireRange=7,kDeployMode={Undeployed=1,Deployed=2}}
local ids=0
local function new(c,x)
 ids=ids+1
 local e={id=ids,pos=Vector(x,0,0),GetId=function(o) return o.id end,GetOrigin=function(o) return o.pos end,GetIsAlive=function(o) return not o.dead end,
  GetIsBuilt=function() return true end,GetTechId=function(o) return o.tech end,GetResearchingId=function(o) return o.job or "None" end,tech=c,
  isa=function(_,n) return n==c end,GetIsSighted=function(o) return o.seen end,deployMode=1,
  GetCurrentOrder=function(o) return o.order end,
  GiveOrder=function(o,t,id,p) o.order={GetType=function() return t end,GetParam=function() return id end,GetLocation=function() return p end} end}
 table.insert(world[c],e) return e
end
rf=new("RoboticsFactory",5)
hive=new("Hive",115)
com={GetTeam=function() return {} end}
bought={}
brain={ExecuteTechId=function(_,_,id,pos,host)
 if not SiegeXMarineArcs.allowed(id) then return false end
 bought[#bought+1]=id
 if id=="UpgradeRoboticsFactory" then rf.tech="ARCRoboticsFactory"
 elseif id=="ARC" then new("ARC",6+#world.ARC)
 elseif id=="ARCDeploy" then host.deployMode=2 elseif id=="ARCUndeploy" then host.deployMode=1
 elseif id=="Scan" then hive.seen=true end
 return true end}
rules={GetSiegeDoorTimes=function() return 240,600,900 end,GetGameStartTime=function() return 0 end,GetGameStarted=function() return true end,
 GetFrontDoorsOpen=function() return now>=240 end,GetSiegeDoorsOpen=function() return weld or now>=600 end,GetSuddenDeathActivated=function() return false end}
function SiegeXMarineCommander() if not human then return com,brain,rules end end
native=0
plan={}
MarineComPlan={ManageSiegeARCs=function(_,_,arcs) native=native+#arcs end,Get=function() return plan end}
arcs=world.ARC
function runTo(t) while now<t do now=now+.1 tick()
 if math.floor(now*10)%20==0 then MarineComPlan.ManageSiegeARCs(brain,com,arcs) end
 for _,a in ipairs(arcs) do if a.order and a.order:GetType()=="Move" and a.deployMode==1 then a.pos=a.order:GetLocation() end end end end
""")
lua.execute(ARCS + read("siegex/MarineArcs.lua") + """
runTo(200) assert(#bought==0 and not SiegeXMarineArcs.allowed("ARC") and SiegeXMarineArcs.allowed("MAC"))
assert(SiegeXMarineArcs.reserve()==0)
runTo(359) assert(#bought==0)
runTo(364) assert(#bought==1 and rf.tech=="ARCRoboticsFactory")
runTo(425) assert(#arcs==0 and SiegeXMarineArcs.reserve()==80)
runTo(479) assert(#arcs==0)
runTo(500) assert(#arcs==4 and SiegeXMarineArcs.reserve()==0)
runTo(599) for _,a in ipairs(arcs) do assert(a.pos.x<20 and not a.order) end
assert(native==0 and paths==0)
local before=queries or 0
runTo(604) assert(not arcs[1].order)
local worst=0
while not arcs[1].order and now<640 do local q=queries or 0 runTo(now+.1) worst=math.max(worst,(queries or 0)-q) end
assert(worst<=310,worst)
runTo(650)
for i,a in ipairs(arcs) do
 assert(a.pos.x>=80 and a.pos.x<=100 and a.deployMode==2 and a.order:GetType()=="Attack",i)
 local d=math.abs(a.pos.x-115) assert(d>=7 and d<=26)
 for j=1,i-1 do assert((a.pos-arcs[j].pos):GetLength()>=3) end
end
assert(native==0 and plan.sieged and hive.seen)
-- A human takes the chair: TEH's code and the purchase gate are left as they were.
human=true MarineComPlan.ManageSiegeARCs(brain,com,arcs) assert(native==4)
now=10 assert(SiegeXMarineArcs.allowed("ARC"))
print("ARC hold, purchase timing, savings, base wait, siege drive, spacing and handoff passed")
""")

# Combat Engineers, with TEH's own list of what the commander may do: he buys none, and drives what the marines order.
import re, sys
if len(sys.argv) > 1:
    shared = (Path(sys.argv[1]) / "CNBalance/CombatEngineers_Shared.lua").read_text(encoding="utf-8-sig")
    lua = LuaRuntime()
    lua.execute(ARCS + re.search(r"kCombatEngineersCommanderAllowed =.*?\n\}", shared, re.S).group() + """
com.GetIsCombatEngineersActionAllowed=function(_,id) return kCombatEngineersCommanderAllowed[id]==true end
local native,refused=brain.ExecuteTechId,0
brain.ExecuteTechId=function(b,c,id,...) if not com:GetIsCombatEngineersActionAllowed(id) then refused=refused+1 return false end return native(b,c,id,...) end
function refusals() return refused end
""" + read("siegex/MarineArcs.lua") + """
runTo(550) assert(#arcs==0 and #bought==0 and refusals()==0)
local function order(x) native(brain,com,'ARC') end order() order() assert(#arcs==2) bought={}
runTo(599) for _,a in ipairs(arcs) do assert(not a.order) end
runTo(650) for i,a in ipairs(arcs) do assert(a.pos.x>=80 and a.pos.x<=100 and a.deployMode==2 and a.order:GetType()=='Attack',i) end assert(hive.seen)
local scans=0 for _,id in ipairs(bought) do assert(id=='Scan' or id=='ARCDeploy',id) scans=scans+(id=='Scan' and 1 or 0) end assert(scans>0)
-- One ordered later goes in as well.
order() runTo(760) assert(#arcs==3 and arcs[3].pos.x>=80 and arcs[3].deployMode==2 and refusals()==0)
print("Combat Engineers: scan, drive and deploy of ARCs the marines ordered passed")
""")

# The same without TEH. The game's own commander handles ARCs when five seconds have passed since its last time.
ALONE = ARCS + """
MarineComPlan=nil
function runTo(t) while now<t do now=now+.1 tick()
 if #arcs>0 and now-(brain.timeLastSiegeManage or 0)>5 then brain.timeLastSiegeManage=now native=native+1 end
 for _,a in ipairs(arcs) do if a.order and a.order:GetType()=="Move" and a.deployMode==1 then a.pos=a.order:GetLocation() end end end end
""" + read("siegex/MarineArcs.lua")
lua = LuaRuntime()
lua.execute(ALONE + """
runTo(359) assert(#bought==0) runTo(364) assert(rf.tech=="ARCRoboticsFactory")
runTo(479) assert(#arcs==0) runTo(500) assert(#arcs==4)
runTo(599) for _,a in ipairs(arcs) do assert(a.pos.x<20 and not a.order) end assert(native==0)
runTo(660)
for i,a in ipairs(arcs) do assert(a.pos.x>=80 and a.pos.x<=100 and a.deployMode==2 and a.order:GetType()=="Attack",i) end
assert(native==0 and hive.seen)
-- A human in the chair, then nobody of SiegeX's: the game's own rules are free again.
human=true runTo(680) assert(native>0)
""")
lua = LuaRuntime()
lua.execute(ALONE + """
SiegeXAlienBots.IsSiegeRoomName=function() return false end
runTo(599) assert(native==0 and #arcs==4) runTo(680) assert(native>0)
for _,a in ipairs(arcs) do assert(not a.order) end
print("ARCs without TEH: same timing, base wait and siege drive, and handing back passed")
""")

# Gate pattern: finds a platform that only takes one facing, within a few passes.
lua = LuaRuntime()
lua.execute(BASE + "kStructureSnapRadius=4\n" + part("siegex/MarineBots.lua", "local gateCursor=0", "local function deploy(") + """
local tried=0
function GetIsBuildLegal(id,pos,yaw)
 tried=tried+1
 return math.abs(yaw-math.pi/2)<.01 and pos.x>1 and pos.x<2,Vector(pos.x,pos.y-1.1,pos.z)
end
local pos,yaw,passes
for i=1,10 do passes=i pos,yaw=gatePlace(nil,Vector(0,0,0)) if pos then break end end
assert(pos and passes<=3 and tried<=36)
GetIsBuildLegal=function() return false end
local fallback=0
for i=1,60 do local p,_,searching=gatePlace(nil,Vector(0,0,0)) assert(not p) if not searching then fallback=fallback+1 end end
assert(fallback>=12)
print("Front gate pattern and random fallback passed")
""")

# Sentries face the real front door, not the nearer vent cover behind them (sg_geeksiege_v332).
lua = LuaRuntime()
lua.execute(BASE + """
kFrontDoorType=0
local function DistanceXZ(a,b) return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2) end
local function door(x,y,z,w,h,kind) return {type=kind,GetOrigin=function() return Vector(x,y,z) end,
 GetScaledModelExtents=w and function() return Vector(.5,h,w) end} end
local doors={door(197.75,6.91,68.92,.6,.6,0),door(116.7,6.5,62.4,.6,.6,0),door(150,-4.88,76.85,4.8,3,0),door(177,0,77,9,9,1)}
Shared={GetEntitiesWithClassname=function() return doors end}
ientitylist=ipairs
""" + part("siegex/MarineBots.lua", "-- The front doors round pos", "SiegeXFrontDoor=nearestDoor") + """
local spot=Vector(176.5,1.63,76.8)
local d=nearestDoor(spot) assert(d.x==150)
assert(math.sin(math.atan2(d.x-169.5,d.z-78.2))<-.9)       -- west, toward the door
doors={door(10,0,0,4,3,0),door(30,0,0,5,3,0),door(5,0,0)} doors[3].type=1 assert(nearestDoor(Vector(0,0,0)).x==10)
-- sg_fort_siege_v2: a huge gate far west, two real doors as near as each other, each of two leaves.
doors={door(-248,-3,-7.8,18,8,0),door(-237,-3,-9,13,6,0),door(-91.6,-3.9,23.9,3.2,1.5,0),door(-92.6,-3.9,23.9,3.2,1.5,0),
 door(-91.6,-3.9,58.9,3.2,1.5,0),door(-92.6,-3.9,58.9,3.2,1.5,0)}
kTeam1Index=1 local built={}
function GetEntitiesForTeamWithinRange() return built end
local function sentry(x,z) local t=sentryDoor(Vector(-101,-5.7,41.4),Vector(x,-5.7,z))
 local yaw=math.atan2(t.x-x,t.z-z)
 built[#built+1]={GetOrigin=function() return Vector(x,-5.7,z) end,GetAngles=function() return {yaw=yaw} end} return t.z end
assert(nearestDoor(Vector(-101,-5.7,41.4)).x>-93)
assert(sentry(-102.2,49.6)==58.9 and sentry(-96.8,48.5)==23.9 and sentry(-97.8,45.4)==58.9 and sentry(-97,36)==23.9)
built={} doors={door(150,0,77,4.8,3,0),door(197,7,69,.6,.6,0),door(140,0,100,4.8,3,0)} for i=1,3 do assert(sentryDoor(Vector(176.5,0,76.8),Vector(170,0,78)).x==150) end
doors={door(7,0,0)} assert(nearestDoor(Vector(0,0,0)).x==7) doors={} assert(not nearestDoor(spot))
-- The door's room or the battery. sg_isolation: the door stands on the line between Bar and Front Room, the front is in Shipping.
local V=getmetatable(Vector(0,0,0)) V.__add=V.__add or function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__sub=V.__sub or function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function GetLocationForPoint(p) if p.y>20 then return end local n=p.x<-82.8 and "Front Room" or p.x<-59 and "Bar" or "Shipping" return {GetName=function() return n end} end
built={} local gate=door(-82.85,17.7,204.8,2.3,1.5,0) doors={gate}
local front,battery=Vector(-41.97,16.26,189.8),Vector(-41.5,16.27,194.5)
local t,is=sentryTarget(front,Vector(-39,16.27,190.6),battery) assert(t==battery and not is)
t,is=sentryTarget(front,Vector(-70,16.27,200),battery) assert(t.x==-82.85 and is) t,is=sentryTarget(front,Vector(-90,16.27,200),battery) assert(is)
-- Open, ten metres up in the ceiling: the same answer.
gate.waypoint={close={position=Vector(-82.85,17.7,204.8)}} gate.GetOrigin=function() return Vector(-82.85,27.7,204.8) end
t,is=sentryTarget(front,Vector(-70,16.27,200),battery) assert(is and t.x==-82.85) t,is=sentryTarget(front,Vector(-39,16.27,190.6),battery) assert(not is and t==battery)
-- A nearer front door in another room does not count; no front door at all.
doors={gate,door(-50,17.7,190,2.3,1.5,0)} t=sentryTarget(Vector(-62,16.27,196),Vector(-65,16.27,198),battery) assert(t.x==-82.85)
doors={} t,is=sentryTarget(front,Vector(-70,16.27,200),battery) assert(t==battery and not is)
print("Front sentry facing passed")
""")

# Arena upgrades: sent whole, whatever the live tech tree says. Untouched outside the arena.
lua = LuaRuntime()
lua.execute(BASE + """
local P={forms={Skulk="Skulk",Fade="Fade"},chambers={Carapace=1,Focus=2,Celerity=3}}
local inside=true
local function shopping(team) return inside and team==2 end
Client={GetLocalPlayer=function() return {GetTechId=function() return "Fade" end} end,
 SendNetworkMessage=function(n,m) assert(n=="Buy") sent=table.concat(m,",") end}
function BuildBuyMessage(ids) return ids end
function IndexToAlienTechId() return "Skulk" end
local normal=0
function AlienBuy_Purchase() normal=normal+1 end
""" + part("siegex/precombat/Client.lua", "local purchase=AlienBuy_Purchase", "local normalTech=") + """
AlienBuy_Purchase({{Type="Upgrade",TechId="Focus"},{Type="Upgrade",TechId="Celerity"}}) assert(sent=="Fade,Focus,Celerity")
AlienBuy_Purchase({{Type="Alien",Alien=2},{Type="Upgrade",TechId="Carapace"},{Type="Upgrade",TechId="Other"}}) assert(sent=="Skulk,Carapace")
inside=false AlienBuy_Purchase({}) assert(normal==1)
print("Arena upgrade purchases passed")
""")

# Supply: the numbers of sg_geeksiege_v332t. Three MACs fit beside the front gate and armory.
lua = LuaRuntime()
lua.execute(BASE + """
supply={MAC=15,Armory=15,Observatory=35,PhaseGate=15,RoboticsFactory=15,SentryBattery=15}
kTechDataSupply="s"
function LookupTechData(id,_,d) return supply[id] or d end
used,limit=15,160
function GetSupplyUsedByTeam() return used end
function GetMaxSupplyForTeam() return limit end
function GetGamerules() return {} end
function SiegeXBotPhase() return false,siege,false end
local config={botMarineFront=true}
local spot=Vector(100,0,0)
have={}
local function nearest(class,pos) return have[class..(pos.x>50 and "Front" or "Base")] end
""" + part("siegex/MarineBots.lua", "-- Supply. A MAC", "-- Like CommanderBrain:ExecuteTechId, with explicit") + """
local home,front=Vector(0,0,0),Vector(101,0,0)
local macs=0
while supplyAllows("MAC",nil,home) do macs=macs+1 used=used+15 end
assert(macs==3)
for _,s in ipairs({{"Armory",home,"ArmoryBase"},{"Observatory",home,"ObservatoryBase"},{"PhaseGate",home,"PhaseGateBase"},{"PhaseGate",front,"PhaseGateFront"},{"Armory",front,"ArmoryFront"}}) do
 assert(not supplyAllows("SentryBattery",front,home) and not supplyAllows("MAC",nil,home))
 assert(supplyAllows(s[1],s[2],home) and supplyLeft()>=supplyOf(s[1]),s[3])
 used=used+supply[s[1]] have[s[3]]=true
end
assert(used==155 and not supplyAllows("MAC",nil,home))
have.ArmoryFront=nil used=140 assert(not supplyAllows("Armory",Vector(60,0,0),home) and supplyAllows("Armory",front,home))
siege=true assert(supplyAllows("MAC",nil,home))
limit=200 used=155 siege=false assert(supplyAllows("MAC",nil,home))
print("Supply for the front passed")
""")

# Practice shops give their supply back at once, and only once.
lua = LuaRuntime()
lua.execute(BASE + """
local used=80
local team={RemoveSupplyUsed=function(_,n) used=used-n end}
local P={world=function(v) return v end,plan={shop=29},yaw=function() return 0 end}
local shops={} local function noTech() end local function never() end
function Angles() end
Server={CreateEntity=function() used=used+15
 return setmetatable({supplyAdded=true,supplyCost=15,GetId=function() return 1 end,GetTeam=function() return team end},{__index=function() return function() return 1 end end}) end}
""" + "local function mends() end\n" + part("siegex/precombat/Server.lua", "local function shop(", "local function setupShops") + """
shop({kMapName="armory"},"AdvancedArmory",0)
assert(used==80 and shops[1].supplyAdded==false)
print("Practice shop supply passed")
""")

# !sxset map.arcSpot: the hive hangs at x 115, an ARC reaches 7 to 26 m.
lua = LuaRuntime(); lua.execute(ARCS + read("siegex/MarineArcs.lua") + """
local P=SiegeXMarineArcs.spotProblem
local bad,notes=P(Vector(95,0,0),12) assert(bad==nil and notes==nil,bad or notes and notes[1])
bad=P(Vector(40,0,0),12) assert(bad:find("within 12 m") and bad:find("75 m away") and bad:find("7 to 26 m"),bad)
bad=P(Vector(95,9,0),12) assert(bad)                      -- no floor there
bad,notes=P(Vector(88,0,0),4) assert(bad==nil and notes[1]:find("room for 1 of the 4"),notes and notes[1])
hive.dead=true bad,notes=P(Vector(40,0,0),12) assert(bad==nil and notes[1]:find("No hive stands"))
print("ARC spot check passed")""")

# Supply limit: 200 plus 40 per base with TEH, nothing touched without it.
for teh in (True, False):
    lua = LuaRuntime()
    lua.execute("Script={Load=function() end} " + ("kStartSupply,kSupplyEachTechPoint=120,40 " if teh else "") + read("sg_Config.lua") + "\n" + read("sg_BalanceMisc.lua"))
    g = lua.globals()
    assert (g.kStartSupply, g.kSupplyEachTechPoint) == ((200, 40) if teh else (None, None))
print("Supply limit passed")
