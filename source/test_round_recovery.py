"""One failing door leaves the others alone, parts that switched off return next round, the arena scan runs at map load."""
import re
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"
read = lambda p: (root / p).read_text(encoding="utf-8").replace("\r\n", "\n")
def vm(extra=""):
    l = LuaRuntime(unpack_returned_tuples=True)
    l.execute("""now=0 said={} hooks={} Server={} Shared={GetTime=function() return now end,Message=function(m) said[#said+1]=m end}
    Event={Hook=function(n,f) hooks[n]=f end} Script={Load=function() end} function ientitylist(t) return ipairs(t) end
    kSiegeConfig={botArcSiege=true,botMarineGuardShare=.5} kTechId=setmetatable({},{__index=function(_,k) return k end})""" + extra)
    l.execute(read("siegex/Lifetime.lua")); return l
said = lambda l, w: sum(w in m for m in l.globals().said.values())
# Doors, with tech and message failing as well.
s = read("sg_NS2Gamerules.lua")
a = s[s.index("    local function PlayForPlayingTeams"):s.index("    -- An optional map signal")]
b = s[s.index("    local function step("):]; b = b[:b.index("\n    end\n") + 9]
l = vm("""NS2Gamerules={} kSuddenDeathDoorType=2 opened={} kSiegeMessageTypes={}
function door(n,bad) return {BeginOpenDoor=function(_,t) if bad then error("bad door") end opened[#opened+1]=n..":"..t end} end
doors={door(1),door(2,true),door(3),door(4)} Shared.GetEntitiesWithClassname=function(c) return c=="FuncDoor" and doors or {} end
function warn() end function SendSiegeMessage() error("no message") end kDoorTypeToSiegeMessage={[0]=1}""")
l.execute("local life=SiegeXLifetime\n" + a + b + """
local team={GetTechTree=function() error("no tree") end} rules=setmetatable({team1=team,team2=team},{__index=NS2Gamerules})
for now=239,243 do step(rules,now,240,"frontDoors",0,1,nil) step(rules,now,242,"suddenDeath",2,1,nil) end""")
assert list(l.globals().opened.values()) == ["1:0", "3:0", "4:0", "1:2", "3:2", "4:2"] and said(l, "bad door") == 2
f = read("sg_FuncDoor.lua"); assert "pcall(GetSlowSlide, self)" in f
# A door that failed: again each second, open when it works, forced after ten tries; the map's message still goes out.
l = vm("""NS2Gamerules={} kSuddenDeathDoorType=2 kSiegeMessageTypes={} ents={} function ToString() return "here" end Shared.GetEntity=function(id) return ents[id] end
function door(n,fails,late) local d={type=0,n=n,calls=0,emitMessage="go"} ents[n]=d function d:GetId() return n end function d:GetOrigin() return 0 end
 function d:BeginOpenDoor(t) if t~=self.type or self.isOpened then return end self.calls=self.calls+1 if late then self.isMoving=true end if self.calls<=fails then error("stuck") end self.isMoving=true end
 function d:SetIsOpened(o) self.isOpened,self.forced=o,true end function d:SetSignalRange() end function d:EmitSignal(_,m) self.sent=m end return d end
doors={door(1,0),door(2,3),door(3,99),door(4,1,true),door(5,99)} Shared.GetEntitiesWithClassname=function() return doors end function warn() end function SendSiegeMessage() end""")
l.execute("local life=SiegeXLifetime\n" + a + b + """
local tree={SetTechChanged=function() end} local team={GetTechTree=function() return tree end} rules=setmetatable({team1=team,team2=team},{__index=NS2Gamerules})
doors[5].type=1
function run() now=now+.25 step(rules,now,5,"frontDoors",0,1,nil) if #stuckDoors>0 then retryDoors(now) end end
for i=1,40 do run() end mid=doors[3].calls gone=ents[3] for i=1,80 do run() end left=#stuckDoors""")
d = lambda n, k: l.eval("doors[%d].%s" % (n, k))
assert [d(n, "calls") for n in range(1, 6)] == [1, 4, 11, 1, 0], [d(n, "calls") for n in range(1, 6)]
assert d(2, "isMoving") and not d(2, "forced") and d(3, "forced") and d(3, "sent") == "go" and not d(4, "forced") and not d(5, "isOpened") and l.globals().left == 0
assert said(l, "opens after all (try 3)") == 1 and said(l, "put in its open place") == 1 and said(l, "stuck") == 3
assert "stuckDoors = { }" in s[s.index("function NS2Gamerules:ResetGame"):]
# The round is counted when the game resets.
r = s[s.index("    local reset = NS2Gamerules.ResetGame"):]; r = r[:r.index("\n    end\n") + 9]
l = vm("NS2Gamerules={ResetGame=function() end} function sync() end stuckDoors={1}")
l.execute("local life=SiegeXLifetime\n" + r + "local g=setmetatable({},{__index=NS2Gamerules}) g:ResetGame() g:ResetGame()"); assert l.globals().SiegeXLifetime.round == 2
def tick(l, n, step=1): l.execute("for i=1,%d do now=now+%s hooks.UpdateServer() end" % (n, step))
def new_round(l): l.execute("SiegeXLifetime.round=SiegeXLifetime.round+1")
# The cloak's bot blindness.
l = vm("TeamBrain={} calls=0 function SiegeNinjaGetIsCloaked() calls=calls+1 error('cloak') end Shared.GetEntitiesWithClassname=function() return {1} end")
l.execute(read("siegex/CloakBotBlind.lua")); tick(l, 5); assert l.globals().calls == 1; new_round(l); tick(l, 5); assert l.globals().calls == 2 and said(l, "for this round") == 2
# The front guard.
l = vm("gServerBots={} function GetGamerules() return {GetSiegeDoorTimes=function() end,GetGameStarted=function() return true end} end")
l.execute(read("siegex/MarineGuard.lua") + "\ncalls=0 SiegeXMarineGuard.update=function() calls=calls+1 error('guard') end")
tick(l, 5, 2); assert l.globals().calls == 1; new_round(l); tick(l, 5, 2); assert l.globals().calls == 2
# ARCs: five faults, then TEH's own handling until the next round.
l = vm("calls=0 function SiegeXMarineCommander() calls=calls+1 error('arc') end"); l.execute(read("siegex/MarineArcs.lua"))
tick(l, 200); assert l.globals().calls == 5 and l.globals().SiegeXMarineArcs.failed is True
new_round(l); tick(l, 1); assert l.globals().calls == 6 and not l.globals().SiegeXMarineArcs.failed
# Walking and MAC paths: every question about the switch asks for the round.
for p in ("siegex/field/Walk.lua", "siegex/field/MacPaths.lua", "siegex/MarineGuard.lua", "siegex/CloakBotBlind.lua"):
    uses = [x for x in read(p).splitlines() if re.search(r"\bfailed\b", x.split("--")[0].split('"')[0]) and "local" not in x]
    assert len(uses) >= 2 and all("SiegeXLifetime.round" in x for x in uses), (p, uses)
# The arena scan: a level that cannot be read yet is tried again, once read it is not read twice.
l = vm("SiegeXPractice={} Vector=function() end reads=0 there=false Shared.GetMapName=function() return 'm' end io={open=function() reads=reads+1 return there and {read=function() return 'x' end,close=function() end} or nil end}")
l.execute(read("siegex/precombat/Placement.lua")); assert "LoadComplete" not in list(l.globals().hooks)
l.execute("SiegeXPractice.scan()"); n = l.globals().reads; assert n > 0 and said(l, "Practice disabled") == 0
l.execute("SiegeXPractice.findRoom()"); assert l.globals().reads > n and said(l, "Practice disabled") == 1
n = l.globals().reads; l.execute("SiegeXPractice.findRoom()"); assert l.globals().reads == n
print("Failing doors, return in the next round and the arena scan at map load passed")
