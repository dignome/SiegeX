"""Swallowed marine: TEH's real class with SiegeX's stomach, arms and axe on simulated client handles."""
from pathlib import Path
import struct, sys
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1] / "output"
# Argument: another TEH folder, if the siege pack is not beside SiegeX.
teh = (Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / "4920/3829798851") / "lua/Combat/DevouredViewModel.lua"
setup = """
function noop() end
CLIENT=...
Script={Load=noop} PrecacheAsset=function(n)return n end
function class(n) _G[n]={} return function(base) setmetatable(_G[n],{__index=base}) end end
function Clamp(x,a,b) return math.max(a,math.min(b,x)) end
kDeathMessageIcon={} kSiegeConfig={devourAxe=AXE,devourDamage=DAMAGE}
Weapon={OnDestroy=function(s)s.gone=true end,OnInitialized=noop,OnCreate=noop,OnHolster=noop,OnDraw=noop}
Axe={GetViewModelName=function(_,sex,variant)return variant and "arms_"..sex..variant end}
now,models,sounds,hits,clips,params=10,0,{},0,{},{}
local mt={} mt.__index=mt
function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},mt) end
mt.__add=function(a,b)return Vector(a.x+b.x,a.y+b.y,a.z+b.z)end
mt.__mul=function(a,k) if type(a)=="number" then a,k=k,a end return Vector(a.x*k,a.y*k,a.z*k)end
function mt:DotProduct(b)return self.x*b.x+self.y*b.y+self.z*b.z end
function Angles(p,yaw,r) return {yaw=yaw,GetCoords=function() local s,c=math.sin(yaw),math.cos(yaw)
 return {xAxis=Vector(c,0,-s),yAxis=Vector(0,1,0),zAxis=Vector(s,0,c)} end} end
Coords={GetIdentity=function()return {origin=Vector(0,0,0),xAxis=Vector(1,0,0),yAxis=Vector(0,1,0),zAxis=Vector(0,0,1)}end}
PoseParams,PosesArray,CoordsArray=function()return {}end,function()return {}end,function()return {}end
lengths={struggle3=.833,struggle2=.833,idle=3.9,attack1=.375,attack1_out=.4,attack3=.967,attack4=.967}
names={"struggle3","struggle2","idle2","idle","attack1","attack1_out","attack3","attack4"}
local model={GetSequenceIndex=function(_,n)for i,v in ipairs(names)do if v==n then return i end end return -1 end,
 GetSequenceName=function(_,i)return names[i]end,GetSequenceLength=function(_,i)return lengths[names[i]] or 4 end,
 GetReferencePose=noop,GetBoneCoords=noop,AccumulateSequence=function(_,i,t)assert(t>=0 and t<=(lengths[names[i]]or 4))clips[names[i]]=t end}
Shared={LinkClassToMap=function(_,_,vars)link=vars end,GetTime=function()return now end,GetEntity=function()return onos end,
 GetModel=function()return model end,GetModelIndex=function(n)return n end,
 PlayPrivateSound=function(_,s)sounds[#sounds+1]=s end}
Server=not CLIENT and {} or nil
loadedSounds={} render=noop
Client=CLIENT and {PrecacheLocalSound=function(n)loadedSounds[#loadedSounds+1]=n end,GetLocalPlayer=function()return player end,SetSoundGeometryEnabled=noop,
 CreateRenderModel=function()models=models+1 local r={SetModel=function(s,n)s.name=n end,InstanceMaterials=noop,SetBoneCoords=noop,SetIsVisible=noop,SetRenderMask=function(s,m)masks=(masks or 0)+1 assert(m==0x10 and not s.name)end}
  function r.SetCoords(s,c)placed=placed or {} placed[s.name]=c end
  function r.SetMaterialParameter(s,n,v)assert(type(v)=="number" and v==v)params[n]=v end return r end,
 DestroyRenderModel=function()models=models-1 end} or nil
RenderScene={Zone_ViewModel=1} Event={Hook=function(n,f)assert(n=="UpdateRender")render=f end} loud={} Shared.GetSystemTimeReal=function()real=(real or 0)+.01 return real end Shared.Message=function(t)loud[#loud+1]=t end kDevourPunchDamage=30
StartSoundEffectOnEntity=noop
inside,played,teh={},{},0
StartSoundEffectForPlayer=function()teh=teh+1 end
Shared.GetSoundIndex=function(n)return n end
if Client then
 Client.CreateSoundEffect=function(n)local s={} inside[s]=n
  function s:SetPositional(v)assert(inside[s] and v==false)end
  function s:SetCoords(c)assert(inside[s] and c.origin)end
  function s:Start()assert(inside[s])played[#played+1]=n end
  function s:SetVolume(v)assert(inside[s] and v>0 and v<=1)end return s end
 Client.DestroySoundEffect=function(s)assert(inside[s],"dead sound")inside[s]=nil end
end
function audible(what)local n=0 for _,v in pairs(inside)do if v:find(what)then n=n+1 end end return n end
function plays(what)local n=0 for _,v in ipairs(played)do if v:find(what)then n=n+1 end end return n end
view={modelIndex=7,animationSequence=3,animationStart=10,animationSpeed=1,GetRenderModel=noop}
alive,yaw,health=true,.7,1
player={GetIsAlive=function()return alive end,GetActiveWeapon=function()return gun end,GetViewModelEntity=function()return view end,
 GetIsLocalPlayer=function()return CLIENT end,GetViewCoords=function()return {origin=Vector(0,0,0),xAxis=Vector(1,0,0)}end,GetHealth=function()return 50 end,
 GetHealthScalar=function()return health end,GetViewAngles=function()return Angles(0,yaw,0)end,
 GetMarineTypeString=function()return "female"end,GetVariant=function()return 4 end,GetDevouringOnosId=noop,DeductHealth=noop}
onos={isa=function(_,c)return c=="Onos"end,GetIsAlive=function()return true end}
function frame(t)now=t gun:OnUpdateRender()end
"""
def run(client, axe, body, damage="50"):
    lua = LuaRuntime()
    lua.execute("AXE=" + axe + " DAMAGE=" + damage)
    lua.execute(setup, client)
    lua.execute(teh.read_text(encoding="utf-8-sig"))
    lua.execute((root / "lua/siegex/DevourAxe.lua").read_text())
    lua.execute("gun=setmetatable({GetParent=function()return parent end,GetRenderModel=noop,"
                "DoDamage=function(_,d)hits=hits+d end},{__index=DevouredViewModel}) parent=player gun:OnCreate()")
    lua.execute(body)

own = "models/siegex/devour/devoured_timing_view.model"
run(True, "true", f"""
assert(gun:GetViewModelName()=="{own}")
frame(10) assert(models==3 and gun.sxScene.arms.index=="arms_female4" and clips.idle and #sounds==0)
-- The far mouth is straight ahead at first and stays where it is when he turns.
local wall="models/siegex/devour/gut_wall.model"
local z=placed[wall].zAxis assert(math.abs(z.x)<1e-6 and z.z>1)
yaw=.7+math.pi/2 frame(10.1) z=placed[wall].zAxis assert(math.abs(z.z)<.01 and math.abs(z.x)>1) yaw=.7
-- One swing and one wound for each of TEH's strikes, in time with them.
view.animationSequence=1 view.animationStart=11
for i=0,99 do frame(11+i*.0333) end
assert(#sounds==4 and sounds[1]:find("female"),#sounds)
assert(clips.attack1 and clips.attack1_out and clips.attack4 and clips.attack3)
assert(gun.sxScene.wounds[4] and params.w0t>.4 and math.abs(params.w0x^2+params.w0y^2+params.w0z^2-1)<1e-6)
view.animationSequence=3 for i=0,40 do frame(14.4+i*.0333) end assert(#sounds==4 and not gun.sxScene.swing)
-- Hurt: the acid rises.
local level=params.level health=.2 frame(16) assert(params.level>level and params.digest>.7)
alive=false frame(16.1) assert(models==0) alive=true frame(16.2) assert(models==3)
parent=nil frame(16.3) assert(models==0) parent=player frame(16.4) gun:OnDestroy() assert(models==0 and gun.gone)
gun:OnTag("attack_left_end") assert(hits==50)
""")
# Only the sounds are loaded ahead, with the map. Nothing is made or drawn before somebody is swallowed.
run(True, "false", """assert(#loadedSounds==5) for _,n in ipairs(loadedSounds) do assert(n:find("^sound/Devour.fev/")) end
Client.CreateCinematic=function()error("made")end for i=1,100 do now=now+.1 render() end assert(models==0 and #loud==0 and #played==0)""")
run(True, "true", """
-- One gulp, then the stomach over and over, never two at once, and silence when he is out.
StartSoundEffectForPlayer("sound/Devour.fev/Devour/devour_ambience",player) assert(teh==0)
StartSoundEffectForPlayer("other",player) assert(teh==1)
for i=0,600 do frame(10+i/30) assert(audible("ambience")==1) end
assert(plays("devour_in")==1 and plays("ambience")==3,plays("ambience"))
player.isOnosDying=true frame(31) assert(not next(inside)) player.isOnosDying=nil
frame(31.1) assert(plays("devour_in")==1 and audible("ambience")==1)
-- The engine dropped the sound by itself.
inside={} frame(39) assert(audible("ambience")==1) gun:OnDestroy() assert(not next(inside))
Client.CreateSoundEffect=function()error("no voice")end frame(40) assert(models==3)
""")
run(False, "true", f"""assert(gun:GetViewModelName()=="{own}" and gun.OnUpdateRender)
gun:OnTag("attack_right_start") gun:OnTag("attack_right_end") assert(hits==50 and models==0)
kDevourPunchDamage=30 gun:OnTag("attack_left_end") assert(hits==100)""")
# Without the axe TEH's own damage, also right after a blow with it and when TEH changes it. An error leaves it alone too.
run(False, "false", 'gun:OnTag("attack_left_end") assert(hits==30) kDevourPunchDamage=42 gun:OnTag("attack_left_end") assert(hits==72)')
run(False, "true", """gun:OnTag("attack_left_end") assert(hits==50 and kDevourPunchDamage==30) gun.sxNormal=true gun:OnTag("attack_left_end") assert(hits==80)
gun.sxNormal=false gun.DoDamage=function()error("x")end assert(not pcall(gun.OnTag,gun,"attack_left_end") and kDevourPunchDamage==30)""")
run(False, "true", """-- What a blow costs the marine himself: the setting with the axe, TEH's 5 without it or with no setting. Other damage is untouched.
gun.isa=function(_,c)return c=="DevouredViewModel"end local lost={} player.DeductHealth=function(_,d,_,by,only)lost[#lost+1]=d assert(only or by~=gun)end
local function blow() gun:OnTag("attack_left_end") return table.remove(lost) end
kSiegeConfig.devourSelfDamage=20 assert(blow()==20) kSiegeConfig.devourSelfDamage=7 assert(blow()==7)
kSiegeConfig.devourSelfDamage=0 assert(blow()==nil) kSiegeConfig.devourSelfDamage=nil assert(blow()==5)
kSiegeConfig.devourSelfDamage=20 gun.sxNormal=true assert(blow()==5)
gun.sxNormal=false player:DeductHealth(3,onos,{isa=function()return false end}) assert(table.remove(lost)==3)
player:DeductHealth(4) assert(table.remove(lost)==4)""")
run(False, "true", """kDeathMessageIcon={Devour="devour",Axe="axe"} local hp=60 player.GetHealth=function()return hp end
assert(gun:GetDeathIconIndex()=="axe") hp=0 assert(gun:GetDeathIconIndex()=="devour") parent=nil assert(gun:GetDeathIconIndex()=="axe")""")
run(False, "false", 'kDeathMessageIcon={Devour="devour",Axe="axe"} assert(gun:GetDeathIconIndex()=="devour")')
run(False, "true", 'gun:OnTag("attack_left_end") assert(hits==30)', "nil")
run(True, "false", """gun.sxNormal=true assert(gun:GetViewModelName()=="models/alien/devour/onos_stomach_view.model")
-- TEH's own stomach sound, once, and nothing drawn or played by SiegeX.
StartSoundEffectForPlayer("sound/Devour.fev/Devour/devour_ambience",player,1) assert(teh==0)
for i=0,300 do frame(10+i/30) end assert(teh==1 and models==0 and #played==0 and #sounds==0) gun:OnDestroy() assert(gun.gone)""")
run(True, "true", """assert(link.sxNormal=="boolean")
-- The client goes by what the server sent with the weapon, not by its own settings. A reload counts for the next marine.
kSiegeConfig.devourAxe=false frame(10) assert(models==3) gun.sxNormal=true frame(10.1) assert(models==0)""")
run(False, "nil", 'assert(gun.sxNormal==true) kSiegeConfig.devourAxe=true assert(gun:GetViewModelName():find("alien/devour")) gun:OnCreate() assert(gun:GetViewModelName():find("siegex"))')

run(False, '"random"', """-- By chance, for each marine anew.
local function axes(chance) kSiegeConfig.devourAxeChance=chance local n=0 for i=1,4000 do gun:OnCreate() if not gun.sxNormal then n=n+1 end end return n end
assert(axes(0)==0 and axes(1)==4000) local n=axes(.25) assert(n>850 and n<1150,n) n=axes(nil) assert(n>1850 and n<2150,n)""")

def chunks(path):
    data, at, out = path.read_bytes(), 4, {}
    while at + 8 <= len(data):
        kind, size = struct.unpack_from("<II", data, at)
        out[kind] = data[at + 8:at + 8 + size]
        at += 8 + size
    assert at == len(data)
    return out
old = chunks(teh.parents[2] / "models/alien/devour/Onos_stomach_view.model")
new = chunks(root / own)
assert all(new[k] == old[k] for k in (6, 7, 8, 9, 10))      # TEH's clips and so its strike timing
folder = root / "models/siegex/devour"
for name in ("gut_wall", "gut_acid"):
    assert (name + ".material").encode() in chunks(folder / (name + ".model"))[4]
    shader = (folder / (name + ".surface_shader")).read_text()
    # The engine silently draws nothing with either of these.
    import re
    assert "frac(" not in shader and not re.search(r"float\d?\s+\w+\s*=[^;()]*,\s*\w+\s*=", shader)
    for line in (folder / (name + ".material")).read_text().splitlines():
        path = line.split('"')[1]
        assert not path.startswith("models/siegex/") or (root / path).exists(), path
print("Swallowed marine: chamber, arms, swings, wounds, acid, clean-up, sounds, damage setting and switch passed")
