"""Bots at ns2siege_crouchspot: marines and Fades duck, Exos and Onos go round. TEH's real BotMotion and GenerateMove with
SiegeX's field scripts; path finder and physics are simple stand-ins for the engine's.
Usage: python test_crouch_spots.py [TEH root] [level file, for sg_isolation's real floor] [folder of level.py]"""
import sys,re,math,heapq
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]
T=Path(sys.argv[1] if len(sys.argv)>1 else "G:/SteamLibrary/steamapps/workshop/content/4920/3818127501")/'lua'
C=.3
class Floor:
    def __init__(s,cell):
        s.all=cell; s.cache={}
        near=lambda i,j,y:any(abs(o-y)<.75 for o in cell.get((i,j),()))
        s.walk={}
        for (i,j),l in cell.items():
            for y in l:
                if all(near(i+a,j+b,y) for a,b in((1,0),(-1,0),(0,1),(0,-1))): s.walk.setdefault((i,j),[]).append(y)
    def closest(s,x,y,z):
        i,j=int(x//C),int(z//C)
        best=None
        for r in range(0,60):
            if best and best[0]<(r-1)*C: break
            for a in range(-r,r+1):
                for b in ((-r,r) if abs(a)!=r else range(-r,r+1)):
                    for h in s.walk.get((i+a,j+b),()):
                        px,pz=((x,z) if r==0 else ((i+a+.5)*C,(j+b+.5)*C)); d=math.dist((x,y,z),(px,h,pz))
                        if not best or d<best[0]: best=(d,(px,h,pz),(i+a,j+b,h))
        return best or (0,(x,y,z),None)
    def line(s,a,b):
        n=max(1,int(math.dist(a,b)/.1))
        for t in range(n+1):
            p=[a[q]+(b[q]-a[q])*t/n for q in range(3)]
            if not any(abs(y-p[1])<.5 for y in s.walk.get((int(p[0]//C),int(p[2]//C)),())): return False
        return True
    def path(s,a,b):
        A,B=s.closest(*a)[2],s.closest(*b)[2]
        if (A,B) in s.cache: return s.cache[A,B]
        g={A:0};prev={};q=[(0,A)];h=lambda n:C*math.hypot(n[0]-B[0],n[1]-B[1]);best=h(A);end=A;done=set()
        while q:
            _,n=heapq.heappop(q)
            if n in done: continue
            done.add(n)
            if h(n)<best: best,end=h(n),n
            if n==B: end=n;break
            for dx in(-1,0,1):
                for dz in(-1,0,1):
                    for y in s.walk.get((n[0]+dx,n[1]+dz),()) if dx or dz else ():
                        if abs(y-n[2])<.75:
                            m=(n[0]+dx,n[1]+dz,y);c=g[n]+C*math.hypot(dx,dz)
                            if c<g.get(m,1e9): g[m]=c;prev[m]=n;heapq.heappush(q,(c+h(m),m))
        r=[end]
        while r[-1] in prev: r.append(prev[r[-1]])
        P=[((x+.5)*C,y,(z+.5)*C) for x,z,y in r[::-1]]; out=[];k=0
        while k<len(P)-1:
            m=min(len(P)-1,k+60)
            while m>k+1 and not s.line(P[k],P[m]): m=k+max(1,(m-k)//2)
            out.append(P[m]);k=m           # corners only, metres apart: the engine's kind of path
        s.cache[A,B]=out=[(x,y+1,z) for x,y,z in out] or [(P[0][0],P[0][1]+1,P[0][2])]
        return out
    def floor(s,x,y,z):
        l=[o for o in s.all.get((int(x//C),int(z//C)),()) if o<=y+.6]
        return max(l) if l else None
PRE=(root/'source/sim_walk.lua').read_text()
fn=lambda p,n:re.search(r"^function "+n+r"\(.*?^end\b",p.read_text(),re.M|re.S).group()
def run(floor,spot,who,a,b,limit=70,around=True,on=True):
    """spot: x, y, z, yaw in degrees, width, height, depth. Gives seconds, metres left, and what was seen on the way."""
    vm=LuaRuntime(unpack_returned_tuples=True);g=vm.globals()
    g.loadfiledata=lambda n:(root/'output'/n).read_text()
    g.pyClosest=lambda x,y,z:floor.closest(x,y,z)[1]
    g.pyPath=lambda *p:vm.table_from([vm.table_from(q) for q in floor.path(p[:3],p[3:])])
    g.pyFloor=floor.floor; g.pySolid=lambda *q:False
    vm.execute(PRE)
    vm.execute("""Move.Crouch=8 Move.SecondaryAttack=16 real=Move
     Entity={OnCreate=function()end,OnInitialized=function()end,OnDestroy=function()end,Propagate_Never=0} Shared.LinkClassToMap=function()end""")
    g.sx,g.sy,g.sz=a;g.gx,g.gy,g.gz=b;g.arrive=1.5;g.sprint=False;g.seed=1;g.who=who
    vm.execute((T/'bots/BotMotion.lua').read_text());vm.execute(fn(T/'bots/PlayerBot_Server.lua','PlayerBot:GenerateMove'))
    vm.execute((root/'output/lua/siegex/CrouchSpot.lua').read_text())
    x,y,z,yaw,w,h,d=spot
    vm.execute("""mode='walk' setup() local F=SiegeXFieldBots kSiegeConfig.botCrouchSpots=%s
     player.isa=function(_,n)return n==who end player.GetClassName=function()return who end
     player.GetTeamNumber=function()return (who=='Fade' or who=='Onos') and 2 or 1 end
     local e=setmetatable({GetId=function()return 7 end,GetOrigin=function()return Vector(%f,%f,%f)end,GetAngles=function()return {yaw=math.rad(%f)}end,SetPropagate=function()end},{__index=SiegeCrouchSpot})
     e:OnCreate() e.scale=Vector(%f,%f,%f) e.goAround=%s e:OnInitialized() spot=SiegeXCrouchSpots[7]
     Script.Load('lua/siegex/field/CrouchSpots.lua')
     ducked,through,bumped,far,early=0,false,0,0,0
     local move=PlayerBot.GenerateMove
     function PlayerBot:GenerateMove(p)
       if F.updateCrouchSpots then F.updateCrouchSpots() end
       -- The stand-in physics has no walls: one that hopped off the floor is put back.
       if P.o.y<sy-1 then P.o,P.v,P.ground,P.from=Vector(safe),Vector(0,0,0),true,nil elseif P.ground then safe=Vector(P.o) end
       local m=move(self,p) local down=bit.band(m.commands,8)~=0
       local r=P.o-spot.origin local dx,dz=math.abs(r:DotProduct(spot.x))-spot.halfX,math.abs(r:DotProduct(spot.z))-spot.halfZ
       since=down and (since or now) or nil
       local tall=who=='Exo' or who=='Onos' or not since or now-since<.2 and now>since
       if last then far=far+(P.o-last):GetLengthXZ() end
       if dx<0 and dz<0 and math.abs(r.y)<1 then
         through=true if down then ducked=ducked+1 end
         if tall then bumped=bumped+1 if last then P.o=Vector(last) P.v=Vector(0,0,0) end end
         assert(bit.band(m.commands,1)==0 or not down,'hops while ducked')
       elseif down and math.max(dx,dz)>4 then early=early+1 end
       last=Vector(P.o) return m end"""%(str(on).lower(),x,y,z,yaw,w/.479,h/.479,d/.479,str(around).lower()))
    t,falls,left,at=vm.eval(f"simulate({limit})")
    return dict(t=t,left=left,at=at,through=g.through,ducked=g.ducked,bumped=g.bumped,far=g.far,early=g.early,kills=g.kills or 0)
def rooms(doors):
    c={}
    for i in range(int(-24/C),int(24/C)):
        for j in range(int(-14/C),int(14/C)):
            x,z=(i+.5)*C,(j+.5)*C
            if abs(z)>.8 or any(abs(x-d)<2 for d in doors): c[i,j]=[0.]
    return Floor(c)
if __name__=='__main__':
    two,one=rooms((0,14)),rooms((0,)); spot=(0,0,0,0,4.4,3,1.7); A,B=(-1,0,-9),(1,0,9)
    def ok(cond,r): assert cond,r
    for who in ('Marine','Fade'):
        r=run(two,spot,who,A,B); print(who,r); ok(r['left']<1.5 and r['through'] and r['ducked'] and r['bumped']==0 and r['early']==0 and r['far']<23,r)
    for who in ('Exo','Onos'):
        r=run(two,spot,who,A,B); print(who,r); ok(r['left']<1.5 and not r['through'] and 25<r['far']<48,r)
        r=run(two,spot,who,B,A); ok(r['left']<1.5 and not r['through'],r)
        r=run(one,spot,who,A,B,75); print(who,'no other way',r); ok(r['left']>8 and not r['bumped'] and not r['kills'],r)
        r=run(two,spot,who,(-1,0,-9),(6,0,-9)); ok(r['left']<1.5 and r['far']<9,r)          # a way that does not lead through
        r=run(two,spot,who,A,B,30,around=False); ok(r['bumped'],r)
        r=run(two,spot,who,A,B,30,on=False); ok(r['bumped'],r)
    r=run(two,(0,0,0,90,1.7,3,4.4),'Exo',A,B); ok(r['left']<1.5 and not r['through'],r)      # the box turned a quarter
    print('Crouch spots: ducking, both ways round, no way round, other ways, switches and turned box passed')
    if len(sys.argv)>3:
        sys.path.insert(0,sys.argv[3]); import level
        lv,_=level.parse(open(sys.argv[2],'rb').read()); m=lv.first(2); roles=level.face_roles(lv); cell={}
        for f in range(len(m.faces)):
            if roles[f].role!='pathing': continue
            t=m.tri.lists[f]
            for k in range(0,len(t),6):
                a,b,q=[m.vertices[j][:3] for j in t[k:k+3]]; D=(b[2]-q[2])*(a[0]-q[0])+(q[0]-b[0])*(a[2]-q[2])
                if abs(D)<1e-7: continue
                for i in range(int(min(a[0],b[0],q[0])//C),int(max(a[0],b[0],q[0])//C)+1):
                    for j in range(int(min(a[2],b[2],q[2])//C),int(max(a[2],b[2],q[2])//C)+1):
                        x,z=(i+.5)*C,(j+.5)*C; u=((b[2]-q[2])*(x-q[0])+(q[0]-b[0])*(z-q[2]))/D; v=((q[2]-a[2])*(x-q[0])+(a[0]-q[0])*(z-q[2]))/D
                        if u>=-1e-6 and v>=-1e-6 and u+v<=1+1e-6:
                            y=u*a[1]+v*b[1]+(1-u-v)*q[1]; l=cell.setdefault((i,j),[])
                            if all(abs(y-o)>.3 for o in l): l.append(y)
        real=Floor(cell); door=(-35.6,16.25,187.5,-45,6.4,3,1.8)
        for name,a,b in (('Split to Shipping',(-33.5,16.36,181),(-39,16.36,193)),('Shipping to Split',(-37,16.36,193),(-33,16.36,180)),('from the south to Shipping',(-39.4,16.3,168),(-38,16.36,194))):
            for who in ('Marine','Fade','Exo','Onos'):
                r=run(real,door,who,a,b); print('sg_isolation,',name,who,r)
                ok(r['left']<1.5 and r['bumped']==0 and (not r['through'] if who in('Exo','Onos') else r['ducked'] or not r['through']),r)
        print('sg_isolation: real floor passed')
