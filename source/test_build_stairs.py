"""Marine bot commander on a raised platform: nothing on the stairs, and on to the floor below when the platform is full.
Usage: python test_build_stairs.py <level file of sg_isolation> <folder of level.py>. Without them: a made-up base."""
import sys,math,random
from pathlib import Path
from lupa.luajit21 import LuaRuntime
from test_crouch_spots import Floor,C
root=Path(__file__).resolve().parents[1]
SIZE=dict(ArmsLab=1.2,PrototypeLab=1.4,RoboticsFactory=2,Armory=1.1,PhaseGate=1.2,Observatory=1,InfantryPortal=1.1,Sentry=.6)
HOLE=dict(ArmsLab=1,PrototypeLab=1.2,RoboticsFactory=2.1,Armory=1.1,PhaseGate=1.1,Observatory=.8,CommandStation=2.1,InfantryPortal=1,Sentry=.4)
def slope(floor,x,y,z):
    """height change over 1 m along z or x at a place"""
    f=lambda a,b:min((h for h in floor.all.get((int(a//C),int(b//C)),()) if abs(h-y)<1.2),key=lambda h:abs(h-y),default=None)
    v=[(f(x+a,z+b),f(x-a,z-b)) for a,b in((.5,0),(0,.5))]
    return max([abs(p-q) for p,q in v if p is not None and q is not None] or [0])
def base(floor,cs,seed,order,new=True,nodes=(),lowest=2.6,mapname='x',low=False,pad=None,probe=None,before=''):
    rnd=random.Random(seed); vm=LuaRuntime(unpack_returned_tuples=True); g=vm.globals(); holes=[]
    def closest(x,y,z):
        p=floor.closest(x,y,z)[1]
        for h in holes:
            if abs(h[1]-p[1])<1.5 and math.hypot(p[0]-h[0],p[2]-h[2])<h[3]+.4: return x,y,z     # the hole of a building
        return p
    def pick(name,x,y,z,d):
        for _ in range(300):
            a,q=rnd.random()*6.283,rnd.random()*d; X,Z=x+math.cos(a)*q,z+math.sin(a)*q
            # Under a low ceiling the game's search finds nothing on the platform itself: only stairs and the floor below.
            l=[h for h in floor.walk.get((int(X//C),int(Z//C)),()) if h>y-(9 if low else lowest) and h<y+2 and not (low and h>cs[0][1]-.3)]     # what can be seen from there
            if l and all(abs(h[1]-max(l))>2 or math.hypot(X-h[0],Z-h[2])>h[3]+HOLE[name]+.3 for h in holes): return X,max(l)+1,Z
    g.closest,g.pick=closest,pick
    def ground(x,y,z):
        l=[h for h in floor.all.get((int(x//C),int(z//C)),()) if h<=y+.1]; return max(l) if l else None
    def blocked(x,y,z,r,h):
        if low and cs[0][1]-1<y<cs[0][1]+4 and (y+h/2+r>cs[0][1]+3.27 or not -69.8+r<x<-46.9-r or not 81.3+r*.6<z<90.5-r*.9): return True
        return any(abs(y-r-e[1])<2 and math.hypot(x-e[0],z-e[2])<r+e[3]*.8 for e in holes)
    g.ground,g.blocked=ground,blocked
    vm.execute("""V={} V.__index=V function Vector(x,y,z) if type(x)=='table' then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end
    V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
    function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end
    now=10 kTeam1Index=1 built={} Server=true Script={Load=function(n) if n:find('sg_Config') then assert(loadstring(config))() end end}
    CollisionRep,PhysicsMask={},{} EntityFilterAll=function() end GetExtents=function() return Vector(.5,.5,.5) end
    Shared={TraceRay=function(a,b) local y=ground(a.x,a.y,a.z) if not y or y<b.y then return {fraction=1} end return {fraction=.5,normal={y=1},endPoint=Vector(a.x,y,a.z)} end,
     CollideCapsule=function(p,r,h) return blocked(p.x,p.y,p.z,r,h) end,GetTime=function() return now end,GetMapName=function() return mapname end,Message=function(m) said=m end}
    kTechId={} for i,n in ipairs({'ArmsLab','PrototypeLab','RoboticsFactory','ARCRoboticsFactory','Armory','PhaseGate','Observatory','CommandStation','InfantryPortal','Sentry'}) do kTechId[n],kTechId[i]=i,n end kTechDataObstacleRadius='h' function EnumToString(_,v) return kTechId[v] end
    function LookupTechData(t,k,d) return k=='h' and hole[kTechId[t]] or d end function GetGamerules() return {GetGameStarted=function() return started end} end
    function near(list,p,r) local l={} for _,e in ipairs(list) do if (e:GetOrigin()-p):GetLength()<=r then l[#l+1]=e end end return l end
    function GetEntitiesWithMixinForTeam() return built end function GetEntitiesWithinRange(c,p,r) return c=='ResourcePoint' and near(nodes,p,r) or {} end
    function GetEntitiesForTeam(c) local l={} for _,e in ipairs(built) do if e.id==c then l[#l+1]=e end end return l end
    function GetEntitiesForTeamWithinRange(c,_,p,r) return near(GetEntitiesForTeam(c),p,r) end
    function GetLocationForPoint() return {GetName=function() return 'Marine Start' end} end
    function thing(id,x,y,z) return {id=id,GetId=function(s) return x*1000+z end,GetTechId=function() return kTechId[id] end,GetIsAlive=function() return true end,GetOrigin=function() return Vector(x,y,z) end} end
    function put(id,x,y,z) built[#built+1]=thing(id,x,y,z) end nodes={}
    Pathing={GetClosestPoint=function(p) return Vector(closest(p.x,p.y,p.z)) end}
    function GetRandomBuildPosition(t,a,d) local x,y,z=pick(kTechId[t],a.x,a.y,a.z,d) return x and Vector(x,y,z) end
    function ask(t,x,y,z,d) now=now+2 local p=GetRandomBuildPosition(kTechId[t],Vector(x,y,z),d) if p then return p.x,p.y,p.z end end""")
    if pad: vm.execute('SiegeXPractice={room={blue=Vector(%f,%f,%f)}}'%pad)
    g.config=(root/'output/lua/sg_Config.lua').read_text(); g.mapname=mapname; g.hole=vm.table_from(HOLE); g.rs=seed; vm.execute('math.randomseed(rs)')
    for n in nodes: vm.execute('nodes[#nodes+1]=thing("ResourcePoint",%f,%f,%f)'%tuple(n))
    for c in cs: g.put('CommandStation',*c); holes.append((*c,HOLE['CommandStation']))
    code=(root/'output/lua/siegex/BuildRoom.lua' if new is True else Path(new)).read_text(); vm.execute(before); vm.execute(code)
    if probe: return probe(g,holes)
    out=[]
    for k,name in enumerate(order):
        g.started=k>1; p=None          # the first two portals: before the round, asked from two metres up (MarineTeam.lua)
        for _ in range(6):
            p=g.ask(name,cs[0][0],cs[0][1]+(2 if k<2 else 0),cs[0][2],10 if name=='InfantryPortal' else 15)
            if p: break
        if not p: out.append((name,None,0)); continue
        y=floor.closest(p[0],p[1]-1,p[2])[1][1]; g.put(name,p[0],y,p[2]); holes.append((p[0],y,p[2],HOLE[name])); out.append((name,(round(p[0],1),round(y,1),round(p[2],1)),round(slope(floor,p[0],y,p[2]),2)))
    return out
ORDER=['InfantryPortal','InfantryPortal','Armory','ArmsLab','PhaseGate','RoboticsFactory','Observatory','PrototypeLab','InfantryPortal','Armory','Sentry','ArmsLab','PrototypeLab','Observatory']
def shut(floor,cs,out):
    """buildings a marine (0.35 m) cannot walk up to from the way out, and stairs shut"""
    holes=[(*c,1.9) for c in cs]+[(*p,HOLE[b]*.95) for b,p,_ in out if p]
    free=lambda i,j,y:all(abs(h[1]-y)>1.5 or math.hypot((i+.5)*C-h[0],(j+.5)*C-h[2])>h[3]+.35 for h in holes)
    start=min((n for n in ((i,j,y) for (i,j),l in floor.walk.items() for y in l) if free(*n) and abs(n[2]-cs[0][1]+6.5)<.6),key=lambda n:math.hypot(n[0]*C-cs[0][0],n[1]*C-cs[0][2]+19))
    seen={start}; q=[start]
    for a,b,y in q:
        for d,e in((1,0),(-1,0),(0,1),(0,-1)):
            for h in floor.walk.get((a+d,b+e),()):
                if abs(h-y)<.5 and (a+d,b+e,h) not in seen and free(a+d,b+e,h): seen.add((a+d,b+e,h)); q.append((a+d,b+e,h))
    return sum(not any(abs(y-h[1])<1 and math.hypot((i+.5)*C-h[0],(j+.5)*C-h[2])<h[3]+1.2 for i,j,y in seen) for h in holes)
def doorway(floor,cs,gate,inside,outsd,others=(),n=40,spot=None,**k):
    """an Armory and an Observatory asked for from a Phase Gate behind the only door of the base: how many wall it up"""
    def walk(holes):
        ok=lambda i,j,y:all(abs(h[1]-y)>1.5 or math.hypot((i+.5)*C-h[0],(j+.5)*C-h[2])>h[3]+.35 for h in holes)
        far=lambda n,p:math.dist(((n[0]+.5)*C,n[2],(n[1]+.5)*C),p)
        start=min(((i,j,y) for (i,j),l in floor.walk.items() for y in l if ok(i,j,y)),key=lambda q:far(q,inside)); seen={start}; q=[start]
        for a,b,y in q:
            if far((a,b,y),outsd)<2: return True
            for d,e in((1,0),(-1,0),(0,1),(0,-1)):
                for h in floor.walk.get((a+d,b+e),()):
                    if abs(h-y)<.5 and (a+d,b+e,h) not in seen and ok(a+d,b+e,h): seen.add((a+d,b+e,h)); q.append((a+d,b+e,h))
        return False
    cut=[]
    def probe(g,holes):
        g.started=True; walls=none=0
        g.put('PhaseGate',*gate); holes.append((*gate,HOLE['PhaseGate']))
        for b,p in others: g.put(b,*p); holes.append((*p,HOLE.get(b,1.35)))
        assert walk(holes)
        for i in range(n):
            b=('Armory','Observatory')[i%2]; p=g.ask(b,*gate,15)
            if not p: none+=1; continue
            y=floor.closest(p[0],p[1]-1,p[2])[1][1]; walls+=not walk(holes+[(p[0],y,p[2],HOLE[b])])
        if spot: cut.append(g.SiegeXCutOff(g.Vector(*spot),1.6,g.Vector(*gate)))
        return walls,none
    return (*base(floor,cs,7,(),probe=probe,**k),*cut)
def show(name,floor,cs,**k):
    steep=low=none=0; n=12; lost=0
    for seed in range(n):
        out=base(floor,cs,seed,ORDER,**k); lost+=shut(floor,cs,out)
        for b,p,s in out:
            none+=p is None; steep+=p is not None and (s>.3 or any(slope(floor,p[0]+a*(HOLE[b]+.5),p[1],p[2]+c*(HOLE[b]+.5))>.3 for a,c in((1,0),(-1,0),(0,1),(0,-1),(.7,.7),(-.7,.7),(.7,-.7),(-.7,-.7)))); low+=p is not None and cs[0][1]-p[1]>3
            if b=='InfantryPortal' and p and 'before' not in name: assert abs(cs[0][1]-p[1])<3,(b,p)
    print(f"{name}: {n} bases of {len(ORDER)} buildings, on or right at stairs {steep}, on the lower floor {low}, not placed {none}, cannot be walked up to {lost}",flush=True); return steep,low,none,lost
if __name__=='__main__':
    old=next((a[4:] for a in sys.argv if a.startswith('old=')),None); args=[a for a in sys.argv[1:] if not a.startswith('old=')]
    # a platform 21 x 8 m, 6.5 m up, two stairs 2 m wide along its sides and a wide floor below
    cell={}
    for i in range(int(-11/C),int(11/C)):
        for j in range(int(-22/C),int(5/C)):
            x,z=(i+.5)*C,(j+.5)*C; l=cell.setdefault((i,j),[])
            if z<4: l.append(0.)
            if -4<z<4 and abs(x)<10.5: l.append(6.5)
            elif -18<z<=-4 and 8.5<abs(x)<10.5: h=6.5*(z+18)/14; l[:]=[h]
    f=Floor(cell); cs=[(4,6.5,0),(-4,6.5,0)]
    if old: show('made-up base, before',f,cs,new=old)
    s,l,n,x=show('made-up base',f,cs); assert s==0 and 12<l<110 and n<17 and x<=3,(s,l,n,x)
    # the same base with one door 2 m wide in its south wall, a hall behind it and a passage on from there; the gate in the hall
    hall={c:list(l) for c,l in cell.items()}
    for i in range(int(-40/C),int(40/C)):
        for j in range(int(-90/C),int(-22/C)):
            x,z=(i+.5)*C,(j+.5)*C
            if abs(x)<1 and -25<z or abs(x)<9 and -60<z<=-25 or abs(x)<2.5 and z<=-60: hall[i,j]=[0.]
    h=Floor(hall); at=dict(gate=(0,0,-55),inside=(0,0,-12),outsd=(0,0,-80),spot=(.3,0,-25.6))
    if old: print('door of the base, before: walled up %d, no place %d of %d, in the doorway itself cuts off %s squares'%(lambda w:(*w[:2],40,w[2]))(doorway(h,cs,new=old,**at)))
    w=doorway(h,cs,**at); print('door of the base: walled up %d, no place %d of %d, in the doorway itself cuts off %s squares'%(*w[:2],40,w[2])); assert w[0]==0 and w[1]<15 and w[2]>40,w
    if len(args)>1:
        sys.path.insert(0,args[1]); import level
        lv,_=level.parse(open(args[0],'rb').read()); m=lv.first(2); roles=level.face_roles(lv); cell={}
        for fc in range(len(m.faces)):
            if roles[fc].role!='pathing': continue
            t=m.tri.lists[fc]
            for k in range(0,len(t),6):
                a,b,q=[m.vertices[j][:3] for j in t[k:k+3]]; D=(b[2]-q[2])*(a[0]-q[0])+(q[0]-b[0])*(a[2]-q[2])
                if abs(D)<1e-7 or max(a[2],b[2],q[2])<50 or min(a[2],b[2],q[2])>170: continue
                for i in range(int(min(a[0],b[0],q[0])//C),int(max(a[0],b[0],q[0])//C)+1):
                    for j in range(int(min(a[2],b[2],q[2])//C),int(max(a[2],b[2],q[2])//C)+1):
                        x,z=(i+.5)*C,(j+.5)*C; u=((b[2]-q[2])*(x-q[0])+(q[0]-b[0])*(z-q[2]))/D; v=((q[2]-a[2])*(x-q[0])+(a[0]-q[0])*(z-q[2]))/D
                        if u>=-1e-6 and v>=-1e-6 and u+v<=1+1e-6:
                            y=u*a[1]+v*b[1]+(1-u-v)*q[1]; l=cell.setdefault((i,j),[])
                            if all(abs(y-o)>.3 for o in l): l.append(y)
        real=Floor(cell); cs=[(-54.5,22.8,86.2),(-62.6,22.8,86.2)]; nodes=[(-65.8,16.2,61.8),(-61,16.2,61.8),(-56.1,16.2,61.8),(-51.2,16.2,61.8),(-49.4,16.3,85.1),(-67.3,16.3,85.1)]
        if old: show('sg_isolation, before',real,cs,new=old,nodes=nodes,mapname='x',low=True)
        s,l,n,x=show('sg_isolation',real,cs,nodes=nodes,mapname='sg_isolation',low=True,pad=(-48,22.8,88.85)); assert s==0 and l<60 and x==0,(s,l,n,x)
        for b in base(real,cs,3,ORDER,nodes=nodes,mapname='sg_isolation',low=True,pad=(-48,22.8,88.85)): print('  ',*b[:2])
        at=dict(gate=(-60.1,14.64,117.65),inside=(-58,16.3,88),outsd=(-59,14.7,138),others=[('Extractor',(-55.27,14.63,108.92))],mapname='sg_isolation',n=200,spot=(-57.92,14.64,108.71))
        if old: print('sg_isolation, Crossing, before: walled up %d, no place %d of %d, in the doorway itself cuts off %s squares'%(lambda w:(*w[:2],200,w[2]))(doorway(real,cs,new=old,**at)))
        w=doorway(real,cs,**at); print('sg_isolation, Crossing: walled up %d, no place %d of %d, in the doorway itself cuts off %s squares'%(*w[:2],200,w[2])); assert w[0]==0 and w[1]<60 and w[2]>40,w
    print('Building off the stairs passed')
