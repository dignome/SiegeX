-- A threat marker directs the main attack when siege opens. An expansion
-- marker sends the Onos-first squad ahead with Drifter support. A hive in
-- danger gets a third marker, for a part of the bots (botAlienHiveDefenders);
-- the others go on. TEH allows only one active marker of each type.
local A = SiegeXAlienBots

if not Server or kSiegeConfig.botAlienSiege == false then
    return
end

local kCheckInterval = 2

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

-- Walkable floor beside something that stands on the floor itself.
local function GetFloorBeside(origin)

    for step = 1, 8 do
        local angle = step * math.pi / 4
        local floor = GetFloor(Vector(origin.x + math.cos(angle) * 4, origin.y, origin.z + math.sin(angle) * 4))
        if floor then
            return floor
        end
    end

    return GetFloor(origin)

end

local state = { }       -- per round

local function GetRoomName(point)
    local location = GetLocationForPoint and GetLocationForPoint(point)
    return location and location:GetName() or ""
end

-- Once a map's second siege doors are open (door type 3, SiegeDoor2Time): the middle of the floor
-- of the other siege room, the one nearest to those doors. From then on that is "the siege room"
-- for everything here and for the scouting Drifter. Nil before that and on a map without one.
local function GetSecondSiegePoint()

    local rules = GetGamerules()
    if not rules or not rules.secondSiegeDoors or not state.siegePoint then
        return nil
    end

    if state.siegePoint2 ~= nil then
        return state.siegePoint2 or nil
    end

    state.siegePoint2 = false

    local door
    for _, candidate in ipairs(GetEntities("FuncDoor")) do
        if tonumber(candidate.type) == kSecondSiegeDoorType then
            door = candidate
            break
        end
    end

    if not door then
        return nil
    end

    -- The siege floor room by room, but for the first siege room. A map can name the later ones itself (siegeRooms2).
    local firstRoom = GetRoomName(state.siegePoint)
    local rooms = { }
    for _, point in ipairs(A.GetSiegeFloor and A.GetSiegeFloor() or { }) do
        local name = GetRoomName(point)
        local later = SiegeXIsSecondSiegeRoomName and SiegeXIsSecondSiegeRoomName(name)
        if later or later == nil and name ~= firstRoom then
            local room = rooms[name]
            if not room then
                room = { points = { }, distance = math.huge }
                rooms[name] = room
            end
            room.points[#room.points + 1] = point
            room.distance = math.min(room.distance, (point - door:GetOrigin()):GetLength())
        end
    end

    local nearest, nearestName
    for name, room in pairs(rooms) do
        if not nearest or room.distance < nearest.distance then
            nearest, nearestName = room, name
        end
    end

    if not nearest then
        return nil
    end

    local middle = Vector(0, 0, 0)
    for _, point in ipairs(nearest.points) do
        middle = middle + point
    end
    middle = middle / #nearest.points

    local best, bestDistance
    for _, point in ipairs(nearest.points) do
        local distance = (point - middle):GetLength()
        if not bestDistance or distance < bestDistance then
            best, bestDistance = point, distance
        end
    end

    state.siegePoint2 = best
    Note(string.format("takes %s as the siege room now that the second siege door is open (%.1f %.1f %.1f)",
        nearestName ~= "" and nearestName or "the room behind it", best.x, best.y, best.z))

    return best

end

-- The siege floor without what lies behind the second siege doors: the rooms the map names itself (siegeRooms2). Else, on a
-- map with such doors and more than one siege room, only the room nearest to the first ones. The middle of all of it can
-- be in the room that is still shut.
local function GetFirstFloor(floor)

    local listed, kept = SiegeXIsSecondSiegeRoomName and SiegeXIsSecondSiegeRoomName("") ~= nil, { }
    if listed then
        for _, point in ipairs(floor) do
            if not SiegeXIsSecondSiegeRoomName(GetRoomName(point)) then kept[#kept + 1] = point end
        end
        return #kept > 0 and kept or floor
    end

    local first, second = { }, false
    for _, door in ipairs(GetEntities("FuncDoor")) do
        local kind = tonumber(door.type)
        if kind == kSiegeDoorType then first[#first + 1] = door:GetOrigin() end
        second = second or kind == kSecondSiegeDoorType
    end
    if not second or #first == 0 then return floor end

    local nearest, distance
    for _, point in ipairs(floor) do
        for _, door in ipairs(first) do
            local d = (point - door):GetLength()
            if not distance or d < distance then nearest, distance = GetRoomName(point), d end
        end
    end
    for _, point in ipairs(floor) do
        if GetRoomName(point) == nearest then kept[#kept + 1] = point end
    end
    return kept

end

local function GetSiegePoint()

    local okSecond, second = pcall(GetSecondSiegePoint)
    if okSecond and second then
        return second
    end

    if state.siegePoint ~= nil then
        return state.siegePoint or nil
    end

    if A.siegeFloorPending and A.siegeFloorPending() then return nil end
    state.siegePoint = false

    local floor = A.GetSiegeFloor and A.GetSiegeFloor() or { }

    if #floor > 0 then

        floor = GetFirstFloor(floor)
        local middle = Vector(0, 0, 0)
        for _, point in ipairs(floor) do
            middle = middle + point
        end
        middle = middle / #floor

        local best, bestDistance
        for _, point in ipairs(floor) do
            local distance = (point - middle):GetLength()
            if not bestDistance or distance < bestDistance then
                best, bestDistance = point, distance
            end
        end

        state.siegePoint = best
        state.siegeWhat = "the siege room"

    else

        -- The map's own siege spot for the ARCs (botArcSiegeSpot), if it has one.
        local own = kSiegeConfig.botArcSiegeSpot and kSiegeConfig.botArcSiegeSpot[Shared.GetMapName and Shared.GetMapName() or ""]
        if own then
            local spot = Vector(own[1], own[2], own[3])
            state.siegePoint = GetFloor(spot) or spot
            state.siegeWhat = "the map's siege spot"
            state.siegeRange = (own[4] or 12) + 4
            return state.siegePoint
        end

        for _, door in ipairs(GetEntities("FuncDoor")) do
            if tonumber(door.type) == kSiegeDoorType then
                local beside = GetFloorBeside(door:GetOrigin())
                if beside then
                    state.siegePoint = beside
                    state.siegeWhat = "the siege door (the map has no room named siege)"
                    break
                end
            end
        end

    end

    return state.siegePoint or nil

end

-- The siege room point, for the scouting Drifter (Attack.lua).
function A.AlienSiegePoint()
    local ok, point = pcall(GetSiegePoint)
    return ok and point or nil
end

-- The alien bots that walk: { bot = , player = }.
local function GetAlienBots()

    local bots = { }

    for _, bot in ipairs(rawget(_G, "gServerBots") or {}) do

        if not bot:isa("CommanderBot") and bot.GetPlayer then

            local player = bot:GetPlayer()
            if player and not A.practice(player) and player:GetTeamNumber() == kTeam2Index and not player:isa("Commander") then
                bots[#bots + 1] = { bot = bot, player = player }
            end

        end

    end

    return bots

end

-- Keeps the squad at its size: the bots already in it that are still in the game, then Onos,
-- then whoever is nearest the siege room.
local function eligible(entry)
    local p=entry.player
    return p:GetIsAlive() and not p:isa("Gorge") and not p:isa("Embryo")
        and not p:isa("AlienSpectator")
end

local function UpdateSquad(bots, siegePoint)

    local able = 0
    for _, entry in ipairs(bots) do if eligible(entry) then able = able + 1 end end
    local wanted = math.max(kSiegeConfig.botAlienSiegeSquad or 2, math.floor(able * (tonumber(kSiegeConfig.botAlienSiegeShare) or 0) + 0.5))
    local squad = { }
    local inSquad = { }

    for _, entry in ipairs(bots) do
        if state.squad and state.squad[entry.bot] and eligible(entry) and #squad<wanted then
            squad[#squad + 1] = entry
            inSquad[entry.bot] = true
        end
    end

    if #squad < wanted then

        local rest = { }
        for _, entry in ipairs(bots) do
            if not inSquad[entry.bot] and eligible(entry) then
                rest[#rest + 1] = entry
            end
        end

        table.sort(rest, function(a, b)

            local aOnos, bOnos = a.player:isa("Onos"), b.player:isa("Onos")
            if aOnos ~= bOnos then
                return aOnos
            end

            local aAlive, bAlive = a.player:GetIsAlive(), b.player:GetIsAlive()
            if aAlive ~= bAlive then
                return aAlive
            end

            return (a.player:GetOrigin() - siegePoint):GetLengthSquared() < (b.player:GetOrigin() - siegePoint):GetLengthSquared()

        end)

        local added = { }
        for index = 1, math.min(wanted - #squad, #rest) do
            squad[#squad + 1] = rest[index]
            inSquad[rest[index].bot] = true
            added[#added + 1] = string.format("%s (%s)", rest[index].player:GetName(), rest[index].player:GetClassName())
        end

        if #added > 0 then
            Note(string.format("sends %s to %s", table.concat(added, ", "), state.siegeWhat or "the siege room"))
        end

    end

    state.squad = inSquad
    return squad, inSquad

end

-- Hives under fire. Most of the time ARCs in the siege room shoot at them and nobody stands at the hive:
--   * Gorges, the nearest ones, go to a hive that is losing health and heal it (HiveHealers.lua);
--   * below half health a share of the fighters goes as well: to the hive when marines are at it, else to the ARCs
--     that reach it. The siege room squad stays where it is, and at least one bot with the attack on the station.
local kDefendHold = 10      -- seconds fighters count it as attacked after the last hit
local kHealHold = 20        -- the same for Gorges: ARCs shoot in volleys
local kHealBelow, kHealUntil = 0.8, 0.95
local kMarinesHold = 6

local function FindHives(now)
    state.lastHit = state.lastHit or {}
    local danger, hurt
    for _, hive in ipairs(GetEntitiesForTeam("Hive", kTeam2Index)) do
        if hive:GetIsAlive() then
            local id, health = hive:GetId(), hive:GetHealthScalar()
            if hive:GetIsInCombat() then state.lastHit[id] = now end
            local since = now - (state.lastHit[id] or -1000)
            if health < 0.5 and since < kDefendHold and (not danger or health < danger:GetHealthScalar()) then danger = hive end
            if health < (state.healHive == id and kHealUntil or kHealBelow) and since < kHealHold
                and (not hurt or health < hurt:GetHealthScalar()) then hurt = hive end
        end
    end
    return danger, hurt
end

-- Marines at the hive itself. The siege room can be a few metres from it behind a wall, so what counts is the room,
-- or the way on foot.
local function MarinesAt(hive, now)
    local origin, id = hive:GetOrigin(), hive:GetId()
    state.marinesAt = state.marinesAt or {}
    local home, floor = GetRoomName(origin), nil
    for _, player in ipairs(GetEntitiesForTeam("Player", kTeam1Index)) do
        if player:GetIsAlive() and not player:isa("Commander") and not A.practice(player)
            and (player:GetOrigin() - origin):GetLength() < 25 then
            local room = GetRoomName(player:GetOrigin())
            local there = room ~= "" and room == home
            if not there and not (A.IsSiegeRoomName and A.IsSiegeRoomName(room)) then
                floor = floor or GetFloorBeside(origin)
                local points = PointArray()
                if floor and Pathing.GetPathPoints(player:GetOrigin(), floor, points) and #points > 0
                    and (points[#points] - floor):GetLength() < 3 then
                    local length = (points[1] - player:GetOrigin()):GetLength()
                    for i = 2, #points do length = length + (points[i] - points[i - 1]):GetLength() end
                    there = length < 35
                end
            end
            if there then state.marinesAt[id] = now break end
        end
    end
    return now - (state.marinesAt[id] or -1000) < kMarinesHold
end

-- Where the fighters go for this hive: the place, and the ARC if it is one.
local function DefenceGoal(hive, now)
    if not MarinesAt(hive, now) then
        local origin = hive:GetOrigin()
        local best, bestDistance
        for _, arc in ipairs(GetEntitiesForTeam("ARC", kTeam1Index)) do
            if arc:GetIsAlive() and not A.practice(arc) then
                local distance = (arc:GetOrigin() - origin):GetLength()
                local reach = (SiegeXArcReach and ARC and SiegeXArcReach(arc:GetOrigin()) or ARC and ARC.kFireRange or 26) + 3
                if distance > reach then distance = math.huge end
                if arc:GetId() == state.defendArc then distance = distance - 1000 end      -- not from one to the other
                if distance <= reach and (not best or distance < bestDistance) then best, bestDistance = arc, distance end
            end
        end
        local floor = best and GetFloorBeside(best:GetOrigin())
        if floor and not A.blocked(floor) then return floor, best end
    end
    return GetFloorBeside(hive:GetOrigin()) or hive:GetOrigin()
end

local function GetRoomOf(hive)
    local room = GetRoomName(hive:GetOrigin())
    return room ~= "" and room or "its room"
end

local function UpdateHealers(bots, hive, now)
    local before = state.healHive == (hive and hive:GetId()) and state.healers or {}
    state.healers, state.healHive, state.healAt = {}, hive and hive:GetId() or nil, now
    if not hive then return end
    local gorges, origin = {}, hive:GetOrigin()
    for _, entry in ipairs(bots) do
        if entry.player:GetIsAlive() and entry.player:isa("Gorge") then gorges[#gorges + 1] = entry end
    end
    table.sort(gorges, function(a, b)
        local aOld, bOld = before[a.bot] == true, before[b.bot] == true
        if aOld ~= bOld then return aOld end
        return (a.player:GetOrigin() - origin):GetLengthSquared() < (b.player:GetOrigin() - origin):GetLengthSquared()
    end)
    local added = {}
    for index = 1, math.min(#gorges, tonumber(kSiegeConfig.botAlienHiveHealers) or 3) do
        local entry = gorges[index]
        state.healers[entry.bot] = true
        if not before[entry.bot] then added[#added + 1] = entry.player:GetName() end
    end
    local health = math.floor(hive:GetHealthScalar() * 100 + 0.5)
    if #added > 0 then
        Note(string.format("sends %s (Gorge) to heal the hive in %s (%d %% health)", table.concat(added, ", "), GetRoomOf(hive), health))
    elseif #gorges == 0 and now - (state.toldNoGorge or -1000) > 60 then
        state.toldNoGorge = now
        Note(string.format("has no Gorge bot to heal the hive in %s (%d %% health)", GetRoomOf(hive), health))
    end
end

-- For HiveHealers.lua: the hive this Gorge bot has to heal.
function A.healHive(bot)
    if not state.healers or not state.healers[bot] or Shared.GetTime() - (state.healAt or 0) > 6 or not A.active() then return nil end
    local hive = Shared.GetEntity(state.healHive)
    return hive and hive:isa("Hive") and hive:GetIsAlive() and hive or nil
end

local function UpdateDefenders(bots, hive, inSquad, origin, arc)

    local share = tonumber(kSiegeConfig.botAlienHiveDefenders) or 0.34
    local able, free, defenders = 0, {}, {}
    for _, entry in ipairs(bots) do
        if eligible(entry) then
            able = able + 1
            if not inSquad[entry.bot] then free[#free + 1] = entry end
        end
    end
    local wanted = share > 0 and math.max(1, math.floor(able * share + 0.5)) or 0
    wanted = math.max(0, math.min(wanted, share >= 1 and #free or #free - 1))

    local before = state.defenders or {}
    table.sort(free, function(a, b)
        local aOld, bOld = before[a.bot] == true, before[b.bot] == true
        if aOld ~= bOld then return aOld end
        return (a.player:GetOrigin() - origin):GetLengthSquared() < (b.player:GetOrigin() - origin):GetLengthSquared()
    end)
    local added = {}
    for index = 1, wanted do
        local entry = free[index]
        defenders[entry.bot] = true
        if not before[entry.bot] or (arc ~= nil) ~= (state.defendArc ~= nil) then added[#added + 1] = string.format("%s (%s)", entry.player:GetName(), entry.player:GetClassName()) end
    end
    if #added > 0 then
        Note(string.format("sends %s to the %shive in %s (%d %% health); %d others go on", table.concat(added, ", "),
            arc and "ARCs that reach the " or "", GetRoomOf(hive), math.floor(hive:GetHealthScalar() * 100 + 0.5), able - wanted))
    end
    return defenders, wanted

end

-- TEH uses both arrays and bot-keyed visitor sets. Keep real visits intact,
-- filtering only our own markers during the current bot's decision.
local deciding,installed
-- group: "squad", "defend", or "attack" for all the others. The bots know no weight for the marker of the defenders;
-- to them it is a threat marker.
local function groupOf(bot)
    return state.squadList and state.squadList[bot] and "squad" or state.defenders and state.defenders[bot] and "defend" or "attack"
end
local function restrict(marker,group)
    if not marker or not marker.GetType or not PlayerBot or not PlayerBot.GenerateMove then return end
    if not installed then
        local native=PlayerBot.GenerateMove
        function PlayerBot:GenerateMove(...)
            if not state.squadList or (self.GetTeamNumber and self:GetTeamNumber()~=kTeam2Index)
                or not A.active() then return native(self,...) end
            local previous=deciding
            deciding=self
            local ok,result=pcall(native,self,...)
            deciding=previous
            if not ok then error(result,0) end
            return result
        end
        installed=true
    end
    local original,round=marker.GetType,state.round
    function marker:GetType()
        if deciding and state.round==round and state.squadList then
            if groupOf(deciding)~=group then return kTechId.None end
            if group=="defend" then return kTechId.ThreatMarker end
        end
        return original(self)
    end
end

-- The defenders' marker, by the hive or by the ARCs, for as long as the hive is in danger.
local function UpdateDefence(bots, hive, inSquad, now)

    local marker = state.defendMarker and Shared.GetEntity(state.defendMarker)
    if marker and not marker:isa("Pheromone") then marker = nil end
    local count, goal, arc = 0, nil, nil
    if hive then
        goal, arc = DefenceGoal(hive, now)
        state.defendGoal = goal
        state.defenders, count = UpdateDefenders(bots, hive, inSquad, goal, arc)
    else state.defenders = nil end
    local arcId = arc and arc:GetId() or nil
    local moved = arcId ~= state.defendArc
    state.defendArc = arcId

    if count == 0 then
        if marker then DestroyEntity(marker) end
        state.defendMarker, state.defendHive = nil, nil
        return
    end

    local id = hive:GetId()
    if not marker or moved or state.defendHive ~= id or now - (state.defendMarkedAt or 0) >= (kSiegeConfig.botAlienSiegeRenew or 12) then
        marker = A.mark(kTechId.NeedHealingMarker, goal)
        if marker then
            restrict(marker, "defend")
            state.defendMarker, state.defendHive, state.defendMarkedAt = marker:GetId(), id, now
        end
    elseif marker.visitedBy then
        -- A bot that has been at a marker leaves it. The defenders stay.
        marker.visitedBy = {}
    end

end

-- For Assault.lua: where this bot has to go now. { point = , station = true if that is a Command Station }
function A.siegeGoal(bot)
    if not state.goals or Shared.GetTime() - state.goalsAt > 6 or Shared.GetTime() < state.goalsAt then return nil end
    return state.goals[groupOf(bot)]
end

local function UseDrifter(commander, squad, siegePoint, now)

    if kSiegeConfig.botAlienSiegeDrifters == false then
        return
    end

    if now - (state.lastDrifterAt or 0) < (kSiegeConfig.botAlienSiegeDrifterEvery or 10) then
        return
    end

    local team = commander:GetTeam()
    local tree = team and team:GetTechTree()
    if not tree then
        return
    end

    -- The squad member that is furthest along.
    local lead, leadDistance
    -- Only the bot membership is retained across ticks. Re-read the current
    -- player after death, evolution or a disconnect, including team changes.
    for _,bot in ipairs(gServerBots or {}) do
        if squad[bot] and bot.GetPlayer then
            local p=bot:GetPlayer()
            if p and p:GetTeamNumber()==kTeam2Index and p:GetIsAlive() and not p:isa("Commander")
                and not A.practice(p) then
                local distance=(p:GetOrigin()-siegePoint):GetLength()
                if not leadDistance or distance<leadDistance then lead,leadDistance=p,distance end
            end
        end
    end

    local around = lead and lead:GetOrigin() or siegePoint

    local drifter, drifterDistance
    -- (The scouting Drifter keeps to its job while there is another one.)
    local scoutId = A.AlienScoutDrifterId and A.AlienScoutDrifterId()
    local drifters = { }
    for _, candidate in ipairs(GetEntitiesForTeam("Drifter", kTeam2Index)) do
        if candidate:GetIsAlive() and candidate:GetId() ~= scoutId then
            drifters[#drifters + 1] = candidate
        end
    end
    if #drifters == 0 then
        drifters = GetEntitiesForTeam("Drifter", kTeam2Index)
    end
    for _, candidate in ipairs(drifters) do
        if candidate:GetIsAlive() then
            local distance = (candidate:GetOrigin() - around):GetLength()
            if not drifterDistance or distance < drifterDistance then
                drifter, drifterDistance = candidate, distance
            end
        end
    end

    if not drifter then
        if not state.toldNoDrifter then
            state.toldNoDrifter = true
            Note("has no Drifter for the siege room squad")
        end
        return
    end

    state.lastDrifterAt = now
    state.drifterTurn = (state.drifterTurn or 0) + 1

    -- Turn about: enzyme on the squad, hallucinations in the siege room.
    local techId, position, what
    if state.drifterTurn % 2 == 1 and lead then
        techId, position, what = kTechId.EnzymeCloud, lead:GetOrigin(), "an Enzyme cloud on the squad"
    else
        techId, position, what = kTechId.Hallucinate, (lead and leadDistance < 12) and siegePoint or around, "Hallucinations"
    end

    local node = tree:GetTechNode(techId)
    local cost = LookupTechData(techId, kTechDataCostKey, 0)

    if not node or not node:GetAvailable() or team:GetTeamResources() < cost + (A.AlienReserve and A.AlienReserve() or 0) then
        return
    end

    local ok = pcall(drifter.PerformActivation, drifter, techId, position, Vector(0, 1, 0), commander)

    if ok and not state.toldDrifter then
        state.toldDrifter = true
        Note(string.format("has a Drifter follow the siege room squad (%s first)", what))
    end

end

-- Once the siege doors are open a bot commander contaminates the siege room (when the team has the biomass required by
-- the active tech tree) and puts a tunnel entrance on that infestation. Nobody has to be in there for it: it used to
-- wait for two aliens, and on a map where the way there is long none ever came (sg_cave). It waits only while more
-- marines than aliens are seen in there. The place is the one furthest from what the marines are seen to have there. The
-- contamination goes on until the entrance is mature: before that it has no infestation of its own to grow on. With all four tunnels in use, the nearest SiegeX-built forward
-- exit to the hive is given up for it (Front.lua).
local function GetIsInSiegeRoom(player, siegePoint)

    local name = player:GetLocationName()
    if A.IsSiegeRoomName(name) then
        local goalRoom = GetRoomName(siegePoint)
        return not A.IsSiegeRoomName(goalRoom) or name == goalRoom
    end

    -- A map without a room of that name: near the siege door (or the map's own siege spot) - but
    -- only once the siege doors are open. Before that nobody can be in a siege room, and on a map
    -- whose siege door is right by the hives (sg_atcs) the aliens at home counted as holding it:
    -- the commander put its siege room tunnel and Crag by its own hive and sent every bot at the
    -- marines' Command Station six minutes into the round.
    if state.siegeWhat == "the siege room" then
        return false
    end

    local rules = GetGamerules and GetGamerules()
    if not rules or not rules.GetSiegeDoorsOpen or not rules:GetSiegeDoorsOpen() then
        return false
    end

    return (player:GetOrigin() - siegePoint):GetLength() < (state.siegeRange or 14)

end

local function UpdateSiegeRoom(now)

    -- (A map with its own alien commander plan has its own way with the siege room.)
    if kSiegeConfig.botAlienSiegeRoom == false then
        return
    end

    local commander, brain = A.commander()
    local siegePoint = GetSiegePoint()
    if not commander or not brain or not siegePoint or A.blocked(siegePoint) then
        return
    end

    local team = commander:GetTeam()
    if not team then
        return
    end

    -- Who is in there, and the alien nearest the middle of it.
    local aliens, nearest, nearestDistance = 0, nil, nil
    local seen, marines = {}, 0

    for _, player in ipairs(GetEntitiesForTeam("Player", kTeam2Index)) do

        if not A.practice(player) and player:GetIsAlive() and not player:isa("Commander") and not player:isa("Embryo") and GetIsInSiegeRoom(player, siegePoint) then

            aliens = aliens + 1

            local distance = (player:GetOrigin() - siegePoint):GetLength()
            if not nearestDistance or distance < nearestDistance then
                nearest, nearestDistance = player, distance
            end

        end

    end

    for _, class in ipairs({ "Player", "ARC", "Sentry" }) do
        for _, ent in ipairs(GetEntitiesForTeam(class, kTeam1Index)) do
            if ent:GetIsAlive() and not ent:isa("Commander") and not A.practice(ent) and ent.GetIsSighted and ent:GetIsSighted()
                and GetIsInSiegeRoom(ent, siegePoint) then
                seen[#seen + 1] = ent:GetOrigin()
                if class == "Player" then marines = marines + 1 end
            end
        end
    end

    if aliens < (kSiegeConfig.botAlienSiegeRoomAliens or 0) then
        return
    end

    if not state.toldRoom then
        state.toldRoom = true
        Note(string.format("contaminates %s as soon as it can, a tunnel follows (%d aliens and %d marines seen in there)",
            state.siegeWhat or "the siege room", aliens, marines))
    end

    -- The place is kept while an attempt runs, or the contamination would be here and the tunnel there.
    if not state.siegeAnchor or now - state.siegeAnchorAt > 45 then
        local best, most = nearest and GetFloor(nearest:GetOrigin()) or siegePoint, nil
        if #seen > 0 or not nearest then
            local home = GetRoomName(siegePoint)
            for _, point in ipairs(A.GetSiegeFloor and A.GetSiegeFloor() or {}) do
                if GetRoomName(point) == home and not A.blocked(point) then
                    local clear = 20
                    for _, at in ipairs(seen) do clear = math.min(clear, (at - point):GetLength()) end
                    clear = clear - (point - siegePoint):GetLength() * 0.2
                    if not most or clear > most then best, most = point, clear end
                end
            end
        end
        state.siegeAnchor, state.siegeAnchorAt = GetFloor(best) or best, now
    end
    local anchor = state.siegeAnchor
    local room = GetRoomName(anchor)
    room = room ~= "" and room or "the siege room"

    -- Is the commander's tunnel up already? (A Gorge's own tunnel does not count.)
    local tunnel
    for _, entrance in ipairs(GetEntitiesForTeamWithinRange("TunnelEntrance", kTeam2Index, siegePoint, 60)) do
        if entrance:GetIsAlive() and not entrance:isa("GorgeTunnel") and GetIsInSiegeRoom(entrance, siegePoint) then
            tunnel = entrance
            break
        end
    end

    if tunnel then

        -- Contaminated until it stands on its own infestation, and a Crag goes by the tunnel for healing.
        if not state.toldTunnelUp then
            state.toldTunnelUp = true
            Note(string.format("has its tunnel in %s, a Crag follows", room))
        end

        if state.siegeTunnel ~= tunnel:GetId() then state.siegeTunnel, state.siegeHeld = tunnel:GetId(), 0 end
        if tunnel.GetIsInfested and not tunnel:GetIsInfested() and state.siegeHeld < 10 and now - (state.lastContaminationAt or -1000) >= 15 then
            local id = kTechId.Contamination
            local tree = team:GetTechTree()
            local node = tree and tree:GetTechNode(id)
            if node and node:GetAvailable() and team:GetTeamResources() >= LookupTechData(id, kTechDataCostKey, 0)
                and not (SiegeShieldCovers and SiegeShieldCovers(tunnel:GetOrigin())) then
                local spot = GetRandomBuildPosition and GetRandomBuildPosition(kTechId.Crag, tunnel:GetOrigin() + Vector(0, 1, 0), 3) or anchor
                local ok, made = pcall(brain.ExecuteTechId, brain, commander, id, spot, commander)
                if ok and made then state.lastContaminationAt, state.siegeHeld = now, state.siegeHeld + 1 end
            end
        end

        if kSiegeConfig.botAlienSiegeCrag ~= false and now - (state.lastCragAt or -1000) >= 30 then

            local has = false
            for _, crag in ipairs(GetEntitiesForTeamWithinRange("Crag", kTeam2Index, tunnel:GetOrigin(), 14)) do
                if crag:GetIsAlive() then
                    has = true
                    break
                end
            end

            local cost = LookupTechData(kTechId.Crag, kTechDataCostKey, 0)
            local tree = team:GetTechTree()
            local node = tree and tree:GetTechNode(kTechId.Crag)

            if not has and node and node:GetAvailable() and team:GetTeamResources() >= cost then

                state.lastCragAt = now

                local position = GetRandomBuildPosition and GetRandomBuildPosition(kTechId.Crag, tunnel:GetOrigin(), 6)
                local ok, made = false, nil
                if position then
                ok, made = pcall(brain.ExecuteTechId, brain, commander, kTechId.Crag, position, commander)
                end

                if ok and made then

                    Note(string.format("put down a Crag by the tunnel in %s (cost %d)", room, cost))
                end

            end

        end

        return

    end

    if marines > aliens then return end

    if now - (state.lastContaminationAt or -1000) >= (kSiegeConfig.botAlienSiegeContaminateEvery or 20) then

        local cost = LookupTechData(kTechId.Contamination, kTechDataCostKey, 0)
        local tree = team:GetTechTree()
        local node = tree and tree:GetTechNode(kTechId.Contamination)
        local allowed = node ~= nil and node:GetAvailable()

        if not allowed and not state.toldBioMass then
            state.toldBioMass = true
            Note("waiting for the tech tree to unlock Contamination")
        end

        if allowed and team:GetTeamResources() >= cost then

            local position = GetRandomBuildPosition and GetRandomBuildPosition(kTechId.Crag, anchor, 4) or anchor

            -- (Not where a Shield Generator blocks it: the resources would be gone for nothing.)
            if SiegeShieldCovers and SiegeShieldCovers(position or anchor) then
                state.lastContaminationAt = now
                return
            end

            local ok, made = pcall(brain.ExecuteTechId, brain, commander, kTechId.Contamination, position or anchor, commander)

            state.lastContaminationAt = now

            if ok and made then

                state.contaminations = (state.contaminations or 0) + 1
                if state.contaminations == 1 then
                    Note(string.format("contaminates %s (cost %d, again every %d seconds until the tunnel is up)",
                        room, cost, kSiegeConfig.botAlienSiegeContaminateEvery or 20))
                end
            end

        end

    end

    -- The tunnel, on infestation (the contamination's, a moment later).
    if kSiegeConfig.botAlienSiegeTunnel ~= false and A.AlienTunnelTo and GetIsPointOnInfestation(anchor) then

        local standing = false      -- (with a tunnel there this is not reached)

        if not standing then

            local hives = { }
            for _, hive in ipairs(GetEntitiesForTeam("Hive", kTeam2Index)) do
                if hive:GetIsAlive() and hive:GetIsBuilt() then
                    hives[#hives + 1] = hive
                end
            end

            if #hives > 0 then
                A.AlienTunnelTo(commander, brain, team, hives, now,
                    { point = anchor, room = room, what = "in ", key = "SiegeTunnel", recycle = true, allowArcRange = true })
            end

        end

    end

end

-- Established: the commander's tunnel stands in the siege room with a Crag by it. From then on
-- the alien bots are sent at the marines' Command Stations (all of them, the siege room squad
-- too), whatever the time on the siege doors.
local function GetIsEstablished()

    local siegePoint = GetSiegePoint()
    if not siegePoint then
        return false
    end

    for _, entrance in ipairs(GetEntitiesForTeamWithinRange("TunnelEntrance", kTeam2Index, siegePoint, 60)) do

        local other = entrance:GetIsAlive() and not entrance:isa("GorgeTunnel")
            and entrance:GetIsBuilt() and entrance:GetIsConnected() and entrance:GetOtherEntrance()
        if other and other:GetIsAlive() and other:GetIsBuilt() and other:GetIsConnected()
            and not entrance:GetIsCollapsing() and not other:GetIsCollapsing()
            and GetIsInSiegeRoom(entrance, siegePoint) then

            for _, crag in ipairs(GetEntitiesForTeamWithinRange("Crag", kTeam2Index, entrance:GetOrigin(), 14)) do
                if crag:GetIsAlive() and crag:GetIsBuilt() and GetIsInSiegeRoom(crag, siegePoint) then
                    return true
                end
            end

        end

    end

    return false

end

local function Update(now)

    local rules = GetGamerules and GetGamerules()
    if not rules or not rules.GetSiegeDoorTimes or not rules.GetGameStarted or not rules:GetGameStarted() then
        return
    end

    local roundStart = rules:GetGameStartTime()
    if state.round ~= roundStart then
        state = { round = roundStart }
    end

    local front, siege, sudden = SiegeXBotPhase(rules)
    if not siege and not (front and sudden) then
        if A.dropGorges then A.dropGorges() end
        return
    end

    if siege and not sudden then
        local ok, err = pcall(UpdateSiegeRoom, now)
        if not ok and not state.toldRoomError then
            state.toldRoomError = true
            Shared.Message("Siege alien siege room: " .. tostring(err))
        end
    end

    local config = kSiegeConfig
    local established = siege and not sudden and config.botAlienSiegeThenAttack ~= false and GetIsEstablished()
    local squadTime = siege and not sudden and not established
    local defend, hurt = FindHives(now)
    if (tonumber(config.botAlienHiveDefenders) or 0.34) <= 0 then defend = nil end
    -- Re-evaluate on loss, capture, emergency or sudden death even between renewals.
    local mode = sudden and "finish" or squadTime and "contest" or "attack"
    local point = squadTime and GetSiegePoint() or nil
    if point and A.blocked(point) then point = nil end
    local bots=GetAlienBots()
    if A.keepGorges then
        local ok, err = pcall(A.keepGorges, bots, now, Note)
        if not ok and not state.toldGorgeError then
            state.toldGorgeError = true
            Shared.Message("[SiegeX bots] Gorges for the siege: " .. tostring(err))
        end
        bots = GetAlienBots()       -- a bot that changes is another player
    end
    local squad,inSquad={},{}
    if point then squad,inSquad=UpdateSquad(bots,point) else state.squad=nil end
    local needsMarker=point and #squad>0 and not state.squadMarker
    state.squadList=inSquad
    local target
    for _, station in ipairs(GetEntitiesForTeam("CommandStation", kTeam1Index)) do
        if station:GetIsAlive() and not A.practice(station)
            and (not target or station:GetHealthScalar() < target:GetHealthScalar()) then
            target = station
        end
    end
    local targetFloor = target and (GetFloorBeside(target:GetOrigin()) or target:GetOrigin())
    UpdateDefence(bots, defend, inSquad, now)
    UpdateHealers(bots, hurt, now)
    state.goals, state.goalsAt = { squad = point and { point = point }, attack = targetFloor and { point = targetFloor, station = true },
        defend = state.defenders and state.defendGoal and { point = state.defendGoal } }, now
    if not needsMarker and state.mode == mode and state.objective == point
        and now - (state.lastMarkersAt or 0) < (config.botAlienSiegeRenew or 12) then
        if point and state.squadList then
            local commander = A.commander()
            if commander then UseDrifter(commander, state.squadList, point, now) end
        end
        return
    end
    if #bots==0 then state.lastMarkersAt=nil state.mode=nil return end
    state.mode,state.objective,state.lastMarkersAt=mode,point,now
    local siegePoint=point
    if target then
        restrict(A.mark(kTechId.ThreatMarker,targetFloor),"attack")
    end

    state.squadMarker=false
    if siegePoint and #squad > 0 then
        local marker=A.mark(kTechId.ExpandingMarker,siegePoint)
        state.squadMarker=marker~=nil
        restrict(marker,"squad")
    end
end

local nextCheck = 0
local failures

A.onUpdate(function()

    local now = Shared.GetTime()
    if now < nextCheck then
        return
    end
    nextCheck = now + kCheckInterval

    local ok, err = pcall(Update, now)
    if not ok then
        -- Tried again after a while; given up only when it keeps failing.
        failures = (failures or 0) + 1
        if failures >= 5 then
            Shared.Message("Siege alien siege waypoints retrying: " .. tostring(err))
            nextCheck = Shared.GetTime() + 15
        else
            Shared.Message("Siege alien siege waypoints failed (tried again in 10 seconds): " .. tostring(err))
            state.squadList = nil
            nextCheck = now + 10
        end
    end

end)
