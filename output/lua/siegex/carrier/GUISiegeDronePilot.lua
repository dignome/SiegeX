-- the words on the screen for flying a drone (Pilot.lua). Two lines in
-- the lower middle of the screen, a little above the welder's build menu line: by a Drone
-- Carrier "Press E to fly drone"; in the drone, what the keys do and how far out it is.

class 'GUISiegeDronePilot' (GUIScript)

local kLines = 2
local kColor = Color(0.6, 0.85, 1, 1)
local kArmedColor = Color(1, 0.45, 0.25, 1)

function GUISiegeDronePilot:Initialize()

    self.lines = { }

    for i = 1, kLines do

        local line = GUIManager:CreateTextItem()
        line:SetFontName(Fonts.kAgencyFB_Small)
        line:SetScale(GetScaledVector())
        GUIMakeFontScale(line)
        line:SetAnchor(GUIItem.Middle, GUIItem.Center)
        line:SetTextAlignmentX(GUIItem.Align_Center)
        line:SetTextAlignmentY(GUIItem.Align_Center)
        line:SetPosition(Vector(0, GUIScale(64 + (i - 1) * 28), 0))
        line:SetColor(kColor)
        line:SetLayer(kGUILayerPlayerHUDForeground1)
        line:SetIsVisible(false)

        self.lines[i] = line

    end

end

function GUISiegeDronePilot:Uninitialize()

    for _, line in ipairs(self.lines or { }) do
        GUI.DestroyItem(line)
    end
    self.lines = { }

end

-- The key the player has an action on, as the game names it.
local function GetKey(action, default)

    local key = BindingsUI_GetInputValue and BindingsUI_GetInputValue(action)
    if type(key) ~= "string" or key == "" or key == "None" then
        return default
    end
    return key

end

function GUISiegeDronePilot:Update(deltaTime)

    local state = SiegeDronePilot
    local player = Client.GetLocalPlayer()
    local texts, colors = { }, { }

    if state and player and player:isa("Marine") and player:GetIsAlive() then

        local use, reload = GetKey("Use", "E"), GetKey("Reload", "R")

        if state.flying then

            local range = tonumber(SiegeXCarrier.dronePilotRange) or 35

            if state.fusing then
                texts[1] = "DETONATING"
                colors[1] = kArmedColor
            elseif state.armed then
                texts[1] = string.format("DRONE ARMED  -  %s: detonate    %s: let go", use, reload)
                colors[1] = kArmedColor
            else
                texts[1] = string.format("DRONE  -  %s: arm    %s: let go", use, reload)
            end

            texts[2] = string.format("%d / %d m", math.floor((state.distance or 0) + 0.5), range)
            if (state.distance or 0) >= range - 3 then
                texts[2] = texts[2] .. "   signal limit"
                colors[2] = kArmedColor
            end

        elseif state.near then
            texts[1] = string.format("Press %s to fly drone", use)
        elseif state.noDrone then
            texts[1] = "Drone Carrier: no drone ready"
            colors[1] = Color(0.5, 0.5, 0.5, 1)
        end

    end

    for i, line in ipairs(self.lines) do

        local text = texts[i]
        line:SetIsVisible(text ~= nil)
        if text then
            line:SetText(text)
            line:SetColor(colors[i] or kColor)
        end

    end

end
