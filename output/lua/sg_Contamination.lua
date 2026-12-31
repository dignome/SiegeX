Script.Load("lua/sg_MaidSignal.lua")
SiegeAddMaidSignal(Contamination)

-- Catch scripted drops that bypass the commander's placement checks.
if Server then
    local initialize = Contamination.OnInitialized
    function Contamination:OnInitialized(...)
        initialize(self, ...)
        if SiegeShieldCovers(self:GetOrigin()) then
            self:AddTimedCallback(function(entity)
                DestroyEntity(entity)
                return false
            end, 0.1)
        end
    end
end
