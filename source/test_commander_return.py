"""An empty commander's chair gets a bot, with TEH's own bot controller, chair and commander login code. Argument: the lua folder of TEH's siege pack."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"; teh = Path(sys.argv[1]); read = lambda p: (teh / p).read_text(encoding="utf-8-sig", errors="replace").replace("\r\n", "\n")
def fn(p, name): return re.search(r"^( *)function " + re.escape(name) + r"\(.*?^\1end\b", read(p), re.M | re.S).group()
def world(**cfg):
    lua = LuaRuntime(); lua.execute("""
Server={GetOwner=function(p) return p.client end,CreateEntity=function() if full then return {Initialize=function() error('no slot') end,GetPlayer=function() end} end return setmetatable({},{__index=CommanderBot}) end,SendNetworkMessage=function(p,_,m) chat[#chat+1]=m end} chat={} said={} now=0
Shared={GetTime=function() return now end,Message=function(m) said[#said+1]=m end,GetEntitiesWithClassname=function() return players end} ientitylist=ipairs Event={Hook=function(_,f) tick=f end} function PROFILE() end function DestroyEntity() end function BuildChatMessage(...) return select(6,...) end
kTeam1Index,kTeam2Index,kMarineTeamType,kAlienTeamType=1,2,1,2 kSiegeConfig={commanderReturn=true,commanderReturnSeconds=20} table.icount=function(t) return #t end players={} gCommanderBots={} gServerBots={}
Player={} Player.__index=Player function Player:GetTeamNumber() return self.team end function Player:isa(c) return c=='Player' or c==self.class end function Player:GetIsAlive() return self.alive end
function person(virtual) local p=setmetatable({class='Marine',team=0,alive=true},Player) p.client={GetIsVirtual=function() return virtual end,p=p} players[#players+1]=p return p end
CommanderBot={kMapName='c'} function CommanderBot:Initialize(t) self.team=t self.p=person(true) self.p.alive=false self.teamJoined=false table.insert(gCommanderBots,self) table.insert(gServerBots,1,self) return true end
function CommanderBot:GetPlayer() return self.p end function CommanderBot:GetTeamNumber() return self.team end function CommanderBot:Disconnect() gone=(gone or 0)+1 for _,l in ipairs({gCommanderBots,gServerBots,players}) do for i=#l,1,-1 do if l[i]==self or l[i]==self.p then table.remove(l,i) end end end out(self.p) end
Chair={} Chair.__index=Chair function Chair:GetIsBuilt() return true end function Chair:GetIsAlive() return not self.dead end function Chair:GetIsOccupied() return self.occupied end function Chair:LoginPlayer(p) assert(p.alive and p.team==self.team and not self.occupied) self.occupied,self.p=true,p p.class='Commander' if p.client then last[self.team]=p.client:GetIsVirtual() end return p end
station={setmetatable({team=1},Chair),setmetatable({team=2},Chair)} last={}
function out(p) for _,c in ipairs(station) do if c.p==p then c.p,c.occupied=nil,false p.class='Marine' end end end
function GetEntitiesForTeam(c,t) if c=='CommandStructure' then return {station[t]} end local l={} for _,p in ipairs(players) do if p.team==t and p:isa(c) then l[#l+1]=p end end return l end
PlayingTeam={} function newteam(n) return setmetatable({GetTeamNumber=function() return n end,ReplaceRespawnPlayer=function(_,p) p.alive=true end},{__index=PlayingTeam}) end teams={newteam(1),newteam(2)} class=function(n) _G[n]={} end
function GetTeamInfoEntity(t) return {GetLastCommIsBot=function() return last[t] end} end
""")
    lua.execute(fn("PlayingTeam.lua", "PlayingTeam:GetHasCommander")); lua.execute("BotTeamController={}")
    for n in ("GetCommanderBot", "GetTeamHasCommander", "RemoveCommanderBots"): lua.execute(fn("bots/BotTeamController.lua", "BotTeamController:" + n))
    login = fn("NS2Gamerules.lua", "NS2Gamerules:OnCommanderLogin"); lua.execute("NS2Gamerules={}\n" + login)
    lua.execute("""rules=setmetatable({botTeamController=BotTeamController,gameInfo={GetRookieMode=function() return true end},GetTeam=function(_,n) return teams[n] end,GetGameStarted=function() return started end,GetGameStartTime=function() return 0 end,JoinTeam=function(_,p,t) p.team=t end},{__index=NS2Gamerules}) function GetGamerules() return rules end started=true
function run(s) for _=1,s do now=now+1 tick() end end function com(t) local p=station[t].p return p and (p.client:GetIsVirtual() and 'bot' or 'person') or 'empty' end
function sit(p) assert(rules:OnCommanderLogin({GetTeamNumber=function() return p.team end,GetTeam=function() return teams[p.team] end},p)) station[p.team]:LoginPlayer(p) end
me=person(false) me.team=1""")
    for k, v in cfg.items(): lua.globals().kSiegeConfig[k] = v
    lua.execute((root / "siegex/CommanderReturn.lua").read_text()); return lua
w = world(); w.execute("""station[2].dead=true sit(me) run(60) assert(com(1)=='person' and #gCommanderBots==0) out(me) run(19) assert(com(1)=='empty') run(2) assert(com(1)=='bot' and #gCommanderBots==1 and gCommanderBots[1].teamJoined and rules.removeCommanderBots)
assert(#chat==1 and chat[1]:find('No commander for 20 seconds') and said[1]:find('marines had no commander')) run(100) assert(#gCommanderBots==1 and #chat==1)
-- He takes the chair back: the game sends the bot away. He leaves again: it returns again.
sit(me) assert(com(1)=='person' and gone==1 and #gCommanderBots==0) run(50) out(me) run(15) sit(me) run(5) out(me) run(15) assert(com(1)=='empty') run(8) assert(com(1)=='bot')
-- Next round.
started=false BotTeamController:RemoveCommanderBots() run(60) assert(com(1)=='empty' and #gCommanderBots==0)""")
# Both teams; none while somebody gets in, without a chair, without people, in the modes without a commander, or switched off.
world().execute("run(23) assert(com(1)=='bot' and com(2)=='bot' and #chat==1)")
for quiet in ("station[1].occupied=true station[2].occupied=true", "station[1].dead,station[2].dead=true,true", "players={}", "station[1].dead=true teams[2].IsOriginForm=function() return true end", "station[1].dead=true teams[2].originTechNode={GetResearching=function() return true end}", "SlopsiegeSiegeCommander,SlopsiegeAlienCommander={},{}", "kSiegeConfig.commanderReturn=false", "started=false"):
    world().execute(quiet + " run(200) assert(#gCommanderBots==0 and #chat==0)")
world().execute("teams[1].IsCombatEngineers=function() return true end teams[1].combatEngineersTechNode={GetResearching=function() return true end} run(23) assert(com(1)=='bot')")      # still needed there
world(commanderReturnSeconds=45).execute("run(44) assert(com(1)=='empty') run(3) assert(com(1)=='bot')")
# Origin Form picked before the round: TEH's own countdown code, and nobody is put in the hive, before or after.
ot = read("CNBalance/AlienTeam.lua"); lua = world(); lua.execute("AlienTeam=setmetatable({},{__index=PlayingTeam}) PlayingTeam.OnGameStateChanged=function() end kGameState={Countdown=1,Started=2} kOriginFormAdditionalTRes=0 NutrientMist={} CreateEntity=function() end\n" + fn("CNBalance/AlienTeam.lua", "AlienTeam:OnGameStateChanged") + "\n" + fn("CNBalance/AlienTeam.lua", "AlienTeam:IsOriginForm"))
lua.execute("""started=false local t=setmetatable({GetTeamNumber=function() return 2 end,AddTeamResources=function() end,GetInitialTechPoint=function() return {GetOrigin=function() end} end,originTechNode={SetResearched=function(s,v) s.done=v end,GetResearched=function(s) return s.done end}},{__index=AlienTeam}) teams[2]=t
run(60) assert(#gCommanderBots==0) t:OnGameStateChanged(1) assert(t:IsOriginForm()) t:OnGameStateChanged(2) started=true run(300) assert(com(2)=='empty' and com(1)=='bot')
-- A person who sits in the hive in Origin Form and leaves again is not followed by a bot either.
me.team=2 station[2]:LoginPlayer(me) run(5) out(me) run(100) assert(com(2)=='empty')""")
# A bot somebody else added is not doubled. A full server: tried again, no flood.
world().execute("local b=Server.CreateEntity() b:Initialize(1) run(200) assert(#gCommanderBots==2)")
world().execute("station[2].dead=true full=true run(100) assert(#said<=8 and #said>=4,#said) full=false run(55) assert(com(1)=='bot')")
print("Empty commander's chair: time, both teams, taking it back, next round, modes without commander, foreign bots, full server and switch passed")
