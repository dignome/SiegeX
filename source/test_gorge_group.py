"""Gorge attack group (siegex/gorge/Group.lua): server and client halves with stand-ins for Spark. No argument."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"
BASE = """
yes=function() return true end no=function() return false end nothing=function() end
now=100 errors={} regs={} hooks={} ents={} sent={}
local mt={} mt.__index=mt function Vector(x,y,z) if type(x)=='table' then x,y,z=x.x,x.y,x.z end return setmetatable({x=x,y=y,z=z},mt) end
mt.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end mt.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
mt.__mul=function(a,s) return Vector(a.x*s,a.y*s,a.z*s) end mt.__div=function(a,s) return a*(1/s) end
function mt:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function mt:Normalize() local l=self:GetLength() self.x,self.y,self.z=self.x/l,self.y/l,self.z/l end
function Clamp(v,a,b) return math.max(a,math.min(b,v)) end
Shared={GetTime=function() return now end,Message=function(m) if m:find('failed') then errors[#errors+1]=m end end,RegisterNetworkMessage=function(n,f) regs[n]=f end,GetEntity=function(i) return ents[i] end}
Entity={invalidId=-1} Event={Hook=function(n,f) hooks[n]=f end} Script={Load=nothing} CollisionRep={} PhysicsMask={} EntityFilterOneAndIsa=nothing EntityFilterAll=nothing
kTechId={Move='move'} kTeam1Index,kTeam2Index=1,2 PowerPoint={kPowerState={destroyed=1}} HasMixin=function(e,m) return e.mixins and e.mixins[m] end
Pathing={GetClosestPoint=function(p) return Vector(p.x,0,p.z) end}
class={} Gorge={}
kTeamReadyRoom=0 kGameState={Started=5,Team1Won=6,Team2Won=7,Draw=8} state=5 GetGamerules=function() return {GetGameState=function() return state end} end
"""
def vm(side):
    lua = LuaRuntime(); lua.execute(BASE); lua.execute(side)
    lua.execute((root / "sg_Config.lua").read_text(encoding="utf-8-sig")); lua.execute("assert(kSiegeConfig.gorgeGroup==true)"); lua.execute((root / "siegex/gorge/Group.lua").read_text(encoding="utf-8"))
    return lua
s = vm("""
Server={HookNetworkMessage=function(n,f) hooks[n]=f end,GetOwner=function(p) return p.client end,
 SendNetworkMessage=function(p,n,m) assert(regs[n],n) for k in pairs(m) do assert(regs[n][k],n..'.'..k) end for k in pairs(regs[n]) do assert(m[k]~=nil,n..' lacks '..k) end sent[#sent+1]={n=n,m=m,p=p} last=last or {} if p==g then last[n]=m end end}
function ent(kind,x,team) local e={kind=kind,pos=Vector(x,0,0),alive=true,team=team} ents[#ents+1]=e e.id=#ents
 e.GetId=function() return e.id end e.isa=function(_,k) return k==kind or k=='Player' and (kind=='Gorge' or kind=='Marine') end e.GetClassName=function() return kind end e.GetOrigin=function() return e.pos end e.GetIsAlive=function() return e.alive end
 e.GetIsBuilt=function() return not e.unbuilt end e.GetOwner=function() return e.owner end e.GetHealth=function() return e.alive and 100 or 0 end e.GetTeamNumber=function() return team end
 e.SetOrigin=function(_,p) e.pos=p end e.ClearOrders=function() e.order=nil end e.GiveOrder=function(_,t,_,p) assert(t=='move') e.order=p end return e end
function gorge(x) local g=ent('Gorge',x,2) g.client=g.client or {GetIsVirtual=no} local c=g.client c.GetControllingPlayer=function() return g end
 g.GetEyePos=function() return Vector(0,1,0) end g.GetViewCoords=function() return {zAxis=Vector(1,0,0)} end g.ConfigureRelevancy=function(_,o) g.view=o end return g end
CollisionRep.Move,CollisionRep.Damage=1,2
Shared.TraceRay=function(a,b,rep) if rep==1 then if door and (a.x<door)~=(b.x<door) then return {fraction=.5,entity=shut} end return {fraction=1} end return {fraction=look and .5 or 1,entity=look} end
shut={isa=function(_,k) return k=='FuncDoor' end}
function GetEntitiesForTeam(k,t) local l={} for _,e in ipairs(ents) do if e.kind==k and e.team==t then l[#l+1]=e end end return l end
function GetEntitiesWithMixinForTeamWithinRange(_,t,p,r) local l={} for _,e in ipairs(ents) do if e.team==t and e.alive and (e.pos-p):GetLength()<=r then l[#l+1]=e end end return l end
SiegeXPractice={inside=function(p) return p.practice end}
function run(t) for i=1,t*10 do now=now+.1 for _,e in ipairs(ents) do if e.alive and e.order then local d=e.order-e.pos local l=d:GetLength() local step=(e.GetMaxSpeed and e:GetMaxSpeed() or 1)*.1 if l<=step then e.pos,e.order=e.order,nil else e.pos=e.pos+d*(step/l) end end end hooks.UpdateServer() end assert(#errors==0,errors[1]) end
function key(g,k) now=now+.2 hooks.SiegeXGroupKey(g.client,{key=k}) assert(#errors==0,errors[1]) end
function whip(g,x) local w=ent('Whip',x,2) w.owner,w.sxByGorge=g,true return w end
""")
s.execute("""
g=gorge(0) a=whip(g,3) b=whip(g,4) other=whip(gorge(50),5) com=whip(g,6) com.sxByGorge=nil toy=whip(g,7) toy.sxByGorge=nil toy.GetClassName=function() return 'GorgeWhip' end toy.isa=function(_,k) return k=='Whip' or k=='GorgeWhip' end
unb=whip(g,8) unb.unbuilt=true arena=whip(g,9) arena.sxBuilder={}
-- taking in and out; not another Gorge's, the commander's, an unbuilt or an arena one
for _,w in ipairs({other,com,unb,arena}) do look=w key(g,1) assert(last.SiegeXGroupState.count==0) run(.5) assert(not last.SiegeXGroupAim) end
look=a key(g,1) assert(last.SiegeXGroupState.count==1 and last.SiegeXGroupState.id1==a.id) run(.5) assert(last.SiegeXGroupAim.id==a.id)
look=toy key(g,1) look=b key(g,1) key(g,1) assert(last.SiegeXGroupState.count==2) key(g,1) assert(last.SiegeXGroupState.count==3)
look=nil run(.5) assert(last.SiegeXGroupAim.id==-1) assert(not a.sxGroupLed)
-- leading: to the marker, not beyond its limits
key(g,1) assert(last.SiegeXGroupState.leading and a.sxGroupLed and a:GetMaxSpeed()==3.5)
hooks.SiegeXGroupControl(g.client,{marker=Vector(15,0,0)}) run(6) assert(math.abs((a.pos.x+b.pos.x+toy.pos.x)/3-15)<.5 and g.view.x>10)
hooks.SiegeXGroupControl(g.client,{marker=Vector(90,0,0)}) run(3) assert(a.pos.x<20)
hooks.SiegeXGroupControl(g.client,{marker=Vector(0/0,0,0)}) run(1) assert(a.pos.x<20)
key(g,2) assert(not last.SiegeXGroupState.leading and g.view.x==0 and not a.GetMaxSpeed and not a.OnOverrideOrder)
-- two waypoints: walks, fights, goes on, ends
marine=ent('Marine',30,1) g.GetOrigin=function() return at end at=Vector(28,0,0) key(g,4) at=Vector(45,0,0) key(g,4) assert(last.SiegeXGroupWaypoints.count==2)
run(12) assert(last.SiegeXGroupWaypoints.current==1 and last.SiegeXGroupWaypoints.fighting and a.pos.x>24)
marine.alive=false run(2) assert(last.SiegeXGroupWaypoints.waiting) run(7) assert(last.SiegeXGroupWaypoints.current==2) run(20) assert(last.SiegeXGroupWaypoints.count==0 and not a.sxGroupLed and math.abs(a.pos.x-45)<4)
-- H held: the waypoints go, the group stays
at=Vector(60,0,0) key(g,4) run(1) assert(a.sxGroupLed) key(g,5) assert(last.SiegeXGroupWaypoints.count==0 and not a.sxGroupLed and last.SiegeXGroupState.count==3) local x=a.pos.x run(2) assert(a.pos.x==x) key(g,5) at=Vector(45,0,0) key(g,4) run(25)
-- a target out of reach is given up
wall=ent('Marine',58,1) local back=a.GiveOrder key(g,4) local n=now for _,w in ipairs({a,b,toy}) do w.GiveOrder=nothing end run(60) assert(last.SiegeXGroupWaypoints.count==0) for _,w in ipairs({a,b,toy}) do w.GiveOrder=function(_,t,_,p) w.order=p end end wall.alive=false
-- a member dies, held key clears
b.alive=false key(g,1) assert(last.SiegeXGroupState.leading and last.SiegeXGroupState.count==2) key(g,2) key(g,3) assert(last.SiegeXGroupState.count==0)
-- switched off while leading, on again
local function lead() look=a key(g,1) look=nil key(g,1) assert(last.SiegeXGroupState.leading and a.sxGroupLed) end
lead() kSiegeConfig.gorgeGroup=false run(.3) assert(not a.sxGroupLed and g.view.x==0 and last.SiegeXGroupState.count==0) look=a run(.5) assert(last.SiegeXGroupAim.id==-1) local c=#sent key(g,1) key(g,4) assert(#sent==c) kSiegeConfig.gorgeGroup=true
-- pre-combat, death, another player with the same id
lead() g.practice=true run(.3) assert(not a.sxGroupLed) g.practice=nil lead() g.alive=false run(.3) assert(not a.sxGroupLed) g.alive=true
lead() local new=gorge(0) ents[#ents]=nil new.id=g.id ents[g.id]=new run(.3) assert(not a.sxGroupLed) ents[g.id]=g
-- an error ends that group only
local h=ents[other.id].owner lead() look=other key(h,1) look=nil key(h,1) a.GiveOrder=function() error('x') end hooks.SiegeXGroupControl(g.client,{marker=a.pos+Vector(5,0,0)})
for i=1,20 do now=now+.1 hooks.UpdateServer() end assert(#errors==1 and not a.sxGroupLed and other.sxGroupLed) errors={}
""")
s.execute("""
-- A shut door at 20: neither the ring, nor a waypoint's target, nor a path through it gets the group to the other side
errors={} for i=#ents,1,-1 do ents[i]=nil end g=gorge(0) a=whip(g,12) b=whip(g,13) look=a key(g,1) look=b key(g,1) look=nil key(g,1) door=20
hooks.SiegeXGroupControl(g.client,{marker=Vector(18,0,0)}) run(4) assert(a.pos.x>14)
hooks.SiegeXGroupControl(g.client,{marker=Vector(23,0,0)}) run(4) assert(a.pos.x<20 and b.pos.x<20)
hooks.SiegeXGroupControl(g.client,{marker=Vector(19.5,0,0)}) run(4) assert(a.pos.x<20 and b.pos.x<20)
a.order=Vector(30,0,0) run(3) assert(a.pos.x>18 and a.pos.x<20,a.pos.x)
key(g,2) m=ent('Marine',24,1) at=Vector(17,0,0) g.GetOrigin=function() return at end key(g,4) run(6) assert(last.SiegeXGroupWaypoints.waiting and not last.SiegeXGroupWaypoints.fighting)
door=nil run(3) assert(last.SiegeXGroupWaypoints.fighting) run(5) assert(a.pos.x>20)        -- open: through it goes
""")
s.execute("""
-- No way to a place: the game asks twice a tick; a led structure looks once a second, at once for another place, and as before when let go
errors={} g.GetOrigin=nil for i=#ents,1,-1 do ents[i]=nil end g=gorge(0) run(.3) a=whip(g,3) local n,way=0,false local stock=function(_,p) n=n+1 return way end local mt={CheckTarget=stock} setmetatable(a,{__index=mt})
look=a key(g,1) look=nil key(g,1) assert(rawget(a,'CheckTarget'))
local p=Vector(9,0,0) for i=1,90 do now=now+1/30 assert(a:CheckTarget(p)==false and a:CheckTarget(Vector(p))==false) end assert(n>=3 and n<=4,n)
n=0 a:CheckTarget(Vector(12,0,0)) assert(n==1) way=true now=now+1.1 n=0 for i=1,30 do assert(a:CheckTarget(p)) end assert(n==30)
key(g,2) assert(not rawget(a,'CheckTarget') and a.CheckTarget==stock)
""")
s.execute("""
-- Three waypoints: a fourth removes the oldest, be it done, under way or fought at
errors={} for i=#ents,1,-1 do ents[i]=nil end door=nil g=gorge(0) run(.3) a=whip(g,3) local at g.GetOrigin=function() return at end look=a key(g,1) look=nil
local function set(x) at=Vector(x,0,0) key(g,4) return last.SiegeXGroupWaypoints end
local function is(m,n,cur,...) assert(m.count==n and m.current==cur,m.count..' '..m.current) for i,x in ipairs({...}) do assert(m['p'..i].x==x,i..': '..m['p'..i].x) end end
set(20) set(40) is(set(60),3,1,20,40,60) run(1) is(set(80),3,1,40,60,80) run(11) assert(a.pos.x>33 and a.pos.x<=43)
run(10) is(last.SiegeXGroupWaypoints,3,2,40,60,80) is(set(100),3,1,60,80,100) run(60) assert(last.SiegeXGroupWaypoints.count==0 and math.abs(a.pos.x-100)<4)
local m=ent('Marine',90,1) set(90) set(70) set(50) run(4) assert(last.SiegeXGroupWaypoints.fighting) is(set(30),3,1,70,50,30) assert(not last.SiegeXGroupWaypoints.fighting) m.alive=false run(8) assert(a.pos.x<74,a.pos.x)
""")
s.execute("""
-- A power node there is no way to: the way leads them off, past its range, and back (sg_cave). After 15 seconds without getting anywhere on to the next waypoint
errors={} HasMixin=function() return true end for i=#ents,1,-1 do ents[i]=nil end g=gorge(0) run(.3) a=whip(g,3) local at g.GetOrigin=function() return at end look=a key(g,1) look=nil
local node=ent('PowerPoint',14,1) node.GetIsSocketed=yes node.GetPowerState=nothing local toMarker=a.GiveOrder local n=0
a.GiveOrder=function(s,t,_,p) if p.x>11 and p.x<17 then n=n+1 p=Vector(-3,0,0) end toMarker(s,t,_,p) end
at=Vector(1,0,0) key(g,4) at=Vector(1,0,40) key(g,4) local lines={} Shared.Message=function(m) if m:find('failed') then errors[#errors+1]=m end lines[#lines+1]=m end
run(5) assert(last.SiegeXGroupWaypoints.fighting and n>0) run(8) assert(last.SiegeXGroupWaypoints.current==1) run(8) assert(last.SiegeXGroupWaypoints.current==2,last.SiegeXGroupWaypoints.current) local f=0 for _,l in ipairs(lines) do if l:find('fights') then f=f+1 end end assert(f==1,f) key(g,5)
-- Beside it but behind a wall, no damage: the same. While it takes damage they stay.
a.GiveOrder=toMarker a.order=nil a.pos=Vector(11,0,0) at=Vector(11,0,0) local hp=100 node.GetHealth=function() return hp end key(g,4) at=Vector(11,0,40) key(g,4)
for i=1,40 do run(1) hp=hp-1 end assert(last.SiegeXGroupWaypoints.current==1) run(17) assert(last.SiegeXGroupWaypoints.current==2) key(g,5)
-- Several of them: 30 seconds in all, and a last waypoint ends
for i=1,4 do ent('Armory',14+i,1).GetHealth=function() return 50 end end a.order=nil a.pos=Vector(11,0,0) a.GiveOrder=function(s,t,_,p) if p.x<12.5 or p.z>5 then toMarker(s,t,_,p) end end at=Vector(11,0,0) key(g,4) run(25) assert(last.SiegeXGroupWaypoints.count==1) run(12) assert(last.SiegeXGroupWaypoints.count==0)
""")
s.execute("""
-- The round over: nobody leads any more, and nobody starts. Without a group the key is answered too.
errors={} HasMixin=no for i=#ents,1,-1 do ents[i]=nil end g=gorge(0) run(.3) a=whip(g,3) look=a key(g,1) look=nil key(g,1) assert(last.SiegeXGroupState.leading and last.SiegeXGroupState.count==1)
for _,over in ipairs({6,7,8}) do state=over run(.5) assert(not last.SiegeXGroupState.leading and not a.sxGroupLed and g.view.x==0)
 key(g,1) assert(not last.SiegeXGroupState.leading) state=5 key(g,1) assert(last.SiegeXGroupState.leading) end
local h=gorge(1) for _,k in ipairs({2,3}) do local n=#sent key(h,k) assert(#sent==n+1 and sent[#sent].n=='SiegeXGroupState' and sent[#sent].p==h and not sent[#sent].m.leading and sent[#sent].m.count==0) end
""")
print("Gorge attack group, server passed")
c = vm("""
down={} Client={HookNetworkMessage=function(n,f) hooks[n]=f end,GetLocalPlayer=function() return me end,SendNetworkMessage=function(n,m) assert(regs[n]) for k in pairs(m) do assert(regs[n][k]) end sent[#sent+1]={n=n,m=m} end,
 CreateRenderDecal=function() return {SetMaterial=nothing,SetCoords=nothing,SetExtents=nothing} end,CreateRenderMaterial=function() return {SetMaterial=nothing} end}
Commander={kAlienCircleDecalName='c'} Coords={GetTranslation=nothing} Input_GetIsBindingDown=function(b) return down[b]==true end
Angles=function() return {GetCoords=function() return {TransformVector=function(_,v) return v end} end} end
Shared.TraceRay=function(a,b) if math.abs(a.y-b.y)<.01 then return {fraction=1} end return {fraction=.5,endPoint=Vector(a.x,0,a.z)} end
gui=0 GetGUIManager=function() return {CreateGUIScriptSingle=function(_,n) assert(n=='siegex/gorge/GUISiegeXGorgeGroup') gui=gui+1 return {} end} end
function Gorge:OverrideInput(i) return i end function Gorge:GetDrawWorld() return false end
me=setmetatable({isa=function(_,k) return k=='Gorge' end,GetIsAlive=yes,GetId=function() return myId or 900 end,GetTeamNumber=function() return myTeam or 2 end,GetOrigin=function() return Vector(0,0,0) end,GetViewAngles=function() return {yaw=0} end},{__index=Gorge})
w={GetIsAlive=yes,GetOrigin=function() return Vector(5,0,0) end,GetClassName=function() return 'Whip' end} ents[7]=w
function run(t) for i=1,t*50 do now=now+.02 hooks.UpdateClient(.02) end assert(#errors==0,errors[1]) end
""")
c.execute("""
local function count(n) local k=0 for _,m in ipairs(sent) do if m.n==n then k=k+1 end end return k end
run(1) assert(gui==0 and not SiegeXGorgeGroupWaypointKey(true) and not SiegeXGorgeGroupWaypointKey(false))
hooks.SiegeXGroupAim({id=7}) run(.3) assert(gui==1 and SiegeXGorgeGroup.aimedName=='Whip' and not SiegeXGorgeGroup.aimedIn)
down.SiegeXGroupAssign=true run(.2) down.SiegeXGroupAssign=nil run(.1) assert(count('SiegeXGroupKey')==1 and sent[#sent].m.key==1)
local st={leading=false,count=1} for i=1,8 do st['id'..i]=i==1 and 7 or -1 end hooks.SiegeXGroupState(st) run(.3) assert(SiegeXGorgeGroup.aimedIn)
down.SiegeXGroupAssign=true run(1) down.SiegeXGroupAssign=nil run(.1) assert(count('SiegeXGroupKey')==2 and sent[#sent].m.key==3)
local c=#sent assert(SiegeXGorgeGroupWaypointKey(true) and #sent==c) run(.2) assert(SiegeXGorgeGroupWaypointKey(false) and sent[#sent].m.key==4 and #sent==c+1)
assert(SiegeXGorgeGroupWaypointKey(true)) run(1) assert(sent[#sent].m.key==5 and #sent==c+2) SiegeXGorgeGroupWaypointKey(true) SiegeXGorgeGroupWaypointKey(false) assert(#sent==c+2 and not SiegeXGorgeGroupWaypointKey(false))
ChatUI_EnteringChatMessage=yes assert(not SiegeXGorgeGroupWaypointKey(true)) down.SiegeXGroupAssign=true run(.1) down.SiegeXGroupAssign=nil run(.1) assert(count('SiegeXGroupKey')==4) ChatUI_EnteringChatMessage=no
st.leading=true hooks.SiegeXGroupState(st) run(.2) down.MoveForward=true run(1) down.MoveForward=nil local m=sent[#sent] assert(m.n=='SiegeXGroupControl' and m.m.marker.z>3 and m.m.marker.z<4)
local i=me:OverrideInput({move=Vector(1,0,0),commands=5,yaw=0}) assert(i.commands==0 and i.move.x==0 and me:GetDrawWorld())
me=nil run(.1) assert(SiegeXGorgeGroup.count==0)""")
c.execute("""
me=setmetatable({isa=function(_,k) return k=='Gorge' end,GetIsAlive=yes,GetId=function() return myId or 900 end,GetTeamNumber=function() return myTeam or 2 end,GetOrigin=function() return Vector(0,0,0) end,GetViewAngles=function() return {yaw=0} end},{__index=Gorge})
local floor=Shared.TraceRay local d={isa=function(_,k) return k=='FuncDoor' end}
Shared.TraceRay=function(a,b,_,_,filter) if shut and (a.z<3)~=(b.z<3) and filter and not filter(d) then return {fraction=.5,entity=d} end return floor(a,b) end EntityFilterAll=function() return yes end
local st={leading=false,count=1} for i=1,8 do st['id'..i]=i==1 and 7 or -1 end hooks.SiegeXGroupState(st) run(.1) st.leading=true hooks.SiegeXGroupState(st) run(.2) shut=true down.MoveForward=true run(3)
local z=sent[#sent].m.marker.z assert(z>1.5 and z<3,z) shut=false run(1) assert(sent[#sent].m.marker.z>3)""")
c.execute("""
-- Leading, and then another Gorge (ready room, pre-combat): the view is his own again.
local st={leading=true,count=1} for i=1,8 do st['id'..i]=i==1 and 7 or -1 end
local function lead() hooks.SiegeXGroupState(st) run(.1) assert(SiegeXGorgeGroup.leading and me:OverrideInput({move=Vector(1,0,0),commands=5,yaw=0}).commands==0) end
local function free() run(.1) assert(not SiegeXGorgeGroup.leading and SiegeXGorgeGroup.count==0) local i=me:OverrideInput({move=Vector(1,0,0),commands=5,yaw=0}) assert(i.commands==5 and i.move.x==1) end
lead() myId=901 free() lead() myId,myTeam=902,0 free() myTeam=2 run(.1) lead() myTeam=0 free() myTeam=2 run(.1) lead()""")
print("Gorge attack group, client passed")
