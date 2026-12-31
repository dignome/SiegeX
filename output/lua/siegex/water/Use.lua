if not SiegeXWater then Script.Load("lua/siegex/water/Water.lua") end
local W=SiegeXWater

function W.hit(player,panel)
    if W.link(panel) then return SiegeXButtons.hit(player,panel) end
end

local stockTrace=Player.PerformUseTrace
function Player:PerformUseTrace()
    local target,point=stockTrace(self)
    if not W.active() then return target,point end
    if not target or W.panels[target] then
        target=nil
        for panel in pairs(W.panels) do
            local hit=W.hit(self,panel)
            if hit and GetPlayerCanUseEntity(self,panel) then
                target,point=panel,hit
                break
            end
        end
    end
    local icon=Client and self.actionIconGUI
    if icon then
        local isPanel=target and W.panels[target] and W.link(target)
        if isPanel and not icon.sxWaterHint then
            local show=icon.ShowIcon
            function icon:ShowIcon(key,weapon,hint,progress)
                show(self,key,weapon,hint,progress)
                if self.sxWaterTarget and not weapon and not hint and progress==nil
                    and key==BindingsUI_GetInputValue("Use") then
                    local pool=self.sxWaterTarget
                    local _,phase,left=W.phase(pool)
                    local text="Water Control"
                    if phase=="drain" then text=text.." - Draining"
                    elseif phase=="hold" then text=text.." - Refills in "..math.ceil(left).."s"
                    elseif phase=="fill" then text=text.." - Filling" end
                    self.hintText:SetText(text)
                    self.hintText:SetIsVisible(true)
                end
            end
            icon.sxWaterHint=true
        end
        icon.sxWaterTarget=isPanel or false
    end
    return target,point
end
