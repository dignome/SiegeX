"""Bot Onos health and armor share, against the game's own LiveMixin, BiomassHealthMixin and armor code, and TEH's. Arguments: the game's ns2/lua folder, the lua folder of TEH's siege pack."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"; game = Path(sys.argv[1])
read = lambda n: (game / n).read_text(encoding="utf-8-sig", errors="replace").replace("\r\n", "\n")
def fn(file, name):
    m = re.search(r"^( *)function " + re.escape(name) + r"\(.*?^\1end\b", read(file), re.M | re.S); assert m, name; return m.group()
def world(teh=False):
    lua = LuaRuntime(); lua.execute("""
Server={GetOwner=function(o) return o.owner end} now=0 Shared={GetTime=function() return now end,Message=error} Event={Hook=function(_,f) tick=f end}
function GetFileExists() return TEH end kTeam2Index=2 kSiegeConfig={botOnosHealth=1} function PROFILE() end math.round=function(v) return math.floor(v+.5) end
function Clamp(v,a,b) return math.max(a,math.min(b,v)) end function GetHasCarapaceUpgrade(o) return o.cara end
LiveMixin={kMaxHealth=8191,kMaxArmor=2045} BiomassHealthMixin={} Alien={} Onos={} list={} function GetEntitiesForTeam() return list end TEH=%s
""" % str(teh).lower())
    for n in ("GetHealth", "SetHealth", "GetMaxHealth", "SetMaxHealth", "AdjustMaxHealth", "GetHealthFraction", "GetArmorScalar", "GetArmor", "SetArmor", "GetMaxArmor", "SetMaxArmor", "AdjustMaxArmor"):
        try: lua.execute(fn("LiveMixin.lua", "LiveMixin:" + n))
        except AssertionError: pass
    lua.execute(fn("BiomassHealthMixin.lua", "BiomassHealthMixin:UpdateHealthAmount")); lua.execute(fn("Alien.lua", "Alien:UpdateArmorAmount"))
    b = read("BalanceHealth.lua"); lua.execute("\n".join(re.findall(r"kOnos\w+ *= *[\d.]+", b)) + "\nOnos.kHealth=kOnosHealth Onos.kArmor=kOnosArmor kOnosBaseCarapaceUpgradeAmount=kOnosBaseCarapaceUpgradeAmount or 40 kOnosCarapaceArmorPerBiomass=kOnosCarapaceArmorPerBiomass or 12")
    for n in ("GetBaseArmor", "GetBaseHealth", "GetHealthPerBioMass", "GetBaseCarapaceArmorBuff", "GetCarapaceBonusPerBiomass"): lua.execute(fn("Onos.lua", "Onos:" + n))
    lua.execute("""for _,m in ipairs({LiveMixin,BiomassHealthMixin,Alien}) do for k,v in pairs(m) do Onos[k]=Onos[k] or v end end Onos.__index=Onos
function Onos:GetIgnoreHealth() return false end function Onos:GetIsAlive() return true end function hatch(bot) local o=setmetatable({health=700,maxHealth=700,armor=450,maxArmor=450,biomassHealth=0,owner={GetIsVirtual=function() return bot end}},Onos) list[#list+1]=o return o end
function pass() now=now+.3 if tick then tick() end end""")
    lua.execute((root / "siegex/alien/OnosHealth.lua").read_text()); return lua
world().execute("""
local b,p=hatch(true),hatch(false) pass() assert(b.maxHealth==700 and b.maxArmor==450)          -- 1 is the game's own
kSiegeConfig.botOnosHealth=.6 pass() assert(b.maxHealth==420 and b.health==420 and b.maxArmor==270 and b.armor==270 and p.maxHealth==700 and p.maxArmor==450)
b:UpdateArmorAmount(0,0) p:UpdateArmorAmount(0,0) for i=1,20 do pass() end assert(b.maxArmor==270 and b.maxHealth==420 and p.maxArmor==450)
-- Biomass and Carapace by the same share, up and down again; hurt stays hurt.
b:UpdateHealthAmount(9) p:UpdateHealthAmount(9) assert(p.maxHealth==1100 and b.maxHealth==660,b.maxHealth) b:UpdateHealthAmount(1) assert(b.maxHealth==420)
b.cara,p.cara=true,true b:UpdateArmorAmount(3,9) p:UpdateArmorAmount(3,9) assert(math.abs(b.maxArmor-p.maxArmor*.6)<=6 and b.maxArmor<p.maxArmor) b.cara=false b:UpdateArmorAmount(0,9) assert(b.maxArmor==270)
b:UpdateHealthAmount(9) b.health=330 kSiegeConfig.botOnosHealth=1 pass() assert(b.maxHealth==1100 and math.abs(b.health-550)<1 and b.maxArmor==450) b:UpdateHealthAmount(9) assert(b.maxHealth==1100)
-- Hatched late with biomass; a person takes the bot's Onos over.
kSiegeConfig.botOnosHealth=.5 local l=hatch(true) l:UpdateHealthAmount(5) assert(l.maxHealth==900) pass() l:UpdateHealthAmount(5) assert(l.maxHealth==450 and l:GetBaseHealth()==350)
l.owner={GetIsVirtual=function() return false end} pass() assert(l.maxHealth==900 and l.maxArmor==450)
kSiegeConfig.botOnosHealth=0 local z=hatch(true) pass() assert(z.maxHealth==70)""")
if len(sys.argv) > 2:
    # TEH's own numbers, its siege x1.5, biomass code and Onos.
    lua = world(True); game = Path(sys.argv[2]); t = read("CNBalance/BalanceHealth.lua")
    lua.execute("local function set() " + t + "\nend setfenv(set,setmetatable({},{__index=function(_,k) return rawget(_G,k) end,__newindex=_G})) set() Onos.kHealth=kOnosHealth Onos.kArmor=kOnosArmor kAlienTeamType=2 wins=0 function GetTeamInfoEntity() return {recentWins=wins} end kMaxBiomassHealthMultiplyLevel=kMaxBiomassHealthMultiplyLevel or 8")
    m = re.search(r"^ *function BiomassHealthMixin:UpdateHealthAmount.*?^    end\b", read("CNBalance/Mixin/BiomassHealthMixin.lua"), re.M | re.S).group()
    e = re.search(r"^function Onos:GetExtraHealth.*?^end\b", read("CNBalance/Lifeforms/Onos.lua"), re.M | re.S).group()
    lua.execute(m + "\nOnos.UpdateHealthAmount=BiomassHealthMixin.UpdateHealthAmount\n" + e + "\n" + fn("Alien.lua", "Alien:UpdateArmorAmount") + "\nOnos.UpdateArmorAmount=Alien.UpdateArmorAmount")
    for n in ("GetBaseArmor", "GetBaseHealth", "GetHealthPerBioMass", "GetBaseCarapaceArmorBuff", "GetCarapaceBonusPerBiomass"): lua.execute(fn("Onos.lua", "Onos:" + n))
    lua.execute((root / "siegex/alien/OnosHealth.lua").read_text())
    lua.execute("""
local function teh(bot) local o=hatch(bot) o.biomassHealth=nil o.extraHealth=0 o.health,o.maxHealth,o.armor,o.maxArmor=1050,1050,750,750 return o end
local function near(a,b,d) assert(math.abs(a-b)<=(d or 2),a.." instead of "..b) end
local function team(o,biomass,cara) o.cara=cara for i=1,12 do o:UpdateHealthAmount(0,biomass) o:UpdateArmorAmount(cara and 3 or 0,biomass) pass() end end
local b,p=teh(true),teh(false) team(b,9) team(p,9) assert(b.maxHealth==1650 and b.maxArmor==750 and p.maxHealth==1650)     -- the numbers of the 12:19 log
team(b,12,true) team(p,12,true) assert(p.maxArmor==1185 and b.maxArmor==1185) b.cara,p.cara=nil,nil
kSiegeConfig.botOnosHealth=.67 pass() team(b,9) team(p,9) near(b.maxHealth,1100,8) near(b.maxArmor,500,5) assert(p.maxHealth==1650 and p.maxArmor==750)
near(b.health/b.maxHealth,1,.01) near(b.armor/b.maxArmor,1,.01)
team(b,12,true) near(b.maxArmor,1185*.67,8) team(b,1) near(b.maxHealth,1050*.67) near(b.maxArmor,750*.67)
wins=-3 team(b,9) near(b.maxHealth,(1650+120)*.67) wins=0
-- Hatched while biomass is up, changed during the round, back to TEH's own.
local l=teh(true) team(l,9) near(l.maxHealth,1650*.67) l.health=l.maxHealth/2 kSiegeConfig.botOnosHealth=.5 team(l,9) near(l.maxHealth,825) near(l.health,412) near(l.maxArmor,375)
kSiegeConfig.botOnosHealth=1 team(l,9) team(b,9) near(l.maxHealth,1650) near(b.maxHealth,1650) assert(l.maxArmor==750)
kSiegeConfig.botOnosHealth=.67 pass() l.owner={GetIsVirtual=function() return false end} team(l,9) near(l.maxHealth,1650)""")
print("Bot Onos health: share, biomass, Carapace, reload, person, take-over" + (", TEH siege values" if len(sys.argv) > 2 else "") + " passed")
