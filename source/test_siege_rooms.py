"""Where the marine bots gather for the siege (siegeGoal in MarineBots.lua): the second siege doors stand on the first siege room's wall (sg_siege2k4)."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"
s = (root / "siegex/MarineBots.lua").read_text(encoding="utf-8"); fn = s[s.index("local function siegeGoal"):]; fn = fn[:fn.index("\nend\n") + 5]
def goal(second, listed, shut=False):
    lua = LuaRuntime(); g = lua.globals(); g.second, g.listed, g.shut = second, listed, shut
    lua.execute("""V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
    local function room(n,x) return {GetName=function() return n end,GetOrigin=function() return Vector(x,-9,167) end} end one,two,north=room('Siege Room One',172),room('Siege Room Two',229),room('North Passage',196)
    function GetLocations() return {one,north,two} end function GetLocationForPoint(p) return p.x<183 and one or p.x<209 and north or two end
    config={botArcSiegeSpot={}} kSiegeDoorType,kSecondSiegeDoorType=1,3 Shared={GetMapName=function() return 'sg_siege2k4' end} Pathing={GetClosestPoint=function(p) return Vector(p.x,1,p.z) end}
    function approach(_,pos) if shut and pos.x>209 then return end return nil,pos end SiegeXAlienBots={IsSiegeRoomName=function(n) return n:find('Siege')~=nil end}
    local function door(k,x,z) return {type=k,GetOrigin=function() return Vector(x,1,z) end} end function GetEntities() return {door(1,176,181),door(3,181,173)} end
    if listed then SiegeXIsSecondSiegeRoomName=function(n) return n=='Siege Room Two' end end
    """ + fn + " rules={GetSecondSiegeDoorsOpen=function() return second end} result=siegeGoal(Vector(170,1,205),rules)")
    return g.result.x
assert goal(False, True) < 183 and goal(True, True) == 229
assert goal(True, False) < 183 and goal(True, True, shut=True) < 183       # as before without a list, or when there is no way in
print("Siege rally: first room, second room, no list, no way in passed")
