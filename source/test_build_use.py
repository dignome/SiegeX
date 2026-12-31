"""Marine bots in reach of a building use it (field/BuildUse.lua). Runs TEH's own code for build orders. Argument: TEH lua folder."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"
teh = (Path(sys.argv[1]) / "ENFixes/MarineBrain_Data.lua").read_text(encoding="utf-8", errors="replace")
def cut(start, end=r"^end\b"): return re.search(start + r".*?" + end, teh, re.S | re.M).group()
CODE = "\n".join(["local kDefaultUseRange = 1.35 local kMoveUseRange = 1.05 local kMarineDefaultUsePositions={Vector(1.05,0,0)} local kMarinePowerPointUsePositions=kMarineDefaultUsePositions",
    cut(r"^local function PerformMoveToUsePosition"), cut(r"^local function PerformUse\("), cut(r"^local function GetIsUseOrder"),
    cut(r"^local kExecFollowOrder"), "exec=kExecFollowOrder"])
def world(fixed, size, start, extra=""):
    l = LuaRuntime(); l.globals().code = CODE; l.globals().fix = (root / "siegex/field/BuildUse.lua").read_text(); l.globals().size = size; l.globals().start = start
    l.execute("""
    V={} V.__index=V function Vector(x,y,z) if type(x)=='table' then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end
    V.__add=function(a,b)return Vector(a.x+b.x,a.y+b.y,a.z+b.z)end V.__sub=function(a,b)return Vector(a.x-b.x,a.y-b.y,a.z-b.z)end
    function V:GetLength()return math.sqrt(self.x^2+self.y^2+self.z^2)end function V:GetLengthXZ()return math.sqrt(self.x^2+self.z^2)end
    PROFILE=function()end Server=true kSiegeConfig={} now=0 said={} notes={} CollisionRep={} PhysicsMask={} EntityFilterOneAndIsa=function()end kPlayerUseRange=2
    kTechId={Attack=1,Construct=2,AutoConstruct=3,Build=4,Weld=5,AutoWeld=6,Move=7} Move={Use=1,PrimaryAttack=2,MovementModifier=4}
    AddMoveCommand=function(c,m)return bit.bor(c,m)end RemoveMoveCommand=function(c,m)return bit.band(c,bit.bnot(m))end
    Shared={GetTime=function()return now end,Message=function(t)said[#said+1]=t end,GetEntity=function()return site end}
    site={pos=Vector(0,0,0),half=size,tall=tall or 1.2,done=0} function site:GetOrigin()return Vector(self.pos)end function site:GetEngagementPoint()return Vector(0,self.tall/2,0)end
    function site:GetIsBuilt()return self.done>=1 end function site:GetBuiltFraction()return self.done end function site:GetCanConstruct()return true end function site:GetId()return 7 end
    function site:GetClassName()return 'Sentry' end function site:isa()return false end function site:GetCoords()return {TransformVector=function(_,v)return v end}end
    man={pos=Vector(start,0,0),weapon='Rifle'} function man:GetOrigin()return Vector(self.pos)end function man:GetEyePos()return self.pos+Vector(0,1.7,0)end function man:isa(c)return c=='Marine'end
    function man:GetCurrentOrder()return order end function man:GetIsInCombat()return fight end function man:GetName()return 'Rex'end function man:GetActiveWeapon()return {GetClassName=function()return self.weapon end}end
    -- A box on the floor and, if set, a wall in front of it.
    local wall={GetClassName=function()return 'PhaseGate' end}
    function ray(a,b,far) local d=b-a if far then d=Vector(d.x*20,d.y*20,d.z*20) end for i=0,4000 do local t=i/4000 local p=a+Vector(d.x*t,d.y*t,d.z*t)
      if blocked and math.abs(p.x-1.2)<.05 and p.y<blocked then return {entity=wall,endPoint=p} end
      if math.abs(p.x)<=site.half and math.abs(p.z)<=site.half and p.y>=0 and p.y<=site.tall then return {entity=site,endPoint=p} end if p.y<0 then break end end return {endPoint=b} end
    function Shared.TraceRay(a,b)return ray(a,b)end
    function GetBotWalkDistance(a,b) return ((a.GetOrigin and a:GetOrigin() or a)-b:GetOrigin()):GetLength()end
    function GetDistanceToTouch(a,b)return math.max(0,GetBotWalkDistance(a,b)-site.half*math.sqrt(2))end
    motion={} function motion:SetDesiredMoveTarget(p)self.go=p end function motion:SetDesiredViewTarget(p)self.look=p end
    bot={GetMotion=function()return motion end,GetBotCanSeeTarget=function()return true end}
    function PerformMove(_,p,b)b:GetMotion():SetDesiredMoveTarget(p)end
    brain={teamBrain={UnassignPlayer=function()end,AssignPlayerToEntity=function()end}} math.random=function()return 1 end
    order={GetType=function()return 2 end,GetParam=function()return 7 end} function man:GetTeamNumber()return 1 end function GetEntitiesForTeamWithinRange()return {} end
    SiegeXFieldBots={walker=function()return true end,note=function(t)notes[#notes+1]=t end}
    loadstring(code)()
    kMarineBrainObjectiveActions={function()return {name='FollowOrders',weight=1,order=order,perform=exec}end}
    kMarineBrainActions={} """ + extra)
    if fixed: l.execute("loadstring(fix)()")
    # The dispatcher's place to walk to, put on top as MarineBots.lua does (preferBuildOrders).
    l.execute("""
    local inner=kMarineBrainObjectiveActions[1] kMarineBrainObjectiveActions[1]=function(...) local a=inner(...) local f=a.perform a.perform=function(m,b,br,p,c) f(m,b,br,p,c)
      if p.sxApproach and now<p.sxUntil then b:GetMotion():SetDesiredMoveTarget(p.sxApproach) b:GetMotion():SetDesiredViewTarget(site:GetEngagementPoint()) end end return a end
    -- 60 ticks a second, six decisions. As PlayerBot:GenerateMove: with a place to walk to the view target goes every tick.
    commands=0 using=false held=0
    function run(seconds) for i=1,seconds*60 do now=now+1/60 if motion.go then motion.look=nil end
      if i%10==1 then local move={commands=0} local a=kMarineBrainObjectiveActions[1](bot,brain,man) a.perform(move,bot,brain,man,a) commands=move.commands end
      if motion.go and not stuck then local d=motion.go-man.pos d.y=0 local n=d:GetLength() if n>.05 then local s=math.min(n,4/60) local to=man.pos+Vector(d.x/n*s,0,0) if math.abs(to.x)>site.half+.35 then man.pos=to end end end
      local hit if bit.band(commands,1)~=0 then local eye=man:GetEyePos() local at=motion.look or eye-Vector(1,0,0) local r=ray(eye,at,true) if r.entity==site and (r.endPoint-eye):GetLength()<=2.4 then hit=true end end
      -- The build tool only builds from the second use in a row on.
      if hit then man.weapon='Builder' held=held+1 if using then site.done=math.min(1,site.done+1/60/4) end using=true else man.weapon='Rifle' using=false end end end""")
    return l
T = " for _,s in ipairs(said) do error(s) end"
# A Sentry from 1.95 m: TEH alone neither walks nor builds. With the fix he does.
l = world(False, .4, 1.95); l.execute("run(20) assert(site.done==0 and man.weapon=='Rifle' and man.pos.x==1.95)")
l = world(True, .4, 1.95); l.execute("run(2) assert(man.weapon=='Builder') run(3) assert(site:GetIsBuilt() and #notes==0)" + T)
# The first three seconds of an order beside a Prototype Lab: the place to walk to takes the view off it.
for fixed in (False, True):
    l = world(fixed, .512, 1.6, "tall=1.0"); l.execute("man.sxApproach=Vector(1.7,0,0) man.sxUntil=3 stuck=true run(2.9)"); done = l.eval("site.done"); print("lab after 2.9 s", "with" if fixed else "without", "the fix: %.0f %%" % (100 * done)); assert (done > .6) == fixed
# From afar he still walks there, and builds.
l = world(True, .512, 9); l.execute("run(1) assert(site.done==0 and man.pos.x<9) run(9) assert(site:GetIsBuilt())" + T)
# Something low in the way: he looks over it. Something high: left to the game, and the log says what it is.
l = world(True, .512, 1.8); l.execute("blocked=1.0 site.tall=1.9 run(6) assert(site:GetIsBuilt())" + T)
l = world(True, .512, 1.8); l.execute("blocked=3 stuck=true run(8) assert(site.done==0 and #notes==1 and notes[1]:find('a PhaseGate is in the way'),notes[1])" + T)
# Called back to base for a while and then here again: that is not standing at it all the time.
l = world(True, .512, 1.8); l.execute("blocked=3 stuck=true run(2) now=now+7 run(2) assert(#notes==0,notes[1])" + T)
# Not in a fight, and an attack key does not stop him building.
l = world(True, .4, 1.95); l.execute("fight=true run(5) assert(site.done==0)" + T)
# Behind a mate who builds already: round him to a free side, and builds there. With mates on all sides he leaves.
MATE = """
    kTechDataObstacleRadius=1 function LookupTechData()return site.half end function site:GetTechId()return 1 end function man:GetTeamNumber()return 1 end function man:GetId()return 3 end
    function man:ClearCurrentOrder()cleared=true order=nil end man.sxBuild=order Pathing={GetClosestPoint=function(p)return Vector(p.x,0,p.z)end}
    mates={} function GetEntitiesForTeamWithinRange()return mates end function mate(x,z)mates[#mates+1]={GetOrigin=function()return Vector(x,0,z)end,GetIsAlive=function()return true end,isa=function()return false end}end
    local F=SiegeXFieldBots F.probe=function()return true end F.route=function(_,a,b)return {b}end F.routeReaches=function()return true end"""
WALK = """ function step(seconds) for i=1,seconds*6 do now=now+1/6 motion.go,motion.look=nil,nil local move={commands=0} if not order then return end
      local a={name='FollowOrders',order=order,perform=function()end} kMarineBrainObjectiveActions[1]=nil
      act.perform(move,bot,brain,man,act) if motion.go then local d=motion.go-man.pos d.y=0 local n=d:GetLength() local s=math.min(n,.5) local to=man.pos+Vector(d.x/math.max(n,.01)*s,0,d.z/math.max(n,.01)*s)
        local ok=true for _,m in ipairs(mates) do if (to-m:GetOrigin()):GetLengthXZ()<.6 then ok=false end end if ok then man.pos=to end end
      if bit.band(move.commands,1)~=0 then built=true site.done=math.min(.9,site.done+.01) end end end
    act=kMarineBrainObjectiveActions[1](bot,brain,man)"""
def behind(fixed, places):
    l = world(fixed, .5, 2.65, MATE + " " + " ".join("mate(%g,%g)" % p for p in places)); l.execute(WALK); return l
l = behind(True, [(1.6, 0)]); l.execute("step(8) assert(built and #notes==1 and notes[1]:find('goes round'),notes[1])" + T); print("behind a mate:", l.eval("notes[1]"))
import math
l = behind(True, [(r * math.cos(k * math.pi / 5), r * math.sin(k * math.pi / 5)) for r in (1.0, 1.75) for k in range(10)])
l.execute("step(5) assert(cleared and not built and site.sxFailed[3]>now and #notes==1 and notes[1]:find('no free side'),notes[1])" + T)
# No mate there: nothing of this.
l = behind(True, []); l.execute("step(3) assert(not cleared and #notes==0,notes[1])" + T)
# The Rifle comes out while the key is held: the game's own code never draws the tool again; with the fix the next use does.
marine = (Path(sys.argv[1]) / "Marine.lua").read_text(encoding="utf-8", errors="replace").replace("\r", "")
use = re.search(r"^function Marine:OnUseTarget.*?^end\b", marine, re.S | re.M).group()
for fixed, bot, want in ((False, True, "rifle"), (True, True, "builder"), (True, False, "rifle")):
    l = LuaRuntime(); l.globals().use = use; l.globals().bot = bot; l.globals().fix = (root / "siegex/field/BuildUse.lua").read_text()
    l.execute("""Server=true kSiegeConfig={} SiegeXFieldBots={} CollisionRep={} PhysicsMask={} Builder={kMapName='builder'} Welder={kMapName='welder'} Marine={} HasMixin=function()return true end
    function Class_ReplaceMethod(c,n,f) _G[c][n]=f end loadstring(use)()
    hand='rifle' function Marine:GetActiveWeapon()return {GetMapName=function()return hand end,GetId=function()return 5 end}end function Marine:SetActiveWeapon(n)hand=n end
    function Marine:GetWeapon()end function Marine:GetIsUsing()return self.using end function Marine:SetIsUsing(v)self.using=v end function Marine:GetIsVirtual()return bot end function Marine:OnUseEnd()end
    site={GetCanConstruct=function()return true end}""")
    if fixed: l.execute("loadstring(fix)()")
    l.execute("local m=setmetatable({},{__index=Marine}) m:OnUseTarget(site) m:SetIsUsing(true) assert(hand=='builder') hand='rifle' for i=1,5 do m:OnUseTarget(site) m:SetIsUsing(true) end")
    assert l.eval("hand") == want, (fixed, bot, l.eval("hand"))
print("Builders use what they stand at: passed")
