"""Hits in pre-combat run through the real DamageMixin of the game and of TEH, and the test dummy (Dummy.lua).
Arguments: the game's ns2/lua folder, the lua folder of TEH's siege pack."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
here = Path(__file__).resolve().parent; root = here.parent / "output/lua"
game, teh = Path(sys.argv[1]), Path(sys.argv[2])
read = lambda p: p.read_text(encoding="utf-8-sig", errors="replace").replace("\r\n", "\n")
stand = read(here / "test_precombat_respawn.py")
PRE = re.search(r'PRE="""(.*?)"""', stand, re.S).group(1); POST = re.search(r'POST="""(.*?)"""', stand, re.S).group(1)
MOCK = r"""
function PROFILE() end function CreateMixin(m) return m or {} end function ConditionalValue(a,b,c) if a then return b end return c end function VectorIsFinite() return true end
kHealthPointsPerArmor=2 kHitEffectRelevancyDistance=40 kAlienTeamType,kMarineTeamType,kNeutralTeamType,kTeamReadyRoom=2,1,0,0 kDamageType={Normal=1,Light=2,Heavy=3} kRoboticMarineVariantIds={}
table.icontains=function(t,v) for _,x in ipairs(t) do if x==v then return true end end end table.removevalue=function(t,v) for i=#t,1,-1 do if t[i]==v then table.remove(t,i) end end end table.insertunique=table.insert ientitylist=ipairs
Shared.GetEntitiesWithClassname=function() return {} end function GetEntitiesForTeam(k) return k=='Commander' and {chief} or {} end
effects={} numbers={} sounds={} marks={} felt={}
function GetEntitiesWithinRange(k,at,r) return k=='Player' and r==40 and players or {} end
Server.SendNetworkMessage=function(c,n,m) if n=='HitEffect' then effects[#effects+1]=c elseif n=='DeathMessage' then feed[#feed+1]=m elseif n=='Chat' then chat=m elseif n=='SXPracticeGone' then gone[#gone+1]=m end end gone={}
function BuildHitEffectMessage(p,d,s) return {surface=s} end function GetShouldSendHitEffect() return true end function GetIndexFromVector() return 1 end EntityFilterOne=EntityFilterAll
function HitSound_IsEnabledForWeapon(w) return w~='bomb' end function HitSound_RecordHit(a,t,amount) sounds[#sounds+1]={a=a,t=t,amount=amount} end
function SendDamageMessage(a,t,amount) numbers[#numbers+1]={a=a,t=t,amount=amount} end function SendMarkEnemyMessage(a) marks[#marks+1]=a end
function GetAreEnemies(a,b) return a.team~=b.team end function GetIsPointOnInfestation() return false end function GetIsAlienUnit(e) return e.team==2 end
for _,n in ipairs({'Combat','Flinch','Parasite'}) do _G[n..'Mixin']={OnTakeDamage=function(self,d,a,doer,at,dir,kind,quiet) assert(quiet and not self.botBrain) felt[#felt+1]={n=n,t=self,d=d,a=a} end} end
function HasMixin(e,n) if n=='Owner' then return e.GetOwner~=nil end return e.kind~=nil and (n=='Combat' or n=='Flinch' or n=='Parasite' or n=='Live' or n=='Team') end
function M:GetCanTakeDamage() return true end function M:GetTeamType() return self.team end function M:TakeDamage() error('the real one') end function M:OnTakeDamage() error('the real one') end
function M:OnDamageDone() self.done=(self.done or 0)+1 end function M:GetBaseViewAngles() return {yaw=0} end function M:GetActiveWeapon() return self.w end
Shared.TraceRay=function(a,b) if b.y<a.y-3 then return {fraction=.5,normal={y=1},endPoint=Vector(a.x,0,a.z)} end return {fraction=1} end
function GetDamageByType(t,a,d,n) return n,0,n,0 end
"""
SHOT = r"""
function shoot(a,b,n,tech,extra) local w={GetTechId=function() return tech or 'rifle' end} w.isa=function(_,k) return k==(extra and extra.kind) end w.GetParent=function() return a.player end
 for k,v in pairs(extra or {}) do w[k]=v end setmetatable(w,{__index=DamageMixin}) return w:DoDamage(n or 20,b.player,Vector(0,1,0),Vector(1,0,0),'') end
"""
dummy = read(root / "siegex/precombat/Dummy.lua"); server = read(root / "siegex/precombat/Server.lua"); hook = read(root / "sg_DamageMixin.lua")
config = read(root / "sg_Config.lua"); i = config.index("-- Does the truce hold for this one")
# As in the game: the doors are shut for as long as there is a pre-combat.
TRUCE = "kSiegeConfig.truce=true function SiegeGetDoorsShut() return true end\n" + config[i:config.index("\nend\n", i) + 5]
def world(mixin, before=()):
    lua = LuaRuntime(); lua.execute(PRE); lua.execute(MOCK); lua.execute(re.sub(r"\bClosure \[==\[.*?\]==\] \{\w*\}", "nil", read(mixin), flags=re.S))
    lua.execute(dummy + "\nGetYawFromVector=function(v) return math.atan2(v.x,v.z) end GetPitchFromVector=function() return .1 end Move={PrimaryAttack=1}")
    for code in before: lua.execute(code)
    lua.execute(server); lua.execute(TRUCE); lua.execute(hook); lua.execute(POST); lua.execute(SHOT); return lua
for name, mixin in (("standard", game / "DamageMixin.lua"), ("TEH", teh / "DamageMixin.lua")):
    w = world(mixin); w.globals().teh = name == "TEH"
    w.execute("""
m,ms=join(1,'Marine') k,ks=join(2,'Skulk') out=body('Marine',1,{GetIsVirtual=function() return true end},Vector(1,0,0)) m.player.pos=Vector(0,0,0) k.player.pos=Vector(5,0,0)
k.player.botBrain={}
assert(shoot(m,k)==false and k.player.hp==80 and #said==0,said[1])
assert(#sounds==1 and sounds[1].a==m.player and sounds[1].t==k.player and sounds[1].amount==20 and m.player.giveDamageTime==clock and m.player.done==1)
assert(#felt==3 and felt[1].d==20 and felt[1].a==m.player and k.player.botBrain and rawget(k.player,'TakeDamage')==nil)
local seen=0 for _,p in ipairs(effects) do assert(p~=m.player) seen=seen+1 end assert(seen>0) assert(not teh or #marks==1)
-- a weapon without a hit sound of its own: the numbers; a Whip's go to the Gorge and not to the chair
shoot(m,k,5,'bomb') assert(#numbers==1 and numbers[1].a==m.player and numbers[1].amount==5 and k.player.hp==75)
chief={} local real=SendDamageMessage
local whip=setmetatable({sxBuilder=ks,GetTeamNumber=function() return 2 end,GetOwner=function() return k.player end,GetParent=noop,GetTechId=function() return 'bomb' end,isa=function(_,c) return c=='Whip' end},{__index=DamageMixin})
whip:DoDamage(30,m.player,Vector(0,0,0),Vector(1,0,0),'') assert(numbers[2].a==k.player and m.player.hp==70 and SendDamageMessage==real) chief=nil
-- an Onos knocks the aim off
shoot(k,m,1,'gore',{kind='Gore'}) assert(m.player.interruptAim and m.player.interruptStartTime==clock)
-- own side, spawn protection and the wait after a death: nothing at all
local f=join(1,'Marine') sounds,felt,effects={},{},{} shoot(f,m) assert(#sounds+#felt+#effects==0)
-- the last hit counts what was left, and the death is only for show
shoot(m,k,1000) assert(#sounds==1 and sounds[1].amount==75 and ms.score.kills==1 and k.player.blocked and k.player.hp==100 and k.player:GetIsAlive() and bodies==1)
shoot(m,k) assert(#sounds==1 and k.player.hp==100) step(3.1) shoot(m,k) assert(#sounds==1)
-- Exo: armor only
local e=join(1,'Exo') e.player.pos=Vector(0,0,0) k.player.pos=Vector(5,0,0) sounds={} step(8.1) k.player.pos=Vector(5,0,0) GetDamageByType=function(t,a,d,n) return n,n,0 end shoot(k,e,30) assert(e.player.ar==70 and e.player.hp==100 and sounds[1].amount==60)
-- an error in the game's part: said once, the damage is done all the same
GetDamageByType=function(t,a,d,n) return n,0,n end HitSound_RecordHit=function() error('broken') end local hp=m.player.hp m.player.pos=Vector(0,0,0)
shoot(k,m,10) shoot(k,m,10) assert(m.player.hp==hp-20 and #said==1 and said[1]:find('broken') and rawget(m.player,'TakeDamage')==nil and SendDamageMessage==real)
-- outside the arena the game's own runs
M.TakeDamage=function() away=true return false,0 end M.GetOrigin=M.GetOrigin local x={player=body('Marine',1,{},Vector(300,0,0))} local y={player=body('Skulk',2,{},Vector(301,0,0))} HitSound_RecordHit=noop SiegeGetDoorsShut=function() return false end shoot(x,y) assert(away)""")
    # Xenocide, and pre-combat ends at that moment: seen again, at the base
    w = world(mixin); w.execute('''m=join(1,'Marine') k,ks=join(2,'Skulk') M.SetIsVisible=function(s,b) s.hidden=not b end M.SetDesiredCameraDistance=function(s,d) s.far=d end local p=k.player p.pos=Vector(4,0,0) stuck=true P.knockout(p,{isa=function(_,n) return n=='XenocideLeap' end}) assert(p.hidden and p.pos.x==4) P.reset() assert(not p.hidden and not p.blocked and p.pos.x>=490)''')
    # Whom the Scansor's tether leaves alone, and what it put down goes with him
    w = world(mixin); w.execute('''m,ms=join(1,'Marine') k,ks=join(2,'Skulk') m.player.pos=Vector(0,0,0) k.player.pos=Vector(5,0,0) local out={player=body('Marine',1,{},Vector(300,0,0))}
assert(not P.spares(k.player,m.player) and P.spares(k.player,out.player) and P.spares(out.player,k.player) and not P.spares(out.player,out.player)) m.player.pos=Vector(-25,0,0) assert(P.spares(k.player,m.player))
m.player.pos=Vector(0,0,0) P.knockout(k.player) assert(P.spares(k.player,m.player)) local web={GetId=function() return 900 end,GetMapName=function() return 'web' end} handles[900]=web P.keep(k.player,web) assert(web.sxBuilder==ks) local went DestroyEntity=function(e) went=went or e==web end P.reset() assert(went)''')
    # Burnt to death in the arena
    w = world(mixin); w.execute("LiveMixin={Kill=function() real=true end}"); w.execute(read(root / "siegex/precombat/Live.lua"))
    w.execute("""m,ms=join(1,'Marine') k,ks=join(2,'Skulk') k.player.pos=Vector(5,0,0) kGameEffect={OnFire=1} local fire=true k.player.GetIsOnFire=function() return fire end k.player.SetGameEffectMask=function() fire=false end
k.player.hp=0 LiveMixin.Kill(k.player,m.player) assert(not real and not fire and k.player.blocked and k.player.hp==100 and ms.score.kills==1 and #feed>0)
LiveMixin.Kill(k.player,nil) assert(real) real=nil P.room=nil LiveMixin.Kill(k.player,m.player) assert(real)""")
    # Xenocide with the weapon's real code: one blast, one death, a new weapon, and it can be done again
    xeno = game / "Weapons/Alien/XenocideLeap.lua" if name == "standard" else teh / "CNBalance/Weapons/Alien/XenocideLeap.lua"
    w = world(mixin); w.execute("LiveMixin={Kill=function() real=true end}"); w.execute(read(root / "siegex/precombat/Live.lua"))
    w.execute("""table.pack=nil function PrecacheAsset(n) return n end function class(n) _G[n]={} return function(b) setmetatable(_G[n],{__index=b}) _G[n].__index=_G[n] end end
BiteLeap={OnProcessMove=noop,OnDestroy=noop,GetMapName=function(s) return s.kMapName end,OnPrimaryAttack=noop} BiteLeap.__index=BiteLeap Shared.LinkClassToMap=noop IsValid=function(x) return not x.gone end
SoundEffect={kMapName='snd'} Entity={invalidId=-1} Server.CreateEntity=function() return {SetAsset=noop,SetParent=noop,Start=function(s) s.on=true end,Stop=function(s) assert(not s.gone) s.on=false end,GetIsPlaying=function(s) return s.on end} end
kXenocideEnergyCost,kXenocideRange,kXenocideDamage,kXenocideDamageType=30,9,200,1 kXenocideDamageScalarEmptyHealth,kXenocideDamageHealthScalar,kXenocideSpawnReduction=1,0,4 kTechId.XenocideFuel=77 GetIsTechUnlocked=function() return false end""")
    w.execute(read(xeno))
    w.execute("""blasts=0 m,ms=join(1,'Marine') k,ks=join(2,'Skulk') local p=k.player m.player.pos=Vector(3,0,0) p.pos=Vector(4,0,0)
local function give() local x=setmetatable({},{__index=XenocideLeap}) x.GetParent=function() return p end x.isa=function(_,n) return n=='XenocideLeap' end x.GetTechId=function() return 'xeno' end x.DoDamage=DamageMixin.DoDamage x.GetEnergyCost=function() return 0 end p.xeno=x end
give() ForEachChildOfType=function(q,n,f) if n=='XenocideLeap' and q.xeno then f(q.xeno) end end
M.GetEnergy=function() return 100 end M.DeductAbilityEnergy=noop M.GetHealthScalar=function() return 1 end M.SetBypassRagdoll=function(s,b) s.bypass=b end M.SetIsVisible=function(s,b) s.hidden=not b end M.SetDesiredCameraDistance=function(s,d) s.far=d end M.RemoveWeapon=function(s,x) assert(s.xeno==x) s.xeno=nil end
M.GiveItem=function(s,n) assert(n=='xenocide') give() given=(given or 0)+1 end M.GetWeaponInHUDSlot=function() return {GetMapName=function() return 'bite' end} end M.SetActiveWeapon=function(s,n) s.held=n end M.Kill=LiveMixin.Kill
M.TriggerEffects=function(s,n) if n=='xenocide' then blasts=blasts+1 end end GetEntitiesWithMixinWithinRange=function() return {m.player,p} end
RadiusDamage=function(list,at,r,d,doer) for _,e in ipairs(list) do doer:DoDamage(d,e,at,Vector(1,0,0),'none') end end
local function blow() local x=p.xeno x:OnPrimaryAttack(p) assert(x.xenociding) for i=1,90 do x:OnProcessMove({time=.033}) end return x end
local old=blow() assert(blasts==1 and not real and p.blocked and ms and ks.score.kills==1 and m.player.blocked and not old.xenociding)
step(.1) assert(p.xeno~=old and given==1 and p.held=='bite' and not p.bypass and p.blocked) for i=1,90 do p.xeno:OnProcessMove({time=.033}) end assert(blasts==1)
-- he stays where he blew up for a moment, unseen and safe, and waits out the rest at his own end
assert(p.far==4 and #gone==2 and gone[1].id==p.id and gone[1].ends>clock) assert(p.hidden and p.pos.x==4 and bodies==1 and not m.player.hidden and m.player.pos.x==-25) shoot(m,k,1000) assert(p.hp==100) step(1.5) assert(p.hidden and p.pos.x==4) step(.3) assert(not p.hidden and p.pos.x==25 and p.blocked and p.far==0 and gone[#gone].ends==0)
step(1.3) assert(not p.blocked and not ks.renew) step(8.1) p.pos=Vector(4,0,0) m.player.pos=Vector(3,0,0) blow() assert(blasts==2 and ks.score.kills==2 and bodies==2) P.sessions[k].stayEnds=nil p.hidden=nil  step(3.1) step(3.1) step(8.1)
-- killed while it counts: no blast at the own end
p.pos=Vector(4,0,0) m.player.pos=Vector(3,0,0) local x=p.xeno x:OnPrimaryAttack(p) x:OnProcessMove({time=.1}) local snd=x.XenocideSoundName shoot(m,k,1000) for i=1,90 do x:OnProcessMove({time=.033}) end step(.1) assert(blasts==2 and p.xeno~=x and not snd.on and #said==0,said[1])""")
    print("Pre-combat hits,", name, "passed")

# Medpacks in the arena: for a hurt marine, every so often, and the commander hears nothing of it
MED = """team={} MarineTeam={TriggerAlert=function(_,t) team[#team+1]=t return true end} AlienTeam=AlienTeam or {} AlienTeam.TriggerAlert=function(_,t) team[#team+1]=t return true end CombatMixin={GetIsUnderFire=function() return true end} CatPackMixin={GetCanUseCatPack=function() return true end} MedPack={kHealth=25} kTechId=setmetatable({None=1,MarineAlertNeedMedpack='med'},{__index=function() return 2 end})"""
VOICE = """ spoken={} sounds={} kVoiceId={Ping=1,Med=2,Ammo=3,Structure=4,Order=5,Taunt=6} kMarineVariantsBaseType={female=2} CreateVoiceMessage=function(_,v) spoken[#spoken+1]=v end StartSoundEffectOnEntity=function(n) sounds[#sounds+1]=n end
GetVoiceSoundData=function(v) return ({{},{AlertTechId='med',Sound='m',SoundFemale='f'},{AlertTechId=2},{AlertTechId=2},{AlertTechId=2},{AlertTechId=1}})[v] end """
lua = LuaRuntime(); lua.execute(PRE); lua.execute(MED + VOICE + " M.AddRegeneration=function(s) s.regen=true end M.AddHealth=function(s,n) s.meds=(s.meds or 0)+1 s.hp=math.min(100,s.hp+n) end M.GetCoords=noop"); lua.execute(server); lua.execute(POST)
lua.execute("""local m,ms=join(1,'Marine') local k=join(2,'Skulk') local e=join(1,'Exo') local p=m.player p.pos=Vector(0,0,0) k.player.pos=Vector(5,0,0) k.player.hp=10 e.player.hp=10
p.hp=70 step(.1) assert(not p.meds) p.hp=50 step(.1) assert(p.meds==1 and p.hp==75 and p.regen and p.timeLastMedpack==clock) p.hp=20 step(10) assert(p.meds==1) step(5) assert(p.meds==2 and not k.player.meds and not e.player.meds)
-- asked for: also when he is less hurt, but no sooner; not when he is well. Nothing of it gets to the team.
p.hp=90 assert(MarineTeam:TriggerAlert('med',p)==false and #team==0) step(.1) assert(p.meds==2) step(15) assert(p.meds==2) MarineTeam:TriggerAlert('med',p) step(.1) assert(p.meds==3 and p.hp==100) step(16) MarineTeam:TriggerAlert('med',p) step(.1) assert(p.meds==3)
assert(not CombatMixin.GetIsUnderFire(p) and not CatPackMixin.GetCanUseCatPack(p) and CombatMixin.GetIsUnderFire(k.player))
local out=body('Marine',1,{GetIsVirtual=noop},Vector(300,0,0)) assert(MarineTeam:TriggerAlert('med',out) and #team==1 and CombatMixin.GetIsUnderFire(out))
-- the request key: only a medpack, from the arena; the round's own marines and the aliens as ever
for v=1,5 do CreateVoiceMessage(p,v) end assert(#spoken==0 and #sounds==1 and sounds[1]=='m' and ms.medAsked==clock and #team==1) CreateVoiceMessage(p,6) assert(#spoken==1)
for v=1,5 do CreateVoiceMessage(out,v) CreateVoiceMessage(k.player,v) end assert(#spoken==6 and #sounds==2) CreateVoiceMessage(k.player,6) assert(#spoken==7) ms.medAsked=nil
assert(AlienTeam:TriggerAlert('x',k.player)==false and #team==1 and AlienTeam:TriggerAlert('x',body('Skulk',2,{GetIsVirtual=noop},Vector(300,0,0))) and #team==2)
ms.dummy={pos=p.pos,yaw=0} P.tend=noop p.hp=10 step(16) assert(p.meds==3) ms.dummy=nil kSiegeConfig.preCombatMedSeconds=0 step(1) assert(p.meds==3) kSiegeConfig.preCombatMedSeconds=5 step(.1) assert(p.meds==4) p.hp=10 step(5.1) assert(p.meds==5)""")
print("Medpacks in pre-combat passed")

shared=read(root / "siegex/precombat/Shared.lua")
# The Crag at the aliens' end: heals who is hurt and close to it, every two seconds, and shows it
part=server[server.index("-- The Crag at the aliens' end"):server.index("-- What a player in here calls out is not")]
lua=LuaRuntime(); lua.execute("""clock=0 kTechId={} function EnumToString(_,t) return t end function Clamp(v,a,b) return math.max(a,math.min(b,v)) end Crag={kHealInterval=2,kHealPercentage=.042,kMinHeal=7,kMaxHeal=42}
local mt={} function at(x) return setmetatable({x=x,GetLength=function(s) return math.abs(s.x) end},mt) end mt.__sub=function(a,b) return at(a.x-b.x) end
crag={GetOrigin=function() return at(29) end,isa=function(_,c) return c=='SXPracticeCrag' end} ents={[9]=crag} Shared={GetEntity=function(i) return ents[i] end} P={sessions={}}
function add(kind,team,x,hp,max) local p={GetOrigin=function() return at(x) end,hp=hp,isa=function(_,c) return c=='Alien' and team==2 end,GetIsAlive=function(s) return s.hp>0 end,GetHealthScalar=function(s) return s.hp/max end,GetMaxHealth=function() return max end,GetTechId=function() return kind end}
 function p:AddHealth(n,_,_,_,healer,ehp) assert(healer==nil and ehp) local was=self.hp self.hp=math.min(max,was+n) return self.hp-was end local s={team=team,p=p} P.sessions[#P.sessions+1]=s return p,s end""")
lua.execute("local shops={[9]=crag} local function current(s) return s.p end\n"+part+"\nheal=nurse")
lua.execute("""local skulk=add('Skulk',2,29,50,75) local onos=add('Onos',2,24.1,100,900) local scansor=add('Spider',2,29,50,200) local out=add('Fade',2,23.9,50,250) local marine=add('Marine',1,29,50,100)
local wait,ws=add('Lerk',2,29,50,150) ws.waitEnds=5 local bot,bs=add('Skulk',2,29,50,75) bs.dummy={} local dead=add('Gorge',2,29,0,160)
heal(10) assert(skulk.hp==60 and onos.hp==180 and math.abs(scansor.hp-58.4)<.01 and out.hp==50 and marine.hp==50 and wait.hp==50 and bot.hp==50 and dead.hp==0 and crag.healing==true)
heal(11.9) assert(skulk.hp==60) heal(12) heal(14) assert(skulk.hp==75) P.sessions={} add('Skulk',2,29,75,75) heal(16) assert(crag.healing==false) ents[9]=nil add('Skulk',2,29,5,75) heal(18) assert(P.sessions[2].p.hp==5)""")
# Shared.lua: the class itself, with the game's own two model mixins' callbacks
cls=shared[shared.index("-- The Crag at the aliens' end"):shared.index("function P.inside(p)")]
lua=LuaRuntime(); lua.execute("""function class(n) _G[n]={} return function(b) setmetatable(_G[n],{__index=b}) end end ScriptActor={OnCreate=function() end,OnInitialized=function() end,OnUpdate=function() end} Script={Load=function() end} PrecacheAsset=function(s) return s end AddMixinNetworkVars=function() end InitMixin=function() end
PhysicsType={Kinematic=1} PhysicsGroup={MediumStructuresGroup=2} Crag={kModelName='crag',kModelScale=.8,kHealEffectInterval=1} Client={} clock=0 Shared={GetTime=function() return clock end,LinkClassToMap=function(n,m,v) linked=n assert(v.healing=='boolean') end}""")
lua.execute(cls.replace("class 'SXPracticeCrag' (ScriptActor)","class('SXPracticeCrag')(ScriptActor)")+"""
local c=setmetatable({SetPhysicsType=function() end,SetPhysicsGroup=function() end,SetModel=function(s,m,g) s.m,s.g=m,g end,TriggerEffects=function(s,n) s.n=(s.n or 0)+1 assert(n=='crag_heal') end,SetPoseParam=function(s,n,v) assert(n=='grow' and v==1) end},{__index=SXPracticeCrag})
c:OnCreate() c:OnInitialized() assert(linked and c.m=='crag' and c.g:find('crag.animation_graph') and c.healing==false) c:OnUpdate(.1) assert(not c.n) c.healing=true c:OnUpdate(.1) c:OnUpdate(.1) assert(c.n==1) clock=1 c:OnUpdate(.1) assert(c.n==2)
local seen={} c:OnUpdateAnimationInput({SetAnimationInput=function(_,k,v) seen[k]=v end}) assert(seen.built and seen.alive and seen.heal) c:OnUpdatePoseParameters() local u={} c:GetCanBeUsed(nil,u) assert(u.useSuccess==false) assert(c:OnAdjustModelCoords({xAxis=1,yAxis=1,zAxis=1}).yAxis==.8)""")
print("Crag in pre-combat passed")

# The armory in there mends armor, with the real Armory of the game and of TEH
part=server[server.index("-- The game's own Armory gives"):server.index("local function shop(class")]
for name,folder in (("standard",game),("TEH",teh)):
    lua=LuaRuntime(); lua.execute("""clock=10 local mt={} function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},mt) end mt.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end mt.__index={DotProduct=function(a,b) return a.x*b.x+a.y*b.y+a.z*b.z end,GetLength=function(a) return (a.x^2+a.y^2+a.z^2)^.5 end}
function GetNormalizedVector(v) local l=v:GetLength() return Vector(v.x/l,v.y/l,v.z/l) end function HasMixin(_,n) return n~='Stun' and n~='ParasiteAble' end Coords={GetTranslation=function() end} Shared={GetTime=function() return clock end}
Armory={kHealAmount=25,kResupplyInterval=.8} Server={} kTechId=setmetatable({},{__index=function() return 1 end}) function GetArmoryShouldResupplyCombatBuilder() return false end""")
    src=read(folder/"Armory_Server.lua"); lua.execute(src[src.index("function Armory:GetTimeToResupplyPlayer"):src.index("function Armory:ResupplyPlayers()")])
    if name=="TEH":
        src=read(folder/"CNBalance/Structures/Marine/Armory.lua"); lua.execute("Armory.kWeldAmount=10")
        i=src.index("    function Armory:GetShouldResupplyPlayer(player)"); lua.execute(src[i:src.index("    local baseArmoryGetShouldResupplyPlayer",i)])
        i=src.index("    function Armory:ResupplyPlayer(player)"); lua.execute(src[i:src.index("\n    end\n",i)+9])
    lua.execute(part+"""
local function make() return setmetatable({resuppliedPlayers={},GetOrigin=function() return Vector(0,0,2) end,TriggerEffects=function(s,n) s.fx=(s.fx or 0)+1 end},{__index=Armory}) end
local a=make() mends(a) local look=1
local p={hp=90,armor=5,GetId=function() return 7 end,GetIsAlive=function() return true end,GetHealth=function(s) return s.hp end,GetMaxHealth=function() return 100 end,GetArmor=function(s) return s.armor end,GetMaxArmor=function() return 30 end,
 GetOrigin=function() return Vector(0,0,0) end,GetViewAngles=function() return {GetCoords=function() return {zAxis=Vector(0,0,look)} end} end,GetNumChildren=function() return 0 end,GetHUDOrderedWeaponList=function() return {} end,isa=function() return false end}
function p:GetHealthFraction() return self.hp/100 end function p:GetHealthScalar() return (self.hp+self.armor*2)/160 end function p:AddHealth(n) self.hp=math.min(100,self.hp+n) end function p:AddArmor(n) self.armor=math.min(30,self.armor+n) end
local function go(x) if x:GetShouldResupplyPlayer(p) then x:ResupplyPlayer(p) return true end end
assert(go(a) and p.hp==100 and p.armor==5) assert(not go(a)) clock=11 look=-1 assert(not go(a)) look=1 assert(go(a) and p.armor==15 and a.fx==2) assert(not go(a)) clock=12 go(a) clock=13 go(a) assert(p.armor==30) clock=14 assert(not go(a))
p.armor=5 local plain=make() go(plain) assert(p.armor==(Armory.kWeldAmount and 15 or 5))""")
print("Armor at the pre-combat armory passed")

# No commander builds, drops or scans in the arena or right beside it; all else of his goes on
cut=shared[shared.index("-- For commanders: a place"):shared.index("function P.onPad")]
point=shared[shared.index("local function localPoint"):shared.index("function P.offset")]
act=server[server.index("-- Nor does a commander, person"):server.index("-- The bot commander looks for marines under fire")]
for turned in (False, True):
    lua=LuaRuntime(); lua.execute("""local mt={} function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},mt) end mt.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end mt.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
ran,sent,beeps=0,0,0 C=Vector(1000,-50,300) P={room={GetOrigin=function() return C end,turned=%s},inside=function(e) return e.inside end} plan={x=32,z=22}
GetIsBuildLegal=function(...) return true,select(2,...),'spot',select('#',...) end Entity={invalidId=-1} ents={[5]={inside=true},[6]={}} Shared={GetEntity=function(i) return ents[i] end}
Server={SendNetworkMessage=function() sent=sent+1 end} BuildCommanderErrorMessage=function() end
local function process(...) ran=ran+1 return true,select('#',...) end MarineCommander={ProcessTechTreeActionForEntity=process} AlienCommander={ProcessTechTreeActionForEntity=process}""" % str(turned).lower())
    lua.execute("local plan=plan\n"+point+cut+act); lua.execute("""
local long=P.room.turned and Vector(0,0,33) or Vector(33,0,0) local past=P.room.turned and Vector(0,0,35) or Vector(35,0,0)
assert(P.near(C) and P.near(C+long) and P.near(C+Vector(0,13,0)) and not P.near(C+past) and not P.near(C+Vector(0,20,0)) and not P.near(nil))
local com,gorge={isa=function(_,c) return c=='Commander' end},{isa=function() return false end}
local ok,at,spot,why=GetIsBuildLegal(1,C,0,2,com) assert(ok==false and at==C and spot==nil and why=='COMMANDERERROR_INVALID_PLACEMENT' and not GetIsBuildLegal(1,C,0,2))
assert(GetIsBuildLegal(1,C,0,2,gorge)) local ok,_,spot,n=GetIsBuildLegal(1,C+past,0,2,com,nil,nil) assert(ok and spot=='spot' and n==7)
local function node(t) return {GetRequiresTarget=function() return t end} end
for _,class in ipairs({MarineCommander,AlienCommander}) do ran,sent,beeps=0,0,0 local c=setmetatable({TriggerInvalidSound=function() beeps=beeps+1 end},{__index=class})
 local done,more=c:ProcessTechTreeActionForEntity(node(true),C,0,true,0,nil,nil,-1) assert(done==false and more==false and ran==0 and sent==1 and beeps==1)
 c:ProcessTechTreeActionForEntity(node(true),C+past,0,true,0,nil,nil,5) assert(ran==0 and sent==2)
 c.isBotRequestedAction=true assert(c:ProcessTechTreeActionForEntity(node(true),C,0)==false and ran==0 and sent==2 and beeps==2)
 c:ProcessTechTreeActionForEntity(node(false),C,0) local d,n=c:ProcessTechTreeActionForEntity(node(true),C+past,0,true,0,nil,nil,6) assert(ran==2 and d and n==9)
 local room=P.room P.room=nil c:ProcessTechTreeActionForEntity(node(true),C,0) assert(ran==3 and GetIsBuildLegal(1,C,0,2,com)) P.room=room end""")
print("No commander in pre-combat passed")

# The player's own game works out his hits in the arena (the blood he sees), though the doors are shut. Outside it does not.
lua = LuaRuntime(); lua.execute("Script={Load=function() end} kSiegeConfig={} DamageMixin={DoDamage=function() drawn=(drawn or 0)+1 return true end} SiegeShieldCovers=function() end " + TRUCE + "\n" + hook)
lua.execute("""local function t(x) return {x=x,isa=function() return false end} end SiegeXPractice={room={},inside=function(e) return e.x<100 end} DamageMixin:DoDamage(5,t(3)) assert(drawn==1) DamageMixin:DoDamage(5,t(300)) assert(drawn==1)
SiegeXPractice.room=nil DamageMixin:DoDamage(5,t(3)) assert(drawn==1) SiegeXPractice=nil DamageMixin:DoDamage(5,t(3)) assert(drawn==1) SiegeGetDoorsShut=function() return false end DamageMixin:DoDamage(5,t(300)) assert(drawn==2)""")

# The client does not draw one who blew up, and draws him again when told or a second after the time
client = read(root / "siegex/precombat/Client.lua"); part = client[client.index("-- Blown up by their own Xenocide"):client.index("-- Idle players: when they are taken out")]
lua = LuaRuntime(); lua.execute("""clock=10 Shared={GetTime=function() return clock end} Client={HookNetworkMessage=function(n,f) tell=f end} Skulk={OnGetIsVisible=function(_,v) v.Visible=true end}""" + "\n" + part + """
local me={GetId=function() return 5 end} local other={GetId=function() return 6 end} local function seen(p) local v={} Skulk.OnGetIsVisible(p,v) return v.Visible end
assert(seen(me)) tell({id=5,ends=11.75}) assert(not seen(me) and seen(other)) tell({id=5,ends=0}) assert(seen(me)) tell({id=5,ends=11.75}) clock=12.7 assert(not seen(me)) clock=12.8 assert(seen(me))""")

# Devour's slot: TEH's has it, SiegeX++'s only when it says that it looks after the marine (an older one does not).
shared = read(root / "siegex/precombat/Shared.lua"); off = "\n" + shared[shared.index("-- Devour makes a new player of the marine."):shared.index("local hasTech=GetHasTech")] + "\n"
lua = LuaRuntime(); lua.execute("""kNoWeaponSlot=0 P={room={},inside=function(p) return p and p.inside end}
function new() return {GetHUDSlot=function() return 3 end,OnPrimaryAttack=function(s) s.bit=true end,Attack=function(s) s.bit=true return true end} end
Devour,SiegeDevour=new(),new() SiegeDevour.BotBite=function() return true end""" + off + """
local function works(c,inside) local w=setmetatable({GetParent=function() return {inside=inside} end},{__index=c}) w:OnPrimaryAttack() local yes=w.bit==true assert(w:GetHUDSlot()==(yes and 3 or 0) and w:Attack()==yes) if w.BotBite then assert(w:BotBite()==yes) end return yes end
assert(works(Devour,true) and works(Devour,false) and works(SiegeDevour,false) and not works(SiegeDevour,true)) P.devours.SiegeDevour=true assert(works(SiegeDevour,true))""")
LuaRuntime().execute("P={} " + off)        # the standard game alone has neither

# Swallowed in the arena, with TEH's real Devour.lua
DEVOUR = r"""
timers={} EntityFilterOneAndIsa=noop function class(n) _G[n]={} return function(b) setmetatable(_G[n],{__index=b}) _G[n].__index=_G[n] end end
function PrecacheAsset(n) return n end Ability={OnCreate=noop,OnHolster=noop} Ability.__index=Ability StompMixin={} AddMixinNetworkVars=noop InitMixin=noop Shared.LinkClassToMap=noop
Entity={invalidId=-1} StartSoundEffectOnEntity=noop kDevourEnergyCost,kDevourMissedEnergyCost=40,20 kTechId.Devour=70 Onos=setmetatable({kMapName='Onos',YExtents=1},{__index=M}) DevouredPlayer=setmetatable({kMapName='DevouredPlayer'},{__index=M})
table.maxn=nil P.forms.c='Onos' GetNormalizedVectorXZ=function(v) return v end GetNormalizedVector=function(v) return v end
function M:isa(n) return n=='Player' or n==self.kind or n=='Marine' and (self.kind=='JetpackMarine' or self.kind=='DevouredPlayer') end
function M:GetWeapon(n) return self.ws and self.ws[n] end function M:GetCoords() return {origin=self.pos} end function M:SetCoords(c) self.pos=Vector(c.origin) end function M:GetHealthFraction() return self.hp/100 end M.AddEnergy=noop
M.SetMaxHealth=noop M.SwitchWeapon=noop M.DropAllWeapons=function(s) dropped=(dropped or 0)+#names(s) end function M:SetDevouringOnosId(i) self.by=i end M.DeductAbilityEnergy=noop M.SetIsOnosDying=noop
function names(p) local l={} for n in pairs(p.ws or {}) do l[#l+1]=n end table.sort(l) return l end function has(p) return table.concat(names(p),' ') end
M.GiveItem=function(s,n) s.ws=s.ws or {} s.ws[n]={GetMapName=function() return n end} end M.DestroyWeapons=function(s) s.ws={} end M.SetActiveWeapon=function(s,n) s.held=n end M.GetActiveWeapon=function(s) return s.ws and s.ws[s.held] end
ForEachChildOfType=function(p,k,f) if k=='Weapon' then for _,n in ipairs(names(p)) do f(p.ws[n]) end end end
function M:DeductHealth(n,by) self.hp=math.max(0,self.hp-n) if self.hp==0 then LiveMixin.Kill(self,by) end end
function M:Replace(name,team,keep,pos) return SiegeXLifetime.replace(self,name,team,keep,pos) end
LiveMixin={Kill=function(p) real=true p.dead=true end}
"""
AFTER = r"""
for c,s in pairs(P.sessions) do s.client=c c.GetControllingPlayer=function() return c.player end end
function eat(onos,who) local w=onos.ws[Devour.kMapName] AttackMeleeCapsule=function() return true,who,Vector(who.pos) end w:Attack(onos) for i=#timers,1,-1 do if timers[i].w~=w then table.remove(timers,i) end end return w end
function arm(c) local w=setmetatable({eatingPlayerId=0,timeDevourEnd=0,devouringScalar=0,timeDevourStart=0},{__index=Devour}) w.isa=function() return false end w.GetTechId=noop w.GetParent=function() return c.player end w.GetTeamNumber=function() return 2 end w.team=2 w.TriggerEffects=noop w.GetMapName=function() return Devour.kMapName end
 w.AddTimedCallback=function(_,f) timers[#timers+1]={w=w,f=f} end c.player.ws={[Devour.kMapName]=w} return w end
function run(t) for i=1,t*10 do step(.1) for _,x in ipairs(timers) do x.f(x.w) end end end
function blow(c,n) local p=c.player local g={GetTechId=function() return 'axe' end,GetParent=function() return p end,isa=function() return false end} setmetatable(g,{__index=DamageMixin}) g:DoDamage(n,Shared.GetEntity(p.by),Vector(0,0,0),nil,'none') end
m,ms=join(1,'Marine') k,ks=join(2,'Onos') ms.client,ks.client=m,k for _,c in ipairs({m,k}) do c.GetControllingPlayer=function() return c.player end end
m.player.pos=Vector(4,0,0) k.player.pos=Vector(5,0,0) for _,n in ipairs({'shotgun','pistol','axe'}) do m.player:GiveItem(n) end m.player.held='shotgun' weapon=arm(k)
"""
def belly():
    w = world(teh / "DamageMixin.lua", [DEVOUR, read(teh / "Combat/Devour.lua") + "\n", "local own=Devour.DevourPlayer Devour.DevourPlayer=function(s,...) asked=SiegeXPractice.swallowing return own(s,...) end",
        read(root / "siegex/precombat/Devour.lua")])
    w.execute(read(root / "siegex/precombat/Live.lua")); w.execute(AFTER); return w
IN = "eat(k.player,m.player) local p=m.player assert(p.kind=='DevouredPlayer' and weapon.eatingPlayerId==p.id and ms.swallowed and (dropped or 0)==0 and asked and P.sessions[m]==ms) run(.5) assert(P.sessions[m]==ms and ms.player==p) "
# His axe hurts the Onos and can beat it: both for show, he is out where it stood, with his weapons and his health.
belly().execute(IN + """local hp=k.player.hp blow(m,30) assert(k.player.hp==hp-30 and #sounds>0) run(1) k.player.pos=Vector(-3,0,2) run(.3) assert(ms.player==p) local left=p.hp blow(m,1000) assert(ms.score.kills==1 and k.player.blocked and not real)
run(.1) local q=m.player assert(q.kind=='Marine' and math.abs(q.pos.x+3)<.1 and has(q)=='axe pistol shotgun' and q.held=='shotgun' and q.hp<=left and q.hp>0 and weapon.eatingPlayerId==0 and not ms.swallowed and not ms.gear) run(4) assert(P.sessions[m]==ms and m.player==q)""")
# Digested: a death for show, credited to the Onos, the wait at his own end, and his weapons again.
belly().execute(IN + """for i=1,400 do if not ms.swallowed then break end run(.1) end local q=m.player assert(not real and q.kind=='Marine' and q.blocked and q.hp==100 and q.pos.x==-25 and has(q)=='axe pistol shotgun' and ks.score.kills==1 and weapon.eatingPlayerId==0)
assert(feed[#feed].icon and feed[#feed].killer==k.player) run(3.2) assert(not m.player.blocked and P.sessions[m]==ms) m.player.pos=Vector(4,0,0) ms.shieldEnds=nil run(1) eat(k.player,m.player) assert(ms.swallowed)""")
# Let out by the mod itself (spat out, or its Onos evolved), by suicide, when he or the Onos leaves, and when pre-combat ends.
belly().execute(IN + "weapon.eatingPlayerId=0 p:Replace('Marine',1,false,Vector(2,0,0)) m.player.hp=40 m.player:GiveItem('rifle') run(.1) assert(has(m.player)=='axe pistol shotgun' and m.player.hp==40 and not ms.swallowed and m.player.pos.x==2)")
belly().execute(IN + "LiveMixin.Kill(p,p) run(.1) assert(not real and m.player.kind=='Marine' and m.player.blocked and ks.score.kills==1)")
belly().execute(IN + "for _,c in ipairs({m,k}) do c.player.GetPrototypeUpgradeList=nil end P.reset() assert(home(m) and home(k) and m.player.kind=='Marine' and m.player.hp==77 and not real)")
belly().execute(IN + "P.sessions[k]=nil handles[k.player.id]=nil run(.1) assert(m.player.kind=='Marine' and not ms.swallowed and P.sessions[m]==ms and m.player.pos.x==5)")
# Refused: in his own end, protected, while he waits. Not in the arena: as ever, his weapons are dropped and no session is touched.
belly().execute("""local p=m.player p.pos=Vector(-25,0,0) eat(k.player,p) assert(m.player==p and weapon.eatingPlayerId==0 and has(p)=='axe pistol shotgun') p.pos=Vector(4,0,0) P.knockout(p) p.pos=Vector(4,0,0) eat(k.player,p) assert(m.player==p and weapon.eatingPlayerId==0)
local out=body('Marine',1,{},Vector(300,0,0)) out:GiveItem('rifle') local o={} body('Onos',2,o,Vector(301,0,0)) local w=arm(o) eat(o.player,out) assert(out.client.player.kind=='DevouredPlayer' and dropped==1 and w.eatingPlayerId==out.client.player.id and not asked)""")
print("Devour in pre-combat, TEH, passed")

# The same with SiegeX++'s own devour, if it lies beside SiegeX: its weapon, its swallowed marine and what its Arena.lua adds.
pp = here.parents[1] / "siegexplusplus-new/output/lua"
if not pp.exists(): pp = here.parents[1] / "mods/siegexplusplus-new/output/lua"
if pp.exists():
    part = read(pp / "siegexpp/Arena.lua"); part = part[part.index("-- Devour\n"):part.index("-- The Scansor's webs and nest")]
    SELF = r"""
SiegeAbilityEnabled=function() return true end M.GetViewCoords=function() return {zAxis=Vector(1,0,0)} end M.GetEnergy=function() return 100 end Ability.DoDamage=function(...) return DamageMixin.DoDamage(...) end kSiegeAbility={devourInitialDamage=5,devourDamagePerSecond=25,devourCooldown=6,devourEnergy=20,devourBiomass=4,devourMaxTime=0} SiegeTell=function(_,t) tell=t end kNoWeaponSlot=0
SiegeDevouredPlayer=nil Shared.PrecacheSurfaceShader=noop kPlayerStatus={} kMinimapBlipType={} kTechDataMaxExtents=1 M.OnCreate=noop M.GetWeapons=function(s) local l={} for _,n in ipairs(names(s)) do l[#l+1]=s.ws[n] end return l end M.GetHealthScalar=function(s) return s.hp/100 end
Clamp=function(x,a,b) return math.max(a,math.min(b,x)) end M.GetTeam=function() return {GetBioMassLevel=function() return 0 end,GetDeathMessage=function(_,killer,icon,target) return {killer=killer,icon=icon,target=target} end} end"""
    own = read(pp / "sg_Abilities.lua"); i = own.index("-- Does the truce hold for this one"); SELF += "\n" + own[i:own.index("\nend\n", i) + 5]
    def belly2():
        w = world(game / "DamageMixin.lua", [DEVOUR, SELF, read(pp / "sg_dv_Devour.lua"), read(pp / "sg_dv_DevouredPlayer.lua").replace("SiegeDevouredPlayer.kMapName = \"siege_devoured_player\"", "SiegeDevouredPlayer.kMapName = \"SiegeDevouredPlayer\""),
            """rawset(M,'isa',function(self,n) return n=='Player' or n==self.kind or n=='Marine' and (self.kind=='JetpackMarine' or self.kind=='SiegeDevouredPlayer') end) Devour=nil""", read(root / "siegex/precombat/Devour.lua")])
        w.execute("P.devours={Devour=true}"); w.execute("local P=P\n" + part); w.execute(read(root / "siegex/precombat/Live.lua")); w.execute("Devour=SiegeDevour\n" + AFTER); return w
    IN = """weapon.eatingPlayerId=-1 weapon.attackButtonPressed=false rules.GetAllTech=noop GetGamerules=function() return rules end assert(weapon:GetIsAvailable() and weapon:GetHUDSlot()==3)
eat(k.player,m.player) local p=m.player assert(p.kind=='SiegeDevouredPlayer' and weapon.eatingPlayerId==p.id and ms.swallowed,tell) p.by=k.player.id run(.5) assert(P.sessions[m]==ms and ms.player==p) """
    belly2().execute(IN + """local hp=k.player.hp blow(m,30) assert(k.player.hp==hp-30) run(.5) blow(m,1000) assert(ms.score.kills==1 and k.player.blocked and not real) run(.1) local q=m.player assert(q.kind=='Marine' and q.pos.x==5 and has(q)=='axe pistol shotgun' and q.held=='shotgun' and q.hp>0 and weapon.eatingPlayerId==-1 and not ms.swallowed)""")
    belly2().execute(IN + """for i=1,100 do if not ms.swallowed then break end run(.1) end local q=m.player assert(not real and q.blocked and q.hp==100 and q.pos.x==-25 and has(q)=='axe pistol shotgun' and ks.score.kills==1 and weapon.eatingPlayerId==-1) run(3.2) assert(not m.player.blocked and P.sessions[m]==ms)""")
    belly2().execute(IN + "P.reset() assert(home(m) and home(k) and m.player.kind=='Marine' and not real)")
    belly2().execute("P.inside=function() return false end weapon.eatingPlayerId=-1 rules.GetAllTech=noop GetGamerules=function() return rules end assert(not weapon:GetIsAvailable()) eat(k.player,m.player) assert(m.player.kind=='Marine' and not tell) SiegeGetDoorsShut=function() return false end eat(k.player,m.player) assert(m.player.kind=='Marine' and tell:find('biomass'))")
    print("Devour in pre-combat, SiegeX++, passed")

def arena(mode, extra=""):
    w = world(game / "DamageMixin.lua")
    w.execute("kSiegeConfig.preCombatDummy=" + mode + """ BuildChatMessage=function(_,_,_,_,_,t) return t end
M.GetEngagementPoint=function(s) return s.pos+Vector(0,1,0) end P.room.GetOrigin=function() return Vector(0,0,0) end
function bot(team,kind,x) local c={GetIsVirtual=function() return true end} local p=body(kind,team,c,Vector(x or (team==1 and 400 or 700),0,0)) return c end
function dummy(team) for c,s in pairs(P.sessions) do if s.dummy and s.team==team then return c,s end end end
function M:isa(n) return n=='Player' or n==self.kind or n=='Alien' and (self.kind=='Skulk' or self.kind=='Lerk') end function Input() return {move=Vector(1,0,1),commands=7,yaw=3,pitch=1} end""" + extra)
    return w
# Off: none. On: a bot of the other team, a Skulk before others, never one of the same, and back where it was.
w = arena("'off'"); w.execute("m,ms=join(1,'Marine') bot(2,'Skulk') step(.1) step(5) assert(not dummy(2))")
w = arena("'still'"); w.execute("Spider=setmetatable({kMapName='Spider'},{__index=M}) SiegeDevouredPlayer=setmetatable({kMapName='SiegeDevouredPlayer'},{__index=M}) bot(2,'Spider') m=join(1,'Marine') step(.1) assert(not dummy(2)) P.sessions[m]=nil bot(1,'SiegeDevouredPlayer') join(2,'Skulk') step(5) assert(not dummy(1)) bot(1,'JetpackMarine') step(5) assert(dummy(1))")
w = arena("'still'"); w.execute("""bot(2,'Lerk') s2=bot(2,'Skulk') bot(1,'Marine') step(.1) assert(not dummy(2) and not dummy(1))
m,ms=join(1,'Marine') step(.1) local c,s=dummy(2) assert(c==s2 and not dummy(1)) local p=c.player
assert(p.pos.x==-16 and not s.score and not s.shieldEnds and not P.room.amberFull)
-- one hit, healed four seconds later; a death, the wait, and the same place again
m.player.pos=Vector(-20,0,0) shoot(m,c,30) assert(p.hp==70 and #sounds==1) step(2) assert(p.hp==70) step(2.5) assert(p.hp==100)
shoot(m,c,500) assert(ms.score.kills==1 and p.blocked) step(3.1) assert(not p.blocked and p.pos.x==-16)
-- it stands still whatever the bot wants, and is never out for being idle
local i=Input() P.noteInput(p,i) assert(i.commands==0 and i.move.x==0) p.pos=Vector(-10,0,3) step(50) assert(p.pos.x==-16 and dummy(2))
-- a player of its own team comes in: back to its place in the round
local k=join(2,'Skulk') step(.1) assert(not dummy(2) and c.player.pos.x==700 and c.player.hp==100)
P.sessions[k]=nil step(5) assert(dummy(2)) kSiegeConfig.preCombatDummy='off' step(.1) assert(not dummy(2))
kSiegeConfig.preCombatDummy='still' step(5) assert(dummy(2)) P.sessions[m]=nil step(.1) assert(not dummy(2) and next(P.sessions)==nil)
join(1,'Marine') step(5) c=dummy(2) P.reset() assert(not P.sessions[c] and c.player.pos.x==700)""")
w = arena("'still'"); w.execute("m=join(1,'Marine') bot(1,'Marine') step(.1) assert(not dummy(2) and chat:find('needs a living bot')) chat=nil step(5) assert(not chat) bot(2,'Lerk') step(5) assert(dummy(2))")
# Attack: a marine fires at the alien in front of it for one second of three, not at one in his end, protected or behind a wall. A Skulk bites close by only.
w = arena("'attack'"); w.execute("""k,ks=join(2,'Skulk') bot(1,'Marine') step(.1) local c,s=dummy(1) local p=c.player assert(p.pos.x==16)
local function drive() local i=Input() P.noteInput(p,i) return i end clock=300 k.player.pos=Vector(10,0,0) local i=drive() assert(i.commands==1 and i.move.x==0 and i.yaw<0)
clock=301.5 assert(drive().commands==0) clock=303 k.player.pos=Vector(25,0,0) assert(drive().commands==0) k.player.pos=Vector(10,0,0) assert(drive().commands==1)
Shared.TraceRay=function() return {fraction=.5} end assert(drive().commands==0)""")
w = arena("'attack'"); w.execute("""m=join(1,'Marine') bot(2,'Skulk') step(.1) local p=dummy(2).player clock=300 local function bites(x) m.player.pos=Vector(x,0,0) local i=Input() P.noteInput(p,i) return i.commands==1 end assert(not bites(-10) and bites(-14.5))""")
# Every arena has a place for it on both sides: on its floor, clear, in sight of that side's end.
rooms = LuaRuntime(); rooms.execute(read(root / "siegex/precombat/Arenas.lua"))
for layout in range(1, len(rooms.globals().SiegeXRooms) + 1):
    for team in (1, 2):
        w = arena("'still'"); w.execute(read(root / "siegex/precombat/Arenas.lua")); w.globals().layout = layout; w.globals().team = team
        w.execute("""P.room.layout=layout local boxes=SiegeXRooms[layout].boxes local clearHit=0
local function frame(b) local c,s,ct,st=math.cos(b[7] or 0),math.sin(b[7] or 0),math.cos(b[8] or 0),math.sin(b[8] or 0) return {{ct*c,st,-ct*s},{-st*c,ct,st*s},{s,0,c}} end
for _,b in ipairs(boxes) do b.f=frame(b) end
local function ray(a,e) local best,ny=1,0 local d=e-a for _,b in ipairs(boxes) do local t0,t1,n=0,1,0 local hit=true
 for i=1,3 do local f=b.f[i] local o=(a.x-b[1])*f[1]+(a.y-b[2])*f[2]+(a.z-b[3])*f[3] local v=d.x*f[1]+d.y*f[2]+d.z*f[3] local h=b[3+i]/2
  if math.abs(v)<1e-9 then if math.abs(o)>h then hit=false break end else local p,q=(-h-o)/v,(h-o)/v if p>q then p,q=q,p end if p>t0 then t0,n=p,math.abs(f[2]) end t1=math.min(t1,q) if t0>t1 then hit=false break end end end
 if hit and t0<best then best,ny=t0,n end end return {fraction=best,normal={y=ny},endPoint=a+Vector(d.x*best,d.y*best,d.z*best)} end
Shared.TraceRay=ray
Shared.CollideBox=function(half,pos) for dx=-1,1,.25 do for dz=-1,1,.25 do for dy=-1,1,.25 do local q=pos+Vector(dx*half.x,dy*half.y,dz*half.z)
 for _,b in ipairs(boxes) do local inb=true for i=1,3 do local f=b.f[i] if math.abs((q.x-b[1])*f[1]+(q.y-b[2])*f[2]+(q.z-b[3])*f[3])>b[3+i]/2 then inb=false break end end if inb then return true end end end end end return false end
me=join(team,team==1 and 'Marine' or 'Skulk') bot(3-team,team==1 and 'Skulk' or 'Marine') step(.1) local c,s=dummy(3-team) assert(c,SiegeXRooms[layout].name..' '..team) at=s.dummy.pos
sight=false for _,z in ipairs({at.z,0,-9,9}) do sight=sight or ray(Vector(P.side(team)*22,1.6,z),at+Vector(0,1,0)).fraction>=1 end""")
        g = w.globals(); print("Dummy in", g.SiegeXRooms[layout].name, team, "at", round(g.at.x, 1), round(g.at.y, 2), round(g.at.z, 1), "in sight" if g.sight else "NOT in sight")
print("Test dummy passed")
