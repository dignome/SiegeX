-- A marine who counts as swallowed although no Onos has him (with TEH). He is alive, so he is not in the queue at the
-- Infantry Portal, and nobody digests him, so he does not die either: on sg_cave a bot sat like that for ten minutes.
-- 1. How it came about: an Exo remembers which body its pilot had and gives it back when it is lost. A pilot who was
--    in an Onos when he got the Exo came out as a swallowed marine again, with no Onos anywhere. Such a body is not
--    remembered: he comes out as a marine.
-- 2. Whatever else leads there: swallowed for a second with no living Onos holding him (it died, for one), he is a marine again.
-- 3. A marine who got a jetpack in the stomach keeps its view as his weapon and cannot shoot. That is taken away.
-- A post hook on Exo.lua.
if not Server or not Exo or kSiegeConfig and kSiegeConfig.devourRescue == false then return end

local kSwallowed = "DevouredPlayer"
local kEvery, kWait = 0.5, 1

-- Which marine he is made: what he was before, if that is a marine who can walk.
local function bodyOf(name)
    for _, class in ipairs({ "JetpackMarine", "HeavyMarine" }) do
        local kind = rawget(_G, class)
        if kind and kind.kMapName and kind.kMapName == name then return name end
    end
    return Marine.kMapName
end

if not Exo.sxPilotBody then
    Exo.sxPilotBody = true
    local copy = Exo.CopyPlayerDataFrom
    function Exo:CopyPlayerDataFrom(player, ...)
        copy(self, player, ...)
        if self.prevPlayerMapName == kSwallowed then self.prevPlayerMapName = bodyOf(player.previousMapName) end
    end
end

if SiegeXDevourRescue then return end
SiegeXDevourRescue = true

local since = {}        -- entity id -> when he was first seen without an Onos
local function bad(v) return v.x ~= v.x or v.y ~= v.y or v.z ~= v.z end

-- The marines that living Onos have inside.
local function held()
    local out = {}
    for _, devour in ientitylist(Shared.GetEntitiesWithClassname("Devour")) do
        local onos = devour:GetParent()
        if devour.eatingPlayerId and devour.eatingPlayerId ~= 0 and onos and onos:isa("Onos") and onos:GetIsAlive() then out[devour.eatingPlayerId] = true end
    end
    return out
end

local function placeFor(player)
    local origin = player:GetOrigin()
    local size = LookupTechData(kTechId.Marine, kTechDataMaxExtents) or Vector(0.4, 0.95, 0.4)
    local filter = EntityFilterOne(player)
    if GetHasRoomForCapsule(size, origin + Vector(0, size.y + 0.05, 0), CollisionRep.Move, PhysicsMask.AllButPCsAndRagdolls, player) then return origin + Vector(0, 0.05, 0) end
    return GetRandomSpawnForCapsule(size.y, size.x, origin + Vector(0, 0.5, 0), 0.5, 6, filter)
        or Pathing.GetClosestPoint(origin) or origin
end

local function say(text)
    Shared.Message("[SiegeX] Devour: " .. text)
    if SiegeXBotDebug then SiegeXBotDebug.note(1, "devour: " .. text) end
end

local function free(player)
    local name, at = player:GetName(), player:GetOrigin()
    if bad(at) then
        say(name .. " was swallowed by no Onos and nowhere on the map; he respawns")
        return player:Kill()
    end
    local health, armor = player:GetHealth(), player:GetArmor()
    local place = Vector(placeFor(player))
    local marine = player:Replace(bodyOf(player.previousMapName), player:GetTeamNumber(), false, place)
    if marine.DevourEscape then marine:DevourEscape() end
    marine:SetVelocity(Vector(0, 0, 0))
    marine:SetHealth(math.max(1, math.min(health, marine:GetMaxHealth())))
    marine:SetArmor(math.min(armor, marine:GetMaxArmor()))
    say(string.format("%s was swallowed but no Onos had him; a marine again at %.0f %.0f %.0f", name, place.x, place.y, place.z))
end

-- The stomach as a weapon, on a marine who is out of it.
local function takeStomach(marine)
    local stomach = marine:GetWeapon(DevouredViewModel.kMapName)
    if not stomach then return end
    marine:RemoveWeapon(stomach)
    DestroyEntity(stomach)
    if not marine:GetWeaponInHUDSlot(3) then marine:GiveItem(Axe.kMapName, false) end
    if not marine:GetWeaponInHUDSlot(2) then marine:GiveItem(Pistol.kMapName, false) end
    local best = marine:GetWeaponInHUDSlot(1) or marine:GetWeaponInHUDSlot(2)
    if best then marine:SetActiveWeapon(best:GetMapName()) end
    say(marine:GetName() .. " still held the stomach as his weapon; taken away")
end

local function look(now)
    local inside, seen, todo = nil, {}, {}
    for _, marine in ipairs(GetEntitiesForTeam("Marine", kTeam1Index)) do
        if marine:GetIsAlive() then
            local id, lost = marine:GetId(), nil
            if marine:isa(kSwallowed) then
                inside = inside or held()
                lost = not inside[id] and free
            else
                lost = marine:GetWeapon(DevouredViewModel.kMapName) ~= nil and takeStomach
            end
            if lost then
                seen[id] = since[id] and now >= since[id] and since[id] or now
                if now - seen[id] >= kWait then todo[#todo + 1] = { marine, lost } seen[id] = nil end
            end
        end
    end
    since = seen
    for _, item in ipairs(todo) do
        local ok, problem = pcall(item[2], item[1])
        if not ok then say("could not be put right: " .. tostring(problem)) end
    end
end

local nextLook, broken = 0, nil
Event.Hook("UpdateServer", function()
    local now = Shared.GetTime()
    if now < nextLook and nextLook - now <= 30 then return end
    nextLook = now + kEvery
    if not rawget(_G, kSwallowed) or not rawget(_G, "DevouredViewModel") then return end
    local ok, problem = pcall(look, now)
    if not ok then
        nextLook = now + 30
        if broken ~= problem then broken = problem say("the look for lost marines failed: " .. tostring(problem)) end
    end
end)
