"""Bot alien commander: cysts for resource nodes that lie together (Resource Mine on sg_isolation, twelve nodes).
A model of the game's own rules: a new cyst kills every other within 7 m, builds itself in 6.7 s and grows 0.6 m a second.
An optional argument is another Basics.lua, to compare."""
import sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"
basics = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "siegex/alien/Basics.lua"
MINE = [(-146.3, 91.8), (-146.3, 96.7), (-143.1, 91.8), (-143.1, 96.7), (-139.8, 91.8), (-139.8, 96.7),
        (-132.5, 78.0), (-132.5, 81.3), (-132.5, 84.5), (-127.6, 78.0), (-127.6, 81.3), (-127.6, 84.5)]
SETS = {"Resource Mine": MINE, "one row of ten": [(-140 + 3.3 * i, 90) for i in range(10)], "a pair": [(-133.3, 149.6), (-130, 149.6)],
        "one alone": [(-125.2, 175.6)]}
def play(nodes, noshare=False):
    lua = LuaRuntime()
    lua.execute((root / "sg_Config.lua").read_text(encoding="utf-8-sig"))
    lua.execute("""
local mt={} mt.__index=mt
function Vector(x,y,z) if type(x)=='table' then x,y,z=x.x,x.y,x.z end return setmetatable({x=x,y=y,z=z},mt) end
mt.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
mt.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
mt.__mul=function(a,s) return Vector(a.x*s,a.y*s,a.z*s) end
function mt:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end
function mt:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end
yes=function() return true end no=function() return false end
Server={} now=0 laid=0 res=200 kTeam1Index,kTeam2Index=1,2 kCystRedeployRange=7 kInfestationRadius=7.5 kCystCost=1 kHarvesterCost=8
kTechId={Harvester='h',Hive='v'} function LookupTechData(_,_,d) return d end
Shared={GetTime=function() return now end,Message=function(t) if t:find('retrying') then error(t) end end} ientitylist=ipairs
world={ResourcePoint={},Cyst={},Hive={},Harvester={},TechPoint={},Player={}}
function Shared.GetEntitiesWithClassname(c) return world[c] end
function GetEntitiesForTeam(c) return world[c] end
function GetEntitiesForTeamWithinRange(c,_,pos,r) local f={} for _,e in ipairs(world[c]) do if (e.pos-pos):GetLength()<=r then f[#f+1]=e end end return f end
function GetEnemyTeamNumber(n) return 3-n end
function GetLocationForPoint() return {GetName=function() return 'Resource Mine' end} end
PointArray=function() return {} end
Pathing={GetClosestPoint=function(p) return Vector(p.x,16.3,p.z) end,GetPathPoints=function(a,b,l) l[1]=Vector(b) return true end}
local id=0
function ent(c,x,y,z) id=id+1 local me,e=id,{pos=Vector(x,y,z),GetIsAlive=yes,GetIsBuilt=yes}
 e.GetOrigin=function(s) return s.pos end e.GetId=function() return me end table.insert(world[c],e) return e end
local function radius(c) return math.max(0,math.min(7.5,(now-c.born-6.67)*.6)) end
function GetIsPointOnInfestation(p)
 if (p-world.Hive[1].pos):GetLengthXZ()<15 then return true end
 for _,c in ipairs(world.Cyst) do if (c.pos-p):GetLengthXZ()<radius(c) then return true end end return false end
com={BuildCystChain=function(_,pos) for i=#world.Cyst,1,-1 do if (world.Cyst[i].pos-pos):GetLength()<=7 then table.remove(world.Cyst,i) end end
 local c=ent('Cyst',pos.x,pos.y,pos.z) c.born=now c.GetIsConnected=yes c.GetIsBuilt=function(s) return now-s.born>=6.67 end
 c.GetCurrentInfestationRadius=radius c.GetInfestationMaxRadius=function() return 7.5 end laid=laid+1 res=res-1 return true end}
brain={ExecuteTechId=function(_,_,tech,pos) if tech~='h' then return end for _,p in ipairs(world.ResourcePoint) do if (p.pos-pos):GetLength()<.1 then p.taken=true ent('Harvester',pos.x,pos.y,pos.z) res=res-8 end end end}
tree={GetTechNode=function(_,t) return {GetAvailable=function() return t=='h' end} end}
team={GetTeamNumber=function() return 2 end,GetTechTree=function() return tree end,GetTeamResources=function() return res end}
function GetGamerules() return {GetGameStarted=yes,GetTeam2=function() return team end,GetGameStartTime=function() return 0 end} end
SiegeXBotPhase=function() return false,false,false end
ent('Hive',-113,18.8,107.3)
SiegeXAlienBots={commander=function() return com,brain end,practice=no,blocked=no,blockedChain=no,onUpdate=function(f) tick=f end,
 cystProbe=function(_,p) return {p},world.Hive[1],false end}
""")
    lua.globals().add = lambda x, z: lua.eval("function(x,z) local p=ent('ResourcePoint',x,16.3,z) p.GetAttached=function(s) return s.taken end end")(x, z)
    for x, z in nodes: lua.globals().add(x, z)
    if noshare:         # something stands in the middle: only spots by the nodes themselves
        lua.execute("local f=Pathing.GetClosestPoint Pathing.GetClosestPoint=function(p) local k=0 for _,n in ipairs(world.ResourcePoint) do local d=(n.pos-p):GetLengthXZ() if d>1.2 and d<3.6 then k=k+1 end end if k>1 then return p end return f(p) end")
    lua.execute(basics.read_text(encoding="utf-8-sig"))
    lua.execute("function run(t) while now<t do now=now+.1 tick() end end full=nil "
                "for t=1,240 do run(t) if not full and #world.Harvester==#world.ResourcePoint then full=t end if t%30==0 then res=res+100 end end "
                "bare=0 for _,h in ipairs(world.Harvester) do if not GetIsPointOnInfestation(h.pos) then bare=bare+1 end end")
    g = lua.globals()
    return len(g.world.Harvester), g.full, g.laid, g.bare
bad = []
for name, nodes in SETS.items():
    for noshare in (False, True):
        got, full, laid, bare = play(nodes, noshare)
        print(f"{name}{', middle not free' if noshare else ''}: {got} of {len(nodes)} harvesters, all after {full} s, {laid} cysts laid, {bare} harvesters off infestation at the end")
        if got < len(nodes) or bare or full > 70: bad.append((name, noshare))
if len(sys.argv) < 2: assert not bad, bad; print("Cysts for nodes that lie together passed")
