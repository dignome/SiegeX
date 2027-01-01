"""Pre-combat spawn protection: runs the real Server.lua and client shield code with mock Spark objects."""
import sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1] / "output/lua"
server = (root / "siegex/precombat/Server.lua").read_text(encoding="utf-8-sig")
client = (root / "siegex/precombat/Client.lua").read_text(encoding="utf-8-sig")

lua = LuaRuntime()
lua.execute("""
clock=100 sent={} ents={} handles={} nextId=1
function noop() end
local V={} V.__index=V
function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end
V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function V:GetLengthSquared() return self.x^2+self.y^2+self.z^2 end
function V:GetLength() return math.sqrt(self:GetLengthSquared()) end
Script={Load=noop}
function Angles(a,b,c) return {yaw=b} end
Shared={GetTime=function() return clock end,GetEntity=function(id) return handles[id] end,Message=function(m) error(m) end}
Server={GetOwner=function(p) return p.client end,
    SendNetworkMessage=function(c,name,msg) if name=="SXPracticeShield" then sent[#sent+1]={client=c,id=msg.id,ends=msg.ends} end end}
SiegeXLifetime={try=function(l,fn,...) return true,fn(...) end}
kSiegeConfig={preCombatRespawn=0}        -- no wait: test_precombat_respawn.py has that
kTechId=setmetatable({None=1},{__index=function() return 2 end})
kDamageType={Normal=1} kDeathMessageIcon={None=1}
function LookupTechData() end
function GetDamageByType(t,a,d,amount) return nil,0,amount end
function HasMixin() return false end
function ForEachChildOfType() end
Coords={GetTranslation=noop} function CreateRagdoll() end
function GetEntities() return {} end
AlienTeam={GetNumDroppedGorgeStructures=noop} Gorge={} ScoringMixin={AddScore=noop}
DropStructureAbility={CreateStructure=noop,DropStructure=noop}
SiegeXRooms={{name="Test"}}
local M={} M.__index=M
function M:isa(n) return n=="Player" or n==self.kind end
function M:GetId() return self.id end
function M:GetOrigin() return self.pos end
function M:SetOrigin(v) self.pos=v end
function M:GetTeamNumber() return self.team end
function M:GetClassName() return self.kind end function M:TriggerEffects() end
function M:GetIsAlive() return true end function M:GetTeam() return {GetDeathMessage=noop} end
function M:GetHealth() return self.hp end
function M:SetHealth(v) self.hp=v end
function M:GetMaxHealth() return 100 end
function M:GetArmor() return 0 end
function M:GetMaxArmor() return 0 end
function M:HandleAttacks_calls(a,b) self.attacks=(self.attacks or 0)+1 end
for _,k in ipairs({"SetArmor","SetVelocity","SetBaseViewAngles","SetViewAngles"}) do M[k]=noop end
Marine=setmetatable({},{__index=M}) JetpackMarine=setmetatable({},{__index=Marine}) Exo=setmetatable({},{__index=M})
Skulk=setmetatable({},{__index=M}) Lerk=setmetatable({},{__index=M})
P={sessions={},forms={a="Skulk",b="Lerk"},toys={},plan={safe=23.5,spawn=25,pad=29,shop=29,x=32,z=22},
   room={layout=1,blue=Vector(500,0,0),amber=Vector(600,0,0)}}
P.world=function(v) return v end P.yaw=function() return 0 end
P.side=function(t) return t==1 and -1 or 1 end
P.offset=function(p) return p:GetOrigin() end
P.safe=function(p) return p.pos.x*P.side(p.team)>=23.5 end
P.inside=function() return true end
P.onPad=function(pos,c,r) return false end
P.pad=function() return Vector(500,0,0) end
P.attempted=true
SiegeXPractice=P
rules={GetGameStarted=function() return true end,GetSiegeDoorTimes=function() return 1000 end,GetGameStartTime=function() return 0 end}
""")
lua.execute(server)
lua.execute("""
function join(team,kind)
    local c={}
    local p=setmetatable({id=nextId,team=team,kind=kind,client=c,hp=100,pos=Vector(P.side(team)*25,0,0)},{__index=_G[kind]})
    nextId=nextId+1 handles[p.id]=p
    local s={player=p,playerId=p.id,team=team,score={kills=0}}
    P.sessions[c]=s
    P.knockout(p)
    return p,s
end
function step(t) clock=clock+t P.nextTick=0 P.tick(rules) end
function gun(p) return {isa=function() return false end,GetParent=function() return p end} end
function hit(a,b,n) local before=b.hp assert(P.damage(gun(a),n or 10,b)) return b.hp<before or b.pos.x*P.side(b.team)>=23.5 and n==1000 end

m,ms=join(1,"Marine") k,ks=join(2,"Skulk")
-- Up to 8 seconds from the start, in the own spawn, both ways.
assert(sent[1].id==m.id and sent[1].ends==clock+8 and ms.shieldEnds and ks.shieldEnds)
step(.1) assert(not hit(k,m) and not hit(m,k)) step(7.8) assert(not hit(k,m))
sent={} step(.2) assert(not ms.shieldEnds and #sent==0 and hit(k,m) and hit(m,k),"can be hurt in the spawn afterwards")
-- Leaving the spawn ends it, even before the first tick sees it, and going back does not return it.
P.knockout(m) sent={} m.pos=Vector(-23,0,0) assert(hit(k,m)) step(.1) assert(not ms.shieldEnds and #sent==2 and sent[1].ends==0)
m.pos=Vector(-25,0,0) step(5) assert(not ms.shieldEnds and hit(k,m))
-- A knockout gives it again.
assert(P.damage(gun(k),1000,m)) assert(P.safe(m) and ms.shieldEnds==clock+8 and m.hp==100 and ks.score.kills==1)
-- Attacking in the spawn ends it, and that shot counts.
sent={} m:HandleAttacks_calls(true,false) assert(not ms.shieldEnds and #sent==2 and sent[1].ends==0 and m.attacks==1 and hit(m,k) and hit(k,m))
-- Leap is movement. Bite is not. Lerk spikes on the secondary button are an attack.
P.knockout(k) k:HandleAttacks_calls(false,true) assert(ks.shieldEnds) k:HandleAttacks_calls(true,false) assert(not ks.shieldEnds)
l,ls=join(2,"Lerk") assert(ls.shieldEnds) l:HandleAttacks_calls(false,true) assert(not ls.shieldEnds)
-- Starts keep away from a camper, and stay in the middle with nobody near.
P.sessions[l.client]=nil
k.pos=Vector(-22,0,0) m.pos=Vector(-22,0,5) P.knockout(m) assert(math.abs(m.pos.z)==15)
k.pos=Vector(22,0,0) m.pos=Vector(0,0,5) P.knockout(m) assert(m.pos.z==0)
-- 0 switches it off.
kSiegeConfig.preCombatProtection=nil P.knockout(m) assert(ms.shieldEnds==clock+8)
kSiegeConfig.preCombatProtection=0 P.knockout(m) step(.1) assert(not ms.shieldEnds and hit(k,m))
""")

# Places per team: follow the team size, longest waiting first, freed when someone leaves.
lua = LuaRuntime()
code = server[server.index("local function places(size)"):server.index("function P.reset()")]
tick = server[server.index("local kWarning=10"):]
lua.execute("""
now=0 kSiegeConfig={} waiting,locked,entered={},{},{}
function Vector() return {} end function noop() end
Shared={GetTime=function() return now end} Server={GetOwner=function(p) return p.client end}
SiegeXRooms={{}} life={try=function(_,f,...) return true,f(...) end}
P={room={layout=1},sessions={},attempted=true,plan={safe=23.5,pad=29},offset=function() return {x=0,y=0} end,side=function() return 1 end,
 onPad=function(pos) return pos==true end,pad=noop,inside=function() return true end}
rules={GetGameStarted=function() return true end,GetSiegeDoorTimes=function() return 1000 end,GetGameStartTime=function() return 0 end}
dummies=noop medic=noop nurse=noop players={} function GetEntities() return players end
idles=function() return false end waits=idles exits=idles publishScores=noop joinBoard=noop updateShield=noop respawn=noop burn=noop close=noop
function current(s) return s.player end function save(p) return {player=p,team=p.team} end
function equip(s) entered[#entered+1]=s.player.id return not s.player.broken end
function leaveSafely(c) P.sessions[c]=nil locked[c]=true end forget=leaveSafely
function add(team,on,bot) local p={id=#players+1,team=team,on=on}
 p.client={GetIsVirtual=function() return bot end} p.GetTeamNumber=function() return p.team end p.GetIsAlive=function() return true end
 p.isa=function(_,k) return k==(team==1 and "Marine" or "Alien") end p.GetOrigin=function() return p.on end p.GetId=function() return p.id end
 players[#players+1]=p return p end
function count(team) local n=0 for _,s in pairs(P.sessions) do if s.team==team then n=n+1 end end return n end
function run(t) now=now+t P.nextTick=0 P.tick(rules) end
""" + code + "PLACES=places\n" + tick)
lua.execute("""
local want={[0]=2,[1]=2,[6]=2,[7]=3,[12]=4,[20]=7,[30]=10,[35]=10} for n,w in pairs(want) do assert(PLACES(n)==w,n.." "..PLACES(n)) end
kSiegeConfig={preCombatShare=1,preCombatMax=99} assert(PLACES(35)==35) kSiegeConfig={}
-- 12 marines, two of them bots: 4 places. The aliens have their own.
for i=1,6 do add(1,true) end add(1,true,true) add(1,true,true) for i=1,4 do add(1,false) end
local first=players[9] local alien=add(2,true)
run(.1) assert(count(1)==0) run(3) assert(count(1)==4 and count(2)==1 and P.room.blueFull and not P.room.amberFull)
-- Full: the others wait. A late one does not overtake them.
first.on=true run(.1) run(10) assert(count(1)==4)
local out=players[entered[1]] P.sessions[out.client]=nil out.on=false
run(.1) assert(count(1)==4 and P.sessions[players[5].client] and not P.sessions[first.client] and P.room.blueFull)
players[6].on=false out=players[entered[2]] P.sessions[out.client]=nil out.on=false run(.1) assert(P.sessions[first.client])
-- A bigger team opens places at once, a smaller one sends nobody out.
for i=1,18 do add(1,false) end run(.1) assert(count(1)==4 and not P.room.blueFull)
for i=1,18 do players[#players]=nil end run(.1) assert(P.room.blueFull)
for i=#players,1,-1 do local p=players[i] if p.team==1 and not P.sessions[p.client] then table.remove(players,i) end end
run(.1) assert(count(1)==4 and PLACES(4)==2 and P.room.blueFull)
-- A failed entry gives the place back.
local a=add(2,true) a.broken=true run(.1) run(3) assert(count(2)==1 and not P.room.amberFull)
""")

part = client[client.index("local kShield=PrecacheAsset"):client.index("-- Idle players: when")]
lua = LuaRuntime()
lua.execute("""
clock=0 hooks={} live=0 handles={} me=nil
PrecacheAsset=function(n) return n end players={}
P={inside=function(p) return p.x~=nil end,safe=function(p) return p.x>=23.5 end} ientitylist=ipairs
Shared={GetTime=function() return clock end,GetEntity=function(id) return handles[id] end,GetEntitiesWithClassname=function() return players end}
life={try=function(l,fn,...) return pcall(fn,...) end}
Client={HookNetworkMessage=function(n,f) hooks[n]=f end,GetLocalPlayer=function() return me end,
    CreateRenderMaterial=function() live=live+1 return {SetMaterial=function(s,p) s.path=p end} end,
    DestroyRenderMaterial=function() live=live-1 end}
-- Like the engine, a new model takes over the layers of the old one.
function model(old) local m={on={}} for k in pairs(old and old.on or {}) do m.on[k]=true end
    m.AddMaterial=function(s,x) s.on[x]=true end m.RemoveMaterial=function(s,x) s.on[x]=nil end return m end
function count(m) local n,path=0 for x in pairs(m.on) do n,path=n+1,x.path:match("nanoshield[_a-z]*") end return n,path end
""")
lua.execute(part + """
local a=model() local b
handles[7]={_renderModel=a}
hooks.SXPracticeShield({id=7,ends=4}) updateShields() updateShields() assert(count(a)==1 and live==1)
b=model(a) handles[7]._renderModel=b clock=1 updateShields() assert(count(b)==1 and live==1)
hooks.SXPracticeShield({id=7,ends=0}) assert(count(b)==0 and live==0)
hooks.SXPracticeShield({id=7,ends=4}) updateShields() clock=4 updateShields() assert(count(b)==0 and live==0)
hooks.SXPracticeShield({id=9,ends=9}) updateShields() assert(live==0)      -- not in sight yet
a=model() handles[9]={_renderModel=a} updateShields() assert(count(a)==1) handles[9]=nil clearShields() assert(live==0)
handles[7]._renderModel={AddMaterial=function() error("bad") end}
hooks.SXPracticeShield({id=7,ends=9}) updateShields() updateShields() assert(live==1) clearShields() assert(live==0)
-- First person: the own weapon too, through a weapon change, and only for the local player.
local view,exo=model(),false
me={GetId=function() return 7 end,GetViewModelEntity=function() return view and {_renderModel=view} end,isa=function(_,k) return exo and k=="Exo" end}
handles[7]={_renderModel=model()} handles[8]={_renderModel=model()}
hooks.SXPracticeShield({id=8,ends=9}) updateShields() assert(live==1 and count(view)==0) hooks.SXPracticeShield({id=8,ends=0})
hooks.SXPracticeShield({id=7,ends=9}) updateShields() local n,path=count(view) assert(n==1 and path=="nanoshield_view" and live==2)
view=model(view) updateShields() assert(count(view)==1 and live==2)
clock=9 updateShields() assert(count(view)==0 and count(handles[7]._renderModel)==0 and live==0)
exo=true hooks.SXPracticeShield({id=7,ends=12}) updateShields() n,path=count(view) assert(path=="nanoshield_exoview")
view=nil clearShields() assert(live==0)
-- The message may come before the player is seen inside: nothing shown yet, nothing lost.
view=model() exo=false clock=20 hooks.SXPracticeShield({id=7,ends=28}) hideShields() assert(live==0)
updateShields() assert(count(view)==1 and live==2) hideShields() assert(count(view)==0 and live==0)
clock=28 hideShields() clock=20 updateShields() assert(live==0)
""")
# TEH's weapon modes: all open inside the arena, unchanged outside.
shared = (root / "siegex/precombat/Shared.lua").read_text(encoding="utf-8-sig")
lua = LuaRuntime()
lua.execute("P={inside=function(p) return p.inside==true end} NS2BalancerWeaponModes={GetRequirementMet=function() return false end,GetWeaponsLevel=function() return 1 end}\n"
    + shared[shared.index("local modes=NS2BalancerWeaponModes"):shared.index("local unlocked=GetIsTechUnlocked")] + """
local M=NS2BalancerWeaponModes
assert(M.GetRequirementMet({},{inside=true}) and M.GetWeaponsLevel({inside=true})==3)
assert(not M.GetRequirementMet({},{}) and M.GetWeaponsLevel({})==1)
""")
teh = Path(sys.argv[1]) / "lua/CNBalance/WeaponModes/WeaponModes.lua" if len(sys.argv) > 1 else None
if teh and teh.is_file():
    assert "M.GetRequirementMet(modes, player)" in teh.read_text() and "M.GetWeaponsLevel(player)" in teh.read_text()
LuaRuntime().execute("assert(loadstring(...))", shared)
lua = LuaRuntime()
lua.execute("""
items={} screen=1080
local function item() local e={} for _,k in ipairs({"FontName","Scale","Anchor","TextAlignmentX","TextAlignmentY","Position","Layer","Color","Text","IsVisible"}) do
    e["Set"..k]=function(_,v) e[k]=v end end items[#items+1]=e return e end
GUIManager={CreateTextItem=item} GUI={DestroyItem=function(e) e.gone=true end} life={try=function(_,f,...) return f(...) end}
Client={GetScreenHeight=function() return screen end} Fonts={kAgencyFB_Large="L",kAgencyFB_Medium="M"} GUIItem={} kGUILayerCountDown=9
function GetScaledVector() end function GUIMakeFontScale() end function GUIScale(v) return v end function Vector() return {} end Color=Vector
""" + client[client.index("local ending\n"):client.index("local lastText,lastWarning")] + """
hideEnding() clearEnding() assert(#items==0)
showEnding("PRE-COMBAT ENDS IN 10","Base") assert(#items==2 and items[1].Text=="PRE-COMBAT ENDS IN 10" and items[2].Text=="Base" and items[1].IsVisible and items[2].IsVisible)
showEnding("AFK 9","Move") assert(#items==2 and items[1].Text=="AFK 9" and items[2].Text=="Move")
hideEnding() assert(not items[1].IsVisible and not items[2].IsVisible)
screen=720 showEnding("AFK 9","Move") assert(items[1].gone and #items==4 and items[3].Text=="AFK 9" and items[4].Text=="Move")
clearEnding() assert(items[3].gone and items[4].gone)
""")
update = client[client.index('Event.Hook("UpdateClient"'):client.index("if p.buyMenu then return end")]
assert 'showEnding("PRE-COMBAT ENDS IN "' in update and 'showEnding("AFK - LEAVING PRE-COMBAT IN "' in update
LuaRuntime().execute("assert(loadstring(...))", client)
# Idle players leave after 30 seconds, warned for the last 5. Knockouts do not keep them in.
lua = LuaRuntime()
lua.execute("""
kSiegeConfig={} said={} P={} Server={SendNetworkMessage=function(_,n,m) assert(n=="SXPracticeIdle") said[#said+1]=m.ends end}
""" + server[server.index("local kIdleWarning=5"):server.index("local function respawn(p)")] + """
local clock,s=0 local p={timeLastNotAFK=0}      -- the game's own time stands still, as under Shine's afkkick
function session(q) return q==p and s or nil end Shared={GetTime=function() return clock end}
local function put(t,x,commands,yaw) clock=t P.noteInput(p,{move={x=x or 0,y=0,z=0},commands=commands or 0,yaw=yaw or 1,pitch=0}) end
s={} for t=0,24 do put(t) assert(not idles(1,s,p,t)) end assert(#said==0)
assert(not idles(1,s,p,25) and not idles(1,s,p,26) and #said==1 and said[1]==30)
put(27,1) assert(not idles(1,s,p,27) and #said==2 and said[2]==0)
for t=28,56 do put(t) assert(not idles(1,s,p,t)) end assert(idles(1,s,p,57))
for _,a in ipairs({{1},{0,4},{0,0,"turn"}}) do      -- walking, a button, only the mouse
    s={} for t=0,120 do put(t,a[1],a[2],a[3] and t+1) assert(not idles(1,s,p,t)) end
end
s={} local out for t=0,60 do if t%9==0 then s.moved=t put(t+.2,0,0,t+2) end if idles(1,s,p,t) then out=t break end end assert(out==30,out)
s={} for t=0,90 do if t%9==0 then s.moved=t end put(t,1) assert(not idles(1,s,p,t)) end   -- playing, knocked out often
s={active=5} assert(not idles(1,s,p,6)) P.noteInput({},{})      -- nobody in here
assert(not idles(1,{active=0},p,500))      -- no move ever seen: stays
kSiegeConfig.preCombatAFK=0 assert(not idles(1,{active=0,seenYaw=1},p,500))
""")
assert "elseif idles(client,s,p,now) then" in server
# The hook: every move reaches P.noteInput only while somebody is inside, and always the function before it.
lua = LuaRuntime(); lua.execute("Server={} n,m=0,0 Player={OnProcessMove=function(_,i,x) m=m+i+x return 7 end} SiegeXPractice={sessions={},noteInput=function() n=n+1 end}")
lua.execute((Path(__file__).resolve().parents[1] / "output/lua/siegex/precombat/Input.lua").read_text())
lua.execute("assert(Player:OnProcessMove(1,2)==7 and n==0 and m==3) SiegeXPractice.sessions.a={} assert(Player:OnProcessMove(1,2)==7 and n==1 and m==6) SiegeXPractice=nil Player:OnProcessMove(1,2)")

# The message at the portal.
lua = LuaRuntime()
lua.execute("""
local V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end
V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
V.__mul=function(a,s) return Vector(a.x*s,a.y*s,a.z*s) end function V:DotProduct(b) return self.x*b.x+self.y*b.y+self.z*b.z end
function V:GetLength() return math.sqrt(self:DotProduct(self)) end
clear=1 Shared={TraceRay=function() return {fraction=clear} end} CollisionRep={} PhysicsMask={} function EntityFilterAll() end
""" + client[client.index("local function looksAt"):client.index("local lastText,lastWarning")] + """
local function look(x,z,dx,dz) return looksAt({GetEyePos=function() return Vector(x,1,z) end,GetViewCoords=function() return {zAxis=Vector(dx,0,dz)} end},Vector(0,0,0)) end
assert(look(-20,0,1,0) and not look(-20,0,-1,0) and not look(-20,0,0,1) and not look(-40,0,1,0) and not look(-20,3,1,0))
clear=.5 assert(not look(-20,0,1,0))
""")
assert "Pre-warmup is full - front door opens in %d seconds" in client
print("Player limit, spawn protection, attack cancel, re-arm, spawn choice and shield visuals passed")
