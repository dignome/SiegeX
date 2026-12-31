"""BuildRoom.lua and MacPaths.lua on the floors of the raised bases. Same arguments as sim_raised_walk.py."""
import sys,random,math
import sim_raised_walk as S
from lupa.luajit21 import LuaRuntime
def machine(area,harsh=True):
    vm=LuaRuntime(unpack_returned_tuples=True); g=vm.globals()
    g.loadfiledata=lambda n:(S.root/'output'/n).read_text()
    g.pyClosest=lambda x,y,z: tuple(float(v) for v in area.pos[area.closest(x,y,z)])
    g.pyPath=lambda *a: vm.table_from([vm.table_from(p) for p in area.path(a[:3],a[3:])])
    g.pyFloor=lambda x,y,z:area.floor(x,y,z)
    vm.execute(S.PRE); return vm
def places(name,area,home,narrow):
    vm=machine(area); rnd=random.Random(3)
    def pick(x,y,z,d):
        for _ in range(100):
            a,r=rnd.random()*6.283,rnd.random()*d
            X,Z=x+math.cos(a)*r,z+math.sin(a)*r; f=area.floor(X,y+rnd.choice((0,-3,-8)),Z)
            if f is not None and all(area.floor(X+dx,f,Z+dz) is not None and abs(area.floor(X+dx,f,Z+dz)-f)<.3 for dx in(-1,0,1) for dz in(-1,0,1)): return X,f,Z
    vm.globals().pick=pick
    vm.execute("""kTechId={ArmsLab=1,PrototypeLab=2,RoboticsFactory=3,Armory=4,PhaseGate=5,Observatory=6,CommandStation=7}
    function GetRandomBuildPosition(t,a,d)local x,y,z=pick(a.x,a.y,a.z,d) return x and Vector(x,y,z)end
    stockPick=GetRandomBuildPosition do local e=Event Event=nil Script.Load('lua/siegex/BuildRoom.lua') Event=e end
    function one(f,t,x,y,z)now=now+2 local p=_G[f](t,Vector(x,y,z),15) if p then return p.x,p.y,p.z end end""")
    for f in ('stockPick','GetRandomBuildPosition'):
        bad=low=0
        for i in range(120):
            p=vm.globals().one(f,1+i%6,*home); assert p
            if abs(p[1]-home[1])>2.5: low+=1
            elif narrow(p[0],p[2]): bad+=1
        print(f"{name}: {'game ' if f[0]=='s' else 'SiegeX'} 120 buildings, {low} on another floor, {bad} on a bridge")
    assert low+bad<=6
def mac(name,area,start,goal):
    vm=machine(area); g=vm.globals()
    g.solid=lambda ax,ay,az,bx,by,bz: any((lambda y: y is not None and abs(y-(ay+(by-ay)*t/20))<.2)(area.floor(ax+(bx-ax)*t/20,max(ay,by),az+(bz-az)*t/20)) for t in range(21))
    vm.execute((S.T/'PathingMixin.lua').read_text().split("class 'PathCursor'")[0][:0])
    src=(S.T/'PathingMixin.lua').read_text()
    vm.execute("PathingMixin={} "+"\n".join(S.re.findall(r"^function PathingMixin:CheckTarget\(.*?^end\b",src,S.re.M|S.re.S)))
    vm.execute("PathCursor={} PathCursor.__index=PathCursor setmetatable(PathCursor,{__call=function()return setmetatable({},PathCursor)end})\n"+"\n".join(S.re.findall(r"^function PathCursor:.*?^end\b",src,S.re.M|S.re.S)))
    vm.execute("""Pathing.InsertPoint=function(a,i,p)table.insert(a,i,p)end
    function GeneratePath(a,b)local r={} Pathing.GetPathPoints(a,b,r) return r end
    function GetPointDistance(p)local d=0 for i=2,#p do d=d+(p[i]-p[i-1]):GetLength()end return d end
    Shared.TraceCapsule=function(a,b)return {fraction=solid(a.x,a.y,a.z,b.x,b.y,b.z) and .5 or 1}end
    MAC={OnInitialized=function()end}
    Script.Load('lua/sg_Config.lua') Script.Load('lua/siegex/FieldBots.lua') BotMotion=nil""")
    vm.execute("""function trip(new,sx,sy,sz,gx,gy,gz)
      local m={GetOrigin=function(s)return Vector(s.o)end,GetId=function()return 5 end,GetTeamNumber=function()return 1 end,GetIsFlying=function()return true end,CheckTarget=PathingMixin.CheckTarget,o=Vector(sx,sy,sz)}
      if new then BotMotion={GetOptimalMoveDirection=function()end,OnGenerateMove=function()end} Script.Load('lua/siegex/field/Walk.lua') Script.Load('lua/siegex/field/MacPaths.lua') MAC.OnInitialized(m) end
      local goal=Vector(gx,gy,gz) assert(m:CheckTarget(goal))
      local low=99 for _,p in ipairs(m.points)do low=math.min(low,p.y)end
      return GetPointDistance(m.points),low,(m.points[#m.points]-goal):GetLength() end""")
    for new in (False,True):
        l,low,d=vm.globals().trip(new,*start,*goal)
        print(f"{name}: {'SiegeX' if new else 'game  '} way {l:.0f} m, lowest {low:.1f}, ends {d:.1f} m from the goal")
if __name__=='__main__':
    ms=S.Area(152,180,202,230); h=S.Area(152,180,202,230,(),True); lava=S.Area(58,138,100,188,(),True)
    places('siege2k4',ms,(175.4,8.13,204.6),lambda x,z:(173.6<x<177.6 and 191.5<z<199) or (172.1<x<176 and 212<z<219))
    mac('MAC over the lower floor beside the bridge',h,(170.5,8.6,196),(175.4,8.6,205))
    mac('MAC to a place in the air beside the bridge',h,(175,8.6,188),(171.5,8.6,196))
    mac('MAC to a place in the air beside the Lava Room walkway',lava,(66,7,150),(74,7,159))
    mac('MAC following up the Lava Room stairs',lava,(82,1.3,172),(66,7,150))
    S.load(S.root.parent/'siegexplusplus/backups/ref-maps/sg_supersiege9001.level')
    ss=S.Area(-32,-150,4,-118); places('supersiege9001',ss,(-3,-36.4,-135),lambda x,z:False)
    mac('Supersiege: MAC in the air beside the gallery',S.Area(-32,-150,4,-118,(),True),(-10,-35.9,-139),(-3,-35.9,-131))
