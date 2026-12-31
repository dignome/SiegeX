-- Server only. ValidateSpawnPoint checks capsule clearance and traces back
-- to the station. A build-tech check would require a commander purchase node.
local function base(team)
    local point = team.startTechPoint
    local station = point and point:GetAttached()
    if station and station:isa("CommandStation") and station:GetTeamNumber() == team:GetTeamNumber()
        and station:GetIsAlive() and station:GetIsBuilt() then
        return point, station
    end
    -- Maps with custom starts may only set the station's attachment.
    for _, cs in ipairs(GetEntitiesForTeam("CommandStation", team:GetTeamNumber())) do
        local attached = cs:GetAttached()
        if attached and cs:GetIsAlive() and cs:GetIsBuilt() and not (SiegeXPractice and SiegeXPractice.inside(cs)) then
            return attached, cs
        end
    end
end

local function findFloor(point, station, radius, offset)
    local origin = point:GetOrigin()
    local above = Vector(0, 1, 0)
    local filter = EntityFilterOne(station)
    local extents = Vector(0.85, 0.5, 0.85)
    for i = 0, 11 do
        local angle = offset + i * math.pi / 6
        local probe = origin + Vector(math.cos(angle) * radius, 0.5, math.sin(angle) * radius)
        local bottom = ValidateSpawnPoint(probe, 1, 0.9, filter, origin + above)
        if not bottom then
            -- Half a metre lower, for bases with a low ceiling.
            probe.y = origin.y + 0.1
            bottom = ValidateSpawnPoint(probe, 1, 0.9, filter, origin + above)
        end
        if bottom then
            -- The capsule returns its lower sphere centre. Snap the model to the floor.
            local trace = Shared.TraceRay(bottom + above, bottom - above * 2, CollisionRep.Move, PhysicsMask.AllButPCs, nil)
            local pos = trace.endPoint
            if trace.fraction < 1 and not trace.entity and trace.normal.y > 0.9
                and math.abs(pos.y - origin.y) < 1.5
                and Pathing.GetIsFlagSet(pos, extents, Pathing.PolyFlag_Walk)
                and not Pathing.GetIsFlagSet(pos, extents, Pathing.PolyFlag_NoBuild)
                and not GetIsPointOnInfestation(pos)
                and #GetEntitiesWithinRange("Player", pos, 1.8) == 0
                and (not SiegeXCutOff or (SiegeXCutOff(pos, 1.3, origin) or 0) <= 6)
                and #GetEntitiesWithinRange("InfantryPortal", pos, 2.5) == 0
                and #GetEntitiesWithMixinForTeamWithinRange("Construct", station:GetTeamNumber(), pos, 2.2) == 0 then
                return pos
            end
        end
    end
end

-- Places of the map's own: startShieldSpots in sg_Config.lua, or "shieldGenerators" in its entry in SiegeX.json. An empty
-- list: none on this map. Each one is put exactly there, or a little aside when something stands in the way.
local kExact, kAside = 3, { 1.2, 1.8, 2.5, 3.2, 4 }      -- tries for the very place, then metres from it
local kMostSpots = 6
local function spots()
    local list = kSiegeConfig and kSiegeConfig.startShieldSpots
    return list and list[Shared.GetMapName()]
end

local function freePlace(at, spot, number, exact)
    local above = Vector(0, 1, 0)
    if exact then
        -- Chosen by hand: only what stands there counts.
        local trace = Shared.TraceRay(at + above * 0.8, at - above * 1.5, CollisionRep.Move, PhysicsMask.AllButPCs, nil)
        if trace.fraction <= 0 or trace.fraction >= 1 or trace.entity then return end
        at = trace.endPoint
    else
        local bottom = ValidateSpawnPoint(at + above * 0.5, 1, 0.9, EntityFilterAll(), spot + above)
        if not bottom then return end
        local trace = Shared.TraceRay(bottom + above, bottom - above * 2, CollisionRep.Move, PhysicsMask.AllButPCs, nil)
        if trace.fraction >= 1 or trace.entity or trace.normal.y <= 0.9 or math.abs(trace.endPoint.y - spot.y) > 0.8 then return end
        at = trace.endPoint
        if not Pathing.GetIsFlagSet(at, Vector(0.85, 0.5, 0.85), Pathing.PolyFlag_Walk)
            or SiegeXCutOff and (SiegeXCutOff(at, 1.3, spot) or 0) > 6 then return end
    end
    if #GetEntitiesWithinRange("Player", at, 1.6) > 0 or #GetEntitiesWithinRange("InfantryPortal", at, 2.5) > 0
        or #GetEntitiesWithMixinForTeamWithinRange("Construct", number, at, exact and 1.8 or 2.2) > 0 then return end
    return at
end

local function place(pos, number)
    local generator = CreateEntity(ShieldGenerator.kMapName, pos, number)
    if not generator then return false end
    generator:SetConstructionComplete()
    Shared.Message("[SiegeX] Starting Shield Generator at " .. tostring(pos))
    return true
end

-- True when all stand.
local function placeSpots(list, state, number)
    state.placed = state.placed or {}
    local missing = false
    for i = 1, math.min(#list, kMostSpots) do
        if not state.placed[i] then
            local spot = Vector(list[i][1], list[i][2], list[i][3])
            for _, existing in ipairs(GetEntitiesForTeam("ShieldGenerator", number)) do
                if existing:GetIsAlive() and (existing:GetOrigin() - spot):GetLength() <= 0.5 then state.placed[i] = true end
            end
            local pos = not state.placed[i] and freePlace(spot, spot, number, true)
            if not state.placed[i] and not pos and state.tries >= kExact and (not SiegeXFloorReady or SiegeXFloorReady(spot)) then
                local radius = kAside[(state.tries - kExact) % #kAside + 1]
                for k = 0, 11 do
                    local angle = k * math.pi / 6
                    pos = freePlace(spot + Vector(math.cos(angle) * radius, 0, math.sin(angle) * radius), spot, number)
                    if pos then break end
                end
            end
            if pos and place(pos, number) then state.placed[i] = true end
            missing = missing or not state.placed[i]
        end
    end
    state.tries = state.tries + 1
    return not missing
end

function SiegeXStartDefenses(rules)
    if rules.sxDefenseDone then return end
    if kSiegeConfig and kSiegeConfig.startShieldGenerator==false then rules.sxDefenseDone=true return end
    local now = Shared.GetTime()
    local state = rules.sxDefenseStart
    if not state then
        state = { nextTry = now, deadline = now + 15, tries = 0 }
        rules.sxDefenseStart = state
    end
    if now < state.nextTry then return end
    if now >= state.deadline then
        rules.sxDefenseDone = true
        local list = spots()
        for i = 1, list and math.min(#list, kMostSpots) or 0 do
            if not (state.placed and state.placed[i]) then
                Shared.Message(string.format("[SiegeX] Could not place starting Shield Generator %d at %.1f %.1f %.1f", i, list[i][1], list[i][2], list[i][3]))
            end
        end
        if not list then Shared.Message("[SiegeX] Could not place starting Shield Generator") end
        return
    end
    state.nextTry = now + 1
    local team = rules:GetTeam1()
    if not team then return end
    local list = spots()
    if list then
        if placeSpots(list, state, team:GetTeamNumber()) then rules.sxDefenseDone = true end
        return
    end
    local point, station = base(team)
    if not point then return end
    local number = team:GetTeamNumber()
    for _, existing in ipairs(GetEntitiesForTeam("ShieldGenerator", number)) do
        if existing:GetIsAlive() and (existing:GetOrigin() - point:GetOrigin()):GetLength() <= 10 then
            rules.sxDefenseDone = true
            return
        end
    end
    -- The floor round the station is walked over the next second or so.
    if SiegeXFloorReady and not SiegeXFloorReady(point:GetOrigin()) then return end
    local pos = findFloor(point, station, 3.5 + state.tries % 5, state.tries * 0.2)
    state.tries = state.tries + 1
    if pos and place(pos, number) then rules.sxDefenseDone = true end
end
