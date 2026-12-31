"""Idle marine and Exo bots do not set out for a room no way leads to (field/ExploreWay.lua), and on sg_bumrush the bot
commander keeps the way off the raised base free (keepClear with keepClearOfAll in sg_Config.lua, BuildRoom.lua). No arguments."""
import math
from pathlib import Path
from lupa.luajit21 import LuaRuntime
from test_build_stairs import base, Floor, C, HOLE
root = Path(__file__).resolve().parents[1] / "output/lua"
def world(who="Exo"):
    lua = LuaRuntime(); lua.globals().who = who
    lua.execute("""V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
    function V:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end Server=true now=100 kSiegeConfig={} said={} notes={} CollisionRep={} PhysicsMask={} EntityFilterAll=function() end
    Shared={GetTime=function() return now end,Message=function(m) said[#said+1]=m end,TraceRay=function(a,b) return {fraction=.5,endPoint=Vector(a.x,0,a.z)} end}
    open={} asked=0 SiegeXFieldBots={goes=function(_,to) asked=asked+1 assert(to.y==0) return open[to.x] end,walker=function() return true end,note=function(t) notes[#notes+1]=t end}
    front=Vector(50,0,0) siege=false function SiegeXMarineFrontSpot() return front end function SiegeXBotPhase() return true,siege,false end function GetGamerules() return {} end
    me=Vector(0,0,0) player={isa=function(_,c) return c==who or who=='JetpackMarine' and c=='Marine' end,GetId=function() return 7 end,GetName=function() return 'Bot' end,GetOrigin=function() return me end}
    motion={SetDesiredMoveTarget=function(m,t) m.goal=t end} bot={GetMotion=function() return motion end}
    visited={} brain={AddVisitedLocation=function(_,l) visited[l]=true end}
    -- the game's: another room when there is none, then walks there
    rooms={{'Siege',Vector(10,3,0)},{'Walk of Shame',Vector(20,3,0)}} walked=0
    kExoBrainObjectives={function(b,br) if not br.exploreTargetPos then for _,r in ipairs(rooms) do if not visited[r[1]] then br.exploreTarget,br.exploreTargetPos=r[1],r[2] break end end end
      return {name='explore',weight=.5,perform=function() walked=walked+1 motion.goal=br.exploreTargetPos end} end,function() return {name='Attack',weight=0} end}
    kMarineBrainObjectiveActions=kExoBrainObjectives and {kExoBrainObjectives[1]}
    function tick(s) for i=1,math.floor((s or .5)*2) do now=now+.5 motion.goal=nil local g=(who=='Exo' and kExoBrainObjectives or kMarineBrainObjectiveActions)[1](bot,brain,player) g.perform({},bot,brain,player,g) end end""")
    lua.execute((root / "siegex/field/ExploreWay.lua").read_text(encoding="utf-8")); return lua
for who in ("Exo", "Marine"):
    w = world(who); w.execute("open={[10]=false,[20]=true,[50]=true} tick() assert(motion.goal==front and walked==0 and #notes==1) tick(20) assert(motion.goal==front and walked==0) me=Vector(47,0,1) tick() assert(motion.goal==nil and walked==0)")
    w = world(who); w.execute("open={[10]=false,[20]=true,[50]=false} tick() assert(motion.goal==nil and walked==0 and visited.Siege) tick() assert(motion.goal.x==20 and walked==1) tick(30) assert(motion.goal.x==20 and walked==61 and #notes==1)")
    w = world(who); w.execute("open={[10]=false,[20]=true,[50]=true} siege=true tick(1) assert(motion.goal.x==20)")              # the siege is on: the front is no place to wait
    w = world(who); w.execute("open={[10]=true} tick(10) assert(motion.goal.x==10 and walked==20 and asked<=5) open={} tick(10) assert(walked==40)")   # a way, or not known yet: left alone
w = world("JetpackMarine"); w.execute("open={[10]=false} tick(3) assert(walked==6 and asked==0)")
w = world(); w.execute("SiegeXFieldBots.goes=function() error('x') end tick(3) assert(walked==6 and #said==1)")

# sg_bumrush: the raised base (upper floor, ramp down at its west end), a round's worth of buildings asked for by the station.
cell = {}
for i in range(int(-67 / C), int(-39.4 / C)):
    for j in range(int(-78 / C), int(-52.6 / C)):
        x, z = (i + .5) * C, (j + .5) * C
        if z > -58 or z > -62.4 and x > -63.6 or x > -49: cell.setdefault((i, j), []).append(-3.26)
f = Floor(cell); CS = (-46., -3.26, -58.3)
kinds = ["ArmsLab", "RoboticsFactory", "PhaseGate", "Observatory", "PrototypeLab", "InfantryPortal", "Armory", "InfantryPortal"]
def run(g, holes):
    g.started = True; got = []
    for n in kinds * 2:
        for _ in range(4):
            p = g.ask(n, *CS, 10 if n == "InfantryPortal" else 15)
            if p: break
        if p: g.put(n, p[0], CS[1], p[2]); holes.append((p[0], CS[1], p[2], HOLE[n])); got.append((n, p[0], p[2]))
    # portals beside a second station on that tech point keep off it as well
    for _ in range(20):
        p = g.ask("InfantryPortal", -59.8, CS[1], -56.9, 10); assert not p or p[0] > -55, p
    return got
for name in ("sg_bumrush", "x"):
    bad, n = 0, 0
    for seed in range(4):
        got = base(f, [CS], seed, (), probe=run if name == "sg_bumrush" else lambda g, h: [], mapname=name)
        n += len(got); bad += sum(x < -55 for _, x, z in got)
    if name == "sg_bumrush": assert bad == 0 and n >= 4 * 7, (bad, n); print("sg_bumrush:", n / 4, "buildings a round found a place, none on the way to the ramp")
print("Exploring bots and the way off sg_bumrush's base passed")
