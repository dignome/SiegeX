-- The words on the screen for a Gorge's attack group (Group.lua). Two
-- lines in the lower middle of the screen: what the group key would do now, and while the Gorge
-- leads its group, what the keys do and how far out the group is.

class 'GUISiegeXGorgeGroup' (GUIScript)

local kLines = 3
local kNoteColor = Color(1, 1, 1, 1)
local kColor = Color(1, 0.75, 0.3, 1)
local kWarnColor = Color(1, 0.4, 0.25, 1)

function GUISiegeXGorgeGroup:Initialize()

    self.lines = { }

    -- While the Gorge leads: the health of each of its group, written over it, and of whatever
    -- the picture looks at, written under the middle of the screen.
    self.labels = { }

    for i = 1, 9 do

        local label = GUIManager:CreateTextItem()
        label:SetFontName(Fonts.kAgencyFB_Small)
        label:SetScale(GetScaledVector())
        GUIMakeFontScale(label)
        label:SetAnchor(GUIItem.Left, GUIItem.Top)
        label:SetTextAlignmentX(GUIItem.Align_Center)
        label:SetTextAlignmentY(GUIItem.Align_Center)
        label:SetLayer(kGUILayerPlayerHUDForeground1)
        label:SetIsVisible(false)

        self.labels[i] = label

    end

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

function GUISiegeXGorgeGroup:Uninitialize()

    for _, line in ipairs(self.lines or { }) do
        GUI.DestroyItem(line)
    end
    self.lines = { }

    for _, label in ipairs(self.labels or { }) do
        GUI.DestroyItem(label)
    end
    self.labels = { }

end

local function GetKey(action, default)

    local key = BindingsUI_GetInputValue and BindingsUI_GetInputValue(action)
    if type(key) ~= "string" or key == "" then
        return default
    end
    if key == "None" then
        return "(no key)"
    end
    return key

end

-- Green when whole, through yellow, to red when nearly dead.
local function HealthColor(fraction)

    if fraction >= 0.5 then
        return Color(1 - (fraction - 0.5) * 1.2, 0.95, 0.2, 1)
    end

    return Color(1, 0.25 + fraction * 1.4, 0.15, 1)

end

local function Named(entity)

    if entity:isa("Player") and entity.GetName then
        return entity:GetName()
    end

    return (GetDisplayName and GetDisplayName(entity)) or entity:GetClassName()

end

-- What is written for a living thing: its name and how whole it is (health and armor together);
-- for the Gorge's own side also the numbers.
local function HealthText(entity, friend)

    local fraction = entity.GetHealthScalar and entity:GetHealthScalar() or 1
    local text = string.format("%s  %d%%", Named(entity), math.max(1, math.ceil(fraction * 100)))

    if friend and entity.GetHealth and entity.GetArmor then
        text = text .. string.format("  (%d / %d)", math.ceil(entity:GetHealth()), math.ceil(entity:GetArmor()))
    end

    return text, fraction

end

function GUISiegeXGorgeGroup:UpdateLabels(state, player)

    local shown = { }

    if state and state.leading and player and state.cameraEye and state.cameraView then

        local eye, view = state.cameraEye, state.cameraView

        -- Over each of the group that is in front of the picture.
        for slot, id in ipairs(state.ids or { }) do

            local member = Shared.GetEntity(id)
            if slot <= 8 and member and HasMixin(member, "Live") and member:GetIsAlive() then

                local at = member:GetOrigin() + Vector(0, 2.0, 0)

                if (at - eye):DotProduct(view) > 0.5 then

                    local screen = Client.WorldToScreen(at)
                    local fraction = member:GetHealthScalar()
                    local label = self.labels[slot]

                    label:SetText(string.format("%d%%", math.max(1, math.ceil(fraction * 100))))
                    label:SetColor(HealthColor(fraction))
                    label:SetPosition(Vector(screen.x, screen.y, 0))
                    shown[slot] = true

                end

            end

        end

        -- What the picture looks at.
        local trace = Shared.TraceRay(eye, eye + view * 45, CollisionRep.Damage, PhysicsMask.Bullets, EntityFilterOne(player))
        local aimed = trace.fraction < 1 and trace.entity

        if aimed and HasMixin(aimed, "Live") and aimed:GetIsAlive()
            and not (HasMixin(aimed, "Cloakable") and GetAreEnemies(player, aimed) and aimed:GetIsCloaked()) then

            local text, fraction = HealthText(aimed, not GetAreEnemies(player, aimed))
            local label = self.labels[9]

            label:SetText(text)
            label:SetColor(HealthColor(fraction))
            label:SetPosition(Vector(Client.GetScreenWidth() / 2, Client.GetScreenHeight() / 2 + GUIScale(34), 0))
            shown[9] = true

        end

    end

    for index, label in ipairs(self.labels) do
        label:SetIsVisible(shown[index] == true)
    end

end

-- The waypoint key (H, or the player's own): an attack waypoint, held: all of them cleared. Taken only when it was used.
function GUISiegeXGorgeGroup:SendKeyEvent(key, down)

    if SiegeXGorgeGroupWaypointKey and GetIsBinding(key, "SiegeXGroupWaypoint") then
        local ok, taken = pcall(SiegeXGorgeGroupWaypointKey, down)
        return ok and taken == true
    end

    return false

end

function GUISiegeXGorgeGroup:Update(deltaTime)

    local state = SiegeXGorgeGroup
    local player = Client.GetLocalPlayer()
    local texts, colors = { }, { }

    if state and player and player:isa("Gorge") and player:GetIsAlive() then

        local key, way = GetKey("SiegeXGroupAssign", "G"), GetKey("SiegeXGroupWaypoint", "H")
        local count, limit = state.count or 0, state.limit or 6

        if state.leading then

            local range = tonumber(kSiegeConfig.gorgeGroupRange) or 70

            texts[1] = string.format("ATTACK GROUP (%d)  -  move keys: move the marker, the group walks to it    %s: let go    %s: Attack waypoint", count, key, way)
            texts[2] = string.format("%d / %d m", math.floor((state.distance or 0) + 0.5), range)

            if (state.distance or 0) >= range - 5 then
                texts[2] = texts[2] .. "   as far as it goes"
                colors[2] = kWarnColor
            end

        elseif state.aimedName and state.aimedIn then
            texts[1] = string.format("%s: take this %s out of your attack group (%d)", key, state.aimedName, count)
            texts[2] = string.format("Hold %s/%s: clear", key, way)
        elseif state.aimedName and count >= limit then
            texts[1] = string.format("Attack group full (%d)", limit)
            colors[1] = Color(0.5, 0.5, 0.5, 1)
            texts[2] = string.format("Hold %s/%s: clear", key, way)
        elseif state.aimedName then
            texts[1] = string.format("%s: add this %s to your attack group (%d of %d)", key, state.aimedName, count, limit)
            if count > 0 then
                texts[2] = string.format("Hold %s/%s: clear", key, way)
            end
        elseif count > 0 then
            texts[1] = string.format("Attack group: %d  -  %s: lead it    %s: Attack waypoint    Hold %s/%s: clear", count, key, way, key, way)
        end

        -- The waypoints it is on its way through.
        if not state.leading and (state.waypointCount or 0) > 0 and (state.waypointCurrent or 0) > 0 then
            texts[2] = string.format("Attack waypoint %d of %d  -  %s", state.waypointCurrent, state.waypointCount,
                state.waypointFighting and "attacking"
                or state.waypointWaiting and "idle"
                or "moving")
        end

    end

    local ok, err = pcall(self.UpdateLabels, self, state, player and player:isa("Gorge") and player:GetIsAlive() and player or nil)
    if not ok and not self.labelsFailed then
        self.labelsFailed = true
        Shared.Message("[SiegeX] Gorge attack group (health labels) failed: " .. tostring(err))
    end

    -- What the last press of the key did (from the server), for four seconds.
    if state and state.note and Shared.GetTime() < (state.noteUntil or 0) and player and player:isa("Gorge") then
        texts[3] = state.note
        colors[3] = kNoteColor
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
