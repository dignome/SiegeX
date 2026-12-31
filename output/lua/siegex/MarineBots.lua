-- SiegeX++ marine construction assignments, adapted for Build 347 and TEH.
-- Only the orders issued here may be cancelled by the dispatcher.
local config=kSiegeConfig
local function mapPlan()
    local map=Shared.GetMapName()
    if rawget(_G,"kSiegeMapHasBotLogic") or rawget(_G,"kSiegeMapHasMarinePlan")
        or rawget(_G,"SlopsiegeCommanderOpening") then return true end
    local plan=rawget(_G,"SlopsiegeSiegeCommander")
    if plan and (type(plan)~="table" or not plan.mapName or plan.mapName==map) then return true end
    for _,name in ipairs(config.botMarinePlanMaps or {}) do
        if name==map then return true end
    end
    return false
end

local function botCommander(rules)
    local team=rules:GetTeam1()
    local com=team and team:GetCommander()
    local owner=com and Server.GetOwner(com)
    if owner and owner:GetIsVirtual() and com:GetIsAlive() then return com end
end
local function practice(ent)
    return SiegeXPractice and SiegeXPractice.inside(ent)
end
local debugLog=SiegeXBotDebug
local function log(text)
    if debugLog then debugLog.note(1,text) end
    if config.botMarineLog then Shared.Message("[SiegeX bots] "..text) end
end
local function fieldBot(p)
    local owner=Server.GetOwner(p)
    return owner and owner:GetIsVirtual() and p:GetIsAlive() and p.GiveOrder
        and p.GetIsInCombat and not p:isa("Commander") and not practice(p)
end
-- TEH's Combat Engineers: the marines build with their own resources, the commander may only scan, beacon, place
-- sentries and run the ARCs. So nothing else is tried, nor a place looked for.
local function lockedOut(com,id)
    return com.GetIsCombatEngineersActionAllowed~=nil and not com:GetIsCombatEngineersActionAllowed(id)
end

local function issue(p,kind,id,point)
    if p:GiveOrder(kind,id,point,nil,true,true)==kTechId.None then return end
    local order=p:GetCurrentOrder()
    if not order or order:GetType()~=kind or order:GetParam()~=id then return end
    -- Discard a stale exploration goal once, leaving the action layer free to fight.
    local bot=p:GetControllingBot()
    local brain=bot and bot.brain
    if brain and brain.goalAction then
        brain.lastGoalActionType=brain.goalAction.name
        brain.goalAction=nil
    end
    return order
end

-- Both stock 347 and TEH evaluate FollowOrders first. TEH may already wrap
-- this evaluator to prioritise human orders. Keep its result and handlers.
local function preferBuildOrders()
    local goals=kMarineBrainObjectiveActions
    if not goals or goals.sxBuild or not goals[1] then return end
    local follow=goals[1]
    goals[1]=function(bot,brain,marine,...)
        local action=follow(bot,brain,marine,...)
        if marine and marine.sxBuild and action and action.name=="FollowOrders"
            and action.order and rawequal(action.order,marine.sxBuild) then
            action.weight=math.max(action.weight or 0,10000)
            local perform=action.perform
            action.perform=function(move,b,br,p,current)
                local result=perform(move,b,br,p,current)
                if p.sxApproach and rawequal(p.sxBuild,current.order)
                    and rawequal(p:GetCurrentOrder(),current.order) and not p:GetIsInCombat()
                    and Shared.GetTime()<p.sxApproachUntil then
                    b:GetMotion():SetDesiredMoveTarget(p.sxApproach)
                    b:GetMotion():SetDesiredViewTarget(p.sxAim)
                end
                return result
            end
        end
        return action
    end
    goals.sxBuild=true
end

local priority={
    InfantryPortal=1, CommandStation=1, PowerPoint=2, PhaseGate=2, Extractor=2,
    Armory=3, AdvancedArmory=3, ArmsLab=3, Observatory=3,
    RoboticsFactory=4, SentryBattery=4, Sentry=5, PrototypeLab=5
}
-- Until the front doors open, extractors and power nodes outside the base wait for the base
-- structures, which lead to the phase gates. Everything else goes by its class. MACs keep the
-- plain order, so they start on the outer nodes while the marines build the base.
local function rankOf(ent,home,outpost,open)
    local class=ent:GetClassName()
    if class=="PrototypeLab" and SiegeXFastLabs and SiegeXFastLabs.active() then return 3 end
    -- The first Robotics Factory comes before everything but the front gate: its MACs then do the building.
    if class=="RoboticsFactory" and config.botMarineMAC and home and (ent:GetOrigin()-home):GetLength()<=35 then
        local works=false
        for _,factory in ipairs(GetEntitiesForTeam("RoboticsFactory",kTeam1Index)) do
            works=works or factory:GetIsAlive() and factory:GetIsBuilt() and not practice(factory)
        end
        if not works then return .5 end
    end
    if not open and home and (class=="Extractor" or class=="PowerPoint") then
        local pos=ent:GetOrigin()
        if (pos-home):GetLength()>35 and not (class=="PowerPoint" and outpost and (pos-outpost):GetLength()<25) then return 4 end
    end
    return priority[class] or 6
end
local function DistanceXZ(a, b)
    local dx, dz = a.x - b.x, a.z - b.z
    return math.sqrt(dx * dx + dz * dz)
end
-- The length of the way from one point to the other, or nil if there is none.
local function GetWayLength(from, to)
    local points = PointArray()
    if not Pathing.GetPathPoints(from, to, points) then
        return nil
    end
    local count = #points
    if count == 0 then
        return DistanceXZ(from, to) < 1.5 and 0 or nil
    end
    -- With no way from there, the game answers with one from another floor.
    local rise=math.abs(points[1].y-1-from.y)
    if rise>1.7 and DistanceXZ(points[1],from)<rise*1.5 then return nil end
    -- A way that cannot be completed ends short of the goal.
    if DistanceXZ(points[count], to) > 1.5 or math.abs(points[count].y - to.y) > 2 then
        return nil
    end
    local length = (points[1] - from):GetLength()
    for index = 2, count do
        length = length + (points[index] - points[index - 1]):GetLength()
    end
    return length
end
-- Check the usable perimeter, since a large structure may obstruct its own centre.
local remaining,routeEpoch=0,0
-- Also cover placements requested by TEH outside our builder dispatcher.
local probeAt,probes
local function frontProbe()
    local now=Shared.GetTime()
    if not probeAt or now<probeAt or now-probeAt>=.1 then probeAt,probes=now,10 end
    if probes==0 then return false end
    probes=probes-1
    return true
end
local function approach(from,pos,limited)
    local angle=math.atan2(from.z-pos.z,from.x-pos.x)
    for i=0,3 do
        local a=angle+i*math.pi/2
        local probe=pos+Vector(1.4*math.cos(a),.5,1.4*math.sin(a))
        local floor=Pathing.GetClosestPoint(probe)
        if floor and floor~=probe and (floor-pos):GetLength()<2.4 then
            if limited then
                if remaining<=0 then return nil,nil,true end
                remaining=remaining-1
            elseif limited~=false and not frontProbe() then return nil,nil,true end
            local length=GetWayLength(from,floor)
            if length then return length,floor end
        end
    end
end
-- TEH's structures are holes in the pathing mesh. The floor right at the Command Station can be a
-- sliver between them with no way out, so a start some metres off is kept once one has a way.
local homeStart
local function homeFloor(home)
    return homeStart or Pathing.GetClosestPoint(home) or home
end
local function findHomeStart(home,goal)
    if homeStart then return true end
    local starts={Pathing.GetClosestPoint(home)}
    for _,radius in ipairs({6,9}) do
        for i=0,3 do
            local a=i*math.pi/2
            local query=home+Vector(math.cos(a)*radius,.5,math.sin(a)*radius)
            local floor=Pathing.GetClosestPoint(query)
            if floor and floor~=query and math.abs(floor.y-home.y)<2 then starts[#starts+1]=floor end
        end
    end
    for _,floor in ipairs(starts) do
        if not frontProbe() then return false end
        if GetWayLength(floor,goal) then homeStart=floor return true end
    end
    return false
end
-- From the base, or from where the marines are: they get out where no path leads (a drop, a ladder, past an
-- Extractor), and while the front doors are shut all of them are on their own side.
local function wayFromTeam(home,pos,limited)
    findHomeStart(home,pos)
    local length,floor=approach(homeFloor(home),pos,limited)
    if length then return length,floor end
    local out={}
    for _,p in ipairs(GetEntitiesForTeam("Marine",kTeam1Index)) do
        if p:GetIsAlive() and not practice(p) then out[#out+1]={p=p,d=(p:GetOrigin()-pos):GetLength()} end
    end
    table.sort(out,function(a,b)return a.d<b.d end)
    for i=1,math.min(3,#out) do
        length,floor=approach(out[i].p:GetOrigin(),pos,limited)
        if length then return length+(out[i].p:GetOrigin()-home):GetLength(),floor end
    end
end
-- A deferred query is not a failed route. Never penalize a builder or recycle
-- a structure because the dispatchers ran out of path queries.
local function workRoute(worker,ent,from,now)
    if worker.sxEpoch~=routeEpoch then
        worker.sxEpoch=routeEpoch
        worker.sxRoutes=setmetatable({},{__mode="k"})
    end
    local pos=ent:GetOrigin()
    local cached=worker.sxRoutes[ent]
    if cached and now<cached.untilTime and (from-cached.start):GetLength()<1.5
        and (pos-cached.goal):GetLength()<.75 then return cached.length,cached.floor,false,true end
    if remaining<4 then return nil,nil,true end
    local length,floor=approach(from,pos,true)
    -- Not by a plain walk, but by a ladder, a drop or past a building.
    if not length and worker.isa and worker:isa("Marine") and SiegeXFieldBots and SiegeXFieldBots.goes then
        local goes=SiegeXFieldBots.goes(worker,pos)
        if goes==nil then return nil end
        if goes then length,floor=(pos-from):GetLength()*1.5+5,pos end
    end
    -- Shut in on foot, but a MAC flies.
    if not length and worker.isa and worker:isa("MAC") and SiegeXFieldBots and SiegeXFieldBots.macWay then
        length=SiegeXFieldBots.macWay(worker,pos)
        floor=length and pos or nil
    end
    worker.sxRoutes[ent]={start=from,goal=pos,length=length,floor=floor,untilTime=now+(length and 2 or 8)}
    return length,floor
end
-- A marine at the front is one step from the base through the Phase Gates, however long the way on foot: on sg_undermine it
-- is over botMarineBuildRange, so nobody went back to the two Prototype Labs and they took 71 and 133 seconds (2026-12-30).
-- The length of that way, or nil. The bots take the gates by themselves.
local kGateNear=30          -- metres from the gate he starts at, and from the other one to the building
local function throughGates(worker,from,pos)
    if not worker.isa or not worker:isa("Marine") then return end
    local best
    for _,gate in ipairs(GetEntitiesForTeam("PhaseGate",kTeam1Index)) do
        local there=gate.linked and gate:GetIsAlive() and gate.destinationEndpoint
        if there then
            local a,b=(gate:GetOrigin()-from):GetLength(),(pos-there):GetLength()
            if a<=kGateNear and b<=kGateNear and math.abs(pos.y-there.y)<6 and (not best or a+b<best) then best=a+b end
        end
    end
    return best and best*1.5
end
-- TEH destroys the power nodes of random rooms whenever a round resets. A destroyed node still
-- counts as built, but it is dead, takes no Construct order and has to be repaired with a Weld order
-- (marines need no welder for it).
local function broken(ent)
    return ent:isa("PowerPoint") and ent.GetIsDisabled~=nil and ent:GetIsDisabled()
end
local function canWork(ent,worker)
    if broken(ent) then return ent:GetCanBeWelded(worker) end
    return ent:GetCanConstruct(worker)
end
local function progressOf(ent)
    if broken(ent) then return ent:GetHealthScalar() end
    return ent:GetBuiltFraction()
end
-- In Combat Engineers whoever builds pays, from his own resources. TEH leaves a bot with fewer than 2 out of it for a
-- minute (Bots/MarineBotOrders.lua); an order from here would only hold him at the building.
local kPayLeast,kPayRest=2,60
local function canPay(ent,p,now)
    if not ent.ceIsCombatEngineersStructure or ent:GetIsBuilt() then return true end
    if GetCombatEngineersStructureCurrentCost and (ent.ceResSpent or 0)>=GetCombatEngineersStructureCurrentCost(ent) then return true end
    local bot=p:GetControllingBot()
    local brain=bot and bot.brain
    if brain and now<(brain.tehCENoResUntil or 0) then return false end
    if p:GetResources()>=kPayLeast then return true end
    if brain then brain.tehCENoResUntil=now+kPayRest end
    return false
end
local function workOrder(ent) return broken(ent) and kTechId.Weld or kTechId.Construct end
local function needsWork(ent,now)
    if broken(ent) then
        return now>=(ent.sxSkip or 0) and not practice(ent) and not ent:GetRecentlyDestroyed()
            and ent:HasUnbuiltConsumerRequiringPower()
    end
    if ent:GetIsBuilt() or (ent.GetIsAlive and not ent:GetIsAlive()) or practice(ent)
        or now<(ent.sxSkip or 0) or (ent.GetRecycleActive and ent:GetRecycleActive()) or (ent.GetIsRecycling and ent:GetIsRecycling()) then return false end
    if ent:isa("PowerPoint") then
        return ent:GetIsSocketed() and ent:HasUnbuiltConsumerRequiringPower()
    end
    return true
end
-- Does the use trace from this eye meet the building within reach? Measured to the first solid surface, not the path
-- distance to the origin. Second: what is in the way.
local function reaches(p,ent,eye,aim)
    local hit=Shared.TraceRay(eye,aim,CollisionRep.Damage,
        PhysicsMask.AllButPCsAndRagdollsAndBabblers or PhysicsMask.AllButPCsAndRagdolls,
        EntityFilterOneAndIsa(p,"Weapon"))
    if hit.entity~=ent then return false,hit.entity end
    local delta=hit.endPoint-eye
    local reach=ent.GetUseMaxRange and ent:GetUseMaxRange(p)
    return (reach and delta:GetLength()<=reach) or (not reach and
        ((delta.y<0 and -delta.y<=2.2 and delta:GetLengthXZ()<=kPlayerUseRange)
        or delta:GetLength()<=kPlayerUseRange))
end
-- A place round the building from which the trace meets it, the nearest he can walk to that he has not tried yet.
local kStandSides=12
local function standFor(p,ent,aim)
    local from,pos=p:GetOrigin(),ent:GetOrigin()
    local up=p:GetEyePos().y-from.y
    local size=LookupTechData(ent:GetTechId(),kTechDataObstacleRadius,1) or 1
    ent.sxTried=ent.sxTried or {}
    local tried=ent.sxTried[p:GetId()] or {}
    ent.sxTried[p:GetId()]=tried
    local list={}
    for ring=1,2 do
        for i=0,kStandSides-1 do
            local key=ring*100+i
            local a=i*2*math.pi/kStandSides
            local at=pos+Vector(math.cos(a)*(size+ring*.5),.5,math.sin(a)*(size+ring*.5))
            if not tried[key] then list[#list+1]={at=at,key=key,d=(at-from):GetLength()} end
        end
    end
    if #list==0 then ent.sxTried[p:GetId()]=nil return end
    table.sort(list,function(a,b) return a.d<b.d end)
    for _,stand in ipairs(list) do
        local floor=Pathing.GetClosestPoint(stand.at)
        if floor and (floor-stand.at):GetLengthXZ()<.35 and math.abs(floor.y-pos.y)<1.2 and reaches(p,ent,floor+Vector(0,up,0),aim) then
            if remaining<=0 then return end
            remaining=remaining-1
            tried[stand.key]=true
            if GetWayLength(from,floor) then return floor end
        else tried[stand.key]=true end
    end
end
-- Helps a builder who gets nowhere. TEH's bots take a building for in clear view when another one of their own team is in
-- front of it: two of them stood behind the starting Shield Generator and used that, and the Observatory stayed at
-- nothing all round, and with it Phase Tech, the gates and the front (sg_descent, 2026-12-30). True when he has built.
local kFarHelp,kFarReach=12,3.5     -- seconds without any progress, and metres, for the last resort
-- Is nothing but the marines' own buildings between him and it? Never through a wall or a shut door.
local function onlyOwnBetween(p,ent,eye,aim)
    local weapon,team=EntityFilterOneAndIsa(p,"Weapon"),p:GetTeamNumber()
    local hit=Shared.TraceRay(eye,aim,CollisionRep.Damage,
        PhysicsMask.AllButPCsAndRagdollsAndBabblers or PhysicsMask.AllButPCsAndRagdolls,function(test)
            if test==nil or test==ent then return false end
            return test==p or weapon(test) or HasMixin(test,"Construct") and test:GetTeamNumber()==team
        end)
    return hit.entity==ent or hit.fraction==1
end
local function recoverBuild(p,ent,elapsed,now)
    if p:GetIsInCombat() or not canWork(ent,p) then return end
    local eye=p:GetEyePos()
    local aim=ent:GetEngagementPoint()
    if (aim-eye):GetLength()>6 then return end
    local meets,other=reaches(p,ent,eye,aim)
    local from,pos=p:GetOrigin(),ent:GetOrigin()
    -- No place to stand was any good, and he is right beside it: better so than a base that is never finished.
    local far=not meets and elapsed>=kFarHelp and (from-pos):GetLengthXZ()<=kFarReach and math.abs(from.y-pos.y)<1.5
        and onlyOwnBetween(p,ent,eye,aim)
    if far and not ent.sxFarNote then
        ent.sxFarNote=true
        log(string.format("%s cannot get at the %s from %.1f %.1f %.1f%s; builds it from there",p:GetName(),ent:GetClassName(),from.x,from.y,from.z,
            other and other.GetClassName and ", a "..other:GetClassName().." is in the way" or ""))
    end
    if meets or far then
        p.sxApproach=nil
        if broken(ent) then ent:OnWeld(p,1) else ent:Construct(1,p) end
        return true
    end
    if elapsed>=2 and now>=(p.sxApproachUntil or 0) then
        local stand=standFor(p,ent,aim)
        if stand then p.sxApproach,p.sxAim,p.sxApproachUntil=stand,aim,now+4 end
    end
end

local function builders(rules,now)
    preferBuildOrders()
    local marines=GetEntitiesForTeam("Marine",kTeam1Index)
    local any=false
    for _,p in ipairs(marines) do
        if fieldBot(p) then any=true break end
    end
    if not any then return end
    local free,jobs,byId={},{},{}
    local count,busy=0,0
    local outpost=SiegeXMarineFrontSpot()
    local base=rules:GetTeam1().startTechPoint
    base=base and base:GetOrigin()
    local doors=SiegeXBotPhase(rules)
    local structures=GetEntitiesWithMixinForTeam("Construct",kTeam1Index)
    local function isGate(ent)
        return outpost and ent:isa("PhaseGate") and (ent:GetOrigin()-outpost):GetLength()<14
    end
    -- The power node at the front comes early only once the front gate is there to be powered.
    local powered
    for _,ent in ipairs(structures) do
        if isGate(ent) then powered=outpost break end
    end
    for _,ent in ipairs(structures) do
        if needsWork(ent,now) then
            -- The front gate has to stand before the doors open, so it comes before other work.
            local gate=isGate(ent)
            local repair=broken(ent)
            if repair and not ent.sxBrokenNote then
                log("Power node #"..ent:GetId().." at "..tostring(ent:GetOrigin()).." is destroyed and has to be repaired")
            end
            ent.sxBrokenNote=repair or nil
            local job={ent=ent,id=ent:GetId(),gate=gate,repair=repair,priority=gate and 0 or rankOf(ent,base,powered,doors),
                fraction=progressOf(ent),assigned=0,ours={}}
            jobs[#jobs+1]=job
            byId[job.id]=job
        end
    end
    for _,p in ipairs(marines) do
        if fieldBot(p) then
            count=count+1
            local order=p:GetCurrentOrder()
            local ours=order and rawequal(order,p.sxBuild)
            if not ours then p.sxBuild,p.sxApproach=nil,nil end
            if order and (order:GetType()==kTechId.Construct or order:GetType()==kTechId.Weld) then
                local job=byId[order:GetParam()]
                if job and order:GetType()==workOrder(job.ent) and (not ours or canPay(job.ent,p,now)) then
                    job.assigned=job.assigned+1
                    busy=busy+1
                    if ours then job.ours[#job.ours+1]=p end
                elseif ours then
                    p:ClearCurrentOrder()
                    p.sxBuild=nil
                end
            elseif (not order or order:GetType()==kTechId.AutoConstruct or rawequal(order,p.sxRally))
                and not p:GetIsInCombat() and p:GetNumOrders()<=1 then
                free[#free+1]=p
            end
        end
    end
    table.sort(jobs,function(a,b)
        if a.priority~=b.priority then return a.priority<b.priority end
        if a.fraction~=b.fraction then return a.fraction>b.fraction end
        return a.id<b.id
    end)
    local open,siege,sudden=SiegeXBotPhase(rules)
    local limit=(open or siege) and math.max(1,math.ceil(count*.5)) or count
    local probes=10
    local com=botCommander(rules)
    for _,job in ipairs(jobs) do
        local ent=job.ent
        local pos=ent:GetOrigin()
        -- Nobody but the help here has built since: go on with it at once, or it is a second's work every two.
        local help=ent.sxHelp
        if help and (help.fraction~=job.fraction or #job.ours==0) then ent.sxHelp,help=nil,nil end
        local function assist(elapsed)
            for _,p in ipairs(job.ours) do
                if recoverBuild(p,ent,elapsed,now) then
                    ent.sxHelp={fraction=progressOf(ent),elapsed=elapsed}
                    return
                end
            end
            ent.sxHelp=nil
        end
        if #job.ours==0 or not ent.sxSince or ent.sxProgress~=job.fraction then
            ent.sxProgress,ent.sxSince=job.fraction,now
            if help then assist(help.elapsed) end
        elseif now-ent.sxSince>=config.botMarineBuildGiveUp then
            ent.sxFailed=ent.sxFailed or {}
            for _,p in ipairs(job.ours) do
                ent.sxFailed[p:GetId()]=now+30
                p:ClearCurrentOrder()
                p.sxBuild,p.sxApproach=nil,nil
            end
            ent.sxSkip,ent.sxSince=now+6,now
            busy=busy-#job.ours
            log("No progress on "..ent:GetClassName()..", releasing builders")
        elseif now-ent.sxSince>=2 then
            assist(now-ent.sxSince)
        end
        local wanted=job.gate and math.max(config.botMarineGateBuilders or 3,config.botMarineBuilders)
            or (job.priority>5 or ent:isa("Extractor")) and 1 or config.botMarineBuilders
        while busy<limit and job.assigned<wanted and #free>0 and now>=(ent.sxSkip or 0) and (job.repair or not ent:GetIsBuilt()) do
            local best,distance,goal=nil,config.botMarineBuildRange,nil
            local first=ent.sxBuilderCursor or 1
            for offset=0,#free-1 do
                local i=(first+offset-1)%#free+1
                local p=free[i]
                local id=p:GetId()
                local from=p:GetOrigin()
                local gates=not job.gate and throughGates(p,from,pos)
                if (gates or (from-pos):GetLength()<=distance) and canWork(ent,p) and canPay(ent,p,now)
                    and not (SiegeXMarineGuard and SiegeXMarineGuard.keeps(p,pos))
                    and now>=(ent.sxFailed and ent.sxFailed[id] or 0) then
                    if probes==0 then ent.sxBuilderCursor=i break end
                    local length,floor,deferred,cached=workRoute(p,ent,from,now)
                    if deferred then ent.sxBuilderCursor=i break end
                    if not cached then probes=probes-1 end
                    if gates and (not length or length>gates) then length,floor=gates,nil end
                    if length and length<=distance then
                        best,distance,goal=i,length,floor
                    end
                end
            end
            if not best then break end
            ent.sxBuilderCursor=nil
            local p=table.remove(free,best)
            p.sxBuild=issue(p,workOrder(ent),job.id,pos)
            if p.sxBuild then
                p.sxApproach,p.sxAim,p.sxApproachUntil=goal,ent:GetEngagementPoint(),now+3
                p.sxRally=nil
                busy,job.assigned=busy+1,job.assigned+1
                log(string.format("%s assigned to %s%s #%d at %s",p:GetName(),job.repair and "repair " or "",ent:GetClassName(),job.id,tostring(pos)))
            end
        end
        -- Only retry an untouched SiegeX blueprint owned by this commander.
        -- Recheck the path from base over time. Never scrap a human or TEH placement.
        if remaining>=4 and com and ent.sxOwner==com and job.assigned==0 and job.fraction==0 and not sudden
            and now>=(ent.sxProbeAt or 0) and ent.GetCanRecycle and ent:GetCanRecycle() then
            ent.sxProbeAt=now+15
            local home=rules:GetTeam1().startTechPoint
            if not home or wayFromTeam(home:GetOrigin(),pos,true)
                or #GetEntitiesForTeamWithinRange("Marine",kTeam1Index,pos,8)>0 then
                ent.sxUnreachable=nil
            else
                ent.sxUnreachable=ent.sxUnreachable or now
                if now-ent.sxUnreachable>=90 then
                    for _,bot in ipairs(gCommanderBots or {}) do
                        if bot:GetPlayer()==com and bot.brain then
                            if bot.brain:ExecuteTechId(com,kTechId.Recycle,pos,ent) then
                                log("Recycling unreachable "..ent:GetClassName())
                            end
                            ent.sxUnreachable=nil
                            break
                        end
                    end
                end
            end
        end
    end
end

local kRadii = { 9, 13 }
local kAngles = 12
local kLevels = { 0.5, -1, 2 }
local spot,search,spotRetryAt,spotMissNoted
local gunSpot           -- where the battery goes when not round the front position itself
local lastBought,failures={},{}
-- SiegeX++ search, one front door per pass. Start on the marine side.
local function StepSearch(station,fixed)
    if not search then
        local doors = { }
        for _, door in ientitylist(Shared.GetEntitiesWithClassname("FuncDoor")) do
            if (tonumber(door.type) or kFrontDoorType) == kFrontDoorType then
                doors[#doors + 1] = door
            end
        end
        -- Where the way is measured from. The floor right at the Command Station can be shut in
        -- by the structures around it, so the floor some metres off it and where the team's
        -- marines stand are tried as well; the first one a way is found from is kept.
        local origin = station:GetOrigin()
        local froms = { Pathing.GetClosestPoint(origin) }
        for _, marine in ipairs(GetEntitiesForTeam("Marine", station:GetTeamNumber())) do
            if marine:GetIsAlive() and not practice(marine) and DistanceXZ(origin,marine:GetOrigin())<20 and #froms < 5 then
                froms[#froms + 1] = Pathing.GetClosestPoint(marine:GetOrigin())
            end
        end
        for step = 1, 4 do
            local angle = step * math.pi / 2
            froms[#froms + 1] = Pathing.GetClosestPoint(Vector(origin.x + math.cos(angle) * 8, origin.y, origin.z + math.sin(angle) * 8))
        end
        if fixed then
            local target=Vector(fixed[1],fixed[2],fixed[3])
            -- Probe above the floor. Pathing echoes the query if it finds no mesh.
            local query=target+Vector(0,.6,0)
            local ground=Pathing.GetClosestPoint(query)
            local room=ground and ground~=query and (ground-target):GetLength()<2 and GetLocationForPoint(ground)
            -- A place from the server's SiegeX.json has no room name to check against: the room it lies in counts.
            if fixed.server then fixed.room=room and room:GetName() or "the server's position" end
            if room and room:GetName()==fixed.room and GetPowerPointForLocation(fixed.room) then
                for _,from in ipairs(froms) do
                    if not frontProbe() then return end
                    if GetWayLength(from,ground) then
                        spot,gunSpot=ground,nil
                        local at=fixed.guns and Vector(fixed.guns[1],fixed.guns[2]+.6,fixed.guns[3])
                        local floor=at and Pathing.GetClosestPoint(at)
                        if floor and floor~=at and (floor-at):GetLength()<2 and GetLocationForPoint(floor)==room and GetWayLength(ground,floor) then gunSpot=floor end
                        log("Using "..fixed.room.." forward position on "..Shared.GetMapName())
                        return
                    end
                end
            end
            log("Cannot use "..fixed.room.." on "..Shared.GetMapName()..", searching front doors")
        end
        search = { doors = doors, index = 1, froms = froms, tries = 0 }
    end
    local door=search.doors[search.index]
    if door then
        local centre=door.GetDoorCentre and door:GetDoorCentre() or door:GetOrigin()
        centre=Vector(centre.x,door:GetOrigin().y,centre.z)
        -- Resume at the same sample and start point when the probe budget runs out.
        for n=search.sample or 0,#kRadii*kAngles-1 do
            local radius=kRadii[1+math.floor(n/kAngles)]
            local angle=(n%kAngles+1)*math.pi*2/kAngles
            for _,dy in ipairs(kLevels) do
                local query=Vector(centre.x+math.cos(angle)*radius,centre.y+dy,centre.z+math.sin(angle)*radius)
                local point=Pathing.GetClosestPoint(query)
                local close=point and point~=query and DistanceXZ(point,query)<1.5 and math.abs(point.y-query.y)<2
                local room=close and GetLocationForPoint(point)
                if room and GetPowerPointForLocation(room:GetName()) then
                    local length
                    if search.from then
                        if not frontProbe() then search.sample=n return end
                        length=GetWayLength(search.from,point)
                    else
                        for j=search.start or 1,#search.froms do
                            if search.tries>=40 then break end
                            if not frontProbe() then search.sample,search.start=n,j return end
                            search.tries=search.tries+1
                            length=GetWayLength(search.froms[j],point)
                            if length then search.from=search.froms[j] break end
                        end
                    end
                    if length and (not search.bestLength or length<search.bestLength) then
                        search.best,search.bestLength=point,length
                    end
                    break
                end
            end
            search.start=nil
        end
        search.index,search.sample,search.tries=search.index+1,nil,0
    end
    if search.index > #search.doors then
        spot = search.best or false
        if spot then
            log(string.format("picked the forward position at %.1f %.1f %.1f (%s), %.0f m from the Command Station",
                spot.x, spot.y, spot.z, tostring(GetLocationForPoint and GetLocationForPoint(spot) and GetLocationForPoint(spot):GetName() or "no room"), search.bestLength))
        else
            -- The way out of the base may only be shut for now (a structure in the way): looked
            -- for again later.
            spotRetryAt = Shared.GetTime() + 20
            if not spotMissNoted then
                spotMissNoted = true
                log("found no ground by a front door that the marines can walk to; it is looked for again every 20 seconds")
            end
        end
        search = nil
    end
end

-- Keep live team structures separate from the practice armory and prototype labs.
local function nearest(class,origin,radius,built)
    local found
    for _,ent in ipairs(GetEntitiesForTeam(class,kTeam1Index)) do
        if ent:GetIsAlive() and not practice(ent) and (not built or ent:GetIsBuilt()) then
            local d=(ent:GetOrigin()-origin):GetLength()
            if d<radius then found,radius=ent,d end
        end
    end
    return found
end

local function held(team)
    local function count(number)
        local n=0
        for _,p in ipairs(GetEntitiesForTeamWithinRange("Player",number,spot,15)) do
            if p:GetIsAlive() and not p:isa("Commander") and not practice(p) then n=n+1 end
        end
        return n
    end
    local enemies=count(GetEnemyTeamNumber(team))
    local allies=count(team)
    return enemies==0 or allies>enemies,allies>0
end

local function rally(goal)
    for _,class in ipairs({"Marine","Exo"}) do
        for _,p in ipairs(GetEntitiesForTeam(class,kTeam1Index)) do
            if fieldBot(p) then
                local order=p:GetCurrentOrder()
                local distance=goal and (p:GetOrigin()-goal):GetLength()
                if p.sxRally then
                    if not rawequal(order,p.sxRally) then
                        p.sxRally=nil
                    elseif not goal or distance<10 or (goal-order:GetLocation()):GetLength()>5 then
                        p:ClearCurrentOrder()
                        p.sxRally=nil
                    end
                elseif goal and not order and distance>30 and not p:GetIsInCombat() then
                    p.sxRally=issue(p,kTechId.Move,Entity.invalidId,goal)
                end
            end
        end
    end
end

-- Supply. A MAC and most structures use some, and the team has a limit. Whatever is bought first
-- can lock out the forward gate, so its share is kept free until it stands.
local function supplyLeft()
    if not rawget(_G,"GetSupplyUsedByTeam") or not rawget(_G,"GetMaxSupplyForTeam") then return math.huge end
    return GetMaxSupplyForTeam(kTeam1Index)-GetSupplyUsedByTeam(kTeam1Index)
end
local function supplyOf(id) return LookupTechData(id,kTechDataSupply,0) or 0 end
-- What the plan still needs: the way to phase gates in base, then the front gate and armory.
local function supplyPlan(home)
    local list={}
    if not config.botMarineFront or spot==false or not home then return list end
    local _,siege,sudden=SiegeXBotPhase(GetGamerules())
    if siege or sudden then return list end
    if not nearest("Armory",home,18) then list[#list+1]={id=kTechId.Armory} end
    if not nearest("Observatory",home,math.huge) then list[#list+1]={id=kTechId.Observatory} end
    if not nearest("PhaseGate",home,18) then list[#list+1]={id=kTechId.PhaseGate} end
    if not spot or not nearest("PhaseGate",spot,14) then list[#list+1]={id=kTechId.PhaseGate,front=true} end
    if not spot or not nearest("Armory",spot,14) then list[#list+1]={id=kTechId.Armory,front=true} end
    return list
end
local function supplyAllows(id,pos,home)
    local need=supplyOf(id)
    if need<=0 then return true end
    local kept=0
    for _,item in ipairs(supplyPlan(home)) do
        if item.id==id and pos and (not item.front or (spot and (pos-spot):GetLength()<=14)) then return true end
        kept=kept+supplyOf(item.id)
    end
    return supplyLeft()>=need+kept
end

-- Like CommanderBrain:ExecuteTechId, with explicit orientation for sentries.
-- BuildingMixin checks legality and the commander charges the team on success.
local function execute(com,node,host,pos,yaw)
    local id=node:GetTechId()
    if lockedOut(com,id) then return false end
    local allowed,afford=host:GetTechAllowed(id,node,com)
    if not allowed or not afford then
        if debugLog then debugLog.purchase(1,id,false,pos,supplyLeft()<supplyOf(id) and "no supply left" or not allowed and "not allowed now" or "too expensive") end
        return false
    end
    local previous=com.isBotRequestedAction
    com.isBotRequestedAction=true
    local ok,result=pcall(com.ProcessTechTreeActionForEntity,com,node,pos,Vector(0,1,0),true,yaw,host)
    com.isBotRequestedAction=previous
    if not ok then error(result) end
    if debugLog then debugLog.purchase(1,id,result,pos,"position refused") end
    if SiegeXSpotOrdered and (result or supplyLeft()>=supplyOf(id)) then SiegeXSpotOrdered(id,pos,result) end
    if result then
        local cooldown=LookupTechData(id,kTechDataCooldown,0)
        if cooldown>0 then com:SetTechCooldown(id,cooldown,Shared.GetTime()) end
        log("Commander ordered "..EnumToString(kTechId,id).." at "..tostring(pos))
    end
    return result
end

-- The front doors round pos, nearest first. Vent covers often open with the front doors and can be
-- nearer, even behind the position, so anything far smaller than the largest one is left out. Only doors
-- about as near as the nearest are compared: a huge gate across the map says nothing about these.
local function frontDoors(pos)
    local doors,near={}
    for _,door in ientitylist(Shared.GetEntitiesWithClassname("FuncDoor")) do
        if (tonumber(door.type) or kFrontDoorType)==kFrontDoorType then
            local half=door.GetScaledModelExtents and door:GetScaledModelExtents()
            local size=half and math.max(math.abs(half.x),math.abs(half.z))*math.abs(half.y) or 0
            local center=door.GetDoorCentre and door:GetDoorCentre() or door:GetOrigin()
            local d=DistanceXZ(center,pos)
            -- Where it is when shut: an open one is up in the ceiling or in the wall, out of its room.
            local rest=door.waypoint and door.waypoint.close and door.waypoint.close.position
            doors[#doors+1]={center=center,size=size,d=d,shut=rest and center+(rest-door:GetOrigin()) or center}
            near=math.min(near or d,d)
        end
    end
    local largest,list=0,{}
    for _,door in ipairs(doors) do
        if door.d<=near+30 then largest=math.max(largest,door.size) end
    end
    for _,door in ipairs(doors) do
        if door.d<=near+30 and door.size>=largest*.4 then list[#list+1]=door end
    end
    table.sort(list,function(a,b) return a.d<b.d end)
    return list
end
local function nearestDoor(pos)
    local door=frontDoors(pos)[1]
    return door and door.center
end
-- Where a sentry at pos looks. With two doors about as far from the front position, the one that
-- fewer sentries face yet. The leaves of one door count as one. with: only doors it says yes to.
local function sentryDoor(front,pos,with)
    local best,least,dist
    local seen={}
    for _,door in ipairs(frontDoors(front)) do
        local center=door.center
        local other=(not with or with(door)) and door.d<=(seen[1] and seen[1].d or door.d)+6
        for _,s in ipairs(seen) do other=other and DistanceXZ(s.center,center)>8 end
        if other then
            seen[#seen+1]=door
            local n=0
            for _,sentry in ipairs(GetEntitiesForTeamWithinRange("Sentry",kTeam1Index,front,20)) do
                local at,yaw=sentry:GetOrigin(),sentry:GetAngles().yaw
                local x,z=center.x-at.x,center.z-at.z
                if (x*math.sin(yaw)+z*math.cos(yaw))>.86*math.sqrt(x*x+z*z) then n=n+1 end
            end
            local d=DistanceXZ(center,pos)
            if not least or n<least or (n==least and d<dist) then best,least,dist=center,n,d end
        end
    end
    return best
end

-- Does the door lead into this room? It stands between two, so both sides of it are asked.
local kBeside={{0,0},{2,0},{-2,0},{0,2},{0,-2}}
local function doorOfRoom(door,name)
    for _,off in ipairs(kBeside) do
        local loc=GetLocationForPoint(door.shut+Vector(off[1],0,off[2]))
        if loc and loc:GetName()==name then return true end
    end
    return false
end
-- What a sentry at pos looks at, and whether that is a front door. In a room without a front door all of
-- them look at their battery: each then covers the others and the room round it, not a wall towards the door.
local function sentryTarget(front,pos,battery)
    local loc=GetLocationForPoint(pos)
    local name=loc and loc:GetName()
    local door=name and name~="" and sentryDoor(front,pos,function(d) return doorOfRoom(d,name) end)
    if door then return door,true end
    return battery,false
end

SiegeXFrontDoor=nearestDoor

local function gateSafe(pos)
    if not pos then return false end
    local room=GetLocationForPoint(pos)
    if not room or not GetPowerPointForLocation(room:GetName()) then return false end
    for _,hive in ipairs(GetEntitiesForTeam("Hive",kTeam2Index)) do
        if hive:GetIsAlive() and not practice(hive) and ((hive:GetOrigin()-pos):GetLength()<18
            or GetLocationForPoint(hive:GetOrigin())==room) then return false end
    end
    return true
end

local function online(gate)
    return gate and gate:GetIsBuilt() and gate:GetIsDeployed() and gate:GetIsLinked()
        and GetIsUnitActive(gate)
end

-- Random positions can miss a small raised floor for minutes. Work through a fixed pattern
-- around the front position first, nearest ring first, facing four ways, since a gate also
-- needs a free exit in front of it. At most twelve legality checks per pass.
local gateCursor=0
local supplyNoted
local kGateRings={{0,1},{1.25,8},{2.5,12},{4,16}}
local gatePoints
local function gatePlace(com,center)
    if not GetIsBuildLegal then return end
    if not gatePoints then
        gatePoints={}
        for _,ring in ipairs(kGateRings) do
            for i=1,ring[2] do
                local a=i*math.pi*2/ring[2]
                for turn=0,3 do
                    gatePoints[#gatePoints+1]={ring[1]*math.cos(a),ring[1]*math.sin(a),turn*math.pi/2}
                end
            end
        end
    end
    for _=1,12 do
        gateCursor=gateCursor+1
        local p=gatePoints[gateCursor]
        -- After the whole pattern, a few passes of the wider random search.
        if not p then
            if gateCursor>#gatePoints+5 then gateCursor=0 end
            return
        end
        local pos=center+Vector(p[1],1.1,p[2])
        local legal,ground,_,reason=GetIsBuildLegal(kTechId.PhaseGate,pos,p[3],kStructureSnapRadius,com)
        if legal and ground and math.abs(ground.y-center.y)<2 then return pos,p[3] end
        if debugLog then debugLog.reject("front gate position",legal and "wrong floor" or tostring(reason)) end
    end
    return nil,nil,true
end

-- Other front structures, when the random search finds nothing: fixed points round the position, tried a few
-- at a time against the game's own building rules.
local kFrontRings={{2.5,8},{4,12},{6,16},{8,20}}
local frontPoints
local frontCursor={}
local function frontPlace(id,key,com,center,radius)
    if not GetIsBuildLegal then return end
    if not frontPoints then
        frontPoints={}
        for _,ring in ipairs(kFrontRings) do
            for i=1,ring[2] do
                local a=i*math.pi*2/ring[2]
                frontPoints[#frontPoints+1]={ring[1]*math.cos(a),ring[1]*math.sin(a),ring[1]}
            end
        end
    end
    local cursor=frontCursor[key] or 0
    for _=1,8 do
        cursor=cursor%#frontPoints+1
        local p=frontPoints[cursor]
        if p[3]<=radius then
            local legal,ground,_,reason=GetIsBuildLegal(id,center+Vector(p[1],1.1,p[2]),0,kStructureSnapRadius,com)
            if legal and ground and math.abs(ground.y-center.y)<2 then
                frontCursor[key]=cursor
                return ground
            end
            if debugLog then debugLog.reject(key.." position",legal and "wrong floor" or tostring(reason)) end
        end
    end
    frontCursor[key]=cursor
end

-- Is a place at the front good, not only legal? Nothing the marines spawn at, arrive by or buy at stands near the
-- front door, nothing stands on the way they come in by, and nothing cuts the room in two. Gives the reason if not.
local cameBy
local function frontPoor(id,pos,center,home,misses)
    if misses>=20 then return end
    do
        local door=nearestDoor(pos)
        local gap=config.botMarineFrontDoorGap or 0
        if door and gap>0 then
            local mine,theirs=DistanceXZ(pos,door),DistanceXZ(center,door)
            -- No room that far off: then at least not nearer than the front position.
            if mine<gap and (misses<10 or mine<theirs-1) then return "too close to the front door" end
        end
    end
    if misses>=10 then return end
    if id==kTechId.Sentry or id==kTechId.SentryBattery then
        -- Guns may stand in the marines' way, but room to walk past them stays.
        if SiegeXLeavesRoom and not SiegeXLeavesRoom(pos,.4) then return "would block a passage" end
        -- A marine gets through where an Exo sticks: one stood between two sentries for minutes (sg_atcs, 2026-12-30). So a
        -- gun stands close beside another building or an Exo's width from it.
        local size=LookupTechData(id,kTechDataObstacleRadius,.7) or .7
        for _,ent in ipairs(GetEntitiesWithMixinForTeam("Construct",kTeam1Index)) do
            local at=ent:GetOrigin()
            if ent:GetIsAlive() and DistanceXZ(at,pos)<6 and math.abs(at.y-pos.y)<1.5 and not ent:isa("MAC") and not ent:isa("ARC") and not ent:isa("PowerPoint") then
                local gap=DistanceXZ(at,pos)-size-(LookupTechData(ent:GetTechId(),kTechDataObstacleRadius,1) or 1)
                if gap>.3 and gap<1.5 then return "an Exo would stick beside it" end
            end
        end
        return
    end
    if not cameBy or (cameBy.center-center):GetLength()>1 then
        cameBy={center=Vector(center)}
        findHomeStart(home,center)
        local points=PointArray()
        if Pathing.GetPathPoints(homeFloor(home),center,points) then
            for i=1,#points do cameBy[i]=Vector(points[i]) end
        end
    end
    for i=2,#cameBy do
        local a,b=cameBy[i-1],cameBy[i]
        local dx,dz=b.x-a.x,b.z-a.z
        local along=dx*dx+dz*dz
        local t=along>0 and math.max(0,math.min(1,((pos.x-a.x)*dx+(pos.z-a.z)*dz)/along)) or 0
        local x,z=a.x+dx*t,a.z+dz*t
        -- The way ends at the front position itself; its last steps are free.
        if math.abs(a.y-pos.y)<3 and (pos.x-x)^2+(pos.z-z)^2<4 and (center.x-x)^2+(center.z-z)^2>9 then
            return "on the marines' way in"
        end
    end
    if SiegeXCutOff then
        local cut=SiegeXCutOff(pos,LookupTechData(id,kTechDataObstacleRadius,1)+.5,center)
        if not cut then return "the floor is still being looked at" end
        if cut>6 then return "would block a passage" end
    end
end
SiegeXFrontPoor=frontPoor

-- Is it time for the Prototype Lab at the front? Any lab sells all the team has unlocked, so it needs no upgrade.
-- TEH's plan counts labs and turns a plain one into each speciality: a front lab before the base has all three
-- would be taken for one of them, and the speciality would go when the front falls.
local function labTime(tree,home)
    if not nearest("PrototypeLab",home,30,true) then return false end
    for _,name in ipairs({"JetpackPrototypeLab","ExosuitPrototypeLab","CannonPrototypeLab"}) do
        local id=rawget(kTechId,name)
        if id and tree:GetTechNode(id) and not tree:GetHasTech(id) then return false end
    end
    return true
end

local facedDoor
-- further: spot is one of the extra positions (runExtra). True once all that belongs there is ordered.
local function deploy(team,com,station,now,maintenance,further)
    local tree=team:GetTechTree()
    local home=station:GetOrigin()
    local function available(id)
        local node=not lockedOut(com,id) and tree:GetTechNode(id)
        if node and node:GetAvailable() and team:GetTeamResources()>=
            GetCostForTech(id)+config.botMarineFrontReserve then return node end
    end
    local function place(id,center,radius,key)
        local node=available(id)
        if not node or now<(lastBought[key] or 0) then return false end
        if supplyLeft()<supplyOf(id) then
            -- No position would do. Say so instead of searching on.
            if now>=(supplyNoted or 0) then
                supplyNoted=now+30
                log(string.format("The %s waits for supply: it needs %d, %d left",key,supplyOf(id),supplyLeft()))
            end
            return false
        end
        -- Retry a different legal point, widening the search on repeated misses.
        local misses=failures[key] or 0
        failures[key]=misses+1
        if misses%20==19 then log("Still looking for a legal "..key.." position") end
        if id~=kTechId.Sentry then radius=math.min(11,radius+math.floor(misses/5)) end
        local pos,facing,searching
        if key=="gate" then pos,facing,searching=gatePlace(com,center) end
        if searching then return false end
        -- The search wants a clear line from the place to the centre. A centre a hair under the floor
        -- (sg_siege2k4: 6.50, floor 6.5024) has none from anywhere, so it is asked from half a metre up.
        pos=pos or GetRandomBuildPosition(id,center+Vector(0,.5,0),radius)
        if not pos and center~=home and key~="gate" and key~="sentry" then pos=frontPlace(id,key,com,center,radius) end
        local function no(reason)
            if debugLog then debugLog.reject((key=="gate" and "front gate" or key).." position",reason) end
            return false
        end
        if not pos then return no("random search found nothing") end
        if math.abs(pos.y-center.y)>2.5 and not (center==home and SiegeXOtherFloor and SiegeXOtherFloor(pos,center)) then return no("wrong floor") end
        if id==kTechId.InfantryPortal and misses<10 and SiegeXLeavesRoom and not SiegeXLeavesRoom(pos,1.2) and not (SiegeXAside and SiegeXAside(id,pos,center)) then return no("would block a passage") end
        local poor=center~=home and spot and id~=kTechId.RoboticsFactory and frontPoor(id,pos,center,home,misses)
        if poor then return no(poor) end
        local loc=GetLocationForPoint(pos)
        if not loc or not GetPowerPointForLocation(loc:GetName()) then return no("room has no power node") end
        -- A short straight-line distance alone can put a gate across a shut door.
        if center~=home then
            if not frontProbe() then
                -- Out of path queries for now. Look at the same spot again.
                if facing then gateCursor=gateCursor-1 end
                return no("path budget")
            end
            local length=GetWayLength(Pathing.GetClosestPoint(center) or center,pos)
            if not length then return no("no way from the front position") end
            if length>radius*2+4 then return no("long way round from the front position") end
        end
        if id==kTechId.PhaseGate and not gateSafe(pos) then return no("room without power node or too close to a hive") end
        -- The front position was already found to be on the marines' side, and the way from it to
        -- here is short. For a gate a failed way from base only says that base is crowded, and once the
        -- gate runs it is the way: nothing at the front waits for the walk there.
        if center~=home and key~="gate" and not online(nearest("PhaseGate",spot,14)) then
            findHomeStart(home,center)
            if not approach(homeFloor(home),pos) then return no("no way from base") end
        end
        local yaw=facing or 0
        if id==kTechId.Sentry then
            if not GetCheckSentryLimit(id,pos,Vector(0,1,0),com) then return false end
            local target,isDoor=sentryTarget(spot,pos,center)       -- the search centre is the battery
            if target and DistanceXZ(target,pos)>.1 then
                yaw=math.atan2(target.x-pos.x,target.z-pos.z)
                if facedDoor~=tostring(target) then
                    facedDoor=tostring(target)
                    log(isDoor and "Front sentries face the front door at "..facedDoor
                        or "Front sentries face their battery at "..facedDoor..": no front door in "..loc:GetName())
                end
            end
        end
        local class=EnumToString(kTechId,id)
        local before={}
        for _,ent in ipairs(GetEntitiesForTeamWithinRange(class,kTeam1Index,pos,2)) do before[ent]=true end
        if execute(com,node,com,pos,yaw) then
            for _,ent in ipairs(GetEntitiesForTeamWithinRange(class,kTeam1Index,pos,2)) do
                if not before[ent] and not ent:GetIsBuilt() then ent.sxOwner=com end
            end
            failures[key]=nil
            lastBought[key]=now+(id==kTechId.Sentry and 3 or config.botMarineFrontRebuy)
            return true
        end
        return false
    end
    -- Do not delay initial spawns or count the practice shops as prerequisites.
    if not nearest("InfantryPortal",home,math.huge,true) then return end
    local armory=nearest("Armory",home,18)
    if not armory then place(kTechId.Armory,home,9,"baseArmory") return end
    if not armory:GetIsBuilt() then return end

    local phase=tree:GetTechNode(kTechId.PhaseTech)
    if not phase then return end
    if not phase:GetResearched() then
        local obs=nearest("Observatory",home,math.huge,true) or nearest("Observatory",home,20)
        if not obs then place(kTechId.Observatory,home,9,"obs") return end
        if not phase:GetResearching() and obs:GetIsBuilt() and available(kTechId.PhaseTech) then
            execute(com,phase,obs,obs:GetOrigin(),0)
        end
        return
    end
    local baseGate=nearest("PhaseGate",home,18)
    if not baseGate then place(kTechId.PhaseGate,home,9,"baseGate") return end
    -- A solitary gate cannot link. Wait for deployment before buying its partner.
    if not baseGate:GetIsBuilt() or not baseGate:GetIsDeployed() or not GetIsUnitActive(baseGate) then return end
    local forward=nearest("PhaseGate",spot,14)
    if not forward then
        place(kTechId.PhaseGate,spot,7,"gate")
        return
    end
    if forward==baseGate or not online(baseGate) or not online(forward) then return end
    if not nearest("Armory",spot,14) then
        place(kTechId.Armory,spot,8,"armory")
        return
    end
    -- Reinforcements at the front. The game brings marines back at the portal nearest the aliens. Only where
    -- the rules let a portal stand without a Command Station beside it, as TEH's do.
    local wanted=further and 0 or config.botMarineFrontPortals or 0
    if wanted>0 and (spot-home):GetLength()>25 and not LookupTechData(kTechId.InfantryPortal,kStructureBuildNearClass,false) then
        local n=0
        for _,ip in ipairs(GetEntitiesForTeamWithinRange("InfantryPortal",kTeam1Index,spot,14)) do
            if ip:GetIsAlive() then n=n+1 end
        end
        -- A place that cannot be found must not hold up the battery and the sentries.
        local key="front portal "..(n+1)
        if n<wanted and ((failures[key] or 0)%10~=9 or maintenance) then
            if available(kTechId.InfantryPortal) and now>=(lastBought[key] or 0) then place(kTechId.InfantryPortal,spot,8,key) return end
        elseif n<wanted then failures[key]=failures[key]+1 end
    end
    if maintenance or not config.botMarineFrontDefenses or not nearest("Armory",spot,14,true) then return end
    local factory=nearest("RoboticsFactory",home,math.huge)
    if not factory then place(kTechId.RoboticsFactory,SiegeXFactorySpot and SiegeXFactorySpot(home) or home,10,"factory") return end
    if not factory:GetIsBuilt() then return end
    -- Last of all, so that it holds nothing up.
    local function lab()
        if further or not config.botMarineFrontLab or nearest("PrototypeLab",spot,16) or not labTime(tree,home) then return end
        local arcs=SiegeXMarineArcs
        local kept=arcs and arcs.reserve and arcs.reserve() or 0
        if team:GetTeamResources()>=GetCostForTech(kTechId.PrototypeLab)+kept then place(kTechId.PrototypeLab,spot,8,"front lab") end
    end
    if config.botMarineFrontSentries<=0 then lab() return true end
    local battery=nearest("SentryBattery",gunSpot or spot,12) or nearest("SentryBattery",spot,12)
    if not battery then place(kTechId.SentryBattery,gunSpot or spot,gunSpot and 3 or 6,"battery") return end
    if not battery:GetIsBuilt() then return end
    local n=0
    for _,gun in ipairs(GetEntitiesForTeam("Sentry",kTeam1Index)) do
        if gun:GetIsAlive() and gun:GetLocationName()==battery:GetLocationName() then n=n+1 end
    end
    if n<math.min(config.botMarineFrontSentries,kSentriesPerBattery) then
        -- Every tenth time without a place the lab gets its turn.
        if (failures.sentry or 0)%10~=9 then place(kTechId.Sentry,battery:GetOrigin(),SentryBattery.kRange-.1,"sentry") return end
        failures.sentry=failures.sentry+1
    end
    lab()
    return true
end

-- Extra positions: phaseGates in a map's entry of SiegeX.json (botMarineExtraGates), for maps so large that one front
-- does not cover them. Once the front position stands each gets a gate, an Armory, a battery and sentries by the same
-- rules, no portals and no lab. The list may change in the middle of a round (!sxset map.phaseGates).
local Extra={}
SiegeXMarineExtras=Extra
Extra.apart=30                  -- metres from the base, the front position and each other: a gate belongs to one of them
local extras={list={}}
local function extraKey(p) return string.format("%.2f %.2f %.2f",p[1],p[2],p[3]) end
local function syncExtras(start)
    if extras.round~=start then extras={round=start,list={},turn=0} end
    local given=config.botMarineExtraGates and config.botMarineExtraGates[Shared.GetMapName()] or {}
    if extras.given==given then return extras.list end
    extras.given=given
    local old,list={},{}
    for _,entry in ipairs(extras.list) do old[entry.key]=entry end
    for i=1,#given do
        local key=extraKey(given[i])
        list[i]=old[key] or {key=key,at=Vector(given[i][1],given[i][2],given[i][3]),lastBought={},failures={},cursor=0,misses=0,nextLook=0}
        list[i].index=i
    end
    extras.list=list
    return list
end
-- What speaks against a gate at pos, or nil. others: points it has to keep away from. front: the front position to go by,
-- one that waits for the next round for example; false for the front position itself, without it the present one.
function Extra.problem(pos,others,front)
    local room=GetLocationForPoint(pos+Vector(0,.5,0))
    local name=room and room:GetName() or ""
    if name=="" then return "it is in no named room" end
    if not GetPowerPointForLocation(name) then return "the room "..name.." has no power node, and a Phase Gate needs one" end
    local rules=GetGamerules()
    local home=rules and rules.GetTeam1 and rules:GetTeam1() and rules:GetTeam1().startTechPoint
    if home and (home:GetOrigin()-pos):GetLength()<Extra.apart then return "it is less than "..Extra.apart.." m from the marines' base" end
    local fixed=config.botMarineFrontSpot[Shared.GetMapName()]
    local main=front
    if main==nil then main=SiegeXMarineFrontSpot() or fixed and Vector(fixed[1],fixed[2],fixed[3]) end
    if main and (main-pos):GetLength()<Extra.apart then return "it is less than "..Extra.apart.." m from the bots' front position" end
    for _,other in ipairs(others or {}) do
        if (other-pos):GetLength()<Extra.apart then return "it is less than "..Extra.apart.." m from another extra position" end
    end
    if not gateSafe(pos) then return "it is too close to a hive" end
end
-- Metres to the nearest front door, where it is when shut, or nil.
function Extra.doorGap(pos)
    local door=frontDoors(pos)[1]
    return door and DistanceXZ(door.shut,pos)
end
-- Is this one a place the marines can build at? Looked at again every ten seconds until it is.
local function lookExtra(entry,home,now)
    if entry.spot or now<entry.nextLook then return end
    entry.nextLook=now+10
    local others={}
    for _,other in ipairs(extras.list) do if other~=entry and other.spot then others[#others+1]=other.spot end end
    local bad=Extra.problem(entry.at,others)
    local query=entry.at+Vector(0,.6,0)
    local ground=not bad and Pathing.GetClosestPoint(query)
    if not bad and (not ground or ground==query or (ground-entry.at):GetLength()>=2) then bad="there is no floor to walk on" end
    if bad then
        if entry.bad~=bad then log(string.format("Extra position %d at %s is left out: %s",entry.index,tostring(entry.at),bad)) end
        entry.bad=bad
        return
    end
    entry.bad=nil
    local length=wayFromTeam(home,ground)
    if not length then
        entry.misses=entry.misses+1
        if entry.misses==3 then log(string.format("Extra position %d at %s: the marines cannot walk there yet, looked at again every ten seconds",entry.index,tostring(entry.at))) end
        return
    end
    entry.spot=ground
    log(string.format("Extra position %d at %s, %s, %.0f m from base on foot",entry.index,tostring(ground),GetLocationForPoint(ground):GetName(),length))
end
-- One of them each time. finished: what deploy said of the front position just now.
local function runExtra(team,com,station,now,start,maintenance,finished)
    local list=syncExtras(start)
    if #list==0 then return end
    if not extras.begun then
        -- The front position first. What cannot be placed there holds these up for 45 seconds, no longer.
        if not online(nearest("PhaseGate",spot,14)) or not nearest("Armory",spot,14,true) then extras.since=nil return end
        extras.since=extras.since or now
        if not finished and now-extras.since<45 then return end
        extras.begun=true
    end
    extras.turn=extras.turn%#list+1
    local entry=list[extras.turn]
    lookExtra(entry,station:GetOrigin(),now)
    if not entry.spot then return end
    -- deploy and all it calls go by spot and what was bought and missed there.
    local was={spot,gunSpot,lastBought,failures,gateCursor}
    spot,gunSpot,lastBought,failures,gateCursor=entry.spot,nil,entry.lastBought,entry.failures,entry.cursor
    local ok,result=pcall(function()
        local safe,manned=held(kTeam1Index)
        if not safe or maintenance and not manned then return entry.done end
        return deploy(team,com,station,now,maintenance,true)
    end)
    entry.cursor=gateCursor
    spot,gunSpot,lastBought,failures,gateCursor=was[1],was[2],was[3],was[4],was[5]
    if not ok then error(result,0) end
    if result and not entry.done then log("Extra position "..entry.index.." has all it gets") end
    if not maintenance then entry.done=result or false end
end
-- Those with a working gate, for the guards.
function Extra.standing()
    local out={}
    if not SiegeXMarineFrontSpot() then return out end
    for _,entry in ipairs(syncExtras(GetGamerules():GetGameStartTime())) do
        if entry.spot and nearest("PhaseGate",entry.spot,14,true) then out[#out+1]=entry.spot end
    end
    return out
end
-- What the extra positions wait for in this round, or nil.
function Extra.waits()
    local com,_,rules=SiegeXMarineCommander()
    if not com then return end
    if extras.round==rules:GetGameStartTime() and extras.begun then return end
    local home=rules:GetTeam1().startTechPoint
    if home and not nearest("PhaseGate",home:GetOrigin(),18,true) then return "the base has no finished Phase Gate yet" end
    local front=SiegeXMarineFrontSpot()
    if not front or not nearest("PhaseGate",front,14,true) then return "the front position has no finished Phase Gate yet" end
    if not nearest("Armory",front,14,true) then return "the front position has no finished Armory yet" end
end
-- What is still to be built at them, or nil. One the marines cannot get to is not waited for.
function Extra.lacks()
    for _,entry in ipairs(syncExtras(GetGamerules():GetGameStartTime())) do
        if entry.spot then
            if not entry.done then return "extra position "..entry.index end
            for _,ent in ipairs(GetEntitiesWithMixinForTeamWithinRange("Construct",kTeam1Index,entry.spot,14)) do
                if ent:GetIsAlive() and not ent:GetIsBuilt() and not ent:isa("PrototypeLab") and not ent:isa("Extractor") and not ent:isa("MAC") and not ent:isa("ARC") then
                    return ent:GetClassName().." at extra position "..entry.index
                end
            end
        elseif not entry.bad and entry.misses<3 then return "extra position "..entry.index end
    end
end

-- While more aliens than marines stand at the front, nobody comes back there one by one into their claws:
-- the portals elsewhere are used, or the marine waits for one of them.
local function guardPortals()
    if not MarineTeam or not MarineTeam.AssignPlayerToInfantryPortal or MarineTeam.sxPortals then return end
    MarineTeam.sxPortals=true
    local assign=MarineTeam.AssignPlayerToInfantryPortal
    function MarineTeam:AssignPlayerToInfantryPortal(player,enemies,...)
        local rules=GetGamerules()
        if (config.botMarineFrontPortals or 0)>0 and spot and not mapPlan() and rules and rules:GetGameStarted() and not held(kTeam1Index)
            and not (player.GetDesiredSpawnPoint and player:GetDesiredSpawnPoint()) then
            local others,front={},false
            for _,ip in ipairs(GetEntitiesForTeam("InfantryPortal",self:GetTeamNumber())) do
                if ip:GetIsAlive() and ip:GetIsBuilt() and ip:GetIsPowered() then
                    if (ip:GetOrigin()-spot):GetLength()<=14 then front=true else others[#others+1]=ip end
                end
            end
            if front and #others>0 then
                Shared.SortEntitiesByDistance(enemies or player:GetOrigin(),others)
                for _,ip in ipairs(others) do
                    if not ip:GetIsRespawning() then ip:SetQueuedPlayer(player) return true end
                end
                return false
            end
        end
        return assign(self,player,enemies,...)
    end
end

local round,lastCommander
-- The live bot commander this file is steering and its brain, or nil.
function SiegeXMarineCommander()
    local rules=GetGamerules()
    if mapPlan() or not rules or not rules:GetGameStarted() then return end
    local com=botCommander(rules)
    if not com then return end
    for _,bot in ipairs(gCommanderBots or {}) do
        if bot:GetPlayer()==com and bot.brain then return com,bot.brain,rules end
    end
end
function SiegeXMarineFrontSpot()
    if lastCommander and not mapPlan() and round == GetGamerules():GetGameStartTime() then return spot or nil end
end

-- TEH can count a marine 200 m away as controlling a tech point. Narrow
-- the native expansion list on this bot only. SiegeX buys its own front gate.
local function controlled(point)
    local pos=point:GetOrigin()
    for _,hive in ipairs(GetEntitiesForTeamWithinRange("Hive",kTeam2Index,pos,18)) do
        if hive:GetIsAlive() and not practice(hive) then return false end
    end
    for _,marine in ipairs(GetEntitiesForTeamWithinRange("Marine",kTeam1Index,pos,12)) do
        if marine:GetIsAlive() and not practice(marine) and not marine:isa("Commander") then return true end
    end
    return false
end

-- Leave assistance, spawn recovery, extractors, and the opening prerequisites
-- available. Hold at most the next purchase, without withdrawing team resources.
local function budget(com,rules)
    local open,siege,sudden=SiegeXBotPhase(rules)
    local home=rules:GetTeam1().startTechPoint
    if sudden or siege or not home or not spot or round~=rules:GetGameStartTime()
        or Shared.GetTime()-round<config.botMarineFrontAfter then return 0,sudden end
    home=home:GetOrigin()
    local safe,manned=held(kTeam1Index)
    if not safe or (open and not manned) then return 0,false end
    local costId
    if not nearest("Armory",home,18) then costId=kTechId.Armory
    elseif not nearest("Observatory",home,math.huge) then costId=kTechId.Observatory
    else
        local phase=com:GetTechTree():GetTechNode(kTechId.PhaseTech)
        if phase and not phase:GetResearched() and not phase:GetResearching() then costId=kTechId.PhaseTech
        elseif not nearest("PhaseGate",home,18) or not nearest("PhaseGate",spot,14) then costId=kTechId.PhaseGate end
    end
    return costId and GetCostForTech(costId) or 0,false
end

local function allowedByBudget(com,id,reserve,sudden)
    local arcs=SiegeXMarineArcs
    if arcs then
        if not arcs.allowed(id) then return false end
        if not arcs.ids[id] then reserve=reserve+arcs.reserve() end
    end
    if not sudden and reserve<=0 then return true end
    local expansion=id==kTechId.CommandStation or id==kTechId.RoboticsFactory
        or id==kTechId.PrototypeLab or id==kTechId.SentryBattery or id==kTechId.Sentry
    if sudden then return not expansion and id~=kTechId.Extractor end
    local node=com:GetTechTree():GetTechNode(id)
    local discretionary=expansion or id==kTechId.ArmsLab or id==kTechId.ARC
        or (node and node:GetIsResearch() and id~=kTechId.PhaseTech and id~=kTechId.Recycle)
    return not discretionary or com:GetTeamResources() >= GetCostForTech(id)+reserve
end

-- TEH's everything plan normally checks Grenades before Combat Builder.
-- Keep native action selection, costs and host checks, including on a second Armory.
-- Only TEH's plan researches Combat Builder. Without it the hold would never end,
-- so other research waits for it at most a minute after Mines.
local holdRound,holdSince
local function armorySequence(com)
    local builder=rawget(kTechId,"CombatBuilderTech")
    local plan=rawget(_G,"MarineComPlan")
    if not builder or not plan or not plan.NextAction then return end
    local tree=com:GetTechTree()
    local tool=tree:GetTechNode(builder)
    local mines=tree:GetTechNode(kTechId.MinesTech)
    if not tool or not mines then return end
    if tool:GetResearched() or tool:GetResearching() then return builder,false,false end
    local ready=mines:GetResearched()
    local priority=(ready or mines:GetResearching()) and tool:GetAvailable()
    if ready and priority then
        local now,start=Shared.GetTime(),GetGamerules():GetGameStartTime()
        if holdRound~=start then holdRound,holdSince=start,now end
        if now-holdSince>=60 then priority=false end
    end
    return builder,ready,priority
end

-- GetIsResearching is false in the tick an order starts, so a second order
-- could overwrite the first. The id is set at once.
local function busy(host)
    local id=host and host.GetResearchingId and host:GetResearchingId()
    return id~=nil and id~=false and id~=kTechId.None
end

local function competingResearch(id)
    return id==kTechId.GrenadeTech or id==kTechId.ShotgunTech or id==kTechId.AdvancedArmoryUpgrade
end

local function allowPurchase(com,id,pos)
    local rules=GetGamerules()
    if mapPlan() or not rules or not rules:GetGameStarted() or botCommander(rules)~=com then return true end
    local home=rules:GetTeam1().startTechPoint
    home=home and home:GetOrigin()
    -- A queued action may have been selected before the other Armory started Mines.
    if id==rawget(kTechId,"CombatBuilderTech") or competingResearch(id) then
        local builder,ready,priority=armorySequence(com)
        if builder and ((id==builder and not ready) or (priority and competingResearch(id))) then return false,"waits for Mines or Combat Builder" end
    end
    if SiegeXFastLabs and SiegeXFastLabs.holds(com,id) then return false,"waits for the Jetpack and Exosuit labs" end
    -- The game's own commander must not try infested nodes either.
    if id==kTechId.Extractor and pos and GetIsPointOnInfestation(pos) then return false,"infestation covers the node" end
    -- The SiegeX queue buys all four workers. TEH also has a separate four-MAC action.
    if config.botMarineMAC and id==kTechId.MAC then return false,"SiegeX buys the MACs" end
    local later=SiegeXChairRefused(id)
    if later then return false,later end
    -- Nor does the game's own commander build at the front door.
    if pos and spot and home and (id==kTechId.PhaseGate or id==kTechId.Armory or id==kTechId.InfantryPortal
        or id==kTechId.SentryBattery or id==kTechId.Sentry) and (pos-home):GetLength()>18 and not rules:GetSiegeDoorsOpen() then
        local door=nearestDoor(pos)
        local mine=door and DistanceXZ(pos,door)
        if mine and mine<(config.botMarineFrontDoorGap or 0) and mine<DistanceXZ(spot,door)-1 then return false,"too close to the front door" end
    end
    -- Apply the same sequence to TEH placements around our configured outpost.
    if (id==kTechId.PhaseGate or id==kTechId.Armory or id==kTechId.SentryBattery or id==kTechId.Sentry)
        and home and pos and spot and round==rules:GetGameStartTime() and (pos-spot):GetLength()<=14
        and (pos-home):GetLength()>18 and not rules:GetSiegeDoorsOpen() then
        local base=nearest("PhaseGate",home,18)
        if id==kTechId.PhaseGate then
            if not base or not base:GetIsBuilt() or not base:GetIsDeployed() or not GetIsUnitActive(base) then return false,"base gate is not running yet" end
        elseif not online(base) or not online(nearest("PhaseGate",spot,14)) then return false,"front gate is not linked yet"
        end
    end
    if id==kTechId.PhaseGate then
        if not gateSafe(pos) or nearest("PhaseGate",pos,8) then return false,"gate unsafe or too close to another" end
        if home and (pos-home):GetLength()<=18 and nearest("PhaseGate",home,18) then return false,"base has a gate" end
        if not home or (pos-home):GetLength()>18 then
            local supported=false
            for _,p in ipairs(GetEntitiesForTeamWithinRange("Marine",kTeam1Index,pos,12)) do
                if p:GetIsAlive() and not practice(p) and not p:isa("Commander")
                    and approach(p:GetOrigin(),pos) then supported=true break end
            end
            if not supported then return false,"no marine near the new gate" end
        end
    end
    if not supplyAllows(id,pos,home) then return false,"supply is kept for the front gate and armory" end
    local reserve,sudden=budget(com,rules)
    if not allowedByBudget(com,id,reserve,sudden) then
        return false,sudden and "sudden death" or SiegeXMarineArcs and not SiegeXMarineArcs.allowed(id) and "too early for ARCs" or "money is kept for the gates or ARCs"
    end
    return true
end

-- The nodes the game's own commander may choose from: not one behind a shut door, where the extractor
-- could not be built, nor an infested one. Refusing the order alone would make it ask for the same node
-- again and again. One node is looked at per pass, nearest first, and every node again after 10 seconds.
local function reachableNodes(state,list)
    local rules=GetGamerules()
    local start=rules:GetGameStartTime()
    if state.round~=start then state.round,state.nodes=start,{} end
    local now=Shared.GetTime()
    local home=rules:GetTeam1().startTechPoint
    home=home and home:GetOrigin()
    if not home then return list end
    local ask,oldest
    for _,point in ipairs(list) do
        local info=state.nodes[point:GetId()]
        -- One never looked at goes first, the nearest of them before the others.
        local age=info and now-info.at or 1e6-(point:GetOrigin()-home):GetLength()
        if age>=10 and (not oldest or age>oldest) then ask,oldest=point,age end
    end
    if ask then
        state.nodes[ask:GetId()]={at=now,ok=wayFromTeam(home,ask:GetOrigin(),false)~=nil}
    end
    local out={}
    for _,point in ipairs(list) do
        local info=state.nodes[point:GetId()]
        if info and info.ok and not GetIsPointOnInfestation(point:GetOrigin()) then out[#out+1]=point end
    end
    return out
end

local function guardExpansion(com)
    for _,bot in ipairs(gCommanderBots or {}) do
        if bot:GetPlayer()==com and bot.brain then
            local brain=bot.brain
            if not brain.sxPurchases and brain.ExecuteTechId then
                local native=brain.ExecuteTechId
                brain.ExecuteTechId=function(self,commander,id,pos,host,...)
                    -- What the mode forbids is not even asked for: TEH's plan tries it again and again.
                    if lockedOut(commander,id) then
                        if debugLog then debugLog.refusal="Combat Engineers" end
                        return false
                    end
                    local allowed,why=allowPurchase(commander,id,pos)
                    if not allowed then
                        if debugLog then debugLog.refusal=why end
                        return false
                    end
                    -- TEH's ARC orders share the factory with the SiegeX MAC queue.
                    if host and host.isa and host:isa("RoboticsFactory") and busy(host)
                        and id~=kTechId.Cancel and id~=kTechId.Recycle then
                        if debugLog then debugLog.refusal="factory is busy" end
                        return false
                    end
                    local target,trace=...
                    -- TEH's patrol and ARC scans pass no trace, and the commander's scan code needs one.
                    if id==kTechId.Scan and pos and not trace then
                        trace=Shared.TraceRay(pos+Vector(0,10,0),pos-Vector(0,15,0),CollisionRep.Default,
                            PhysicsMask.CystBuild,EntityFilterAllButIsa("TechPoint"))
                        return native(self,commander,id,pos,host,target,trace)
                    end
                    return native(self,commander,id,pos,host,...)
                end
                -- TEH obtains a fresh table for each senses pass. Filter before scoring
                -- as well as at execution, since a request can spend between the two.
                local choices=brain.GetDoableTechIds
                if choices then
                    brain.GetDoableTechIds=function(self,commander,...)
                        local actions=choices(self,commander,...)
                        local rules=GetGamerules()
                        if not mapPlan() and rules and rules:GetGameStarted() and botCommander(rules)==commander then
                            if config.botMarineMAC then actions[kTechId.MAC]=nil end
                            local builder,ready,priority=armorySequence(commander)
                            local reserve,sudden=budget(commander,rules)
                            for id in pairs(actions) do
                                if lockedOut(commander,id) or SiegeXFastLabs and SiegeXFastLabs.holds(commander,id) or (id==builder and not ready) or (priority and competingResearch(id))
                                    or not allowedByBudget(commander,id,reserve,sudden) then actions[id]=nil end
                            end
                        end
                        return actions
                    end
                end
                brain.sxPurchases=true
            end
            local db=brain.senses
            local points=db and db.name2eval and db.name2eval.availResPoints
            if points and not db.sxNodes then
                local state={}
                db.sxNodes=state
                db:Add("availResPoints",function(self,player)
                    local list=points(self,player)
                    local rules=GetGamerules()
                    if not config.botMarineNodes or mapPlan() or not rules or not rules:GetGameStarted()
                        or botCommander(rules)~=player then return list end
                    return reachableNodes(state,list)
                end)
            end
            local original=db and db.name2eval and db.name2eval.safeTechPoints
            if not original or db.sxControlled then return end
            db:Add("safeTechPoints",function(self,player)
                local points=original(self,player)
                if mapPlan() or botCommander(GetGamerules())~=player then return points end
                local result={}
                for _,point in ipairs(points) do
                    if controlled(point) then result[#result+1]=point end
                end
                return result
            end)
            db.sxControlled=true
            return
        end
    end
end

local function siegeGoal(home,rules)
    local own=config.botArcSiegeSpot[Shared.GetMapName()]
    local from=Pathing.GetClosestPoint(home) or home
    local function reachable(pos)
        -- Siege rally points are a separate 12-second search, not front placements.
        local _,floor=approach(from,pos,false)
        return floor
    end
    if own then
        local goal=reachable(Vector(own[1],own[2],own[3]))
        if goal then return goal end
    end
    -- Works even when the alien commander is human or running a map plan.
    local second=rules.GetSecondSiegeDoorsOpen and rules:GetSecondSiegeDoorsOpen()
    local kind=second and kSecondSiegeDoorType or kSiegeDoorType
    local fallback
    -- The second doors can stand on the wall of the first siege room (sg_siege2k4), and what is beside them is that one. So
    -- a map can name the rooms behind them (siegeRooms2).
    local later=second and SiegeXIsSecondSiegeRoomName and SiegeXIsSecondSiegeRoomName("")~=nil
    for _,door in ipairs(later and GetEntities("FuncDoor") or {}) do
        if tonumber(door.type)==kind then
            for _,room in ipairs(GetLocations()) do
                if SiegeXIsSecondSiegeRoomName(room:GetName()) then
                    local pos=Pathing.GetClosestPoint(Vector(room:GetOrigin().x,door:GetOrigin().y,room:GetOrigin().z))
                    local at=pos and GetLocationForPoint(pos+Vector(0,.5,0))
                    local goal=at and at:GetName()==room:GetName() and reachable(pos)
                    if goal then return goal end
                end
            end
            break
        end
    end
    for _,door in ipairs(GetEntities("FuncDoor")) do
        if tonumber(door.type)==kind then
            local centre=door.GetDoorCentre and door:GetDoorCentre() or door:GetOrigin()
            for i=0,7 do
                local a=i*math.pi/4
                local pos=Pathing.GetClosestPoint(centre+Vector(6*math.cos(a),0,6*math.sin(a)))
                local room=pos and GetLocationForPoint(pos)
                if room and SiegeXAlienBots.IsSiegeRoomName(room:GetName()) then
                    local goal=reachable(pos)
                    if goal then return goal end
                end
            end
            fallback=fallback or reachable(centre)
        end
    end
    return fallback
end

local nextRally,mode=0,nil
local function front(rules,now)
    local start=rules:GetGameStartTime()
    if start~=round then
        round,spot,search,lastCommander,gunSpot=start,nil,nil,nil,nil
        mode,nextRally=nil,0
        spotRetryAt,spotMissNoted,lastBought,failures=nil,nil,{},{}
        gateCursor,homeStart,supplyNoted=0,nil,nil
    end
    local team=rules:GetTeam1()
    local com=team and team:GetCommander()
    local owner=com and Server.GetOwner(com)
    if not owner or not owner:GetIsVirtual() or not com:GetIsAlive() then
        if lastCommander then rally(nil) lastCommander=nil end
        return
    end
    guardPortals()
    guardExpansion(com)
    lastCommander=com
    local open,siege,sudden=SiegeXBotPhase(rules)
    local station=nearest("CommandStation",team.startTechPoint and team.startTechPoint:GetOrigin() or com:GetOrigin(),math.huge,true)
    if not station then rally(nil) return end
    local emergency
    for _,cc in ipairs(GetEntitiesForTeam("CommandStation",kTeam1Index)) do
        if cc:GetIsAlive() and cc:GetIsInCombat() and cc:GetHealthScalar()<0.5 then emergency=cc break end
    end
    local phase=emergency or (sudden and "finish" or siege and "siege" or open and "front" or "prepare")
    if phase~=mode then rally(nil) mode,nextRally=phase,0 end
    if emergency or siege or sudden then
        if siege and not emergency and not sudden and spot then
            local safe,manned=held(kTeam1Index)
            if safe and manned then deploy(team,com,station,now,true) end
            runExtra(team,com,station,now,start,true)
        end
        if now>=nextRally then
            nextRally=now+12
            local goal
            if emergency then goal=emergency:GetOrigin()
            elseif sudden then
                local target
                for _,hive in ipairs(GetEntitiesForTeam("Hive",kTeam2Index)) do
                    if hive:GetIsAlive() and not practice(hive)
                        and (not target or hive:GetHealthScalar()<target:GetHealthScalar()) then target=hive end
                end
                if target then goal=target:GetOrigin() end
            else goal=siegeGoal(station:GetOrigin(),rules) end
            rally(goal)
        end
        return
    end
    if now-start<config.botMarineFrontAfter then return end
    if spot==false and now>=spotRetryAt then spot=nil end
    if spot==nil then
        local fixed=config.botMarineFrontSpot[Shared.GetMapName()]
        if fixed and not fixed.room and not fixed.server then
            spot=Vector(fixed[1],fixed[2],fixed[3])
            log("Using configured forward position for "..Shared.GetMapName())
        else
            StepSearch(station,fixed)
        end
    end
    if not spot then return end
    local secure,manned=held(kTeam1Index)
    local left=rules:GetSiegeDoorTimes()-(now-start)
    if left<=15 and left>=-30 and secure then
        local gate=nearest("PhaseGate",spot,14,true)
        rally(online(gate) and gate:GetOrigin() or spot)
    else
        rally(nil)
    end
    local finished=secure and (manned or not open) and deploy(team,com,station,now)
    runExtra(team,com,station,now,start,false,finished)
end

-- One MAC stays in the base (botMarineBaseMac). The others take extractors and power nodes anywhere before the base's
-- buildings and escort Exos when nothing is left to build, so all of them were gone and later buildings stood unbuilt.
local kBaseReach,kBaseIdle=35,12
local keeperId
local function baseMac(workers,home)
    if config.botMarineBaseMac==false then keeperId=nil return end
    local best,distance
    for _,mac in ipairs(workers) do
        if mac:GetId()==keeperId then best=mac break end
        local d=(mac:GetOrigin()-home):GetLength()
        if not distance or d<distance then best,distance=mac,d end
    end
    -- A single one builds everywhere, unless it is the one left over.
    if not best or #workers<2 and best:GetId()~=keeperId then return end
    keeperId=best:GetId()
    local outpost=SiegeXMarineFrontSpot()
    return {mac=best,home=home,near=function(pos,reach)
        local d=(pos-home):GetLength()
        return d<=(reach or kBaseReach) and not (outpost and (pos-outpost):GetLength()<d)
    end}
end

-- All MACs can finish any reachable job. Prefer separate targets when possible.
local macRound,openingUsed,nextPurchase,workerCursor,lastDispatch
local function macJob(mac,now,jobs,exos,claimed,base)
    if base and base.mac~=mac then base=nil end
    if mac:GetIgnoreOrders() or mac:GetNumOrders()>1 then return end
    local current=mac:GetCurrentOrder()
    local kind=current and current:GetType()
    local target=current and current:GetParam()
    if (kind==kTechId.Construct or kind==kTechId.Weld or kind==kTechId.FollowAndWeld) and target and claimed[target] then claimed[target]=claimed[target]-1 end
    if mac.sxWork and rawequal(current,mac.sxWork) then
        local ent=Shared.GetEntity(target)
        if ent and needsWork(ent,now) and kind==workOrder(ent) and canWork(ent,mac) and not (base and not base.near(ent:GetOrigin())) then
            local fraction=progressOf(ent)
            if fraction~=mac.sxFraction then mac.sxFraction,mac.sxProgressAt=fraction,now end
            if now-mac.sxProgressAt<config.botMarineBuildGiveUp then
                claimed[target]=(claimed[target] or 0)+1
                return
            end
            mac.sxRetry[ent]=now+30
        end
        mac:ClearCurrentOrder()
        current,kind,target=nil,nil,nil
    end
    mac.sxWork=nil
    if not rawequal(current,mac.sxEscort) then mac.sxEscort=nil end
    local returning=current and rawequal(current,mac.sxReturn)
    if not returning then mac.sxReturn=nil end
    -- The game also sends a MAC without work after the next marine, out of the base.
    if current and (base and target and (kind==kTechId.Construct or kind==kTechId.Weld or kind==kTechId.AutoWeld or kind==kTechId.FollowAndWeld)
        or returning and not base) then
        local ent=base and Shared.GetEntity(target)
        if not base or not ent or not base.near(ent:GetOrigin(),kind==kTechId.FollowAndWeld and kBaseIdle or nil) then
            mac:ClearCurrentOrder()
            current,kind,target,returning=nil,nil,nil,nil
        end
    end
    -- Preserve explicit orders and replace automatic follow/repair work as needed.
    if current and not returning and kind~=kTechId.FollowAndWeld and kind~=kTechId.AutoWeld and not mac.leashedPosition then
        if target and (kind==kTechId.Construct or kind==kTechId.Weld) then claimed[target]=(claimed[target] or 0)+1 end
        return
    end

    mac.sxRetry=mac.sxRetry or setmetatable({},{__mode="k"})
    local candidates={}
    local origin=mac:GetOrigin()
    local function add(ent,build)
        if now<(mac.sxRetry[ent] or 0) then return end
        local id=ent:GetId()
        local rank=build and (priority[ent:GetClassName()] or 6) or 0
        if base and ent:isa("Extractor") then rank=6 end    -- the others see to those first
        local distance=(origin-ent:GetOrigin()):GetLength()
        local score=rank*200+distance
        if not build and kind==kTechId.FollowAndWeld and target==id then score=-1 end
        candidates[#candidates+1]={ent=ent,build=build,score=score,busy=claimed[id] or 0}
    end
    for _,ent in ipairs(jobs) do
        if needsWork(ent,now) and canWork(ent,mac) and (not base or base.near(ent:GetOrigin())) then add(ent,true) end
    end
    for _,exo in ipairs(base and {} or exos) do
        if exo:GetIsAlive() and not practice(exo) then add(exo,false) end
    end
    table.sort(candidates,function(a,b)
        if a.build~=b.build then return a.build end
        if a.busy~=b.busy then return a.busy<b.busy end
        return a.score<b.score
    end)
    local from=Pathing.GetClosestPoint(origin) or origin
    -- Cached misses cost no path probes. Finish checking construction before
    -- considering escorts and retain the current escort during a deferred pass.
    local attempts=0
    local first=1
    if mac.sxResume and mac.sxResumeEpoch==routeEpoch then
        for i,v in ipairs(candidates) do
            if v.build and v.ent:GetId()==mac.sxResume then first=i break end
        end
    end
    mac.sxResume=nil
    for i=first,#candidates do
        local entry=candidates[i]
        local ent=entry.ent
        local id,pos=ent:GetId(),ent:GetOrigin()
        local action=entry.build and workOrder(ent) or kTechId.FollowAndWeld
        local length,_,deferred,cached
        if attempts>=4 then deferred=true
        else length,_,deferred,cached=workRoute(mac,ent,from,now) end
        if not cached then attempts=attempts+1 end
        if deferred then
            if entry.build then mac.sxResume,mac.sxResumeEpoch=id,routeEpoch end
            if target and kind==kTechId.FollowAndWeld then claimed[target]=(claimed[target] or 0)+1 end
            return
        end
        if length then
            if kind~=action or target~=id then
                mac:GiveOrder(action,id,pos,nil,true,true)
            end
            local order=mac:GetCurrentOrder()
            if order and order:GetType()==action and order:GetParam()==id then
                claimed[id]=(claimed[id] or 0)+1
                if entry.build then
                    mac.sxWork,mac.sxFraction,mac.sxProgressAt=order,progressOf(ent),now
                    mac.sxEscort=nil
                else
                    mac.sxEscort=order
                end
                return
            end
        end
        if length then mac.sxRetry[ent]=now+6 end
    end
    if mac.sxEscort and rawequal(mac:GetCurrentOrder(),mac.sxEscort) then
        mac:ClearCurrentOrder()
        mac.sxEscort=nil
    end
    if base and not mac:GetCurrentOrder() and not base.near(origin,kBaseIdle) and now>=(mac.sxReturnAt or 0) then
        mac.sxReturnAt=now+5
        mac:GiveOrder(kTechId.Move,nil,homeFloor(base.home),nil,true,true)
        mac.sxReturn=mac:GetCurrentOrder()
    end
end

local function robotics(rules,now)
    local start=rules:GetGameStartTime()
    if macRound~=start then
        macRound,openingUsed,nextPurchase=start,false,0
        workerCursor,lastDispatch=0,nil
        keeperId=nil
    end
    local team=rules:GetTeam1()
    local com=team:GetCommander()
    local station=nearest("CommandStation",team.startTechPoint and team.startTechPoint:GetOrigin() or com:GetOrigin(),math.huge,true)
    if not station then return end
    local home=station:GetOrigin()
    local macs=GetEntitiesForTeam("MAC",kTeam1Index)
    local workers,claimed={},{}
    for _,mac in ipairs(macs) do
        if mac:GetIsAlive() and not practice(mac) then
            workers[#workers+1]=mac
            local order=mac:GetCurrentOrder()
            if order and (order:GetType()==kTechId.Construct or order:GetType()==kTechId.Weld or order:GetType()==kTechId.FollowAndWeld) then
                local id=order:GetParam()
                claimed[id]=(claimed[id] or 0)+1
            end
        end
    end
    if #workers>0 then
        local jobs=GetEntitiesWithMixinForTeam("Construct",kTeam1Index)
        local exos=GetEntitiesForTeam("Exo",kTeam1Index)
        -- Rotate a single MAC per quarter second. Catch up after long frames,
        -- still subject to the same path budget as the marine dispatcher.
        local count=lastDispatch and math.max(1,math.floor((now-lastDispatch)*4)) or 1
        lastDispatch=now
        if count>=#workers then workerCursor=0 end
        local base=baseMac(workers,home)
        for i=1,math.min(count,#workers) do
            workerCursor=workerCursor%#workers+1
            macJob(workers[workerCursor],now,jobs,exos,claimed,base)
        end
    end
    if #workers>=4 or lockedOut(com,kTechId.MAC) then return end
    local _,siege,sudden=SiegeXBotPhase(rules)
    if siege or sudden or now<nextPurchase or not nearest("InfantryPortal",home,math.huge,true) then return end
    local tree=team:GetTechTree()
    local factory=nearest("RoboticsFactory",home,20)
    if not factory then
        -- One paid instant build per round. Later factories use normal construction.
        if openingUsed or nearest("RoboticsFactory",home,math.huge) then return end
        local id=kTechId.RoboticsFactory
        local node=tree:GetTechNode(id)
        if not node or not node:GetAvailable() or team:GetTeamResources()<GetCostForTech(id)+GetCostForTech(kTechId.MAC) then return end
        nextPurchase=now+2
        local pos=GetRandomBuildPosition(id,home,10)
        local own=SiegeXFactorySpot and SiegeXFactorySpot(home)
        if not pos or math.abs(pos.y-(own or home).y)>2.5 or GetLocationForPoint(pos)~=GetLocationForPoint(home) then return end
        local room=GetLocationForPoint(pos)
        local power=room and GetPowerPointForLocation(room:GetName())
        if not power or not power:GetIsPowering() or not own and not approach(Pathing.GetClosestPoint(home) or home,pos) then return end
        if execute(com,node,com,pos,0) then
            openingUsed=true
            local built=nearest("RoboticsFactory",pos,2)
            if built and not built:GetIsBuilt() then built:SetConstructionComplete() end
        end
        return
    end
    openingUsed=true
    if not factory:GetIsBuilt() or not factory.deployed or factory.open or not GetIsUnitActive(factory)
        or factory:GetIsResearching() or busy(factory) then return end
    for _,rf in ipairs(GetEntitiesForTeam("RoboticsFactory",kTeam1Index)) do
        if rf:GetResearchingId()==kTechId.MAC then return end
    end
    local node=tree:GetTechNode(kTechId.MAC)
    if node and node:GetAvailable() then
        if not supplyAllows(kTechId.MAC,nil,home) then return end
        if #workers>0 then
            local reserve=budget(com,rules)
            if team:GetTeamResources()<GetCostForTech(kTechId.MAC)+reserve then return end
        end
        nextPurchase=now+3
        if execute(com,node,factory,Vector(0,0,0),0) and factory.ManufactureEntity and not factory.sxManufacture then
            -- TEH may clear the issuing player to nil during a commander swap.
            -- ManufactureEntity expects a numeric id even for an unowned MAC.
            local manufacture=factory.ManufactureEntity
            function factory:ManufactureEntity(...)
                if self.researchId==kTechId.MAC and self.researchingPlayerId==nil then
                    self.researchingPlayerId=Entity.invalidId
                end
                return manufacture(self,...)
            end
            factory.sxManufacture=true
        end
    end
end

-- Resource nodes. The game's own commander weighs one node at a time and allows itself four
-- extractors in the first three minutes and six in the first five. On a siege map every node the
-- marines can walk to while the front doors are shut is theirs, so all of those are taken at
-- once, and taken again when they are lost. Nodes past the doors stay the game's own business.
local nodeRound,nodeState,nodeCursor
local function hiveIsCloser(pos,length)
    for _,hive in ipairs(GetEntitiesForTeam("Hive",kTeam2Index)) do
        if hive:GetIsAlive() and not practice(hive) then
            -- The floor under a hive is a hole in the mesh. Start beside it.
            local from=hive:GetOrigin()
            for i=0,3 do
                local a=i*math.pi/2
                local query=from+Vector(math.cos(a)*6,-2,math.sin(a)*6)
                local floor=Pathing.GetClosestPoint(query)
                if floor and floor~=query then
                    local way=approach(floor,pos,false)
                    if way then
                        if way<length then return true end
                        break
                    end
                end
            end
        end
    end
    return false
end
local function nodeList(home)
    local list={}
    for _,point in ientitylist(Shared.GetEntitiesWithClassname("ResourcePoint")) do list[#list+1]=point end
    table.sort(list,function(a,b)
        local x,y=(a:GetOrigin()-home):GetLength(),(b:GetOrigin()-home):GetLength()
        if x~=y then return x<y end
        return a:GetId()<b:GetId()
    end)
    return list
end
local function takeNodes(rules,now)
    local start=rules:GetGameStartTime()
    if nodeRound~=start then nodeRound,nodeState,nodeCursor=start,{},0 end
    local team=rules:GetTeam1()
    local com=team:GetCommander()
    local home=team.startTechPoint and team.startTechPoint:GetOrigin()
    local open,_,sudden=SiegeXBotPhase(rules)
    if not home or sudden or com and lockedOut(com,kTechId.Extractor) then return end
    local list=nodeList(home)
    -- Which nodes are on the marines' side: asked while the doors are shut, one node per pass.
    if not open then
        for i=1,#list do
            local point=list[(nodeCursor+i-1)%#list+1]
            local info=nodeState[point:GetId()]
            if not info or (not info.own and now>=info.askAt) then
                nodeCursor=(nodeCursor+i)%#list
                local pos=point:GetOrigin()
                info=info or {}
                nodeState[point:GetId()]=info
                -- A failed look may only mean that the base is crowded. It is asked again.
                info.askAt=now+10
                local length=wayFromTeam(home,pos,false)
                info.own=length~=nil and not hiveIsCloser(pos,length)
                break
            end
        end
    end
    local node=team:GetTechTree():GetTechNode(kTechId.Extractor)
    if not node or not node:GetAvailable() or not nearest("InfantryPortal",home,math.huge,true) then return end
    local reserve=budget(com,rules)
    for _,point in ipairs(list) do
        local info=nodeState[point:GetId()]
        if info and info.own and not point:GetAttached() and now>=(info.tryAt or 0) then
            local pos=point:GetOrigin()
            info.why,info.detail=nil,nil
            local enemies=false
            for _,p in ipairs(GetEntitiesForTeamWithinRange("Player",kTeam2Index,pos,20)) do
                if p:GetIsAlive() and not practice(p) then enemies=true break end
            end
            if GetIsPointOnInfestation(pos) then
                info.why,info.tryAt="infestation covers it",now+3
            elseif enemies then
                info.why,info.tryAt="aliens are near it",now+3
            elseif team:GetTeamResources()<GetCostForTech(kTechId.Extractor)+reserve then
                info.why,info.detail="saving up",string.format("needs %d, has %d",GetCostForTech(kTechId.Extractor)+reserve,math.floor(team:GetTeamResources()))
                break
            elseif execute(com,node,com,pos,0) then
                -- If it is lost, wait a little before the next one.
                info.tryAt=now+15
            else
                info.why,info.tryAt="the game refused the extractor",now+4
            end
        end
    end
end
-- For the bot log: why a node of ours is free. Nothing for a node that is not ours.
function SiegeXMarineNodeWhy(point)
    if not config.botMarineNodes or nodeRound~=GetGamerules():GetGameStartTime() then return end
    local info=nodeState[point:GetId()]
    if not info then
        if not SiegeXBotPhase(GetGamerules()) then return "not looked at yet" end
        return
    end
    if not info.own then
        if not SiegeXBotPhase(GetGamerules()) then return "not on the marines' side of the doors" end
        return
    end
    return info.why or "about to be taken",info.detail
end

-- Command Stations. TEH's plan for siege maps upgrades only the ones there are, Standard first, and builds no new
-- one in a room with a Phase Gate, so a base with a second tech point never got its second.
local function stationOf(supply) return rawget(kTechId,(supply:gsub("Supply$","Station"))) end
local function chairWanted()
    for _,supply in ipairs(config.botMarineChairs or {}) do
        local id,station=rawget(kTechId,supply),stationOf(supply)
        if id and station then
            local had=false
            for _,cc in ipairs(GetEntitiesForTeam("CommandStation",kTeam1Index)) do
                if cc:GetIsAlive() and (cc:GetTechId()==station or cc.GetResearchingId and cc:GetResearchingId()==id) then had=true break end
            end
            if not had then return id end
        end
    end
end
function SiegeXChairRefused(id)
    for _,supply in ipairs(config.botMarineChairs or {}) do
        if rawget(kTechId,supply)==id then
            local wanted=chairWanted()
            return wanted~=nil and wanted~=id and "another Command Station upgrade comes first" or nil
        end
    end
end
local kChairResearch={ElectronicStation="MACEMPBlast",ExplosiveStation="GrenadeLauncherUpgrade",StandardStation="DragonBreath",ArmorStation="ArmorRegen"}
local stationTry={}
local function chairs(rules,now)
    local com=botCommander(rules)
    local team=rules:GetTeam1()
    local start=team.startTechPoint
    local _,_,sudden=SiegeXBotPhase(rules)
    if not com or not start or sudden then return end
    local tree,home,since=team:GetTechTree(),start:GetOrigin(),now-rules:GetGameStartTime()
    local reserve=budget(com,rules)
    local function buy(id,host,pos)
        local node=id and tree:GetTechNode(id)
        if not node or not node:GetAvailable() or node:GetResearched() and host~=com
            or team:GetTeamResources()<GetCostForTech(id)+reserve then return false end
        return execute(com,node,host,pos,0)
    end
    local unbuilt=false
    for _,cc in ipairs(GetEntitiesForTeam("CommandStation",kTeam1Index)) do
        if cc:GetIsAlive() then
            if not cc:GetIsBuilt() then unbuilt=true
            elseif cc.GetTechId and not busy(cc) then
                if cc:GetTechId()==kTechId.CommandStation then
                    if buy(chairWanted(),cc,cc:GetOrigin()) then return end
                else
                    local research=kChairResearch[EnumToString(kTechId,cc:GetTechId())]
                    local id=research and rawget(kTechId,research)
                    local node=id and tree:GetTechNode(id)
                    if node and not node:GetResearching() and buy(id,cc,cc:GetOrigin()) then return end
                end
            end
        end
    end
    local from=config.botMarineBaseStations or 0
    if from<=0 or since<from or unbuilt or not (spot and nearest("PhaseGate",spot,14,true) or since>from+60) then return end
    local room=start.GetLocationName and start:GetLocationName()
    local best,distance
    for _,point in ientitylist(Shared.GetEntitiesWithClassname("TechPoint")) do
        local pos=point:GetOrigin()
        local d=(pos-home):GetLength()
        if point~=start and not point:GetAttached() and d<40 and (d<20 or room and room~="" and point:GetLocationName()==room)
            and now>=(stationTry[point:GetId()] or 0) and not GetIsPointOnInfestation(pos) and (not best or d<distance) then
            best,distance=point,d
        end
    end
    if best then
        stationTry[best:GetId()]=now+8
        for _,p in ipairs(GetEntitiesForTeamWithinRange("Player",kTeam2Index,best:GetOrigin(),20)) do
            if p:GetIsAlive() and not practice(p) then return end
        end
        buy(kTechId.CommandStation,com,best:GetOrigin())
    end
end

local nextBuild,nextFront,nextMac,nextNodes=0,0,0,0
local nextChairs=0
local dispatched=false
local parts={[builders]="builders",[robotics]="robotics",[chairs]="command stations",[front]="front",[takeNodes]="resource nodes"}
local function tick(fn,rules,now,interval)
    local ok,err
    if debugLog then debugLog.about=parts[fn] ok,err=debugLog.time("SiegeX marine rules",pcall,fn,rules,now) else ok,err=pcall(fn,rules,now) end
    if not ok then
        Shared.Message("[SiegeX bots] "..tostring(err))
        return now+10
    end
    if fn==front and search and not spot and (mode=="front" or mode=="prepare") then return now+.15 end
    return now+(interval or 1)
end
local routeRound,routeFront,routeSiege,routeSecond
-- A commander bot somebody else put on its team (CommNom does when the game's own join is refused) never gets the
-- mark the game's join sets, and without it CommanderBot never runs its brain: no labs, no upgrades, all round.
local function wakeCommanders()
    for _,bot in ipairs(gCommanderBots or {}) do
        if bot.teamJoined==false and bot.GetPlayer then
            local p=bot:GetPlayer()
            if p and bot.team and bot.team>0 and p:GetTeamNumber()==bot.team then
                bot.teamJoined=true
                log("Commander bot "..p:GetName().." was put on team "..bot.team.." from outside; its brain is switched on")
            end
        end
    end
end
Event.Hook("UpdateServer",function()
    wakeCommanders()
    local now=Shared.GetTime()
    if now<nextBuild and now<nextFront and now<nextNodes and (not config.botMarineMAC or now<nextMac) then return end
    local rules=GetGamerules()
    if not rules or not rules:GetGameStarted() then
        round=nil
        nextBuild,nextFront,nextMac,nextNodes=now+1,now+1,now+1,now+1
        return
    end
    if mapPlan() or not botCommander(rules) then
        if not dispatched then
            nextBuild,nextFront,nextMac,nextNodes=now+1,now+1,now+1,now+1
            return
        end
        dispatched=false
        for _,mac in ipairs(GetEntitiesForTeam("MAC",kTeam1Index)) do
            local order=mac:GetCurrentOrder()
            if order and (rawequal(order,mac.sxWork) or rawequal(order,mac.sxEscort) or rawequal(order,mac.sxReturn)) then mac:ClearCurrentOrder() end
            mac.sxWork,mac.sxEscort,mac.sxRetry,mac.sxReturn=nil,nil,nil,nil
        end
        if lastCommander then
            rally(nil)
            lastCommander=nil
        end
        for _,p in ipairs(GetEntitiesForTeam("Marine",kTeam1Index)) do
            if p.sxBuild and rawequal(p:GetCurrentOrder(),p.sxBuild) then p:ClearCurrentOrder() end
            p.sxBuild,p.sxApproach=nil,nil
        end
        nextBuild,nextFront,nextMac,nextNodes=now+1,now+1,now+1,now+1
        return
    end
    local start=rules:GetGameStartTime()
    local opened,siege=SiegeXBotPhase(rules)
    local second=rules.GetSecondSiegeDoorsOpen and rules:GetSecondSiegeDoorsOpen()
    if not dispatched or start~=routeRound or opened~=routeFront or siege~=routeSiege or second~=routeSecond then
        routeRound,routeFront,routeSiege,routeSecond=start,opened,siege,second
        routeEpoch=routeEpoch+1
    end
    dispatched=true
    remaining=12
    if now>=nextBuild then nextBuild=config.botMarineBuild and tick(builders,rules,now) or now+1 end
    remaining=remaining+4
    if config.botMarineMAC and now>=nextMac then nextMac=tick(robotics,rules,now,.25) end
    if now>=nextChairs or nextChairs-now>10 then nextChairs=tick(chairs,rules,now,2) end
    if now>=nextFront then nextFront=config.botMarineFront and tick(front,rules,now) or now+1 end
    if now>=nextNodes then nextNodes=config.botMarineNodes and tick(takeNodes,rules,now) or now+1 end
end)
