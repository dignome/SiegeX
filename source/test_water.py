"""Water: who may swim and drown, tint colour, and the per-pool surface material."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

water = Path(__file__).resolve().parents[1] / "output/lua/siegex/water"
pool = (water / "Pool.lua").read_text()

lua = LuaRuntime()
lua.execute("names={} Shared={GetTime=function() return 0 end} kTeamReadyRoom=0 function PrecacheAsset(p) return p end\n" + (water / "Water.lua").read_text() + """
local function player(kinds,team,alive)
    return {isa=function(_,k) return kinds[k]==true end,GetIsAlive=function() return alive~=false end,
        GetTeamNumber=function() return team end,GetIsOnPlayingTeam=function() return team==1 or team==2 end}
end
local W=SiegeXWater
local function check(p,playing,swims) assert((W.player(p) and true or false)==playing) assert((W.swimmer(p) and true or false)==swims) end
check(player({Player=true},1),true,true)
check(player({Player=true},2),true,true)
check(player({Player=true},0),false,true)
check(player({Player=true},0,false),false,false)
check(player({Player=true,Spectator=true},0),false,false)
check(player({Player=true},3),false,false)
check(player({Player=true,Commander=true},1),false,false)
check(player({Player=true,Embryo=true},2),false,false)
check(player({Player=true,Embryo=true},0),false,false)
check(nil,false,false)
assert(W.effect(nil,"entry")=="cinematics/siegex_water/water_entry.cinematic")
assert(W.effect({effectColor=1},"wake")=="cinematics/siegex_water/blue/water_wake.cinematic")
assert(W.effect({effectColor=2},"breath")=="cinematics/siegex_water/clear/water_breath.cinematic")
function GetFileExists(p) return p=="cinematics/my/splash.cinematic" end told=0 Shared.Message=function() told=told+1 end
assert(W.effect({effectColor=1,entryCinematic="cinematics/my/splash.cinematic"},"entry")=="cinematics/my/splash.cinematic")
for i=1,3 do assert(W.effect({effectColor=1,wakeCinematic="cinematics/none.cinematic"},"wake")=="cinematics/siegex_water/blue/water_wake.cinematic") end
assert(told==1 and W.effect({effectColor=0,impactCinematic=""},"impact")=="cinematics/siegex_water/water_impact.cinematic")
for i=0,2 do for _,n in ipairs({"exhale","breath","wake","surface","entry","impact"}) do names[#names+1]=W.effect({effectColor=i},n) end end
""")
for name in lua.globals().names.values():
    assert (water.parents[2] / name).is_file(), name
effects = (water / "Effects.lua").read_text()
assert "pool.drownDamage>0 and W.player(p)" in effects

lua = LuaRuntime()
lua.execute("""
function Vector(x,y,z) assert(type(x)=="number" and type(y)=="number" and type(z)=="number") return {x=x,y=y,z=z} end
function Clamp(v,a,b) return math.max(a,math.min(b,v)) end
""" + pool[pool.index("local defaultShade"):pool.index("class 'SiegeWater' (Entity)")] + """
local function strict(t) return setmetatable({},{__index=function(_,k) return t[k]==nil and error("no member "..k) or t[k] end}) end
local function eq(v,a,b,c) assert(v.x==a and v.y==b and v.z==c) end
eq(shade(nil),.16,.18,.075)
eq(shade(strict({r=.1,g=.2,b=.3,a=1})),.1,.2,.3)
eq(shade(strict({x=.4,y=.5,z=9})),.4,.5,1)
eq(shade("blue"),.16,.18,.075)
""")

lua = LuaRuntime()
lua.execute("""
function noop() end
life={sound=noop,try=function(_,f,...) return f(...) end}
W={phase=function() return 1,nil,0 end,height=function() return 1 end}
function Vector(x,y,z) return {x=x,y=y,z=z} end
local axis=setmetatable({},{__mul=function(a) return a end,__unm=function(a) return a end})
function Angles() return {GetCoords=function() return {xAxis=axis,yAxis=axis,zAxis=axis} end} end
RenderScene={Zone_Default=1} water="surface" messages=0
Shared={LoadModel=noop,Message=function() messages=messages+1 end}
function GetFileExists(p) return p=="materials/good.material" end
Client={DestroyRenderModel=function() gone=(gone or 0)+1 end,CreateRenderModel=function()
    model={SetModel=noop,SetCoords=noop,SetIsVisible=noop,GetReadyForOverrideMaterials=function() return ready end,
        SetOverrideMaterial=function(_,i,p) assert(ready and i==0) set=(set or 0)+1 path=p end}
    return model end}
""" + pool[pool.index("local function renderer"):pool.index('Event.Hook("UpdateClient"')] + """
local function run(material)
    set,path=nil,nil
    local v={surfaceMaterial=material,showSurface=true,actionVolume=0,scale=Vector(1,1,1),
        GetOrigin=function() return Vector(0,0,0) end,GetAngles=function() return {yaw=0} end}
    local draw=renderer(v)
    ready=false draw(0) draw(1) assert(not set)
    ready=true draw(2) draw(3)
    return v
end
run("") assert(not set and messages==0)
local v=run("materials/good.material") assert(set==2 and path=="materials/good.material")
v.sxClear() assert(v.sxMaterial==nil and gone==2)
run("materials/missing.material") assert(not set and messages==1)
""")
lua = LuaRuntime()
lua.execute("""
now=0 started=true Server=true Script={} Event={Hook=function(_,f) update=f end}
function Vector(x,y,z) return y end function HasMixin(e,m) return m=="Live" or (m=="GhostStructure" and e.ghost~=nil) end
Shared={GetTime=function() return now end,GetEntity=function(id) return ents[id] end}
function GetGamerules() return {GetGameStarted=function() return started end} end
local on={damageStructures=true,structureDamage=10} local off={damageStructures=false,structureDamage=10}
SiegeXWater={pools={[on]=true,[off]=true},surface=function(y) if y<1 then return 1,on elseif y<2 then return 2,off end end}
ents={}
local function add(kind,y,extra) local e=extra or {} local id=#ents+1 e.hp=e.hp or 25 e.alerts=0
    e.isa=function(_,k) return k==kind end e.GetId=function() return id end e.GetOrigin=function() return y end
    e.GetIsAlive=function() return e.hp>0 end e.GetCanTakeDamage=function() return true end e.GetIsGhostStructure=function() return e.ghost end
    e.DeductHealth=function(_,d,_,_,h,a,quiet) assert(not h and not a) e.hp=e.hp-d if not quiet then e.alerts=e.alerts+1 end end
    ents[id]=e return e end
function GetEntitiesWithMixin(m) assert(m=="Corrode") return ents end
""" + (water / "Structures.lua").read_text() + """
local armory,deep,other,dry=add("Armory",0),add("MAC",.5),add("Armory",1.2),add("Armory",5)
local film,ghost,node,exo=add("Armory",.9),add("Armory",0,{ghost=true}),add("PowerPoint",0),add("Player",0)
update() now=.5 update() now=1.1 update()
assert(armory.hp==5 and deep.hp==5 and armory.alerts==1)
for _,e in ipairs({other,dry,film,ghost,node,exo}) do assert(e.hp==25) end
now=2.2 update() assert(armory.hp==-5) now=3.3 update() assert(armory.hp==-5)
local late=add("ARC",0) started=false now=4.4 update() assert(late.hp==25) started=true now=5.5 update() assert(late.hp==15)
now=0 update() assert(late.hp==5)
""")
lua = LuaRuntime()
lua.execute("""
now,top,flown,moved=10,0,0,nil
Shared={GetTime=function() return now end} Script={}
bit=require("bit") Move={Jump=1,Crouch=2}
SiegeXWater={active=function() return true end,swimmer=function(p) return p.swims~=false end,
    surface=function(p) if p.y<=top then return top,{} end end}
GroundMoveMixin={UpdateMove=function() flown=flown+1 return "native" end,UpdatePosition=function(_,_,_,dt) moved=dt end}
Lerk={ModifyVelocity=function() end,ModifyGravityForce=function(self,f) if self.gliding then f.gravity=0 end end}
""" + (water / "Swim.lua").read_text() + "\n")
lua.execute((water / "Lerk.lua").read_text())
lua.execute("""
local function lerk(y,extra) local e={y=y,vy=0,lastTimeFlapped=0} for k,v in pairs(extra or {}) do e[k]=v end
    e.isa=function(_,k) return k=="Lerk" end e.GetOrigin=function() return {y=e.y} end e.GetEyePos=function() return {y=e.y+.5} end
    e.GetVelocity=function() return {y=e.vy} end e.GetIsWallGripping=function() return e.grip end e.GetCrouching=function() return e.crouch end
    e.GetCanControl=function() return true end return e end
local function gravity(p) local f={gravity=-15} Lerk.ModifyGravityForce(p,f) return f.gravity end
local function near(a,b) assert(math.abs(a-b)<1e-6,a.." "..b) end
-- its own move runs, slower under water only
assert(GroundMoveMixin.UpdateMove(lerk(-5),{commands=0})=="native")
GroundMoveMixin.UpdatePosition(lerk(-5),{},{},.1) near(moved,.075)
GroundMoveMixin.UpdatePosition(lerk(5),{},{},.1) near(moved,.1)
-- floats up from depth, not in air, a glide, a dive, a wall grip or right after a flap
near(gravity(lerk(-5)),6*1.15)
near(gravity(lerk(5)),-15) near(gravity(lerk(-5,{crouch=true})),-15) near(gravity(lerk(-5,{grip=true})),-15)
near(gravity(lerk(-5,{gliding=true})),0) near(gravity(lerk(-5,{lastTimeFlapped=9.9})),-15) near(gravity(lerk(-5,{swims=false})),-15)
-- it settles at the waterline
local p=lerk(-3) for i=1,1200 do p.vy=p.vy+gravity(p)/60 p.y=p.y+p.vy*.75/60 end
assert(math.abs(p.y+.5-.13)<.05 and math.abs(p.vy)<.05,p.y)
-- drag does not depend on the move rate, and spares a flap
for _,hz in ipairs({30,60,120}) do local v={x=10,y=0,z=0} for i=1,hz do Lerk.ModifyVelocity(lerk(-5),{},v,1/hz) end near(v.x,7) end
local v={x=10,y=0,z=0} Lerk.ModifyVelocity(lerk(-5,{lastTimeFlapped=9.9}),{},v,1) near(v.x,10) Lerk.ModifyVelocity(lerk(5),{},v,1) near(v.x,10)
""")
lua = LuaRuntime()
lua.execute("""
Shared={GetTime=function() return 0 end} kTeamReadyRoom=0 function PrecacheAsset(p) return p end bit=require("bit") Move={Jump=1,Crouch=2}
local V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end
V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
V.__mul=function(a,s) return Vector(a.x*s,a.y*s,a.z*s) end function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end
GroundMoveMixin={UpdateMove=function() return "native" end,UpdatePosition=function(_,_,_,dt) moved=dt end}
""" + (water / "Water.lua").read_text())
lua.execute((water / "Swim.lua").read_text())
lua.execute("""
local W=SiegeXWater local pool={swimSpeed=4.6,riseSpeed=5.6,diveSpeed=3.2,drownDamage=10}
W.active=function() return true end W.swimmer=function() return true end W.surface=function(p) if p.y<0 then return 0,pool end end
local function swimmer(kind,extra) local e={y=-5,v=Vector(0,0,0),max=100} for k,v in pairs(extra or {}) do e[k]=v end
    e.isa=function(_,k) return k==kind end e.GetOrigin=function() return Vector(0,e.y,0) end e.GetEyePos=function() return Vector(0,e.y+.5,0) end
    e.GetCanControl=function() return true end e.GetViewCoords=function() return {TransformVector=function(_,m) return m end} end
    e.GetVelocity=function() return e.v end e.SetVelocity=function(_,v) e.v=v end e.UpdatePosition=GroundMoveMixin.UpdatePosition
    e.GetMaxHealth=function() return e.max end e.GetIsRappelling=function() return e.rappel end e.GetIsBlinking=function() return false end return e end
local function speed(p) for i=1,300 do GroundMoveMixin.UpdateMove(p,{move=Vector(0,0,1),commands=0,time=1/60}) end return p.v.z end
local function near(a,b) assert(math.abs(a-b)<1e-3,a.." "..b) end
near(speed(swimmer("Marine")),4.6) near(speed(swimmer("Skulk")),6) near(speed(swimmer("Onos")),4.6) near(speed(swimmer("Prowler")),4.6)
pool.swimSpeed=2.3 near(speed(swimmer("Skulk")),3) pool.swimSpeed=4.6
local grapple=swimmer("Prowler",{rappel=true}) assert(GroundMoveMixin.UpdateMove(grapple,{commands=0})=="native")
grapple:UpdatePosition({},grapple.v,.1) near(moved,.075) grapple.y=5 grapple:UpdatePosition({},grapple.v,.1) near(moved,.1)
swimmer("Prowler"):UpdatePosition({},grapple.v,.1) near(moved,.1)
assert(W.drowning(swimmer("Onos",{max=1204}),pool)==121 and W.drowning(swimmer("Fade",{max=235}),pool)==24 and W.drowning(swimmer("Vokex",{max=50}),pool)==10)
assert(W.drowning(swimmer("Skulk"),pool)==10 and W.drowning(swimmer("Prowler",{max=900}),pool)==10)
pool.drownDamage=0 assert(W.drowning(swimmer("Onos",{max=700}),pool)==0)
""")
assert "local damage=W.drowning(p,pool)" in effects
print("Ready room swimming, drowning, tint colour, surface material, structure damage, Lerk flight and other lifeforms passed")
