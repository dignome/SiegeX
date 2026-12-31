"""The alien bot commander's own forward position on a map without one (alien/AutoFront.lua): a corridor from the hive (x 0) through the front door (x 100) to the marines (x 200)."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"
def world(**o):
    lua = LuaRuntime(); g = lua.globals(); g.shut, g.vent, g.wide, g.maid, g.siege, g.last = (o.get(k, d) for k, d in (("shut", True), ("vent", False), ("wide", 8), ("maid", -1000), ("siege", False), ("last", 210)))
    lua.execute("""V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
    function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end
    Server={} notes={} queries=0 now=0 round=1 mapn='sg_new' opened=false kTeam1Index,kTeam2Index,kFrontDoorType=1,2,0 kSiegeConfig={botAlienFrontMin=40,botAlienFrontSpot={}} Shared={GetMapName=function() return mapn end} function PointArray() return {} end
    local function floor(x,z) return x>=-20 and x<=last and math.abs(z)<=wide and not (shut and math.abs(x-100)<2) end
    Pathing={GetClosestPoint=function(p) if floor(p.x,p.z) and math.abs(p.y)<3 then return Vector(p.x,0,p.z+.002) end return p end,
      GetPathPoints=function(a,b,l) queries=queries+1 if shut and (a.x<100)~=(b.x<100) then return false end l[1]=a l[2]=b return true end}
    function GetLocationForPoint(p) return {GetName=function() return p.x<60 and 'Hive Room' or 'Hall' end} end
    A={blocked=function(p) return p.x>maid end,IsInArcRange=function() return siege end,onUpdate=function(f) tick=f end} if maid<0 then A.blocked=function() return false end end SiegeXAlienBots=A SiegeXBotDebug={note=function(_,t) notes[#notes+1]=t end}
    function GetGamerules() return {GetGameStartTime=function() return round end,GetFrontDoorsOpen=function() return opened end} end
    local function at(x,y,z,t) local p=Vector(x,y,z) return {type=t,GetOrigin=function() return p end,GetIsAlive=function() return true end,GetIsBuilt=function() return true end} end
    doors={at(100,1,0,0),at(180,1,0,1)} if vent then table.insert(doors,1,at(50,30,0,0)) end hives={at(0,2.5,0)} chairs={at(200,0,0)}
    function GetEntities() return doors end function GetEntitiesForTeam(c) return c=='Hive' and hives or chairs end
    function run(n) most=0 for i=1,n or 400 do local q=queries tick() most=math.max(most,queries-q) end return A.autoFront() end""")
    lua.execute((root / "siegex/alien/AutoFront.lua").read_text()); return lua
def spot(w): p = w.eval("run()"); return (p[1], p[3]) if p else None
w = world(); x, z = spot(w); assert 80 <= x <= 91 and abs(z) <= 5 and "works out its own forward position" in w.globals().notes[1], (x, z)
assert w.globals().most <= 5 and w.eval("queries") < 150                                                       # spread out
w.execute("local q=queries round=2 run(5) assert(A.autoFront() and queries==q)")                               # known from the round before
x, z = spot(world(vent=True)); assert 80 <= x <= 91                                                            # a door nobody can walk to
x, z = spot(world(shut=False)); assert x < 100                                                                 # a door that leaves the floor open: on the hives' side all the same
x, z = spot(world(maid=78)); assert 60 <= x <= 78                                                              # no infestation by the door: further back
x, z = spot(world(siege=True)); assert 80 <= x <= 91                                                           # nothing out of ARC range
w = world(); w.execute("opened=true"); assert spot(w) is None                                                  # too late
w = world(); w.execute("kSiegeConfig.botAlienFrontSpot.sg_new={1,2,3}"); assert spot(w) is None and w.eval("queries") == 0      # the map has one
w = world(); w.execute("doors={}"); assert spot(w) is None and "no front doors" in w.globals().notes[1]
f = (root / "siegex/alien/Front.lua").read_text(); assert "botAlienFrontSpot[Shared.GetMapName()] or A.autoFront and A.autoFront()" in f and '"AutoFront"' in (root / "siegex/AlienBots.lua").read_text()
# What !sxset map.alienFront refuses and what it only tells him (Front.lua).
w = world(maid=150); w.execute("function GetEnemyTeamNumber(t) return 3-t end hives[1].GetId=function() return 9 end"); w.globals().front = f; w.execute("assert(loadstring(front))()")
w.execute("""local P,N=A.frontProblem,A.frontNotes assert(P(Vector(85,0,0))==nil,P(Vector(85,0,0))) assert(P(Vector(85,20,0)):find('no floor') and P(Vector(85,0,40)):find('no floor'))
assert(P(Vector(120,0,0)):find("marines' side")) assert(P(Vector(160,0,0)):find('no infestation')) assert(#N(Vector(85,0,0))==0 and N(Vector(20,0,0))[1]:find('only 20 m from a hive'))
opened=true shut=false assert(P(Vector(120,0,0))==nil) assert(N(Vector(120,0,0))[1]:find('doors are open'))""")
print("Automatic alien front passed")
