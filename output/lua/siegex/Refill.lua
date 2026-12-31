-- Register only level entities. A vacancy belongs to a spawn point,
-- independent of the player who picked up the original item.
if not Server then return end
local spots = {}
local nextCheck = 0

local loaded = NS2Gamerules.OnMapPostLoad
function NS2Gamerules:OnMapPostLoad(...)
    loaded(self, ...)
    spots = {}
    nextCheck = 0
    local function register(name, class)
        local count = 0
        for _, item in ientitylist(Shared.GetEntitiesWithClassname(name)) do
            if item:GetIsMapEntity() then
                local spot = {origin = Vector(item:GetOrigin()), angles = item:GetAngles(), mapName = class.kMapName}
                -- Keep the map settings on the spot across replacement entities.
                if name == "SiegeJumpPackDrop" then
                    spot.delay = math.max(0, tonumber(item.respawnDelay) or 60)
                    spot.timed = item.respawnEnabled ~= false
                    spot.onReset = item.refillOnReset ~= false
                end
                spots[#spots+1] = spot
                item.sxSpawn = spot
                count = count + 1
            end
        end
        Shared.Message("[siegex] Map " .. class.kMapName .. ": " .. count)
    end
    if SiegeXRefillPacks then register("SiegeJumpPackDrop", SiegeJumpPackDrop) end
    register("SiegeNinjaCloakDrop", SiegeNinjaCloakDrop)
end

local function refill(now, reset)
    for _, spot in ipairs(spots) do
        if spot.due and ((reset and spot.onReset ~= false) or now >= spot.due) then
            local item = Server.CreateEntity(spot.mapName, {
                origin = Vector(spot.origin), angles = spot.angles
            })
            if item then
                item:SetMapEntity()
                item.sxSpawn = spot
                spot.due = nil
            else
                spot.due = now + 1
            end
        end
    end
end

-- The server operator's own pickups (SiegeX.json, ServerConfig.lua), on any map: { mapName, origin, delay, timed }.
-- They come on top of the map's. A new list takes the place of the one before; what players carry stays.
function SiegeXServerPickups(list)
    for index = #spots, 1, -1 do
        local spot = spots[index]
        if spot.server then
            table.remove(spots, index)
            for _, name in ipairs({"SiegeJumpPackDrop", "SiegeNinjaCloakDrop"}) do
                local old = {}
                for _, item in ientitylist(Shared.GetEntitiesWithClassname(name)) do
                    if item.sxSpawn == spot then old[#old+1] = item end
                end
                for _, item in ipairs(old) do
                    item.sxSpawn = nil
                    DestroyEntity(item)
                end
            end
        end
    end
    for _, new in ipairs(list) do
        spots[#spots+1] = {server = true, mapName = new.mapName, origin = Vector(new.origin), angles = Angles(0, 0, 0),
            delay = new.delay, timed = new.timed, due = 0}
    end
    nextCheck = 0
end

-- One more, and one less, while the map runs (AdminSpawn.lua). The others stay as they are.
function SiegeXAddServerPickup(new)
    spots[#spots+1] = {server = true, mapName = new.mapName, origin = Vector(new.origin), angles = Angles(0, 0, 0),
        delay = new.delay, timed = new.timed, due = 0}
    nextCheck = 0
end
function SiegeXDropServerPickup(mapName, x, y, z)
    for index = #spots, 1, -1 do
        local spot = spots[index]
        if spot.server and spot.mapName == mapName and math.abs(spot.origin.x - x) < 0.02
            and math.abs(spot.origin.z - z) < 0.02 and math.abs(spot.origin.y - y) < 4.5 then
            table.remove(spots, index)
            for _, name in ipairs({"SiegeJumpPackDrop", "SiegeNinjaCloakDrop"}) do
                for _, item in ientitylist(Shared.GetEntitiesWithClassname(name)) do
                    if item.sxSpawn == spot then
                        item.sxSpawn = nil
                        DestroyEntity(item)
                        return
                    end
                end
            end
            return
        end
    end
end

-- Items an admin puts down for now: { id, entity }. Gone when taken, and at the next round.
local once = {}
function SiegeXSpawnOnce(mapName, origin)
    local item = Server.CreateEntity(mapName, { origin = Vector(origin), angles = Angles(0, 0, 0) })
    if item then SiegeXKeepOnce(item) end
    return item ~= nil
end
function SiegeXKeepOnce(entity)
    once[#once+1] = { id = entity:GetId(), entity = entity }
end
local function distance(a, at)
    return math.sqrt((a.x - at[1]) ^ 2 + (a.y - at[2]) ^ 2 + (a.z - at[3]) ^ 2)
end
function SiegeXNearestOnce(at, reach)
    local best, gap
    for index = #once, 1, -1 do
        local entry = once[index]
        if not rawequal(Shared.GetEntity(entry.id), entry.entity) then
            table.remove(once, index)
        else
            local d = distance(entry.entity:GetOrigin(), at)
            if d < (gap or reach) then best, gap = entry, d end
        end
    end
    return best, gap
end
function SiegeXDropOnce(entry)
    for index, other in ipairs(once) do
        if other == entry then table.remove(once, index) break end
    end
    if rawequal(Shared.GetEntity(entry.id), entry.entity) then DestroyEntity(entry.entity) end
end
-- Does a pickup of this sort lie within reach? With skip, those put down for now do not count.
function SiegeXPickupNear(mapName, at, reach, skip)
    local class = mapName == "siegejumppackdrop" and "SiegeJumpPackDrop" or "SiegeNinjaCloakDrop"
    for _, item in ientitylist(Shared.GetEntitiesWithClassname(class)) do
        local ours = false
        for _, entry in ipairs(once) do ours = ours or rawequal(entry.entity, item) end
        if not (skip and ours) and distance(item:GetOrigin(), at) < reach then return true end
    end
    return false
end

local resetGame = NS2Gamerules.ResetGame
function NS2Gamerules:ResetGame(...)
    while #once > 0 do SiegeXDropOnce(once[#once]) end
    resetGame(self, ...)
    nextCheck = 0
    refill(Shared.GetTime(), true)
end

Event.Hook("UpdateServer", function()
    if #spots == 0 then return end
    local now = Shared.GetTime()
    if now < nextCheck then return end
    nextCheck = now + 0.25
    refill(now, false)
end)
