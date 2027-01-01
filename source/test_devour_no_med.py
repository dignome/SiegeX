"""The bot commander and a marine inside an Onos, with TEH's own medpack, bot commander and healing code. Argument: the lua folder of TEH's siege pack."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"; teh = Path(sys.argv[1]); read = lambda p: (teh / p).read_text(encoding="utf-8-sig", errors="replace").replace("\r\n", "\n")
def fn(p, name): return re.search(r"^( *)function " + re.escape(name) + r"\(.*?^\1end\b", read(p), re.M | re.S).group()
def world(fixed):
    lua = LuaRuntime(); lua.execute("""
V={} V.__index=V function Vector(x,y,z) if type(x)=='table' then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end
Coords={GetTranslation=function() end} Server={} now=100 players={} hives={} fields={} drops={} Shared={GetTime=function() return now end,Message=error,GetEntity=function() end,TraceRay=function() return {fraction=1} end,GetEntitiesWithClassname=function(c) return c=='Hive' and hives or fields end} ientitylist=ipairs
CollisionRep,PhysicsMask={},{} EntityFilterAll=function() end kTechId={MedPack='MedPack'} kMedPackCost,kMedFieldCost,kMultiMedRadius,kMedFieldRadius=1,5,4.5,4.5 kMaxTeamResources=200 function PROFILE() end Script={Load=function() end}
LiveMixin={} MedPack={kHealth=40,kPickupDelay=.5,TriggerEffects=function() end,GetCoords=function() end} DropPack={OnInitialized=function() end}
Marine=setmetatable({},{__index=LiveMixin}) DevouredPlayer=setmetatable({},{__index=Marine})
function add(class,x,hp) local p=setmetatable({class=class,pos=Vector(x,0,0),hp=hp,max=100},{__index=class=='DevouredPlayer' and DevouredPlayer or Marine}) players[#players+1]=p return p end
function Marine:isa(c) return c==self.class or c=='Marine' or c=='Player' end function Marine:GetIsAlive() return true end function Marine:GetOrigin() return self.pos end function Marine:GetHealth() return self.hp end function Marine:GetMaxHealth() return self.max end function Marine:SetHealth(v) self.hp=v end
function Marine:AmountDamaged() return self.max-self.hp end function Marine:ClampHealing(v) return v end function Marine:AddRegeneration() end function Marine:TriggerEffects() end function Marine:GetArmor() return 0 end Marine.GetMaxArmor=Marine.GetArmor Marine.SetArmor=function() end
function GetEntitiesForTeam() return players end function GetEntitiesForTeamWithinXZRange(_,_,o,r) local l={} for _,p in ipairs(players) do if math.abs(p.pos.x-o.x)<=r then l[#l+1]=p end end return l end
CommanderBrain={ExecuteTechId=function(_,_,t,p) drops[#drops+1]=p return true end,Update=function() end}
com={isa=function(_,c) return c=='MarineCommander' end,GetTeamNumber=function() return 1 end,GetTeamResources=function() return 50 end,GetClient=function() end} bot={GetPlayer=function() return com end}""")
    lua.execute(fn("LiveMixin.lua", "LiveMixin:AddHealth")); lua.execute(fn("LiveMixin.lua", "LiveMixin:GetCanBeHealed")); lua.execute(fn("MedPack.lua", "MedPack:GetIsValidRecipient"))
    m = read("CNBalance/MedPack.lua"); a = m.index("local function IsMedTarget"); b = m.index("local function StartField"); c = m.index("local oldGetIsValidRecipient")
    lua.execute("function MedPack_IsAreaHeal() return false end " + m[a:b].replace("local function HealTick", "function HealTick") + m[c:m.index("function MedPack:OnInitialized")])
    if fixed:
        lua.execute((root / "siegex/DevourNoMed.lua").read_text().replace("CommanderBrain.ExecuteTechId and", "CommanderBrain.later and"))
    lua.execute(read("CNBalance/MedFieldBots.lua"));
    if fixed: lua.execute((root / "siegex/DevourNoMed.lua").read_text())
    lua.execute(""); lua.execute("brain=setmetatable({},{__index=CommanderBrain}) function tick() now=now+5 brain:Update(bot) return #drops end"); return lua
# As it was: a drop for the marine in the stomach.
world(False).execute("kMedFieldTickHeal=10 local d=add('DevouredPlayer',0,50) assert(tick()==1) d:AddHealth(40) assert(d.hp==90)")
w = world(True); w.execute("""kMedFieldTickHeal=10 local d=add('DevouredPlayer',0,50) d.id=7 Shared.GetEntity=function(i) return i==7 and d end assert(tick()==0)
for _,t in ipairs({7,false}) do assert(brain:ExecuteTechId(com,'MedPack',Vector(0,0,0),com,t or nil)==false) end assert(tick()==0)
hives[1]={GetTeamNumber=function() return 2 end,GetIsAlive=function() return true end,GetOrigin=function() return Vector(5,0,0) end} assert(tick()==0) hives={}      -- nor an Area Heal by a hive
-- As TEH has it: a person may drop one for him, and an Area Heal reaches him.
assert(MedPack.GetIsValidRecipient(MedPack,d) and MedPack_GetPlacementAllowed('MedPack',Vector(0,0,0),nil,com)) HealTick({GetTeamNumber=function() return 1 end,GetOrigin=function() return Vector(0,0,0) end}) assert(d.hp==60) d:AddHealth(20) assert(d.hp==80)
-- The bot commander still helps a hurt marine beside the Onos, and other things it does go through.
local m=add('Marine',2,50) assert(tick()==1) assert(brain:ExecuteTechId(com,'Scan',Vector(0,0,0),com)==true and #drops==2)
-- Two hurt marines and he are not the three an Area Heal is for; three hurt marines are.
mode=nil MedPack_SetServerAreaHeal=function(_,a) mode=a end com.GetClient=function() return 1 end add('Marine',3,50) assert(tick()==3 and mode==false) add('Marine',1,50) assert(tick()==4 and mode==true)
-- Empty ground: a medpack may still be left there.
assert(brain:ExecuteTechId(com,'MedPack',Vector(90,0,0),com)==true)""")
# Pre-combat: a marine in the arena is none of the bot commander's business, one outside is.
w = world(True); w.execute("""kMedFieldTickHeal=10 kTechId.AmmoPack,kTechId.CatPack,kTechId.NanoShield='AmmoPack','CatPack','NanoShield' SiegeXPractice={room={},inside=function(p) return p:GetOrigin().x>=500 end}
local a=add('Marine',500,30) Shared.GetEntity=function(i) return i==7 and a end assert(tick()==0) for _,t in ipairs({'MedPack','AmmoPack','CatPack','NanoShield'}) do assert(brain:ExecuteTechId(com,t,Vector(500,0,0),com,7)==false) end assert(#drops==0)
add('Marine',0,50) assert(tick()==1 and drops[1].x<100) SiegeXPractice.room=nil assert(brain:ExecuteTechId(com,'AmmoPack',Vector(500,0,0),com,7)==true)""")
lua = LuaRuntime(); lua.execute("MedPack={GetIsValidRecipient=function() return true end}"); lua.execute((root / "siegex/DevourNoMed.lua").read_text()); lua.execute("assert(not MedPack.sxReached)")      # without TEH
print("Bot commander drops nothing for a marine inside an Onos; persons, Area Heal and marines beside it as in TEH passed")
