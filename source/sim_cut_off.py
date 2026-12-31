"""sg_supersiege9001's marine base as it stood in the 13:36 round: the way out of the shut-in corner for marines
(field/Walk.lua) and MACs (field/MacPaths.lua), and what BuildRoom.lua makes of the same base. Arguments as
sim_raised_walk.py."""
import sys,random,math
import sim_raised_walk as S, sim_raised_places as P
S.load(S.root.parent/'siegexplusplus/backups/ref-maps/sg_supersiege9001.level')
Y=-36.4
B=[(-4.01,Y,-135.45,2.1),(-.26,Y,-136.4,.8),(-2,Y,-139.4,2.3),(-7.69,Y,-129.6,1.1),(-7.3,Y,-134.15,1.1),(-5,Y,-129.05,.8)]
a=S.Area(-32,-150,4,-100,B)
for name,s,g in (('platform corner to the way to Lump Room',(-6.3,Y,-131.8),(-14.5,-40.2,-112)),('platform corner to the west gallery',(-6.3,Y,-131.8),(-26,Y,-134))):
    for mode in ('game','walk'):
        r=[S.run(a,s,g,mode,seed=k,limit=40) for k in range(1,4)]
        print(f"{name}: {mode} arrived {sum(x[2]<=1.5 for x in r)}/3, seconds {[round(x[0]) for x in r]}, ends {r[0][4]}",flush=True)
if 'walk' in sys.argv: sys.exit()
# MAC
vm=P.machine(a); vm.globals().pySolid=lambda *q:S.solid(a,*q)
src=(S.T/'PathingMixin.lua').read_text()
vm.execute("PathCursor={} PathCursor.__index=PathCursor setmetatable(PathCursor,{__call=function()return setmetatable({},PathCursor)end})\n"+"\n".join(S.re.findall(r"^function PathCursor:.*?^end\b",src,S.re.M|S.re.S)))
vm.execute("""Pathing.InsertPoint=function(a,i,p)table.insert(a,i,p)end function GeneratePath(a,b)local r={} Pathing.GetPathPoints(a,b,r) return r end
function GetPointDistance(p)local d=0 for i=2,#p do d=d+(p[i]-p[i-1]):GetLength()end return d end MAC={OnInitialized=function()end}
Script.Load('lua/sg_Config.lua') Script.Load('lua/siegex/FieldBots.lua') BotMotion={GetOptimalMoveDirection=function()end,OnGenerateMove=function()end} Script.Load('lua/siegex/field/Walk.lua') Script.Load('lua/siegex/field/MacPaths.lua')
m={GetOrigin=function(s)return Vector(s.o)end,GetId=function()return 5 end,GetTeamNumber=function()return 1 end,GetIsFlying=function()return true end,CheckTarget=function()return false end,o=Vector(-6.3,-35.9,-131.8)} MAC.OnInitialized(m)
g=Vector(-14.5,-40,-112) len=SiegeXFieldBots.macWay(m,g) ok=m:CheckTarget(g) last=ok and (m.points[#m.points]-g):GetLength()""")
g=vm.globals(); print('MAC out of the corner:',g.ok,'way',g.len and round(g.len),'m, ends',g.last and round(g.last,1),'m from the goal')
# Placement: the same buildings, one after the other
def base(new,seed):
    rnd=random.Random(seed); holes=[B[2],B[1]]; cut=0
    for t,r in ((3,2.1),(4,1.1),(6,.8),(5,1.1),(1,1.0),(2,1.2),(2,1.2),(2,1.2)):
        area=S.Area(-32,-150,4,-118,holes); vm=P.machine(area)
        def pick(x,y,z,d):
            for _ in range(200):
                an,q=rnd.random()*6.283,rnd.random()*d; X,Z=x+math.cos(an)*q,z+math.sin(an)*q
                if any(abs(n+36.4)<.3 for n in area.walk.get((int((X-area.x0)/S.C),int((Z-area.z0)/S.C)),())) and all(math.hypot(X-h[0],Z-h[2])>h[3]+r+.3 for h in holes): return X,Y,Z
        vm.globals().pick=pick
        vm.execute("""kTechId={ArmsLab=1,PrototypeLab=2,RoboticsFactory=3,Armory=4,PhaseGate=5,Observatory=6,CommandStation=7} hole={1,1.2,2.1,1.1,1.1,.8} kTechDataObstacleRadius='h'
        function LookupTechData(t,k,d)return k=='h' and hole[t] or d end function GetRandomBuildPosition(t,a,d)local x,y,z=pick(a.x,a.y,a.z,d) return x and Vector(x,y,z)end stockPick=GetRandomBuildPosition
        do local e=Event Event=nil Script.Load('lua/siegex/BuildRoom.lua') Event=e end function one(f,t)local p=_G[f](t,Vector(-2,-36.4,-135.5),t==3 and 10 or 15) if p then return p.x,p.y,p.z end end""")
        p=vm.globals().one('GetRandomBuildPosition' if new else 'stockPick',t)
        if p: holes.append((p[0],Y,p[2],r))
    area=S.Area(-32,-150,4,-118,holes); seen=set(); sizes=[]
    for n in area.nodes:
        if n in seen: continue
        q=[n]; seen.add(n)
        for c in q:
            for dx in(-1,0,1):
                for dz in(-1,0,1):
                    for y in area.walk.get((c[0]+dx,c[1]+dz),()):
                        m=(c[0]+dx,c[1]+dz,y)
                        if m not in seen and abs(y-c[2])<.45: seen.add(m); q.append(m)
        sizes.append(len(q)*S.C**2)
    return sum(sorted(sizes)[:-1])
for new in (False,True):
    c=[base(new,k) for k in range(12)]; print('SiegeX' if new else 'game  ','floor shut in after eight buildings, m2:',[round(x) for x in c],'bases cut in two:',sum(x>8 for x in c),'of 12',flush=True)
