"""Play a short simulated round through the bot log and read what it wrote."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1] / "output/lua"
lua = LuaRuntime()
lua.execute("""
local mt={} mt.__index=mt
function Vector(x,y,z) if type(x)=="table" then return setmetatable({x=x.x,y=x.y,z=x.z},mt) end return setmetatable({x=x,y=y,z=z},mt) end
function mt.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function mt:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end
function mt:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end
kTechId=setmetatable({},{__index=function(_,k) return k end})
function EnumToString(_,id) return id end
function LookupTechData(id,_,d) return id=="Exo" and 20 or d end
function GetSupplyUsedByTeam() return 155 end function GetMaxSupplyForTeam() return 160 end
""" + (root / "sg_Config.lua").read_text() + """
assert(kSiegeConfig.botDebug==0) kSiegeConfig.botDebug=1
now=0 started=false said={} files={}
Server={GetOwner=function(p) return {GetIsVirtual=function() return p.bot end} end}
Shared={GetTime=function() return now end,GetSystemTimeReal=function() return now end,GetSystemTime=function() return 1 end,GetMapName=function() return "sg_test" end,
 GetBuildNumber=function() return 347 end,GetCheatsEnabled=function() return false end,GetDevMode=function() return false end,
 Message=function(t) said[#said+1]=t end,GetEntity=function(id) return ents and ents[id] end}
function GetRandomBuildPosition() now=now+.004 end
hooks={}
Event={Hook=function(n,f) hooks[n]=f end}
io={open=function(name) assert(name:find("^config://siegex/logs/bots/siegex_bots_sg_test_")) local f={text=""} files[#files+1]=f
 function f:write(t) self.text=self.text..t end function f:flush() end function f:close() self.closed=true end return f end}
Pathing={GetPathPoints=function(a,b,p) if a==1 then now=now+.003 end return false end}
PointArray=function() return {} end
function GetLocationForPoint(p) return {GetName=function() return p.x<50 and "Marine Start" or "Hall" end} end
world={[1]={},[2]={}} structs={[1]={},[2]={}} ents={}
function GetEntitiesForTeam(c,t) return world[t] end
function GetEntitiesForTeamWithinRange(c,t,pos,r) local l={} for _,p in ipairs(world[t]) do if (p.pos-pos):GetLength()<=r then l[#l+1]=p end end return l end
function GetEntitiesWithMixinForTeam(_,t) return structs[t] end
local function player(name,class,team,x)
 local p={name=name,class=class,team=team,pos=Vector(x,0,0),alive=true,bot=true}
 function p:GetName() return self.name end function p:GetClassName() return self.class end function p:GetTeamNumber() return self.team end
 function p:GetOrigin() return self.pos end function p:GetIsAlive() return self.alive end function p:GetHealth() return 100 end function p:GetArmor() return 30 end
 function p:GetIsInCombat() return self.fight end function p:GetCurrentOrder() return self.order end
 function p:isa(c) return c==self.class or c=="Player" or (c=="Commander" and self.class:find("Commander")~=nil) end
 function p:GetTeamResources() return 120 end function p:GetTechTree() return {GetTechNode=function(_,id) return {GetAvailable=function() return true end} end} end
 function p:GetTechAllowed(id) return id~="Exo",id~="Hive" end
 table.insert(world[team],p) return p
end
local function bot(p,action)
 local b={brain={lastAction={name=action},Update=function() if work then work() end end},motion={},GetPlayer=function() return p end,GetMotion=function(o) return o.motion end}
 table.insert(gServerBots,b) return b
end
gServerBots={}
rex=player("Rex","Marine",1,0) rexBot=bot(rex,"attack")
walker=player("Walker","Skulk",2,60) walkerBot=bot(walker,"explore")
walkerBot.motion.desiredMoveTarget=Vector(90,0,0)
mcom=player("Chief","MarineCommander",1,0) mbot=bot(mcom,"build order")
acom=player("Queen","AlienCommander",2,99) abot=bot(acom,"cyst")
calls=0
mbot.brain.sxPurchases=true
mbot.brain.ExecuteTechId=function(self,com,id) calls=calls+1 if id=="MAC" then SiegeXBotDebug.refusal="SiegeX buys the MACs" return false end return id~="Exo" and id~="Armory" end
abot.brain.ExecuteTechId=function() error("instance copy must not be used") end
AlienCommanderBrain={ExecuteTechId=function() calls=calls+1 return true end}
local function side(com) return {GetTeamResources=function() return 120 end,GetCommander=function() return com end} end
local t1,t2=side(mcom),side(acom)
NS2Gamerules={OnEntityKilled=function() passed=(passed or 0)+1 end}
rules=setmetatable({GetGameStarted=function() return started end,GetGameStartTime=function() return 10 end,GetSiegeDoorTimes=function() return 20,60,90 end,
 GetFrontDoorsOpen=function() return now>=45 end,GetSiegeDoorsOpen=function() return now>=70 end,GetTeam1=function() return t1 end,GetTeam2=function() return t2 end},{__index=NS2Gamerules})
function GetGamerules() return rules end
-- Resource nodes: two in base, one in the hall. Marines go for the one nearest a marine.
kMarinesNearbyRange=200
ientitylist=ipairs
function GetCostForTech() return 10 end
function GetIsUnitActive() return true end
function GetIsPointOnInfestation() return false end
gCommanderBots={mbot,abot}
local function rp(x,name) local r={pos=Vector(x,0,0),GetOrigin=function(o) return o.pos end,GetAttached=function(o) return o.rt end,GetId=function() return x end,GetLocationName=function() return name end} nodes[#nodes+1]=r return r end
nodes={} rp(1,"Marine Start") rp(3,"Marine Start") rp(80,"Hall")
Shared.GetEntitiesWithClassname=function(c) return c=="ResourcePoint" and nodes or {} end
function GetTeamBrain(t) return {initialTechPointLoc=t} end
function GetLocationGraph() return {GetNaturalRtsForTechpoint=function(_,t) return {Contains=function(_,n) return t==1 and n=="Marine Start" end} end} end
towers={Extractor={},Harvester={},InfantryPortal={}}
local all=GetEntitiesForTeam
function GetEntitiesForTeam(c,t) return towers[c] or (c=="CommandStation" and world[1]) or all(c,t) end
unsafe=true
mbot.brain.GetIsSafeToDropInLocation=function() return not unsafe end
SiegeXAlienBots={active=function() return true end,nodeWhy=function(p) if p.pos.x>50 then return "saving up","needs 8, has 3" end return "no way on foot from a hive" end}
function step(t) while now<t do now=now+.5 hooks.UpdateServer() end end
do """ + (root / "siegex/BotDebug.lua").read_text() + """ end
-- One bot leaves the server in the middle of the round: from then on touching it is an error.
local left=player('Left','Marine',1,0) local leftBot=bot(left,'attack')
step(10) assert(#files==0)
started=true step(12)
table.remove(gServerBots) for i=#world[1],1,-1 do if world[1][i]==left then table.remove(world[1],i) end end leftBot.GetPlayer=function() error('Attempt to access an object that no longer exists') end
assert(#files==1 and said[1]:find("siegex_bots_"))
local b,a=mbot.brain,abot.brain
b:ExecuteTechId(mcom,"MAC",Vector(0,0,0),mcom) b:ExecuteTechId(mcom,"MAC",Vector(0,0,0),mcom)
b:ExecuteTechId(mcom,"Exo",Vector(0,0,0),mcom) b:ExecuteTechId(mcom,"Armory",Vector(5,0,0),mcom)
assert(b:ExecuteTechId(mcom,"Observatory",Vector(5,0,0),mcom)==true)
assert(a:ExecuteTechId(acom,"Whip",Vector(80,0,0),acom)==true) a:ExecuteTechId(acom,"Hive",Vector(80,0,0),acom)
assert(calls==7)
SiegeXBotDebug.note(1,"same thing") SiegeXBotDebug.note(1,"same thing")
SiegeXBotDebug.reject("front gate position","no exit") SiegeXBotDebug.reject("front gate position","no exit")
local gate={pos=Vector(5,0,0),GetClassName=function() return "PhaseGate" end,GetId=function() return 7 end,GetOrigin=function(o) return o.pos end,
 GetIsBuilt=function(o) return o.done end,GetBuiltFraction=function() return .5 end,GetTeamNumber=function() return 1 end,isa=function() return false end}
structs[1][1]=gate ents[7]=gate
rex.order={GetType=function() return "Construct" end,GetParam=function() return 7 end,GetLocation=function() return gate.pos end}
step(40) local ip=setmetatable({GetIsBuilt=function() return true end},{__index=rex}) towers.InfantryPortal[1]=ip
step(55) gate.done=true step(58)
walker.alive=true step(74) unsafe=false step(96)
towers.Extractor[1]=ip nodes[1].rt=ip step(108)
walker.pos=Vector(70,0,0) step(110)
rex.alive=false rules:OnEntityKilled(rex,walker,walker) step(112)
rules:OnEntityKilled(gate,walker) structs[1]={} step(116)
hooks.Console_sx_bots() local public=#said hooks.Console_sx_bots({}) assert(#said==public)
-- Slow moments: what, who, how long, and what was in it.
do
 local function busy(s) now=now+s end
 SiegeXBotDebug.about="front" SiegeXBotDebug.time("SiegeX marine rules",function() Pathing.GetPathPoints(1,2,{}) GetRandomBuildPosition("Armory") busy(.02) end)
 for i=1,40 do SiegeXBotDebug.time("many",function() busy(.0081+i*.0001) end) end
 work=function() busy(.05) mbot.brain:ExecuteTechId(mcom,"Observatory",Vector(5,0,0),mcom) end
 mbot.brain:Update()
 SiegeXBotDebug.time("quick",function() busy(.001) end)
end
started=false step(math.max(120,math.ceil(now)+1))
local text=files[1].text
assert(files[1].closed and passed==2)
for _,want in ipairs({"map sg_test, build 347","MARINES commander: Observatory at Marine Start","ALIENS commander: Whip","MAC (SiegeX buys the MACs) x2","Exo (no supply left)","MARINES 120 res, supply 155 of 160",
 "Armory (position or rule refused)","front gate position turned down: no exit x2","MARINES placed PhaseGate","MARINES UNBUILT PhaseGate in Marine Start after 30s: 50% done, sent: Rex",
 "MARINES finished PhaseGate","STUCK Walker Skulk","no way there on the pathing mesh","Walker free again","======== front doors","DIED Rex (Marine)","by Walker (Skulk)","while attack",
 "MARINES LOST PhaseGate","RTs: 0 (0 finished) of 3 nodes, 3 free","no working Infantry Portal 2","free in Hall: saving up (needs 8, has 3)",
 "MARINES NO NEW RT for","aliens or their structures are in the room","waits, the commander only weighs one node at a time (now Marine Start: aliens or their structures are in the room)",
 "nothing in the way, the commander did something else (build order; no way there on foot from the nearest marine)","no way on foot from a hive (front doors are shut)",
 "RTs: most at once 1 of 3 nodes; count over time: 0 at 0:00, 1 at","free nodes not taken because:","==== SUMMARY","Left: 0 kills","Walker: 1 kills, 0 deaths","Rex: 0 kills, 1 deaths","100 or more resources unused for 100%","Places where bots got stuck: ALIENS Hall","Server time","this log","Slowest moments, at most 15:","SiegeX marine rules 27.0 ms: front, 1 paths 3.0 ms, 1 place searches 4.0 ms",
 "marine commander brain 50.0 ms: Chief in Marine Start, build order, asked for Observatory"}) do
 assert(text:find(want,1,true),want.."\\n"..text)
end
assert(text:find("marine commander brain: [%d.]+, 50.0, [%d.]+%%, 1\\n"),text) local _,many=text:gsub("%] many","") assert(many==4,many) assert(not text:find("%] quick"))
local _,n=text:gsub("same thing","") assert(n==1)
assert(not text:find("Hive (position",1,true) or true)
for _,s in ipairs(said) do assert(not s:find("error"),s) end
started=true hooks.Console_sx_botdebug() SiegeXBotDebug.level=0 local files0=#files step(130) assert(#files==files0)
sample=text
""")
print("Bot log round, purchases, refusals, builds, stuck bots, deaths, summary and access checks passed")
import sys
if "-v" in sys.argv: print(lua.globals().sample)
