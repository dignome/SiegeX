-- The bot marine commander's ARCs, after SiegeX++ (sg_BotArcSiege.lua), adapted for TEH.
--
-- TEH's plan upgrades its factory right after the Observatory, builds three ARCs and parks them by
-- the doors minutes before anything opens. Here they are built shortly before the siege doors
-- open, wait in base, and only then drive to the siege room, deploy and shell the hive.
-- Human commanders and maps with their own marine plan are never touched.
local config=kSiegeConfig
if not Server or not config.botArcSiege then return end

local kSettle=5             -- seconds after the siege doors open: doors move, the mesh updates
local kStep=2               -- metres between ground samples around a hive
local kLevels={0,3,-3,6,-6,9,-9,12,-12}
local kMargin=2             -- metres kept inside both ends of the firing range
local kSpacing=3            -- metres between two ARCs
local kMaxSpots=6
local kDoorRange=30         -- ground this near a siege door counts when no room is named siege
local kArrive=2.5
local kViaArrive=4
local kReplan=15

local M={ids={}}
SiegeXMarineArcs=M
local special={}
local function remember(id,kind)
    if id then M.ids[id],special[id]=true,kind end
end
remember(kTechId.ARC)
remember(rawget(kTechId,"UpgradeRoboticsFactory"),"factory")
-- TEH may define its specialised ARCs after this file loads, so they are read at each round start.
local function rememberSpecs()
    for _,spec in ipairs(rawget(_G,"ARCSpec") and ARCSpec.kSpecOrder or {}) do
        remember(spec.arc,"spec")
        remember(spec.upgrade,"spec")
    end
end

local state
local function log(text)
    if SiegeXBotDebug then SiegeXBotDebug.note(1,"ARCs: "..text) end
    if config.botMarineLog then Shared.Message("[SiegeX bots] ARCs: "..text) end
end
local function flat(a,b)
    local x,z=a.x-b.x,a.z-b.z
    return math.sqrt(x*x+z*z)
end
-- An ARC reaches less far outside the siege rooms on some maps (ArcRange.lua).
local function reach(point)
    return SiegeXArcReach and SiegeXArcReach(point) or ARC.kFireRange
end
local function alive(class,team)
    local list={}
    for _,ent in ipairs(GetEntitiesForTeam(class,team)) do
        if ent:GetIsAlive() then list[#list+1]=ent end
    end
    return list
end
local function working(factory)
    local id=factory:GetResearchingId()
    return id~=nil and id~=kTechId.None and id or nil
end
-- Seconds until the siege doors open (negative once the time has passed), and whether they are open.
local function schedule(rules)
    local _,due=rules:GetSiegeDoorTimes()
    local _,open=SiegeXBotPhase(rules)
    return due-(Shared.GetTime()-rules:GetGameStartTime()),open
end
-- ARCs standing or being built, and what the factories are doing.
local function stock()
    local arcs=#alive("ARC",kTeam1Index)
    local plain,ready,upgrading
    for _,rf in ipairs(alive("RoboticsFactory",kTeam1Index)) do
        local job=working(rf)
        if job==kTechId.ARC then arcs=arcs+1 end
        if job==kTechId.UpgradeRoboticsFactory then upgrading=true end
        if rf:GetTechId()==kTechId.ARCRoboticsFactory then
            ready=ready or {}
            if rf:GetIsBuilt() and not job then ready[#ready+1]=rf end
        elseif rf:GetTechId()==kTechId.RoboticsFactory and rf:GetIsBuilt() and not job then
            plain=plain or rf
        end
    end
    return arcs,ready,upgrading,plain
end

-- May the bot commander buy this now? Anything that is not about ARCs always passes.
function M.allowed(id)
    if not M.ids[id] then return true end
    local _,_,rules=SiegeXMarineCommander()
    if not rules then return true end
    local left,open=schedule(rules)
    if special[id]=="spec" then
        -- A converted factory builds no plain ARCs any more, so the siege ARCs come first.
        return open and (stock()>=config.botArcSiegeCount or left<=-120)
    end
    if open then return true end
    local lead=config.botArcSiegeBuildLead
    if special[id]=="factory" then lead=lead+config.botArcSiegeFactoryLead end
    return left<=lead
end

-- Money optional research and expansions leave alone while the siege ARCs are still to be paid for.
local bill,billAt=0,nil
function M.reserve()
    local now=Shared.GetTime()
    if billAt and now>=billAt and now-billAt<1 then return bill end
    bill,billAt=0,now
    local _,_,rules=SiegeXMarineCommander()
    if not rules then return 0 end
    local left=schedule(rules)
    if left>config.botArcSiegeBuildLead+config.botArcSiegeSaveLead or left<-60 then return 0 end
    local arcs,ready,upgrading=stock()
    bill=math.max(0,config.botArcSiegeCount-arcs)*GetCostForTech(kTechId.ARC)
    if not ready and not upgrading then bill=bill+GetCostForTech(kTechId.UpgradeRoboticsFactory) end
    return bill
end

local function buy(com,brain,now)
    if now<(state.nextBuy or 0) then return end
    state.nextBuy=now+3
    -- TEH's Combat Engineers: the marines order ARCs at the factory themselves, the commander may not. He still
    -- scans, drives and deploys them.
    if com.GetIsCombatEngineersActionAllowed and not com:GetIsCombatEngineersActionAllowed(kTechId.ARC) then return end
    local arcs,ready,upgrading,plain=stock()
    if not ready then
        if plain and not upgrading and M.allowed(kTechId.UpgradeRoboticsFactory)
            and brain:ExecuteTechId(com,kTechId.UpgradeRoboticsFactory,Vector(0,0,0),plain) then
            log("upgrading the Robotics Factory for the siege")
        end
    elseif ready[1] and arcs<config.botArcSiegeCount and M.allowed(kTechId.ARC)
        and brain:ExecuteTechId(com,kTechId.ARC,Vector(0,0,0),ready[1]) then
        log(string.format("building ARC %d of %d",arcs+1,config.botArcSiegeCount))
    end
end

-- Finding ground for the ARCs costs thousands of mesh queries. It runs as a coroutine, so one
-- server tick only ever does a small part of it.
local spent=0
local function pay(cost)
    spent=spent+cost
    if spent>=300 then spent=0 coroutine.yield() end
end
local function drives(from,to)
    pay(75)
    local points=PointArray()
    if not Pathing.GetPathPoints(from,to,points) then return false end
    local n=#points
    if n==0 then return flat(from,to)<1.5 end
    return flat(points[n],to)<1.5 and math.abs(points[n].y-to.y)<2
end
local function pick(list,froms,wanted)
    table.sort(list,function(a,b) return a.order<b.order end)
    local spots,checks={},0
    for _,entry in ipairs(list) do
        if #spots>=wanted or checks>=40 then break end
        local free=true
        for _,spot in ipairs(spots) do
            if (spot-entry.point):GetLength()<kSpacing then free=false break end
        end
        if free then
            checks=checks+1
            for i,from in ipairs(froms) do
                if drives(from,entry.point) then
                    spots[#spots+1]=entry.point
                    -- The start that worked goes first from now on.
                    table.remove(froms,i)
                    table.insert(froms,1,from)
                    break
                end
            end
        end
    end
    return spots
end
-- Walkable ground around a centre that is in firing range of the hive.
local function ground(centre,radius,levels,hive)
    local far,near=ARC.kFireRange-kMargin,ARC.kMinFireRange+kMargin
    local list,seen={},{}
    for dx=-radius,radius,kStep do
        for dz=-radius,radius,kStep do
            if dx*dx+dz*dz<=radius*radius then
                for _,dy in ipairs(levels) do
                    pay(1)
                    local query=centre+Vector(dx,dy,dz)
                    -- The query itself comes back when there is no mesh near it.
                    local point=Pathing.GetClosestPoint(query)
                    if point and point~=query and flat(point,query)<1.5 and math.abs(point.y-query.y)<2 then
                        local range=flat(point,hive)
                        local key=string.format("%.0f/%.0f/%.0f",point.x,point.y,point.z)
                        -- (With a short reach there is little ground to choose from: a metre to spare will do.)
                        local most=reach(point)
                        if not seen[key] and range>=near and range<=(most<ARC.kFireRange and most-1 or far) then
                            seen[key]=true
                            list[#list+1]={point=point,range=range,order=range}
                        end
                    end
                end
            end
        end
    end
    return list
end
-- For !sxset map.arcSpot (AdminSet.lua): what speaks against ARCs round that place, or nil and what he should know.
function M.spotProblem(at,radius)
    local hives,list,nearest={},{},nil
    for _,hive in ipairs(alive("Hive",kTeam2Index)) do
        hives[#hives+1]=hive:GetOrigin()
        nearest=math.min(nearest or 1000,flat(hives[#hives],at))
    end
    if #hives==0 then return nil,{"No hive stands now, so nobody checked whether one is in firing range."} end
    for _,hive in ipairs(hives) do
        -- At once, not spread over ticks: an admin asks for it once in a while.
        local work=coroutine.create(function() return ground(Vector(at.x,at.y+.5,at.z),radius,{0},hive) end)
        local ok,found
        repeat ok,found=coroutine.resume(work) until not ok or coroutine.status(work)=="dead"
        if not ok then error(found,0) end
        if #found>#list then list=found end
    end
    if #list==0 then
        return string.format("no ground within %.4g m of it is in firing range of a hive. The nearest one is %.0f m away, an ARC there hits from %.0f to %.0f m",
            radius,nearest,ARC.kMinFireRange,reach(at))
    end
    local spots={}
    for _,entry in ipairs(list) do
        local free=true
        for _,spot in ipairs(spots) do if (spot-entry.point):GetLength()<kSpacing then free=false break end end
        if free then spots[#spots+1]=entry.point end
    end
    if #spots<config.botArcSiegeCount then
        return nil,{string.format("There is room for %d of the %d ARCs in firing range. A larger radius may help: here 15.",#spots,config.botArcSiegeCount)}
    end
end
local function roomName(point)
    local room=GetLocationForPoint(point+Vector(0,.5,0))
    return room and room:GetName() or ""
end
local function planFor(id,hive,froms,wanted)
    local own=config.botArcSiegeSpot[Shared.GetMapName()]
    if own then
        local spots=pick(ground(Vector(own[1],own[2]+.5,own[3]),own[4] or 12,{0},hive),froms,wanted)
        if #spots>0 then return {hive=id,room=roomName(spots[1]),spots=spots,range=flat(spots[1],hive)} end
    end
    local all=ground(hive,ARC.kFireRange-kMargin,kLevels,hive)
    -- Rooms named as siege rooms first, the one reaching closest to the hive before the others.
    local rooms,order={},{}
    for _,entry in ipairs(all) do
        local name=roomName(entry.point)
        if SiegeXAlienBots.IsSiegeRoomName(name) then
            local room=rooms[name]
            if not room then
                room={name=name,range=entry.range,list={}}
                rooms[name]=room
                order[#order+1]=room
            end
            room.range=math.min(room.range,entry.range)
            room.list[#room.list+1]=entry
        end
    end
    table.sort(order,function(a,b) return a.range<b.range end)
    for _,room in ipairs(order) do
        local spots=pick(room.list,froms,wanted)
        if #spots>0 then return {hive=id,room=room.name,spots=spots,range=room.range} end
    end
    -- No such room: ground just behind a siege door.
    local doors={}
    for _,door in ientitylist(Shared.GetEntitiesWithClassname("FuncDoor")) do
        if tonumber(door.type)==kSiegeDoorType then doors[#doors+1]=Vector(door:GetOrigin()) end
    end
    table.sort(doors,function(a,b) return flat(a,hive)<flat(b,hive) end)
    for _,door in ipairs(doors) do
        local list={}
        for _,entry in ipairs(all) do
            entry.order=(entry.point-door):GetLength()
            if entry.order<=kDoorRange then list[#list+1]=entry end
        end
        local spots=pick(list,froms,wanted)
        if #spots>0 then return {hive=id,room=roomName(spots[1]),spots=spots,range=flat(spots[1],hive)} end
    end
end
local function search(arcs,hives,wanted)
    -- An ARC still inside its factory stands where no way leads out. Try several starts.
    local froms,targets={},{}
    local function start(pos)
        local floor=Pathing.GetClosestPoint(pos)
        if floor then froms[#froms+1]=floor end
    end
    for i=1,math.min(4,#arcs) do start(arcs[i]:GetOrigin()) end
    for i=1,4 do
        start(arcs[1]:GetOrigin()+Vector(math.cos(i*math.pi/2)*5,0,math.sin(i*math.pi/2)*5))
    end
    for _,hive in ipairs(hives) do
        targets[#targets+1]={id=hive:GetId(),pos=Vector(hive:GetOrigin())}
    end
    return coroutine.create(function()
        local best
        for _,target in ipairs(targets) do
            local plan=planFor(target.id,target.pos,froms,wanted)
            if plan and (not best or plan.range<best.range) then best=plan end
        end
        return best
    end)
end

local function planHive(plan)
    local hive=plan and Shared.GetEntity(plan.hive)
    -- The id of a dead hive may belong to something else by now.
    return hive and hive:isa("Hive") and hive:GetIsAlive() and hive or nil
end
local function inRange(arc,hives,preferred)
    local found
    for _,hive in ipairs(hives) do
        local d=flat(hive:GetOrigin(),arc:GetOrigin())
        if d>=ARC.kMinFireRange and d<=reach(arc:GetOrigin()) then
            if hive==preferred then return hive end
            found=found or hive
        end
    end
    return found
end
local function seen(hive)
    return hive:GetIsSighted() or GetIsTargetDetected(hive)
end
local function scan(com,brain,hive,now)
    local pos=hive:GetOrigin()
    if now<(state.nextScan or 0) or #GetEntitiesForTeamWithinRange("Scan",kTeam1Index,pos,10)>0 then return end
    state.nextScan=now+4
    local trace=Shared.TraceRay(pos+Vector(0,10,0),pos-Vector(0,15,0),CollisionRep.Default,
        PhysicsMask.CystBuild,EntityFilterAllButIsa("TechPoint"))
    brain:ExecuteTechId(com,kTechId.Scan,pos,com,hive:GetId(),trace)
end
-- The next point of the map's way in (botArcSiegeVia) for this ARC, or nil when it is through or the
-- map has none. An ARC that stands still for 15 s on the way there gives the point up.
local function nextVia(track,pos,spot,now)
    local list=config.botArcSiegeVia and config.botArcSiegeVia[Shared.GetMapName()]
    if not list then return end
    if not track.viaSpot or (track.viaSpot-spot):GetLength()>1 then
        track.viaSpot,track.via=Vector(spot),1
        while list[track.via] and flat(pos,spot)<flat(Vector(unpack(list[track.via])),spot) do track.via=track.via+1 end
        if list[track.via] then log("one goes in by the map's own way first") end
    end
    while list[track.via] do
        local point=Vector(unpack(list[track.via]))
        if flat(pos,point)>kViaArrive and not (track.still and now-track.still>=15) then return point end
        track.via,track.still=track.via+1,nil
    end
end
local function command(com,brain,arc,spot,hives,target,now)
    local track=state.arcs[arc:GetId()] or {}
    state.arcs[arc:GetId()]=track
    local pos=arc:GetOrigin()
    local hive=inRange(arc,hives,target)
    if arc.deployMode==ARC.kDeployMode.Undeployed then
        if track.pos and (pos-track.pos):GetLength()<.2 then track.still=track.still or now
        else track.still=nil end
        track.pos=Vector(pos)
        local goal=nextVia(track,pos,spot,now) or spot
        local distance=flat(pos,goal)
        if goal~=spot then hive=nil end
        -- ARCs queue behind each other. One that stands still in range deploys where it is.
        -- Not a step short of it with the hive still out of reach.
        if (goal==spot and distance<=kArrive and (hive or reach(pos)>=ARC.kFireRange or track.still and now-track.still>=6)) or (hive and track.still and now-track.still>=6 and distance<=12) then
            brain:ExecuteTechId(com,kTechId.ARCDeploy,pos,arc)
            track.idle=nil
        else
            local order=arc:GetCurrentOrder()
            if not order or order:GetType()~=kTechId.Move or (order:GetLocation()-goal):GetLength()>=1 then
                arc:GiveOrder(kTechId.Move,nil,goal,nil,true,true)
            end
        end
    elseif arc.deployMode==ARC.kDeployMode.Deployed then
        if hive then
            track.idle=nil
            if seen(hive) then
                local order=arc:GetCurrentOrder()
                if not order or order:GetType()~=kTechId.Attack or order:GetParam()~=hive:GetId() then
                    arc:GiveOrder(kTechId.Attack,hive:GetId(),hive:GetOrigin(),nil,true,true)
                end
            end
            return hive
        end
        track.idle=track.idle or now
        -- Usually parked by a human who left the chair. Pack up at once the first time.
        if not track.moved or now-track.idle>=20 then
            brain:ExecuteTechId(com,kTechId.ARCUndeploy,pos,arc)
            track.idle,track.moved=nil,true
        end
    end
end
local function mobile(arc)
    return ARCSpec and ARCSpec.GetIsMobileARC and ARCSpec.GetIsMobileARC(arc)
end
local function siege(com,brain,now)
    local arcs={}
    for _,arc in ipairs(alive("ARC",kTeam1Index)) do
        if not mobile(arc) then arcs[#arcs+1]=arc end
    end
    local hives=alive("Hive",kTeam2Index)
    if #arcs==0 or #hives==0 then state.search=nil return end
    table.sort(arcs,function(a,b) return a:GetId()<b:GetId() end)
    local wanted=math.min(#arcs,kMaxSpots)
    local target=planHive(state.plan)
    if not state.search and now>=(state.nextPlan or 0)
        and (not target or state.plan.wanted<wanted) then
        state.search,state.searchFor=search(arcs,hives,wanted),wanted
    end
    if state.search then
        local ok,plan=coroutine.resume(state.search)
        if not ok then state.search=nil error(plan) end
        if coroutine.status(state.search)=="dead" then
            state.search,state.nextPlan=nil,now+kReplan
            if plan and planHive(plan) then
                plan.wanted=state.searchFor
                state.plan,state.lost=plan,false
                log(string.format("%d going to %s, %d spots, %.0f m from the hive",#arcs,plan.room,#plan.spots,plan.range))
            elseif target then
                state.plan.wanted=state.searchFor
            elseif not state.lost then
                state.lost=true
                log("found no siege room they can drive to, leaving them to the commander's own plan")
            end
            target=planHive(state.plan)
        end
    end
    if not target or now<(state.nextOrder or 0) then return end
    state.nextOrder=now+2
    local shelled
    for i,arc in ipairs(arcs) do
        shelled=command(com,brain,arc,state.plan.spots[(i-1)%#state.plan.spots+1],hives,target,now) or shelled
    end
    if shelled then
        local plan=rawget(_G,"MarineComPlan")
        plan=plan and plan.Get and plan.Get(com:GetTeam())
        if plan then plan.sieged=true end
        if not seen(shelled) then scan(com,brain,shelled,now) end
    end
end

-- TEH calls this every two seconds with every ARC. Before the siege doors open they wait in base.
local function takeOver(brain,now)
    local plan=rawget(_G,"MarineComPlan")
    if not plan then
        -- Without TEH the game's own commander looks after its ARCs every five seconds, by the time it noted here
        -- (SiegeHive in MarineCommanderBrain_Data.lua). It does not know siege doors and would drive off early.
        -- It is held back while SiegeX has the ARCs, and goes on by itself where SiegeX finds no way in.
        if not (state.lost and not planHive(state.plan)) then brain.timeLastSiegeManage=now end
        return true
    end
    if not plan.ManageSiegeARCs then return false end
    if not plan.sxArcs then
        local native=plan.ManageSiegeARCs
        plan.ManageSiegeARCs=function(brain,com,arcs,...)
            local current,_,rules=SiegeXMarineCommander()
            if current~=com or M.failed then return native(brain,com,arcs,...) end
            local left,open=schedule(rules)
            if not open then return end
            local list={}
            for _,arc in ipairs(arcs) do
                if mobile(arc) or (state and state.lost and not planHive(state.plan)) then list[#list+1]=arc end
            end
            if #list>0 then return native(brain,com,list,...) end
        end
        plan.sxArcs=true
    end
    return true
end

local function update(now)
    local com,brain,rules=SiegeXMarineCommander()
    if not com then state=nil return 1 end
    local start=rules:GetGameStartTime()
    if not state or state.round~=start then
        state={round=start,arcs={}}
        rememberSpecs()
    end
    local ours=takeOver(brain,now)
    buy(com,brain,now)
    local left,open=schedule(rules)
    if not open then state.opened=nil return 1 end
    state.opened=state.opened or now
    if not ours or now-state.opened<kSettle then return 1 end
    siege(com,brain,now)
    return state.search and .1 or 1
end

local nextUpdate,failures,round=0,0,nil
Event.Hook("UpdateServer",function()
    local now=Shared.GetTime()
    -- Faults count for one round.
    local current=SiegeXLifetime and SiegeXLifetime.round or 0
    if round~=current then
        round=current
        if failures>0 then nextUpdate,failures,M.failed=0,0,nil end
    end
    if now<nextUpdate then return end
    nextUpdate=now+1
    local ok,result=pcall(update,now)
    if ok then nextUpdate=now+result return end
    failures=failures+1
    -- After repeated faults the ARC handling of TEH or the game takes over for the round.
    M.failed=failures>=5
    nextUpdate=M.failed and math.huge or now+10
    Shared.Message("[SiegeX bots] ARCs: "..tostring(result))
end)
