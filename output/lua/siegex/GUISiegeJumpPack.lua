-- siegex for build 347: the screen of a marine who carries the Jump Pack (JumpPack.lua):
-- its energy in the jetpack's fuel gauge (same picture and place as GUIJetpackFuel), the bar
-- orange; while the pack is exhausted (emptied, recharging to full) the bar is a dim orange. And
-- how to use it, in blue, for his first few jumps.

class 'GUISiegeJumpPack' (GUIScript)

local kTexture = "ui/marine_jetpackfuel.dds"
local kBgCoords = { 0, 0, 32, 144 }
local kBarCoords = { 39, 10, 39 + 18, 10 + 123 }

local kColor = Color(1, 0.55, 0.1, 0.85)            -- ready
local kExhaustedColor = Color(0.55, 0.32, 0.12, 0.7) -- emptied, recharging to full
local kHintColor = Color(0.35, 0.7, 1, 1)

-- The key bound to an action, as the player has it.
local function Key(action, default)
    local value = BindingsUI_GetInputValue and BindingsUI_GetInputValue(action)
    if type(value) == "string" and value ~= "" and value ~= "None" then
        -- "LeftControl" reads as "Control" (and so Shift and Alt)
        return (value:gsub("^Left(%u)", "%1"):gsub("^Right(%u)", "%1"))
    end
    return default
end

function GUISiegeJumpPack:Initialize()

    -- The fuel gauge (as GUIJetpackFuel.lua: bottom left, beside the health bars).
    self.barWidth = GUIScale(20)
    self.barHeight = GUIScale(123)

    local bgWidth, bgHeight = GUIScale(32), GUIScale(144)
    local xOffset = GUIScale(30) * ((GetAdvancedOption and GetAdvancedOption("hudbars_m") == 2) and 2.5 or 1)

    local background = GUIManager:CreateGraphicItem()
    background:SetSize(Vector(bgWidth, bgHeight, 0))
    background:SetPosition(Vector(bgWidth / 2 + xOffset, -bgHeight / 2 + GUIScale(-240), 0))
    background:SetAnchor(GUIItem.Left, GUIItem.Bottom)
    background:SetLayer(kGUILayerPlayerHUD)
    background:SetTexture(kTexture)
    background:SetTexturePixelCoordinates(GUIUnpackCoords(kBgCoords))
    background:SetIsVisible(false)

    local bar = GUIManager:CreateGraphicItem()
    bar:SetAnchor(GUIItem.Middle, GUIItem.Bottom)
    bar:SetPosition(Vector(-self.barWidth / 2, -GUIScale(10), 0))
    bar:SetTexture(kTexture)
    bar:SetTexturePixelCoordinates(GUIUnpackCoords(kBarCoords))
    bar:SetColor(kColor)
    background:AddChild(bar)

    self.background = background
    self.bar = bar

    -- How to long jump, in blue, for his first few jumps with a new pack.
    local hint = GUIManager:CreateTextItem()
    hint:SetFontName(Fonts.kAgencyFB_Small)
    hint:SetScale(GetScaledVector())
    GUIMakeFontScale(hint)
    hint:SetAnchor(GUIItem.Middle, GUIItem.Center)
    hint:SetTextAlignmentX(GUIItem.Align_Center)
    hint:SetTextAlignmentY(GUIItem.Align_Center)
    hint:SetPosition(Vector(0, GUIScale(178), 0))
    hint:SetColor(kHintColor)
    hint:SetLayer(kGUILayerPlayerHUDForeground1)
    hint:SetIsVisible(false)

    self.hint = hint

end

function GUISiegeJumpPack:Uninitialize()

    if self.bar then
        GUI.DestroyItem(self.bar)
        self.bar = nil
    end

    if self.background then
        GUI.DestroyItem(self.background)
        self.background = nil
    end

    if self.hint then
        GUI.DestroyItem(self.hint)
        self.hint = nil
    end

end

function GUISiegeJumpPack:Update(deltaTime)

    local state = SiegeJumpPack
    local show = state ~= nil and state.has == true

    if self.background then

        self.background:SetIsVisible(show)

        if show then
            local energy = math.max(0, math.min(1, state.energy or 0))
            self.bar:SetSize(Vector(self.barWidth, -self.barHeight * energy, 0))
            self.bar:SetColor(state.exhausted and kExhaustedColor or kColor)
        end

    end

    if self.hint then
        local showHint = show and (state.hintLeft or 0) > 0
        self.hint:SetIsVisible(showHint)
        if showHint then
            self.hint:SetText(string.format("Press Duck (%s) and Jump to Long Jump", Key("Crouch", "Control")))
        end
    end

end

function GUISiegeJumpPack:OnResolutionChanged(oldX, oldY, newX, newY)
    self:Uninitialize()
    self:Initialize()
end
