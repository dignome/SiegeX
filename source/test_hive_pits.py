"""Hives over pits, goals behind shut doors, a held up Onos: alien/HiveHealers.lua, field/DrifterBuild.lua, field/AlienWay.lua. Numbers from sg_cave."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua/siegex"
def world():
    lua = LuaRuntime(); lua.execute("""
Server={} Move={PrimaryAttack=1,SecondaryAttack=2} now=10 log={} doors=false marines={} kTeam1Index=1 kTeam2Index=2 function GetEnemyTeamNumber(n) return 3-n end
V={} V.__index=V function Vector(x,y,z) if type(x)=='table' then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end
V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end V.__mul=function(a,n) return Vector(a.x*n,a.y*n,a.z*n) end
function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end
function V:DotProduct(b) return self.x*b.x+self.y*b.y+self.z*b.z end function V:CrossProduct(b) return Vector(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x) end
function GetNormalizedVector(v) return v*(1/v:GetLength()) end
ents={} E={} E.__index=E function E:GetId() return self.id end function E:GetOrigin() return Vector(self.pos) end function E:SetOrigin(p) self.pos=p put=(put or 0)+1 end function E:SetVelocity() end
function E:isa(c) return c==self.class or c=='Player' and self.player end function E:GetClassName() return self.class end function E:GetTeamNumber() return self.team end function E:GetIsAlive() return self.alive end
function E:GetIsBuilt() return self.built end function E:GetHealthScalar() return self.hp end function E:GetIsVirtual() return true end function E:GetName() return self.class..self.id end function E:GetIsInCombat() return self.fight end
function E:GetEyePos() return self.pos+Vector(0,.6,0) end function E:GetBaseViewAngles() return {yaw=0} end function E:RefreshDrifterConstruct() self.grown=(self.grown or 0)+1 end
function add(class,pos,team,player) local e=setmetatable({class=class,pos=pos,team=team or 2,player=player,alive=true,built=true,hp=1,id=#ents+1},E) ents[e.id]=e return e end
Shared={GetTime=function() return now end,GetEntity=function(i) return ents[i] end,Message=function(m) error(m) end}
function GetEntitiesForTeam(c,t) local l={} for _,e in ipairs(ents) do if e:isa(c) and e.team==t then l[#l+1]=e end end return l end
function GetEntitiesForTeamWithinRange(c,t,p,r) local l={} for _,e in ipairs(GetEntitiesForTeam(c,t)) do if (e.pos-p):GetLength()<=r then l[#l+1]=e end end return l end
rules={GetGameStarted=function() return true end,GetGameStartTime=function() return 0 end,GetFrontDoorsOpen=function() return doors end} function GetGamerules() return rules end
kSiegeConfig={} SiegeXFieldBots={enabled=function() return true end,alien=function(p) return p.team==2 and p.alive end,note=function(m) log[#log+1]=m end,probe=function() return true end}
hive=add('Hive',Vector(-71.5,-7.2,-226.6)) hive.built=false
function has(t) for _,m in ipairs(log) do if m:find(t,1,true) then return true end end return false end
"""); return lua
load = lambda lua, f: lua.execute((root / f).read_text(encoding="utf-8"))
# The Gorge: from the floor the bots are sent to, 3.8 m aside. TEH's own limit of 3.35 m is not met there.
w = world(); w.execute("""kNilAction={weight=0} kGorgeBrainActions={} Move={SecondaryAttack=1} function AddMoveCommand(a,b) return a+b end function HandleAlienTunnelMove(e,t) return false,9,t end SpitSpray={kMapName='s'} """)
load(w, "alien/HiveHealers.lua")
w.execute("""local act=kGorgeBrainActions[1] local went,look brain={teamBrain={UnassignBot=function() end}}
function bot(pos) local g=add('Gorge',pos,2,true) return {p=g,GetMotion=function() return {SetDesiredMoveTarget=function(_,t) went=t end,SetDesiredViewTarget=function(_,t) look=t end} end,GetBotCanSeeTarget=function() return true end} end
local function go(b) now=now+1 local a=act(b,brain,b.p) if a==kNilAction then return end assert(a.weight>2000) local m={commands=0} went,look=nil,nil a.perform(m,b,brain,b.p,a) return m.commands end
local a=bot(Vector(-74.2,-9.3,-229.3)) assert((a.p:GetEyePos()-hive.pos):GetLength()>3.35) assert(go(a)==1 and not went and look)
a.p.pos=Vector(-86,-9.7,-226) assert(go(a)==0 and went) a.p.pos=Vector(-130,-9.7,-200) assert(not go(a)) a.p.pos=Vector(-74.2,-9.3,-229.3)
local b,c=bot(Vector(-80,-9.7,-226)),bot(Vector(-84,-9.7,-226)) assert(go(b)==0 and not go(c))      -- two are enough
a.p.fight=true assert(not go(a)) a.p.fight=false a.p.hp=.4 assert(not go(a)) a.p.hp=1 local m=add('Marine',Vector(-76,-9.7,-220),1,true) assert(not go(a)) m.alive=false assert(go(a)==1)
TEHBotHasHumanOrder=function() return true end assert(not go(a)) TEHBotHasHumanOrder=nil
hive.built=true assert(not go(a)) hive.hp=.5 assert(go(a)==1) kSiegeConfig.botHiveBuild=false assert(not go(a))""")
# The Drifter: at the pit's edge and at its corner; further off, and for anything else, the game's own code.
w = world(); w.execute("Drifter=setmetatable({},{__index=E}) function Drifter:ProcessGrowOrder() stock=(stock or 0)+1 end"); load(w, "field/DrifterBuild.lua")
w.execute("""local d=setmetatable({class='Drifter',GetCurrentOrder=function() return {GetParam=function() return target.id end} end,SmoothTurn=function() end},{__index=Drifter}) target=hive
local function at(x,y,z) d.pos=Vector(x,y,z) local g,s=hive.grown or 0,stock or 0 d:ProcessGrowOrder(1,.1) assert((hive.grown or 0)-g+(stock or 0)-s==1) return (hive.grown or 0)>g end
assert(at(-68.4,-8.5,-226.6) and at(-68.4,-8.5,-223.5)) assert(not at(-66,-8.5,-226.6) and not at(-68.4,-13,-226.6) and not at(-71.5,-7.2,-226)) hive.built=true assert(not at(-68.4,-8.5,-226.6)) hive.built=false
target=add('Crag',Vector(-68,-9,-226)) target.built=false assert(not at(-64,-8.5,-226))""")
# Goals behind the doors. The floor ends at z -195.5, there is a way to anything on this side.
WAY = """PhysicsMask={} CollisionRep={} function EntityFilterOne() end function PointArray() return {} end hive.built=true
Pathing={GetClosestPoint=function(p) return Vector(p.x,-9.7,p.z+.002) end,GetPathPoints=function(a,b,l) l[1]=Vector(b.x,-8.8,b.z) return true end}
SiegeXFieldBots.canReach=function(_,a,b) asked=(asked or 0)+1 if unknown then return nil end return doors or b.z<-195.5 end
BotMotion={} function BotMotion:SetDesiredMoveTarget(t) self.desiredMoveTarget=t end function BotMotion:GetX() end PlayerBot={GenerateMove=function() return {yaw=0,move=Vector(0,0,1),commands=0} end}
function make(class,pos) local p=add(class,pos,2,true) local b=setmetatable({p=p,GetPlayer=function() return p end},{__index=PlayerBot}) local m=setmetatable({bot=b},{__index=BotMotion}) b.GetMotion=function() return m end return b,m,p end
"""
w = world(); w.execute(WAY); load(w, "field/AlienWay.lua")
w.execute("""local b,m,p=make('Onos',Vector(-67,-9.7,-212.4)) local far,near=Vector(-65.5,-9.7,-182),Vector(-90,-9.7,-240)
unknown=true m:SetDesiredMoveTarget(far) assert(m.desiredMoveTarget==far) unknown=false now=now+1.1 m:SetDesiredMoveTarget(far) assert(m.desiredMoveTarget==nil and has('stays'))
unknown=true now=now+1.1 m:SetDesiredMoveTarget(far) assert(m.desiredMoveTarget==nil) unknown=false        -- keeps what was known
m:SetDesiredMoveTarget(near) assert(m.desiredMoveTarget==near) m:SetDesiredMoveTarget(nil) assert(m.desiredMoveTarget==nil)
local front=Vector(-136.5,-9.7,-201.5) SiegeXAlienBots={frontPoint=function() return front end} now=now+1.1 m:SetDesiredMoveTarget(far) assert((m.desiredMoveTarget-front):GetLength()<3.5 and has('has no way'))
p.pos=Vector(-135,-9.7,-203) m:SetDesiredMoveTarget(far) assert(m.desiredMoveTarget==nil) doors=true m:SetDesiredMoveTarget(far) assert(m.desiredMoveTarget==far)
doors=false p.team=1 m:SetDesiredMoveTarget(far) assert(m.desiredMoveTarget==far)""")
# The Onos between a hive's roots and a Crag: x -67.3 to -65.9 is too narrow at z -218, the other side of the Crag is open.
w = world(); w.execute(WAY + """doors=true
local function blocked(x,z) return z>-219 and z<-217 and x>-75 and x<-64.1 or z>-211.9 or x>-62.4 end
Shared.TraceCapsule=function(a,b) for i=1,20 do local t=i/20 if blocked(a.x+(b.x-a.x)*t,a.z+(b.z-a.z)*t) then return {fraction=(i-1)/20} end end return {fraction=1} end function GetHasRoomForCapsule(_,p) return not blocked(p.x,p.z) end
Pathing.GetPathPoints=function(a,b,l) if a.z>-217 and a.x<-64 then l[1]=Vector(-66.6,-8.8,-218) end l[#l+1]=Vector(a.x<-64 and -66.6 or a.x,-8.8,-224) l[#l+1]=Vector(b.x,-8.8,b.z) return true end"""); load(w, "field/AlienWay.lua")
RUN = """b,m,p=make('Onos',Vector(-67,-9.7,-213)) goal=Vector(-100,-9.7,-230) m.desiredMoveTarget=goal
function run(s,push) for i=1,s*10 do now=now+.1 local mv=b:GenerateMove(p) if (mv.move-Vector(0,0,1)):GetLength()>.01 and push then local n=p.pos+Vector(-mv.move.x,0,mv.move.z)*.4 if not (n.z>-211.9 or n.x>-62.4) then p.pos=n end end end end """
w.execute(RUN + "run(4,true) assert(p.pos.x==-67 and not has('held up')) run(3,true) assert(has('held up'),'not led') assert(p.pos.x~=-67 and not put)")
# Led nowhere (the moves have no effect): put free after 20 s, not in a marine's sight, not in a fight.
w.execute("log={} " + RUN + "local s=add('Marine',Vector(-70,-9.7,-222),1,true) run(30) assert(not put) s.alive=false run(4) assert(put==1 and has('put free')) assert(p.pos.x>-64.1 or p.pos.z<-219,p.pos.x..' '..p.pos.z)")
w.execute("put=nil " + RUN + "p.fight=true run(40) assert(not put) p.fight=false m.desiredMoveTarget=nil run(40) assert(not put)")
# A Gorge on top of a Veil, 3.6 m from the Harvester it is to heal: put on the floor beside it. Not while it heals, nor nearer than 2.5 m.
G = "log={} put=nil b,m,p=make('Gorge',Vector(-67,-9.7,-213)) m.desiredMoveTarget=Vector(-67,-9.7,-209.4) function run(s) for i=1,s*10 do now=now+.1 b:GenerateMove(p) end end "
w = world(); w.execute(WAY + "doors=true cmds=0 PlayerBot.GenerateMove=function() return {yaw=0,move=Vector(0,0,1),commands=cmds} end Shared.TraceCapsule=function(a) return {fraction=(a-Vector(-67,a.y,-213)):GetLength()<1.5 and 0 or 1} end GetHasRoomForCapsule=function(_,p) return (p-Vector(-67,p.y,-213)):GetLength()>1.5 end"); load(w, "field/AlienWay.lua")
w.execute(G + "cmds=2 run(40) assert(not put) cmds=0 run(18) assert(not put) run(6) assert(put==1 and has('(Gorge) put free'))")
w.execute(G + "m.desiredMoveTarget=Vector(-67,-9.7,-211) run(40) assert(not put)")
print("Hives over pits, goals behind shut doors and a held up Onos passed")
