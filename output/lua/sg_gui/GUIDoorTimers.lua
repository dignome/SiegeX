-- Derived from ns2siege+ Custom Game Mode, ZycaR (c) 2016. MIT License,
-- Copyright (c) 2012 LoDC. The full notice and all credits are in CREDITS.txt.
--
-- siegex for build 347: the timer bar at the top centre of the screen.
--
-- One countdown, to whatever happens next in the round: the front doors opening, then the siege
-- doors opening, then sudden death. After sudden death has started it says so, flashing red.
-- The times come from GameInfo:GetSiegeTimes, the same clock the server runs the doors by.

class 'GUIDoorTimers' (GUIScript)

-- Design size of the bar (scaled with the screen). Map mods place their own clocks beside it.
GUIDoorTimers.kBackgroundScale = Vector(460, 26, 0)
GUIDoorTimers.kTopOffset = 3
-- Spectators have the stock score bar at the top; the timers go below it.
GUIDoorTimers.kSpectatorTopOffset = 110

GUIDoorTimers.kDoorTimersFontName = Fonts.kArial_17

local kTextColor = Color(1, 1, 1, 1)
local kAlarmColor = Color(1, 0, 0, 1)
local kSoonColor = Color(1, 0.85, 0.2, 1)

-- What the bar says before each step, in the order GetSiegeTimes returns their times.
GUIDoorTimers.kSteps =
{
    { text = "Front doors open in %s", soonColor = kSoonColor },
    { text = "Siege doors open in %s", soonColor = kSoonColor },
    { text = "Sudden death in %s", soonColor = kAlarmColor },
    -- Only on a map with second siege doors (GameInfo:GetSecondSiegeDoorLeft).
    { text = "Second siege door opens in %s", soonColor = kSoonColor }
}
-- When the second siege door is still to come after sudden death has started, the bar keeps the
-- sudden death line and a second bar counts down to the door. For somebody in a team the game's own top bar (team
-- resources, supply and so on) lies under the first bar, so the second goes below that. The game does not scale its
-- bar: at every resolution it ends 66 pixels from the top.
GUIDoorTimers.kSecondBarGap = 2
GUIDoorTimers.kGameTopBarBottom = 70
GUIDoorTimers.kSuddenDeathText = "SUDDEN DEATH - no repairs, no new CC or Hive"
-- The countdown pulses in the step's colour for this many seconds before it happens.
GUIDoorTimers.kSoonSeconds = 10

-- Counts down like a clock on the wall: 0:01 for the whole last second.
local function FormatTimer(time)

    local whole = math.max(0, math.ceil(time))
    return string.format("%d:%02d", math.floor(whole / 60), whole % 60)

end

-- The step that happens next and the seconds left until it, or nil when every step is past.
function GUIDoorTimers.GetNextStep(info)

    local front, siege, suddenDeath = info:GetSiegeTimes()
    local times = { front, siege, suddenDeath }
    times[4] = info.GetSecondSiegeDoorLeft and info:GetSecondSiegeDoorLeft() or nil

    -- Sudden death is on (all three stock steps past): nothing counts down in the main bar.
    if not (front > 0 or siege > 0 or suddenDeath > 0) then
        return nil, nil, times[4]
    end

    local nextIndex, nextLeft

    for index = 1, #GUIDoorTimers.kSteps do
        local left = times[index]
        if type(left) == "number" and left > 0 and (not nextLeft or left < nextLeft) then
            nextIndex, nextLeft = index, left
        end
    end

    return nextIndex, nextLeft

end

local function GetTopOffset()

    local player = Client.GetLocalPlayer()
    if player and player.GetTeamNumber and player:GetTeamNumber() == kSpectatorIndex then
        return GUIDoorTimers.kSpectatorTopOffset
    end

    return GUIDoorTimers.kTopOffset

end

-- Where the second bar starts, in pixels from the top of the screen.
function GUIDoorTimers.GetSecondBarY(topOffset)

    local y = GUIScale(topOffset) + GUIScale(GUIDoorTimers.kBackgroundScale).y + GUIScale(GUIDoorTimers.kSecondBarGap)
    if topOffset ~= GUIDoorTimers.kTopOffset then
        return y        -- a spectator: both bars are below the score already
    end

    y = math.max(y, GUIDoorTimers.kGameTopBarBottom)

    -- A dead player who watches a team mate has that player's name and score there.
    local panel = rawget(_G, "GUIFirstPersonSpectate")
    if panel and panel.GetBottom and not Client.GetIsControllingPlayer() then
        y = math.max(y, panel.GetBottom() + GUIScale(GUIDoorTimers.kSecondBarGap))
    end

    return y

end

function GUIDoorTimers:OnResolutionChanged(oldX, oldY, newX, newY)
    self:Uninitialize()
    self:Initialize()
end

function GUIDoorTimers:Initialize()
    self.sxStep,self.sxSeconds,self.sxSecond=nil,nil,nil
    self.sxVisible,self.sxVisible2=nil,nil

    local size = GUIScale(GUIDoorTimers.kBackgroundScale)

    self.topOffset = GetTopOffset()

    self.background = GUIManager:CreateGraphicItem()
    self.background:SetSize(size)
    self.background:SetAnchor(GUIItem.Middle, GUIItem.Top)
    self.background:SetPosition(Vector(-size.x / 2, GUIScale(self.topOffset), 0))
    self.background:SetIsVisible(false)
    self.background:SetColor(Color(0, 0, 0, 0.5))
    self.background:SetLayer(kGUILayerLocationText)

    self.timers = GUIManager:CreateTextItem()
    self.timers:SetFontName(GUIDoorTimers.kDoorTimersFontName)
    self.timers:SetScale(GetScaledVector())
    GUIMakeFontScale(self.timers)
    self.timers:SetAnchor(GUIItem.Middle, GUIItem.Center)
    self.timers:SetTextAlignmentX(GUIItem.Align_Center)
    self.timers:SetTextAlignmentY(GUIItem.Align_Center)
    self.timers:SetColor(kTextColor)
    self.timers:SetText("")
    self.background:AddChild(self.timers)

    -- The second bar (see kSecondBarGap).
    self.background2 = GUIManager:CreateGraphicItem()
    self.background2:SetSize(size)
    self.background2:SetAnchor(GUIItem.Middle, GUIItem.Top)
    self.secondY = GUIDoorTimers.GetSecondBarY(self.topOffset)
    self.background2:SetPosition(Vector(-size.x / 2, self.secondY, 0))
    self.background2:SetIsVisible(false)
    self.background2:SetColor(Color(0, 0, 0, 0.5))
    self.background2:SetLayer(kGUILayerLocationText)

    self.timers2 = GUIManager:CreateTextItem()
    self.timers2:SetFontName(GUIDoorTimers.kDoorTimersFontName)
    self.timers2:SetScale(GetScaledVector())
    GUIMakeFontScale(self.timers2)
    self.timers2:SetAnchor(GUIItem.Middle, GUIItem.Center)
    self.timers2:SetTextAlignmentX(GUIItem.Align_Center)
    self.timers2:SetTextAlignmentY(GUIItem.Align_Center)
    self.timers2:SetColor(kTextColor)
    self.timers2:SetText("")
    self.background2:AddChild(self.timers2)

    self:Update(0)

end

function GUIDoorTimers:Uninitialize()

    if self.timers then
        GUI.DestroyItem(self.timers)
        self.timers = nil
    end

    if self.background then
        GUI.DestroyItem(self.background)
        self.background = nil
    end

    if self.timers2 then
        GUI.DestroyItem(self.timers2)
        self.timers2 = nil
    end

    if self.background2 then
        GUI.DestroyItem(self.background2)
        self.background2 = nil
    end

end

-- The bar decides for itself when it shows.
function GUIDoorTimers:SetIsVisible(visible)
end

function GUIDoorTimers:Update(deltaTime)

    if not self.background or not self.timers then
        return
    end

    local visible = false
    local visible2 = false
    local info = GetGameInfoEntity()

    if info and info.GetSiegeTimes and PlayerUI_GetHasGameStarted() and PlayerUI_GetGameLengthTime() > 0 then

        local text
        local color = kTextColor
        local stepIndex, left, secondLeft = GUIDoorTimers.GetNextStep(info)

        if stepIndex then

            local step = GUIDoorTimers.kSteps[stepIndex]
            local seconds=math.ceil(left)
            if stepIndex~=self.sxStep or seconds~=self.sxSeconds then
                self.sxStep,self.sxSeconds=stepIndex,seconds
                text=string.format(step.text,FormatTimer(left))
            end

            if left <= GUIDoorTimers.kSoonSeconds then
                color = LerpColor(kTextColor, step.soonColor, math.abs(math.sin(Shared.GetTime() * 4)))
            end

        else

            if self.sxStep~=0 then
                self.sxStep=0
                text=GUIDoorTimers.kSuddenDeathText
            end
            color = LerpColor(kTextColor, kAlarmColor, math.abs(math.sin(Shared.GetTime() * 3)))

            -- Sudden death stays in the bar; the second siege door counts down under it.
            if secondLeft and secondLeft > 0 and self.timers2 then

                local step = GUIDoorTimers.kSteps[4]
                local color2 = kTextColor
                if secondLeft <= GUIDoorTimers.kSoonSeconds then
                    color2 = LerpColor(kTextColor, step.soonColor, math.abs(math.sin(Shared.GetTime() * 4)))
                end

                if math.ceil(secondLeft)~=self.sxSecond then
                    self.sxSecond=math.ceil(secondLeft)
                    self.timers2:SetText(string.format(step.text,FormatTimer(secondLeft)))
                end
                self.timers2:SetColor(color2)
                visible2 = true

            end

        end

        if text then self.timers:SetText(text) end
        self.timers:SetColor(color)
        visible = true

        -- Joining or leaving the spectators moves the bar.
        local topOffset = GetTopOffset()
        if topOffset ~= self.topOffset then
            self.topOffset = topOffset
            local size = GUIScale(GUIDoorTimers.kBackgroundScale)
            self.background:SetPosition(Vector(-size.x / 2, GUIScale(topOffset), 0))
        end

        if visible2 then
            local y = GUIDoorTimers.GetSecondBarY(topOffset)
            if y ~= self.secondY then
                self.secondY = y
                self.background2:SetPosition(Vector(-GUIScale(GUIDoorTimers.kBackgroundScale).x / 2, y, 0))
            end
        end

    end

    if self.sxVisible~=visible then
        self.sxVisible=visible
        self.background:SetIsVisible(visible)
        self.timers:SetIsVisible(visible)
    end

    if self.background2 and self.timers2 and self.sxVisible2~=visible2 then
        self.sxVisible2=visible2
        self.background2:SetIsVisible(visible2)
        self.timers2:SetIsVisible(visible2)
    end

end
