-- Shared face test for the signal button and the dedicated water switch.
SiegeXButtons = {panels={}}
-- The front face is local -Z, for any mounting angle.
function SiegeXButtons.hit(player,panel)
    local eye=player:GetEyePos()
    local dir=player:GetViewAngles():GetCoords().zAxis
    local axes=panel:GetAngles():GetCoords()
    local half=panel.sxHalf
    local center
    if half then
        center=SXBoxCenter(panel,panel.sxCenter)-axes.zAxis*half.z
    else
        center=panel:GetOrigin()-axes.zAxis*.1016
    end
    local approach=dir:DotProduct(axes.zAxis)
    if approach<=.001 then return end
    local distance=(center-eye):DotProduct(axes.zAxis)/approach
    if distance<=0 or distance>2.50001 then return end
    local point=eye+dir*distance
    local offset=point-center
    if math.abs(offset:DotProduct(axes.xAxis))>(half and half.x or .91) or math.abs(offset:DotProduct(axes.yAxis))>(half and half.y or .72) then return end
    local trace=Shared.TraceRay(eye,point-dir*.01,CollisionRep.Damage,
        PhysicsMask.AllButPCsAndRagdolls,EntityFilterOneAndIsa(player,"Weapon"))
    if trace.fraction==1 or trace.entity==panel then return point end
end

local panels=SiegeXButtons.panels
local trace=Player.PerformUseTrace
function Player:PerformUseTrace(...)
    local target,point=trace(self,...)
    local icon=Client and self.actionIconGUI
    if icon then icon.sxSignalButton=nil end
    if not next(panels) or (target and not panels[target]) then return target,point end

    -- Only consider nearby faces. Recheck aim and line of sight on the server.
    local eye=self:GetEyePos()
    local best=2.51*2.51
    target,point=nil,nil
    for button in pairs(panels) do
        local radius=button.sxHalf and (2.51+button.sxHalf:GetLength()+button.sxCenter:GetLength()) or 3
        if (button:GetOrigin()-eye):GetLengthSquared()<radius*radius and GetPlayerCanUseEntity(self,button) then
            local hit=SiegeXButtons.hit(self,button)
            if hit then
                local dist=(hit-eye):GetLengthSquared()
                if dist<best then best,target,point=dist,button,hit end
            end
        end
    end
    if icon and target then
        icon.sxSignalButton=target
        if not icon.sxButtonHint then
            icon.sxButtonHint=true
            local show=icon.ShowIcon
            function icon:ShowIcon(key,weapon,hint,progress)
                show(self,key,weapon,hint,progress)
                local button=self.sxSignalButton
                if button and panels[button] and not weapon and not hint and progress==nil
                    and key==BindingsUI_GetInputValue("Use") then
                    local text=button.buttonLabel~="" and button.buttonLabel or "Button"
                    local left=button.sxReadyAt-Shared.GetTime()
                    if button.sxLocked then text=text.." - Activated"
                    elseif left>0 then text=text.." - Ready in "..math.ceil(left).."s" end
                    self.hintText:SetText(text)
                    self.hintText:SetIsVisible(true)
                end
            end
        end
    end
    return target,point
end

-- NS2 repeatedly calls OnUse while Use is held, including for aliens.
if Server then
    local buttons=Player.HandleButtons
    function Player:HandleButtons(input,...)
        if self.sxButtonHeld and bit.band(input.commands,Move.Use)==0 then
            self.sxButtonHeld=nil
        end
        return buttons(self,input,...)
    end
end
