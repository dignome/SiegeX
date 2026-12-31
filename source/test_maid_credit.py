"""sg_FuncMaid.lua: a Prowler's kill when a maid_kill volume kills the marine it reeled. Argument: TEH's lua folder."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
maid = (Path(__file__).resolve().parents[1] / "output/lua/sg_FuncMaid.lua").read_text(encoding="utf-8-sig")
own = re.search(r"^kProwlerReelKillWindow.*?^end$", (Path(sys.argv[1]) / "CNBalance/Globals.lua").read_text(encoding="utf-8-sig", errors="replace").replace("\r\n", "\n"), re.M | re.S).group()
def world(teh, server=True):
    lua = LuaRuntime(); lua.globals().maid = maid
    lua.execute("""Script={Load=function() end} Trigger={} function class(n) _G[n]={} return function() end end now=100 ents={}
Shared={GetTime=function() return now end,GetEntity=function(i) return ents[i] end,LinkClassToMap=function() end}
function thing(...) local k={...} return {isa=function(_,n) for _,v in ipairs(k) do if v==n then return true end end return false end} end""")
    lua.execute("Server=" + ("{}" if server else "nil"))
    if teh: lua.execute(own)
    lua.execute("load1=assert(loadstring(maid)) load1() load1()"); return lua
world(True).execute("""ents[7]=thing('Prowler','Alien') local m=thing('Marine','Player') local box,pit,skulk,wall=thing('FuncMaid','Trigger'),thing('DeathTrigger'),thing('Skulk'),thing('Trigger')
local ask=GetProwlerReelKillCredit assert(ask(m,box)==nil) m._prowlerReelTime,m._prowlerReelPullerId=97,7
assert(ask(m,box)==ents[7] and ask(m,pit)==ents[7]) assert(not ask(m,skulk) and not ask(m,wall) and not ask(m,nil) and not ask(nil,box))
now=102.5 assert(not ask(m,box)) now=100 ents[7]=nil assert(not ask(m,box)) ents[7]=thing('Skulk') assert(not ask(m,box))
local e=thing('Exo') e._prowlerReelTime,e._prowlerReelPullerId=99,7 ents[7]=thing('Prowler') assert(not ask(e,box))""")
world(False).execute("assert(GetProwlerReelKillCredit==nil)"); world(True, False)
print("A Prowler's kill by a maid_kill volume passed")
