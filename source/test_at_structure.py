"""An Onos or Lerk bot at a structure: stays and bites when a blow gets there, goes on when none does. No arguments."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
code=(Path(__file__).resolve().parents[1]/'output/lua/siegex/field/AtStructure.lua').read_text()
vm=LuaRuntime(); vm.execute("""
V={} V.__index=V function Vector(x,y,z) if type(x)=='table' then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
V.__mul=function(a,n) return Vector(a.x*n,a.y*n,a.z*n) end function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end function V:DotProduct(b) return self.x*b.x+self.y*b.y+self.z*b.z end function V:CrossProduct(b) return Vector(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x) end function V:GetUnit() return self*(1/self:GetLength()) end
Server={} kSiegeConfig={} now=1 traces=0 CollisionRep={} PhysicsMask={} Move={PrimaryAttack=1,MovementModifier=2,Jump=4} function EntityFilterOne() end function GetEnemyTeamNumber(t) return 3-t end
-- The station: a box 1.4 m to each side and 3.3 m high round the origin.
cc={GetIsAlive=function() return not dead end,GetId=function() return 7 end,GetClassName=function() return 'CommandStation' end,GetOrigin=function() return Vector(0,0,0) end,GetEngagementPoint=function() return Vector(0,1.46,.75) end}
function GetEntitiesWithMixinForTeamWithinRange(_,t,p,r) assert(t==1) return p:GetLength()<=r and {cc} or {} end
Shared={GetEntity=function(i) return i==7 and cc or nil end,GetTime=function() return now end,TraceRay=function(a,b) traces=traces+1 for i=0,100 do local p=a+(b-a)*(i/100) if math.abs(p.x)<1.4 and math.abs(p.z)<1.4 and p.y<3.3 and p.y>0 then return {entity=cc} end end return {} end}
rush=Vector(0,0,0) notes={} SiegeXFieldBots={alien=function(p) return p.team==2 end,note=function(m) notes[#notes+1]=m end}
onos={team=2,pos=Vector(0,0,-6),gun='Gore',isa=function(s,c) return c==(s.class or 'Onos') end,GetTeamNumber=function(s) return s.team end,GetOrigin=function(s) return s.pos end,GetEyePos=function(s) return s.pos+Vector(0,2.5,0) end,GetName=function() return 'Bot' end,GetBaseViewAngles=function() return {yaw=0} end,GetVelocity=function() return rush end,GetViewCoords=function() return {zAxis=Vector(0,0,1)} end,GetActiveWeapon=function(s) return {isa=function(_,c) return c==s.gun end} end}
BotMotion={OnGenerateMove=function(m,p) seen={goal=m.desiredMoveTarget,view=m.desiredViewTarget,dir=m.desiredMoveDirection} if fail then error('x') end return 'view',Vector(0,0,0),false end}
motion=setmetatable({},{__index=BotMotion}) PlayerBot={GenerateMove=function(b) if b.brain then b.brain() end motion:OnGenerateMove(onos) return {commands=7,yaw=0} end,GetMotion=function() return motion end}
bot=setmetatable({brain=function() motion.desiredMoveTarget=goal motion.desiredViewTarget=cc:GetEngagementPoint() end},{__index=PlayerBot}) PlayerBot.GetPlayer=function() return onos end goal=Vector(0,0,0)
""")
vm.execute(code)
vm.execute("""function step(z,x) onos.pos=Vector(x or 0,0,z) now=now+1 return bot:GenerateMove().commands end
assert(step(-12)==7 and seen.goal==goal) assert(step(-8)==5 and seen.goal==goal) assert(step(-4)==5 and seen.goal==goal)      -- no charge in the last 9 m
            -- too far: on it walks
motion.unstuckUntil=99 motion.lastStuckPos=1 motion.lastStuckTime=1 motion.desiredMoveDirection=5
assert(step(-2.3)==1 and seen.goal==nil and seen.dir==nil and seen.view) assert(motion.desiredMoveTarget==goal and motion.unstuckUntil==0 and not motion.lastStuckPos and #notes==1)
for _,p in ipairs({{2.3,0},{0,2.3},{0,-2.3},{1.9,1.9},{-1.9,-1.9}}) do assert(step(p[1],p[2])==1,p[1]..' '..p[2]) end assert(#notes==1)
local n=traces for i=1,10 do now=now+.01 bot:GenerateMove() end assert(traces==n)                -- the answer is kept
onos.gun='BoneShield' assert(step(-2.3)==5) onos.gun='Gore' onos.class='Fade' assert(step(-2.3)==7) onos.class=nil onos.team=1 assert(step(-2.3)==7) onos.team=2 dead=true assert(step(-2.3)==7) dead=false
fail=true assert(not pcall(step,-2.3)) assert(motion.desiredMoveTarget==goal) fail=false""")
# The Lerk: 2.6 m up it flies at the station at 9 m/s. Far off it flaps, near it comes down, in reach it brakes and bites. A shotgun's retreat and a hidden station are left alone.
vm.execute("""onos.class='Lerk' onos.gun='LerkBite' local speed,look=Vector(0,0,9),Vector(0,0,1) onos.GetVelocity=function() return speed end onos.GetViewCoords=function() return {zAxis=look} end onos.GetEyePos=function(s) return s.pos+Vector(0,.5,0) end notes={} motion.sxAtNoted=nil
local function at(z,y) onos.pos=Vector(0,y or 1,z) now=now+1 return bot:GenerateMove().commands end
assert(at(-12)==7) assert(at(-4.5)==3 and seen.goal==goal and #notes==0) assert(at(-2.2)==1 and seen.goal==nil and #notes==1)
local v,m=motion:OnGenerateMove(onos) assert(m.z==-1 and m.y==0) speed=Vector(0,-3,.5) v,m=motion:OnGenerateMove(onos) assert(m.z==0)
motion.desiredViewTarget=nil motion.sxAt.seen=now assert(motion:OnGenerateMove(onos) and motion.sxHold) now=now+1 motion:OnGenerateMove(onos) assert(not motion.sxHold)
bot.brain=function() motion.desiredMoveTarget=Vector(0,0,-18) motion.desiredViewTarget=cc:GetEngagementPoint() end assert(at(-2.2)==7 and at(-4.5)==7)
bot.brain=function() motion.desiredMoveTarget=goal motion.desiredViewTarget=cc:GetEngagementPoint() end look=Vector(0,0,-1) assert(at(-2.2)==1)
kSiegeConfig.botLerkBite=false assert(at(-2.2)==7) kSiegeConfig.botLerkBite=nil assert(at(-2.2)==1)""")
# What came of the blows, for the log; and an Onos that strikes the station is not sent on to another building.
vm.execute("""onos.class=nil onos.gun='Gore' notes={} hp=3300 cc.isa=function() return false end sweep=cc function HasMixin() return true end onos.GetId=function() return 50 end
cc.GetHealth=function() return hp end cc.GetArmor=function() return 0 end cc.GetTeamNumber=function() return 1 end
Gore={Attack=function(s,p) if sweep then hp=hp-180 end return sweep~=nil,nil,sweep end}""")
vm.execute(code)
vm.execute("""bot.brain=function() motion.desiredMoveTarget=goal motion.desiredViewTarget=cc:GetEngagementPoint() end
step(-2.3) for i=1,5 do now=now+1 if i==3 then sweep=nil else sweep=cc end Gore:Attack(onos) end assert(#notes<=1)
onos.gun='BoneShield' now=now+6 bot:GenerateMove() assert(notes[#notes]=='aliens: Bot struck at the CommandStation for 4 s: 4 of 5 blows landed, its health and armour went from 3300 to 2580',notes[#notes])
local n=#notes now=now+9 bot:GenerateMove() assert(#notes==n) Gore:Attack({team=1,GetId=function() return 9 end}) assert(#notes==n)
onos.gun='Gore' kTeam1Index=1 other={GetIsAlive=function() return true end,GetId=function() return 8 end,isa=function() return false end,GetOrigin=function() return Vector(5,0,0) end,GetClassName=function() return 'InfantryPortal' end}
GetEntitiesWithMixinForTeamWithinRange=function(_,_,p,r) return {cc,other} end local entity=Shared.GetEntity Shared.GetEntity=function(i) return i==8 and other or entity(i) end
SiegeXFieldBots.canReach=function(_,_,to) return to.x==5 end kOnosBrainObjectives={function() return {name='SiegePush',target=cc,perform=function(m,b,br,p,a) hit=a.target end} end}""")
vm.execute((Path(__file__).resolve().parents[1]/'output/lua/siegex/field/PushTarget.lua').read_text())
vm.execute("""local function push() local a=kOnosBrainObjectives[1]() a.perform(nil,nil,nil,onos,a) return hit end
step(-2.3) assert(push()==cc) now=now+2 assert(push()==cc) now=now+2 assert(push()==other)       -- in reach; shoved off for a moment; for good
onos.sxInReach=nil step(-6) assert(push()==other)""")
# It brakes, and it strikes from a ledge beside a slim part and from the top.
vm.execute("""onos.GetVelocity=function() return rush end onos.GetViewCoords=function() return {zAxis=Vector(0,0,1)} end onos.GetEyePos=function(s) return s.pos+Vector(0,2.5,0) end rush=Vector(3,0,4) step(-2.3) local _,m=motion:OnGenerateMove(onos) assert(math.abs(m.x+.6)<.01 and math.abs(m.z+.8)<.01) rush=Vector(.5,0,.5) _,m=motion:OnGenerateMove(onos) assert(m.x==0) rush=Vector(0,0,0)
local plain=Shared.TraceRay local function hits(box,x,y,z) Shared.TraceRay=function(a,b) for i=0,200 do local p=a+(b-a)*(i/200) if box(p) then return {entity=cc} end end return {} end onos.pos=Vector(x,y,z) now=now+1 bot:GenerateMove() return motion.sxHold==nil and seen.goal==nil end
assert(hits(function(p) return p.x>.5 and p.x<1.2 and math.abs(p.z)<.3 and p.y<2.5 and p.y>0 end,0,0,-1.8))           -- only something to the side
assert(hits(function(p) return math.abs(p.x)<2 and math.abs(p.z)<2 and p.y<3.3 end,.3,3.3,-.3)) assert(hits(function(p) return math.abs(p.x)<2 and math.abs(p.z)<2 and p.y<3.3 end,0,3.3,0))
assert(not hits(function(p) return p.y<2.5 and math.abs(p.x)<2 and math.abs(p.z)<2 end,0,3.3,0)) Shared.TraceRay=plain""")
# A MAC in front of the station: the Onos stays and strikes; a wall of another building: it goes on, but does not jump at once.
vm.execute("""SiegeXFieldBots.canReach=nil notes={} motion.sxAt=nil motion.sxAtNoted=nil motion.sxLostNoted=nil onos.sxInReach=nil
local plain=Shared.TraceRay block={GetId=function() return 77 end,GetClassName=function() return what end,GetTeamNumber=function() return 1 end,isa=function(_,c) return c==what end}
Shared.TraceRay=function(a,b,_,_,skip) if what and not (skip and skip(block)) then return {entity=block} end if skip then assert(skip(onos) and not skip(cc) and not skip(nil)) end return plain(a,b) end
what='MAC' assert(step(-2.3)==1 and #notes==1) what='Player' assert(step(-2.3)==1)
what='Armory' assert(bot:GenerateMove().commands==1) now=now+.3 assert(bot:GenerateMove().commands==1 and seen.goal and notes[#notes]:find('no longer reaches the CommandStation, a Armory is in the way'),notes[#notes])
local n=#notes now=now+1 assert(bot:GenerateMove().commands==1 and seen.goal and #notes==n) now=now+4 assert(bot:GenerateMove().commands==5) what=nil assert(step(-2.3)==1) what='MAC'
cc.isa=function() return false end sweep=cc hp=3300 Gore:Attack(onos) sweep=block Gore:Attack(onos) now=now+5 bot:GenerateMove() assert(notes[#notes]:find('1 of 2 blows landed %(1 hit something else: MAC%)'),notes[#notes])""")
# A teammate in front: the blow goes past it, only at the structure it stands at, and the game's own function is put back.
vm.execute("""what=nil local given stockMelee=function(w,p,d,r,c,a,f) given=f return true,cc end AttackMeleeCapsule=stockMelee
Gore.Attack=nil Gore={Attack=function(s,p) local h,t=AttackMeleeCapsule(s,p,90,1.7) return h,nil,t end}
mate={isa=function(_,c) return c=='Player' or c=='Onos' end,GetTeamNumber=function() return 2 end} marine={isa=function(_,c) return c=='Player' end,GetTeamNumber=function() return 1 end}
check=function(want) given=nil assert(select(3,Gore:Attack(onos))==cc) assert((given~=nil)==want) assert(AttackMeleeCapsule==stockMelee) return given end""")
vm.execute(code)
vm.execute("""bot.brain=function() motion.desiredMoveTarget=goal motion.desiredViewTarget=cc:GetEngagementPoint() end now=now+5 step(-2.3)
local f=check(true) assert(f(mate) and f(onos) and f(Gore) and not f(marine) and not f(nil) and not f({isa=function() return false end}))
now=now+2 check(false) step(-2.3) check(true) AttackMeleeCapsule=function() error('x') end stockMelee=AttackMeleeCapsule assert(not pcall(Gore.Attack,Gore,onos)) assert(AttackMeleeCapsule==stockMelee)""")
print('Onos and Lerk at a structure passed')
