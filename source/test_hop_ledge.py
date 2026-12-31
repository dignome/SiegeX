"""Marine and Exo bots get onto a ledge their route leads over (field/Walk.lua, hop). The ledge is the one in Approach of
sg_sorrow_siege: a slope of 0.4 m, a riser of 0.61 m. Ground, air, gravity, jump and booster arithmetic as in GroundMoveMixin and Exo.lua.
Usage: python test_hop_ledge.py [TEH root]"""
import math,sys
import test_crouch_spots as t
from lupa.luajit21 import LuaRuntime
def run(who,riser=.61,on=True,route=True,secs=20,wall=False):
    def h(z):
        if z<0: return 0.
        if z<.81: return .405*z/.81
        if z<6.5: return .405+riser
        return 0.
    def nav(z):                                         # the mapper's pathing: a plain ramp over it
        top=.405+riser
        return 0. if z<-.1 else top*(z+.1)/2.2 if z<2.1 else top if z<5.5 else max(0,top*(1-(z-5.5)/2))
    def path(ax,ay,az,bx,by,bz):
        n=max(1,int(abs(bz-az)/.5)); return [(ax+(bx-ax)*i/n,(nav(az+(bz-az)*i/n) if route else 0)+1,az+(bz-az)*i/n) for i in range(1,n+1)]
    vm=LuaRuntime(unpack_returned_tuples=True); g=vm.globals()
    g.loadfiledata=lambda n:(t.root/'output'/n).read_text()
    g.pyClosest=lambda x,y,z:(x,nav(z),z); g.pyPath=lambda *p:vm.table_from([vm.table_from(q) for q in path(*p)]); g.pySolid=lambda *q:False
    g.pyFloor=lambda x,y,z:h(z) if h(z)<=y+.6 else None; g.height=lambda x,z:h(z)
    vm.execute(t.PRE); vm.execute("Move.Crouch=8 Move.SecondaryAttack=16")
    g.sx,g.sy,g.sz=0,0,-5; g.gx,g.gy,g.gz=0,0,10; g.arrive=1; g.sprint=False; g.seed=1; g.mode='walk'; g.who=who; g.on=on; g.wall=wall
    vm.execute((t.T/'bots/BotMotion.lua').read_text()); vm.execute(t.fn(t.T/'bots/PlayerBot_Server.lua','PlayerBot:GenerateMove'))
    vm.execute("""setup() kSiegeConfig.botHopLedge=on player.isa=function(_,n)return n==who end player.GetClassName=function()return who end P.v=Vector(0,0,0)
    if wall then local ray=Shared.TraceRay Shared.TraceRay=function(a,b) if math.abs(a.y-b.y)>.01 and b.y>a.y then return {fraction=.4,endPoint=b} end return ray(a,b) end end
    boosts,highest=0,0
    function go(limit) local dt,t0,fuel,boost,allowed,ended=1/60,now,1,false,0,-9
      while now-t0<limit do now=now+dt
        local m=bot:GenerateMove(player) P.yaw=m.yaw
        local f=Vector(math.sin(P.yaw),0,math.cos(P.yaw)) local r=f:CrossProduct(Vector(0,-1,0)) local w=r*m.move.x+f*m.move.z
        local exo=who=='Exo' local press=bit.band(m.commands,1)~=0 local speed=exo and 5 or 6 local v=P.v
        if exo then
          if press and not boost and fuel>=.3 and now>=ended+.75 then boost=true boosts=boosts+1 if P.ground then allowed=now+.5 P.ground=false end
          elseif boost and (not press or fuel<=0) then boost=false ended=now end
          if boost then v.y=math.min(1.5,v.y+2*dt) fuel=math.max(0,fuel-dt/1.5) elseif now>ended+.75 then fuel=math.min(1,fuel+dt/2.5) end
        elseif press and P.ground and not held then v.y=6.5 P.ground=false allowed=now+.1 boosts=boosts+1 end held=press
        if P.ground then v=v*math.max(0,1-8*dt) local c=v:DotProduct(w) if speed>c then v=v+w*math.min(speed-c,(exo and 20 or 13)*dt*speed) end v.y=0
        else if not boost then v.y=v.y-21.5*dt end v=v+w*(6*(1-math.min(1,v:GetLengthXZ()/speed)^2)*dt) end
        local R=exo and .55 or .35 local step=P.ground and .5 or 0
        local x,z=P.o.x+v.x*dt,P.o.z+v.z*dt local d=v:GetLengthXZ()>1e-6 and GetNormalizedVectorXZ(v) or Vector(0,0,0)
        local ahead=height(x,z+R) if ahead-P.o.y>step+.02 then v.x=0 v.z=0 else P.o.x=x P.o.z=z end
        local fl=math.max(height(P.o.x,P.o.z),height(P.o.x,P.o.z-R)<=P.o.y+step+.02 and height(P.o.x,P.o.z-R) or -9,height(P.o.x,P.o.z+R)<=P.o.y+step+.02 and height(P.o.x,P.o.z+R) or -9)
        if P.ground then if P.o.y-fl<.55 then P.o.y=fl else P.ground=false end
        else P.o.y=P.o.y+v.y*dt if P.o.y<=fl then P.o.y=fl v.y=0 if now>=allowed then P.ground=true end end end
        P.v=v highest=math.max(highest,P.o.y) if P.o.z>9 then break end end return now-t0,P.o.z end""")
    s,z=vm.eval(f'go({secs})'); return dict(t=round(s,1),z=round(z,2),highest=round(g.highest,2),jumps=g.boosts)
if __name__=='__main__':
    for who in ('Exo','Marine'):
        r=run(who); print(who,r); assert r['z']>9 and r['jumps']<=2 and r['t']<9,r
        r=run(who,on=False); print(who,'without it',r); assert r['z']<1.5
        r=run(who,riser=.4); print(who,'walks up 0.4 m',r); assert r['z']>9 and r['jumps']==0,r
        r=run(who,riser=1.6); assert r['z']<1.5 and r['jumps']==0,r            # too high
        r=run(who,route=False); assert r['jumps']==0,r                          # the route does not lead up there
        r=run(who,wall=True); assert r['jumps']==0,r                            # no room to stand on top
    print('Hopping onto ledges passed')
