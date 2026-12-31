if Server then
    local kill=LiveMixin.Kill
    function LiveMixin:Kill(attacker,...)
        if self==attacker and SiegeXPractice and SiegeXPractice.knockout(self) then return end
        return kill(self,attacker,...)
    end
end
