"""Marine walking on the pathing floor of maps with raised bases: TEH's real BotMotion and GenerateMove, with and
without field/Walk.lua. The path finder, floor and player physics are simple stand-ins for the engine's.
Usage: python3 sim_raised_walk.py <TEH root> <sg_siege2k4 folder>"""
import sys,re,math,heapq,random
from pathlib import Path
import numpy as np, cv2
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]; T=Path(sys.argv[1])/'lua'; MAP=Path(sys.argv[2])
sys.path.insert(0,str(MAP/'source/scripts')); import lvl
def load(p):
    global L,V,E,nav
    L=lvl.Level(str(p)); V=L.verts();E=L.edges(); nav={i for i,m in enumerate(L.materials()) if 'navmesh' in m}
load(MAP/'output/maps/sg_siege2k4.level')
C=0.2
class Area:
    def __init__(s,x0,z0,x1,z1,holes=(),harsh=False):
        s.x0,s.z0=x0,z0; W,H=int((x1-x0)/C),int((z1-z0)/C); s.cell={}; layers={}
        for f in L.faces():
            if f['mat'] not in nav: continue
            p=np.array(L.face_verts(f,E,V))
            if p[:,0].max()<x0 or p[:,0].min()>x1 or p[:,2].max()<z0 or p[:,2].min()>z1: continue
            n=np.zeros(3)
            for i in range(len(p)): n+=np.cross(p[i],p[(i+1)%len(p)])
            if abs(n[1])<0.3*np.linalg.norm(n): continue
            m=np.zeros((H,W),np.uint8); cv2.fillPoly(m,[np.round((p[:,[0,2]]-[x0,z0])/C-.5).astype(np.int32)],1)
            c=p.mean(0)
            for z,x in zip(*np.nonzero(m)):
                X,Z=x0+(x+.5)*C,z0+(z+.5)*C
                y=c[1]-(n[0]*(X-c[0])+n[2]*(Z-c[2]))/n[1]
                y=min(max(y,p[:,1].min()),p[:,1].max())
                l=s.cell.setdefault((x,z),[])
                if all(abs(y-o)>.4 for o in l): l.append(y)
        # headroom: no floor within 1.6 m under another
        s.solid=s.cell; s.walk={}
        def near(x,z,y,d): return any(abs(o-y)<=d for o in s.solid.get((x,z),()))
        for (x,z),l in s.solid.items():
            for y in l:
                X,Z=x0+(x+.5)*C,z0+(z+.5)*C
                if any(abs(y-h[1])<2 and math.hypot(X-h[0],Z-h[2])<h[3]+.35 for h in holes): continue
                if any(.4<o-y<1.8 for o in l): continue
                if all(near(x+dx,z+dz,y,.75) for dx,dz in ((2,0),(-2,0),(0,2),(0,-2),(1,1),(-1,1),(1,-1),(-1,-1))):
                    s.walk.setdefault((x,z),[]).append(y)
        s.harsh=harsh; s.holes=holes; s.nodes=[(x,z,y) for (x,z),l in s.walk.items() for y in l]
        s.pos=np.array([[x0+(x+.5)*C,y,z0+(z+.5)*C] for x,z,y in s.nodes]); s.cache={}
    def closest(s,x,y,z): return int((((s.pos-[x,y,z])*([3,.15,3] if s.harsh else [1,1,1]))**2).sum(1).argmin())
    def path(s,a,b):
        i,j=s.closest(*a),s.closest(*b)
        if (i,j) in s.cache: return s.cache[i,j]
        A,B=s.nodes[i],s.nodes[j]; g={A:0}; prev={}; q=[(0,A)]; done=set(); end=A
        h=lambda n: C*math.hypot(n[0]-B[0],n[1]-B[1])
        best=h(A)
        while q:
            _,n=heapq.heappop(q)
            if n in done: continue
            done.add(n)
            if h(n)<best and abs(n[2]-B[2])<3: best,end=h(n),n
            if n==B: end=n;break
            for dx in(-1,0,1):
                for dz in(-1,0,1):
                    if dx or dz:
                        for y in s.walk.get((n[0]+dx,n[1]+dz),()):
                            if abs(y-n[2])<.45:
                                m=(n[0]+dx,n[1]+dz,y); c=g[n]+C*math.hypot(dx,dz)
                                if c<g.get(m,1e9): g[m]=c;prev[m]=n;heapq.heappush(q,(c+h(m),m))
        r=[end]
        while r[-1] in prev: r.append(prev[r[-1]])
        r.reverse(); P=[(s.x0+(x+.5)*C,y,s.z0+(z+.5)*C) for x,z,y in r]
        # string pull on the walkable cells, then points 0.5 m apart: the engine's kind of path
        out=[P[0]];k=0
        while k<len(P)-1:
            m=len(P)-1
            while m>k+1 and not s.line(P[k],P[m]): m=k+max(1,(m-k)//2)
            a_,b_=P[k],P[m]; n=max(1,int(math.dist(a_,b_)/.5))
            out+=[tuple(a_[q]+(b_[q]-a_[q])*t/n for q in range(3)) for t in range(1,n+1)]; k=m
        s.cache[i,j]=out=[(x,y+1,z) for x,y,z in out[1:]] or [(P[0][0],P[0][1]+1,P[0][2])]
        return out
    def line(s,a,b):
        n=max(1,int(math.dist(a,b)/.1))
        for t in range(n+1):
            p=[a[q]+(b[q]-a[q])*t/n for q in range(3)]
            if not any(abs(y-p[1])<.4 for y in s.walk.get((int((p[0]-s.x0)/C),int((p[2]-s.z0)/C)),())): return False
        return True
    def floor(s,x,y,z):
        l=[o for o in s.solid.get((int((x-s.x0)/C),int((z-s.z0)/C)),()) if o<=y+.6]
        return max(l) if l else None
def solid(area,ax,ay,az,bx,by,bz):
    n=max(2,int(math.dist((ax,ay,az),(bx,by,bz))/.2)); last=None
    for t in range(n+1):
        x,y,z=(ax+(bx-ax)*t/n,ay+(by-ay)*t/n,az+(bz-az)*t/n)
        for h in getattr(area,'holes',()):
            if math.hypot(x-h[0],z-h[2])<(h[4]+.3 if len(h)>4 else h[3]-.05) and h[1]-.1<y<h[1]+2.4: return True
        for f in area.solid.get((int((x-area.x0)/C),int((z-area.z0)/C)),()):
            if abs(f-y)<.3 or (last is not None and min(last,y)<f<max(last,y)): return True
        last=y
    return False
def fn(p,n): return re.search(r"^function "+n+r"\(.*?^end\b",p.read_text(),re.M|re.S).group()
PRE=open(root/'source/sim_walk.lua').read()
LADDER=None
SETUP=None
def run(area,start,goal,mode,sprint=True,seed=1,limit=60):
    vm=LuaRuntime(unpack_returned_tuples=True); g=vm.globals()
    g.loadfiledata=lambda n:(root/'output'/n).read_text()
    g.pyClosest=lambda x,y,z: tuple(float(v) for v in area.pos[area.closest(x,y,z)])
    cnt=[0]
    def path(ax,ay,az,bx,by,bz):
        cnt[0]+=1; return vm.table_from([vm.table_from(p) for p in area.path((ax,ay,az),(bx,by,bz))])
    g.pyPath=path; g.pyFloor=lambda x,y,z:area.floor(x,y,z)
    g.pySolid=lambda *q: solid(area,*q)
    vm.execute(PRE)
    if LADDER: vm.execute("LAD={o=Vector(%f,%f,%f),scale=Vector(%f,%f,%f)} LAD.GetOrigin=function()return LAD.o end LAD.GetAngles=function()return {GetCoords=function()return {xAxis=Vector(-1,0,0),zAxis=Vector(0,0,-1)}end}end SLABS={{-23.98,-130.86,-14.5,-125.98,-33.4,-34.22},{-27.84,-145.08,-23.37,-125.98,-36.4,-37.22}}"%LADDER)
    if SETUP: vm.execute(SETUP)
    g.sx=start[0];g.sy=start[1];g.sz=start[2];g.gx=goal[0];g.gy=goal[1];g.gz=goal[2]
    g.arrive=2.2 if area.harsh else 1.5; g.sprint=sprint; g.seed=seed
    vm.execute((T/'bots/BotMotion.lua').read_text()); vm.execute(fn(T/'bots/PlayerBot_Server.lua','PlayerBot:GenerateMove'))
    vm.execute(f"mode='{mode}' setup()")
    t,falls,left,d=vm.eval(f"simulate({limit})")
    return t,falls,left,cnt[0]/t,d
if __name__=='__main__':
    ms=Area(152,180,202,230); lava=Area(58,138,100,188)
    J=[('Marine Start: lower floor to the outer ring',ms,(186,.81,206),(161,8.13,218)),
       ('Marine Start: Command Station to the base gate',ms,(178,8.13,206),(175,8.13,188)),
       ('Marine Start: outer ring to an Extractor',ms,(176,8.13,188),(189,8.13,219)),
       ('Marine Start: from right under the goal',ms,(175,.81,189),(175,8.13,190)),
       ('Lava Room: floor to the upper node',lava,(80,.81,175),(66,6.5,152)),
       ('Lava Room: upper node down to the floor',lava,(66,6.5,150),(76,.81,163))]
    gate=(174.9,8.13,190.7,1.3); arms=(175.5,8.13,194.0,1.2); proto=(172.8,8.13,219.2,1.4)
    log=Area(152,180,202,230,[gate,arms],True); both=Area(152,180,202,230,[gate,arms,proto,(175.4,8.13,215,1.3)],True); hl=Area(58,138,100,188,(),True)
    J+=[('Snap down: Command Station to the gate on the bridge',log,(178,8.13,206),(174.9,8.13,190.7)),
        ('Snap down: ring to the gate',log,(161,8.13,195),(174.9,8.13,190.7)),
        ('Snap down: from below to the Prototype Lab spot',log,(180,.81,220),(172.8,8.13,219.2)),
        ('Snap down: both bridges shut, station to an Extractor',both,(178,8.13,206),(189,8.13,192.3)),
        ('Snap down: Lava Room up from beside the walkway',hl,(73.5,.81,160),(71.6,6.5,158)),
        ('Snap down: Lava Room along the walkway edge',hl,(66,6.5,150),(76,.81,175))]
    load(root.parent/'siegexplusplus/backups/ref-maps/sg_supersiege9001.level')
    ss=Area(-32,-150,4,-118,(),True); sb=Area(-50,-54,-12,-12,(),True)
    ssg=Area(-32,-150,4,-118,[(-10,-36.4,-144.4,1.2)],True)
    J+=[('Supersiege: lower floor to a node on the gallery',ss,(-15,-40.2,-135),(-27.4,-36.4,-128.5)),
        ('Supersiege: tech point to the far node',ss,(-3,-36.4,-135),(-25.4,-36.4,-145.2)),
        ('Supersiege: from under a gate on the gallery',ssg,(-12,-40.2,-141),(-10,-36.4,-144.4)),
        ('Supersiege: gallery down to the floor',ss,(-26,-36.4,-131),(-15,-40.2,-124)),
        ('Supersiege: other base, floor to the platform',sb,(-40,-40.2,-28),(-31,-36.4,-31)),
        ('Supersiege: other base, over the narrow bridges',sb,(-45.5,-36.4,-20),(-29,-36.4,-51))]
    shut=Area(-32,-150,4,-118,[(-16,-36.4,-144.6,2.6)],False)
    LADDER=(-24.21,-36.37,-128.45,1.06,7.01,1.49)
    J+=[('Ladder: gallery shut, station to the west gallery',shut,(-3,-36.4,-135),(-27.4,-36.4,-133)),
        ('Ladder: gallery shut, west gallery to the station',shut,(-26,-36.4,-134),(-4,-36.4,-135))]
    for name,a,s,g in J[int(sys.argv[3]) if len(sys.argv)>3 else 0:]:
        for mode in (('walk',) if 'walk' in sys.argv else ('game','walk')):
            r=[run(a,s,g,mode,seed=k) for k in range(1,6)]
            print(f"{name:50s} {mode}: arrived {sum(x[2]<=(2.2 if a.harsh else 1.5) for x in r)}/5, seconds {[round(x[0]) for x in r]}, falls {[x[1] for x in r]}, queries/s {sum(x[3] for x in r)/5:.1f}"+(" by ladder" if "climbed" in r[0][4] else "")+("" if r[0][2]<2.2 else f", ends at {r[0][4]}"),flush=True)
