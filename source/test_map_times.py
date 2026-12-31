"""Door times as played: TEH's SiegeDoorTimes.lua, then sg_NS2Gamerules.lua. Argument: the TEH pack's folder."""
import json, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1] / "output/lua"
teh = (Path(sys.argv[1]) / "lua/CNBalance/SiegeDoorTimes.lua").read_text(encoding="utf-8")
def decode(lua):
    def convert(v):
        if isinstance(v, dict): return lua.table_from({k: convert(x) for k, x in v.items()})
        if isinstance(v, list): return lua.table_from([convert(x) for x in v])
        return v
    def run(text):
        try: return convert(json.loads(text)), 0, None
        except ValueError as problem: return None, 0, str(problem)
    return run
def play(name, front, siege, sudden, with_teh=True, config=None, second=None):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.globals().default = (root.parent / "SiegeX.default.json").read_text()
    lua.globals().name, lua.globals().config, lua.globals().second = name, config, second
    lua.execute("json={}"); lua.globals().json.decode = decode(lua)
    lua.execute("""Server={} said={} Client=nil
    Shared={GetMapName=function() return name end,Message=function(m) said[#said+1]=m end,GetTime=function() return now end,GetCheatsEnabled=function() end}
    function Print() end function PrecacheAsset(p) return p end function GetFileExists(p) if p=="config://siegex/SiegeX.json" then return config~=nil end return true end
    io={open=function(p,mode) if p=="SiegeX.default.json" then return {read=function() return default end} end assert(p=="config://siegex/SiegeX.json") if mode=="w+" then assert(config==nil) end
     return {read=function() return config end,write=function(_,t) config=t end} end,close=function() end}
    Script={Load=function(f) if f=="lua/siegex/ServerTimes.lua" then times() end if f=="lua/siegex/ServerConfig.lua" then serverConfig() end if f=="lua/siegex/Lifetime.lua" then SiegeXLifetime={try=function() return true end} end end}
    Event={Hook=function() end} function InitMixin() end
    now=0 info={SetSiegeTimesFromGamerules=function() end} function GetGameInfoEntity() return info end
    NS2Gamerules={OnInitialized=function() end,OnMapPostLoad=function() end,OnUpdate=function() end,ResetGame=function() end}
    kSiegeMessageTypes=setmetatable({},{__index=function(_,k) return k end})
    ientitylist=function() return function() end end""")
    lua.execute("serverConfig,times=loadstring((...)),loadstring((select(2,...)))", (root / "siegex/ServerConfig.lua").read_text(), (root / "siegex/ServerTimes.lua").read_text())
    lua.execute((root / "sg_Config.lua").read_text())
    if with_teh: lua.execute(teh)
    lua.execute((root / "sg_NS2Gamerules.lua").read_text())
    return lua.eval("""function(f,s,x)
     local r=setmetatable({FrontDoorTime=f,SiegeDoorTime=s,SuddenDeathTime=x,SiegeDoor2Time=second,GetGameStarted=function() return true end,GetGameStartTime=function() return 0 end},{__index=NS2Gamerules})
     r:OnInitialized() r:OnMapPostLoad()
     local a,b,c=r:GetSiegeDoorTimes() local at={}
     for _,t in ipairs({b,c-1,c}) do now=t at[#at+1]=r:GetSuddenDeathActivated() end
     r:ResetGame() local d,e,g=r:GetSiegeDoorTimes() assert(a==d and b==e and c==g)
     return {a,b,c,at[1],at[2],at[3],r:GetSecondSiegeDoorTime() or 0,table.concat(said,"\\n"),config} end""")(front, siege, sudden)
froyo = list(play("sg_froyo", 360, 1200, 1200).values()); print("sg_froyo", froyo[:3])
assert froyo[:6] == [240, 1080, 1200, False, False, True]
assert list(play("sg_froyo", 360, 1200, 1200, False).values())[:3] == [360, 1200, 1200]
for name, times, played in (("sg_bumrush", (360, 1260, 1560), [240, 1140, 1440]), ("sg_descent", (240, 720, 1200), [240, 720, 1200]),
                            ("sg_veil", (420, 1200, 1500), [240, 1020, 1320])):
    assert list(play(name, *times).values())[:3] == played, name
def server(maps, name="sg_froyo", raw=None, second=None, times=(360, 1200, 1200)):
    out = list(play(name, *times, config=raw if raw is not None else json.dumps({"maps": maps}), second=second).values())
    return out[:3], out[6], out[7]
own = [240, 1080, 1200]
# First start: the file is made, is valid JSON and changes no times.
made = list(play("sg_froyo", 360, 1200, 1200).values())
assert made[:3] == own and list(json.loads(made[8])["maps"]) == ["sg_geeksiege_v332", "sg_descent", "sg_supersiege9001", "sg_undermine"] and "created" in made[7]
example = json.loads(made[8])["example"]
assert server(example)[0] == [240, 1080, 1200] and server(None, raw=made[8])[0] == own
assert server({"sg_froyo": {"suddenDeath": 23}})[0] == [240, 1080, 1380]
assert server({"sg_froyo": {"front": 4.5, "siege": 15, "suddenDeath": 21}})[0] == [270, 900, 1260]
assert server({"sg_froyo": {"front": 6}})[0] == [360, 1080, 1200]            # later than TEH's 4:00
assert server({"sg_veil": {"suddenDeath": 23}})[0] == own and server({})[0] == own and server([])[0] == own
for bad, word in (({"suddenDeath": 10}, "before the siege"), ({"front": 19}, "after the siege"), ({"siege": "x"}, "number"), ({"siege": -3}, "number"),
                  ({"suddenDeath": 9999}, "number"), ({"siege": True}, "number"), (12, "needs"), ({"sudden": 23}, "unknown"), ({"siege2": 20}, "no second")):
    t, _, log = server({"sg_froyo": bad}); assert t == own and word in log, (bad, t, log)
assert server({"sg_froyo": {"front": 5, "siege": 2}})[0] == own            # never half an entry
for raw in ('{ "maps": { "sg_froyo": { "suddenDeath": 23 }', "", "[]", "null", '{"maps":3}'): assert server(None, raw=raw)[0] == own, raw
two = dict(name="sg_siege2k4", second=1260, times=(240, 720, 1200))
assert server({}, **two)[:2] == ([240, 720, 1200], 1260)
assert server({"sg_siege2k4": {"siege2": 15}}, **two)[:2] == ([240, 720, 1200], 900)
assert server({"sg_siege2k4": {"siege": 22, "suddenDeath": 25}}, **two)[:2] == ([240, 1320, 1500], 1320)
assert server({"sg_siege2k4": {"siege2": 10}}, **two)[:2] == ([240, 720, 1200], 1260)
# Times for all maps: over the map's own and SiegeX's built-in ones, under the map's entry.
def both(all, maps=None, name="sg_froyo", **k): return server(None, name, raw=json.dumps({"times": all, "maps": maps or {}}), **k)
veil = dict(name="sg_veil", times=(420, 1200, 1500))                      # as played 4:00, 17:00, 22:00
assert both({"suddenDeath": 25})[0] == [240, 1080, 1500] and both({"suddenDeath": 25}, **veil)[0] == [240, 1020, 1500]
assert both({"front": 5, "siege": 15, "suddenDeath": 25}, {"sg_froyo": {"suddenDeath": 30}})[0] == [300, 900, 1800]
assert both({"front": 5, "siege": 15, "suddenDeath": 25}, {"sg_froyo": {"suddenDeath": 30}}, **veil)[0] == [300, 900, 1500]
assert both({"suddenDeath": 25}, {"sg_froyo": {"marineFront": [1, 2, 3]}})[0] == [240, 1080, 1500]
assert both({"siege2": 15})[0] == own and "siege2" not in both({"siege2": 15})[2]
assert both({"siege2": 15}, **two)[:2] == ([240, 720, 1200], 900) and both({"siege2": 15}, {"sg_siege2k4": {"siege2": 18}}, **two)[1] == 1080
for bad, word in (({"suddenDeath": 10}, '"times" is ignored on this map'), ({"siege": "x"}, "All of times"), (7, "times needs"), ({"arcSpot": 3}, "unknown"), ({}, "")):
    t, _, log = both(bad); assert t == own and word in log, (bad, t, log)
# Together wrong: the map's entry stays if it works alone, then "times", then neither.
t, _, log = both({"siege": 19.5}, {"sg_froyo": {"suddenDeath": 19}}); assert t == [240, 1080, 1140] and '"times" is ignored' in log
t, _, log = both({"suddenDeath": 25}, {"sg_froyo": {"siege": 26}}); assert t == [240, 1080, 1500] and "whole entry" in log
t, _, log = both({"suddenDeath": 9}, {"sg_froyo": {"siege": 26}}); assert t == own and "are ignored" in log
assert both({"suddenDeath": 19}, {"sg_froyo": {"siege": 12}})[0] == [240, 720, 1140]
assert both({"suddenDeath": 10}, {"sg_froyo": {"siege": 8}})[0] == [240, 480, 600]      # only together are they right
print("SiegeX.json: first start, single times, fractions, bad values, wrong order, broken file and second door passed")
print("Map sudden death, other maps unchanged and next round passed")
