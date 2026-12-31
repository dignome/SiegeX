"""The dragon Lerk ships in output but nothing in SiegeX loads it. Run with Python and lupa.luajit21."""
from pathlib import Path
import re
from lupa.luajit21 import LuaRuntime

out = Path(__file__).resolve().parent.parent / "output"
folder = out / "lua/siegex/dragon"
lua = LuaRuntime()

# Every file parses.
for f in sorted(folder.glob("*.lua")):
    ok = lua.eval("function(s,n) local f,e=loadstring(s,n) return f and '' or e end")(f.read_text(), f.name)
    assert ok == "", ok

# Nothing outside the folder names it.
for f in out.joinpath("lua").rglob("*"):
    if f.is_file() and folder not in f.parents:
        t = f.read_text(errors="replace")
        assert "siegex/dragon" not in t and "SiegeXDragon" not in t, f

# The hooks MANUAL.txt describes name files that exist, and every file is reached by them.
manual = (out / "MANUAL.txt").read_text()
section = manual[manual.index("11. FOR MOD AUTHORS: THE DRAGON LERK"):]
hooks = re.findall(r"^    (lua/\S+\.lua) +(\w+\.lua) ", section, re.M)
assert len(hooks) == 9 and all((folder / f).is_file() for _, f in hooks), hooks
reached = {f for _, f in hooks}
for _ in range(3):
    for f in list(reached):
        reached |= set(re.findall(r"siegex/dragon/(\w+\.lua)", (folder / f).read_text()))
assert reached == {f.name for f in folder.glob("*.lua")}, reached

# Everything of the mod's own that the files load is there.
for f in folder.glob("*.lua"):
    for p in re.findall(r'"((?:lua/siegex|lua/sg_|models/siege/|ui/siegex)[^"]*\.\w+)"', f.read_text()):
        assert (out / p).is_file(), (f.name, p)
print("dragon lerk: ok")
