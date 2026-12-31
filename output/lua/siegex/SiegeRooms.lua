-- Is a room of that name a siege room? Its name says so (siegeRoomNames in sg_Config.lua), unless the aliens have a tech
-- point in a room of that name: then it is their hive room, whatever it is called (sg_geeksiege_v332: the hive room's three
-- parts are "Geek", "Siege" and "( ! )"). Only tech points the map gives to the aliens alone count.
-- A map can have its own list instead (siegeRooms in SiegeX.json): then just the rooms on it are siege rooms, by their
-- whole names, and neither rule above counts. siegeRooms2 names the rooms behind the second siege doors: they are siege
-- rooms as well, and the bots turn to them once those doors are open. The clients get the list through the game info entity.
-- Server and client: tech points are sent to every player, with the team they are for.
local kKeep = 5         -- seconds an answer is kept: a client gets the tech points a moment after the map
local answers, at, map = {}, nil, nil

local function look()
    local hives = {}
    for _, point in ientitylist(Shared.GetEntitiesWithClassname("TechPoint")) do
        if point.allowedTeamNumber == kTeam2Index then
            local room = GetLocationForPoint(point:GetOrigin() + Vector(0, 0.5, 0))
            if room then hives[room:GetName()] = true end
        end
    end
    return hives
end

-- The map's own lists as one text, "" without one. "=": these and no others, "+": these as well as the rooms found by the
-- two rules (only siegeRooms2 is given).
function SiegeXSiegeRoomList()
    if Server then
        local own = kSiegeConfig.siegeRoomMaps and kSiegeConfig.siegeRoomMaps[Shared.GetMapName()]
        local second = kSiegeConfig.siegeRoom2Maps and kSiegeConfig.siegeRoom2Maps[Shared.GetMapName()]
        if not own and not second then return "" end
        local all = {}
        for _, rooms in ipairs({ own or {}, second or {} }) do
            for _, room in ipairs(rooms) do all[#all + 1] = room end
        end
        return (own and "=" or "+") .. table.concat(all, "\n")
    end
    local info = GetGameInfoEntity and GetGameInfoEntity()
    return info and info.SiegeRooms or ""
end

-- Server only: is it one behind the second siege doors, by the map's list? Nil when the map has no such list.
function SiegeXIsSecondSiegeRoomName(name)
    local second = kSiegeConfig.siegeRoom2Maps and kSiegeConfig.siegeRoom2Maps[Shared.GetMapName()]
    if not second or #second == 0 then return nil end
    for _, room in ipairs(second) do
        if string.lower(room) == string.lower(name or "") then return true end
    end
    return false
end

local hives, list, listed = {}, "", nil
function SiegeXIsSiegeRoomName(name)
    if type(name) ~= "string" or name == "" then return false end
    local now = Shared.GetTime()
    if not at or map ~= Shared.GetMapName() or now < at or now - at > kKeep then
        answers, at, map, hives = {}, now, Shared.GetMapName(), look()
        list, listed = SiegeXSiegeRoomList(), nil
        if list ~= "" then
            listed = {}
            for room in string.gmatch(string.sub(list, 2), "[^\n]+") do listed[string.lower(room)] = true end
        end
    end
    local answer = answers[name]
    if answer == nil then
        answer = false
        local lower = string.lower(name)
        if listed and listed[lower] then answer = true
        elseif string.sub(list, 1, 1) ~= "=" then
            for _, word in ipairs(not hives[name] and kSiegeConfig.siegeRoomNames or {}) do
                if string.find(lower, string.lower(word), 1, true) then answer = true break end
            end
        end
        answers[name] = answer
    end
    return answer
end

if Server and Event then
    local nextLook = 0
    Event.Hook("UpdateServer", function()
        local now = Shared.GetTime()
        if now < nextLook then return end
        nextLook = now + 1
        local info = GetGameInfoEntity and GetGameInfoEntity()
        local text = info and SiegeXSiegeRoomList()
        if info and info.SiegeRooms ~= text then info.SiegeRooms = text end
    end)
end
