"""Practice arena kill feed with the message code of the standard game and of TEH. Arguments: the game's ns2/lua folder, the lua folder of TEH's siege pack."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"; game, teh = Path(sys.argv[1]), Path(sys.argv[2])
read = lambda p: p.read_text(encoding="utf-8-sig", errors="replace").replace("\r\n", "\n")
server = read(root / "siegex/precombat/Server.lua")
code = server[server.index("local function iconOf(doer)"):server.index("function P.damage(")]
fields = re.compile(r'RegisterNetworkMessage\("DeathMessage", \{(.*?)\}')
want = None
for name, files, net in (("standard", [game / "TeamDeathMessageMixin.lua"], game), ("TEH", [game / "TeamDeathMessageMixin.lua", teh / "CNBalance/Mixin/TeamDeathMessageMixin.lua"], teh)):
    keys = set(re.findall(r"(\w+)\s*=", fields.search(read(net / "NetworkMessages.lua")).group(1)))
    lua = LuaRuntime(); lua.execute("function CreateMixin(m) return m or {} end Server={} kTechId={None=1} function HasMixin() return true end")
    for f in files:     # the closures inside are Spark's own syntax and are not needed here
        lua.execute(re.sub(r"Closure \[==\[.*?\]==\] \{\w+\}", "nil", read(f), flags=re.S))
    lua.execute(read(root / "siegex/dragon/BreathMessage.lua"))
    lua.execute("""life={try=function(l,f) local ok,e=pcall(f) assert(ok,e) end} sent={} kDeathMessageIcon={None=1,Rifle=2,SiegeXLerkBreath=99}
function current(s) return s.p end Server.GetOwner=function(p) return p.c end Server.SendNetworkMessage=function(c,n,m,r) assert(n=='DeathMessage' and r) sent[#sent+1]=m end
function man(i,t) local p={c={},i=i} p.isa=function(_,k) return k=='Player' end p.GetClientIndex=function() return i end p.GetTeamNumber=function() return t end p.GetTeam=function() return TeamDeathMessageMixin end return p end
a,b=man(7,1),man(9,2) P={sessions={[a.c]={p=a},[b.c]={p=b}}}
""" + code + """
feed(b,a,iconOf({GetDeathIconIndex=function() return 2 end})) assert(#sent==2) local m=sent[1]
assert(m.killerIsPlayer and m.killerId==7 and m.killerTeamNumber==1 and m.iconIndex==2 and m.targetIsPlayer and m.targetId==9 and m.targetTeamNumber==2)
sent={} feed(b) m=sent[1] assert(not m.killerIsPlayer and m.killerId==-1 and m.iconIndex==1 and m.targetId==9)
sent={} a.siegeBreathHit=b feed(a,b,2) assert(sent[1].iconIndex==99)""")
    got = set(lua.eval("sent[1]").keys()); assert got == keys, (name, got ^ keys)
    print("Arena kill feed,", name, "passed")
