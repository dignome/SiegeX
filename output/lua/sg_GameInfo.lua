-- Derived from ns2siege+ Custom Game Mode, ZycaR (c) 2016. MIT License,
-- Copyright (c) 2012 LoDC. The full notice and all credits are in CREDITS.txt.
--
-- siegex for build 347: door times on the game info entity, so the server and every client
-- read the same clock.

Script.Load("lua/sg_Config.lua")

-- Added to the stock network fields; the stock ones are kept.
local networkVarsExt =
{
    FrontDoorTime = "time",
    SiegeDoorTime = "time",
    SuddenDeathTime = "time",
    SiegeDoor2Time = "time",        -- 0: the map has no second siege doors
    ArcRangeOutside = "float (0 to 30 by 0.1)",     -- siegex/ArcRange.lua. 0: the full range
    ArcRangeInside = "float (0 to 30 by 0.1)",      -- the same, in the siege rooms
    ArcRangeRooms = "string (256)",                 -- single rooms with a range of their own, "13 Marine Hall" in each line
    ShieldRange = "float (0 to 40 by 0.1)",         -- siegex/defenses/ShieldGenerator.lua. 0: not told yet
    JumpPackSpeed = "float (0 to 30 by 0.1)",       -- siegex/JumpPack.lua. 0: not told yet
    JumpPackLift = "float (0 to 20 by 0.1)",
    JumpPackCount = "integer (0 to 15)",
    JumpPackRecharge = "float (0 to 60 by 0.1)",
    NinjaDuration = "float (0 to 120 by 0.1)",      -- siegex/Cloak.lua, for the bars on the device. 0: not told yet
    NinjaRecharge = "float (0 to 300 by 0.1)",
    SiegeRooms = "string (256)"                    -- siegex/SiegeRooms.lua. The map's own list of siege rooms
}

if Server then

    -- Copies the door times from the gamerules. Called when a round starts and after the map loads.
    function GameInfo:SetSiegeTimesFromGamerules()

        local rules = GetGamerules and GetGamerules()
        if rules and rules.GetSiegeDoorTimes then
            self.FrontDoorTime, self.SiegeDoorTime, self.SuddenDeathTime = rules:GetSiegeDoorTimes()
            self.SiegeDoor2Time = rules.GetSecondSiegeDoorTime and rules:GetSecondSiegeDoorTime() or 0
        end

    end

    local stockSetStartTime = GameInfo.SetStartTime
    function GameInfo:SetStartTime(startTime)
        stockSetStartTime(self, startTime)
        self:SetSiegeTimesFromGamerules()
    end

end

-- When the running round started. The server asks the gamerules, whose start time is a plain
-- number; the networked copy on this entity cannot hold a negative time, and a tool that moves
-- the round clock forward (jumpto) can put the start before the server's own start. Clients go
-- through GetStartTime, which such a tool replaces to hand out the real value.
local function GetRoundStartTime(self)

    if Server then
        local rules = GetGamerules and GetGamerules()
        if rules and rules.GetGameStartTime then
            return rules:GetGameStartTime()
        end
    end

    return self:GetStartTime()

end

-- Seconds left until the front doors open, until the siege doors open and until sudden death,
-- then the length of the running round (0 before it starts, when the full times are returned).
function GameInfo:GetSiegeTimes()

    local gameLength = 0
    if self:GetGameStarted() then
        gameLength = math.max(0, Shared.GetTime() - GetRoundStartTime(self))
    end

    local front = self.FrontDoorTime or 0
    local siege = self.SiegeDoorTime or 0
    local suddenDeath = self.SuddenDeathTime or 0

    return Clamp(front - gameLength, 0, front),
           Clamp(siege - gameLength, 0, siege),
           Clamp(suddenDeath - gameLength, 0, suddenDeath),
           gameLength

end

-- Seconds left until the second siege doors open (0 once they have), or nil on a map without them.
function GameInfo:GetSecondSiegeDoorLeft()

    local second = self.SiegeDoor2Time or 0
    if second <= 0 then
        return nil
    end

    local gameLength = 0
    if self:GetGameStarted() then
        gameLength = math.max(0, Shared.GetTime() - GetRoundStartTime(self))
    end

    return Clamp(second - gameLength, 0, second)

end

Shared.LinkClassToMap("GameInfo", GameInfo.kMapName, networkVarsExt)
