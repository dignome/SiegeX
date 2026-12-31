"""Whips and Hydras and the Ninja Cloak, with the game's own TargetCache.lua. Argument: the game's ns2/lua folder."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
ours = (Path(__file__).resolve().parents[1] / "output/lua/siegex/CloakTargets.lua").read_text(encoding="utf-8")
game = (Path(sys.argv[1]) / "TargetCache.lua").read_text(encoding="utf-8", errors="replace")
part = lambda name: re.search(r"^function TargetSelector:" + name + r"\(.*?^end\b", game, re.M | re.S).group()
lua = LuaRuntime()
lua.execute("""Server={} TargetSelector={} function PROFILE() end Shared={SortEntitiesByDistance=function() end} TargetType={kAllPrioritizer=function() return true end}
function GetCanAttackEntity() return true end function Vector(v) return {GetLength=function() return v end} end
function SiegeNinjaGetIsCloaked(p) return p.cloaked end""")
for name in ("_ApplyFilters", "_PossibleTarget", "ValidateTarget", "AcquireTarget", "_AcquireTargets", "_GetRawTargetList", "_InsertTargets"): lua.execute(part(name))
lua.execute(ours)
lua.execute("""function thing(cls,speed,cloaked) return {isa=function(_,n) return n==cls end,GetVelocity=function() return Vector(speed) end,cloaked=cloaked,GetEyePos=function() end,GetOrigin=function() end,
 GetIsAlive=function() return true end,GetCanTakeDamage=function() return true end,GetEngagementPoint=function() end} end
-- The cache part of the game asks _ApplyFilters for every target it knows of.
targets={} local cache={AddPossibleTargets=function(_,sel,out) for _,t in ipairs(targets) do if sel:_ApplyFilters(t) then out[#out+1]=t end end end,PossibleTarget=function() return true end}
function selector(cls,filters) return setmetatable({attacker=thing(cls,0),visibilityRequired=true,range=9,filters=filters,targetTypeList={1},targetTypeMap={cache}},{__index=TargetSelector}) end
for _,cls in ipairs({"Whip","Hydra"}) do local s=selector(cls)
 for _,case in ipairs({{0,true,false},{2.5,true,false},{2.8,true,false},{3.5,true,true},{6,true,true},{0,false,true},{2.5,false,true}}) do
  local m=thing("Marine",case[1],case[2]) targets={m} assert((s:AcquireTarget()==m)==case[3],cls..case[1]) assert(s:ValidateTarget(m)==case[3]) end
 -- Another marine beside him is still attacked.
 local quiet,loud=thing("Marine",1,true),thing("Marine",1,false) targets={quiet,loud} assert(s:AcquireTarget()==loud) end
-- Only these two: a Sentry's or ARC's choice is as it was, and so are a Hydra's own filters.
local m=thing("Marine",0,true) targets={m} assert(selector("Babbler"):AcquireTarget()==m) assert(not selector("Hydra",{function() return false end}):AcquireTarget()) targets={thing("Extractor",0)} assert(selector("Whip"):AcquireTarget()==targets[1])""")
print("Whips and Hydras: still, creeping, running, uncloaked and others passed")
