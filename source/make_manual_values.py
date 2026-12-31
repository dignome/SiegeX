"""Section 8 of output/MANUAL.txt: the per-map values built into lua/sg_Config.lua. Run it after changing one of them."""
import json
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1]
MARK = "\n\n8. VALUES BUILT INTO SIEGEX\n"
NEXT = "\n\n9. FOR MAP MAKERS\n"      # written by hand, kept as it is
def values():
    lua = LuaRuntime(); lua.execute((root / "output/lua/sg_Config.lua").read_text(encoding="utf-8")); c = lua.globals().kSiegeConfig
    point = lambda p: [p[i] for i in range(1, 5) if p[i] is not None]
    out = {}
    for key, field, make in (("suddenDeath", "mapSuddenDeathTime", lambda v: v / 60 if v % 60 else v // 60), ("marineFront", "botMarineFrontSpot", point),
                             ("phaseGates", "botMarineExtraGates", lambda v: [point(v[i]) for i in range(1, len(v) + 1)]), ("alienFront", "botAlienFrontSpot", point), ("arcRangeInsideSiege", "arcRangeInsideMaps", lambda v: v), ("arcRangeOutsideSiege", "arcRangeMaps", lambda v: v), ("arcRangeRooms", "arcRangeRooms", lambda v: dict(v.items())), ("siegeRooms", "siegeRoomMaps", lambda v: list(v.values())), ("siegeRooms2", "siegeRoom2Maps", lambda v: list(v.values())), ("arcSpot", "botArcSiegeSpot", point), ("shieldGenerators", "startShieldSpots", lambda v: [point(v[i]) for i in range(1, len(v) + 1)]),
                             ("arcRoute", "botArcSiegeVia", lambda v: [point(v[i]) for i in range(1, len(v) + 1)])):
        for name, v in c[field].items(): out.setdefault(name, {})[key] = make(v)
    return dict(sorted(out.items()))
def section():
    maps = []
    for name, entry in values().items():
        rows = ['"%s": %s' % (k, json.dumps(v)) for k, v in entry.items()]
        maps.append('        "%s": { %s }' % (name, rows[0]) if len(rows) == 1 else '        "%s": {\n%s\n        }' % (name, ",\n".join("          " + r for r in rows)))
    return MARK + """
For looking up, and as a starting point for a change. SiegeX uses these by itself, so copy only
the map and the line you want to change into "maps" in SiegeX.json. Whatever you copy stays as
it is in your file, and later corrections in SiegeX no longer reach it.

Maps that are not listed have no values of their own. SiegeX then goes by the map's door times
and the bots look for their positions themselves.

* sg_slopsiege007 brings its own plans for the bot commanders. SiegeX's stay out of the way
  there, so positions have no effect on that map.
* sg_supersiege9001 also has a separate place for the sentries built in. With a marineFront of
  your own the sentries go near your position.

    {
      "maps": {
""" + ",\n".join(maps) + "\n      }\n    }\n"
if __name__ == "__main__":
    p = root / "output/MANUAL.txt"; t = p.read_bytes().decode().replace("\r\n", "\n")
    credits = "\nCredits are in CREDITS.txt.\n"
    t = t.replace(credits, "")
    after = t[t.index(NEXT):].rstrip("\n") + "\n" if NEXT in t else ""
    t = t.split(MARK)[0].rstrip("\n") + "\n" + section() + after + "\n" + credits
    p.write_bytes(t.replace("\n", "\r\n").encode())
