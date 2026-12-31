"""Robotics Factories on sg_supersiege9001: on the lower floor, open in front, and a drive from there to the siege door
and the Lump Room. Arguments: TEH folder, sg_siege2k4 folder."""
import sys,math,random
src=open(__file__.replace('test_factory','test_base_ways')).read().split("ok=[]")[0]; exec(src)
rnd=random.Random(5)
def factories(h,n):
    out=[]
    for _ in range(n):
        H=h+[(x,-40.23,z,2.1,1.7) for x,z in out]; a=area(H); vm=P.machine(a); vm.globals().pySolid=lambda *q:S.solid(a,*q); vm.execute(ents(H))
        def pick(x,y,z,d):
            for _ in range(200):
                q,r=rnd.random()*6.283,rnd.random()*d; X,Z=x+math.cos(q)*r,z+math.sin(q)*r; f=a.floor(X,y,Z)
                if f is not None and abs(f-y)<2.5 and all(math.hypot(X-t[0],Z-t[2])>t[3]+2.4 or abs(t[1]-f)>2 for t in H): return X,float(f),Z
        vm.globals().pick=pick; vm.globals().FX=vm.table_from([vm.table_from(o) for o in out])
        vm.execute("""kTechId={ArmsLab=1,PrototypeLab=2,RoboticsFactory=3,ARCRoboticsFactory=8,Armory=4,PhaseGate=5,Observatory=6,CommandStation=7}
        function GetRandomBuildPosition(t,a,d)local x,y,z=pick(a.x,a.y,a.z,d) return x and Vector(x,y,z)end Script.Load('lua/sg_Config.lua') Shared.GetMapName=function()return MAPNAME end
        F={} for i,o in ipairs(FX)do F[i]={GetOrigin=function()return Vector(o[1],-40.23,o[2])end}end GetEntitiesForTeam=function()return F end
        LookupTechData=function(t,k,d)return k=='hole' and (t==3 and 2.1 or t) or d end do local e=Event Event=nil Script.Load('lua/siegex/BuildRoom.lua') Event=e end""")
        vm.globals().MAPNAME='sg_supersiege9001'
        x,y,z=vm.eval("(function()local p=GetRandomBuildPosition(3,Vector(-2.01,-36.37,-131.68),15) if p then return p.x,p.y,p.z end end)()")
        assert y<-39,(x,y,z); out.append((x,z))
    vm.globals().MAPNAME='sg_other'; assert vm.eval("GetRandomBuildPosition(3,Vector(-2.01,-36.37,-131.68),3)") is None or vm.eval("GetRandomBuildPosition(3,Vector(-2.01,-36.37,-131.68),3).y")>-38
    return out
for t in range(4):
    out=factories(CORE+E+LATE,2); a=area(CORE+E+LATE+[(x,-40.23,z,2.1) for x,z in out])
    for x,z in out:
        for goal in ((-15,-40.2,-105),(-45,-40.2,-140)):
            w=a.path((x,-40.2,z+4.5),goal); e=list(map(float,w[-1])); d=math.hypot(e[0]-goal[0],e[2]-goal[2]); assert d<2.5,(x,z,goal,e)
    print('factories at',[(round(x,1),round(z,1)) for x,z in out],'- both can drive to the Lump Room and the siege door',flush=True)
up=area(CORE+E); w=up.path((-6.83,Y,-131),(-15,-40.2,-105)); print('from the old place by the Command Station an ARC gets as far as',[round(float(v),1) for v in w[-1]])
print('Factory place passed')
