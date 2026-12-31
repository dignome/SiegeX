-- Bot commander requests. Number keys or weapon bindings select a building.
Script.Load("lua/GUIScript.lua")

class 'GUISiegeXStructureRequest' (GUIScript)

local kOpenTime = 8
local kMaxOptions = 4

local kNumberKeys = { InputKey.Num1, InputKey.Num2, InputKey.Num3, InputKey.Num4 }

function GUISiegeXStructureRequest:Initialize()

    local scale = Client.GetScreenHeight() / 1080

    self.scale = scale
    self.lineHeight = 30 * scale

    self.background = GUIManager:CreateGraphicItem()
    self.background:SetAnchor(GUIItem.Left, GUIItem.Center)
    self.background:SetColor(Color(0.03, 0.07, 0.11, 0.8))
    self.background:SetLayer(kGUILayerCommanderHUD + 1)
    self.background:SetIsVisible(false)

    self.lines = { }

    for index = 0, kMaxOptions + 1 do       -- the title, the choices, how to close it

        local line = GUIManager:CreateTextItem()
        line:SetFontName(Fonts.kAgencyFB_Small)
        line:SetScale(Vector(scale, scale, 0))
        line:SetAnchor(GUIItem.Left, GUIItem.Top)
        line:SetPosition(Vector(14 * scale, 8 * scale + self.lineHeight * index, 0))
        line:SetColor((index == 0 or index > kMaxOptions) and Color(0.45, 0.8, 1, 1) or Color(1, 1, 1, 1))

        self.background:AddChild(line)
        self.lines[index] = line

    end

    self.lines[kMaxOptions + 1]:SetText("Esc   Close")

    self.closeAt = 0
    self.optionCount = 0
    self.updateInterval = 0.1

end

function GUISiegeXStructureRequest:Uninitialize()

    if self.background then
        GUI.DestroyItem(self.background)
        self.background = nil
    end

end

function GUISiegeXStructureRequest:Open(title, options, onChoose)

    if not self.background then
        return
    end

    self.optionCount = math.min(#options, kMaxOptions)
    self.onChoose = onChoose

    self.lines[0]:SetText(title)

    local longest = string.len(title)

    for index = 1, kMaxOptions do

        local line = self.lines[index]

        if index <= self.optionCount then
            local text = string.format("%d)  %s", index, options[index])
            longest = math.max(longest, string.len(text))
            line:SetText(text)
            line:SetIsVisible(true)
        else
            line:SetIsVisible(false)
        end

    end

    -- Right under the last choice.
    local scale = self.scale
    self.lines[kMaxOptions + 1]:SetPosition(Vector(14 * scale, 8 * scale + self.lineHeight * (self.optionCount + 1), 0))
    local width = math.max(300, 40 + longest * 11) * scale
    local height = self.lineHeight * (self.optionCount + 2) + 16 * scale

    self.background:SetSize(Vector(width, height, 0))
    self.background:SetPosition(Vector(40 * scale, -height / 2, 0))
    self.background:SetIsVisible(true)

    self.closeAt = Shared.GetTime() + kOpenTime

end

function GUISiegeXStructureRequest:Close()

    self.closeAt = 0
    self.onChoose = nil

    if self.background then
        self.background:SetIsVisible(false)
    end

end

function GUISiegeXStructureRequest:GetIsOpen()
    return self.closeAt > 0
end

function GUISiegeXStructureRequest:Update(deltaTime)

    if not self:GetIsOpen() then
        return
    end

    local player = Client.GetLocalPlayer()

    if Shared.GetTime() >= self.closeAt or not player or player:GetTeamNumber() ~= kTeam1Index
        or player:isa("Commander")
        or not player:GetIsAlive() then
        self:Close()
    end

end

function GUISiegeXStructureRequest:SendKeyEvent(key, down)

    if not self:GetIsOpen() or (ChatUI_EnteringChatMessage and ChatUI_EnteringChatMessage())
        or (MainMenu_GetIsOpened and MainMenu_GetIsOpened()) then
        return false
    end

    if key == InputKey.Escape then
        if down then
            self:Close()
        end
        return true
    end

    for index = 1, self.optionCount do

        if key == kNumberKeys[index] or GetIsBinding(key, "Weapon" .. index) then

            if down then
                local onChoose = self.onChoose
                self:Close()
                if onChoose then
                    onChoose(index)
                end
            end
            return true

        end

    end

    return false

end
