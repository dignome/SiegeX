"""BuildRoom.lua in the server: the floor is walked a part each tick, the old one stays in use meanwhile, and no answer is kept for long."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
code = (Path(__file__).resolve().parents[1] / "output/lua/siegex/BuildRoom.lua").read_text()
def world(passes=False):
    lua = LuaRuntime()
    lua.execute("""V={} V.__index=V function Vector(x,y,z) if type(x)=='table' then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end
V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end
now=10 kTeam1Index=1 built={} kSiegeConfig={} Server=true Script={Load=function() end} said={} Shared={GetTime=function() return now end,GetMapName=function() return 'x' end,Message=function(m) said[#said+1]=m end}
Event={Hook=function(_,f) tick=f end}
kTechId={ArmsLab=1,Armory=2,CommandStation=3,RoboticsFactory=4,InfantryPortal=5} started=true function GetGamerules() return {GetGameStarted=function() return started end} end kTechDataObstacleRadius='r' function LookupTechData(_,k,d) return k=='r' and 1 or d end
function EnumToString(_,v) return v end function GetEntitiesWithMixinForTeam() return built end function GetEntitiesWithinRange() return {} end function GetEntitiesForTeam() return {} end
portals={} function GetEntitiesForTeamWithinRange(c,_,p,r) local l={} if c=='InfantryPortal' then for _,o in ipairs(portals) do if (o-p):GetLength()<=r then l[#l+1]=o end end end return l end
function building(x,z) local id=#built+1 built[id]={GetId=function() return x*1000+z end,GetTechId=function() return 'Armory' end,GetIsAlive=function() return true end,GetOrigin=function() return Vector(x,0,z) end} end
q,most,searches=0,0,0 hall=function(x,z) return true end
Pathing={GetClosestPoint=function(p) q=q+1 if broken then error('mesh') end return hall(p.x,p.z) and Vector(p.x,0,p.z) or Vector(p) end}
spot=Vector(9,0,3) GetRandomBuildPosition=function() searches=searches+1 return spot end
function ticks(n) for i=1,n do now=now+1/30 q=0 tick() most=math.max(most,q) end end
SiegeXLifetime={round=1} at=Vector(0,0,0) function ask(t) return GetRandomBuildPosition(kTechId[t or 'ArmsLab'],at,15) end""")
    if passes: lua.execute("""checked={} SiegeXFieldBots={passes=function(near,range,n) local late=false for _,e in ipairs(built) do
      if not checked[e] then if n>0 then n=n-1 checked[e]=true looked=(looked or 0)+1 inTick=(inTick or 0)+1 else late=true end end end return {},late end}""")
    lua.execute("building(5,5) building(-8,2) building(20,20)"); lua.execute(code)
    return lua

# An open hall: no answer at first, a small part each tick, then an answer. No tick does the whole walk.
lua = world()
lua.execute("""q=0 assert(ask()==nil and q<=3 and SiegeXFloorReady(at)==false and SiegeXCutOff(spot,1.5,at)==nil and searches==0)
local n=0 while not SiegeXFloorReady(at) do ticks(1) n=n+1 assert(n<200) end
assert(n>20 and n<120,n) assert(most<=310,most) assert(ask()==spot or ask().x==9) assert(SiegeXCutOff(spot,1.5,at)<=6) walk=n""")
# A minute later, and when a building is lost: walked again in the background, answers go on at once.
lua.execute("""for _,why in ipairs({'old','lost'}) do
 now=now+(why=='old' and 61 or 11) if why=='lost' then table.remove(built) end
 for i=1,walk+5 do local p=ask() assert(p and p.x==9,why) ticks(1) end assert(most<=310,most) end
-- Losing one after the other does not walk without end: not twice in ten seconds.
building(12,12) building(14,14) ask() ticks(5) most=0 table.remove(built) ask() ticks(3) assert(most<=3,most)""")
# A new building counts at once; one that plugs a passage is refused.
lua = world(); lua.execute("""built={} hall=function(x,z) return math.abs(z)<6 and (x>-13.5 and x<-1.5 or x>1.5 and x<13.5) or math.abs(x)<=1.5 and math.abs(z)<1.5 end at=Vector(-6,0,0)
ask() ticks(60) assert(SiegeXCutOff(Vector(0,0,0),1.6,at)>100 and SiegeXCutOff(Vector(-9,0,2),1.6,at)==0)
-- Nothing found is remembered for a moment only: the place that comes free is taken.
spot=nil now=now+2 searches=0 assert(ask()==nil) local first=searches assert(first==16) for i=1,3 do now=now+.4 assert(ask()==nil) end assert(searches==first)
spot=Vector(-9,0,2) now=now+.4 assert(ask().x==-9)""")
# Asked for five places in one tick: two are looked at, the rest come in turn, and a player is never put off.
lua = world(); lua.execute("""local far={} for i=1,5 do far[i]=Vector(i*100,0,0) GetRandomBuildPosition(kTechId.ArmsLab,far[i],15) end ticks(900) for i=1,5 do assert(SiegeXFloorReady(far[i]),i) end
spot=nil local seen,all={},0 now=now+20 for round=1,3 do now=now+2 local n=0 for i=1,5 do local before=searches GetRandomBuildPosition(kTechId.ArmsLab,far[i],15) if searches>before then n=n+1 if not seen[i] then seen[i]=true all=all+1 end end end assert(n<=2,n) end assert(all==5,all)
now=now+20 for i=1,5 do SiegeXFloorReady(far[i]) end ticks(900) spot=Vector(9,0,3) for i=1,5 do assert(SiegeXBuildPositionNow(kTechId.ArmsLab,far[i],15),i) end""")
# One slow search a tick, whatever it is for, and still every place gets its turn.
lua = world(); lua.execute("""local real=0 Shared.GetSystemTimeReal=function() real=real+.008 return real end local far={} for i=1,3 do far[i]=Vector(i*100,0,0) GetRandomBuildPosition(kTechId.ArmsLab,far[i],15) end ticks(900)
spot=nil now=now+20 local seen,all={},0 for round=1,6 do now=now+1.6 local n=0 for i=1,3 do local before=searches GetRandomBuildPosition(kTechId.ArmsLab,far[i],15) if searches>before then n=n+1 if not seen[i] then seen[i]=true all=all+1 end end end assert(n<=1,n) end assert(all==3,all)""")
# A player does not wait, and a round starts with new floors.
lua = world(); lua.execute("""assert(SiegeXBuildPositionNow(kTechId.Armory,at,4).x==9 and ask('Armory')==nil) ticks(200) assert(ask('Armory'))
SiegeXLifetime.round=2 now=now+3 assert(ask('Armory')==nil) ticks(200) assert(ask('Armory') and #said==0)""")
# An error or a walk that never ends: said once, buildings are placed without the look at the floor.
lua = world(); lua.execute("""ask() broken=true ticks(3) assert(#said==1 and said[1]:find('mesh')) broken=false assert(ask().x==9 and SiegeXCutOff(spot,1.5,at)==0) ticks(20) assert(#said==1)
now=now+31 ask() ticks(200) assert(SiegeXCutOff(spot,1.5,at)<=6 and #said==1)""")
lua = world(); lua.execute("ask() now=now+9 assert(ask().x==9)")
# The gaps past buildings: a few each tick too, also for those built later.
lua = world(True); lua.execute("""for i=1,40 do building(-25+i,-20) end ask() local top=0 for i=1,200 do inTick=0 ticks(1) top=math.max(top,inTick) end
assert(SiegeXFloorReady(at) and looked==43 and top<=2,top) building(3,-9) now=now+2 assert(ask()) inTick=0 ticks(5) assert(looked==44) now=now+2 assert(ask()) ticks(5) assert(looked==44)""")
# The first portals of a round: a place at once, asked from two metres up, each its own, also where all would cut the base.
lua = world(); lua.execute("""started=false local n=0 local spots={Vector(3,0,3),Vector(-3,0,3)} GetSpot=nil
local function portal() spot=spots[n%2+1] n=n+1 return GetRandomBuildPosition(kTechId.InfantryPortal,Vector(0,2,0),5) end
local a,b=portal(),portal() assert(a and b and a.x~=b.x and #said==0)
q=0 assert(SiegeXFloorReady(at) and q<=3) spot=Vector(9,0,3) assert(ask() and SiegeXCutOff(spot,1.5,at)<=6)
started=true spot=Vector(3,0,-3) now=now+2 assert(GetRandomBuildPosition(kTechId.InfantryPortal,at,5))""")
lua = world(); lua.execute("""started=false built={} hall=function(x,z) return math.abs(z)<6 and (x>-13.5 and x<-1.5 or x>1.5 and x<13.5) or math.abs(x)<=1.5 and math.abs(z)<1.5 end
spot=Vector(0,0,0) assert(GetRandomBuildPosition(kTechId.InfantryPortal,Vector(-3,2,0),5)) broken=true SiegeXLifetime.round=2""")
# The game adds portals during a round: at once with the floor unknown, never two on one spot, none on top of another.
lua = world(); lua.execute("""local n,places=0,{Vector(3,0,3),Vector(3,0,4),Vector(-3,0,3),Vector(3,0,-3)}
local stock=function() n=n+1 return places[(n-1)%4+1] end
local function add() local p=GetRandomBuildPosition(kTechId.InfantryPortal,at,5) if p then portals[#portals+1]=p end return p end
-- the test's own pick, moving on with every question
local mt={__index=function(_,k) if k=='spot' then return stock() end end} spot=nil setmetatable(_G,mt)
for i=1,3 do assert(add(),i) end assert(#portals==3 and not SiegeXFloorReady(at))
for i=1,3 do for j=i+1,3 do assert((portals[i]-portals[j]):GetLength()>3) end end
assert(add()==nil)                                     -- no room for a fourth here: none rather than one inside another
ticks(200) table.remove(portals,1) local p=add() assert(p and p.x==3 and p.z>=3)      -- a place that came free, at once
-- A bot that only looks gets the same answer again within the second, till a portal stands there.
portals={} now=now+2 local a=GetRandomBuildPosition(kTechId.InfantryPortal,at,5) now=now+.5 local b=GetRandomBuildPosition(kTechId.InfantryPortal,at,5)
assert(a.x==b.x and a.z==b.z) portals={b} now=now+.1 local c=GetRandomBuildPosition(kTechId.InfantryPortal,at,5) assert((c-b):GetLength()>3)
setmetatable(_G,nil)""")
lua = world(); lua.execute("started=false local real=GetEntitiesWithMixinForTeam GetEntitiesWithMixinForTeam=function() error('early') end assert(GetRandomBuildPosition(kTechId.InfantryPortal,at,5) and #said==1)")
# Every place parts a big floor: a search walks the whole floor for a few of them only. The first portals: for all.
lua = world(); lua.execute("""hall=function(x,z) return math.abs(x-6)>0.9 or math.abs(z)<1.5 end spot=Vector(6,0,0) while SiegeXFloorReady(at)==nil do ticks(1) end ticks(200)
assert(SiegeXCutOff(spot,1.5,at)>100) local function time(f) local a=os.clock() f() return os.clock()-a end local one=1e9 for i=1,20 do one=math.min(one,time(function() SiegeXCutOff(spot,1.5,at) end)) end
local all=1e9 for i=1,10 do now=now+2 all=math.min(all,time(function() assert(ask()==nil) end)) end assert(all<one*8,all/one) assert(SiegeXCutOff(spot,1.5,at)>100 and SiegeXCutOff(spot,1.5,at)<math.huge)
started=false assert(ask('InfantryPortal').x==6)""")
print("Floor walk: spread over ticks, old floor in use, short memory for no place, players, new round, errors and gaps passed")
# A free portal stands on the floor, whichever way the game brings it down there: the standard game's own code and TEH's.
import re, sys
if len(sys.argv) > 2:
    for name, folder in (("standard", sys.argv[1]), ("TEH", sys.argv[2])):
        text = (Path(folder) / "MarineTeam.lua").read_text(encoding="utf-8-sig", errors="replace").replace("\r\n", "\n")
        helper = re.search(r"^local function FindRandomInfantryPortalSpawn.*?^end\b", text, re.M | re.S)
        spawn = (helper.group() if helper else "") + "\n" + re.search(r"^function MarineTeam:SpawnInfantryPortal.*?^end\b", text, re.M | re.S).group()
        for floor in (0, 22.772):
            for fixed in (False, True):
                lua = world()
                lua.execute("FLOOR=%s started=false spot=Vector(3,FLOOR+1,3) CollisionRep={} PhysicsMask={} EntityFilterAll=function() end" % floor + """
kInfantryPortalAttachRange=10 takenInfantryPortalPoints={} kInfantryPortalMinSpacing=3 Server={infantryPortalSpawnPoints={}} InfantryPortal={} SetRandomOrientation=function() end
Pathing={GetClosestPoint=function(p) return Vector(p.x,FLOOR,p.z) end}
Shared.TraceRay=function(a,b) if a.y>FLOOR and b.y<FLOOR then return {fraction=(a.y-FLOOR)/(a.y-b.y),endPoint=Vector(a.x,FLOOR,a.z),normal={y=1}} end return {fraction=1,normal={y=1}} end
V.GetLengthSquared=function(s) return s.x^2+s.y^2+s.z^2 end CreateEntity=function(_,p) placed=p return {SetConstructionComplete=function() end} end
MarineTeam={spawnedInfantryPortal=0,GetTeamNumber=function() return 1 end} kPortalPoint={GetOrigin=function() return Vector(0,FLOOR,0) end}""")
                if not fixed: lua.execute("GetRandomBuildPosition=function() return Vector(spot) end")
                lua.execute(spawn); lua.execute("MarineTeam:SpawnInfantryPortal(kPortalPoint)")
                off = lua.eval("placed.y-FLOOR")
                want = 0.4 if name == "TEH" and not fixed else 0
                assert abs(off - want) < 1e-6, (name, fixed, off)
        print("Free portals on the floor,", name, "passed")
