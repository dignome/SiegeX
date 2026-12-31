"""Marine and Exo bots stand still at a goal that stays (field/Walk.lua), with TEH's real BotMotion and GenerateMove.
Usage: python test_stand_at_goal.py [TEH root]"""
import math,sys
import test_crouch_spots as t
from lupa.luajit21 import LuaRuntime
floor=t.Floor({(i,j):[0.] for i in range(-60,60) for j in range(-60,60)}); H=60
def run(who,goal,secs=16,on=True,each="",turned=False):
    vm=LuaRuntime(unpack_returned_tuples=True); g=vm.globals()
    g.loadfiledata=lambda n:(t.root/'output'/n).read_text()
    g.pyClosest=lambda x,y,z:floor.closest(x,y,z)[1]; g.pyPath=lambda *p:vm.table_from([vm.table_from(q) for q in floor.path(p[:3],p[3:])]); g.pyFloor=floor.floor; g.pySolid=lambda *q:False
    vm.execute(t.PRE.replace('dt,t,falls,vy=1/26',f'dt,t,falls,vy=1/{H}')); vm.execute("Move.Crouch=8 Move.SecondaryAttack=16")
    g.sx,g.sy,g.sz=-6,0,0; g.gx,g.gy,g.gz=goal; g.arrive=-1; g.sprint=False; g.seed=1; g.mode='walk'; g.who=who
    vm.execute((t.T/'bots/BotMotion.lua').read_text()); vm.execute(t.fn(t.T/'bots/PlayerBot_Server.lua','PlayerBot:GenerateMove'))
    vm.execute("""setup() kSiegeConfig.botStandAtGoal=%s player.isa=function(_,n)return n==who end player.GetClassName=function()return who end
      yaws,xs,zs,mates={},{},{},{} GetEntitiesForTeamWithinRange=function(c,_,o,r) local l={} for _,m in ipairs(mates) do if c=='Player' and (m:GetOrigin()-o):GetLength()<=r then l[#l+1]=m end end return l end
      function mate(x,z) mates[#mates+1]={GetOrigin=function()return Vector(x,0,z)end,GetIsAlive=function()return true end} end
      start=now local mv=PlayerBot.GenerateMove
      function PlayerBot:GenerateMove(p) local s=now-start %s local m=mv(self,p) yaws[#yaws+1]=m.yaw xs[#xs+1]=P.o.x zs[#zs+1]=P.o.z %s return m end"""%(str(on).lower(),each,each and 'if after then after(m,s) end'))
    vm.eval(f'simulate({secs})')
    y,x,z=(list(g[k].values()) for k in ('yaws','xs','zs')); n=len(y)//2
    d=[(b-a+math.pi)%(2*math.pi)-math.pi for a,b in zip(y[n:],y[n+1:])]
    return dict(turn=math.degrees(sum(map(abs,d)))/(n/H),wander=max(max(x[n:])-min(x[n:]),max(z[n:])-min(z[n:])),left=math.hypot(x[-1]-goal[0],z[-1]-goal[2]),g=g)
if __name__=='__main__':
    for who in ('Exo','Marine'):
        for goal in ((2,0,1.3),(3,0,-2),(-5.8,0,.1)):
            r=run(who,goal); print(who,goal,{k:round(v,2) for k,v in r.items() if k!='g'}); assert r['turn']<1 and r['wander']<.02 and r['left']<.9 and not r['g'].kills,r
        assert run(who,(2,0,1.3),on=False)['turn']>60
        r=run(who,(15,0,6),20); assert r['left']<.9,r
        # The goal moves on after 8 s: he follows. A goal that keeps moving is never waited at.
        r=run(who,(2,0,0),16,each="if s>8 then motion:SetDesiredMoveTarget(Vector(8,0,3)) bot.brain.Update=function(_,b) motion:SetDesiredMoveTarget(Vector(8,0,3)) end end"); assert math.hypot(r['g'].P.o.x-8,r['g'].P.o.z-3)<.9,r['left']
        r=run(who,(2,0,0),8,each="bot.brain.Update=function(_,b) motion:SetDesiredMoveTarget(P.o+Vector(math.floor(s)%2==0 and .5 or -.5,0,0)) motion:SetDesiredViewTarget(Vector(0,1.6,50)) end"); assert r['wander']>.4,r
        # Looking at something while he waits: he still turns to it, and stays where he is.
        r=run(who,(2,0,0),12,each="bot.brain.Update=function(_,b) motion:SetDesiredMoveTarget(Vector(2,0,0)) motion:SetDesiredViewTarget(Vector(2,1.6,50)) end"); assert r['wander']<.02 and abs(r['g'].P.yaw)<.05,(r,r['g'].P.yaw)
        # Teammates on the place: he stands beside them and is not respawned after a minute.
        wall="if not made then made=true mate(2,0) end local q=P.o-Vector(2,0,0) local l=q:GetLengthXZ() if l<1.4 then P.o=Vector(2,0,0)+q*(1.4/l) P.v=Vector(0,0,0) end"
        r=run(who,(2,0,.1),90,each=wall); print(who,'behind another',{k:round(v,2) for k,v in r.items() if k!='g'}); assert r['turn']<1 and r['wander']<.05 and not r['g'].kills,r
        # TEH's step aside for an Exo that gets nowhere does not come while he waits.
        r=run(who,(2,0,0),14,each="bot.brain.siegeExoStuck=bot.brain.siegeExoStuck or {checkTime=now} late=now-bot.brain.siegeExoStuck.checkTime"); assert r['g'].late<.1
    print('Standing at the goal passed')
