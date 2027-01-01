"""The alien bots before the front doors open, without TEH: builders, then the attack (alien/Opening.lua). Run with Python and lupa.luajit21."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
code = (Path(__file__).resolve().parents[1] / "output/lua/siegex/alien/Opening.lua").read_text()

def world(mode, bots, commander=True, teh=False, front=240, **config):
    """bots: (class, resources). Front doors at 240 s, standard costs and hatching times."""
    lua = LuaRuntime()
    lua.globals().mode, lua.globals().commander, lua.globals().teh, lua.globals().front = mode, commander, teh, front
    lua.execute("""
    local mt={} mt.__index=mt
    function Vector(x,y,z) if type(x)=="table" then x,y,z=x.x,x.y,x.z end return setmetatable({x=x,y=y,z=z},mt) end
    mt.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end mt.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
    function mt:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function mt:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end
    Server={} now=-10 kTeam2Index=2 kFrontDoorType=0 kTechDataGestateTime,kTechDataUpgradeCost="time","up"
    kTechId=setmetatable({},{__index=function(_,k) return k end}) function EnumToString(_,v) return v end
    cost={Onos=55,Fade=35,Lerk=21,Gorge=10} hatch={Onos=30,Fade=25,Lerk=15,Gorge=7}
    function GetCostForTech(id) return cost[id] end
    function LookupTechData(id,key,default) if key=="time" then return hatch[id] or default end return key=="up" and 2 or default end
    function GetIsUpgradeAllowed() return true end
    said={} Shared={GetTime=function() return now end,Message=function(m) said[#said+1]=m end,GetEntitiesWithClassname=function() return doors end}
    Event={Hook=function(_,f) tick=f end} ientitylist=ipairs PointArray=function() return {} end
    kSiegeConfig={botAlienOpening=mode} if teh then SiegeTEHGetBotLifeform=function() end end
    marks={}
    SiegeXAlienBots={mapPlan=function() return false end,practice=function(p) return p.away end,blocked=function() return false end,active=function() return commander end,
      mark=function(id,at) marks[#marks+1]={id=id,at=at,time=now} return {} end}
    rules={GetSiegeDoorTimes=function() return front,900,1200 end,GetGameStarted=function() return now>=0 end,GetGameStartTime=function() return 0 end,GetGameState=function() return now<-5 and "WarmUp" or now<0 and "Countdown" or "Started" end}
    kGameState={Countdown="Countdown"}
    function GetGamerules() return rules end function SiegeXBotPhase() return now>=front,false,false end
    -- Hive at x 0, front door at x 50: ground past it cannot be reached.
    local hive={GetIsAlive=function() return true end,GetOrigin=function() return Vector(0,0,0) end}
    function GetEntitiesForTeam() return {hive} end
    doors={{type=0,GetOrigin=function() return Vector(50,0,0) end}}
    Pathing={GetClosestPoint=function(v) return Vector(v.x,0,v.z) end,GetPathPoints=function(a,b,p) if b.x>=49 then return false end p[1]=b return true end}
    gServerBots={} buys={}
    function add(class,res)
      local bot={} local p={class=class,res=res,lifeformUpgrades={"Carapace"},isa=function(s,n) return s.class==n or n=="Alien" end,GetTeamNumber=function() return 2 end,GetIsAlive=function(s) return not s.dead end,
        GetResources=function(s) return s.res end,SetResources=function(s,r) s.given=r-s.res s.res=r end,GetName=function() return "bot" end,
        GetTechTree=function() return {GetTechNode=function() return {GetAvailable=function() return true end} end} end}
      function p:ProcessBuyAction(list) buys[#buys+1]={id=list[1],ups=#list-1,time=now} self.res=self.res-cost[list[1]]-2*(#list-1) assert(self.res>=0) self.class=list[1] self.last=list[1] return true end
      p.bot=bot bot.GetPlayer=function() return p end gServerBots[#gServerBots+1]=bot p.bot=bot return p
    end""")
    # The game's own bot: a Skulk picks a wish when it has none, and becomes it as soon as it can pay.
    lua.execute("""function brains() for _,bot in ipairs(gServerBots) do local p=bot.GetPlayer()
      if rules.GetGameStarted() and p.class=="Skulk" and not p.dead then
        bot.lifeformEvolution=bot.lifeformEvolution or "Fade" local wish=bot.lifeformEvolution
        if wish~="Skulk" and p.res>=cost[wish] then p.res=p.res-cost[wish] p.class=wish own=(own or 0)+1 end end end end""")
    players = [lua.globals().add(c, r) for c, r in bots]
    for name, value in config.items(): lua.globals().kSiegeConfig[name] = value
    lua.execute(code)
    return lua, players
def run(lua, until, income=0):
    lua.globals().income = income
    lua.execute("while now<%s do now=now+.25 tick() brains() if now>0 then for _,b in ipairs(gServerBots) do local p=b.GetPlayer() p.res=math.min(100,p.res+income*.25) end end end" % until)
classes = lambda players: sorted(p["class"] for p in players)
eight = lambda res: [("Skulk", res)] * 8

# 100 at the start: half build as Gorges, the rest wait. Nobody is anything bigger until two minutes before the doors.
lua, p = world("saved", eight(100)); run(lua, 1); assert classes(p) == ["Gorge"] * 4 + ["Skulk"] * 4, classes(p)
run(lua, 119, income=.1); assert classes(p) == ["Gorge"] * 4 + ["Skulk"] * 4
# Then all but two Gorges and a Lerk become Onos, builders too, with what they have, and gather before the doors open.
run(lua, 125, income=.1); assert classes(p) == ["Gorge"] * 2 + ["Lerk"] + ["Onos"] * 5, classes(p)
assert all(q.given is None for q in p) and not list(lua.globals().marks.values())
run(lua, 239, income=.1); assert classes(p) == ["Gorge"] * 2 + ["Lerk"] + ["Onos"] * 5
marks = list(lua.globals().marks.values())
assert marks and all(m.id == "ThreatMarker" and 35 <= m["at"].x < 50 and 220 <= m.time < 240 for m in marks), len(marks)
count = len(marks); run(lua, 300); assert len(lua.globals().marks) == count

# Little to spend: Onos when it can be paid in time, else Fade, else Lerk, each hatched before the doors.
lua, p = world("saved", [("Skulk", 40), ("Skulk", 22), ("Skulk", 5), ("Skulk", 45), ("Skulk", 60), ("Skulk", 30)], botAlienBuilders=0)
run(lua, 119); assert classes(p) == ["Skulk"] * 6
run(lua, 239); got = [q["class"] for q in p]; assert got == ["Fade", "Lerk", "Skulk", "Lerk", "Gorge", "Gorge"], got
for b in lua.globals().buys.values(): assert b.time + lua.globals().hatch[b.id] < 240, (b.id, b.time)
lua, p = world("saved", [("Skulk", 50)], botAlienBuilders=0); run(lua, 239, income=.05); assert p[0]["class"] == "Onos" and lua.globals().buys[1].time < 210
# Whoever could not change is the game's own bot again when the doors open.
lua, p = world("saved", [("Skulk", 0)] * 3, botAlienBuilders=0); run(lua, 239); assert classes(p) == ["Skulk"] * 3 and p[0].bot.lifeformEvolution == "Skulk"
run(lua, 242); assert p[0].bot.lifeformEvolution == "Fade"

# Onos mode gives what is missing. Settings: share of builders, moment of the change, a map that opens early.
lua, p = world("onos", eight(15)); run(lua, 119); assert classes(p) == ["Gorge"] * 4 + ["Skulk"] * 4
run(lua, 122); assert classes(p) == ["Gorge"] * 2 + ["Lerk"] + ["Onos"] * 5, classes(p)
lua, p = world("saved", eight(100), botAlienBuilders=.25, botAlienAttackLead=60); run(lua, 178); assert classes(p) == ["Gorge"] * 2 + ["Skulk"] * 6
run(lua, 185); assert classes(p).count("Onos") == 5
lua, p = world("saved", eight(100), front=120); run(lua, 58); assert classes(p).count("Gorge") == 4
run(lua, 65); assert classes(p).count("Onos") == 5
# One bot alone attacks in the end. A builder that dies builds again.
lua, p = world("saved", [("Skulk", 100)]); run(lua, 100); assert classes(p) == ["Gorge"]; run(lua, 130, income=.2); assert classes(p) == ["Onos"]
lua, p = world("saved", eight(100)); run(lua, 50); q = [x for x in p if x["class"] == "Gorge"][0]; q["class"] = "Skulk"; run(lua, 52); assert classes(p).count("Gorge") == 4

# Nothing with TEH, when off, for the dead or in the arena. A human commander keeps the markers to himself.
for mode, teh in (("saved", True), ("onos", True), ("off", False)):
    lua, p = world(mode, [("Skulk", 99)], teh=teh); run(lua, 239); assert classes(p) == ["Fade"] and len(lua.globals().marks) == 0 and not lua.globals().buys[1]     # the game's own choice
lua, p = world("onos", [("Skulk", 99), ("Skulk", 99)]); p[0].dead = True; p[1].away = True; run(lua, 239); assert p[0]["class"] == "Skulk" and not lua.globals().buys[1]
lua, p = world("saved", [("Skulk", 99)], commander=False); run(lua, 239); assert classes(p) == ["Onos"] and len(lua.globals().marks) == 0
assert not list(lua.globals().said.values())

# One bot that fails: said once, the others change all the same.
lua, p = world("saved", eight(100), botAlienBuilders=0)
lua.execute("gServerBots[1].GetPlayer().ProcessBuyAction=function() error('broken bot') end"); run(lua, 123)
assert classes(p).count("Onos") == 4 and classes(p).count("Skulk") == 1, classes(p)
run(lua, 200); assert len(lua.globals().said) == 1 and "broken bot" in lua.globals().said[1]
# The place to gather: a few paths at a time, found before it is needed, also when nothing can be reached.
for reach in (True, False):
    lua, p = world("saved", eight(100))
    lua.execute("""worst,all=0,0 local real,look=Pathing.GetPathPoints,tick for i=1,2 do doors[#doors+1]={type=0,GetOrigin=function() return Vector(60+i*20,0,0) end} end
      Pathing.GetPathPoints=function(...) paths=paths+1 all=all+1 if %s then return false end return real(...) end
      tick=function() paths=0 look() worst=math.max(worst,paths) end""" % ("false" if reach else "true"))
    run(lua, 239); g = lua.globals()
    assert g.worst <= 4 and (len(g.marks) > 0) == reach and (reach or g.all == 36) and len(g.said) == 0, (g.worst, g.all)
# The round is drawn and the game takes its bots away: the next round with new ones has its builders as well.
lua, p = world("saved", eight(100)); run(lua, 20)
lua.execute("""for _,bot in ipairs(gServerBots) do for k in pairs(bot) do bot[k]=nil end setmetatable(bot,{__index=function() error("no longer exists") end,__newindex=function() error("no longer exists") end}) end
gServerBots={} rules.GetGameStarted=function() return now>=40 end rules.GetGameStartTime=function() return 40 end rules.GetGameState=function() return now<35 and "WarmUp" or "Countdown" end SiegeXBotPhase=function() return now>=280,false,false end""")
run(lua, 36)
fresh = [lua.globals().add("Skulk", 100) for _ in range(8)]; run(lua, 42); assert classes(fresh) == ["Gorge"] * 4 + ["Skulk"] * 4, classes(fresh)
assert not any("no longer exists" in t for t in lua.globals().said.values())
print("Alien opening: builders, change for the attack, savings, Onos mode, hatching in time, gathering, TEH, off and human commander passed")
