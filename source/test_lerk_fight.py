"""Lerk bots against players: aim, height and shotguns (field/LerkFight.lua), against TEH's own BotAim numbers. No arguments."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
code=(Path(__file__).resolve().parents[1]/'output/lua/siegex/field/LerkFight.lua').read_text()
def world(new=False):
    w=LuaRuntime(); w.execute("""
V={} V.__index=V function Vector(x,y,z) if type(x)=='table' then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end
Server={} kSiegeConfig={botLerkBiteAim=40,botLerkSpikeAim=46,botLerkFightHeight=2.1,botLerkShotgunRange=16} said={} CollisionRep={} PhysicsMask={} Move={Jump=1,Crouch=2} function EntityFilterAll() end
function AddMoveCommand(a,b) return bit.bor(a,b) end function RemoveMoveCommand(a,b) return bit.band(a,bit.bnot(b)) end
SiegeXFieldBots={alien=function(p) return p.team==2 end} kBotAccWeaponGroup={LerkBite=1,LerkSpikes=2,Swipe=3}
BotAim={kAccuracies={{15,20,25,30,35,40,60},{14.5,16.5,21,25,28.5,28.5,28.5},{28,32,38,42,48,55,62}}} BotAim.__index=BotAim tier=1
function BotAim:GetAccuracyGoal(g) if boom then error('x') end return self.kAccuracies[g][tier] end
floor=0 side=0 ceiling=1 Pathing={GetClosestPoint=function(p) return Vector(p.x+side,floor,p.z) end}
marine={kind='Player',pos=Vector(0,0,0),GetIsAlive=function() return true end,isa=function(s,c) return c==s.kind end,GetOrigin=function(s) return s.pos end}
Shared={Message=function(m) said[#said+1]=m end,GetEntity=function() return marine end,TraceRay=function() return {fraction=ceiling} end}
function GetDistanceToTouch(a,e) return (a-e:GetOrigin()):GetLengthXZ() end
lerk={team=2,kind='Lerk',pos=Vector(5,1,0),fight=true,isa=function(s,c) return c==s.kind end,GetOrigin=function(s) return s.pos end,GetEyePos=function(s) return s.pos end,GetIsInCombat=function(s) return s.fight end,GetIsOnGround=function(s) return s.ground end}
motion={SetDesiredMoveDirection=function(m,v) m.dir=v end,SetDesiredMoveTarget=function(m,p) if p~=m.desiredMoveTarget then m.forcePathRegen=true end m.desiredMoveTarget=p end} commands=1
PlayerBot={GenerateMove=function() return {commands=commands} end} bot=setmetatable({GetPlayer=function() return lerk end,GetMotion=function() return motion end,GetBotCanSeeTarget=function() return not hidden end},{__index=PlayerBot})
aim=setmetatable({owner=bot},BotAim) threats={numShotguns=1}
brain={GetSenses=function() return {Get=function() return threats end} end}
-- TEH: the path from the hive at x 60 to the marine, and off to its first point.
start=60 function path() local p={} for x=start,0,-4 do p[#p+1]=Vector(x,1,0) end return p end
kLerkBrainActions={function() return {name='Attack',weight=1,bestMem={entId=1},perform=function(move,b,br) br.savedPathPoints=path() br.savedPathPoints[1].y=21 motion.dir=1 motion:SetDesiredMoveTarget(br.savedPathPoints[1]) return 'done' end} end,function() return {name='SporeHostiles',perform=function() motion.desiredMoveTarget=nil end} end}
kLerkBrainObjectives={function() return {name='SiegePush',perform=function(m,b,br) pushed=br.savedPathPoints==nil return 5 end} end,function() return {name='Retreat',perform=function(m,b,br) kept=br.savedPathPoints~=nil end} end}
""")
    if new: w.execute("function BotPathing_FindPathBlocker() end")
    w.execute(code); return w
w=world(); w.execute("""
assert(aim:GetAccuracyGoal(1)==40 and aim:GetAccuracyGoal(2)==46 and aim:GetAccuracyGoal(3)==28) tier=7 assert(aim:GetAccuracyGoal(1)==61 and aim:GetAccuracyGoal(2)==57)
assert(BotAim.kAccuracies[1][1]==15 and BotAim.kAccuracies[2][1]==14.5) boom=true assert(not pcall(aim.GetAccuracyGoal,aim,1)) assert(BotAim.kAccuracies[1][1]==15) boom=nil
kSiegeConfig.botLerkBiteAim=90 assert(aim:GetAccuracyGoal(1)==100) kSiegeConfig.botLerkBiteAim=0 assert(aim:GetAccuracyGoal(1)==60) kSiegeConfig.botLerkBiteAim=40 lerk.kind='Onos' assert(aim:GetAccuracyGoal(1)==60) lerk.kind='Lerk'
local function go(y,to) lerk.pos=Vector(5,y,0) motion.desiredMoveTarget=to return bot:GenerateMove().commands end
assert(go(1)==1 and go(2)==1 and go(2.3)==0 and go(12)==2)
assert(go(12,Vector(0,1,0))==2) assert(go(6,Vector(0,8,0))==1) assert(go(12,Vector(0,8,0))==2)      -- up to a goal that is up there
side=6 assert(go(12)==1) side=0 lerk.fight=false assert(go(12)==1) lerk.fight=true lerk.ground=true assert(go(12)==1) lerk.ground=false lerk.team=1 assert(go(12)==1) lerk.team=2
kSiegeConfig.botLerkFightHeight=0 assert(go(12)==1) kSiegeConfig.botLerkFightHeight=2.1 assert(#said==0)
local function fight() lerk.pos=Vector(5,1,0) local a=kLerkBrainActions[1]() assert(a.perform({},bot,brain,lerk,a)=='done') return motion.desiredMoveTarget end
local p=fight() assert(motion.dir==nil and p.x==16 and math.abs(p.y-3.4)<.01,p.x..' '..p.y) ceiling=.5 brain.sxBackOff=nil assert(math.abs(fight().y-2.2)<.01) ceiling=1
kSiegeConfig.botLerkShotgunRange=22 start=20 p=fight() assert(p.x==20 and math.abs(p.y-3.4)<.01,p.x..' '..p.y) start=60
kSiegeConfig.botLerkShotgunRange=16 p=fight() motion.forcePathRegen=false marine.pos=Vector(-.5,0,0) start=60.5 assert(fight()==p and not motion.forcePathRegen) marine.pos=Vector(0,0,0) start=60      -- no new path while the place stays
kSiegeConfig.botLerkShotgunRange=22 assert(fight().x==24) kSiegeConfig.botLerkShotgunRange=0 assert(fight().x==60) kSiegeConfig.botLerkShotgunRange=16
threats.numShotguns=0 assert(fight().x==60) threats.numShotguns=1 hidden=true assert(fight().x==60) hidden=nil marine.kind='Sentry' assert(fight().x==60) marine.kind='Player'
brain.sxMove=function(from,to,b,br,m) flown=to end fight() assert(flown.x==16) brain.sxMove=nil
kLerkBrainActions[2]().perform()
brain.savedPathPoints=path() kLerkBrainObjectives[2]().perform({},bot,brain) assert(kept) assert(kLerkBrainObjectives[1]().perform({},bot,brain)==5 and pushed)""")
# Build 347 without TEH: only the aim.
w=world(True); w.execute("""assert(aim:GetAccuracyGoal(1)==40) lerk.pos=Vector(5,12,0) assert(bot:GenerateMove().commands==1) local a=kLerkBrainActions[1]() a.perform({},bot,brain,lerk,a) assert(motion.desiredMoveTarget.x==60)""")
print("Lerk bots in a fight passed")
