"""Gorge bots bile marine buildings (alien/GorgeBile.lua). No arguments."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua/siegex"
w = LuaRuntime(); w.execute("""
Server={} now=10 V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end V.__mul=function(a,n) return Vector(a.x*n,a.y*n,a.z*n) end
function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:DotProduct(b) return self.x*b.x+self.y*b.y+self.z*b.z end
function GetEnemyTeamNumber(n) return 3-n end function HasMixin(e,m) return e.mix~=false end
ents={} E={} E.__index=E function E:GetId() return self.id end function E:GetOrigin() return self.pos end function E:GetEngagementPoint() return self.pos+Vector(0,1,0) end function E:GetEyePos() return self.pos+Vector(0,1,0) end function E:isa(c) return c==self.class or c=='Player' and self.player end
function E:GetClassName() return self.class end function E:GetTeamNumber() return self.team end function E:GetIsAlive() return not self.dead end function E:GetHealthScalar() return self.hp or 1 end function E:GetCanTakeDamage() return not self.safe end function E:GetIsSighted() return self.sighted~=false end
function E:GetName() return self.class end function E:GetWeapon(m) return bile and m=='bb' and {GetEnergyCost=function() return 20 end} or nil end function E:SetActiveWeapon(m) held=m end function E:GetEnergy() return energy end function E:GetViewCoords() return {zAxis=view} end
function add(c,x,team,player) local e=setmetatable({class=c,pos=Vector(x,0,0),team=team,player=player,id=#ents+1},E) ents[e.id]=e return e end
Shared={GetTime=function() return now end,GetEntity=function(i) return ents[i] end}
local function near(f,t,p,r) local l={} for _,e in ipairs(ents) do if e.team==t and f(e) and (e.pos-p):GetLength()<=r then l[#l+1]=e end end return l end
function GetEntitiesWithMixinForTeamWithinRange(_,t,p,r) return near(function(e) return not e.player and e.class~='ARC' end,t,p,r) end function GetEntitiesForTeamWithinRange(c,t,p,r) return near(function(e) return e:isa(c) end,t,p,r) end
doors=true function GetGamerules() return {GetFrontDoorsOpen=function() return doors end} end kNilAction={weight=0} kGorgeBrainActions={} kSiegeConfig={} BileBomb={kMapName='bb'} kBilebombVelocity=11 kBotAccWeaponGroup={} Move={PrimaryAttack=1} function AddMoveCommand(a,b) return a+b end
function HandleAlienTunnelMove(_,t) return false,1,t end Ballistics={GetAimDirection=function(a,b) local d=b-a return d*(1/d:GetLength()) end} view=Vector(1,0,0) energy=100 bile=true
g=add('Gorge',0,2,true) cc=add('CommandStation',20,1) brain={teamBrain={AssignBotToEntity=function() end}} motion={SetDesiredMoveTarget=function(_,t) went=t end,SetDesiredViewTarget=function() end}
bot={GetMotion=function() return motion end,GetBotCanSeeTarget=function(_,t) return not t.hidden end,aim={UpdateAim=function() return true end}}
""")
w.execute((root / "alien/GorgeBile.lua").read_text())
w.execute("""local act=kGorgeBrainActions[1] local function go(x) if x then g.pos=Vector(x,0,0) end now=now+1 went,held=nil,nil local a=act(bot,brain,g) if a.weight==0 then return 0 end local m={commands=0} a.perform(m,bot,brain,g,a) return a.weight,m.commands,a.target.class end
local w,c,t=go(0) assert(w<10 and c==0 and went and not held) w,c=go(9.5) assert(w>2000 and c==1 and went and held=='bb') w,c=go(12) assert(w>2000 and c==1 and not went)      -- comes nearer, throws, stands
energy=10 w,c=go() assert(w>2000 and c==0 and held=='bb') energy=100 view=Vector(0,0,1) w,c=go() assert(c==0) view=Vector(1,0,0)
cc.hidden=true w,c=go() assert(w<10 and went and c==0) cc.sighted=false assert(go()==0) cc.hidden=nil cc.sighted=nil doors=false assert(go(0)==0) assert(go(12)>2000) doors=true
local m=add('Marine',14,1,true) assert(go()<10) m.dead=true local l=add('Lerk',10,2,true) assert(go()>2000) l.hp=.3 assert(go()<10) l.hp=1
g.hp=.4 assert(go()==0) g.hp=1 bile=false assert(go()==0) bile=true cc.safe=true assert(go()==0) cc.safe=nil
local p=add('PowerPoint',16,1) w,c,t=go() assert(t=='CommandStation') cc.dead=true w,c,t=go() assert(t=='PowerPoint') TEHBotHasHumanOrder=function() return true end assert(go()==0)""")
print("Gorge bots bile buildings passed")
