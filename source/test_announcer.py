"""The announcements at the doors and at sudden death: voice1, voice2 or classic (sg_NetworkMessages.lua), and that every event is in its bank. No arguments."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
out = Path(__file__).resolve().parents[1] / "output"; code = (out / "lua/sg_NetworkMessages.lua").read_text(encoding="utf-8")
def vm(side, banks=True):
    w = LuaRuntime(); w.globals().banks = banks
    w.execute(side + """={SendNetworkMessage=function(p,n,m) sent=m end,HookNetworkMessage=function(n,f) hook=f end,GetLocalPlayer=function() end}
    function enum(t) local e={} for i,n in ipairs(t) do e[i]=n e[n]=i end return e end loaded={} function PrecacheAsset(p) loaded[#loaded+1]=p return p end function GetFileExists() return banks end
    said={} Shared={Message=function(t) said[#said+1]=t end,RegisterNetworkMessage=function(n,f) fields=f end} string.UTF8Upper=string.upper function HasMixin() end function StartSoundEffect(s) played=s end kSiegeConfig={announcer='voice1'}
    function GetGamerules() return {GetGameStarted=function() return true end} end team={ForEachPlayer=function(_,f) f(1) end}"""); w.execute(code); return w
s, c = vm("Server"), vm("Client"); T = c.globals().kSiegeMessageTypes
def heard(kind, step, c=c):
    s.globals().kSiegeConfig.announcer = kind; s.eval("SendSiegeMessage")(s.globals().team, s.globals().kSiegeMessageTypes[step], 30); m = s.globals().sent
    c.globals().played = None; c.globals().hook(c.table_from({"type": m.type, "seconds": m.seconds, "announcer": m.announcer})); return c.globals().played
V = "sound/sgx_doors.fev/doors/"
want = {"voice1": (V+"voice1_front", V+"voice1_siege", V+"voice1_sudden"), "voice2": (V+"voice2_front", V+"voice2_siege", V+"voice2_sudden"), "classic": (V+"classic_front", V+"classic_siege", V+"classic_sudden")}
for kind, (front, siege, sudden) in want.items():
    assert [heard(kind, x) for x in ("FrontDoorOpened", "SiegeDoorOpened", "SecondSiegeDoorOpened", "SuddenDeathActivated", "FrontDoorSoon")] == [front, siege, siege, sudden, None], kind
assert heard("nonsense", "FrontDoorOpened") == want["voice2"][0] and heard("voice1", "FrontDoorOpened", vm("Client", False)) is None
for path in set(c.globals().loaded.values()):
    bank, _, event = path.partition(".fev"); info = (out / (bank + ".soundinfo")).read_text().split("\n")
    assert event in info and int(info[info.index(event) + 1]) > 500 and event.split("/")[-1].encode() + b"\0" in (out / (bank + ".fev")).read_bytes(), path
# Another mod's own lines.
steps = ("FrontDoorOpened", "SiegeDoorOpened", "SecondSiegeDoorOpened", "SuddenDeathActivated", "FrontDoorSoon", "SiegeDoorSoon", "SecondSiegeDoorSoon", "SuddenDeathSoon")
def custom(lines, missing=None, tell=True):
    global s; s = vm("Server"); m = vm("Client")
    if lines:
        for w in (s, m) if tell else (m,):
            if missing: w.execute("function GetFileExists(p) return p~='%s' end" % missing)
            w.execute("SiegeXSetAnnouncer(%s)" % lines)
    got = [heard("custom", x, m) for x in steps]; low, high = s.globals().fields.announcer[len("integer ("):-1].split(" to ")
    assert int(low) <= s.globals().sent.announcer <= int(high)
    assert [heard("voice1", x, m) for x in steps[:4]] == [V+"voice1_front", V+"voice1_siege", V+"voice1_siege", V+"voice1_sudden"]
    return got, list(s.globals().said.values()), list(m.globals().said.values())
F, S, D = want["voice2"]; M = "sound/m.fev/"
got, log, _ = custom(None); assert got == [F, S, S, D] + [None]*4 and len(log) == 1 and "no mod" in log[0], (got, log)
assert custom("{front='%sf',siege='%ss',sudden='%sd'}" % (M, M, M)) == ([M+"f", M+"s", M+"s", M+"d"] + [None]*4, [], [])
assert custom("{siege='%ss',siege2='%st',frontSoon='%sw',siegeSoon='%sx',sudden=false}" % (M, M, M, M)) == ([F, M+"s", M+"t", None, M+"w", M+"x", M+"x", None], [], [])
got, _, log = custom("{front='%sf',sudden='sound/n.fev/d'}" % M, "sound/m.fev"); assert got[:4] == [F, S, S, "sound/n.fev/d"] and len(log) == 1 and "missing" in log[0]
got, _, log = custom("{front='mymod',door='%sf',siege=3}" % M); assert got[:4] == [F, S, S, D] and len(log) == 3, log
got, _, log = custom("'x'"); assert got[:4] == [F, S, S, D] and len(log) == 1
print("Announcements passed")
