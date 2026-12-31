"""The marine front on sg_supersiege9001: gate, armory, two portals and battery put on the map's real floor, the way
MarineBots.lua chooses places (frontPoor, BuildRoom, GetWayLength), with the old and the new front position.
Arguments as sim_raised_walk.py."""
import sys,re,math,random
import sim_raised_walk as S, sim_raised_places as P
S.load(S.root.parent/'siegexplusplus/backups/ref-maps/sg_supersiege9001.level')
Y=-40.23; DOOR=(-92.155,-38.6,-47.55)
src=(S.root/'output/lua/siegex/MarineBots.lua').read_text(); room=(S.root/'output/lua/siegex/BuildRoom.lua').read_text()
def part(a,b): i=src.index(a); return src[i:src.index(b,i)]
GUNS=(-78.5,Y,-39)
KIND=(('PhaseGate',1.1,4),('Armory',1.1,8),('InfantryPortal',1.1,8),('InfantryPortal',1.1,8),('SentryBattery',.55,3),*(('Sentry',.7,3.9),)*3)
def base(home_,new,seed):
    rnd=random.Random(seed); holes=[]; out=[]
    for kind,r,reach in KIND:
        spot=home_
        if kind=='SentryBattery': spot=GUNS if new else home_
        if kind=='Sentry': spot=(out[4][1],Y,out[4][2])
        a=S.Area(-95,-62,-60,-17,holes); vm=P.machine(a); g=vm.globals()
        vm.execute("config={botMarineFrontDoorGap=14} cut={} kTechId=setmetatable({},{__index=function(t,k)return k end}) kTechDataObstacleRadius='h' function LookupTechData(t,k,d)return d end function GetRandomBuildPosition()end PointArray=function()return {}end nearestDoor=function()return Vector(%f,%f,%f)end homeFloor=function()return Vector(-72.7,-40.2,-18)end findHomeStart=function()end"%DOOR)
        vm.execute(room); vm.execute(part('local function DistanceXZ','-- The length').replace('local ','',1).replace('local function','function')+part('local cameBy\n','local facedDoor'))
        for miss in range(400):
            an=rnd.random()*6.283; q=0 if kind=='PhaseGate' and not miss else rnd.random()*reach; x,z=spot[0]+math.cos(an)*q,spot[2]+math.sin(an)*q
            if not any(abs(n-Y)<1 for n in a.walk.get((int((x-a.x0)/S.C),int((z-a.z0)/S.C)),())) or any(math.hypot(x-h[0],z-h[2])<h[3]+r+.3 for h in holes): continue
            if new and vm.eval("function(k,x,y,z,a,b,c,m) return SiegeXFrontPoor(k,Vector(x,y,z),Vector(a,b,c),Vector(0,0,0),m) end")(kind,x,Y,z,*spot,rnd.misses if hasattr(rnd,'misses') else 0):
                rnd.misses=getattr(rnd,'misses',0)+1; continue
            break
        rnd.misses=0; holes.append((x,Y,z,r)); out.append((kind,round(x,1),round(z,1)))
    a=S.Area(-95,-62,-60,-17,holes)
    ok=[]
    for c in((-72.7,Y,-25),(-82.5,Y,-25)):
        w=a.path(c,(-86,Y,-47)); w=w[0] if isinstance(w,tuple) else w; ok.append(math.dist(list(map(float,w[-1])),(-86,Y,-47))<2.5)
    return out,min(math.hypot(x-DOOR[0],z-DOOR[2]) for _,x,z in out[:4]),all(ok),min(math.hypot(x-DOOR[0],z-DOOR[2]) for _,x,z in out[4:])
for name,spot,new in(('before',(-83,Y,-47),False),('now   ',(-67.4,Y,-41.2),True)):
    R=[base(spot,new,k) for k in range(8)]
    print(name,'nearest gate/portal/armory to the door, m:',[round(r[1],1) for r in R],'| both corridors open:',sum(r[2] for r in R),'of 8 | nearest gun or battery to the door:',[round(r[3],1) for r in R]); print('   e.g.',R[0][0],flush=True)
