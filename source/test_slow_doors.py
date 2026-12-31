"""Slow siege doors: the real sg_FuncDoor.lua with the doors of three maps. The pathing mesh may only
open once a marine can really walk through, and quick doors still leave the mesh at once."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1] / "output/lua"
def read(name): return (root / name).read_text(encoding="utf-8-sig")
MOCK = r"""
local V={} V.__index=V
function Vector(x,y,z) if type(x)=="table" then return setmetatable({x=x.x,y=x.y,z=x.z},V) end return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
V.__unm=function(a) return Vector(-a.x,-a.y,-a.z) end
V.__mul=function(a,b) if type(a)=="number" then a,b=b,a end return Vector(a.x*b,a.y*b,a.z*b) end
function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end
function V:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end
function V:CrossProduct(b) return Vector(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x) end
function GetNormalizedVector(v) return v*(1/v:GetLength()) end
function Clamp(v,a,b) return math.max(a,math.min(b,v)) end
function ToString(v) return tostring(v) end
function Angles(a) return {yaw=a.yaw,GetCoords=function(s) local c,n=math.cos(s.yaw),math.sin(s.yaw)
 return {xAxis=Vector(c,0,-n),yAxis=Vector(0,1,0),zAxis=Vector(n,0,c)} end} end
Server,Client=(SIDE=="server") and {} or nil,(SIDE=="client") and {} or nil
Event={Hook=function() end} Script={Load=function() end} function PrecacheAsset(p) return p end
function GetFileExists() return true end
said={} Shared={GetMapName=function() return 'sg_test' end,Message=function(m) said[#said+1]=m end,LinkClassToMap=function() end,PrecacheModel=function() end,
 GetModelIndex=function(m) return m end,GetModel=function(m) return {GetExtents=function() return EXT[m][1],EXT[m][2] end} end}
E="models/props/eclipse/eclipse_wallmodsE_02_door.model" L,R="left","right"
EXT={[E]={Vector(.57,.09,.12),Vector(2.88,2.53,.49)},left={Vector(-1.42,0,-.1),Vector(0,2.54,.12)},right={Vector(-.11,0,-.1),Vector(1.38,2.54,.12)},
 ["models/siege/siege_glass_door.model"]={Vector(-2,0,-.58),Vector(2,4,.58)}}
function class(n) _G[n]={} return function(b) for k,v in pairs(b) do _G[n][k]=_G[n][k] or v end end end
ScriptActor={OnCreate=function() end,OnInitialized=function() end,Reset=function() end,OnUpdate=function() end}
for _,n in ipairs({"BaseModelMixin","ClientModelMixin","MapBlipMixin","SignalEmitterMixin"}) do _G[n]={} end
function AddMixinNetworkVars() end function InitMixin() end function HasMixin() return true end
PhysicsType,PhysicsGroup,kMinimapBlipType={}, {}, {} kDefaultUpdateRate,kRealTimeUpdateRate=1,0
kGameState={PreGame=1} state=2 function GetGamerules() return {GetGameState=function() return state end} end
gAllObstacles={} boxes={} adds=0 local nextId=0
function GetIsPathingMeshInitialized() return true end
function table.removevalue(t,v) for i=#t,1,-1 do if t[i]==v then table.remove(t,i) end end end
Pathing={AddBoxObstacleWithArea=function(c,h,y) nextId=nextId+1 adds=adds+1 boxes[nextId]={c=c,h=h,yaw=y} return nextId end,
 AddObstacle=function() error("circle") end,RemoveObstacle=function(id) assert(boxes[id]) boxes[id]=nil end}
ObstacleMixin={_GetPathingInfo=function() end,AddToMesh=function() error("circle") end}
function ObstacleMixin:RemoveFromMesh() if self.obstacleId~=-1 then Pathing.RemoveObstacle(self.obstacleId) self.obstacleId=-1 table.removevalue(gAllObstacles,self) end end
"""
RUN = r"""
local P={GetOrigin=function(s) return s.pos end,SetOrigin=function(s,v) s.pos=Vector(v) end,GetAngles=function(s) return s.ang end,SetAngles=function(s,a) s.ang=a end,
 GetCoords=function(s) local c=s.ang:GetCoords() c.origin=s.pos return c end,GetModelExtents=function(s) return EXT[s.model][1],EXT[s.model][2] end,
 GetModelOrigin=function() end,GetPhysicsModel=function() end,GetId=function() return 1 end,SetSignalRange=function() end,EmitSignal=function(s) s.signals=(s.signals or 0)+1 end}
for _,n in ipairs({"SetModel","SetLagCompensated","SetPhysicsType","SetPhysicsGroup","SetUpdateRate","SetUpdates"}) do P[n]=function() end end
function new(t)
 local d=setmetatable({obstacleId=-1,pos=t.pos,ang=Angles({yaw=t.yaw or 0}),scale=t.scale,model=t.model or E,direction=t.dir,distance=t.dist,speed=t.speed,type=1},
  {__index=function(_,k) return FuncDoor[k] or P[k] or ObstacleMixin[k] end})
 local pos=d.pos d:OnCreate() d.pos=pos d:OnInitialized() d:Reset() d:OnUpdate(.1) d:OnUpdate(.1)
 assert(not d:GetIsOpened() and d.obstacleId~=-1) return d
end
-- The leaf as it stands: middle and half size, straight from the map's model.
function leaf(d)
 local a,b=EXT[d.map][1],EXT[d.map][2] local s=d.scale
 local c=d.ang:GetCoords() local m,h=Vector((a.x+b.x)/2*s.x,(a.y+b.y)/2*s.y,(a.z+b.z)/2*s.z),Vector((b.x-a.x)/2*s.x,(b.y-a.y)/2*s.y,(b.z-a.z)/2*s.z)
 return d.pos+c.xAxis*m.x+c.yAxis*m.y+c.zAxis*m.z,h
end
function covers(c,h,yaw,x,z,pad)
 local dx,dz=x-c.x,z-c.z local cs,sn=math.cos(yaw),math.sin(yaw)
 return math.abs(dx*cs-dz*sn)<=h.x+pad and math.abs(dx*sn+dz*cs)<=h.z+pad
end
-- Opens the doors of one doorway. at(u) gives a point across it. Returns when the mesh first has a
-- lane 0.8 m wide, and checks that a marine (1.8 m tall, 0.4 m step) then fits through there.
function doorway(list,at,width,limit)
 local doors={} for i,t in ipairs(list) do doors[i]=new(t) doors[i].map=t.model or E end
 local bottom=math.huge for _,d in ipairs(doors) do local c,h=leaf(d) bottom=math.min(bottom,c.y-h.y) end
 for _,d in ipairs(doors) do d:BeginOpenDoor(1) assert(d:GetIsOpened() ) end
 local t,first,dt=0,nil,.1 adds=0
 local function free(u,mesh)
  for _,p in ipairs(at(u)) do
   if mesh then for _,b in pairs(boxes) do if covers(b.c,b.h,b.yaw,p.x,p.z,0) then return false end end
   else
    local floor,top=bottom+.4,bottom+2.2
    for _,d in ipairs(doors) do local c,h=leaf(d) if covers(c,h,d.ang.yaw,p.x,p.z,0) and c.y-h.y<top and c.y+h.y>floor then return false end end
   end
  end return true
 end
 local function lane(mesh) local run=0 for u=0,width,.1 do run=free(u,mesh) and run+.1 or 0 if run>=.8 then return true end end return false end
 while t<limit do
  for _,d in ipairs(doors) do d:OnUpdate(dt) end t=t+dt
  if not first and math.floor(t*10+.5)%10==0 or t<=.15 then
   if lane(true) then first=first or t assert(quick or lane(false),"the mesh opened before the door did at "..t) break end
  end
 end
 while t<limit do for _,d in ipairs(doors) do d:OnUpdate(dt) end t=t+dt end
 local rebuilt=adds
 for _,d in ipairs(doors) do assert(d.isOpened and not d.isMoving and d.obstacleId==-1 and not d.slowShut) end
 -- Next round: shut again, back on the mesh, at the shut place.
 for i,d in ipairs(doors) do d:Reset() d:OnUpdate(.1) d:OnUpdate(.1) assert(not d:GetIsOpened() and d.obstacleId~=-1 and (d.pos-list[i].pos):GetLength()<.001) d:RemoveFromMesh() end
 assert(next(boxes)==nil and #gAllObstacles==0)
 return first,rebuilt
end
"""
def world(side="server", slow=None):
    lua = LuaRuntime()
    lua.execute(f'SIDE="{side}"' + MOCK)
    lua.execute(read("sg_Config.lua"))
    if slow is not None: lua.execute(f"kSiegeConfig.doorSlowSeconds={slow}")
    # The door file defines the class between its loads; the mixin override runs with TEH's round one.
    lua.execute(read("sg_ObstacleMixin.lua"))
    lua.execute(read("sg_FuncDoor.lua"))
    lua.execute(RUN)
    return lua

GEO = """{{pos=Vector(-143.05,.11,-2.01),yaw=-math.pi/2,scale=Vector(2.09,2.01,1),speed=.01,dist=10,dir=0},
 {pos=Vector(-143.46,.11,-2.01),yaw=-math.pi/2,scale=Vector(2.09,2.01,1),speed=.01,dist=10,dir=1}},
 function(u) return {Vector(-143.3,0,-.8+u),Vector(-143.8,0,-.8+u)} end,4.8"""
ATCS = """{{pos=Vector(82.53,129.06,.73),scale=Vector(3.46,2,3.62),speed=.02,dist=8,dir=0},{pos=Vector(82.53,129.06,-.18),scale=Vector(3.46,2,3.62),speed=.02,dist=8,dir=1},
 {pos=Vector(82.53,129.06,-1.53),scale=Vector(3.46,2,3.64),speed=.02,dist=8,dir=0},{pos=Vector(82.53,129.06,-2.43),scale=Vector(3.46,2,3.64),speed=.02,dist=8,dir=1}},
 function(u) local p={} for z=-2.4,2.4,.3 do p[#p+1]=Vector(84.6+u,0,z) end return p end,7.8"""
FORT = """{{pos=Vector(-88.6,-5.69,23.93),scale=Vector(4.17,2.08,1.46),model=L,speed=.01,dist=10,dir=3},
 {pos=Vector(-95.07,-5.69,23.93),scale=Vector(3.91,2.08,1.46),model=R,speed=.01,dist=10,dir=2}},
 function(u) return {Vector(-95.4+u,0,23.93)} end,6.8"""
FAST = """{{pos=Vector(-144.4,.1,18.7),scale=Vector(2.1,2,1),speed=3,dist=10,dir=0}},function(u) return {Vector(-143.1+u,0,19)} end,4.6"""

for name, doors, limit in (("sg_geothermal", GEO, 1010), ("sg_atcs", ATCS, 410), ("sg_fort_siege_v2", FORT, 1010), ("a quick door", FAST, 20)):
    lua = world()
    lua.execute("quick=" + str(name == "a quick door").lower())
    first, rebuilt = lua.eval(f"(function() local a,b=doorway({doors},{limit}) return {{a,b}} end)()").values()
    assert first, name
    if name == "a quick door": assert first <= .2 and rebuilt == 0, (first, rebuilt)
    else: assert first > 60
    print(f"{name}: walkable for bots {first:.0f} s after its time, {rebuilt} obstacle updates")

# Switched off, a slow door leaves the mesh at once, as before.
lua = world(slow=0)
lua.execute(f"local list={GEO.split('},' + chr(10) + ' function')[0]}}} for _,t in ipairs(list) do local d=new(t) d:BeginOpenDoor(1) d:OnUpdate(.1) assert(d.obstacleId==-1) end")
# A touch door marked noPathingObstacle is never put on the mesh, and a door that turns round stays off it until shut.
lua = world()
lua.execute("""local d=new({pos=Vector(0,0,0),scale=Vector(2,2,1),speed=.2,dist=4,dir=0})
d:BeginOpenDoor(1) for i=1,50 do d:OnUpdate(.1) end assert(d.slowShut and d.obstacleId~=-1)
d:BeginCloseDoor() d:OnUpdate(.1) assert(d.obstacleId==-1 and not d.slowShut)
d:BeginOpenDoor(1) d:OnUpdate(.1) assert(d.obstacleId==-1)
d:BeginCloseDoor() for i=1,100 do d:OnUpdate(.1) end assert(d.obstacleId~=-1 and not d.isMoving)
d.noPathingObstacle=true d:OnUpdate(.1) assert(d.obstacleId==-1)""")
# A client only has the networked state: it follows slowShut.
lua = world("client")
lua.execute("""local d=setmetatable({obstacleId=-1,pos=Vector(0,0,0),ang=Angles({yaw=0}),scale=Vector(2,2,1),model=E,isOpened=false,isMoving=true,slowShut=true},
 {__index=function(_,k) local P={GetOrigin=function(s) return s.pos end,GetAngles=function(s) return s.ang end,GetModelExtents=function() return EXT[E][1],EXT[E][2] end} return FuncDoor[k] or P[k] or ObstacleMixin[k] end})
d:SyncToObstacleMesh() assert(d.obstacleId~=-1) local id=d.obstacleId
d.pos=Vector(.3,0,0) d:SyncToObstacleMesh() assert(d.obstacleId==id)
d.pos=Vector(.6,0,0) d:SyncToObstacleMesh() assert(d.obstacleId~=id)
d.slowShut=false d:SyncToObstacleMesh() assert(d.obstacleId==-1 and next(boxes)==nil)""")
print("Slow doors, quick doors, turning round, next round, switch and client passed")

# The map's own way in for the ARCs: by the point first, then the spot; passed or hopeless points are dropped.
arcs = read("siegex/MarineArcs.lua")
lua = world()
lua.execute("Shared.GetMapName=function() return 'sg_geothermal' end config=kSiegeConfig log=function() end kViaArrive=4 "
    "flat=function(a,b) return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2) end "
    + arcs[arcs.index("local function nextVia"):arcs.index("local function command(")].replace("local function", "function", 1) + """
local spot=Vector(-128.3,.3,-31)
local a={} local p=nextVia(a,Vector(-174,3,26),spot,0) assert(p and p.x==-140.8 and p.z==13)
assert(nextVia(a,Vector(-150,0,20),spot,5)) assert(not nextVia(a,Vector(-141,0,16),spot,9)) assert(not nextVia(a,Vector(-150,0,20),spot,12))
assert(not nextVia({},Vector(-140,0,0),spot,0))
local b={} assert(nextVia(b,Vector(-174,3,26),spot,0)) b.still=10 assert(nextVia(b,Vector(-174,3,26),spot,20)) assert(not nextVia(b,Vector(-174,3,26),spot,25) and not b.still)
Shared.GetMapName=function() return "sg_atcs" end assert(not nextVia({},Vector(0,0,0),spot,0))""")
print("The ARCs' way in passed")
