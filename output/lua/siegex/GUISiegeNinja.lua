-- SiegeX: the line on the screen of a marine who carries the Ninja Cloak
-- (Cloak.lua): how long the cloak lasts, how long it recharges, or how to switch it on.

class 'GUISiegeNinja' (GUIScript)

local kColor = Color(0.55, 0.7, 1, 1)
local kWaitColor = Color(0.55, 0.55, 0.6, 1)

function GUISiegeNinja:Initialize()

    local line = GUIManager:CreateTextItem()
    line:SetFontName(Fonts.kAgencyFB_Small)
    line:SetScale(GetScaledVector())
    GUIMakeFontScale(line)
    line:SetAnchor(GUIItem.Middle, GUIItem.Center)
    line:SetTextAlignmentX(GUIItem.Align_Center)
    line:SetTextAlignmentY(GUIItem.Align_Center)
    line:SetPosition(Vector(0, GUIScale(120), 0))
    line:SetColor(kColor)
    line:SetLayer(kGUILayerPlayerHUDForeground1)
    line:SetIsVisible(false)

    self.line = line

end

function GUISiegeNinja:Uninitialize()

    if self.line then
        GUI.DestroyItem(self.line)
        self.line = nil
    end

end

function GUISiegeNinja:Update(deltaTime)

    local state = SiegeNinja
    local text, color

    if state and state.has then

        if (state.left or 0) > 0 then
            text = string.format("CLOAKED  %d", math.ceil(state.left))
            color = kColor
        elseif (state.wait or 0) > 0 then
            text = string.format("Cloak recharging  %d", math.ceil(state.wait))
            color = kWaitColor
        elseif state.inHand then
            text = "Cloak ready: attack to switch it on"
            color = kColor
        else
            text = "Cloak ready (slot 4)"
            color = kWaitColor
        end

    end

    if self.line then
        self.line:SetIsVisible(text ~= nil)
        if text then
            self.line:SetText(text)
            self.line:SetColor(color)
        end
    end

end
