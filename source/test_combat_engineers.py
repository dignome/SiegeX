"""The bot commander and marine bots in TEH's Combat Engineers, with TEH's own list of what a commander may do. Argument: the lua folder of TEH's siege pack."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua/siegex"; teh = Path(sys.argv[1]) / "CNBalance"
m = (root / "MarineBots.lua").read_text(); shared = (teh / "CombatEngineers_Shared.lua").read_text(encoding="utf-8-sig"); lock = (teh / "CombatEngineers_Commander.lua").read_text(encoding="utf-8-sig")
fn = lambda name: re.search(r"^local function " + name + r"\(.*?^end\b", m, re.M | re.S).group()
lua = LuaRuntime(); lua.execute("""kTechId=setmetatable({None='None'},{__index=function(_,k) return k end}) MarineCommander={} function GetCombatEngineersWarmup() return false end on=true now=100 Shared={GetTime=function() return now end,TraceRay=function() return {} end} Vector=function() return setmetatable({},{__add=function(a) return a end,__sub=function(a) return a end}) end
CollisionRep,PhysicsMask={},{} function EntityFilterAllButIsa() end config={} debugLog=nil function mapPlan() return false end
""" + re.search(r"kCombatEngineersCommanderAllowed =.*?\n\}", shared, re.S).group() + "\n" + lock[lock.index("local function GetTechNodeFor"):lock.index("-- ====", lock.index("function MarineCommander:GetIsCombat"))]
+ "\n" + fn("lockedOut").replace("local ", "", 1) + "\n" + "local kPayLeast,kPayRest=2,60\n" + fn("canPay").replace("local ", "", 1) + """
com=setmetatable({GetTechTree=function() return {GetTechNode=function(_,t) return {GetResearched=function() return on and t=='CombatEngineers' end,GetResearching=function() return false end} end} end},{__index=MarineCommander})
-- The commander bot's brain: refused things neither chosen nor tried, scans, beacon and ARCs as before.
rules={GetGameStarted=function() return true end} function GetGamerules() return rules end function botCommander() return com end function armorySequence() end function budget() return 0,false end function competingResearch() end function allowedByBudget() return true end function allowPurchase() return true end function busy() end
tried={} local class={ExecuteTechId=function(_,_,id) tried[#tried+1]=id return true end,GetDoableTechIds=function() return {Armory={},MedPack={},Weapons1={},Scan={},DistressBeacon={},Sentry={},ARCDeploy={}} end}
bot={brain=setmetatable({},{__index=class}),GetPlayer=function() return com end} gCommanderBots={bot}
""" + fn("guardExpansion").replace("local ", "", 1).split("-- Tell the")[0] + """
guardExpansion(com) local b=bot.brain
for _,id in ipairs({'Armory','PhaseGate','MedPack','Weapons1','ARC','MAC','UpgradeRoboticsFactory'}) do assert(b:ExecuteTechId(com,id,Vector())==false,id) end assert(#tried==0)
for _,id in ipairs({'Scan','DistressBeacon','Sentry','ARCDeploy','ARCUndeploy','Recycle'}) do assert(b:ExecuteTechId(com,id,Vector())==true,id) end assert(#tried==6)
local can=b:GetDoableTechIds(com) assert(not can.Armory and not can.MedPack and not can.Weapons1 and can.Scan and can.DistressBeacon and can.Sentry and can.ARCDeploy)
on=false can=b:GetDoableTechIds(com) assert(can.Armory and can.MedPack and b:ExecuteTechId(com,'Armory',Vector())==true) on=true
-- A marine bot without resources is not sent to a building he has to pay for, nor held at it.
local brain={} local p={res=1,GetResources=function(s) return s.res end,GetControllingBot=function() return {brain=brain} end}
local mine={ceIsCombatEngineersStructure=true,GetIsBuilt=function() return false end} local other={GetIsBuilt=function() return false end}
assert(canPay(other,p,0) and not canPay(mine,p,0)) p.res=30 assert(not canPay(mine,p,59) and canPay(mine,p,61)) p.res=0
GetCombatEngineersStructureCurrentCost=function() return 10 end mine.ceResSpent=10 assert(canPay(mine,p,200)) mine.ceResSpent=9 assert(not canPay(mine,p,200))""")
r = (root / "StructureRequest.lua").read_text(); assert r.index("Use your Combat Builder") < r.index('"SiegeXStructureMenu", {token=token}')
print("Combat Engineers: commander's choices and orders, paying marine bots and structure requests passed")
