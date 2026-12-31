"""The marine bot commander without TEH: a base in several rooms still has one of each building, and gets on with its research.
Runs the game's own senses, tech path and unit choice. Argument: the game's ns2/lua folder."""
import sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
stock = Path(sys.argv[1]); s = Path(__file__).resolve().parents[1] / "output/lua"
text = lambda p: p.read_bytes().decode("latin1").replace("\xef\xbb\xbf", "")
entity = text(stock / "Entity.lua")
entity = entity[entity.index("function GetEntitiesAliveForTeamByLocationWithTechId"):]
entity = entity[:entity.index("function GetEntitiesForTeamByLocation(")]

def game(fix=True, teh=False):
    lua = LuaRuntime(encoding="latin1"); g = lua.globals()
    g.GetFileExists = lambda p: teh and p == "lua/CNBalance/MarineComPlan.lua"
    lua.execute("""Server={} Script={Load=function() end} PROFILE=function() end Log=function() end
kTeam1Index,kTeam2Index=1,2 kExosuitCost=40
function enum(t) local r={} for i,n in ipairs(t) do r[n]=i r[i]=n end return r end
function set(t) local r={} for _,v in ipairs(t) do r[v]=true end return r end
kTechId=setmetatable({},{__index=function(_,k) return k end})
kTechType=enum({'Invalid','Research','Upgrade','Build'}) kHasTechResult=enum({'NotStarted','InProgressOrUnbuilt','HasTech'})
kTechDataUpgradeTech='up' function LookupTechData(id,_,d) return ({AdvancedArmory='Armory',ARCRoboticsFactory='RoboticsFactory',ExoPrototypeLab='PrototypeLab'})[id] or d end
local V={} V.__index=V function at(x) return setmetatable({x=x},V) end
V.__sub=function(a,b) return at(a.x-b.x) end function V:GetLength() return math.abs(self.x) end
world={} rooms={base=1,side=2} function HasMixin() return true end
function new(class,x,room,tech) local e={class=class,x=x,locationId=rooms[room],tech=tech or class,alive=true}
 function e:isa(c) return c=='ScriptActor' or c==class end function e:GetTechId() return self.tech end function e:GetTeamNumber() return 1 end
 function e:GetIsAlive() return self.alive end function e:GetOrigin() return at(self.x) end function e:GetLocationId() return self.locationId end
 function e:GetIsBuilt() return not self.unbuilt end function e:GetResearchingId() return self.job end
 world[#world+1]=e return e end
function GetEntitiesForTeam(c) local r={} for _,e in ipairs(world) do if e.class==c then r[#r+1]=e end end return r end
Shared={GetStringIndex=function(n) return rooms[n] or 0 end,GetTime=function() return 0 end,GetEntitiesWithClassname=function(c) local l=GetEntitiesForTeam(c)
 return {GetSize=function() return #l end,GetEntityAtIndex=function(_,i) return l[i+1] end} end}
function GetGamerules() return {GetTeam1=function() return {startTechPoint={GetOrigin=function() return at(0) end}} end} end
SiegeXPractice={inside=function(e) return e.arena end} SiegeXFactorySpot=function() return spot end
function GetLocationGraph() return {GetTechpointLocations=function() return {} end} end
BrainSenses=setmetatable({},{__call=function(c) return setmetatable({},c) end}) BrainSenses.__index=BrainSenses function BrainSenses:Initialize() self.name2eval={} end function BrainSenses:Add(n,f) self.name2eval[n]=f end
function BrainSenses:Get(n) if n=='wantsSiege' then return siege end if n=='gameMinutes' then return 1 end return self.name2eval[n](self,nil) end
function class(n) end function GetTechTree() return tree end
done={} local researches=set({'Armor1','Armor2','Armor3','Weapons1','Weapons2','Weapons3','PhaseTech','MinesTech','ShotgunTech','GrenadeTech','JetpackTech','AdvancedMarineSupport','DualMinigunTech'})
local upgrades=set({'AdvancedArmoryUpgrade','UpgradeRoboticsFactory','UpgradeToExoPrototypeLab'})
tree={GetHasTech=function(_,id) return done[id]==true end,GetTechNode=function(_,id) return {GetIsResearch=function() return researches[id]==true end,GetIsUpgrade=function() return upgrades[id]==true end,
 GetIsBuild=function() return not researches[id] and not upgrades[id] end,GetTechType=function() return kTechType.Build end,GetResearched=function() return done[id]==true end,GetResearching=function() return false end} end}
""")
    lua.execute(entity + "\n" + text(stock / "bots/MarineCommanerBrain_TechPath.lua"))
    lua.execute(text(stock / "bots/MarineCommanderBrain_Utility.lua"))
    lua.execute(text(stock / "bots/MarineCommanderBrain_Senses.lua"))
    if fix: lua.execute(text(s / "siegex/MarineBase.lua"))
    lua.execute("""senses=CreateMarineComSenses()
brain={GetStartingTechPoint=function() return 'base' end,GetStartingLocationId=function() return 1 end,GetSenses=function() return senses end}
bot={brain=brain,GetTeamNumber=function() return 1 end,SendTeamMessage=function() end} senses.bot=bot com=bot
function step() local id=GetMarineComNextTechStep(bot,brain,com) return id end
for _,id in ipairs({'Armor1','Armor2','Weapons1','Weapons2','PhaseTech','MinesTech','ShotgunTech','GrenadeTech'}) do done[id]=true end
new('CommandStation',0,'base') new('ArmsLab',5,'base') armory=new('Armory',8,'base') new('PhaseGate',9,'base') new('Observatory',7,'base')""")
    return lua
RUN = "armory.tech='AdvancedArmory' lab=new('PrototypeLab',14,'side')"

# The game alone wants a second lab; TEH's files are left as they are.
for lua in (game(fix=False), game(teh=True)):
    assert lua.eval("step()") == "AdvancedArmoryUpgrade"
    lua.execute(RUN); assert lua.eval("step()") == "PrototypeLab"
lua = game()
lua.execute("""assert(step()=='AdvancedArmoryUpgrade')
armory.tech='AdvancedArmory' assert(step()=='PrototypeLab')              -- none yet: one is wanted
lab=new('PrototypeLab',14,'side') lab.unbuilt=true assert(step()~='PrototypeLab')
lab.unbuilt=nil assert(step()=='JetpackTech')                            -- one is enough, jetpacks next
lab.alive=false assert(step()=='PrototypeLab') lab.alive=true            -- lost: built again
lab.arena=true assert(step()=='PrototypeLab') lab.arena=nil              -- the practice arena's is not ours
lab.x=60 assert(step()=='PrototypeLab') lab.x=14
for _,id in ipairs({'JetpackTech','AdvancedMarineSupport','Armor3','Weapons3'}) do done[id]=true end
brain.techStrategy='exo' done.DualMinigunTech=false assert(step()=='UpgradeToExoPrototypeLab')
assert(GetBaseUnitFromDoables(senses,brain,{lab})==lab)                  -- and it is upgraded where it stands
lab.tech='ExoPrototypeLab' assert(step()=='DualMinigunTech')
-- A building in the base's own room goes first; far ones and none at all.
local own=new('ArmsLab',20,'base') local far=new('ArmsLab',60,'side')
assert(GetBaseUnitFromDoables(senses,brain,{lab,own})==own and not GetBaseUnitFromDoables(senses,brain,{far}) and not GetBaseUnitFromDoables(senses,brain,nil))
-- An Armory next door that is upgraded; the front's gate at 20 m is not the base's.
armory.locationId=2 assert(senses:Get('mainAdvancedArmory')==armory and senses:Get('mainArmory')==armory)
for _,e in ipairs(world) do if e.class=='PhaseGate' then e.locationId=2 e.x=20 end end assert(not senses:Get('mainPhaseGate'))
-- ARC factory: next door, and at the map's own place further off.
siege=true local rf=new('RoboticsFactory',22,'side')
assert(senses:Get('mainRoboticsFactory')==rf and not senses:Get('mainARCRoboticsFactory'))
rf.tech='ARCRoboticsFactory' assert(senses:Get('mainARCRoboticsFactory')==rf)
rf.x=35 assert(not senses:Get('mainRoboticsFactory')) spot=at(33) assert(senses:Get('mainARCRoboticsFactory')==rf)""")
print("Marine base over several rooms: one lab, Jetpacks next, upgrades where the building stands")
