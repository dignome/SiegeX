local F = SiegeXFieldBots
-- One filter for both clocks. Keep TEH's own team memory and cloak filtering.
local frontClosed, siegeClosed, volumes = false, false, {}
local nextCheck,nextSweep = 0,0
local revision

local function hidden(ent)
    if not ent or not HasMixin(ent, "Team") or ent:GetTeamNumber() ~= kTeam1Index then return false end
    if frontClosed then return true end
    if siegeClosed and revision==SiegeXMaidRevision then
        for _, volume in ipairs(volumes) do
            if volume:GetIsPointInside(ent:GetOrigin()) then return true end
        end
    end
    return false
end

function F.hidden(ent)
    return (frontClosed or siegeClosed) and F.enabled() and hidden(ent)
end

-- NS2 copies inherited methods when defining the subclass.
local AlienBrain = AlienTeamBrain or TeamBrain
local add = AlienBrain.AddKnownEntity
function AlienBrain:AddKnownEntity(id, ...)
    if self.teamNumber == kTeam2Index and (frontClosed or siegeClosed) and F.hidden(Shared.GetEntity(id)) then return end
    return add(self, id, ...)
end

local update = AlienBrain.UpdateMemoryOfEntity
function AlienBrain:UpdateMemoryOfEntity(ent, ...)
    if self.teamNumber == kTeam2Index and F.hidden(ent) then return end
    return update(self, ent, ...)
end

-- TEH deliberately sends idle marines and Exos to the next closed door
-- even with no enemy memories. Preserve real hive routes and front staging.
local secondClosed=false
local secondVolumes={}
local function marineRules()
    if not F.enabled() or not kSiegeConfig.botSiegeRoomBlind
        or rawget(_G,"kSiegeMapHasMarinePlan") or rawget(_G,"SlopsiegeCommanderOpening")
        or rawget(_G,"SlopsiegeSiegeCommander") then return false end
    for _,map in ipairs(kSiegeConfig.botMarinePlanMaps or {}) do
        if map==Shared.GetMapName() then return false end
    end
    return true
end

local function protected(ent)
    if not ent or not ent.GetTeamNumber or ent:GetTeamNumber()~=kTeam2Index then return false end
    if revision==SiegeXMaidRevision then
        if siegeClosed then
            for _,v in ipairs(volumes) do
                if v:GetIsPointInside(ent:GetOrigin()) then return true end
            end
        end
        if secondClosed then
            for _,v in ipairs(secondVolumes) do
                if v:GetIsPointInside(ent:GetOrigin()) then return true end
            end
        end
    end
    if siegeClosed and ent.GetLocationName then
        if SiegeXIsSiegeRoomName(ent:GetLocationName()) then return true end
    elseif secondClosed and ent.GetLocationName and SiegeXIsSecondSiegeRoomName(ent:GetLocationName()) then return true
    end
    return false
end

local function marineHidden(ent)
    return (siegeClosed or secondClosed) and protected(ent) and marineRules()
end

local MarineBrain=MarineTeamBrain or TeamBrain
local marineAdd,marineUpdate=MarineBrain.AddKnownEntity,MarineBrain.UpdateMemoryOfEntity
function MarineBrain:AddKnownEntity(id,...)
    if self.teamNumber==kTeam1Index and (siegeClosed or secondClosed) and marineHidden(Shared.GetEntity(id)) then return end
    return marineAdd(self,id,...)
end
function MarineBrain:UpdateMemoryOfEntity(ent,...)
    if self.teamNumber==kTeam1Index and marineHidden(ent) then return end
    return marineUpdate(self,ent,...)
end

local function marineBot(p)
    return (siegeClosed or secondClosed) and p and p:GetTeamNumber()==kTeam1Index
        and p:GetIsVirtual() and marineRules()
end

local function lockedDoor(ent)
    local kind=ent and tonumber(ent.type)
    if kind==kSecondSiegeDoorType then return secondClosed or siegeClosed end
    return siegeClosed and (not kind or kind==kSiegeDoorType)
end

-- A sound or a teammate can reveal a target outside the protected room.
-- Reject the shot for this bot only if a shut siege door itself blocks it.
local function blockedAttack(p,threat)
    local mem=threat.memory or threat
    local ent=mem.entId and Shared.GetEntity(mem.entId)
    if not ent then return false end
    if protected(ent) then return true end
    if not p.GetEyePos or not ent.GetOrigin then return false end
    local goal=ent.GetEngagementPoint and ent:GetEngagementPoint() or ent:GetOrigin()
    local trace=Shared.TraceRay(p:GetEyePos(),goal,CollisionRep.Damage,PhysicsMask.Bullets,EntityFilterOne(p))
    local hit=trace.entity
    return hit and hit:isa("FuncDoor") and not hit:GetIsOpened() and lockedDoor(hit)
end

if TEHSiegeRoute then
    local search=TEHSiegeRoute
    -- TEH tries up to 25 paths round a hive and as many round each shut door, every three seconds for each bot. A path
    -- that does not exist costs the most, as the whole mesh is looked through: 12 to 40 ms together (logs of 2026-12-30).
    -- So nothing is asked whose answer is thrown away below: a hive behind shut siege doors, and those doors.
    local kHive,kDoor=9.1,8.1       -- metres round them in which TEH asks for points
    local doorsAt,free,locked=-1,{},{}
    local function near(a,b,range)
        local x,z=a.x-b.x,a.z-b.z
        return x*x+z*z<=range*range
    end
    local function lookAtDoors()
        local now=Shared.GetTime()
        if now>=doorsAt and now-doorsAt<0.5 then return end
        doorsAt,free,locked=now,{},{}
        for _,door in ientitylist(Shared.GetEntitiesWithClassname("FuncDoor")) do
            if not (door.GetIsOpened and door:GetIsOpened()) then
                local list=lockedDoor(door) and locked or free
                list[#list+1]=door:GetOrigin()
            end
        end
    end
    -- sg_atcs has ten door leaves: one bot asked for 206 to 260 paths in one tick, 30 to 39 ms (2026-12-30). So a search goes
    -- on over several ticks, kPerCall paths at a time and kPerTick for all bots together. Until it is done the bot keeps
    -- the answer it had. A point one bot found no way to is not asked for again from near by for a few seconds.
    local kPerCall,kPerTick=15,30
    local kStale,kDead,kSame=6,6,12     -- seconds a search may take and a dead end is remembered, metres that count as near by
    local kSlack=4                      -- TEH takes a path that ends within 2.5 m of the point
    local tickAt,left,dead,signature=-1,0,{},nil
    local function key(to)
        return math.floor(to.x*5+.5)+math.floor(to.z*5+.5)*1e5+math.floor(to.y+.5)*1e10
    end
    local function deadEnd(state,from,to,now)
        local d=dead[key(to)]
        if d and now>=d.at and now-d.at<kDead and (d.from-from):GetLength()<=kSame and math.abs(d.from.y-from.y)<2.5 then return true end
        -- A path that stops far short tells of the points round its goal as well.
        for _,f in ipairs(state.short) do
            if (f.to-to):GetLength()+kSlack<f.gap then return true end
        end
        return false
    end
    local function sparing(p,refuse)
        local now=Shared.GetTime()
        if now~=tickAt then tickAt,left=now,kPerTick end
        lookAtDoors()
        if signature~=#free*100+#locked then signature,dead=#free*100+#locked,{} end
        local state=p.sxRoute
        if not state then state={} p.sxRoute=state end
        if not state.co or now<state.at or now-state.at>kStale then
            state.co,state.at,state.short=coroutine.create(search),now,{}
        end
        state.mine,state.refuse=math.min(left,kPerCall),refuse
        local native=Pathing.GetPathPoints
        state.native=native
        Pathing.GetPathPoints=function(from,to,points,...)
            if state.refuse and state.refuse(to) then return false end
            if deadEnd(state,from,to,Shared.GetTime()) then return false end
            while state.mine<=0 do coroutine.yield() end
            state.mine,left=state.mine-1,left-1
            local found=state.native(from,to,points,...)
            local last=found and points and points[#points]
            local gap=last and (last-to):GetLength()
            if not gap or gap>2.5 then
                dead[key(to)]={from=Vector(from),at=Shared.GetTime()}
                if gap and gap>kSlack then state.short[#state.short+1]={to=Vector(to),gap=gap} end
            end
            return found
        end
        local ok,mode,point,ent=coroutine.resume(state.co,p)
        Pathing.GetPathPoints=native
        if not ok then state.co=nil error(mode,0) end
        if coroutine.status(state.co)=="dead" then
            state.co,state.mode,state.point,state.id=nil,mode,point,ent and ent:GetId()
            return mode,point,ent
        end
        ent=state.mode and state.id and Shared.GetEntity(state.id)
        if not ent or state.mode=="door" and ent.GetIsOpened and ent:GetIsOpened() or state.mode~="door" and not ent:GetIsAlive() then return nil end
        return state.mode,state.point,ent
    end
    local function route(p)
        if not marineBot(p) then
            if p and p:GetIsVirtual() and F.enabled() then return sparing(p) end
            return search(p)
        end
        local origin,hive,best=p:GetOrigin()
        for _,ent in ipairs(GetEntitiesForTeam("Hive",kTeam2Index)) do
            if ent:GetIsAlive() then
                local d=(ent:GetOrigin()-origin):GetLength()
                if not best or d<best then hive,best=ent,d end
            end
        end
        if not hive or not marineHidden(hive) then return sparing(p) end
        lookAtDoors()
        if #free==0 then return nil end
        local at=hive:GetOrigin()
        return sparing(p,function(to)
            for _,door in ipairs(free) do if near(to,door,kDoor) then return false end end
            if near(to,at,kHive) then return true end
            for _,door in ipairs(locked) do if near(to,door,kDoor) then return true end end
            return false
        end)
    end
    function TEHSiegeRoute(p)
        local mode,point,ent=route(p)
        if not mode or not marineBot(p) then return mode,point,ent end
        if mode=="door" then
            if lockedDoor(ent) then return nil end
        elseif mode=="fallback" or marineHidden(ent) then
            return nil
        end
        return mode,point,ent
    end

    -- TEH's older patrol/shop fallback walks straight to a door without
    -- consulting TEHSiegeRoute. It has neither a threat nor a route point.
    if kMarineBrainActions then
        for i,evaluate in ipairs(kMarineBrainActions) do
            kMarineBrainActions[i]=function(bot,brain,p,...)
                local action=evaluate(bot,brain,p,...)
                if type(action)~="table" or (action.weight or 0)<=0
                    or (action.name~="AttackStructures" and action.name~="AttackLifeforms")
                    or not marineBot(p) or bot:GetPlayerOrder() then return action end
                if action.threat then
                    if not blockedAttack(p,action.threat) then return action end
                elseif action.name~="AttackStructures" or action.tehPoint
                    or not GetGamerules():GetFrontDoorsOpen() then return action end
                return {name=action.name,weight=0}
            end
        end
    end
end

local function updateMarines(wasClosed,wasSecond,sweep)
    if not (wasClosed or wasSecond or siegeClosed or secondClosed) or not marineRules() then return end
    local brain=GetTeamBrain(kTeam1Index)
    if not brain or brain.teamNumber~=kTeam1Index then return end
    if (wasClosed and not siegeClosed) or (wasSecond and not secondClosed) then
        -- Re-check actual sight, never inject an unseen target on opening.
        for _,ent in ipairs(GetEntitiesWithMixin("MapBlip")) do
            if ent.GetLocationName and ent.GetMapBlipInfo and HasMixin(ent,"Team")
                and ent:GetTeamNumber()==kTeam2Index then UpdateEntityForTeamBrains(ent) end
        end
    end
    if not sweep or not (siegeClosed or secondClosed) then return end
    local remove={}
    for _,mem in ipairs(brain.entMemories or {}) do
        if mem.entId and protected(Shared.GetEntity(mem.entId)) then remove[#remove+1]=mem.entId end
    end
    for _,id in ipairs(remove) do brain:DeleteKnownEntity(id) end
end

function F.updateDoors()
    local now = Shared.GetTime()
    if now < nextCheck then return end
    nextCheck = now + 0.5
    local beforeFront, beforeSiege, beforeSecond = frontClosed, siegeClosed, secondClosed
    secondClosed=false
    frontClosed, siegeClosed = false, false
    if F.enabled() then
        local rules = GetGamerules()
        local front = rules:GetSiegeDoorTimes()
        local _, siegeOpen = SiegeXBotPhase(rules)
        local elapsed = now - rules:GetGameStartTime()
        frontClosed = kSiegeConfig.botDoorBlind and not siegeOpen and elapsed < (front or 0) - kSiegeConfig.botDoorBlindLead
        siegeClosed = kSiegeConfig.botSiegeRoomBlind and not siegeOpen
        secondClosed=kSiegeConfig.botSiegeRoomBlind and rules.GetSecondSiegeDoorTime
            and rules:GetSecondSiegeDoorTime() and not rules:GetSecondSiegeDoorsOpen() or false
    end
    if beforeSiege ~= siegeClosed or beforeSecond~=secondClosed or revision~=SiegeXMaidRevision then
        nextSweep=0
        revision=SiegeXMaidRevision
        volumes,secondVolumes = {},{}
        if siegeClosed or secondClosed then
            for _, maid in ientitylist(Shared.GetEntitiesWithClassname("FuncMaid")) do
                if maid.type == kSiegeDoorType and maid.worldToObjCoords then
                    volumes[#volumes+1] = maid
                elseif maid.type==kSecondSiegeDoorType and maid.worldToObjCoords then
                    secondVolumes[#secondVolumes+1]=maid
                end
            end
        end
    end
    updateMarines(beforeSiege,beforeSecond,now>=nextSweep)
    if not (beforeFront or beforeSiege or frontClosed or siegeClosed) then
        if secondClosed and now>=nextSweep then nextSweep=now+1.5 end
        return
    end
    local brain = GetTeamBrain(kTeam2Index)
    if not brain then return end
    if (beforeFront and not frontClosed) or (beforeSiege and not siegeClosed) then
        -- Reapply normal sight rules without revealing unseen enemies.
        if GetGamerules():GetGameStarted() then
            -- Only marine entities were hidden. TeamBrain adds the id before
            -- reading its location, so never feed it locationless marker blips.
            for _, ent in ipairs(GetEntitiesWithMixin("MapBlip")) do
                if ent.GetLocationName and ent.GetMapBlipInfo and HasMixin(ent, "Team")
                    and ent:GetTeamNumber() == kTeam1Index then
                    UpdateEntityForTeamBrains(ent)
                end
            end
        end
    end
    if not frontClosed and not siegeClosed then return end
    -- AddKnownEntity and UpdateMemoryOfEntity already reject hidden contacts.
    -- Sweep on transitions and periodically for entities that crossed the boundary.
    if beforeFront==frontClosed and beforeSiege==siegeClosed and now<nextSweep then return end
    nextSweep=now+1.5
    local forget = {}
    for _, mem in ipairs(brain.entMemories or {}) do
        if mem.entId and hidden(Shared.GetEntity(mem.entId)) then forget[#forget+1] = mem.entId end
    end
    for _, id in ipairs(forget) do brain:DeleteKnownEntity(id) end
end
