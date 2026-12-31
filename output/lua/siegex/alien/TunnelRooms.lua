-- Siege for build 347: a bot alien commander does not put both ends of a tunnel in one room.
--
-- The stock commander bot links its main hive by tunnel to the nearest tech point whose room has
-- no tunnel yet. On a siege map the alien tech points often stand in one room (sg_geothermal: all
-- three in the Hive Room), and SiegeSafe.lua moves tunnel entrances off to the side of
-- the hive, so the bot ended up digging a tunnel from one side of its own hive room to the other:
-- resources spent on a tunnel nobody needs, and a tunnel mouth that pulls passing bots back home.
--
-- Here a tunnel entrance is not put down where the location name is the same as that of the
-- entrance it would be paired with. The lone entrance stays for a better use: Front.lua
-- pairs a tunnel that stands without a partner with its forward position.
--
-- Nor within botAlienTunnelMinApart metres (40) of that entrance, whatever the rooms are called
-- (2026-12-12, sg_trimsiege: a tunnel from the hive room to the edge of Caves, its ends 9 m
-- apart, which the alien bots then kept walking to).
--
-- This hook is loaded before SiegeSafe.lua (AlienBots.lua), so it sees the spot that
-- the tunnel finally goes to. A human commander is never touched. botAlienTunnelRooms = false in
-- sg_Config.lua switches it off.

local A = SiegeXAlienBots

if not Server or not AlienCommanderBrain or not AlienCommanderBrain.ExecuteTechId or kSiegeConfig.botAlienTunnelRooms == false then
    return
end

local kNoteEvery = 30

local buildIds          -- the tunnel build techs, by id

local function GetBuildIds()

    if not buildIds then
        buildIds = { }
        for _, name in ipairs({ "BuildTunnelEntryOne", "BuildTunnelEntryTwo", "BuildTunnelEntryThree", "BuildTunnelEntryFour",
                                "BuildTunnelExitOne", "BuildTunnelExitTwo", "BuildTunnelExitThree", "BuildTunnelExitFour" }) do
            local id = kTechId[name]
            if id then
                buildIds[id] = true
            end
        end
    end

    return buildIds

end

local function GetRoomName(point)
    local location = GetLocationForPoint and GetLocationForPoint(point)
    return location and location:GetName() or ""
end

-- The entrance already standing that a tunnel built with techId would be paired with.
local function GetPartner(teamNumber, techId)

    local teamInfo = GetTeamInfoEntity and GetTeamInfoEntity(teamNumber)
    local manager = teamInfo and teamInfo.GetTunnelManager and teamInfo:GetTunnelManager()
    if not manager or not manager.GetComplimentaryBuildTechIdForTunnelEntrance then
        return nil
    end

    for _, entrance in ipairs(GetEntitiesForTeam("TunnelEntrance", teamNumber)) do
        if entrance:GetIsAlive() and manager:GetComplimentaryBuildTechIdForTunnelEntrance(entrance:GetId()) == techId then
            return entrance
        end
    end

    return nil

end

-- Check the completed route in either direction, including exits still growing.
local function AlreadyLinked(teamNumber, here, there)
    if here == "" or there == "" then return false end
    for _, entrance in ipairs(GetEntitiesForTeam("TunnelEntrance", teamNumber)) do
        local other = entrance:GetIsAlive() and entrance.GetOtherEntrance and entrance:GetOtherEntrance()
        if other and other:GetIsAlive() and not entrance.killWithoutCollapse and not other.killWithoutCollapse then
            local first = GetRoomName(entrance:GetOrigin())
            if first == here or first == there then
                local second = GetRoomName(other:GetOrigin())
                if (first == here and second == there) or (first == there and second == here) then
                    return true
                end
            end
        end
    end
    return false
end

-- A tunnel of the commander's own choice that is refused again and again. It is the first thing on his list, so he asked
-- for it every four seconds for seven minutes and did nothing else (sg_siege2k4, 2026-12-29: 200 resources, never spent).
-- After three times he does without it for a while. What Front.lua and Flank.lua want does not go by this.
local kMuteAfter, kMuteFor = 3, 60
local refusals = { }

local function Refused(techId)
    local now, entry = Shared.GetTime(), refusals[techId]
    if not entry or now < entry.at or now - entry.at > kMuteFor then entry = { count = 0 } refusals[techId] = entry end
    entry.count, entry.at = entry.count + 1, now
end

function A.tunnelMuted(techId)
    local entry = refusals[techId]
    local since = entry and Shared.GetTime() - entry.at
    return entry ~= nil and entry.count >= kMuteAfter and since >= 0 and since <= kMuteFor
end

local lastNote = 0

local function GetIsSameRoom(commander, techId, position)

    local partner = GetPartner(commander:GetTeamNumber(), techId)
    if not partner then
        return false
    end

    local here = GetRoomName(position)
    local there = partner.GetLocationName and partner:GetLocationName() or GetRoomName(partner:GetOrigin())
    if there == "" then
        there = GetRoomName(partner:GetOrigin())
    end

    local apart = (partner:GetOrigin() - position):GetLength()
    local minApart = tonumber(kSiegeConfig.botAlienTunnelMinApart) or 40

    if apart < minApart then

        if kSiegeConfig.botAlienLog and Shared.GetTime() - lastNote > kNoteEvery then
            lastNote = Shared.GetTime()
            Shared.Message(string.format("[SiegeX bots] aliens: %s is not put down in %s: the entrance it would be paired with stands %.0f m away (in %s)",
                EnumToString(kTechId, techId), here ~= "" and here or "no room", apart, there ~= "" and there or "no room"))
        end
        return true

    end

    -- The way to the forward position is longer than minApart: a room of that name can be a whole side of the map
    -- (sg_cave: "Alien Side", from the hives to the front door, 65 m).
    if here ~= "" and here == there and not A.frontTunnel then

        if kSiegeConfig.botAlienLog and Shared.GetTime() - lastNote > kNoteEvery then
            lastNote = Shared.GetTime()
            Shared.Message(string.format("[SiegeX bots] aliens: %s is not put down in %s: the entrance it would be paired with stands in %s too",
                EnumToString(kTechId, techId), here, there))
        end
        return true

    end

    return AlreadyLinked(commander:GetTeamNumber(), here, there)

end

-- Asked for while the bot weighs what to do: the commander's own wish for a second end at home, for an entrance that stands
-- at home already. It was the first thing on his list, was turned down every four seconds all round (sg_sorrow_siege: 30
-- times), and kept him from the rest. The entrance waits for Front.lua and Flank.lua.
function A.tunnelPointless(commander, techId, position)

    if not position or not commander or not GetBuildIds()[techId] then return false end
    local partner = GetPartner(commander:GetTeamNumber(), techId)
    if not partner then return false end
    if GetIsSameRoom(commander, techId, position) then return true end
    if not A.IsHomeRoom then return false end
    local team = commander:GetTeamNumber()
    if not A.IsHomeRoom(team, position) or not A.IsHomeRoom(team, partner:GetOrigin()) then return false end
    -- Two hive rooms may be linked; a hive's room and the resource room may not.
    local hiveRooms = { }
    for _, hive in ipairs(GetEntitiesForTeam("Hive", team)) do
        if hive:GetIsAlive() then hiveRooms[GetRoomName(hive:GetOrigin())] = true end
    end
    return not (hiveRooms[GetRoomName(position)] and hiveRooms[GetRoomName(partner:GetOrigin())])

end

local stockExecute = AlienCommanderBrain.ExecuteTechId

function AlienCommanderBrain:ExecuteTechId(commander, techId, position, hostEntity, targetId, trace)
    if not A.active(commander) then
        return stockExecute(self, commander, techId, position, hostEntity, targetId, trace)
    end

    if position and commander and commander.isa and commander:isa("AlienCommander") and GetBuildIds()[techId] then

        local ok, same = pcall(GetIsSameRoom, commander, techId, position)
        if ok and same then
            Refused(techId)
            return false
        end

    end

    return stockExecute(self, commander, techId, position, hostEntity, targetId, trace)

end
