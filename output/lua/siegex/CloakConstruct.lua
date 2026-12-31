-- SiegeX: a marine under the Ninja Cloak cannot build (Cloak.lua): a
-- structure does not take his Use until the cloak is off. Runs after lua/ConstructMixin.lua.


if not ConstructMixin or not ConstructMixin.GetCanConstruct then return end

local stockCanConstruct = ConstructMixin.GetCanConstruct
function ConstructMixin:GetCanConstruct(constructor)

    if constructor and (constructor.siegeCloakUntil or 0) > Shared.GetTime() then
        return false
    end

    return stockCanConstruct(self, constructor)

end
