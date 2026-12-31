"""doorLook of SiegeX.json: which model a door gets as the map loads, with the real FuncDoor:OnInitialized (sg_FuncDoor.lua)."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"
src = (root / "sg_FuncDoor.lua").read_text(encoding="utf-8")
cut = lambda a, b: src[src.index(a):src.index(b, src.index(a))]
STOCK, SKULL, WINDOW, OWN = "models/props/eclipse/eclipse_wallmodsE_02_door.model", "models/siege/siege_glass_door.model", "models/siege/siege_window_door.model", "models/my/gate.model"
lua = LuaRuntime(); g = lua.globals(); g.STOCK, g.SKULL, g.WINDOW, g.OWN = STOCK, SKULL, WINDOW, OWN
lua.execute("""Server={} map='sg_a' FuncDoor={kStockDoorModel=STOCK,kGlassDoorModel=SKULL,kWindowDoorModel=WINDOW} kDoorStyles={skull=SKULL,window=WINDOW} kFrontDoorType,kSiegeDoorType,kSuddenDeathDoorType=0,1,2
there={[STOCK]=true,[SKULL]=true,[WINDOW]=true,[OWN]=true} function GetModelExists(f) return there[f]==true end function ResolveModel(f) return there[f] and f end ToString=tostring ScriptActor={OnInitialized=function() end}
Shared={GetMapName=function() return map end,Message=function() end} PhysicsType,PhysicsGroup={},{} kSiegeConfig={doorModelFront='skull',doorModelSiege='skull',doorModelSuddenDeath='window'} deep=false
function FitToMapModel(self) if deep then return false,'plug' end self.fitted=true return true end function SetupWaypoints() end function Vector(v) return v end""")
body = cut("local function GetFallbackModel()", "-- This mod's doors at scale 1") + cut("local function IsDefaultMapModel", "local function GetMapScale") + cut("function FuncDoor:OnInitialized()", "-- Round reset")
lua.execute(body)
lua.execute("""function look(type,model) local d=setmetatable({type=type,model=model},{__index=function(_,k) return FuncDoor[k] or function() end end}) d:OnInitialized() return d.model,d.fitted==true end""")
def check(want):
    for (kind, model), out in want.items(): assert g.look(kind, model) == out, (kind, model, g.look(kind, model))
now = {(0, STOCK): (SKULL, True), (1, STOCK): (SKULL, True), (2, STOCK): (WINDOW, True), (3, STOCK): (STOCK, False), (0, OWN): (OWN, False), (0, SKULL): (SKULL, False), (2, SKULL): (WINDOW, False), (1, "gone"): (SKULL, False)}
kept = {(k, m): (m if m != "gone" else SKULL, False) for k, m in now}
check(now)                                                                                      # nothing set: as ever
lua.execute("kSiegeConfig.doorLook='siegex' kSiegeConfig.doorLookMaps={}"); check(now)
lua.execute("deep=true"); assert g.look(0, STOCK) == (STOCK, False); lua.execute("deep=false")   # a plug is kept
lua.execute("kSiegeConfig.doorLook='map'"); check(kept)
lua.execute("kSiegeConfig.doorLookMaps={sg_a='siegex'}"); check(now); lua.execute("map='sg_b'"); check(kept)
lua.execute("kSiegeConfig.doorLook='siegex' kSiegeConfig.doorLookMaps={sg_b='map'}"); check(kept); lua.execute("map='sg_c'"); check(now)
print("Door looks passed")
