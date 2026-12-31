-- Siege for build 347: a bot alien commander takes the resource nodes on its side.
--
-- The stock commander bot goes for one node at a time (it lays no further cyst while a cysted
-- node is still empty, and none at all in the first two minutes once it has three harvesters),
-- caps its harvesters by the round time, wants a room to count as safe, and spends on research
-- first. On a siege map the aliens have a resource room with ten nodes right behind their base
-- (sg_supersiege9001: "Alien Res") and four minutes before the doors open, and the bot ends up
-- with a handful of harvesters and no resources. So for an alien team commanded by a bot, on a
-- map without a commander plan of its own, this is done here, outside the brain:
--
--   * a free resource node within the hive walk limit or near a built Harvester or connected cyst in
--     the same room, with no marine within
--     botAlienBasicsEnemyRange metres:
--       - on infestation: a harvester is put on it;
--       - not on infestation: a cyst chain is laid to it, the way the commander's own cyst
--         button does. Nodes that lie together share one cyst in their middle: a new cyst kills
--         every other one within 7 m, so a cyst for each node never let the infestation grow.
--         While a cyst that will reach the node is still growing, nothing more is laid.
--
-- Every half minute a line in the server log says how many nodes there are of each kind and what
-- kept cysts from being laid.
--
-- The first botAlienBasicsFirst harvesters are bought as soon as they can be paid; after that
-- botAlienBasicsReserve resources are left for the brain's own plans. Up to
-- botAlienBasicsPerCheck purchases a second. A human commander is left alone.
-- botAlienBasics = false in sg_Config.lua switches it off.

local A = SiegeXAlienBots

if not Server or kSiegeConfig.botAlienBasics == false then
    return
end

local kCheckInterval = 1

local function Note(text)
    if SiegeXBotDebug then SiegeXBotDebug.note(2,text) end

    if kSiegeConfig.botAlienLog then
        Shared.Message("[SiegeX bots] aliens: SiegeX " .. text)
    end

end

local function GetRoom(point)

    local location = GetLocationForPoint and GetLocationForPoint(point)
    local name = location and location:GetName()
    return (name and name ~= "") and name or "no room"

end

-- The length of the way on foot from one point to the other, or nil if there is none.
local function GetWayLength(from, to)

    local points = PointArray()
    if not Pathing.GetPathPoints(from, to, points) then
        return nil
    end

    local count = #points
    if count == 0 then
        return (from - to):GetLengthXZ() < 1.5 and 0 or nil
    end

    if (points[count] - to):GetLengthXZ() > 2.5 or math.abs(points[count].y - to.y) > 3 then
        return nil
    end

    local length = (points[1] - from):GetLength()
    for index = 2, count do
        length = length + (points[index] - points[index - 1]):GetLength()
    end

    return length

end

-- Per round: resource point id -> { walk = metres from a hive or false, at = when measured,
-- cystAt = when a cyst chain was last laid to it }.
local nodes = { }
local nodesRound

local routes,previousHives,previousAnchors=0,{},{}
local measured = 0          -- ways measured in this check (a few per check: they are not cheap)

-- Pathing.GetClosestPoint answers a point with no walkable floor near it with that same point,
-- so it is asked a little off the level: an answer equal to the question means "nothing".
local function GetFloor(point)

    local query = Vector(point.x, point.y + 0.37, point.z)
    local found = Pathing.GetClosestPoint(query)

    if not found or (found - query):GetLength() < 0.001 or (found - query):GetLengthXZ() > 1.5 or math.abs(found.y - point.y) > 2 then
        return nil
    end
    return found

end

-- Floor to start walking from at a hive. A hive hangs 2.5 m over its tech point, so the tech
-- point is taken, and the floor a few metres round it (the hive itself blocks the floor).
local function GetStarts(hive)

    local attached = hive.GetAttached and hive:GetAttached()
    local origin = attached and attached:GetOrigin() or (hive:GetOrigin() - Vector(0, 2.5, 0))
    local starts = { }

    for step = 1, 8 do
        local angle = step * math.pi / 4
        local floor = GetFloor(Vector(origin.x + math.cos(angle) * 6, origin.y, origin.z + math.sin(angle) * 6))
        if floor then
            starts[#starts + 1] = floor
            if #starts >= 3 then
                break
            end
        end
    end

    if #starts == 0 then
        starts[1] = Pathing.GetClosestPoint(origin)
    end

    return starts

end

local function GetWalk(point, hives, now)

    local id = point:GetId()
    local info = nodes[id]
    if not info then
        info = { }
        nodes[id] = info
    end

    -- Refresh progressively, retaining a usable distance until its new probe.
    if (info.walk==nil or info.refresh or now-info.at>=(info.walk and 45 or 15))
        and measured<4 and routes>=3 then
        info.refresh=nil
        measured = measured + 1

        local origin = point:GetOrigin()
        local nearest, nearestDistance

        for _, hive in ipairs(hives) do
            local distance = (hive:GetOrigin() - origin):GetLength()
            if not nearestDistance or distance < nearestDistance then
                nearest, nearestDistance = hive, distance
            end
        end

        local to = GetFloor(origin) or Pathing.GetClosestPoint(origin)

        info.walk = false
        for _, from in ipairs(GetStarts(nearest)) do
            routes=routes-1
            local length = GetWayLength(from, to)
            if length then
                info.walk = length + 6
                break
            end
        end
        info.at = now

    end

    return info.walk, info

end

-- A long resource room can extend past the hive walk limit. Only finish
-- adjacent nodes in the same named room over a short, traversable route.
local function NearbyWalk(point,anchors,info)
    local target=point:GetOrigin()
    local room=GetRoom(target)
    if room=="no room" then return end
    local dest=GetFloor(target)
    if not dest then return end
    local list={}
    for _,source in ipairs(anchors) do
        local pos=source:GetOrigin()
        local distance=(target-pos):GetLength()
        if distance>2 and distance<=19 and GetRoom(pos)==room then
            list[#list+1]={source=source,pos=pos,d=distance}
        end
    end
    table.sort(list,function(a,b) return a.d<b.d end)
    local tries=0
    for i=info.resume or 1,#list do
        if routes==0 or tries>=3 then info.resume=i return nil,nil,true end
        local item=list[i]
        local start=GetFloor(item.pos+(target-item.pos)*(2/item.d))
        if start then
            routes,tries=routes-1,tries+1
            local walk=GetWayLength(start,dest)
            if walk and walk<=22 then info.resume=nil return walk+2,item.source end
        end
    end
    info.resume=nil
end

local stats = { noSpot = 0, noChain = 0, cannotPay = 0 }

-- What the team keeps back for the harvesters still to come (Reserve.lua asks).
local reserveNow, reserveAt = 0, 0

function A.AlienReserve()
    return Shared.GetTime() - reserveAt < 5 and reserveNow or 0
end

local kShare = 6.5          -- nodes this close are served together, and so far a cyst surely reaches

-- A living cyst that will bring infestation to this point but has not grown far enough yet. One
-- that has not grown up after 45 seconds (cut off, or under fire) does not count.
local cystSeen = setmetatable({ }, { __mode = "k" })
local function GetGrowingCyst(origin, teamNumber, now)

    for _, cyst in ipairs(GetEntitiesForTeamWithinRange("Cyst", teamNumber, origin, kShare)) do
        if cyst:GetIsAlive() and not A.practice(cyst) and math.abs(cyst:GetOrigin().y - origin.y) < 3 then
            cystSeen[cyst] = cystSeen[cyst] or now
            local full = cyst.GetInfestationMaxRadius and cyst:GetInfestationMaxRadius() or kInfestationRadius or 7.5
            local radius = cyst.GetCurrentInfestationRadius and cyst:GetCurrentInfestationRadius() or 0
            if now - cystSeen[cyst] < 45 and (not cyst:GetIsBuilt() or radius < full - 0.1) then
                return cyst
            end
        end
    end

end

-- The middle of the nodes round this one, taken ones too, if a cyst there reaches this node.
local function GetSharedFloor(origin)

    local x, z, count = 0, 0, 0
    local together = { }
    for _, point in ientitylist(Shared.GetEntitiesWithClassname("ResourcePoint")) do
        local other = point:GetOrigin()
        if (other - origin):GetLengthXZ() <= kShare + 0.5 and math.abs(other.y - origin.y) < 2 and not A.blocked(other) then
            x, z, count = x + other.x, z + other.z, count + 1
            together[count] = other
        end
    end
    if count < 2 then
        return nil
    end

    local floor = GetFloor(Vector(x / count, origin.y, z / count))
    if not floor or A.blocked(floor) or (floor - origin):GetLengthXZ() > kShare then
        return nil
    end
    -- Not on top of a node: a harvester has to stand there.
    for _, other in ipairs(together) do
        if (floor - other):GetLengthXZ() < 1.4 then
            return nil
        end
    end
    return floor

end

-- True when a cyst put here would kill one that stands.
local function GetWouldReplace(floor, teamNumber)

    for _, cyst in ipairs(GetEntitiesForTeamWithinRange("Cyst", teamNumber, floor, (kCystRedeployRange or 7) + 0.1)) do
        if cyst:GetIsAlive() then
            return true
        end
    end
    return false

end

-- A spot for a cyst by a resource node: walkable floor a couple of metres off the node that is
-- not infested. (The game's own pick sits above the floor, where the cyst chain code finds
-- nothing to walk on.)
-- The middle of a group of nodes comes first, then a spot by the node itself. One that costs the
-- team a standing cyst is used only when there is no other, and once a minute at most.
local function GetCystSpot(origin, info, teamNumber, now)

    local tried, near = 0, false
    local force = info.force
    info.force = nil

    local shared = GetSharedFloor(origin)
    if shared and #GetEntitiesForTeamWithinRange("Cyst", teamNumber, shared, 1.6) > 0 then
        shared = nil
    elseif shared and not force and GetWouldReplace(shared, teamNumber) then
        near, shared = true, nil
    end
    if shared then
        local points, parent, deferred = A.cystProbe("res", shared)
        if deferred then info.force = force return nil, nil, true end
        if points and #points > 0 and parent and not A.blockedChain(points) then
            return shared, #points
        end
    end

    -- Keep the three-chain budget, but continue around the node on the next attempt.
    local start = info.sample or 0
    local radii = { 2.5, 3.5, 1.5 }
    for index = 0, 23 do
        local sample = (start + index) % 24
        local radius = radii[1 + math.floor(sample / 8)]
        local angle = (sample % 8 + 1) * math.pi / 4
        info.sample = (sample + 1) % 24
        local floor = GetFloor(Vector(origin.x + math.cos(angle) * radius, origin.y, origin.z + math.sin(angle) * radius))

        local usable = floor and not A.blocked(floor) and not GetIsPointOnInfestation(floor)
        if usable and not force and GetWouldReplace(floor, teamNumber) then
            near = true
        elseif usable then

            tried = tried + 1

            local points, parent, deferred = A.cystProbe("res",floor)
            if deferred then info.sample,info.force=sample,force return nil,nil,true end
            if points and #points > 0 and parent and not A.blockedChain(points) then
                return floor, #points
            end

            -- Working out a chain is not cheap: a few spots per node and try.
            if tried >= 3 then
                return nil, true
            end

        end
    end

    if near and tried == 0 and now >= (info.nextForce or 0) then
        info.force, info.nextForce = true, now + 60
        return nil, nil, true
    end
    return nil, tried > 0

end
local nextSummary = 0
local nextHiveTry = 0
local lastFront, lastSiege, lastSecond

local function Update(now)

    local rules = GetGamerules and GetGamerules()
    if not rules or not rules.GetGameStarted or not rules:GetGameStarted() then
        return
    end


    local commander, brain = A.commander()
    local team = rules.GetTeam2 and rules:GetTeam2()
    if not commander or not brain or not team then
        return
    end

    local roundStart = rules:GetGameStartTime()
    if nodesRound ~= roundStart then
        nodes, nodesRound, nextHiveTry, reserveNow = { }, roundStart, 0, 0
    end

    local config = kSiegeConfig
    local teamNumber = team:GetTeamNumber()

    local hives = { }
    for _, hive in ipairs(GetEntitiesForTeam("Hive", teamNumber)) do
        if hive:GetIsAlive() and hive:GetIsBuilt() then
            hives[#hives + 1] = hive
        end
    end
    if #hives == 0 then
        return
    end

    local harvesters = 0
    local anchors, active = {}, {}
    for _, harvester in ipairs(GetEntitiesForTeam("Harvester", teamNumber)) do
        if harvester:GetIsAlive() then
            harvesters = harvesters + 1
            if harvester:GetIsBuilt() and GetIsPointOnInfestation(harvester:GetOrigin()) then
                anchors[#anchors + 1] = harvester
                active[harvester] = true
            end
        end
    end

    -- A connected chain can advance to the next row before the RT finishes.
    -- This only extends the local walk test. The chain still needs a legal parent.
    for _, cyst in ipairs(GetEntitiesForTeam("Cyst", teamNumber)) do
        if cyst:GetIsAlive() and cyst:GetIsConnected() and not A.practice(cyst)
            and not A.blocked(cyst:GetOrigin()) then
            anchors[#anchors + 1] = cyst
            active[cyst] = true
        end
    end

    local hiveSet,changed={},false
    for _,hive in ipairs(hives) do
        hiveSet[hive]=true
        if not previousHives[hive] then changed=true end
    end
    for hive in pairs(previousHives) do if not hiveSet[hive] then changed=true end end
    previousHives=hiveSet
    local expanded=false
    for anchor in pairs(active) do if not previousAnchors[anchor] then expanded=true break end end
    previousAnchors=active
    for _,info in pairs(nodes) do
        if changed then info.refresh=true end
        local lost=info.anchor and not active[info.anchor]
        if lost or changed or (expanded and not info.localWalk) then
            info.nextLocal,info.localWalk,info.anchor=nil,nil,nil
            if lost or changed then info.resume=nil end
        end
        if lost or changed or expanded then info.tryAt,info.price=nil,nil end
    end
    local tree = team:GetTechTree()
    local front, siege, sudden = SiegeXBotPhase(rules)
    local second = rules.GetSecondSiegeDoorsOpen and rules:GetSecondSiegeDoorsOpen()
    if front ~= lastFront or siege ~= lastSiege or second ~= lastSecond then
        for _,info in pairs(nodes) do
            info.refresh=true
            info.localWalk,info.anchor,info.resume,info.nextLocal=nil,nil,nil,nil
            info.tryAt,info.price=nil,nil
        end
        lastFront, lastSiege, lastSecond = front, siege, second
    end
    if sudden then
        reserveNow = 0
        return
    end
    local harvesterNode = tree and tree:GetTechNode(kTechId.Harvester)
    local harvesterCost = LookupTechData(kTechId.Harvester, kTechDataCostKey, kHarvesterCost or 8)
    local cystCost = kCystCost or 1

    local maxWalk = config.botAlienBasicsWalk or 110
    local enemyRange = config.botAlienBasicsEnemyRange or 15
    local cystWait = config.botAlienBasicsCystWait or 12
    local perCheck = config.botAlienBasicsPerCheck or 2
    local done = 0

    -- The free nodes on this side, the nearest on foot first.
    local wanted = { }
    measured,routes=0,12
    -- Give first-time and stale hive routes priority over local retries.
    local points={}
    for _,point in ientitylist(Shared.GetEntitiesWithClassname("ResourcePoint")) do
        if not point:GetAttached() and not A.blocked(point:GetOrigin())
            and not (SiegeXGorgeRequests and SiegeXGorgeRequests.claimsNode(point)) then
            local walk,info=GetWalk(point,hives,now)
            if walk~=nil then points[#points+1]={point=point,walk=walk,info=info} end
        end
    end

    for _,candidate in ipairs(points) do
        local point,walk,info=candidate.point,candidate.walk,candidate.info
        local nearby
        if (walk == false or (walk and walk > maxWalk)) and #anchors > 0 then
            if not info.nextLocal or now >= info.nextLocal then
                local deferred
                info.localWalk,info.anchor,deferred=NearbyWalk(point,anchors,info)
                info.nextLocal=now+(deferred and 1 or info.localWalk and 5 or 2)
            end
            nearby = info.localWalk and active[info.anchor] and info.localWalk
        end
        if (walk and walk <= maxWalk) or nearby then

            local held = true
            for _, enemy in ipairs(GetEntitiesForTeamWithinRange("Player", GetEnemyTeamNumber(teamNumber), point:GetOrigin(), enemyRange)) do
                if not A.practice(enemy) and enemy:GetIsAlive() then
                    held = false
                    break
                end
            end

            if held then
                local room = string.lower(GetRoom(point:GetOrigin()))
                local home = room:find("alien", 1, true) and room:find("res", 1, true)
                if GetIsPointOnInfestation(point:GetOrigin()) or not info.tryAt or now >= info.tryAt then
                    wanted[#wanted + 1] = { point = point, walk = nearby or walk, info = info,
                        rank = home and 0 or (nearby and 2 or 1) }
                end
            end

        end
    end

    table.sort(wanted, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.walk < b.walk
    end)

    -- Reserve for the opening harvesters and any remaining Alien Res nodes.
    local toCome = math.max(0, math.min(#wanted, (config.botAlienBasicsFirst or 10) - harvesters))
    local homeNodes = 0
    for _, entry in ipairs(wanted) do
        if entry.rank == 0 then homeNodes = homeNodes + 1 end
    end
    reserveNow = math.min(math.max(homeNodes, toCome), config.botAlienBasicsHoldFor or 4) * (harvesterCost + 3)
    reserveAt = now

    for _, entry in ipairs(wanted) do

        if done >= perCheck then
            break
        end

        local point, info = entry.point, entry.info
        local origin = point:GetOrigin()
        local reserve = (entry.rank == 0 or harvesters < (config.botAlienBasicsFirst or 10)) and 0 or (config.botAlienBasicsReserve or 15)
        local resources = team:GetTeamResources()

        if GetIsPointOnInfestation(origin) then

            if harvesterNode and harvesterNode:GetAvailable() and resources >= harvesterCost + reserve then

                pcall(brain.ExecuteTechId, brain, commander, kTechId.Harvester, origin, commander)

                if point:GetAttached() then
                    harvesters = harvesters + 1
                    done = done + 1
                    Note(string.format("put a Harvester in %s (cost %d, %d harvesters now)", GetRoom(origin), harvesterCost, harvesters))
                else
                    info.why, info.detail = "the game refused the harvester", nil
                end

            elseif not harvesterNode or not harvesterNode:GetAvailable() then
                info.why, info.detail = "harvesters are not available", nil
            else
                info.why, info.detail = "saving up", string.format("needs %d, has %d", harvesterCost + reserve, math.floor(resources))

            end

        elseif (not info.cystAt or now - info.cystAt >= cystWait) and (not info.tryAt or now >= info.tryAt)
            and not GetGrowingCyst(origin, teamNumber, now) then

            local cystPos,count,deferred
            if resources<cystCost or (info.price and resources<info.price and now<info.priceUntil) then
                deferred=true
                info.why,info.detail="not enough resources for the cysts",string.format("needs %d, has %d",info.price or cystCost,math.floor(resources))
            else
                info.price=nil
                cystPos,count,deferred=GetCystSpot(origin, info, teamNumber, now)
            end

            if deferred then
                -- Leave the node eligible on the next pass.
            elseif not cystPos then
                -- count: true when there was floor to try and no chain could be worked out to it.
                info.why, info.detail = count and "no cyst chain can reach it" or "no floor for a cyst beside it", nil
                if count then
                    stats.noChain = stats.noChain + 1
                else
                    stats.noSpot = stats.noSpot + 1
                end
                info.tryAt = now + 5 + math.random() * 5
            elseif resources < count * cystCost then
                info.price,info.priceUntil=count*cystCost,now+4
                info.why,info.detail="not enough resources for the cysts",string.format("needs %d, has %d",count*cystCost,math.floor(resources))
                stats.cannotPay = stats.cannotPay + 1
            elseif commander.BuildCystChain and commander:BuildCystChain(cystPos) then

                info.cystAt = now
                info.why = nil
                done = done + 1
                Note(string.format("laid %d cysts to a resource node in %s (cost %d)", count, GetRoom(origin), count * cystCost))

            else
                stats.noChain = stats.noChain + 1
                info.why, info.detail = "the cyst chain was refused", nil
                info.tryAt = now + 5
            end

        end

    end

    -- The next hive, as soon as it can be had: every hive the team has is built, a free tech
    -- point lies within 45 m of one, and botAlienHiveHarvesters harvesters stand (or the round
    -- is botAlienHiveSeconds old). The stock bot gets round to its third hive minutes later.
    if config.botAlienHive ~= false and now >= nextHiveTry then

        nextHiveTry = now + 3

        local building = false
        for _, hive in ipairs(GetEntitiesForTeam("Hive", teamNumber)) do
            if hive:GetIsAlive() and not hive:GetIsBuilt() then
                building = true
                break
            end
        end

        local hiveNode = tree and tree:GetTechNode(kTechId.Hive)
        local hiveCost = LookupTechData(kTechId.Hive, kTechDataCostKey, kHiveCost or 40)

        if not building and hiveNode and hiveNode:GetAvailable() and team:GetTeamResources() >= hiveCost
            and (harvesters >= (config.botAlienHiveHarvesters or 5) or now - roundStart >= (config.botAlienHiveSeconds or 90)) then

            for _, techPoint in ientitylist(Shared.GetEntitiesWithClassname("TechPoint")) do

                if not techPoint:GetAttached() and not A.blocked(techPoint:GetOrigin()) then

                    local near = false
                    for _, hive in ipairs(hives) do
                        if (hive:GetOrigin() - techPoint:GetOrigin()):GetLength() <= 45 then
                            near = true
                            break
                        end
                    end

                    if near then

                        pcall(brain.ExecuteTechId, brain, commander, kTechId.Hive, techPoint:GetOrigin(), commander)

                        if techPoint:GetAttached() then
                            Note(string.format("put down a Hive in %s (cost %d)", GetRoom(techPoint:GetOrigin()), hiveCost))
                            break
                        end

                    end

                end

            end

        end

    end

    -- Every half minute, where it stands (for the server log).
    if kSiegeConfig.botAlienLog and now >= nextSummary then

        nextSummary = now + 30

        local free, noWay, tooFar, unmeasured = 0, 0, 0, 0
        for _, point in ientitylist(Shared.GetEntitiesWithClassname("ResourcePoint")) do
            if not point:GetAttached() then
                free = free + 1
                local info = nodes[point:GetId()]
                if not info or info.walk == nil then
                    unmeasured = unmeasured + 1
                elseif info.walk == false then
                    noWay = noWay + 1
                elseif info.walk > maxWalk then
                    tooFar = tooFar + 1
                end
            end
        end

        Shared.Message(string.format("[SiegeX bots] aliens: resource nodes: %d harvesters, %d free nodes (%d on this side, %d with no way to them, %d too far, %d not measured yet); cysts since the last line: %d times no spot by the node, %d times no chain, %d times not enough resources",
            harvesters, free, #wanted, noWay, tooFar, unmeasured, stats.noSpot, stats.noChain, stats.cannotPay))

        stats.noSpot, stats.noChain, stats.cannotPay = 0, 0, 0

    end

end

-- Why a free node has no harvester yet, for the bot log (BotDebug.lua): a reason and details.
function A.nodeWhy(point)

    local now, origin = Shared.GetTime(), point:GetOrigin()
    local maxWalk = kSiegeConfig.botAlienBasicsWalk or 110
    local range = kSiegeConfig.botAlienBasicsEnemyRange or 15

    if select(3, SiegeXBotPhase(GetGamerules())) then return "sudden death" end
    if A.blocked(origin) then return "the map allows no infestation there" end
    if SiegeXGorgeRequests and SiegeXGorgeRequests.claimsNode(point) then return "kept for a Gorge's request" end

    local info = nodes[point:GetId()]
    if not info or info.walk == nil then return "way not measured yet" end

    if not info.localWalk then
        if info.walk == false then return "no way on foot from a hive" end
        if info.walk > maxWalk then
            return "too far from a hive", string.format("%.0f m, limit %d", info.walk, maxWalk)
        end
    end

    for _, enemy in ipairs(GetEntitiesForTeamWithinRange("Player", kTeam1Index, origin, range)) do
        if not A.practice(enemy) and enemy:GetIsAlive() then return "a marine is near it", enemy:GetName() end
    end

    if not GetIsPointOnInfestation(origin) and (GetGrowingCyst(origin, kTeam2Index, now)
        or info.cystAt and now - info.cystAt < (kSiegeConfig.botAlienBasicsCystWait or 12)) then
        return "cysts are laid, waiting for infestation"
    end
    if info.why then return info.why, info.detail end
    return "in line behind nearer nodes"

end

local nextCheck = 0

A.onUpdate(function()

    local now = Shared.GetTime()
    if now < nextCheck then
        return
    end
    nextCheck = now + kCheckInterval

    local ok, err = pcall(Update, now)
    if not ok then
        Shared.Message("Siege bot alien basics retrying: " .. tostring(err))
        nextCheck = Shared.GetTime() + 15
    end

end)
