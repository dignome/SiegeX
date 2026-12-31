Script.Load("lua/siegex/Lifetime.lua")
local life=SiegeXLifetime
-- Derived from ns2siege+ Custom Game Mode, ZycaR (c) 2016. MIT License,
-- Copyright (c) 2012 LoDC. The full notice and all credits are in CREDITS.txt.
--
Script.Load("lua/sg_Config.lua")

-- Sounds for the three steps. With the mod's sound bank installed, each client plays the
-- announcer line itself when the message arrives (sg_NetworkMessages.lua), so the server plays
-- nothing. Without the bank, the server plays a stock sound.
local function GetDoorSound(stockSound)

    if GetFileExists and GetFileExists("sound/sgx_doors.fev") then
        return nil
    end

    return PrecacheAsset(stockSound)

end

NS2Gamerules.kFrontDoorSound = GetDoorSound("sound/NS2.fev/round_start")
NS2Gamerules.kSiegeDoorSound = GetDoorSound("sound/NS2.fev/marine/power_node/backup")
NS2Gamerules.kSuddenDeathSound = GetDoorSound("sound/NS2.fev/marine/power_node/destroyed_powerdown")

local function ToTime(value, default)
    value = tonumber(value)
    if value == nil or value < 0 then
        return default
    end
    return value
end

-- The three door times as numbers; missing ones are filled in from the config and stored, so
-- map code that reads rules.FrontDoorTime and so on always finds a number.
function NS2Gamerules:GetSiegeDoorTimes()

    self.FrontDoorTime = ToTime(self.FrontDoorTime, kSiegeConfig.defaultFrontDoorTime)
    self.SiegeDoorTime = ToTime(self.SiegeDoorTime, kSiegeConfig.defaultSiegeDoorTime)

    self.SuddenDeathTime = ToTime(self.SuddenDeathTime, kSiegeConfig.defaultSuddenDeathTime)
    return self.FrontDoorTime, self.SiegeDoorTime, self.SuddenDeathTime

end

local function GetRoundLength(self)
    return Shared.GetTime() - self:GetGameStartTime()
end

function NS2Gamerules:GetFrontDoorsOpen()
    local front = self:GetSiegeDoorTimes()
    return self:GetGameStarted() and GetRoundLength(self) >= front
end

function NS2Gamerules:GetSiegeDoorsOpen()
    local _, siege = self:GetSiegeDoorTimes()
    return self:GetGameStarted() and GetRoundLength(self) >= siege
end

-- When the second siege doors open (seconds of round time), or nil on a map without that step.
-- Never before the siege doors. It may well lie after sudden death.
function NS2Gamerules:GetSecondSiegeDoorTime()

    local time = tonumber(self.SiegeDoor2Time)
    if not time or time <= 0 then
        return nil
    end

    local _, siege = self:GetSiegeDoorTimes()
    return math.max(time, siege or 0)

end

function NS2Gamerules:GetSecondSiegeDoorsOpen()
    local time = self:GetSecondSiegeDoorTime()
    return time ~= nil and self:GetGameStarted() and GetRoundLength(self) >= time
end

function NS2Gamerules:GetSuddenDeathActivated()
    local _, _, suddenDeath = self:GetSiegeDoorTimes()
    return self:GetGameStarted() and GetRoundLength(self) >= suddenDeath
end

if Server then

    local function PlayForPlayingTeams(sound)

        if not sound or not StartSoundEffectForPlayer then
            return
        end

        for _, player in ientitylist(Shared.GetEntitiesWithClassname("Player")) do
            if player:GetIsOnPlayingTeam() then
                StartSoundEffectForPlayer(sound, player)
            end
        end

    end

    local function TellTeams(self, messageType)

        if messageType and SendSiegeMessage then
            SendSiegeMessage(self.team1, messageType)
            SendSiegeMessage(self.team2, messageType)
        end

    end

    -- Each door by itself: this is done once a round, and one that fails must not keep the others shut.
    -- One that failed is tried again once a second, and put in its open place after ten tries.
    local kDoorTries = 10
    local stuckDoors = { }
    local function openDoors(doorType)
        for _, door in ientitylist(Shared.GetEntitiesWithClassname("FuncDoor")) do
            local ok = life.try("open a door", function() door:BeginOpenDoor(doorType) end)
            -- An error after it has set off does not hold it up.
            if not ok and door.type == doorType and not door.isMoving and not door.isOpened then
                stuckDoors[#stuckDoors + 1] = { id = door:GetId(), entity = door, type = doorType, tries = 0, at = Shared.GetTime() + 1 }
            end
        end
    end

    local function retryDoors(now)
        for index = #stuckDoors, 1, -1 do
            local entry = stuckDoors[index]
            local door = life.live(entry)
            if not door or door.isMoving or door.isOpened then
                table.remove(stuckDoors, index)
            elseif now >= entry.at then
                entry.tries, entry.at = entry.tries + 1, now + 1
                local where = ToString(door:GetOrigin())
                pcall(door.BeginOpenDoor, door, entry.type)
                if door.isMoving or door.isOpened then
                    table.remove(stuckDoors, index)
                    Shared.Message(string.format("[siegex] The door at %s opens after all (try %d)", where, entry.tries))
                elseif entry.tries >= kDoorTries then
                    table.remove(stuckDoors, index)
                    if life.try("force a door", door.SetIsOpened, door, true) then
                        Shared.Message(string.format("[siegex] The door at %s did not open in %d tries and was put in its open place", where, kDoorTries))
                    end
                    -- What the map has waiting for this door.
                    if door.emitMessage and door.emitMessage ~= "" then
                        pcall(function() door:SetSignalRange(1000) door:EmitSignal(0, door.emitMessage) end)
                    end
                end
            end
        end
    end

    -- Opens every door of the given type, tells both teams and plays the sound.
    function NS2Gamerules:OpenFuncDoors(doorType, soundEffectType)

        -- Tech that was held back until the doors opened becomes available again.
        for _, team in ipairs({ self.team1, self.team2 }) do
            life.try("tech after the doors", function() team:GetTechTree():SetTechChanged() end)
        end
        life.try("door message", TellTeams, self, kDoorTypeToSiegeMessage and kDoorTypeToSiegeMessage[doorType])

        openDoors(doorType)

        PlayForPlayingTeams(soundEffectType)

    end

    function NS2Gamerules:ActivateSuddenDeath()

        openDoors(kSuddenDeathDoorType)
        TellTeams(self, kSiegeMessageTypes and kSiegeMessageTypes.SuddenDeathActivated)
        PlayForPlayingTeams(NS2Gamerules.kSuddenDeathSound)

    end


    -- An optional map signal advances the schedule. The emitter owns any delay.
    Script.Load("lua/Mixins/SignalListenerMixin.lua")
    local function openSiege(self)
        if not self:GetGameStarted() or self.siegeDoors then return end
        local _,siege,sudden=self:GetSiegeDoorTimes()
        local now=math.max(0,GetRoundLength(self))
        if now>=siege then return end
        self.sxBeforeSignal=self.sxBeforeSignal or {
            SiegeDoorTime=siege, SiegeDoor2Time=self.SiegeDoor2Time, SuddenDeathTime=sudden
        }
        local shift=siege-now
        self.SiegeDoorTime=now
        if (self.SiegeDoor2Time or 0)>0 then
            self.SiegeDoor2Time=math.max(now,self.SiegeDoor2Time-shift)
        end
        self.SuddenDeathTime=math.max(now,sudden-shift)
        local info=GetGameInfoEntity()
        if info and info.SetSiegeTimesFromGamerules then info:SetSiegeTimesFromGamerules() end
    end

    Script.Load("lua/siegex/ServerTimes.lua")
    Script.Load("lua/siegex/StartingResources.lua")
    Script.Load("lua/siegex/TeamSupply.lua")
    -- Establish missing map fields before TEH adjusts times in OnInitialized.
    local initialize = NS2Gamerules.OnInitialized
    function NS2Gamerules:OnInitialized(...)
        self:GetSiegeDoorTimes()
        local originalFront = self.FrontDoorTime
        if initialize then initialize(self, ...) end
        -- SiegeX's own sudden death time for this map. TEH has moved the map's times by now.
        local sudden = tonumber(kSiegeConfig.mapSuddenDeathTime and kSiegeConfig.mapSuddenDeathTime[Shared.GetMapName()])
        if sudden and sudden > 0 then
            Shared.Message(string.format("[siegex] Sudden death %.0f seconds on this map, set by SiegeX (the map: %.0f)", sudden, self.SuddenDeathTime))
            self.SuddenDeathTime = sudden
        end
        -- How far entities are sent to players: SiegeX.json for this map, for all maps, then the map's own. Without any
        -- the game's 40 m stays. The gamerules load before the other map entities, and each entity takes the distance
        -- when it is made, so this is only set here and not again before a round. Always 40 to 100 m.
        local ordered = (kSiegeConfig.relevancyMaps or {})[Shared.GetMapName()] or kSiegeConfig.relevancyDistance
        local relevancy = tonumber(ordered or self.RelevancyDistance)
        if relevancy and relevancy > 0 then
            local wanted = relevancy
            relevancy = math.max(40, math.min(100, relevancy))
            kMaxRelevancyDistance = relevancy
            Shared.Message(string.format("[siegex] Relevancy distance %.0f m, set by %s%s", relevancy, ordered and "SiegeX.json" or "the map",
                wanted ~= relevancy and string.format(" (it asks for %.0f, 40 to 100 are allowed)", wanted) or ""))
        end
        if SiegeXStartingResources then life.try("starting resources", SiegeXStartingResources.apply, self) end
        if SiegeXTeamSupply then life.try("team supply", SiegeXTeamSupply.apply) end
        if self.earlySiegeMessage and self.earlySiegeMessage~="" then
            InitMixin(self,SignalListenerMixin)
            self:SetListenChannel(math.max(0,self.earlySiegeChannel or 0))
            self:RegisterSignalListener(openSiege,self.earlySiegeMessage)
        end
        local shift = originalFront - self.FrontDoorTime
        local second = tonumber(self.SiegeDoor2Time)
        if second and second > 0 and shift > 0 then
            self.SiegeDoor2Time = math.max(self.SiegeDoorTime, second - shift)
        end
        -- Last word: the server operator's SiegeX.json.
        if SiegeXApplyServerTimes then SiegeXApplyServerTimes(self) end
    end

    local function sync(self)
        local info = GetGameInfoEntity()
        if info and info.SetSiegeTimesFromGamerules then info:SetSiegeTimesFromGamerules() end
    end

    local loaded = NS2Gamerules.OnMapPostLoad
    function NS2Gamerules:OnMapPostLoad(...)
        loaded(self, ...)
        local front, siege, sudden = self:GetSiegeDoorTimes()
        sync(self)
        -- Reading the level takes some milliseconds: now, not when the first round starts.
        if SiegeXPractice and SiegeXPractice.scan and self.preCombat ~= false and kSiegeConfig.preCombatEnabled ~= false then
            life.try("arena space", SiegeXPractice.scan)
        end
        Shared.Message(string.format("[siegex] Front %.1f, siege %.1f, sudden death %.1f seconds", front, siege, sudden))
    end

    local warnings = {60, 30, 10}
    local function warn(self, left, message)
        if left <= 0 or left > 60 then return end
        for i, seconds in ipairs(warnings) do
            if left <= seconds and left > seconds - 2 then
                local key = message * 10 + i
                if not self.siegeWarned[key] then
                    self.siegeWarned[key] = true
                    SendSiegeMessage(self.team1, message, seconds)
                    SendSiegeMessage(self.team2, message, seconds)
                end
                return
            end
        end
    end

    local function step(self, now, deadline, flag, kind, message, sound)
        if not deadline or self[flag] then return end
        if now < deadline then
            warn(self, deadline - now, message)
            return
        end
        self[flag] = true
        if kind == kSuddenDeathDoorType then
            self:ActivateSuddenDeath()
        else
            self:OpenFuncDoors(kind, sound)
        end
        Shared.Message(string.format("[siegex] %s at %.1f seconds", flag, now))
    end

    Script.Load("lua/siegex/defenses/Start.lua")
    local update = NS2Gamerules.OnUpdate
    function NS2Gamerules:OnUpdate(dt)
        update(self, dt)
        if not self.sxServerSpots then
            self.sxServerSpots = true
            if SiegeXServerConfig then life.try("server positions", SiegeXServerConfig.mapReady) end
        end
        if SiegeXPractice and not self.sxPracticeFailed then
            if not life.try("practice update",SiegeXPractice.tick,self) then
                self.sxPracticeFailed=true
                life.try("close failed practice",SiegeXPractice.reset)
            end
        end
        if not self:GetGameStarted() then return end
        if not self.sxDefenseDone then
            local ok, err = pcall(SiegeXStartDefenses, self)
            if not ok then
                self.sxDefenseDone = true
                Shared.Message("[SiegeX] Starting defenses failed: " .. tostring(err))
            end
        end
        local now = GetRoundLength(self)
        local front, siege, sudden = self:GetSiegeDoorTimes()
        local second = self:GetSecondSiegeDoorTime()
        if self.sxFront ~= front or self.sxSiege ~= siege or self.sxSudden ~= sudden or self.sxSecond ~= second then
            self.sxFront, self.sxSiege, self.sxSudden, self.sxSecond = front, siege, sudden, second
            sync(self)
        end
        self.siegeWarned = self.siegeWarned or {}
        local msg = kSiegeMessageTypes
        step(self, now, front, "frontDoors", kFrontDoorType, msg.FrontDoorSoon, self.kFrontDoorSound)
        step(self, now, siege, "siegeDoors", kSiegeDoorType, msg.SiegeDoorSoon, self.kSiegeDoorSound)
        step(self, now, second, "secondSiegeDoors", kSecondSiegeDoorType, msg.SecondSiegeDoorSoon, self.kSiegeDoorSound)
        step(self, now, sudden, "suddenDeath", kSuddenDeathDoorType, msg.SuddenDeathSoon)
        if #stuckDoors > 0 then life.try("open a door again", retryDoors, Shared.GetTime()) end
    end

    local reset = NS2Gamerules.ResetGame
    function NS2Gamerules:ResetGame(...)
        if SiegeXPractice then life.try("practice reset",SiegeXPractice.reset) end
        self.sxPracticeFailed=nil
        if self.sxBeforeSignal then
            for key, time in pairs(self.sxBeforeSignal) do self[key] = time end
            self.sxBeforeSignal = nil
        end
        if self.sxTestTimes then
            for key, time in pairs(self.sxTestTimes) do self[key] = time end
            self.sxTestTimes = nil
        end
        life.round = (life.round or 0) + 1
        stuckDoors = { }
        if SiegeXServerConfig then life.try("server settings", SiegeXServerConfig.nextRound, self) end
        if SiegeXStartingResources then life.try("starting resources", SiegeXStartingResources.apply, self) end
        if SiegeXTeamSupply then life.try("team supply", SiegeXTeamSupply.apply) end
        reset(self, ...)
        self.sxDefenseDone, self.sxDefenseStart = nil, nil
        self.frontDoors, self.siegeDoors = false, false
        self.secondSiegeDoors, self.suddenDeath = false, false
        self.siegeWarned, self.sxFront = {}, nil
        sync(self)
    end

    local function test(command, field)
        Event.Hook("Console_" .. command, function()
            if not (Shared.GetCheatsEnabled() or Shared.GetDevMode()) then return end
            local rules = GetGamerules()
            if not rules or not rules:GetGameStarted() then return end
            rules.sxTestTimes = rules.sxTestTimes or {}
            rules.sxTestTimes[field] = rules.sxTestTimes[field] or rules[field] or 0
            rules[field] = math.min(rules[field] or 0, math.max(0, GetRoundLength(rules)))
            sync(rules)
        end)
    end
    test("frontdoor", "FrontDoorTime")
    test("siegedoor", "SiegeDoorTime")
    test("siegedoor2", "SiegeDoor2Time")
    test("suddendeath", "SuddenDeathTime")
end
