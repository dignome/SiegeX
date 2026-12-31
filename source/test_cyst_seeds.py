"""A Gorge looks for the next cyst towards a free node (field/CystSeeds.lua) a few cysts at a time, with TEH's own B.CystPoint. Argument: TEH lua folder."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"
teh = (Path(sys.argv[1]) / "CNBalance/OriginGorgeBuilder.lua").read_text(encoding="utf-8", errors="replace").replace("\r", "")
stock = re.search(r"^function B\.CystPoint.*?^end\b", teh, re.S | re.M).group()
def world(fixed):
    l = LuaRuntime(); l.globals().stock = stock; l.globals().fix = (root / "siegex/field/CystSeeds.lua").read_text()
    l.execute("""V={} V.__index=V function Vector(x,y,z)return setmetatable({x=x,y=y,z=z},V)end V.__add=function(a,b)return Vector(a.x+b.x,a.y+b.y,a.z+b.z)end V.__sub=function(a,b)return Vector(a.x-b.x,a.y-b.y,a.z-b.z)end
    V.__mul=function(a,s)return Vector(a.x*s,a.y*s,a.z*s)end function V:GetLength()return math.sqrt(self.x^2+self.y^2+self.z^2)end
    Server=true now=100 Shared={GetTime=function()return now end} PointArray=function()return {}end asked=0 most=0 good=-1
    Pathing={GetPathPoints=function(a,b,p)asked=asked+1 p[1]=b return true end}
    seeds={} for i=1,110 do local s={i=i,pos=Vector(-i*5-50,0,0)} function s:GetOrigin()return self.pos end function s:GetIsBuilt()return true end s.GetIsActuallyConnected=s.GetIsBuilt function s:GetCystParentRange()return 10 end seeds[i]=s end
    node={GetOrigin=function()return Vector(0,0,0)end,GetId=function()return 5 end} player={GetTeam=function()return {IsOriginForm=function()return false end}end,GetTeamNumber=function()return 2 end}""")
    l.execute("""loadstring("local up=nil B={} OriginGorgeBuilder=B local function Entities()local t={} for i,s in ipairs(seeds) do t[i]=s end return t end local function Distance(a,b)return (a-b):GetLength()end local function Ground(_,p)return p end local function NearCount()return 0 end local function GetPointBlocksAttachEntities()return false end local function GetCystParentFromPoint(p)return good>0 and math.abs(p.x-seeds[good].pos.x)<11 or nil end "..stock)()""")
    if fixed: l.execute("loadstring(fix)()")
    l.execute("function think(n) for i=1,n do now=now+1 asked=0 local p=B.CystPoint(player,node) most=math.max(most,asked) if p then return p,i end end end native=Pathing.GetPathPoints")
    return l
l = world(False); l.execute("think(1) assert(asked==110,asked)")
l = world(True); l.execute("think(10) assert(most==12,most) think(1) assert(asked==0,asked) think(8) assert(asked>0 or most==12) assert(Pathing.GetPathPoints==native)")
# The cyst that leads on is found, near or far down the list, and at the same place as without the limit.
for good in (1, 40, 105):
    want = world(False); want.execute("good=%d a=think(1)" % good); l = world(True); l.execute("good=%d a,b=think(12)" % good)
    assert abs(l.eval("a.x") - want.eval("a.x")) < 12 and l.eval("most") <= 12, good
print("Cyst seeds: at most 12 paths a call, every cyst gets its turn: passed")
