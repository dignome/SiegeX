"""ninjaCloak of SiegeX.json with the real Cloak.lua: the times, the touch, and what a marine may carry with the device."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"
read = lambda name: (root / name).read_text(encoding="utf-8")
def world(teh, setup=""):
    w = LuaRuntime(); w.execute("""Server={SendNetworkMessage=function(p,_,m) said[#said+1]=m end} said={} hooks={} now=100 map='sg_a' kTeam1Index,kMarineTeamType=1,1
    V={} V.__index=V V.__add=function(a) return a end function Vector() return setmetatable({},V) end
    Event={Hook=function(n,f) hooks[n]=f end} Shared={GetTime=function() return now end,GetMapName=function() return map end,Message=error,LinkClassToMap=function() end}
    function class(n) _G[n]={} return function() end end function PrecacheAsset(a) return a end function BuildChatMessage(_,_,_,_,_,t) return t end function Clamp(v,a,b) return math.max(a,math.min(b,v)) end
    function DestroyEntity(e) e.gone=true end function GetEnemyTeamNumber() return 2 end near={} function GetEntitiesForTeamWithinRange(c,_,_,r) return near[c] and near[c]<=r and {{GetIsAlive=function() return true end}} or {} end
    Move={PrimaryAttack=1,SecondaryAttack=2} Welder={} kDeathMessageIcon={} kTechId={} for i,n in ipairs{"NinjaCloak","Welder","Jetpack","Rifle","Shotgun","ClusterGrenade","DualMinigunExosuit"} do kTechId[n]=i end
    slots={rifle=1,shotgun=1,cannon=1,SubMachineGun=1,pistol=2,MotionTracker=2,revolver=2,axe=3,knife=3,bihk=3,welder=3,ninjacloak=4,combatbuilder=4,clustergrenade=5} stuck={axe=true,bihk=true}
    function gun(n,back) return {isa=function(_,c) return c=="Weapon" or c=="NinjaCloak" and n=="ninjacloak" end,GetMapName=function() return n end,GetHUDSlot=function() return slots[n] end,GetReplacementWeaponMapName=back and function() return back end} end
    MarineActionFinderMixin={FindNearbyAutoPickupWeapon=function() return floor end,GetNearbyPickupableWeapon=function() return floor end}
    bought=0 Marine={OnProcessMove=function() end,AttemptToBuy=function() bought=bought+1 return true end,ProcessExoModularBuyAction=function() bought=bought+1 return true end}
    kSiegeConfig={ninjaMaps={}} info={NinjaDuration=0,NinjaRecharge=0} function GetGameInfoEntity() return info end""")
    if teh: w.execute("Marine.FindNearbyAutoPickupWeapon=function() return floor end")
    w.execute("JetpackMarine={} for k,v in pairs(Marine) do JetpackMarine[k]=v end"); w.execute(read("siegex/Cloak.lua"))
    w.execute("""local base={isa=function(s,c) return c==(s.is or 'Marine') or c=='Marine' end,GetIsAlive=function() return true end,GetOrigin=function() return Vector() end,GetTeamNumber=function() return 1 end,TriggerEffects=function() end,
      GetNumChildren=function(s) return #s.guns end,GetChildAtIndex=function(s,i) return s.guns[i+1] end,GetActiveWeapon=function(s) return s.act end,
      GetWeapon=function(s,n) for _,g in ipairs(s.guns) do if g:GetMapName()==n then return g end end end,GetWeaponInHUDSlot=function(s,n) for _,g in ipairs(s.guns) do if g:GetHUDSlot()==n then return g end end end,
      RemoveWeapon=function(s,g) for i,o in ipairs(s.guns) do if o==g then table.remove(s.guns,i) end end if s.act==g then s.act=s.guns[1] end end,
      Drop=function(s,g) if stuck[g:GetMapName()] then return false end s:RemoveWeapon(g) s.down[#s.down+1]=g:GetMapName() return true end,
      GiveItem=function(s,n,on) assert(not s:GetWeaponInHUDSlot(slots[n])) local g=gun(n) s.guns[#s.guns+1]=g if on then s.act=g end end}
    function marine(list,extra) local m=setmetatable({guns={},down={}},{__index=function(_,k) if base[k]~=nil then return base[k] end if Marine[k]~=nil then return Marine[k] end return MarineActionFinderMixin[k] end})
      for k,v in pairs(extra or {}) do m[k]=v end for n in list:gmatch('%S+') do local a,b=n:match('(.+)>(.+)') m.guns[#m.guns+1]=gun(a or n,b) end m.act=m.guns[#m.guns] return m end
    function has(m) local t={} for _,g in ipairs(m.guns) do t[#t+1]=g:GetMapName() end table.sort(t) return table.concat(t,' ') end
    function move(m) now=now+1 m:OnProcessMove({commands=0}) return has(m) end"""); w.execute(setup)
    return w
for teh in (False, True):
    w = world(teh); go = lambda guns, extra="{}": w.eval(f"(function() m=marine('{guns}',{extra}) return move(m) end)()")
    down = lambda: w.eval("table.concat(m.down,' ')")
    # Without the device nothing happens; with it the rest goes, and an emptied place is filled.
    assert go("shotgun pistol axe") == "axe pistol shotgun" and len(w.globals().said) == 0
    assert go("shotgun pistol axe clustergrenade ninjacloak") == "axe clustergrenade ninjacloak pistol rifle" and down() == "shotgun" and w.eval("m.act:GetMapName()") == "ninjacloak"
    assert len(w.globals().said) == 1 and "welder" in w.eval("said[1]")
    for kept in ("rifle pistol welder ninjacloak", "SubMachineGun revolver knife ninjacloak", "axe combatbuilder"): assert go(kept) == " ".join(sorted(kept.split())) and down() == ""
    assert go("cannon MotionTracker bihk ninjacloak", "{primaryRespawn='SubMachineGun',secondaryRespawn='MotionTracker',meleeRespawn='knife'}") == "SubMachineGun knife ninjacloak pistol" and down() == "MotionTracker cannon"
    # Not taken up again, by itself or with the use key; the device itself never by itself.
    w.execute("m=marine('rifle ninjacloak') floor=gun('shotgun') assert(m:FindNearbyAutoPickupWeapon()==nil and m:GetNearbyPickupableWeapon()==nil) floor=gun('welder') assert(m:FindNearbyAutoPickupWeapon()==floor and m:GetNearbyPickupableWeapon()==floor)")
    w.execute("m=marine('rifle') floor=gun('shotgun') assert(m:FindNearbyAutoPickupWeapon()==floor and m:GetNearbyPickupableWeapon()==floor) floor=gun('ninjacloak') assert(m:FindNearbyAutoPickupWeapon()==nil and m:GetNearbyPickupableWeapon()==floor)")
    w.execute("""m=marine('rifle ninjacloak') for n,ok in pairs{Welder=true,Jetpack=true,ClusterGrenade=true,Shotgun=false,DualMinigunExosuit=false} do bought=0 assert(m:AttemptToBuy({kTechId[n]})==ok and bought==(ok and 1 or 0),n) end
      bought=0 assert(m:ProcessExoModularBuyAction({})==false and bought==0) m=marine('rifle') assert(m:AttemptToBuy({kTechId.Shotgun}) and m:ProcessExoModularBuyAction({}))""")
    # Not in pre-combat, not inside an Onos, not when switched off; a map's own false counts.
    w.execute("SiegeXPractice={inside=function() return true end}"); assert "shotgun" in go("shotgun ninjacloak"); w.execute("SiegeXPractice.inside=function() return false end"); assert "shotgun" not in go("shotgun ninjacloak")
    assert "shotgun" in go("shotgun ninjacloak", "{is='DevouredPlayer'}")
    w.execute("kSiegeConfig.ninjaMaps={sg_a={limitWeapons=false}}"); assert "shotgun" in go("shotgun ninjacloak"); w.execute("map='sg_b'"); assert "shotgun" not in go("shotgun ninjacloak"); w.execute("kSiegeConfig.ninjaLimitWeapons=false"); assert "shotgun" in go("shotgun ninjacloak")
# Times and touch: as before without a setting, then a server's own.
def times(w, lasts, waits, touch):
    w.execute(f"""near={{}} m=marine('rifle ninjacloak') assert(SiegeNinjaActivate(m)) local t=now assert(m.siegeCloakUntil==t+{lasts}) now=t+{lasts}+.01 m:OnProcessMove({{commands=0}}) assert(not m.siegeNinjaOn)
      now=m.siegeCloakReadyAt-.01 assert({waits}==0 or not SiegeNinjaActivate(m)) assert(math.abs(m.siegeCloakReadyAt-(t+{lasts}+{waits}))<.02,m.siegeCloakReadyAt-t) now=m.siegeCloakReadyAt+.01 assert(SiegeNinjaActivate(m))
      for _,c in ipairs{{'Player','Drifter'}} do near={{}} now=now+1000 m=marine('rifle ninjacloak') assert(SiegeNinjaActivate(m)) near[c]={touch}+.05 now=now+1 m:OnProcessMove({{commands=0}}) assert(m.siegeNinjaOn,c) near[c]={touch}-.05 now=now+1 m:OnProcessMove({{commands=0}}) assert(not m.siegeNinjaOn,c) end""")
w = world(True); times(w, 30, 15, 1.7); times(world(True, "kSiegeConfig={ninjaMaps={sg_a={recharge=0}},ninjaDuration=20,ninjaRecharge=9,ninjaTouchRange=3}"), 20, 0, 3)
w.execute("kSiegeConfig.ninjaDuration=45 now=now+2 hooks.UpdateServer() assert(info.NinjaDuration==45 and info.NinjaRecharge==15) Server=nil assert(SiegeNinjaSetting('duration')==45) info.NinjaDuration=0 assert(SiegeNinjaSetting('duration')==30)")
arena = read("siegex/precombat/Server.lua"); assert "cloakReady=p.siegeCloakReadyAt" in arena and "p.siegeCloakReadyAt=s.cloakReady" in arena
print("Ninja Cloak settings passed")
