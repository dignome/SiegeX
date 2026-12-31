local kCommHoverPixels = 70
local commText
local function GetCommText()
    if not commText and GUIManager and GUIManager.CreateTextItem then
        commText = GUIManager:CreateTextItem()
        commText:SetFontName(Fonts.kAgencyFB_Small)
        commText:SetScale(GetScaledVector())
        GUIMakeFontScale(commText)
        commText:SetTextAlignmentX(GUIItem.Align_Center)
        commText:SetTextAlignmentY(GUIItem.Align_Max)
        commText:SetLayer(kGUILayerLocationText)
        commText:SetIsVisible(false)
    end
    return commText
end

local panels,refresh,lastPercent={},0
local function UpdateCommanderHover()
    local player = Client.GetLocalPlayer and Client.GetLocalPlayer()
    local shown = false
    if player and player:isa("Commander") then
        local mx, my = Client.GetCursorPosScreen()
        local now=Shared.GetTime()
        if now>=refresh or now<refresh-.5 then
            panels,refresh={},now+.5
            for _,panel in ientitylist(Shared.GetEntitiesWithClassname("SXWeldable")) do
                panels[panel:GetId()]={panel=panel,world=SXBoxCenter(panel,panel.sxCenter)}
            end
        end
        local camera=GetRenderCameraCoords and GetRenderCameraCoords()
        local scale=GUIScale and GUIScale(1) or 1
        for id,entry in pairs(panels) do
            local world,panel=entry.world,entry.panel
            local inFront = not camera or camera.zAxis:DotProduct(world - camera.origin) > 0
            if inFront and rawequal(Shared.GetEntity(id),panel) then
                local screen = Client.WorldToScreen(world)
                if math.abs(screen.x - mx) < kCommHoverPixels * scale and math.abs(screen.y - my) < kCommHoverPixels * scale then
                    local item = GetCommText()
                    if item then
                        local fraction = panel.weldFraction or 0
                        local percent=math.floor(fraction*100)
                        if lastPercent~=percent then
                            lastPercent=percent
                            local bars=math.floor(fraction*20+.5)
                            item:SetText(string.format("Weld Panel\nweld %d%%  [%s%s]",percent,
                                string.rep("|",bars),string.rep(".",20-bars)))
                        end
                        item:SetPosition(Vector(screen.x, screen.y - 10 * scale, 0))
                        item:SetColor(fraction >= 1 and Color(0.4, 1, 0.4, 1) or Color(1, 0.85, 0.3, 1))
                        item:SetIsVisible(true)
                        shown = true
                    end
                    break
                end
            end
        end
    end
    if not shown and commText then
        commText:SetIsVisible(false)
    end
end

Event.Hook("UpdateClient",UpdateCommanderHover)
