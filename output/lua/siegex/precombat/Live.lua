if Server then
    local kill=LiveMixin.Kill
    function LiveMixin:Kill(attacker,doer,...)
        if SiegeXPractice and SiegeXPractice.room then
            if self==attacker and SiegeXPractice.knockout(self,doer) then return end
            -- Burnt to death in the arena: the fire takes its health off by itself, not through P.damage.
            if attacker and self~=attacker and SiegeXPractice.burnt(self,attacker) then return end
        end
        return kill(self,attacker,doer,...)
    end
end
