"""Exercise SiegeX dispatch limits with LuaJIT. Counts work, not wall-clock FPS."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1] / "output/lua"
def part(name, first, last):
    s = (root / (name + ".lua")).read_text(encoding="utf-8-sig")
    start = s.index(first)
    return s[start:s.index(last, start)]

lua = LuaRuntime()
lua.execute("""
local A={}
local now,calls=0,0
Shared={GetTime=function() return now end}
function GetCystPoints(pos) calls=calls+1 return {pos},true end
""" + part("siegex/AlienBots","local window,used,byKind","function A.onUpdate") + """
for _,kind in ipairs({"res","front","request"}) do
    for i=1,9 do
        local points,parent,wait=A.cystProbe(kind,i)
        assert(wait==(i>(kind=="front" and 2 or 4)))
        if not wait then assert(parent and points[1]==i) end
    end
end
assert(calls==10)
now=.11
assert(A.cystProbe("res",11) and calls==11)
""" + part("siegex/MarineBots","local probeAt,probes","local function approach") + """
for i=1,10 do assert(frontProbe()) end
assert(not frontProbe())
now=.22 assert(frontProbe())
""")

lua.execute("""
local state,known,walkCache,kWalkCacheTime={},{},{},20
local kTeam1Index=1
local kSiegeConfig={botAlienAttackSightedOnly=false}
local A={practice=function() return false end,blocked=function() return false end}
local handles,buildings,players={},{},{}
Shared.GetEntity=function(id) return handles[id] end
function GetEntitiesWithMixinForTeam() return buildings end
function GetEntitiesForTeam() return players end
function GetIsCandidate() return true end
function GetHiveFloors() return {1,2,3} end
local calls=0
function GetWalk(hive,pos) calls=calls+1 return pos end
Pathing={GetClosestPoint=function(p) return p end}
for i=1,45 do
    local entity={GetId=function()return i end,GetTeamNumber=function()return 1 end,
        GetOrigin=function()return i end,GetClassName=function()return "target" end,
        GetIsAlive=function()return true end,isa=function()return false end}
    handles[i]=entity
    table.insert(i<=30 and buildings or players,entity)
end
""" + part("siegex/alien/Attack","local function eligible","-- The scouting Drifter:") + """
for tick=1,27 do
    local target,_,pending=GetNearestMarineTarget(tick*.1,nil)
    assert(calls==tick*5)
    if tick==1 then handles[1]={} end
    if tick<27 then assert(pending and not target) else assert(target==handles[2]) end
end
""")

lua.execute("""
Script={Load=function() end}
Server=true kSiegeConfig={maidCleanup=true}
function InitMixin() end
ientitylist=ipairs
local placed={}
local visits=0
Shared.GetEntity=function() return placed end
Shared.GetEntitiesWithClassname=function(class)
    assert(class=="FuncMaid")
    return {{worldToObjCoords=true,CheckPlacement=function(_,e) assert(e==placed) visits=visits+1 end}}
end
function placed:GetId() return 1 end
function placed:OnInitialized() end
""" + (root/"sg_MaidSignal.lua").read_text() + """
SiegeAddMaidSignal(placed)
placed:OnInitialized()
assert(visits==1)
""")

lua.execute("""
function Vector(x,y,z) return {x=x,y=y,z=z} end
Shared.GetTime=function() return 0 end
function PrecacheAsset(path) return path end
""" + (root/"siegex/water/Water.lua").read_text() + """
local pool={scale=Vector(20,10,4),motion=0,sumpFinish=0,action=0,
  GetOrigin=function()return Vector(0,0,0)end,
  sxAxes={xAxis=Vector(0,0,1),zAxis=Vector(-1,0,0)}}
W.pools[pool]=true
local height,calls=W.height,0
W.height=function(...) calls=calls+1 return height(...) end
""" + part("siegex/water/Impacts","local function crossing","-- Merge overlapping") + """
assert(not crossing(Vector(5,7,0),Vector(5,0,0)) and calls==0)
local where,source=crossing(Vector(0,7,4),Vector(0,0,4))
assert(source==pool and calls==1 and where.z==4)
assert(W.surface(Vector(0,2,4)) and not W.surface(Vector(4,2,0)))
pool.motion=1
assert(not W.surface(Vector(0,2,4)))
""")
print("Cyst quotas, 135 attack paths in 27 passes, ID reuse, front limit, FuncMaid and rotated water passed")

lua.execute("""
local clock,updates,scans=0,0,0
local drawn,layers,checkAt={},{},0
local marine={GetId=function()return 9 end}
Shared.GetTime=function() return clock end
Shared.GetEntity=function()return marine end
Shared.GetEntitiesWithClassname=function() scans=scans+1 return {marine} end
Client={GetLocalPlayer=function() return nil end}
local function SiegeNinjaGetIsCloaked() return true end
local function UpdateMarine(m) updates=updates+1 drawn[9]=m end
local function frame()
""" + part("siegex/Cloak","local localPlayer = Client.GetLocalPlayer()\n            local now=Shared.GetTime()","-- His own screen:") + """
end
for i=1,10 do frame() clock=clock+.009 end
assert(scans==1 and updates==10)
clock=.12 frame()
assert(scans==2 and updates==11)
""")

lua.execute("""
local function noop() end
local count,reset,impact=0
local W={active=function()return true end,override=noop,byId=noop,effect=noop}
local function point(x)
    return setmetatable({x=x,GetLengthSquared=function(p)return p.x*p.x end},
                        {__sub=function(a,b)return point(a.x-b.x)end})
end
GetRenderCameraCoords=function() return {origin=point(0)} end
Event={Hook=function(_,fn) reset=fn end}
Client.HookNetworkMessage=function(_,fn)impact=fn end
Client.CreateCinematic=function()
    count=count+1
    return {SetCinematic=noop,SetCoords=noop,SetRepeatStyle=noop}
end
Coords={GetTranslation=noop}
RenderScene={} Cinematic={} Shared.PlayWorldSound=noop
local sounds={"a"}
""" + part("siegex/water/Impacts","if Client then","if not Server then") + """
for i=1,20 do impact({point=point(i)}) end
assert(count==6)
reset()
for _,x in ipairs({61,50,40,2,2.1}) do impact({point=point(x)}) end
assert(count==8)
""")
print("Cloak discovery, continuous animation, water effect distance, merging and frame caps passed")
