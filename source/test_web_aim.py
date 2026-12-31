"""siegex/gorge/WebAim.lua with the game's Class.lua: a building's ability asked for its map name without itself. Argument: core/lua."""
import sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"
lua = LuaRuntime()
lua.execute("""Script={GetDerivedClasses=function(n) return kids[n] or {} end} kids={AdvancedStructureAbility={'WhipAbility','TunnelEntranceAbility'}}
AdvancedStructureAbility={GetId=function() return 'none' end} function AdvancedStructureAbility:GetDropMapName() return self:GetId() end
WhipAbility={GetId=function() return 'whip' end,GetDropMapName=AdvancedStructureAbility.GetDropMapName} TunnelEntranceAbility={GetDropMapName=function() return 'tunnel' end}""")
lua.execute((Path(sys.argv[1]) / "Class.lua").read_text(encoding="utf-8-sig"))
lua.execute("assert(not pcall(function() return WhipAbility.GetDropMapName() end))")
lua.execute((root / "siegex/gorge/WebAim.lua").read_text())
lua.execute("assert(WhipAbility.GetDropMapName()==nil and WhipAbility:GetDropMapName()=='whip' and TunnelEntranceAbility.GetDropMapName()=='tunnel')")
none = LuaRuntime(); none.execute((root / "siegex/gorge/WebAim.lua").read_text()); none.execute("Class_ReplaceMethod=error"); none.execute((root / "siegex/gorge/WebAim.lua").read_text())
print("Building pointed at a Web passed")
