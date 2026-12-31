-- The word EXIT over the green pad at the player's own end, which is the one that lets him out.
-- A text on the screen, placed and sized as if it hung over the pad. Walls hide it.
local P=SiegeXPractice
local kHeight=2.3           -- metres over the pad
local kSize=.55             -- height of the letters in metres
local kFar=45
local kSmallest=16          -- pixels, so that it can still be read from the other end of the spawn
local sign,seen,checkAt

function P.hideExit()
    if sign then sign:SetIsVisible(false) end
end
function P.clearExit()
    if sign then SiegeXLifetime.try("practice exit sign",GUI.DestroyItem,sign) end
    sign,seen,checkAt=nil,nil,nil
end
function P.showExit(p,pad)
    local now=Shared.GetTime()
    local eye,view=p:GetEyePos(),p:GetViewCoords()
    local at=pad+Vector(0,kHeight+.06*math.sin(now*2),0)
    local to=at-eye
    local distance=to:GetLength()
    if to:DotProduct(view.zAxis)<.3 or distance>kFar then return P.hideExit() end
    if not checkAt or now>=checkAt or checkAt-now>1 then
        checkAt=now+.1
        seen=Shared.TraceRay(eye,at,CollisionRep.Default,PhysicsMask.AllButPCsAndRagdolls,EntityFilterAll()).fraction>=.98
    end
    if not seen then return P.hideExit() end
    if not sign then
        sign=GUIManager:CreateTextItem()
        sign:SetFontName(Fonts.kAgencyFB_Huge)
        sign:SetTextAlignmentX(GUIItem.Align_Center)
        sign:SetTextAlignmentY(GUIItem.Align_Center)
        sign:SetLayer(kGUILayerPlayerNameTags)
        sign:SetText("EXIT")
    end
    local spot=Client.WorldToScreen(at)
    local beside=Client.WorldToScreen(at+view.xAxis*.5)
    local metre=2*math.sqrt((beside.x-spot.x)^2+(beside.y-spot.y)^2)
    local scale=math.max(kSmallest,metre*kSize)/math.max(1,sign:GetTextHeight("EXIT"))
    sign:SetScale(Vector(scale,scale,0))
    sign:SetPosition(Vector(spot.x,spot.y,0))
    sign:SetColor(Color(.35,1,.65,.95*math.min(1,(kFar-distance)/5)))
    sign:SetIsVisible(true)
end
