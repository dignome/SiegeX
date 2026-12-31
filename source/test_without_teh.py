"""SiegeX on the standard game, without TEH: file hooks, names only TEH has. Starting resources with and without TEH.
Arguments: the game's ns2/lua folder, its core/lua folder."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
s = Path(__file__).resolve().parents[1] / "output/lua"
stock, core = Path(sys.argv[1]), Path(sys.argv[2])
text = lambda p: p.read_bytes().decode("latin1").replace("\xef\xbb\xbf", "")

# The game's own ModLoader with only SiegeX: every hooked file is one the game has.
find = lambda n: next((r.parent / n for r in (s, stock, core) if (r.parent / n).is_file()), None)
vm = LuaRuntime(encoding="latin1", unpack_returned_tuples=True)
hooked = []
def load(n, *_):
    p = find(n)
    if p and ("/entry/" in n or n.endswith(("sg_Filehook.lua", "Packs.lua", "MapHooks.lua", "ShineHooks.lua"))): vm.execute(text(p))
def match(_, __, out):
    for p in sorted((s / "entry").glob("*.entry")): out[len(out) + 1] = "lua/entry/" + p.name
vm.execute("""Script={} Shared={Message=function() end,GetMapName=function() return "" end} Event={Hook=function() end}
Print=function() end Server={} decoda_name="Server"
function StringSplit(s,d) local r={} for x in (s..d):gmatch("(.-)"..d) do r[#r+1]=x end return r end
function StringTrim(s) return (s:gsub("^%s+",""):gsub("%s+$","")) end""")
g = vm.globals()
g.Script.Load, g.Shared.GetMatchingFileNames, g.GetFileExists = load, match, lambda n: find(n) is not None
source = text(core / "ModLoader.lua").replace('Script.Load("lua/Utility.lua")', "")
vm.execute(source)
for f in ("sg_Filehook.lua", "siegex/Packs.lua", "siegex/MapHooks.lua"):
    body = text(s / f)
    hooked += re.findall(r'Post\("(lua/[^"]+)", "(lua/[^"]+)"\)', body)
    hooked += [("lua/" + a + ".lua", "lua/siegex/" + b + ".lua") for a, b in re.findall(r'^\s*post\("([^"]+)", "([^"]+)"\)', body, re.M)]
assert len(hooked) > 50
only_teh = {"lua/Combat/DevouredViewModel.lua"}      # never loaded without TEH, so its hook never runs
for target, file in hooked:
    assert find(file), file
    assert find(target) or target in only_teh, target
assert g.ModLoader.GetFileHooks("lua/NS2Gamerules.lua", "post") is not None

# kTechId is strict: asking for a name it does not have is a script error.
def names(p): return set(re.findall(r"['\"](\w+)['\"]", text(p)))
known = names(stock / "TechTreeConstants.lua") | set(re.findall(r'SiegeAppendTechId\("(\w+)"\)', text(s / "siegex/CloakId.lua")))
labs = {"JetpackPrototypeLab", "CannonPrototypeLab", "ExosuitPrototypeLab"}     # behind P.splitLabs
for p in s.rglob("*.lua"):
    code = re.sub(r"--[^\n]*", "", re.sub(r"--\[\[.*?\]\]", "", text(p), flags=re.S))
    for tech in re.findall(r"\bkTechId\.(\w+)", code):
        assert tech in known or (tech in labs and p.name == "Server.lua"), (p.name, tech)

# Starting resources: a map's entry, the map's own with useMap, the file's, then TEH's own or 600 and 100. The bank above 200.
def start(teh, team=None, player=None, single=None, income=None, **own):
    lua = LuaRuntime()
    lua.execute("""Server={} said={} now=0 begun=nil hooks={}
    Shared={GetMapName=function() return "sg_x" end,Message=function(m) said[#said+1]=m end,GetTime=function() return now end}
    function Print() end function PrecacheAsset(p) return p end function InitMixin() end
    Script={Load=function(f) if f=="lua/siegex/Lifetime.lua" then SiegeXLifetime={try=function(_,fn,...) fn(...) return true end} end
      if f=="lua/siegex/StartingResources.lua" then loadstring(resources)() end end}
    Event={Hook=function(n,f) if n=="UpdateServer" then hooks[#hooks+1]=f end end} function GetGameInfoEntity() end
    kMaxTeamResources,kMaxPersonalResources=200,100 kPlayerResPerInterval=.1 people={}
    function GetEntitiesForTeam(_,n) return people[n] or {} end kPlayingTeamInitialTeamRes,kMarineInitialIndivRes,kAlienInitialIndivRes=60,20,15
    local function class(number) local c={} c.__index=c
      function c:AddTeamResources(n,income) self.res=math.min(200,self.res+n) if income then self.income=self.income+n end end
      function c:SetTeamResources(n) self.res=math.min(200,n) end function c:GetTeamResources() return self.res end function c:GetTeamNumber() return number end return c end
    MarineTeam,AlienTeam=class(1),class(2)
    one,two=setmetatable({res=0,income=0},MarineTeam),setmetatable({res=0,income=0},AlienTeam)
    NS2Gamerules={OnInitialized=function() end,OnMapPostLoad=function() end,OnUpdate=function() end,
      ResetGame=function() for _,t in ipairs({one,two}) do t.res,t.income=0,0 t:AddTeamResources(kSiegeTEHInitialTeamRes or kPlayingTeamInitialTeamRes) end end}
    kSiegeMessageTypes=setmetatable({},{__index=function(_,k) return k end})""")
    g = lua.globals()
    g.resources = (s / "siegex/StartingResources.lua").read_text()
    g.GetFileExists = lambda p: teh and p.startswith("lua/CNBalance/")
    # TEH's own numbers, and its refill before the front doors open (SiegePreDoorResources.lua).
    if teh: lua.execute("""kPlayingTeamInitialTeamRes,kMarineInitialIndivRes,kAlienInitialIndivRes=200,15,12 kSiegeTEHInitialTeamRes,kSiegeTEHPreDoorTRes,kSiegeTEHPreDoorPRes=200,200,100 shut=true kPlayerResEachTower=.125
      hooks[1]=function() if shut and not rules:GetFrontDoorsOpen() then for _,t in ipairs({one,two}) do if t.res<kSiegeTEHPreDoorTRes then t.res=kSiegeTEHPreDoorTRes end end end end""")
    lua.execute((s / "sg_Config.lua").read_text())
    for name, value in own.items(): g.kSiegeConfig["starting" + name] = value
    if income: g.kSiegeConfig.playerIncome, g.kSiegeConfig.incomeMaps = income[0], lua.table_from({"sg_x": lua.table_from(income[1])})
    if single: g.kSiegeConfig.startingMaps = lua.table_from({"sg_x": lua.table_from(single)})
    lua.execute((s / "sg_NS2Gamerules.lua").read_text())
    g.team, g.player = team, player
    lua.execute("""rules=setmetatable({FrontDoorTime=360,SiegeDoorTime=900,SuddenDeathTime=1200,StartingTeamRes=team,StartingPlayerRes=player,
      GetTeam1=function() return one end,GetTeam2=function() return two end,GetGameStarted=function() return begun~=nil end,GetGameStartTime=function() return begun end},{__index=NS2Gamerules})
    function GetGamerules() return rules end rules:OnInitialized()
    function pass(n) for i=1,n*5 do now=now+.2001 for _,f in ipairs(hooks) do f() end end end""")
    log = "\n".join(g.said.values())
    assert ("without TEH" in log) != teh and "Error" not in log
    return lua, tuple(lua.eval("{kPlayingTeamInitialTeamRes,kMarineInitialIndivRes,kAlienInitialIndivRes}").values())
def amounts(*a, **k):
    lua, out = start(*a, **k); return (out[0] + lua.eval("(function() rules:ResetGame() begun=now pass(1) return SiegeXStartingResources.bank[1] or 0 end)()"),) + out[1:]
free = lambda lua: (lua.globals().kSiegeTEHPreDoorTRes, lua.globals().kSiegeTEHPreDoorPRes)
assert amounts(False) == (600, 100, 100) and amounts(False, 60, 15) == (600, 100, 100)
assert amounts(False, 60, 15, TeamOverride=400, PlayerOverride=0) == (400, 0, 0) and amounts(False, TeamOverride=0) == (0, 100, 100)
assert amounts(False, 150, 30, UseMap=True) == (150, 30, 30) and amounts(False, UseMap=True) == (600, 100, 100)
assert amounts(False, 150, 0, UseMap=True, TeamOverride=400, PlayerOverride=40) == (150, 40, 40) and amounts(False, "x", -5, UseMap=True) == (600, 100, 100)
# One map: over everything else, each value by itself, and useMap both ways.
assert amounts(False, 150, 30, {"team": 250}, UseMap=True, TeamOverride=400) == (250, 30, 30)
assert amounts(False, 150, 30, {"useMap": True}) == (150, 30, 30) and amounts(False, 150, 30, {"useMap": False}, UseMap=True) == (600, 100, 100)
# With TEH its own, unless something is given; then its free refill ends for that.
assert amounts(True) == (200, 15, 12) and amounts(True, 150, 30) == (200, 15, 12) and free(start(True)[0]) == (200, 100)
assert amounts(True, TeamOverride=300) == (300, 15, 12) and free(start(True, TeamOverride=300)[0]) == (0, 100)
assert amounts(True, 150, 30, UseMap=True) == (150, 30, 30) and free(start(True, 150, 30, UseMap=True)[0]) == (0, 0)
assert amounts(True, single={"player": 50}) == (200, 50, 50) and free(start(True, single={"player": 50})[0]) == (200, 0)

# Free until the front doors open: SiegeX's own without TEH, TEH's with it, and off for both.
def spend(teh, **k):
    lua, _ = start(teh, **k)
    lua.execute("""local function person(res) return {res=res,GetResources=function(s) return s.res end,SetResources=function(s,n) s.res=n end} end
      marine=person(20) people={{marine},{}} opened=false rules.GetFrontDoorsOpen=function() return opened end
      rules:ResetGame() begun=now pass(1) for i=1,5 do one:AddTeamResources(-150) marine.res=0 one:AddTeamResources(10,true) pass(1) end""")
    before = (lua.eval("one.res"), lua.eval("marine.res"), lua.eval("SiegeXStartingResources.bank[1] or 0"))
    lua.execute("opened=true pass(1) marine.res=0 one:AddTeamResources(-150) pass(2)")
    return before, (lua.eval("one.res"), lua.eval("marine.res"), lua.eval("SiegeXStartingResources.bank[1] or 0"))
assert spend(False, Free=True) == ((200, 100, 400), (200, 0, 250))         # 600: the bank waits for the doors
assert spend(False)[0][1] == 0 and spend(False, Free=False)[0] == spend(False)[0]
assert spend(False, single={"freeUntilFront": True})[0] == (200, 100, 400) and spend(False, single={"freeUntilFront": False}, Free=True)[0][1] == 0
assert spend(True) == ((200, 0, 0), (50, 0, 0))                            # TEH's own, players are TEH's business
assert spend(True, TeamOverride=600, Free=True) == ((200, 0, 400), (200, 0, 250))
assert free(start(True, TeamOverride=300, PlayerOverride=20, Free=True)[0]) == (200, 100) and free(start(True, Free=False)[0]) == (0, 0)
# Player income: off by default, for the game and for TEH, and for one map.
earn = lambda *a, **k: (lambda g: (g.kPlayerResPerInterval, g.kPlayerResEachTower))(start(*a, **k)[0].globals())
assert earn(False) == (.1, None) and earn(True) == (.1, .125)
assert earn(False, income=(True, {})) == (.125, None) and earn(True, income=(True, {})) == (.125, .125)
assert earn(False, income=(False, {"enabled": True, "perTower": .3})) == (.3, None) and earn(True, income=(True, {"enabled": False})) == (.1, .125)
assert earn(False, income=(False, {"perTower": .3})) == (.1, None)

# View distance: SiegeX.json for the map, for all maps, the map's own, the game's.
def view(own=None, all=False, single=None):
    lua, _ = start(False); g = lua.globals()
    g.kMaxRelevancyDistance, g.kSiegeConfig.relevancyDistance = 40, all
    if single: g.kSiegeConfig.relevancyMaps = lua.table_from({"sg_x": single})
    g.rules.RelevancyDistance = own; lua.execute("said={} rules:OnInitialized()")
    return g.kMaxRelevancyDistance, [m.split("set by ")[1] for m in g.said.values() if "Relevancy" in m]
assert view() == (40, []) and view(45) == (45, ["the map"]) and view(0) == (40, [])
over = lambda asked: ["the map (it asks for %d, 40 to 100 are allowed)" % asked]          # never outside 40 to 100
assert view(400) == (100, over(400)) and view(10) == (40, over(10)) and view(100) == (100, ["the map"]) and view(float("inf"))[0] == 100
assert view(45, 60) == (60, ["SiegeX.json"]) and view(None, 60) == (60, ["SiegeX.json"]) and view(45, 60, 50) == (50, ["SiegeX.json"])

for teh in (False, True):
    lua, _ = start(teh, TeamOverride=600)
    lua.execute("""local bank=SiegeXStartingResources.bank pass(3) rules:ResetGame() assert(one.res==200 and two.res==200) pass(3) begun=now pass(2)
assert(one.res==200 and bank[1]==400)
local got=0 for i=1,40 do local n=math.min(50,one.res) one:AddTeamResources(-n) got=got+n pass(1) if i<=8 then assert(one.res==200,i) end end
assert(one.res==0 and got==600 and one.income==0 and bank[1]==0)          -- 600 in all, no more
assert(two.res==200 and bank[2]==400)
two:AddTeamResources(10,true) assert(bank[2]==410 and two.income==10)     -- income is kept while there is a bank
one:AddTeamResources(5,true) pass(1) assert(one.res==5 and bank[1]==0)
-- The next round starts afresh, also when it follows at once, and takes changed settings.
begun=nil rules:ResetGame() begun=now pass(1) assert(one.res==200 and bank[1]==400 and bank[2]==400)
kSiegeConfig.startingTeamOverride=70 begun=nil rules:ResetGame() begun=now pass(1) assert(one.res==70 and bank[1]==0)""")
# Nothing given with TEH: neither the teams nor the numbers are touched. Given and taken back: TEH's own again.
lua, _ = start(True)
lua.execute("""local add=MarineTeam.AddTeamResources rules:ResetGame() begun=now one.res=20 pass(5)
assert(MarineTeam.AddTeamResources==add and one.res==200 and next(SiegeXStartingResources.bank)==nil and #said==0)
kSiegeConfig.startingTeamOverride=90 rules:ResetGame() begun=now pass(2) assert(one.res==90 and kSiegeTEHPreDoorTRes==0)
kSiegeConfig.startingTeamOverride=false rules:ResetGame() begun=now pass(2) assert(one.res==200 and kSiegeTEHPreDoorTRes==200 and kSiegeTEHInitialTeamRes==200)""")
print("Without TEH: %d hooks, tech names and starting resources passed" % len(hooked))
