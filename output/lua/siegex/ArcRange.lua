-- ARCs with less range: arcRangeOutsideSiege while they stand outside the siege rooms, arcRangeInsideSiege while they
-- stand in one. SiegeX.json, for all maps or one, or the map's ns2_gamerules. Where marine rooms and alien halls lie wall
-- to wall, ARCs shelled the hall from a room that opens long before the siege doors (sg_siege2k4: 96 % of the hall by the
-- front was in range), and on sg_geeksiege_v332 the siege room lies wall to wall with the hive room.
-- It goes by where the ARC stands. What is not set keeps the full range. A map without a siege room (SiegeRooms.lua) keeps
-- the full range everywhere. TEH's tanks, which fight while they drive, are left alone.
-- Order: the map's entry in SiegeX.json, the map's ns2_gamerules (ArcRangeInsideSiege, ArcRangeOutsideSiege), SiegeX's own
-- value for the map (arcRangeMaps and arcRangeInsideMaps in sg_Config.lua: sg_bumrush), the one for all maps.
-- arcRangeRooms (SiegeX.json, in a map's entry, or arcRangeRooms in sg_Config.lua) gives single rooms a range of their own,
-- by their location names. It comes before all of these, also on a map without a siege room; 26 gives a room the full range.
-- The server tells the clients the range through the game info entity, for the commander's circle.
local kMost = 26

-- Outside the siege rooms and in them, nil for the full range.
local function limits()
    local info = GetGameInfoEntity and GetGameInfoEntity()
    local outside, inside = info and info.ArcRangeOutside or 0, info and info.ArcRangeInside or 0
    return outside > 0 and outside < ARC.kFireRange and outside or nil, inside > 0 and inside < ARC.kFireRange and inside or nil
end

local function roomAt(point)
    local room = GetLocationForPoint(point + Vector(0, 0.5, 0))
    return room and room:GetName() or ""
end

-- Capital letters do not matter, nor does a space too many at an end, which some maps have in a name (sg_bumrush).
local function plain(name) return (string.lower(name):gsub("^%s+", ""):gsub("%s+$", "")) end

-- The rooms with a range of their own, by their names in small letters, nil without one. The text: "13 Marine Hall" in each line.
local roomText, roomRanges = "", nil
local function ownRanges()
    local info = GetGameInfoEntity and GetGameInfoEntity()
    local text = info and info.ArcRangeRooms or ""
    if text ~= roomText then
        roomText, roomRanges = text, nil
        for range, name in string.gmatch(text, "([%d%.]+) ([^\n]+)") do
            roomRanges = roomRanges or { }
            roomRanges[plain(name)] = tonumber(range)
        end
    end
    return roomRanges
end

-- How far an ARC standing in a room of that name reaches, in metres.
function SiegeXArcReachIn(name)
    local own = ownRanges()
    local range = own and own[plain(name)]
    if range then return math.min(range, ARC.kFireRange) end
    local outside, inside = limits()
    if outside ~= inside and SiegeXIsSiegeRoomName(name) then outside = inside end
    return outside or ARC.kFireRange
end
-- ... at that point.
function SiegeXArcReach(point)
    local outside, inside = limits()
    if outside == inside and not ownRanges() then return outside or ARC.kFireRange end
    return SiegeXArcReachIn(roomAt(point))
end
-- Another text when a range has changed.
function SiegeXArcReachKey()
    local outside, inside = limits()
    ownRanges()
    return string.format("%s/%s/%s", tostring(outside), tostring(inside), roomText)
end
-- In the siege rooms that have no range of their own.
function SiegeXArcSiegeReach()
    local _, inside = limits()
    return inside or ARC.kFireRange
end

-- The same for one ARC, or nil when nothing is taken off. The room is looked up again only when it has moved.
local function reachOf(arc)
    local outside, inside = limits()
    local own = ownRanges()
    if not outside and not inside and not own then return end
    if ARCSpec and ARCSpec.GetIsMobileARC and ARCSpec.GetIsMobileARC(arc) then return end
    if outside == inside and not own then return outside end
    local at = arc:GetOrigin()
    local last = arc.sxReachAt
    if not last or (last - at):GetLength() > 0.1 then
        local name = roomAt(at)
        arc.sxReachAt, arc.sxReachRoom, arc.sxReachFull = Vector(at), plain(name), SiegeXIsSiegeRoomName(name)
    end
    local range = own and own[arc.sxReachRoom]
    if range then return range < ARC.kFireRange and range or nil end
    if arc.sxReachFull then return inside end
    return outside
end
local function beyond(arc, point)
    local range = point and reachOf(arc)
    return range and (point - arc:GetOrigin()):GetLengthXZ() > range or false
end

if Server then
    local function wanted(name, field, key)
        local map = Shared.GetMapName()
        local list = kSiegeConfig[field] or {}
        local given = kSiegeConfig.numbersGiven and kSiegeConfig.numbersGiven[name .. "/" .. map]
        local rules = not given and GetGamerules and GetGamerules()
        local own = tonumber(rules and rules[key]) or 0
        if own > 0 then return math.max(8, math.min(kMost, own)) end
        return tonumber(list[map] or kSiegeConfig[name]) or 0
    end
    -- As text for the clients. Rooms the map does not have are named once in the server log.
    local toldRooms
    local function roomsAsText()
        local list, names = kSiegeConfig.arcRangeRooms and kSiegeConfig.arcRangeRooms[Shared.GetMapName()], { }
        for name in pairs(list or { }) do names[#names + 1] = name end
        table.sort(names)
        local lines, said, missing, there = { }, { }, { }, { }
        for _, room in ipairs(#names > 0 and GetLocations() or { }) do there[plain(room:GetName())] = true end
        for _, name in ipairs(names) do
            if there[plain(name)] then
                lines[#lines + 1] = string.format("%.4g %s", list[name], name)
                said[#said + 1] = string.format("%s %.4g m", name, list[name])
            else missing[#missing + 1] = name end
        end
        local text = (#said > 0 and "ARC range by room: " .. table.concat(said, ", ") or "ARC range by room: off")
            .. (#missing > 0 and ". Not on this map: " .. table.concat(missing, ", ") or "")
        if text ~= toldRooms then
            if toldRooms or #names > 0 then Shared.Message("[siegex] " .. text) end
            toldRooms = text
        end
        return table.concat(lines, "\n")
    end
    local told, nextLook = { }, 0
    local function set(info, field, range, found, where)
        if range >= kMost then range = 0 end
        local text = "off"
        if range > 0 then
            text = found and string.format("%.4g m", range) or "not used, no room on this map is a siege room"
            if not found then range = 0 end
        end
        if info[field] ~= range then info[field] = range end
        if text ~= told[field] then
            if told[field] or text ~= "off" then Shared.Message("[siegex] ARC range " .. where .. " the siege rooms: " .. text) end
            told[field] = text
        end
    end
    Event.Hook("UpdateServer", function()
        local now = Shared.GetTime()
        if now < nextLook then return end
        nextLook = now + 1
        local info = GetGameInfoEntity and GetGameInfoEntity()
        if not info then return end
        local rooms = roomsAsText()
        if (info.ArcRangeRooms or "") ~= rooms then info.ArcRangeRooms = rooms end
        local outside = wanted("arcRangeOutsideSiege", "arcRangeMaps", "ArcRangeOutsideSiege")
        local inside = wanted("arcRangeInsideSiege", "arcRangeInsideMaps", "ArcRangeInsideSiege")
        local found = false
        if outside > 0 or inside > 0 then
            for _, room in ipairs(GetLocations()) do
                found = found or SiegeXIsSiegeRoomName(room:GetName())
            end
        end
        set(info, "ArcRangeOutside", outside, found, "outside")
        set(info, "ArcRangeInside", inside, found, "in")
    end)
end

-- Over the last version of these: TEH and map mods replace some of them.
local installed = false
Event.Hook("MapPostLoad", function()
    if installed or not ARC then return end
    installed = true

    local canFire = ARC.GetCanFireAtTargetActual
    function ARC:GetCanFireAtTargetActual(target, ...)
        if target and beyond(self, target:GetOrigin()) then return false end
        return canFire(self, target, ...)
    end
    local validate = ARC.ValidateTargetPosition
    function ARC:ValidateTargetPosition(position, ...)
        if beyond(self, position) then return false end
        return validate(self, position, ...)
    end
    local radius = ARC.GetVisualRadius
    if radius then
        function ARC:GetVisualRadius(...)
            local range, full = reachOf(self), radius(self, ...)
            if range and type(full) == "number" then return math.min(full, range) end
            return full
        end
    end

    if not Server then return end
    local given = ARC.OnOrderGiven
    if given then
        function ARC:OnOrderGiven(order, ...)
            if order and (order:GetType() == kTechId.Attack or order:GetType() == kTechId.SetTarget) then
                local target = Shared.GetEntity(order:GetParam())
                if target and beyond(self, target:GetOrigin()) then return end
            end
            return given(self, order, ...)
        end
    end
    -- The target went away while the ARC was aiming, or the setting changed.
    local fire = ARC.PerformAttack
    if fire then
        function ARC:PerformAttack(...)
            if self.targetPosition and beyond(self, self.targetPosition) then
                self.targetPosition, self.targetedEntity = nil, Entity.invalidId
            end
            return fire(self, ...)
        end
    end
end)
