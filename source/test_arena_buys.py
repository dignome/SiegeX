"""Practice arena: a marine's free purchases are limited in number, a whole loadout still goes through at once."""
import re
from pathlib import Path
from lupa.luajit21 import LuaRuntime
text = (Path(__file__).resolve().parents[1] / "output/lua/siegex/precombat/Server.lua").read_text(encoding="utf-8")
body = re.search(r"^local function mayBuy\(.*?(?=^function P\.buyAlien)", text, re.M | re.S).group()
lua = LuaRuntime()
lua.execute("""now=100 made=0 P={safe=function() return true end} s={team=1}
Shared={GetTime=function() return now end} kTechId={}
p={GetIsAlive=function() return true end,isa=function() return false end}
function session() return s end function current() return p end function refill() end
function nearby(_,kind) return kind=="Armory" and {GetItemList=function() local l={} for i=1,50 do l[i]=i end return l end} end
function weapon() made=made+1 return true end
""" + body + """
for i=1,8 do assert(P.buyMarine(p,{i})) end            -- a loadout in one tick
assert(not P.buyMarine(p,{3}) and made==8)              -- the same item twice
for t=1,300 do now=now+1/30 for i=1,50 do P.buyMarine(p,{i}) end end
assert(made<=8+2+40+1 and made>=40,made)                -- ten seconds of flooding
now=now+5 for i=1,8 do assert(P.buyMarine(p,{i})) end""")

# The Jetpack: at a Prototype Lab (TEH) or at an Armory that has it on its list (the standard game's Advanced Armory).
lua.execute("""
kTechId={Jetpack="jet"} JetpackMarine={kMapName="jp"} given=nil
p.GetOrigin=function() return 0 end p.GetActiveWeapon=function() end Vector=function() return 0 end prototype=function() end
life={replace=function(_,name) given=name return {GetId=function() return 1 end,SetMaxArmor=function() end,GetArmorAmount=function() return 1 end} end}
near={} function nearby(_,kind) return near[kind] end
local function try(lab,list) now=now+1 given=nil near={PrototypeLab=lab,Armory=list and {GetItemList=function() return list end}} return P.buyMarine(p,{"jet"}) end
assert(try(nil,{"rifle","jet"}) and given=="jp")
assert(not try(nil,{"rifle"}) and not given)
assert(not try(nil,nil) and not given)
assert(try({},nil) and given=="jp")
""")
print("Practice arena purchases: loadout, limit and Jetpack passed")

# With TEH one lab stands in the arena, not three, and it is not a plain one; without TEH as before.
shops = re.search(r"^local function setupShops\(.*?^end", text, re.M | re.S).group().replace("local function", "function", 1)
lua.execute("""AdvancedArmory='armory' PrototypeLab='lab' kTechId={AdvancedArmory=1,PrototypeLab=2,JetpackPrototypeLab=3} """ + shops + """
function shop(class,tech,z) made[#made+1]=class..tech..' '..z end
for _,teh in ipairs({true,false}) do made={} P.splitLabs=teh setupShops() assert(#made==2 and made[1]=='armory1 -5' and made[2]==(teh and 'lab3 5' or 'lab2 5'),made[2]) end""")
client = (Path(__file__).resolve().parents[1] / "output/lua/siegex/precombat/Client.lua").read_text(encoding="utf-8")
name = re.search(r"^local labName=.*?^end\n", client, re.M | re.S).group()
lua.execute("""P={splitLabs=true,room=1,inside=function(e) return e.arena end} kTechId={PrototypeLab=2} function GetDisplayNameForTechId(id) return 'name '..id end
PrototypeLab={GetUnitNameOverride=function() return 'Jetpack Prototype Lab' end} """ + name + """
assert(PrototypeLab.GetUnitNameOverride({arena=true})=='name 2' and PrototypeLab.GetUnitNameOverride({})=='Jetpack Prototype Lab') P.room=nil assert(PrototypeLab.GetUnitNameOverride({arena=true})=='Jetpack Prototype Lab')""")
print("One lab in the arena passed")
