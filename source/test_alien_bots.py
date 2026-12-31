"""Run with Python and lupa.luajit21. Optional argument is the TEH Workshop mod root.
Uses live TEH function bodies with stand-ins for Spark entities. No server needed.
"""
import re
import sys
from pathlib import Path

s = Path(__file__).resolve().parents[1] / "output/lua"
t = Path(sys.argv[1] if len(sys.argv) > 1 else "G:/SteamLibrary/steamapps/workshop/content/4920/3829798851") / "lua"

from lupa.luajit21 import LuaRuntime
lua=LuaRuntime()
for p in s.rglob("*.lua"):
 try:lua.compile(p.read_text(encoding='utf-8-sig'))
 except Exception as e:raise RuntimeError(str(p)) from e
print('checked',len(list(s.rglob('*.lua'))))
def loadscript(p):
 lua.execute((s.parent/p).read_text())
lua.globals().loadscript=loadscript
lua.execute("""
Script={Load=loadscript}
Event={Hook=function(_,fn) tick=fn end}
now=100
map="sg_slopsiege007"
Shared={GetTime=function()return now end,GetMapName=function()return map end,Message=function(m)error(m)end}
Server={GetOwner=function()return {GetIsVirtual=function() return not human end} end}
function stock(self,com,tech) calls=(calls or 0)+1 return true end
AlienCommanderBrain={ExecuteTechId=stock}
com={isa=function(_,c)return c=="AlienCommander" or c=="Commander" end,GetIsAlive=function()return true end,GetTeamNumber=function()return 2 end,GetTeam=function()return team end,GetTeamResources=function()return 20 end}
team={GetCommander=function()return com end,IsOriginForm=function()return origin end,GetTeamNumber=com.GetTeamNumber,GetTeamResources=com.GetTeamResources}
bot={GetPlayer=function()return com end,brain=AlienCommanderBrain,GetTeamNumber=com.GetTeamNumber}
gCommanderBots={bot}
rules={GetGameStarted=function()return not warmup end,GetTeam2=function()return team end,GetSiegeDoorTimes=function()return 250,600 end,GetGameStartTime=function()return 0 end,GetFrontDoorsOpen=function()return false end}
function GetGamerules()return rules end
kTeam1Index=1 kTeam2Index=2
kTechId=setmetatable({None=0},{__index=function(t,k)rawset(t,k,k)return k end})
function LookupTechData()return 10 end
function GetEnemyTeamNumber()return 1 end
function Vector(x,y,z)return {x=x,y=y,z=z}end
function empty()return {} end
GetEntitiesForTeam=empty GetLocations=empty GetEntities=empty GetEntitiesWithMixinForTeam=empty
Script.Load("lua/sg_Config.lua")
Script.Load("lua/siegex/AlienBots.lua")
A=SiegeXAlienBots
function step()now=now+3 tick()end
step()
assert(not A.active())
map='sg_geeksiege_v332'
SlopsiegeAlienCommander={mapName=map} step() SlopsiegeAlienCommander=nil
human=true step() human=false
origin=true step() origin=false
warmup=true step() warmup=false
assert(#A.updates==0 and AlienCommanderBrain.ExecuteTechId==stock)
step()
assert(#A.updates==9 and AlienCommanderBrain.ExecuteTechId~=stock)
do -- An error in one of them does not stop those after it.
 local plain,say,ran,bad={},Shared.Message,0,0 for i,f in ipairs(A.updates) do plain[i]=f A.updates[i]=function()end end
 local text={} Shared.Message=function(m)text[#text+1]=m end
 A.updates[2]=function()bad=bad+1 error('broken here')end A.updates[3]=function()ran=ran+1 end
 for i=1,8 do step() end assert(ran==8 and bad==2,ran..' '..bad) assert(#text==1 and text[1]:find('broken here'))
 Shared.Message=say for i,f in ipairs(plain) do A.updates[i]=f end
end
A.AlienReserve=function()return 15 end
assert(not bot.brain:ExecuteTechId(com,kTechId.Whip))
assert(bot.brain:ExecuteTechId(com,kTechId.Harvester))
map="sg_slopsiege007"
assert(bot.brain:ExecuteTechId(com,kTechId.Whip))
map="sg_test"
kSiegeConfig.botAlienEnabled=false
assert(bot.brain:ExecuteTechId(com,kTechId.Whip))
kSiegeConfig.botAlienEnabled=true
kSiegeMapHasAlienPlan=true
assert(bot.brain:ExecuteTechId(com,kTechId.Whip))
kSiegeMapHasAlienPlan=nil
human=true assert(bot.brain:ExecuteTechId(com,kTechId.Whip)) human=false
print('guards and reserve passed')
""")
def fn(p,name):
 return re.search(r'^function '+name+r'\(.*?^end\b',p.read_text(),re.M|re.S).group()
lua.execute("Hive={} CommanderBrain={} PROFILE=function()end DebugPrint=function()end EnumToString=function()end")
lua.execute(fn(t/'CNBalance/Structures/Alien/Hive.lua','Hive:GetTechButtons'))
lua.execute(fn(t/'bots/CommanderBrain.lua','CommanderBrain:ExecuteTechId'))
lua.execute("""
function GetTeamInfoEntity()return nil end
hive=setmetatable({bioMassLevel=1,bioMassPreserve=2,GetTechId=function()return kTechId.CragHive end, GetIsAlive=com.GetIsAlive, GetIsBuilt=com.GetIsAlive,GetTeamNumber=com.GetTeamNumber,GetOrigin=function()return Vector(0,0,0)end,GetBioMassLevel=function()return 2 end,GetTechAllowed=function()return true,true end},{__index=Hive})
local tree={GetTechNode=function(_,id)return {id=id,GetIsResearch=function()return false end} end}
function team:GetTechTree()return tree end
com.GetTechTree=team.GetTechTree
function com:ProcessTechTreeActionForEntity(node,_,_,_,_,host)
 assert(host==hive)
 bought=node.id
 return true
end
function com:SetTechCooldown()end
function GetIsBuildTunnelTech()return false end
function GetEntitiesForTeam(name) if name=='Hive' then return {hive} end return {} end
A.AlienReserve=function()return 0 end
kSiegeConfig.botAlienChambers=0
bot.brain=CommanderBrain
now=200
A.updates[3]()
assert(bought=='RecoverBiomassOne',tostring(bought))
hive.bioMassPreserve=1
now=210
A.updates[3]()
assert(bought=='ResearchBioMassOne',tostring(bought))
print('TEH Hive buttons and CommanderBrain research passed')
bot.brain=AlienCommanderBrain
local entrance={GetIsAlive=com.GetIsAlive,GetOrigin=function()return 0 end,GetId=function()return 11 end,GetLocationName=function()return 'hive' end}
function GetEntitiesForTeam(name)if name=='TunnelEntrance' then return {entrance} end return {} end
function GetTeamInfoEntity()return {GetTunnelManager=function()return {GetComplimentaryBuildTechIdForTunnelEntrance=function()return kTechId.BuildTunnelExitOne end} end}end
function GetLocationForPoint(p)return {GetName=function()return p.room end}end
local function tunnel(distance,room)
 local pos=setmetatable({room=room},{__sub=function()return {GetLength=function()return distance end} end})
 return bot.brain:ExecuteTechId(com,kTechId.BuildTunnelExitOne,pos,com)
end
assert(not tunnel(30,'front'))
assert(not tunnel(50,'hive'))
assert(tunnel(50,'front'))
local inRange = A.IsInArcRange
A.IsInArcRange=function()return true end
function GetRandomBuildPosition()return nil end
assert(not bot.brain:ExecuteTechId(com,kTechId.Shell,{room='enemy'},com))
A.IsInArcRange=inRange
print('tunnel placement passed')
""")
ph=(t/'CNBalance/Structures/Alien/Pheromone.lua').read_text()
lua.execute(re.search(r'    function CreatePheromone\(.*?^    end\b',ph,re.S|re.M).group())
lua.execute("""
local cooldowns={}
function com:GetIsTechOnCooldown(tech)return (cooldowns[tech] or 0)>now end
function com:SetTechCooldown(tech,cd,start)cooldowns[tech]=start+cd end
local markers={}
kTechDataCooldown='cooldown'
function LookupTechData(id,key)if key==kTechDataCooldown then return id==kTechId.ThreatMarker and 30 or 5 end return 0 end
function Vector()return 0 end
Pheromone={kMapName='Pheromone'}
function team:AddTeamResources(cost)assert(cost==0)end
function CreateEntity()
 local m={GetTeam=com.GetTeam,GetId=function(self)return self end,GetType=function(self)return self.kind end,Initialize=function(self,id)self.kind=id end}
 table.insert(markers,m)
 return m
end
function GetEntities()return markers end
function DestroyEntity(m)m.dead=true end
local threat=A.mark(kTechId.ThreatMarker,1)
local expansion=A.mark(kTechId.ExpandingMarker,2)
assert(threat and expansion and not threat.dead and not expansion.dead)
now=now+12
assert(not A.mark(kTechId.ThreatMarker,3))
assert(A.mark(kTechId.ExpandingMarker,4) and expansion.dead and not threat.dead)
print('TEH simultaneous markers and separate cooldowns passed')
""")
