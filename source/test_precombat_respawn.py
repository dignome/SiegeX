"""The wait after a death in pre-combat, and that nobody waiting is left behind however pre-combat ends. Runs the real Server.lua."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
src=(Path(__file__).resolve().parents[1]/"output/lua/siegex/precombat/Server.lua").read_text(encoding="utf-8-sig")
PRE="""
clock=100 sent={} handles={} nextId=1 said={} players={} bodies=0
function noop() end
local V={} V.__index=V function Vector(x,y,z) if type(x)=='table' then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end
V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function V:GetLengthSquared() return self.x^2+self.y^2+self.z^2 end function V:GetLength() return math.sqrt(self:GetLengthSquared()) end
Script={Load=noop} function Angles(a,b,c) return {yaw=b} end Coords={GetTranslation=noop} function CreateRagdoll() bodies=bodies+1 end
CollisionRep,PhysicsMask={},{} function EntityFilterAll() end SiegeXWater={surface=noop} function GetEntitiesWithinRange() return {} end
Shared={GetTime=function() return clock end,GetEntity=function(id) return handles[id] end,Message=function(m) said[#said+1]=m end,
 TraceRay=function(a) return {fraction=.5,normal={y=1},endPoint=Vector(a.x,0,a.z)} end,CollideBox=function() return false end}
Server={GetOwner=function(p) return p.client end,SendNetworkMessage=function(c,name,msg) if name=='SXPracticeWait' then sent[#sent+1]=msg.ends elseif name=='DeathMessage' then feed[#feed+1]={to=c,msg=msg} end end}
feed={} kDeathMessageIcon={None=1,Rifle=2}
SiegeXLifetime={try=function(l,fn,...) return pcall(fn,...) end,live=noop}
kSiegeConfig={} kTechId=setmetatable({None=1},{__index=function() return 2 end}) kDamageType={Normal=1} function LookupTechData() end
function GetDamageByType(t,a,d,amount) return nil,t:isa('Exo') and amount or 0,amount end
function HasMixin() return false end function ForEachChildOfType() end function GetEntities() return players end function DestroyEntity() end
AlienTeam={GetNumDroppedGorgeStructures=noop} Gorge={} ScoringMixin={AddScore=noop} DropStructureAbility={CreateStructure=noop,DropStructure=noop}
SiegeXRooms={{name='Test',hazard=-2}}
M={} M.__index=M function M:GetTeam() return {GetDeathMessage=function(_,killer,icon,target) return {killer=killer,icon=icon,target=target} end} end
function M:isa(n) return n=='Player' or n==self.kind end function M:GetId() return self.id end
function M:GetOrigin() return self.pos end function M:SetOrigin(v) self.pos=Vector(v) end function M:GetTeamNumber() return self.team end
function M:GetIsAlive() return not self.dead end function M:GetHealth() return self.hp end function M:SetHealth(v) self.hp=v end
function M:GetMaxHealth() return 100 end function M:GetArmor() return self.ar or 0 end function M:SetArmor(v) self.ar=v end function M:GetMaxArmor() return self.kind=='Exo' and 100 or 0 end
function M:HandleAttacks_calls() end function M:GetMapName() return self.kind end function M:GetClassName() return self.kind end function M:GetResources() return 5 end
function M:GetEyePos() return self.pos end function M:GetViewAngles() return {yaw=0} end function M:DestroyWeapons() end function M:TriggerEffects() end
function M:BlockMove() self.blocked=true end function M:RetrieveMove() self.blocked=false end function M:GetArmorAmount() return 0 end
for _,k in ipairs({'SetVelocity','SetBaseViewAngles','SetViewAngles','SetResources','SetMaxArmor','ClearUpgrades','GiveUpgrade','DestroyWeapons','GiveItem'}) do M[k]=noop end
for _,n in ipairs({'Marine','JetpackMarine','Exo','Skulk','Lerk'}) do _G[n]=setmetatable({kMapName=n},{__index=M}) end
function body(kind,team,client,pos) local p=setmetatable({id=nextId,team=team,kind=kind,client=client,hp=100,ar=kind=='Exo' and 100 or 0,pos=Vector(pos)},{__index=_G[kind]})
 nextId=nextId+1 handles[p.id]=p client.player=p players[#players+1]=p return p end
-- Replace gives a new body, as in the game; with "stuck" it fails and the old one stays.
SiegeXLifetime.replace=function(p,name,team,keep,pos) if stuck then return end handles[p.id]=nil p.gone=true
 for i,q in ipairs(players) do if q==p then table.remove(players,i) break end end return body(name,team,p.client,pos) end
P={sessions={},forms={a='Skulk',b='Lerk'},toys={},plan={safe=23.5,spawn=25,pad=29,shop=29,x=32,z=22},room={layout=1,blue=Vector(500,0,0),amber=Vector(600,0,0)}}
P.world=function(v) return v end P.yaw=function() return 0 end P.side=function(t) return t==1 and -1 or 1 end
P.offset=function(p) return p:GetOrigin() end P.safe=function(p) return p.pos.x*P.side(p.team)>=23.5 end P.inside=function(p) return p.pos and p.pos.x<100 end
P.onPad=function(pos,c,r) local d=pos-c return math.abs(d.y)<1.6 and d.x*d.x+d.z*d.z<=r*r end P.pad=function(t) return t==1 and P.room.blue or P.room.amber end
P.attempted=true SiegeXPractice=P door=1000 started=true
rules={GetGameStarted=function() return started end,GetSiegeDoorTimes=function() return door end,GetGameStartTime=function() return 0 end}
"""
POST="""
function step(t) clock=clock+t P.nextTick=0 P.tick(rules) end
function join(team,kind) local c={GetIsVirtual=function() return false end}
 local p=body(kind,team,c,Vector(P.side(team)*25,0,0))
 local s={player=p,playerId=p.id,team=team,score={kills=0},origin=Vector(team==1 and 500 or 600,0,0),yaw=0,class=kind,hp=77,armor=3,weapons={},upgrades={},proto={},traits={},hives={},form='Skulk'}
 P.sessions[c]=s return c,s end
function gun(p) return {isa=function() return false end,GetParent=function() return p end} end
function hit(a,b,n) return P.damage(gun(a.player),n or 1000,b.player) end
function home(c,team) local p=c.player return not P.sessions[c] and not p.blocked and p.pos.x>=490 and not p.gone and p:GetIsAlive() end
"""
def world():
    lua=LuaRuntime(); lua.execute(PRE); lua.execute(src); lua.execute(POST); lua.execute("m,ms=join(1,'Marine') k,ks=join(2,'Skulk')"); return lua
# Three seconds: held at the own end, safe, one kill counted, then on again at full strength with protection.
world().execute("""
m.player.pos=Vector(3,0,4) hit(k,m) local p=m.player
assert(p.blocked and P.safe(p) and ks.score.kills==1 and p.hp==100 and #sent==1 and sent[1]==103 and bodies==1 and not ms.shieldEnds)
hit(k,m) hit(k,m) assert(ks.score.kills==1 and p.hp==100 and p:GetIsAlive()) assert(P.knockout(p) and #sent==1)
p.pos=Vector(-25,6,0) step(1) assert(p.blocked and p.pos.y<1)                 -- a Jetpack
step(1.9) assert(p.blocked) step(.2) assert(not p.blocked and sent[2]==0 and P.sessions[m] and P.safe(p) and ms.shieldEnds==clock+8)
assert(not P.buyMarine(p,{}))""")
# No purchases meanwhile. Self-destruct, lava and an Exo wait too; walking into the other end does not cost anything.
world().execute("""
hit(m,k) assert(k.player.blocked and not P.buyAlien(k.player,{'a'})) step(3.1) assert(not k.player.blocked)
assert(P.knockout(m.player) and m.player.blocked) step(3.1) m.player.pos=Vector(0,-3,0) step(.1) assert(m.player.blocked) step(3.1) assert(not m.player.blocked)
m.player.pos=Vector(26,0,0) step(.1) assert(not m.player.blocked and P.safe(m.player))
step(8.1) local e,es=join(1,'Exo') hit(k,e) assert(e.player.blocked and e.player.ar==100) step(3.1) assert(not e.player.blocked)""")
# The kill feed: to everybody in the arena and nobody else, weapon and killer; lava with and without somebody to thank.
world().execute("""
out=body('Marine',1,{GetIsVirtual=function() return true end},Vector(600,0,0)) local rifle=gun(k.player) rifle.GetDeathIconIndex=function() return 2 end
local victim=m.player P.damage(rifle,10,victim) assert(#feed==0) P.damage(rifle,1000,victim)
assert(#feed==2 and feed[1].to~=feed[2].to) for _,f in ipairs(feed) do assert(f.to~=out.client and f.msg.killer==k.player and f.msg.target==victim and f.msg.icon==2) end
feed={} P.damage(rifle,1000,victim) assert(#feed==0)                          -- already waiting
step(3.1) step(8.1) feed={} victim.pos=Vector(0,-3,0) step(.1) assert(#feed==2 and not feed[1].msg.killer and feed[1].msg.icon==1)
step(3.1) step(8.1) feed={} P.damage(rifle,10,victim) victim.pos=Vector(0,-3,0) step(.1) assert(#feed==2 and feed[1].msg.killer==k.player and feed[1].msg.icon==2)
rifle.GetDeathIconIndex=function() error('no picture') end step(3.1) step(8.1) feed={} P.damage(rifle,1000,victim) assert(feed[1].msg.icon==1)
M.GetTeam=function() error('no team') end step(3.1) step(8.1) hit(k,m) assert(victim.blocked)   -- a failing feed changes nothing""")
# A Gorge scores for what it put down (Hydra, Whip: sxBuilder) and what that sends out or it owns (Whip bomb, Babblers, mine,
# spores: owner), also after it went back to its end and as whatever player it is by then. Not for a hit on its own side.
world().execute("""
HasMixin=function(e,n) return n=='Owner' and e.GetOwner~=nil end local no=function() end
local function thing(o) o.isa=no o.GetParent=no return o end
local hydra=thing({sxBuilder=ks}) local bomb=thing({GetOwner=function() return k.player end})
P.damage(hydra,1000,m.player) assert(ks.score.kills==1 and m.player.blocked) step(3.1) step(8.1) k.player.pos=Vector(0,0,0)
P.damage(bomb,1000,m.player) assert(ks.score.kills==2) step(3.1) step(8.1) hit(m,k) assert(k.player.blocked) P.damage(hydra,1000,m.player) assert(ks.score.kills==3) step(3.1) step(8.1)
P.damage(hydra,10,m.player) m.player.pos=Vector(0,-3,0) step(.1) assert(ks.score.kills==4)
local f,fs=join(2,'Skulk') P.damage(hydra,1000,f.player) assert(ks.score.kills==4 and not f.player.blocked)""")
# Setting: 0 is at once, others as given.
world().execute("""kSiegeConfig.preCombatRespawn=0 hit(k,m) assert(not m.player.blocked and ms.shieldEnds and #sent==0)
kSiegeConfig.preCombatRespawn=6 hit(m,k) hit(k,m) step(8.1) hit(k,m) step(5) assert(m.player.blocked) step(1.1) assert(not m.player.blocked)""")
# Pre-combat goes away in the middle of the wait: everybody is back at the base, free to move, with what he had.
ends={'front doors about to open':"door=clock+29 step(.1)",'doors opened early':"rules.frontDoors=true step(.1)",'switched off':"kSiegeConfig.preCombatEnabled=false step(.1)",
      'round over':"started=false step(.1)",'round reset':"P.reset()"}
for why,code in ends.items():
    world().execute("x,xs=join(1,'Marine') m.player.pos=Vector(0,0,0) hit(k,m) step(1) hit(ks and k,x) assert(m.player.blocked and x.player.blocked) "+code+
        " for _,c in ipairs({m,k,x}) do assert(home(c),'left behind') assert(c.player.hp==77) end assert(next(P.sessions)==nil and not P.room) assert(sent[#sent]==0)")
# An admin ends it: told ten seconds before, or at once; nobody new meanwhile, not opened again this round, the next round is not touched.
END="GetGamerules=function() return rules end "
world().execute(END+"""step(.1) assert(P.room.ends==door-30) local text=P.finish(10) assert(text:find('ends in 10 seconds'),text) step(0) assert(P.room.ends==clock+10)
assert(P.finish(10):find('already ends in 10')) step(9) assert(P.sessions[m] and P.room and P.finish(10):find('already ends in 1 ')) step(1.1) assert(home(m) and home(k) and not P.room)
assert(P.finish(0)=='There is no pre-combat to end.') step(50) assert(not P.room and P.attempted)
started=false step(.1) assert(not P.attempted and not P.endAt)""")
world().execute(END+"P.finish(10) step(2) assert(P.finish(0):find('ends now')) step(.1) assert(home(m) and home(k) and not P.room)")
world().execute(END+"door=clock+35 assert(P.finish(10):find('already ends in 5')) assert(P.finish(0):find('ends now')) step(.1) assert(not P.room)")
world().execute(END+"started=false assert(P.finish(0)=='There is no pre-combat to end.')")
world().execute(END+"P.finish(10) rules.GetGameStartTime=function() return 1 end step(11) assert(P.sessions[m] and P.room)")      # another round
# Seconds before the front doors: a setting. Changed while it runs there are ten seconds left, never more than there were.
world().execute("kSiegeConfig.preCombatEndBefore=60 door=clock+65 step(4) assert(P.room and P.sessions[m]) step(1.1) assert(home(m) and home(k) and not P.room)")
world().execute("kSiegeConfig.preCombatEndBefore=10 door=clock+29 step(18) assert(P.room) step(1.1) assert(not P.room)")
world().execute("""door=clock+100 step(1) assert(P.room.ends==door-30) kSiegeConfig.preCombatEndBefore=150 step(1) local at=P.room.ends assert(at==clock+10)
step(5) kSiegeConfig.preCombatEndBefore=160 step(1) assert(P.room.ends==at) step(3) assert(P.sessions[m]) step(1.1) assert(home(m) and not P.room)""")
world().execute("door=clock+100 step(1) kSiegeConfig.preCombatEndBefore=150 step(1) kSiegeConfig.preCombatEndBefore=20 step(1) assert(P.room.ends==door-20) step(50) assert(P.room)")
world().execute("door=clock+100 step(1) kSiegeConfig.preCombatEndBefore=150 step(1) rules.frontDoors=true step(.1) assert(not P.room)")
world().execute(END+"door=clock+100 step(1) kSiegeConfig.preCombatEndBefore=150 step(1) assert(P.finish(0):find('ends now')) step(.1) assert(not P.room)")
# The way out takes 0.75 s on the pad. Running over it does nothing, and stepping off starts the time again.
world().execute("""
local p=m.player p.pos=Vector(-29,0,0) step(.1) step(.5) assert(P.sessions[m]) p.pos=Vector(-25,0,0) step(.1) assert(P.sessions[m])
p.pos=Vector(-28,0,1) step(.1) step(.7) assert(P.sessions[m]) step(.1) assert(home(m) and P.sessions[k])
k.player.pos=Vector(-29,0,0) step(.1) step(1) assert(P.sessions[k])                     -- the other team's pad is none
hit(k,k) k.player.pos=Vector(29,0,0) kSiegeConfig.preCombatExit=0 step(.1) assert(home(k))""")
# Even when a body cannot be exchanged, and for one who leaves the pad's queue, the team or the server meanwhile.
world().execute("hit(k,m) stuck=true P.reset() assert(home(m) and home(k) and next(P.sessions)==nil)")
world().execute("hit(k,m) kSiegeConfig.preCombatAFK=1 local still={move=Vector(0,0,0),commands=0,yaw=0,pitch=0} P.noteInput(m.player,still) step(.1) P.noteInput(m.player,still) step(1.2) assert(not P.sessions[m] and not m.player.blocked and m.player.pos.x>=490)")
world().execute("hit(k,m) handles[m.player.id]=nil step(.1) assert(not P.sessions[m]) hit(m,k) k.player.team=1 step(.1) assert(not P.sessions[k] and not k.player.blocked)")
print("Pre-combat respawn wait: held, safe, one kill, refill, setting, five ways pre-combat ends, failed exchange, AFK, disconnect, kill feed and a Gorge's buildings passed")
