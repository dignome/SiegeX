-- The alien bots before the front doors open, without TEH. With TEH this file does nothing: SiegeBotOnosRush.lua has
-- its own plan.
--   1. From the start a share of them (botAlienBuilders, half) are Gorges and help to build. The others stay Skulks and
--      save, so that nobody goes Onos behind shut doors.
--   2. botAlienAttackLead seconds (two minutes) before the doors open they change for the attack. One or two Gorges and
--      a Lerk stay as support.
--   3. They gather on their side of the front door and go in together when it opens. From then on the markers in
--      Attack.lua and Siege.lua lead them, and the game's own rules decide what a bot becomes after it died.
--
-- botAlienOpening ("bots": { "alienOpening" } in SiegeX.json):
--   "saved"   each attacker becomes an Onos if it can pay for it, else shortly before the doors a Fade or a Lerk.
--   "onos"    every attacker becomes an Onos, as with TEH; what a bot lacks is given to it.
--   "off"     the game's own bots decide everything.
-- No egg is laid that would not hatch before the doors open. Human players are never touched.
if not Server or SiegeXAlienOpening then return end
local A=SiegeXAlienBots
local O={}
SiegeXAlienOpening=O

local kSpare=12             -- a second choice is only taken this many seconds before its egg would be too late
local kGather=20            -- seconds before the doors: gather
local kSearch=10            -- the place for that is looked for this many seconds earlier, a few paths at a time
local kPaths=4
local kRenew=12             -- seconds, the game's marker lasts 15
local kDoorSide={9,7,12}    -- metres from the middle of the door to the place they gather
-- Best first. Which of these a bot goes for follows from its part.
local kWishes={Onos={"Onos","Fade","Lerk"},Lerk={"Lerk"},Gorge={"Gorge"}}

local state
local function note(text)
    if SiegeXBotDebug then SiegeXBotDebug.note(2,text) end
    if kSiegeConfig.botAlienLog then Shared.Message("[SiegeX bots] aliens: "..text) end
end
local function mode()
    local wanted=kSiegeConfig.botAlienOpening
    if not wanted or wanted=="off" or rawget(_G,"SiegeTEHGetBotLifeform") or A.mapPlan() then return end
    return wanted
end

local function fieldBots()
    local list={}
    for _,bot in ipairs(gServerBots or {}) do
        local p=bot.GetPlayer and bot:GetPlayer()
        if p and p:GetTeamNumber()==kTeam2Index and not p:isa("Commander") and not A.practice(p) then
            list[#list+1]={bot=bot,player=p}
        end
    end
    return list
end

-- A few stay support, the rest attack: a Lerk from three bots on, a Gorge from three and a second from five.
-- Who already is one of these keeps the part.
function O.parts(list)
    local count=#list
    local free={Gorge=math.min(2,math.floor(math.max(0,count-1)/2)),Lerk=count>=3 and 1 or 0}
    local parts={}
    for _,entry in ipairs(list) do
        for _,name in ipairs({"Gorge","Lerk"}) do
            if not parts[entry.bot] and free[name]>0 and entry.player:isa(name) then parts[entry.bot],free[name]=name,free[name]-1 end
        end
    end
    for i=count,1,-1 do
        local entry=list[i]
        if not parts[entry.bot] and entry.player:isa("Skulk") then
            for _,name in ipairs({"Gorge","Lerk"}) do
                if not parts[entry.bot] and free[name]>0 then parts[entry.bot],free[name]=name,free[name]-1 end
            end
        end
    end
    for _,entry in ipairs(list) do parts[entry.bot]=parts[entry.bot] or "Onos" end
    return parts
end

-- The lifeform to take now, or nil to wait or stay. An egg must hatch before the doors open. The first wish is taken
-- as soon as it can be paid, the others only when there is no time left to save for it.
local function choose(p,part,left,giving)
    local tree=p:GetTechTree()
    for i,name in ipairs(kWishes[part]) do
        local id=kTechId[name]
        local node=tree and tree:GetTechNode(id)
        local hatch=LookupTechData(id,kTechDataGestateTime,0) or 0
        if node and node:GetAvailable(p,id,false) and left>hatch and (i==1 or left<=hatch+kSpare) then
            local cost=GetCostForTech(id)
            if p:GetResources()>=cost then return id,cost end
            if giving and i==1 then p:SetResources(cost) return id,cost end
        end
    end
end

-- With what is left: the upgrades the bot's own brain has picked, so that it need not lay a second egg.
local function upgrades(p,id,res)
    local list={}
    local each=LookupTechData(id,kTechDataUpgradeCost,0) or 0
    local tree=p:GetTechTree()
    for _,up in ipairs(p.lifeformUpgrades or {}) do
        local node=tree:GetTechNode(up)
        if res>=each and node and node:GetAvailable(p,up,false) and GetIsUpgradeAllowed(p,up,list) then
            res=res-each
            list[#list+1]=up
        end
    end
    return list
end

O.upgrades=upgrades

local function change(entry,part,left,giving)
    local p=entry.player
    -- A builder changes as well. What a bot has become otherwise is only changed when it costs it nothing.
    local other=(giving or state.build[entry.bot]=="Gorge") and p:isa("Alien") and not p:isa("Embryo") and not p:isa(part)
    if not p:GetIsAlive() or not (p:isa("Skulk") or other) or p.isHallucination or (p.GetIsInCombat and p:GetIsInCombat())
        or not p.ProcessBuyAction then return end
    local id,cost=choose(p,part,left,giving)
    if not id then return end
    local buy=upgrades(p,id,p:GetResources()-cost)
    table.insert(buy,1,id)
    local name=p:GetName()
    if p:ProcessBuyAction(buy) then
        entry.bot.lifeformEvolution=id
        note(string.format("%s becomes %s for the opening attack",name,EnumToString(kTechId,id)))
    end
end

-- Before the attack: who builds and who waits. The game's bots go by lifeformEvolution. A bot keeps its part, also
-- when it dies, and one that joins later takes the part there are too few of.
local function build(list)
    local wanted=math.floor(#list*math.max(0,math.min(1,tonumber(kSiegeConfig.botAlienBuilders) or .5))+.5)
    local builders=0
    for _,entry in ipairs(list) do
        if state.build[entry.bot]==nil and entry.player:isa("Gorge") then state.build[entry.bot]="Gorge" end
        if state.build[entry.bot]=="Gorge" then builders=builders+1 end
    end
    for _,entry in ipairs(list) do
        if state.build[entry.bot]==nil and builders<wanted then state.build[entry.bot],builders="Gorge",builders+1 end
        state.build[entry.bot]=state.build[entry.bot] or "Skulk"
        entry.bot.lifeformEvolution=kTechId[state.build[entry.bot]]
    end
    if not state.toldBuild and #list>0 then
        state.toldBuild=true
        note(string.format("%d of %d bots build as Gorges, the others wait as Skulks",builders,#list))
    end
end
-- The doors are open, or the plan is off: a bot that still waits is the game's again.
local function release()
    for bot,part in pairs(state and state.build or {}) do
        state.build[bot]=nil
        -- (A bot that has left the server meanwhile, as when the round was drawn, cannot be asked any more.)
        pcall(function()
            if bot.lifeformEvolution==kTechId[part] and part=="Skulk" then bot.lifeformEvolution=nil end
        end)
    end
end

-- Floor on the aliens' side of the front door they are nearest to on foot. The door is still shut, so ground a hive
-- has a way to is on their side. Runs as a coroutine.
local function gatherPoint()
    local from
    for _,hive in ipairs(GetEntitiesForTeam("Hive",kTeam2Index)) do
        if hive:GetIsAlive() then
            local point=hive.GetAttached and hive:GetAttached()
            from=Pathing.GetClosestPoint((point or hive):GetOrigin())
            break
        end
    end
    if not from then return end
    local doors={}
    for _,door in ientitylist(Shared.GetEntitiesWithClassname("FuncDoor")) do
        if (tonumber(door.type) or kFrontDoorType)==kFrontDoorType then
            local centre=door.GetDoorCentre and door:GetDoorCentre() or door:GetOrigin()
            doors[#doors+1]={at=centre,far=(centre-from):GetLength()}
        end
    end
    table.sort(doors,function(a,b) return a.far<b.far end)
    local asked=0
    for i=1,math.min(3,#doors) do
        local best,shortest
        for _,radius in ipairs(kDoorSide) do
            for step=0,7 do
                local angle=step*math.pi/4
                local query=doors[i].at+Vector(math.cos(angle)*radius,0,math.sin(angle)*radius)
                local floor=Pathing.GetClosestPoint(query)
                if floor and asked<36 and (floor-query):GetLengthXZ()<1.5 and math.abs(floor.y-query.y)<4 and not A.blocked(floor) then
                    asked=asked+1
                    if asked%kPaths==0 then coroutine.yield() end
                    local points=PointArray()
                    local found=Pathing.GetPathPoints(from,floor,points)
                    local last=found and points[#points]
                    if last and (last-floor):GetLengthXZ()<2 and math.abs(last.y-floor.y)<2 then
                        local length,prev=0,from
                        for n=1,#points do length,prev=length+(points[n]-prev):GetLength(),points[n] end
                        if not shortest or length<shortest then best,shortest=floor,length end
                    end
                end
            end
            if best then return best end
        end
    end
end

local function update(now)
    local rules=GetGamerules and GetGamerules()
    local how=mode()
    if not how or not rules or not rules.GetSiegeDoorTimes then release() state=nil return end
    if not rules:GetGameStarted() then
        -- During the countdown already: with resources in hand the bots would change in the round's first moment.
        if rules.GetGameState and rules:GetGameState()==kGameState.Countdown then
            state=state and not state.round and state or {build={}}
            build(fieldBots())
        else release() state=nil end
        return
    end
    local start=rules:GetGameStartTime()
    if not state or (state.round or start)~=start then release() state={build={}} end
    state.round=start
    local front=rules:GetSiegeDoorTimes()
    local left=front-(now-start)
    if left<=0 or SiegeXBotPhase(rules) then release() return end
    local list=fieldBots()
    -- On a map whose doors open early there is still time to build.
    if left>math.min(tonumber(kSiegeConfig.botAlienAttackLead) or 120,front/2) then build(list) return end
    if #list==0 then return end
    state.parts=state.parts or {}
    state.bad=state.bad or {}
    local parts=O.parts(list)
    for _,entry in ipairs(list) do
        -- Settled once, so that a support Gorge does not become an attacker while others change.
        state.parts[entry.bot]=state.parts[entry.bot] or parts[entry.bot]
        -- One bot that fails must not keep the others from changing.
        if now>=(state.bad[entry.bot] or 0) then
            local ok,problem=pcall(change,entry,state.parts[entry.bot],left,how=="onos")
            if not ok then
                state.bad[entry.bot]=now+10
                if not state.toldBad then
                    state.toldBad=true
                    Shared.Message("[SiegeX bots] Alien opening, one bot: "..tostring(problem))
                end
            end
        end
    end
    if left<=kGather+kSearch and state.place==nil and A.active() then
        state.search=state.search or coroutine.create(gatherPoint)
        local ok,place=coroutine.resume(state.search)
        if not ok then
            state.place=false
            Shared.Message("[SiegeX bots] Alien opening, place to gather: "..tostring(place))
        elseif coroutine.status(state.search)=="dead" then state.place=place or false end
    end
    -- Only a bot commander marks the place. A human one has the markers to himself.
    if left<=kGather and state.place and A.active() and now>=(state.mark or 0) then
        state.mark=now+kRenew
        if A.mark(kTechId.ThreatMarker,state.place) and not state.told then
            state.told=true
            note(string.format("gather at the front door, %.1f %.1f %.1f",state.place.x,state.place.y,state.place.z))
        end
    end
end

local nextUpdate=0
Event.Hook("UpdateServer",function()
    local now=Shared.GetTime()
    if now<nextUpdate then return end
    nextUpdate=now+.5
    local ok,problem=pcall(update,now)
    if not ok then
        nextUpdate=now+30
        Shared.Message("[SiegeX bots] Alien opening: "..tostring(problem))
    end
end)
