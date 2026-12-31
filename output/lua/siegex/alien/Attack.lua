-- Siege for build 347: a bot alien commander's attack target, from the front doors to the siege doors.
--
-- Alien bots go to the commander's threat markers (see Siege.lua). From the moment the
-- front doors open until the siege doors open, a bot alien commander keeps a threat marker every
-- botAlienAttackRenew seconds on the marine target nearest its hives on foot: any marine
-- structure that is built or being built (blueprints do not count), a power node that is socketed
-- (built or not), or a marine player. Only what the aliens have seen counts, sighted by a player, a
-- Drifter or anything else of theirs: a structure stays known until it is destroyed, a player only
-- while in sight. So the marines can still put something up unseen. The marines' forward position
-- (the place below) is known all the same while it is established: its structures within
-- botAlienAttackRange of the place are targets, seen or not. A scouting Drifter goes ahead
-- one room at a time to find them (see UpdateScout); with nothing marine to go for, the bots follow
-- it, one room behind, once it is past the marines' front. So the bots take the marines' positions one
-- after another, from their
-- side towards the marine base. With no such structure standing, the marker goes to the marines'
-- front: the map's own spot (botAlienAttackSpot, else botMarineFrontSpot, in sg_Config.lua), else
-- the forward position the marine bots picked this round (MarineBots.lua), else the front
-- door nearest the aliens' hives. When the siege doors open, Siege.lua's waypoints on
-- the Command Stations take over. Every change of target is logged ("attack target: ...").
-- botAlienAttack = false in sg_Config.lua switches it off.

local A = SiegeXAlienBots

if not Server or kSiegeConfig.botAlienAttack == false then
    return
end

local kCheckInterval = 2
local state = { }

local function Note(text)
    if SiegeXBotDebug then SiegeXBotDebug.note(2,text) end
    if kSiegeConfig.botAlienLog then
        Shared.Message("[SiegeX bots] aliens: SiegeX " .. text)
    end
end

local function GetFloor(point)

    local query = Vector(point.x, point.y + 0.37, point.z)
    local found = Pathing.GetClosestPoint(query)

    if not found or (found - query):GetLength() < 0.001 or (found - query):GetLengthXZ() > 1.5 or math.abs(found.y - point.y) > 2 then
        return nil
    end
    return found

end

local function GetFloorBeside(origin)

    for step = 1, 8 do
        local angle = step * math.pi / 4
        local floor = GetFloor(Vector(origin.x + math.cos(angle) * 3, origin.y, origin.z + math.sin(angle) * 3))
        if floor then
            return floor
        end
    end

    return GetFloor(origin)

end

local function GetSpot()

    local config = kSiegeConfig
    local map = Shared.GetMapName and Shared.GetMapName() or ""
    local own = (config.botAlienAttackSpot and config.botAlienAttackSpot[map])

    if own then
        return Vector(own[1], own[2], own[3]), "the map's spot"
    end

    -- A map with no spot of its own: the forward position the marine bots picked this round
    -- (MarineBots.lua) ...
    local front = SiegeXMarineFrontSpot and SiegeXMarineFrontSpot()
    if front then
        return Vector(front), "the marines' forward position"
    end
    local fallback = config.botMarineFrontSpot and config.botMarineFrontSpot[map]
    if fallback then return Vector(fallback[1], fallback[2], fallback[3]), "configured marine front" end
    -- ... or else the front door nearest to the aliens' hives: the target then goes by the marine
    -- structure nearest to it, and on from there.
    local best, bestDistance
    for _, door in ientitylist(Shared.GetEntitiesWithClassname("FuncDoor")) do
        if (tonumber(door.type) or kFrontDoorType) == kFrontDoorType then
            for _, hive in ipairs(GetEntitiesForTeam("Hive", kTeam2Index)) do
                local distance = (door:GetOrigin() - hive:GetOrigin()):GetLength()
                if not bestDistance or distance < bestDistance then
                    best, bestDistance = door, distance
                end
            end
        end
    end

    return best and Vector(best:GetOrigin()) or nil, "the front door nearest the hives"

end

-- The marine structure nearest the aliens on foot: built or being built (no blueprints), and power
-- nodes that are socketed, built or not. Walking distances from the nearest hive are kept for a
-- while per structure (a path across a siege map is not cheap).
local kWalkCacheTime = 20
local walkCache=setmetatable({}, {__mode="k"})

local function GetHiveFloors()
    local floors = { }
    for _, hive in ipairs(GetEntitiesForTeam("Hive", kTeam2Index)) do
        if hive:GetIsAlive() then
            local attached = hive.GetAttached and hive:GetAttached()
            local floor = Pathing.GetClosestPoint(attached and attached:GetOrigin() or hive:GetOrigin())
            if floor then
                floors[#floors + 1] = floor
            end
        end
    end
    return floors
end

local function GetWalk(from, to)
    local points = PointArray()
    if not Pathing.GetPathPoints(from, to, points) or #points == 0 then
        return nil
    end
    local last = points[#points]
    if (last - to):GetLengthXZ() > 3 or math.abs(last.y - to.y) > 3 then
        return nil      -- the path stops short: not reachable on foot
    end
    local total, prev = 0, from
    for i = 1, #points do
        total = total + (points[i] - prev):GetLength()
        prev = points[i]
    end
    return total
end

local function GetIsCandidate(structure)
    if A.practice(structure) or not structure:GetIsAlive() or A.blocked(structure:GetOrigin()) then
        return false
    end
    if structure:isa("PowerPoint") then
        return structure.GetIsSocketed and structure:GetIsSocketed() or false
    end
    if structure.GetIsGhostStructure and structure:GetIsGhostStructure() then
        return false        -- a blueprint
    end
    if structure.GetIsBuilt and structure:GetIsBuilt() then
        return true
    end
    return structure.GetBuiltFraction and structure:GetBuiltFraction() > 0 or false
end

-- What the aliens have seen this round: marine structures that were sighted (by an alien player,
-- a Drifter, or anything else of the aliens' that gives sight) are remembered until destroyed.
-- Only those can become the attack target, so the marines can still put something up unseen.
local known = { }           -- entity id -> true
local knownRound

local function UpdateKnown(roundStart)
    if knownRound ~= roundStart then
        known, knownRound = { }, roundStart
    end
    for _, structure in ipairs(GetEntitiesWithMixinForTeam("Construct", kTeam1Index)) do
        if not known[structure:GetId()] and structure.GetIsSighted and structure:GetIsSighted() then
            known[structure:GetId()] = true
        end
    end
end

-- For Flank.lua.
function A.knowsMarine(structure)
    return GetIsCandidate(structure) and (kSiegeConfig.botAlienAttackSightedOnly == false or known[structure:GetId()] == true)
end

-- The marines' front counts as established only while marine structures (built or being built,
-- socketed power nodes) stand within botAlienAttackRange of it. The place itself is picked once a
-- round, so without this the aliens kept going back to a front they had already taken.
local function GetIsFrontEstablished(place)
    if not place then
        return false
    end
    local range = kSiegeConfig.botAlienAttackRange or 25
    for _, structure in ipairs(GetEntitiesWithMixinForTeamWithinRange("Construct", kTeam1Index, place, range)) do
        if GetIsCandidate(structure) then
            return true
        end
    end
    return false
end

-- For Front.lua: do the marines hold their front? nil without one. Extractors and power nodes alone do not hold it.
function A.marineFront()
    local own = kSiegeConfig.botMarineFrontSpot and kSiegeConfig.botMarineFrontSpot[Shared.GetMapName()]
    local spot = SiegeXMarineFrontSpot and SiegeXMarineFrontSpot() or own and Vector(own[1], own[2], own[3])
    if not spot then return end
    for _, ent in ipairs(GetEntitiesWithMixinForTeamWithinRange("Construct", kTeam1Index, spot, kSiegeConfig.botAlienAttackRange or 25)) do
        if not ent:isa("Extractor") and not ent:isa("PowerPoint") and not ent:isa("MAC") and not ent:isa("ARC")
            and GetIsCandidate(ent) and (not ent.GetIsBuilt or ent:GetIsBuilt()) then return Vector(spot), true end
    end
    return Vector(spot), false
end

-- Retain only identities and copied positions across passes. Recheck visibility
-- and ownership before committing a marker, including after a player swap.
local function eligible(ent,player,spot)
    if ent:GetTeamNumber()~=kTeam1Index then return false end
    if player then
        return not A.practice(ent) and ent:GetIsAlive() and not ent:isa("Commander")
            and not A.blocked(ent:GetOrigin()) and (kSiegeConfig.botAlienAttackSightedOnly==false
            or (ent.GetIsSighted and ent:GetIsSighted()))
    end
    local front=spot and (ent:GetOrigin()-spot):GetLength()<=(kSiegeConfig.botAlienAttackRange or 25)
    return GetIsCandidate(ent) and (kSiegeConfig.botAlienAttackSightedOnly==false or known[ent:GetId()] or front)
end

local function GetNearestMarineTarget(now,spot)
    local scan=state.scan
    if not scan then
        local hives=GetHiveFloors()
        if #hives==0 then return end
        scan={hives=hives,items={},i=1,updated=now,spot=spot}
        state.scan=scan
        local function add(ent,player)
            if not eligible(ent,player,spot) then return end
            local id=ent:GetId()
            local kept=not player and walkCache[ent]
            local item={id=id,entity=ent,player=player,from=1}
            if kept and now-kept.time<kWalkCacheTime then
                item.length,item.done=kept.length,true
            end
            scan.items[#scan.items+1]=item
        end
        for _,ent in ipairs(GetEntitiesWithMixinForTeam("Construct",kTeam1Index)) do add(ent,false) end
        if kSiegeConfig.botAlienAttackPlayers~=false then
            for _,p in ipairs(GetEntitiesForTeam("Player",kTeam1Index)) do add(p,true) end
        end
    end
    scan.updated=now
    local budget=5
    while scan.i<=#scan.items do
        local t=scan.items[scan.i]
        if not t.done and rawequal(Shared.GetEntity(t.id),t.entity) then
            if budget==0 then return nil,nil,true end
            local goal=Pathing.GetClosestPoint(t.entity:GetOrigin())
            while goal and t.from<=#scan.hives do
                if budget==0 then return nil,nil,true end
                local walk=GetWalk(scan.hives[t.from],goal)
                if walk and (not t.length or walk<t.length) then t.length=walk end
                t.from,budget=t.from+1,budget-1
            end
            if not t.player then walkCache[t.entity]={time=now,length=t.length} end
        end
        scan.i=scan.i+1
    end
    state.scan=nil
    -- No way on foot to any of them: the straight lines, sooner than no target at all.
    local any=false
    for _,t in ipairs(scan.items) do any=any or t.length~=nil end
    for _,t in ipairs(any and {} or scan.items) do
        if rawequal(Shared.GetEntity(t.id),t.entity) then
            for _,hive in ipairs(scan.hives) do t.length=math.min(t.length or math.huge,(t.entity:GetOrigin()-hive):GetLength()) end
            t.straight=true
        end
    end
    local best
    for _,t in ipairs(scan.items) do
        if t.length and (not best or t.length<best.length) and rawequal(Shared.GetEntity(t.id),t.entity)
            and eligible(t.entity,t.player,spot) then best=t end
    end
    if best then
        return best.entity,string.format("nearest marine %s (%.0f m from hive %s)",best.entity:GetClassName(),best.length,best.straight and "in a straight line, no way on foot" or "on foot")
    end
end

-- The scouting Drifter: one Drifter goes ahead room by room along the way on foot from the hives
-- to the marines' Command Station, so the commander gets to see what the marines have put up.
-- It probes one room at a time: it stays kScoutDwell seconds in a room before it goes on to the
-- next, and it goes no further than the room just short of the nearest room where the aliens know
-- of marine structures (or the marines' forward position). When those are destroyed it moves on
-- into that room and beyond; when new ones turn up behind it, it goes back. It keeps doing so until
-- the siege doors open (then it goes to the siege room, see UpdateSiegeScout), and a new Drifter takes over when it dies (after two Drifters lost on the
-- way to the same room the next one waits a room short for kScoutHoldTime seconds).
-- botAlienScout = false switches it off.
local kScoutArrive = 5          -- metres from a room's point that count as there
local kScoutReorder = 4         -- seconds between move orders
local kScoutHoldTime = 90       -- seconds a Drifter waits one room short after two were lost ahead
local kScoutDwell = 6           -- seconds a Drifter looks around a room before it goes on

local function BuildScoutRoute()
    local hives = GetHiveFloors()
    local stations = GetEntitiesForTeam("CommandStation", kTeam1Index)
    if #hives == 0 or #stations == 0 then
        return nil
    end
    local goal = Pathing.GetClosestPoint(stations[1]:GetOrigin())
    local points = PointArray()
    if not goal or not Pathing.GetPathPoints(hives[1], goal, points) or #points == 0 then
        return nil
    end
    local route, lastName = { }, nil
    for i = 1, #points, 3 do
        local location = GetLocationForPoint(points[i] + Vector(0, 0.5, 0))
        local name = location and location:GetName() or ""
        if name ~= "" and name ~= lastName then
            -- the room's point: a little way in from where the way enters it
            local inside = points[math.min(#points, i + 12)]
            route[#route + 1] = { name = name, point = Vector(inside) }
            lastName = name
        end
    end
    return route
end

-- The route index of the room a point is in (the room's name on the route, else the nearest
-- room point within 30 m).
local function GetRouteIndex(route, point)
    local location = GetLocationForPoint(point + Vector(0, 0.5, 0))
    local name = location and location:GetName() or ""
    if name ~= "" then
        for i, room in ipairs(route) do
            if room.name == name then
                return i
            end
        end
    end
    local best, bestDistance
    for i, room in ipairs(route) do
        local distance = (room.point - point):GetLength()
        if distance <= 30 and (not bestDistance or distance < bestDistance) then
            best, bestDistance = i, distance
        end
    end
    return best
end

-- The nearest room along the route holding marine structures the aliens know of (or the marines'
-- forward position), and its name.
local function GetMarineRoomIndex(route)
    local nearest
    for _, structure in ipairs(GetEntitiesWithMixinForTeam("Construct", kTeam1Index)) do
        if known[structure:GetId()] and GetIsCandidate(structure) then
            local index = GetRouteIndex(route, structure:GetOrigin())
            if index and (not nearest or index < nearest) then
                nearest = index
            end
        end
    end
    local front = SiegeXMarineFrontSpot and SiegeXMarineFrontSpot()
    if front and GetIsFrontEstablished(front) then
        local index = GetRouteIndex(route, front)
        if index and (not nearest or index < nearest) then
            nearest = index
        end
    end
    return nearest
end

local function currentScout()
    local ent=state.scoutId and Shared.GetEntity(state.scoutId)
    if ent and rawequal(ent,state.scout) and ent:isa("Drifter")
        and ent:GetTeamNumber()==kTeam2Index and ent:GetIsAlive() and not A.practice(ent) then return ent end
end

local function UpdateScout(now)

    if kSiegeConfig.botAlienScout == false then
        return
    end

    if not state.route then
        if now < (state.routeRetryAt or 0) then
            return
        end
        state.route = BuildScoutRoute()
        if not state.route or #state.route == 0 then
            state.route = nil
            state.routeRetryAt = now + 10
            return
        end
        state.scoutAt = 0           -- the furthest room along the route a Drifter has reached and looked around
        state.scoutGoal = 1         -- the room the Drifter is going to
        local names = { }
        for _, room in ipairs(state.route) do
            names[#names + 1] = room.name
        end
        Note("scouting route for the Drifter: " .. table.concat(names, " > "))
    end

    local route = state.route

    if state.scoutCap and now >= (state.scoutCapUntil or 0) then
        state.scoutCap = nil
    end

    -- How far the Drifter may go: one room short of the nearest room with known marine structures.
    local marineRoom = GetMarineRoomIndex(route)
    local desired = marineRoom and math.max(1, marineRoom - 1) or #route
    if state.scoutCap then
        desired = math.min(desired, state.scoutCap)
    end
    if state.lastDesired ~= desired then
        state.lastDesired = desired
        if marineRoom then
            Note(string.format("scouting Drifter goes no further than %s: the aliens know of marines in %s",
                route[desired].name, route[marineRoom].name))
        else
            Note(string.format("scouting Drifter may go on as far as %s: no marines known along the way", route[desired].name))
        end
    end

    local drifter = currentScout()
    if not drifter or not drifter:GetIsAlive() then
        if state.scoutId then
            state.scoutId,state.scout = nil,nil
            local lostAt = state.scoutGoal
            local onTheWay = lostAt > state.scoutAt
            if onTheWay then
                state.scoutDeaths = state.scoutDeaths or { }
                state.scoutDeaths[lostAt] = (state.scoutDeaths[lostAt] or 0) + 1
                if state.scoutDeaths[lostAt] >= 2 then
                    -- two Drifters lost on the way to the same room: hold one room short for a while
                    state.scoutCap, state.scoutCapUntil = math.max(1, lostAt - 1), now + kScoutHoldTime
                    state.scoutDeaths[lostAt] = 0
                end
            end
            Note(string.format("lost its scouting Drifter %s %s%s", onTheWay and "on the way to" or "in", route[lostAt].name,
                state.scoutCap and string.format("; the next one waits in %s for %d s", route[state.scoutCap].name, kScoutHoldTime) or ""))
        end
        local hives = GetHiveFloors()
        local best, bestDistance
        for _, candidate in ipairs(GetEntitiesForTeam("Drifter", kTeam2Index)) do
            if candidate:GetIsAlive() and hives[1] then
                local distance = (candidate:GetOrigin() - hives[1]):GetLength()
                if not bestDistance or distance < bestDistance then
                    best, bestDistance = candidate, distance
                end
            end
        end
        if not best then
            return
        end
        drifter = best
        state.scoutId,state.scout = drifter:GetId(),drifter
        state.scoutOrderAt = 0
        state.scoutArrivedAt = nil
        -- the new Drifter flies straight to the last room looked at (the way there is the aliens')
        state.scoutGoal = math.max(1, math.min(state.scoutAt, desired))
    end

    local room = route[state.scoutGoal]
    if not state.scoutArrivedAt and (drifter:GetOrigin() - room.point):GetLengthXZ() <= kScoutArrive then
        state.scoutArrivedAt = now
        if state.scoutGoal > state.scoutAt then
            state.scoutAt = state.scoutGoal
            Note(string.format("scouting Drifter is in %s (%d of %d)", room.name, state.scoutGoal, #route))
        end
    end

    -- Looked around long enough: one room on, or back to where it may be.
    if state.scoutArrivedAt and now - state.scoutArrivedAt >= kScoutDwell then
        local goal = state.scoutGoal
        if goal < desired then
            goal = goal + 1
        elseif goal > desired then
            goal = desired
            Note(string.format("scouting Drifter goes back to %s", route[goal].name))
            state.scoutAt = math.min(state.scoutAt, goal)
        end
        if goal ~= state.scoutGoal then
            state.scoutGoal, state.scoutArrivedAt, state.scoutOrderAt = goal, nil, 0
            room = route[goal]
        end
    end

    state.scoutPoint = room.point
    if now >= (state.dodgeUntil or 0) and now - (state.scoutOrderAt or 0) >= kScoutReorder then
        state.scoutOrderAt = now
        local order = drifter.GetCurrentOrder and drifter:GetCurrentOrder()
        local going = order and order:GetType() == kTechId.Move and order:GetLocation()
            and (order:GetLocation() - room.point):GetLengthXZ() < 1
        local there = (drifter:GetOrigin() - room.point):GetLengthXZ() <= kScoutArrive
        if not going and not there then
            pcall(drifter.GiveOrder, drifter, kTechId.Move, nil, room.point, nil, true, true)
        end
    end

end

function A.AlienScoutDrifterId()
    if currentScout() then return state.scoutId end
end

-- Once the siege doors are open the scouting Drifter goes to the siege room and stays there, so the
-- aliens see what goes on in it; a new one is sent whenever it dies, for the rest of the round.
local function UpdateSiegeScout(now)

    if kSiegeConfig.botAlienScout == false or kSiegeConfig.botAlienScoutSiege == false then
        return
    end

    local point = A.AlienSiegePoint and A.AlienSiegePoint()
    if not point then
        return
    end

    local drifter = currentScout()
    if not drifter or not drifter:GetIsAlive() then
        if state.scoutId and state.siegeScout then
            Note(string.format("lost its scouting Drifter %s the siege room; another one is sent",
                state.siegeScoutThere and "in" or "on the way to"))
        end
        state.scoutId,state.scout = nil,nil
        local hives = GetHiveFloors()
        local best, bestDistance
        for _, candidate in ipairs(GetEntitiesForTeam("Drifter", kTeam2Index)) do
            if candidate:GetIsAlive() then
                local distance = (candidate:GetOrigin() - point):GetLength()
                if not bestDistance or distance < bestDistance then
                    best, bestDistance = candidate, distance
                end
            end
        end
        if not best then
            return
        end
        drifter = best
        state.scoutId,state.scout = drifter:GetId(),drifter
        state.siegeScoutThere = false
        state.scoutOrderAt = 0
    end

    if not state.siegeScout then
        state.siegeScout = true
        state.siegeScoutThere = false
        state.scoutOrderAt = 0
        Note(string.format("sends its scouting Drifter to the siege room (%.1f %.1f %.1f)", point.x, point.y, point.z))
    end

    local there = (drifter:GetOrigin() - point):GetLengthXZ() <= kScoutArrive
    if there and not state.siegeScoutThere then
        state.siegeScoutThere = true
        Note("scouting Drifter is in the siege room")
    end

    state.scoutPoint = point
    if not there and now >= (state.dodgeUntil or 0) and now - (state.scoutOrderAt or 0) >= kScoutReorder then
        state.scoutOrderAt = now
        local order = drifter.GetCurrentOrder and drifter:GetCurrentOrder()
        local going = order and order:GetType() == kTechId.Move and order:GetLocation()
            and (order:GetLocation() - point):GetLengthXZ() < 1
        if not going then
            pcall(drifter.GiveOrder, drifter, kTechId.Move, nil, point, nil, true, true)
        end
    end

end

-- The room the bots follow the scout into: one short of the last room the Drifter reached, if
-- that is further along the route than the room of the marines' front (place).
local function GetScoutFollow(place)
    local route = state.route
    if kSiegeConfig.botAlienScoutFollow == false or not route or not state.scoutAt then
        return nil
    end
    local reached = state.scoutAt                 -- the furthest room the Drifter has looked around
    local followIndex = reached - 1
    if followIndex < 2 or not route[followIndex] then
        return nil
    end
    local placeIndex = 0
    local placeLocation = place and GetLocationForPoint(place + Vector(0, 0.5, 0))
    local placeName = placeLocation and placeLocation:GetName() or ""
    for i, room in ipairs(route) do
        if room.name == placeName then
            placeIndex = i
        end
    end
    if followIndex <= placeIndex then
        return nil
    end
    return route[followIndex]
end

local function Update(now)

    local rules = GetGamerules and GetGamerules()
    if not rules or not rules.GetSiegeDoorTimes or not rules.GetGameStarted or not rules:GetGameStarted() then
        return
    end

    local roundStart = rules:GetGameStartTime()
    if state.round ~= roundStart then
        state = { round = roundStart }
        walkCache=setmetatable({}, {__mode="k"})
    end

    local config = kSiegeConfig
    local front, siege, sudden = SiegeXBotPhase(rules)
    if not front and not siege then state.scan=nil return end

    if config.botAlienSiege ~= false and (siege or sudden) then
        state.scan=nil
        if state.told and not state.toldEnd then
            state.toldEnd = true
            Note("ends its attack target: the siege doors are open")
        end
        if siege and not sudden then pcall(UpdateSiegeScout, now) end
        return
    end

    if state.scan and now-state.scan.updated>2 then state.scan=nil end
    local spot,spotWhat
    if state.scan then spot,spotWhat=state.scan.spot,state.scan.description
    else spot,spotWhat=GetSpot() end
    for _, hive in ipairs(GetEntitiesForTeam("Hive", kTeam2Index)) do
        if hive:GetIsAlive() and hive:GetIsInCombat() and hive:GetHealthScalar() < 0.5 then
            state.scan=nil
            if state.defending ~= hive or now - (state.lastMarkerAt or 0) >= (config.botAlienAttackRenew or 12) then
                A.mark(kTechId.ThreatMarker, GetFloorBeside(hive:GetOrigin()) or hive:GetOrigin())
                state.defending, state.lastMarkerAt = hive, now
            end
            return
        end
    end
    if state.defending then state.defending, state.lastMarkerAt = nil, nil end
    if not state.scan then
        UpdateKnown(roundStart)
        pcall(UpdateScout,now)
    end

    if now - (state.lastMarkerAt or 0) < (config.botAlienAttackRenew or 12) then
        return
    end
    local target,targetWhat,pending=GetNearestMarineTarget(now,spot)
    if pending then state.scan.description=spotWhat return end
    state.lastMarkerAt=now
    local position
    if target then
        if target:isa("Player") then
            position = Pathing.GetClosestPoint(target:GetOrigin()) or target:GetOrigin()
        else
            position = GetFloorBeside(target:GetOrigin()) or GetFloor(target:GetOrigin()) or target:GetOrigin()
        end
        spotWhat = targetWhat
    else
        -- Nothing marine to go for: follow the scouting Drifter, one room short of the room it has
        -- reached, once that is further along the way than the marines' front; else the front.
        -- A front with no marine structures left (taken by the aliens) no longer holds them back.
        local established = GetIsFrontEstablished(spot)
        local follow = GetScoutFollow(established and spot or nil)
        if established then
            position = GetFloor(spot) or spot
        elseif follow then
            position, spotWhat = follow.point, string.format("following the scouting Drifter: %s", follow.name)
        elseif spot then
            position = GetFloor(spot) or spot
        else
            return
        end
    end

    local targetKey = target and target:GetId() or (spotWhat or false)
    if state.lastTargetId ~= targetKey then
        state.lastTargetId = targetKey
        Note(string.format("attack target: %s at %.1f %.1f %.1f (%s)", spotWhat or "?", position.x, position.y, position.z,
            GetLocationForPoint and GetLocationForPoint(position) and GetLocationForPoint(position):GetName() or "no room"))
    end

    local marker = A.mark(kTechId.ThreatMarker, position)
    if marker then
        state.told = true
        if A.flankOthers then A.flankOthers(marker) end
    end

end

local nextCheck = 0

A.onUpdate(function()

    local now = Shared.GetTime()
    if now < nextCheck then
        return
    end
    nextCheck = now + kCheckInterval

    local ok, err = pcall(Update, now)
    if state.scan then nextCheck=now+.09 end
    if not ok then
        state.scan=nil
        Shared.Message("Siege bot alien attack target retrying: " .. tostring(err))
        nextCheck = Shared.GetTime() + 15
    end

end)

-- The scouting Drifter under fire: while it takes damage it darts about at random (a new point
-- kDodgeMin to kDodgeMax metres away every kDodgeStep seconds, kept near the room it is meant to
-- be in), so it is hard to hit; kDodgeTime seconds after the last hit it goes back to its job.
-- botAlienScoutDodge = false switches it off.
local kDodgeStep = 0.6
local kDodgeTime = 3
local kDodgeMin, kDodgeMax = 3, 7
local kDodgeLeash = 10          -- metres from its room's point it may dodge away
local nextDodge = 0

local function UpdateDodge(now)

    if kSiegeConfig.botAlienScout == false or kSiegeConfig.botAlienScoutDodge == false then
        return
    end

    local drifter = currentScout()
    if not drifter or not drifter:GetIsAlive() then
        state.dodgeHealth, state.dodgeId = nil, nil
        return
    end

    local health = (drifter.GetHealth and drifter:GetHealth() or 0) + (drifter.GetArmor and drifter:GetArmor() or 0)
    if state.dodgeId ~= drifter:GetId() then
        state.dodgeId, state.dodgeHealth = drifter:GetId(), health
        return
    end
    if health < state.dodgeHealth - 0.01 then
        if now >= (state.dodgeUntil or 0) then
            Note("scouting Drifter is under fire: it darts about")
        end
        state.dodgeUntil = now + kDodgeTime
    end
    state.dodgeHealth = health

    if now >= (state.dodgeUntil or 0) then
        return
    end

    local origin = drifter:GetOrigin()
    local center = origin
    local goal = state.scoutPoint
    if goal and (origin - goal):GetLengthXZ() > kDodgeLeash then
        center = goal       -- dodge back towards where it is meant to be
    end
    for _ = 1, 6 do
        local angle = math.random() * 2 * math.pi
        local radius = kDodgeMin + math.random() * (kDodgeMax - kDodgeMin)
        local wanted = Vector(center.x + math.cos(angle) * radius, center.y, center.z + math.sin(angle) * radius)
        local found = Pathing.GetClosestPoint(wanted)
        if found and (found - wanted):GetLengthXZ() < 1.5 and math.abs(found.y - center.y) < 4
                and (found - origin):GetLengthXZ() >= kDodgeMin * 0.8 then
            pcall(drifter.GiveOrder, drifter, kTechId.Move, nil, found, nil, true, true)
            state.scoutOrderAt = 0       -- back on its way as soon as the dodging ends
            return
        end
    end

end

A.onUpdate(function()
    local now = Shared.GetTime()
    if now < nextDodge then
        return
    end
    nextDodge = now + kDodgeStep
    local ok, err = pcall(UpdateDodge, now)
    if not ok then
        Shared.Message("Siege bot scouting Drifter dodge retrying: " .. tostring(err))
        nextDodge = Shared.GetTime() + 15
    end
end)
