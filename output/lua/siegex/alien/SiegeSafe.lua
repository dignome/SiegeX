-- Siege for build 347: a bot alien commander keeps its upgrades and tunnels out of ARC range.
--
-- The stock commander bot puts the upgrade chambers (Shell, Spur, Veil) and its tunnel entrances
-- next to a hive. On a siege map the hive room lies in ARC range of the siege room, so they are
-- the first things lost once the siege doors open. Here, when the bot is about to put one of
-- those down within ARC range (plus botSiegeSafeMargin metres) of walkable floor in the siege
-- room, another spot is taken: in a hive's room where that is out of range (botSiegeSafeHiveRoom), else on infestation
-- near one of the team's harvesters or hives, the one furthest from the siege room first, and out of that range. If there is no such spot yet
-- (no infestation outside the range), the bot's own spot is used, so the upgrades are not held up.
--
-- The siege room is a room whose name contains "siege"; its floor is measured once per map.
-- A map without one is left alone, and so is a human commander. botSiegeSafe = false in
-- sg_Config.lua switches it off.

local A = SiegeXAlienBots

if not Server or not AlienCommanderBrain or not AlienCommanderBrain.ExecuteTechId or kSiegeConfig.botSiegeSafe == false then
    return
end

local kGridStep = 2.5
local kReach = 45               -- metres round a siege location's middle that are looked at
local techIds               -- the techs this is about, by id

local function GetTechIds()

    if not techIds then

        techIds = { }
        for _, name in ipairs({ "Shell", "Spur", "Veil",
                                "BuildTunnelEntryOne", "BuildTunnelEntryTwo", "BuildTunnelEntryThree", "BuildTunnelEntryFour",
                                "BuildTunnelExitOne", "BuildTunnelExitTwo", "BuildTunnelExitThree", "BuildTunnelExitFour" }) do
            local id = kTechId[name]
            if id then
                techIds[id] = true
            end
        end

    end

    return techIds

end

local function GetFloor(point)

    local query = Vector(point.x, point.y + 0.37, point.z)
    local found = Pathing.GetClosestPoint(query)

    if not found or (found - query):GetLength() < 0.001 or (found - query):GetLengthXZ() > 1.5 or math.abs(found.y - point.y) > 2 then
        return nil
    end
    return found

end

-- Build a private snapshot across commander updates. Keep the original grid
-- alignment and clip probes to the rotated location bounds with a snap margin.
local siegeFloor,scan,mapName
local floorRooms={}         -- the room name of each point of it
-- The map and its own list of siege rooms, which can change with a new round.
local function mapKey()
    return Shared.GetMapName()..(SiegeXSiegeRoomList and SiegeXSiegeRoomList() or "")
end
local function begin()
    mapName=mapKey()
    siegeFloor=nil
    scan={rooms={},index=1,points={},names={},seen={}}
    for _,loc in ipairs(GetLocations()) do
        if A.IsSiegeRoomName(loc:GetName()) then
            local x,z,lo,hi=kReach,kReach,-12,36
            if loc.scale and loc.GetAngles then
                local h=loc.scale*.2395
                local c=loc:GetAngles():GetCoords()
                local function extent(axis)
                    return math.abs(c.xAxis[axis])*h.x+math.abs(c.yAxis[axis])*h.y+math.abs(c.zAxis[axis])*h.z
                end
                x=math.min(x,math.floor((extent("x")+1.6)/kGridStep)*kGridStep)
                z=math.min(z,math.floor((extent("z")+1.6)/kGridStep)*kGridStep)
                lo=math.max(lo,math.ceil((h.y-extent("y")-2.6)/3)*3)
                hi=math.min(hi,math.floor((h.y+extent("y")+2)/3)*3)
            end
            table.insert(scan.rooms,{id=loc:GetId(),loc=loc,o=loc:GetOrigin(),x=x,z=z,
                lo=lo,hi=hi,dx=-x,dz=-z,dy=lo})
        end
    end
end

function A.advanceSiegeFloor()
    if mapName~=mapKey() then begin() end
    if not scan then return end
    local checked
    for i=1,192 do
        local r=scan.rooms[scan.index]
        if not r then
            siegeFloor,floorRooms,scan=scan.points,scan.names,nil
            return
        end
        if checked~=r and not rawequal(Shared.GetEntity(r.id),r.loc) then
            scan.index=scan.index+1
        else
            checked=r
            local floor=GetFloor(Vector(r.o.x+r.dx,r.o.y+r.dy,r.o.z+r.dz))
            if floor and r.loc:GetIsPointInside(floor+Vector(0,.5,0)) then
                local key=string.format("%d/%d/%d",math.floor(floor.x/2),math.floor(floor.y/2),math.floor(floor.z/2))
                if not scan.seen[key] then
                    scan.seen[key]=true
                    table.insert(scan.points,floor)
                    scan.names[#scan.points]=r.loc:GetName()
                end
            end
            r.dy=r.dy+3
            if r.dy>r.hi then r.dy,r.dz=r.lo,r.dz+kGridStep end
            if r.dz>r.z then r.dz,r.dx=-r.z,r.dx+kGridStep end
            if r.dx>r.x then scan.index=scan.index+1 end
        end
    end
end
function A.siegeFloorPending()
    if mapName~=mapKey() then begin() end
    if scan and #scan.rooms==0 then siegeFloor,scan={},nil end
    return not siegeFloor
end
local function GetSiegeFloor() return siegeFloor or {} end
A.GetSiegeFloor=GetSiegeFloor

-- How far the nearest siege room floor is (a large number when the map has none).
local function GetSiegeDistance(position)

    local best = 100000
    for _, floor in ipairs(GetSiegeFloor()) do
        local distance = (floor - position):GetLength()
        if distance < best then
            best = distance
        end
    end
    return best

end

function A.IsInArcRange(position)
    if A.siegeFloorPending() then return true end
    local all = SiegeXArcSiegeReach and ARC and SiegeXArcSiegeReach() or ARC and ARC.kFireRange or 26
    local margin = kSiegeConfig.botSiegeSafeMargin or 3
    -- Each siege room can have its own (arcRangeRooms).
    local reaches = { }
    for i, floor in ipairs(GetSiegeFloor()) do
        local name = floorRooms[i] or ""
        local reach = reaches[name]
        if not reach then
            reach = SiegeXArcReachIn and ARC and SiegeXArcReachIn(name) or all
            reaches[name] = reach
        end
        if (floor - position):GetLength() < reach + margin then return true end
    end
    return false
end

local lastNote = 0

-- The aliens' home: the rooms of their hives, and their resource room (the room without a hive
-- that holds the most of their harvesters, of those within botAlienHomeRange metres of a hive,
-- if it holds at least three). Upgrade chambers (Shell, Spur, Veil) only ever go there.
local kChambers

local function GetIsChamber(techId)

    if not kChambers then
        kChambers = { }
        for _, name in ipairs({ "Shell", "Spur", "Veil" }) do
            if kTechId[name] then
                kChambers[kTechId[name]] = true
            end
        end
    end

    return kChambers[techId] == true

end

local function GetRoomName(point)
    local location = GetLocationForPoint and GetLocationForPoint(point)
    return location and location:GetName() or ""
end

local function GetHomeRooms(teamNumber)

    local rooms, hives = { }, { }

    for _, hive in ipairs(GetEntitiesForTeam("Hive", teamNumber)) do
        if hive:GetIsAlive() then
            hives[#hives + 1] = hive:GetOrigin()
            local name = GetRoomName(hive:GetOrigin())
            if name ~= "" then
                rooms[name] = true
            end
        end
    end

    local range = tonumber(kSiegeConfig.botAlienHomeRange) or 80
    local counts, best, bestCount = { }, nil, 0

    for _, harvester in ipairs(GetEntitiesForTeam("Harvester", teamNumber)) do

        if harvester:GetIsAlive() then

            local origin = harvester:GetOrigin()
            local name = GetRoomName(origin)
            local near = false

            for _, hive in ipairs(hives) do
                if (hive - origin):GetLength() <= range then
                    near = true
                    break
                end
            end

            if near and name ~= "" and not rooms[name] then
                counts[name] = (counts[name] or 0) + 1
                if counts[name] > bestCount then
                    best, bestCount = name, counts[name]
                end
            end

        end

    end

    if best and bestCount >= 3 then
        rooms[best] = true
    end

    return rooms

end

-- Would the game let a tunnel end stand there? It asks for 1.2 m of clear room all round and drops the order without a word
-- otherwise. Close to a wall most places fail, and the bot asks once in four seconds (sg_sorrow_siege: the first tunnel 70
-- seconds late). Chambers are smaller and have not had the trouble.
local function GetIsAccepted(commander, techId, position)

    if GetIsChamber(techId) or not GetIsBuildLegal or not GetCommanderPickTarget then return true end
    local ok, legal = pcall(function()
        local trace = GetCommanderPickTarget(commander, position, true, true, false)
        -- The search gives places a good metre over the floor. What lies over the place is another floor or a roof.
        local over = trace and trace.fraction < 1 and position.y - trace.endPoint.y
        if not over or over < -0.5 or over > 2.5 then return false end
        return (GetIsBuildLegal(techId, trace.endPoint, 0, kStructureSnapRadius, commander))
    end)
    return not ok or legal == true

end

-- A place on the floor round a point. The game's own search starts half a metre over the floor with a capsule 2.8 m high
-- (1.1 m wide all round), so under a ceiling of 3.3 m or less it finds nothing at all (sg_bumrush: 3.25 m in the resource
-- room, no tunnel or chamber was ever put there). Here the same capsule less its spare height stands on the real floor.
-- Answers like the game's: a good metre over the floor.
local kPicks = 5
local function standsOn(techId, floor, around)
    if not Shared.CollideCapsule or not Shared.TraceRay then return end
    local extents = GetExtents and GetExtents(techId) or Vector(0.5, 0.5, 0.5)
    local wide, tall = extents.x + 0.5, extents.y
    local down = Shared.TraceRay(floor + Vector(0, 1, 0), floor - Vector(0, 1.5, 0), CollisionRep.Move, PhysicsMask.AllButPCsAndRagdolls, EntityFilterAll())
    if down.fraction <= 0 or down.fraction >= 1 or down.normal.y < 0.95 then return end
    local at = down.endPoint
    if around and Shared.TraceRay(around + Vector(0, 1, 0), at + Vector(0, 1, 0), CollisionRep.Move, PhysicsMask.AllButPCs, EntityFilterAll()).fraction < 1 then return end
    if LookupTechData(techId, kTechDataRequiresInfestation, false) and not GetIsPointOnInfestation(at) then return end
    if Shared.CollideCapsule(at + Vector(0, 0.1 + tall * 0.5 + wide, 0), wide, tall, CollisionRep.Default, PhysicsMask.AllButPCs, nil) then return end
    return at + Vector(0, wide, 0)
end
function A.floorSpot(techId, around, radius)
    for _ = 1, kPicks do
        local angle, far = math.random() * math.pi * 2, radius * math.sqrt(math.random())
        local floor = GetFloor(Vector(around.x + math.cos(angle) * far, around.y, around.z + math.sin(angle) * far))
        local spot = floor and standsOn(techId, floor, around)
        if spot then return spot end
    end
end

local function pickSpot(techId, around, radius)
    return GetRandomBuildPosition(techId, around, radius) or A.floorSpot(techId, around, radius)
end

-- Why the places looked at were not taken, for the bot log.
local search
local function no(reason)
    if search then
        search.why = search.why or { }
        search.why[reason] = (search.why[reason] or 0) + 1
    end
    return false
end

-- The last question of all, as it costs the most. Not answered yet: the place is kept and asked about first next time.
local function leavesPassage(techId, position)
    if not A.leavesPassage then return true end
    local open = A.leavesPassage(techId, position)
    if open == nil and search and search.techId == techId then search.pending = position end
    return open == true or no(open == nil and "not looked at yet" or "would close a passage")
end

-- An infested spot by a hive or harvester at home: out of ARC range of the siege room if there
-- is one, and with anyInRange also one within it.
local function GetSaferSpot(commander, techId, anyInRange)

    local teamNumber = commander:GetTeamNumber()
    local home = GetHomeRooms(teamNumber)
    local anchors = { }

    for _, className in ipairs({ "Harvester", "Hive" }) do
        for _, structure in ipairs(GetEntitiesForTeam(className, teamNumber)) do
            if structure:GetIsAlive() and structure:GetIsBuilt() and home[GetRoomName(structure:GetOrigin())] then
                anchors[#anchors + 1] = { origin = structure:GetOrigin(), distance = GetSiegeDistance(structure:GetOrigin()) }
            end
        end
    end

    table.sort(anchors, function(a, b) return a.distance > b.distance end)

    local inRange

    for index = 1, math.min(#anchors, 8) do

        for _ = 1, 4 do

            local position = pickSpot(techId, anchors[index].origin, 9)
            local inside = position and A.IsInArcRange(position)

            if not position then no("no free infested floor")
            elseif not home[GetRoomName(position)] then no("another room")
            elseif inside and (not anyInRange or inRange) then no("in ARC range")
            elseif not GetIsAccepted(commander, techId, position) then no("refused by the game")
            elseif leavesPassage(techId, position) then

                if not inside then
                    return position
                end

                inRange = inRange or position

            end

        end

    end

    return anyInRange and inRange or nil

end

-- For Front.lua: in the hives' rooms or the resource room. A tunnel end that was moved there is a home end.
function A.IsHomeRoom(teamNumber, point)
    local name = GetRoomName(point)
    return name ~= "" and GetHomeRooms(teamNumber)[name] == true
end

-- The infested floor of the hives' own rooms that no ARC in the siege room reaches (sg_geeksiege_v332 with its 15 m: the
-- side away from the siege room). Looked up again when the hives or the ARCs' reach have changed.
local kRoomTries, kRoomPicks = 5, 8
local roomFloor, roomKey, roomFailed = { }, nil, 0

local function GetSafeRoomFloor(teamNumber)

    local hives, key = { }, { Shared.GetMapName(), SiegeXArcReachKey and SiegeXArcReachKey() or SiegeXArcSiegeReach and SiegeXArcSiegeReach() or 0 }
    for _, hive in ipairs(GetEntitiesForTeam("Hive", teamNumber)) do
        if hive:GetIsAlive() and hive:GetIsBuilt() then
            hives[#hives + 1] = hive
            key[#key + 1] = hive:GetId()
        end
    end
    key = table.concat(key, "/")

    if key ~= roomKey then
        roomFloor, roomKey, roomFailed = { }, key, 0
        local rooms = { }
        for _, hive in ipairs(hives) do rooms[GetRoomName(hive:GetOrigin())] = true end
        rooms[""] = nil
        for _, hive in ipairs(hives) do
            local attached = hive.GetAttached and hive:GetAttached()
            local origin = attached and attached:GetOrigin() or hive:GetOrigin() - Vector(0, 2.5, 0)
            for radius = 7, 19, 3 do
                for step = 1, 16 do
                    local angle = step * math.pi / 8
                    local floor = GetFloor(Vector(origin.x + math.cos(angle) * radius, origin.y, origin.z + math.sin(angle) * radius))
                    if floor and rooms[GetRoomName(floor)] and not A.IsInArcRange(floor) then
                        roomFloor[#roomFloor + 1] = floor
                    end
                end
            end
        end
    end
    return roomFloor

end

-- Position, or nil and whether to wait for it: a few tries can fail as Passage.lua answers only so many questions at once.
local function GetSpotInHiveRoom(commander, techId)

    if kSiegeConfig.botSiegeSafeHiveRoom == false then return nil, false end
    local floor = GetSafeRoomFloor(commander:GetTeamNumber())
    if #floor == 0 then return nil, false end
    if roomFailed >= kRoomTries then
        roomFailed = 0
        return nil, false
    end

    for _ = 1, kRoomPicks do
        local point = floor[math.random(#floor)]
        local position = GetIsPointOnInfestation(point) and (GetRandomBuildPosition(techId, point + Vector(0, 1, 0), 4) or A.floorSpot(techId, point, 4))
        if not position then no("no free infested floor")
        elseif not GetLocationForPoint(position) or GetRoomName(position) ~= GetRoomName(point) then no("another room")
        elseif A.IsInArcRange(position) then no("in ARC range")
        elseif not GetIsAccepted(commander, techId, position) then no("refused by the game")
        elseif leavesPassage(techId, position) then
            roomFailed = 0
            return position
        end
    end
    roomFailed = roomFailed + 1
    return nil, true

end

-- The floor of the home rooms out of ARC range, square by square: between a dozen harvesters only a few metres are free, and
-- random tries miss them. True: looked at all of it.
local kSweep, kSweepReach, kSquare = 120, 8, 0.8
local function sweep(commander, techId)

    if not search.squares then
        search.squares, search.at = { }, 1
        local home, seen, origins = GetHomeRooms(search.team), { }, { }
        for _, harvester in ipairs(GetEntitiesForTeam("Harvester", search.team)) do
            local origin = harvester:GetOrigin()
            if harvester:GetIsAlive() and harvester:GetIsBuilt() and home[GetRoomName(origin)] then
                origins[#origins + 1] = { origin, GetSiegeDistance(origin) }
            end
        end
        -- The furthest from the siege room first. All round this one is in range: not worth a look.
        table.sort(origins, function(a, b) return a[2] > b[2] end)
        local steps = math.floor(kSweepReach / kSquare)
        for _, entry in ipairs(origins) do
            local origin = entry[1]
            if not A.IsInArcRange(origin) then
                for i = -steps, steps do
                    for j = -steps, steps do
                        local x, z = (math.floor(origin.x / kSquare) + i) * kSquare, (math.floor(origin.z / kSquare) + j) * kSquare
                        local key = string.format("%.1f/%d/%.1f", x, math.floor(origin.y / 3), z)
                        if not seen[key] then
                            seen[key] = true
                            search.squares[#search.squares + 1] = { Vector(x, origin.y, z), home }
                        end
                    end
                end
            end
        end
    end

    for _ = 1, kSweep do
        local square = search.squares[search.at]
        if not square then
            search.squares = nil
            return nil, true
        end
        search.at = search.at + 1
        local floor = GetFloor(square[1])
        if floor and (floor - square[1]):GetLengthXZ() < 0.4 and square[2][GetRoomName(floor)] and not A.IsInArcRange(floor) then
            local position = standsOn(techId, floor)
            if not position then no("no free infested floor")
            elseif not GetIsAccepted(commander, techId, position) then no("refused by the game")
            elseif leavesPassage(techId, position) then return position
            elseif search.pending then return end
        end
    end

end

-- A tunnel end that found no place is looked for on, twice a second, so that the bot's next order finds it ready.
local kResourceFor = 15
local kSearchFor, kSearchForget, kSpotGood = 12, 35, 8     -- seconds in the hive room before the resource room will do;
                                                            -- without a new order the search ends; a found place is good for

local function GetTunnelSpot(commander, techId)

    local now = Shared.GetTime()
    if not search or search.techId ~= techId or now < search.seen or now - search.seen > kSearchForget then
        search = { techId = techId, since = now, team = commander:GetTeamNumber() }
    end
    search.seen, search.commander = now, commander
    local spot = search.spot
    if spot and now - search.spotAt <= kSpotGood and GetIsPointOnInfestation(spot) and GetIsAccepted(commander, techId, spot)
        and (not A.leavesPassage or A.leavesPassage(techId, spot, true)) then
        search = nil
        return spot
    end
    search.spot = nil
    local since = now - search.since
    if #GetSafeRoomFloor(search.team) == 0 or since > kSearchFor then
        -- The search below looks through the resource room now. With a tunnel standing already that may take a while longer,
        -- before one goes where ARCs reach it. The first one is needed at once.
        local first = #GetEntitiesForTeam("TunnelEntrance", search.team) == 0
        return nil, not first and since <= kSearchFor + kResourceFor and (search.swept or 0) < 2
    end
    local found = GetSpotInHiveRoom(commander, techId)
    if found then search = nil return found end
    return nil, true

end

local searchAt = 0
if A.onUpdate then
    A.onUpdate(function()
        local now = Shared.GetTime()
        if not search or now < searchAt and searchAt - now < 2 then return end
        searchAt = now + 0.5
        if search.spot and now - search.spotAt <= kSpotGood then return end
        if now - search.seen > kSearchForget or not A.commander or A.commander() ~= search.commander then search = nil return end
        -- A place that only waited for the look at the passages.
        local pending = search.pending
        search.pending, search.spotAt = nil, now
        search.spot = pending and GetIsPointOnInfestation(pending) and not A.IsInArcRange(pending)
            and GetIsAccepted(search.commander, search.techId, pending) and leavesPassage(search.techId, pending) and pending or nil
        if search.pending then return end
        search.spot = search.spot or GetSpotInHiveRoom(search.commander, search.techId)
        if not search.spot and now - search.since > kSearchFor then
            local done
            search.spot, done = sweep(search.commander, search.techId)
            if done then search.swept = (search.swept or 0) + 1 end
            if not search.spot and not search.pending then search.spot = GetSaferSpot(search.commander, search.techId, false) end
            if (search.spot or done) and not search.told and SiegeXBotDebug and SiegeXBotDebug.note then
                search.told = true
                local reasons = { }
                for reason, count in pairs(search.why or { }) do reasons[#reasons + 1] = string.format("%s x%d", reason, count) end
                table.sort(reasons)
                SiegeXBotDebug.note(search.team, string.format("no place for a tunnel in the hive room in %.0f s, %s (%s)",
                    now - search.since, search.spot and "takes one beside the harvesters" or "none beside the harvesters", table.concat(reasons, ", ")))
            end
        end
    end)
end

local stockExecute = AlienCommanderBrain.ExecuteTechId

function AlienCommanderBrain:ExecuteTechId(commander, techId, position, hostEntity, targetId, trace)
    if not A.active(commander) then
        return stockExecute(self, commander, techId, position, hostEntity, targetId, trace)
    end

    -- (A map with its own alien commander plan has picked its spots itself: left as they are.)
    if position and not A.allowArcRange and commander and commander.isa and commander:isa("AlienCommander") and GetTechIds()[techId] then

        if A.siegeFloorPending() then return false end
        local chamber = GetIsChamber(techId)
        local ok, inRange = pcall(A.IsInArcRange, position)
        local away = false

        if chamber then
            local okHome, home = pcall(GetHomeRooms, commander:GetTeamNumber())
            away = okHome and not home[GetRoomName(position)]
        end

        if (ok and inRange) or away then

            -- (Not for a forward end of a tunnel, which Front.lua places.)
            if not A.tunnelForward then
                local fine, spot, wait = pcall(chamber and GetSpotInHiveRoom or GetTunnelSpot, commander, techId)
                if fine and spot then
                    return stockExecute(self, commander, techId, spot, hostEntity, targetId, trace)
                elseif fine and wait then
                    return false
                end
            end

            local found, safer = pcall(GetSaferSpot, commander, techId, away)

            if found and safer then
                position = safer
            elseif away then

                -- No place at home for it right now: not built at all, sooner than out in front.
                if kSiegeConfig.botAlienLog and Shared.GetTime() - lastNote > 30 then
                    lastNote = Shared.GetTime()
                    Shared.Message(string.format("[SiegeX bots] aliens: %s is not put down in %s (upgrade chambers stay in the hive and resource rooms), and there is no infested spot at home for it yet",
                        EnumToString(kTechId, techId), GetRoomName(position)))
                end
                return false

            elseif kSiegeConfig.botAlienLog and Shared.GetTime() - lastNote > 30 then
                lastNote = Shared.GetTime()
                Shared.Message(string.format("[SiegeX bots] aliens: no infested spot out of ARC range of the siege room for %s yet; it goes where the bot wanted it",
                    EnumToString(kTechId, techId)))
            end

        end

    end

    return stockExecute(self, commander, techId, position, hostEntity, targetId, trace)

end
