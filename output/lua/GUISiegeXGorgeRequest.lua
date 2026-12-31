Script.Load("lua/GUIScript.lua")
class 'GUISiegeXGorgeRequest' (GUIScript)

function GUISiegeXGorgeRequest:Initialize()
    self.updateInterval=.1
    self.panel=GUIManager:CreateGraphicItem()
    self.panel:SetAnchor(GUIItem.Left,GUIItem.Center)
    self.panel:SetColor(Color(.09,.035,.012,.92))
    self.panel:SetLayer(kGUILayerCommanderHUD+1)
    self.panel:SetIsVisible(false)
    local rows={"REQUEST STRUCTURE"}
    for i,name in ipairs(SiegeXGorgeRequests.choices) do
        rows[#rows+1]=i..")  "..(i==1 and "Resource Tower (Harvester)" or name)
    end
    rows[#rows+1]="6)  Cancel pending request"
    rows[#rows+1]="Esc   Close"
    local scale=Client.GetScreenHeight()/1080
    local height=32*#rows+20
    self.panel:SetSize(Vector(370*scale,height*scale,0))
    self.panel:SetPosition(Vector(40*scale,-height*.5*scale,0))
    for i,text in ipairs(rows) do
        local line=GUIManager:CreateTextItem()
        line:SetFontName(Fonts.kAgencyFB_Small)
        line:SetAnchor(GUIItem.Left,GUIItem.Top)
        line:SetPosition(Vector(16*scale,(10+32*(i-1))*scale,0))
        line:SetScale(Vector(scale,scale,0))
        line:SetColor((i==1 or i==#rows) and Color(1,.67,.23,1) or Color(1,.95,.84,1))
        line:SetText(text)
        self.panel:AddChild(line)
    end
end
function GUISiegeXGorgeRequest:Open(ticket)
    self.ticket,self.expires=ticket,Shared.GetTime()+8
    self.panel:SetIsVisible(true)
end
function GUISiegeXGorgeRequest:Close()
    self.ticket=nil
    self.panel:SetIsVisible(false)
end
function GUISiegeXGorgeRequest:Update()
    if self.ticket and (Shared.GetTime()>=self.expires or not SiegeXGorgeRequests.gorge(Client.GetLocalPlayer())) then
        self:Close()
    end
end
function GUISiegeXGorgeRequest:SendKeyEvent(key,down)
    if not self.ticket or (ChatUI_EnteringChatMessage and ChatUI_EnteringChatMessage())
        or (MainMenu_GetIsOpened and MainMenu_GetIsOpened()) then return false end
    if key==InputKey.Escape then
        if down then self:Close() end
        return true
    end
    for i=1,6 do
        if key==InputKey["Num"..i] or (i<=5 and GetIsBinding(key,"Weapon"..i)) then
            if down then
                Client.SendNetworkMessage("SiegeXGorgePick",{ticket=self.ticket,slot=i},true)
                self:Close()
            end
            return true
        end
    end
    return false
end
function GUISiegeXGorgeRequest:Uninitialize()
    if self.panel then GUI.DestroyItem(self.panel) end
    self.panel,self.ticket=nil,nil
end
