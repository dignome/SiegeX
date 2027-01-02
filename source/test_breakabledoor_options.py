"""ns2siege_breakabledoor: owner, shuts, opensAt, damageFrom, welding, signals, and chat. No arguments."""
from pathlib import Path
import xml.etree.ElementTree as ET
from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1] / "output"
lua = LuaRuntime()
lua.execute(r"""
now=0 start=nil second=nil times={240,720,1200} chats={} logs={} sent={} players={} near={}
Script={Load=function()end} Server={SendNetworkMessage=function(p,_,m) chats[#chats+1]=p.team..':'..m end} Client=nil
function BuildChatMessage(_,_,_,_,_,m) return m end
rules={GetGameStarted=function() return start~=nil end,GetGameStartTime=function() return start end,GetSiegeDoorTimes=function() return unpack(times) end,
 GetFrontDoorsOpen=function() return start~=nil and now-start>=times[1] end,GetSecondSiegeDoorTime=function() return second end,
 GetTeam=function(_,t) return {GetNumPlayers=function() return t==1 and 3 or 5 end} end}
function GetGamerules() return rules end
info={GetGameStarted=function() return start~=nil end} function GetGameInfoEntity() return info end
Shared={Message=function(s) logs[#logs+1]=s end,GetTime=function() return now end,LinkClassToMap=function(c,m) links[m]=c end,GetEntitiesWithClassname=function() return players end} links={}
function ientitylist(l) return ipairs(l) end function GetEntitiesWithinRange() return near end function GetEntitiesWithMixinWithinRange() return {} end
function GetEnemyTeamNumber(t) return t==1 and 2 or t==2 and 1 or -1 end
function PrecacheAsset(p) return p end function AddMixinNetworkVars()end function InitMixin()end function HasMixin(e) return e.team~=nil end function ToString()return'' end
function Vector()return{GetLength=function()return 1 end}end function Clamp(v,a,b)return math.max(a,math.min(b,v))end
PhysicsType={} PhysicsGroup={} kTeamReadyRoom=0 kTeam1Index=1 kTeam2Index=2 kRealTimeUpdateRate=0 kMinimapBlipType={} kFriendlyFireScalar=.33
Door={kState={Open=1,Welded=2},kStateSound={}} LiveMixin={kMaxHealth=8191,kMaxArmor=2045} MAC={kRepairHealthPerSecond=50} kSiegeConfig={}
ScriptActor={OnInitialized=function()end,OnCreate=function()end,Reset=function()end,OnUpdate=function()end}
function class(n) local c={} _G[n]=c return function(base) setmetatable(c,{__index=base}) end end
function CanEntityDoDamageTo(a,t) return a.team~=t.team and t:GetCanTakeDamage() end
""")
lua.execute((ROOT / "lua/sg_Config.lua").read_text())
lua.execute((ROOT / "lua/sg_BreakableDoor.lua").read_text())
lua.execute(r"""
local C=SiegeBreakableDoor
for _,n in ipairs({'SetModel','SetPhysicsType','SetPhysicsGroup','SetUpdateRate','SyncDoorObstacle','PlaySound','GetOrigin','SetSignalRange'}) do C[n]=function()end end
function C:GetMaxHealth()return self.maxHealth end function C:GetHealth()return self.hp end function C:SetMaxHealth(v)self.maxHealth=v end function C:SetHealth(v)self.hp=v end
function C:AddHealth(v) self.hp=math.min(self.maxHealth,self.hp+v) end function C:SetMaxArmor()end function C:SetArmor()end
function C:SetTeamNumber(t) self.team=t end function C:GetTeamNumber() return self.team end function C:GetCanTakeDamage() return self:GetCanTakeDamageOverride() end
function C:isa(c) return c=='SiegeBreakableDoor' end function C:AddTimedCallback(f) self.tick=f end
function C:RegisterSignalListener(f,m) self.on=self.on or {} self.on[m]=f end function C:EmitSignal(c,m) sent[#sent+1]=c..m end
marine={team=1,GetTeamNumber=function() return 1 end} alien={team=2,GetTeamNumber=function() return 2 end} players={marine,alien}
function make(t) now,start,second,chats,logs,sent=0,nil,nil,{},{},{} local d=setmetatable({},{__index=C}) d:OnCreate() for k,v in pairs(t) do d[k]=v end d:OnInitialized() d:tick() return d end
function begin(d) start=now d:tick() end function at(d,t) now=start+t d:tick() end
function open(d) return d.state==Door.kState.Open end function hurt(d,who) return CanEntityDoDamageTo(who,d) end
welder={isa=function(_,c) return c=='Welder' end,GetRepairRate=function() return 90 end} mac={isa=function(_,c) return c=='MAC' end}
function has(l,t) for _,v in ipairs(l) do if v:find(t,1,true) then return true end end return false end
function use(d,p) local t={useSuccess=true} d:GetCanBeUsed(p,t) if t.useSuccess then d:OnUse(p) end return t.useSuccess end
assert(links.ns2siege_breakabledoor=='SiegeBreakableDoor' and not links.func_door)

-- Left as placed: open to the front doors, then shut; aliens hurt it, marines do not; broken, one weld shuts it.
local d=make({}) assert(d.team==1 and d:GetMaxHealth()==150 and open(d)) begin(d) assert(open(d) and not hurt(d,alien)) at(d,239) assert(open(d)) at(d,240) assert(not open(d) and hurt(d,alien) and not hurt(d,marine) and d:GetIsBotTarget())
assert(not use(d,alien) and use(d,marine) and open(d)) at(d,242) assert(open(d)) at(d,244) assert(not open(d))
d.hp=0 at(d,245) assert(open(d) and d.broken and not use(d,marine) and not d:GetCanBeWeldedOverride(welder)) at(d,256) assert(d:GetCanBeWeldedOverride(welder)) d:OnWeldOverride(welder,.1) assert(d.hp==9) at(d,257) assert(not open(d) and not d.broken)
d:Reset() start=nil d:tick() assert(open(d) and d.hp==150)

-- The garage door: shut from the start, not to be hurt (nor a bot's target) before the front doors, opens 60 s before sudden death.
d=make({health=5000,armorHealth=29000,weldable=false,shuts=0,opensAt=5,openTimeAdjust=-60,damageFrom=2,openChat='opened',brokenChat='broken'}) begin(d)
assert(not open(d) and not hurt(d,alien) and not d:GetIgnoresTruce()) at(d,240) assert(hurt(d,alien) and d:GetIgnoresTruce()) at(d,1139) assert(not open(d) and #chats==0) at(d,1140)
assert(open(d) and d.forcedOpen and #chats==1 and chats[1]=='2:opened' and not use(d,marine) and not hurt(d,alien)) at(d,1500) assert(open(d) and #chats==1)
d=make({shuts=0,brokenChat='broken',emitMessage='boom',emitChannel=3}) begin(d) at(d,250) d.hp=0 d:tick() d:tick() assert(#chats==1 and chats[1]=='1:broken' and #sent==1 and sent[1]=='3boom')

-- Damage from each moment; round start goes before the truce; no second siege doors: the siege doors count.
for m,t in pairs({[1]=0,[2]=240,[3]=720,[4]=1260,[5]=1200}) do d=make({shuts=0,damageFrom=m}) second=1260 begin(d) if t>0 then at(d,t-1) assert(not hurt(d,alien) and not d:GetIsBotTarget() and not open(d),m) end at(d,t) assert(hurt(d,alien) and d:GetIgnoresTruce() and d:GetIsBotTarget(),m) end
d=make({shuts=0,damageFrom=4}) begin(d) assert(has(logs,'no second siege doors')) at(d,719) assert(not hurt(d,alien)) at(d,720) assert(hurt(d,alien))
-- Opening at each moment, earlier and later; the schedule may move (TEH, an early siege).
for m,t in pairs({[1]=0,[2]=240,[3]=720,[4]=1260,[5]=1200}) do for _,a in ipairs({-30,0,45}) do d=make({shuts=0,opensAt=m,openTimeAdjust=a}) second=1260 begin(d) if t+a>0 then at(d,t+a-1) assert(not open(d),m) end at(d,math.max(0,t+a)) assert(open(d) and d.forcedOpen,m) end end
d=make({shuts=0,opensAt=4}) begin(d) at(d,3000) assert(not open(d))
d=make({shuts=0,opensAt=3}) begin(d) at(d,300) times[2]=301 at(d,302) assert(open(d)) times[2]=720

-- Only by hand.
d=make({shuts=2}) begin(d) assert(not use(d,marine) or open(d)) assert(open(d)) at(d,500) assert(open(d) and not hurt(d,alien)) assert(use(d,marine) and not open(d)) at(d,600) assert(not open(d))

-- Welding: rate, and how much it takes to shut.
d=make({health=1000,shuts=0,weldRate=50,shutsAtHealth=25}) begin(d) at(d,300) d.hp=0 d:tick() at(d,320) d:OnWeldOverride(welder,2) assert(d.hp==90) d:OnWeldOverride(mac,2) assert(d.hp==140) d:tick() assert(open(d) and d.broken and d:GetCanBeWeldedOverride(welder) and not hurt(d,alien)) d.hp=250 d:tick() assert(not open(d) and not d.broken)
d.hp=100 d:tick() assert(not open(d))                                   -- only a broken door waits for it

-- Both teams: marines hurt their own door too, in full.
d=make({shuts=0,breakableBy=1}) begin(d) assert(not hurt(d,marine)) at(d,240) assert(hurt(d,marine) and hurt(d,alien) and use(d,marine)) local t={damage=33} d:ModifyDamageTaken(t,marine) assert(math.abs(t.damage-100)<.01) t={damage=33} d:ModifyDamageTaken(t,alien) assert(t.damage==33) at(d,250)
start=nil assert(not hurt(d,marine))
-- Nobody's.
d=make({belongsTo=3,shuts=2,health=100,scaleHealthOnTeamSize=true,brokenChat='b'}) assert(has(logs,'by hand')) begin(d) assert(d.hp==500) at(d,240) assert(d.team==0 and not open(d) and hurt(d,marine) and hurt(d,alien) and not use(d,marine) and not d:GetCanBeWeldedOverride(welder))
d.hp=0 d:tick() assert(#chats==2)
-- The aliens'.
d=make({belongsTo=2,health=100,scaleHealthOnTeamSize=true}) begin(d) at(d,240) assert(d.hp==300 and hurt(d,marine) and not hurt(d,alien) and use(d,alien) and not use(d,marine))

-- Signals.
d=make({shuts=0,openOnMessage='o',shutOnMessage='s',opensAt=3,openChat='c'}) d.on.o() assert(not d.forcedOpen) begin(d) at(d,10) d.on.o() assert(open(d) and #chats==1) d.on.s() assert(not open(d)) at(d,720) assert(open(d)) d.on.s() at(d,800) assert(not open(d)) d.on.o() assert(open(d) and not d:GetCanBeWeldedOverride(welder))
d.hp=0 d.on.s() assert(open(d) and d.broken and not d.forcedOpen) at(d,900) d:OnWeldOverride(welder,.1) d:tick() assert(not open(d))
d=make({shutOnMessage='s'}) begin(d) at(d,10) d.on.s() assert(not open(d)) at(d,20) assert(not open(d))           -- before the front doors

""")
# The editor offers what the code reads, with the code's defaults.
entity = {c.get("name"): c for c in ET.parse(ROOT / "editor_setup.xml").getroot().iter("class")}["ns2siege_breakabledoor"]
given = {p.get("name"): p.get("default") for p in entity.iter("parameter")}
code = (ROOT / "lua/sg_BreakableDoor.lua").read_text()
assert set(given) >= {"belongsTo", "shuts", "opensAt", "openTimeAdjust", "breakableBy", "damageFrom", "weldRate", "shutsAtHealth", "signalRange"}
assert all("self." + n in code for n in given if n not in ("name", "listenChannel")), [n for n in given if "self." + n not in code]
assert (given["belongsTo"], given["shuts"], given["opensAt"], given["damageFrom"], given["breakableBy"]) == ("1", "1", "0", "2", "0")
print("breakable door options ok")
