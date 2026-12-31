"""Builders behind another building (sg_descent, 2026-12-30: the starting Shield Generator before the Observatory). No arguments."""
from pathlib import Path
here = Path(__file__).resolve().parent
code = (here.parent / "output/lua/siegex/MarineBots.lua").read_text(encoding="utf-8")
base = (here / "test_front_portals.py").read_text().split('lua.execute("""\nnearestStub')[0].replace("__file__", repr(str(here / "x"))).split('lua.execute("""\nkSiegeConfig.botMarineMAC=false')[0]
SCENE = """
kSiegeConfig.botMarineMAC=true kSiegeConfig.botMarineFront=false kSiegeConfig.botMarineNodes=false kSiegeConfig.botMarineLog=true map="sg_test" said={} Shared.Message=function(t) said[#said+1]=t end
CollisionRep={} PhysicsMask={} EntityFilterOneAndIsa=function() return function() return false end end HasMixin=function(e,n) return n=="Construct" and e.size~=nil and not e.wall end kPlayerUseRange=2 kTechDataObstacleRadius="hole"
-- As it was: Observatory, Shield Generator and Robotics Factory, round bodies on a flat floor.
discs={} local function body(c,x,z,hole,size) local e=new(c,x) e.pos=Vector(x,0,z) e.hole,e.size=hole,size e.done=0 e.need=8 e.unbuilt=true
 e.GetTeamNumber=function() return 1 end e.GetTechId=function() return c end e.GetIsBuilt=function(o) return o.done>=o.need end e.GetBuiltFraction=function(o) return o.done/o.need end e.GetCanConstruct=function(o) return not o:GetIsBuilt() end
 e.GetEngagementPoint=function(o) return o.pos+Vector(0,.8,0) end e.Construct=function(o,s,p) o.done=o.done+s o.by=(o.by or 0)+1 far=(p.pos-o.pos):GetLength() end discs[#discs+1]=e return e end
world.Observatory={} world.Armory={} obs=body("Observatory",55.65,46.77,.65,.6) shield=body("ShieldGenerator",54,45.65,1.1,.8) shield.done=99
function LookupTechData(id,k,d) if k=="hole" then return id=="Observatory" and .65 or id=="RoboticsFactory" and 2.1 or d end return 0 end
team.startTechPoint.pos=Vector(55.75,0,42.62) com.GetTeamResources=function() return 0 end team.GetTeamResources=com.GetTeamResources
function Shared.TraceRay(a,b,_,_,skip) for i=0,400 do local t=i/400 local p=Vector(a.x+(b.x-a.x)*t,a.y+(b.y-a.y)*t,a.z+(b.z-a.z)*t) if p.y<2.2 then for _,e in ipairs(discs) do if (p-e.pos):GetLengthXZ()<e.size and not skip(e) then return {entity=e,endPoint=p,fraction=t} end end end end return {fraction=1,endPoint=b} end
Pathing.GetClosestPoint=function(v) for _,e in ipairs(discs) do local d=Vector(v.x-e.pos.x,0,v.z-e.pos.z) local n=d:GetLength() if n<e.size+.25 then local k=(e.size+.3)/math.max(n,.01) return Vector(e.pos.x+d.x*k,0,e.pos.z+d.z*k) end end return Vector(v.x,0,v.z) end
Pathing.GetPathPoints=function(a,b,points) points[1]=b return not shut end
function man(x,z) local m=new("Marine",#(world.Marine or {})+900) m.pos=Vector(x,0,z) m.GetEyePos=function(o) return o.pos+Vector(0,1.7,0) end m.GetControllingBot=function() return nil end m.GetResources=function() return 100 end m.GetTeamNumber=function() return 1 end m.GetHealthScalar=function() return 1 end return m end
world.Marine={} function GetEntitiesWithMixinForTeam() return discs end
-- The bot goes where the dispatcher sends it, one second at a time, and never builds by itself.
function run(n) for i=1,n do now=now+1 tick() if not stuck then for _,m in ipairs(world.Marine) do if m.sxApproach then m.pos=Vector(m.sxApproach) end end end end end
function heard(t) for _,s in ipairs(said) do if s:find(t,1,true) then return s end end end"""
def world(extra=""):
    ns = {}; exec(base, ns); l = ns["lua"]; l.execute(SCENE + "\n" + extra); l.execute(code); return l
CHECK = " for _,s in ipairs(said) do assert(not s:find('.lua',1,true),s) end"
# Behind the Shield Generator: he is sent round it and builds at normal reach, a second's work each second.
l = world(); l.execute("""man(52.9,45.4) now=60 run(6) assert(obs.done>=1,obs.done) assert(far<2.7) local d=obs.done run(3) assert(obs.done==d+3,obs.done-d) run(5) assert(obs:GetIsBuilt()) assert(not heard("cannot get at"))""" + CHECK)
# No way to any side: after twelve seconds he builds from where he is, but only right beside it.
l = world(); l.execute("""man(52.9,45.4) stuck=true now=60 run(9) assert(obs.done==0) run(15) assert(obs:GetIsBuilt(),obs.done) assert(heard("cannot get at the Observatory") and heard("a ShieldGenerator is in the way"),said[#said])""" + CHECK)
l = world(); l.execute("""man(51.9,45.0) stuck=true now=60 run(25) assert(obs.done==0)""" + CHECK)
# A wall or a shut door between them, in place of a building of their own: never.
l = world(); l.execute("""shield.wall=true man(52.9,45.4) stuck=true now=60 run(60) assert(obs.done==0,obs.done) assert(not heard("cannot get at"))""" + CHECK)
# He builds by himself: no help on top.
l = world(); l.execute("""man(55.65,48.2) now=60 for i=1,6 do obs.done=obs.done+1 now=now+1 tick() end assert(obs.by==nil,obs.by)""" + CHECK)
# The first Robotics Factory comes before the rest of the base, a second one does not.
l = world("fac=body('RoboticsFactory',52.27,48.62,2.1,1.8) "); l.execute("""man(52.3,51.5) man(50,51) run(1) for _,m in ipairs(world.Marine) do assert(m.order and m.order:GetParam()==fac:GetId(),"factory first") end""" + CHECK)
l = world("fac=body('RoboticsFactory',52.27,48.62,2.1,1.8) old=body('RoboticsFactory',40,30,2.1,1.8) old.done=99 "); l.execute("""man(52.3,51.5) run(1) assert(world.Marine[1].order:GetParam()==obs:GetId())""" + CHECK)
# From the front to the base: too far on foot, but a linked gate stands by him and its other end by the building.
FAR = """man(300,45) far1=new("PhaseGate",701) far1.pos=Vector(305,0,45) far1.linked=%s far1.GetIsAlive=function() return true end far1.GetIsBuilt=far1.GetIsAlive far1.GetBuiltFraction=function() return 1 end far1.destinationEndpoint=Vector(%d,0,45) world.PhaseGate={far1} run(3) local m=world.Marine[1] assert((m.order and m.order:GetParam()==obs:GetId() or false)==%s,tostring(m.order)) %s"""
for linked, end, goes, more in (("true", 60, "true", ""), ("false", 60, "false", ""), ("true", 200, "false", "")):
    l = world(); l.execute(("now=60 stuck=true " + FAR % (linked, end, goes, more)) + CHECK)
print("Blocked builders and the first Robotics Factory passed")
