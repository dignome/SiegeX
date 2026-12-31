if Server and Whip and Whip.UpdateOrders then

    -- How far the nearest working Shield Generator is, if one is within its range.
    local function GetDistanceInside(point)

        local range = SiegeShieldRange()
        local nearest

        for _, generator in ientitylist(Shared.GetEntitiesWithClassname("ShieldGenerator")) do

            if generator:GetIsShielding() then

                local distance = (generator:GetOrigin() - point):GetLength()
                if distance <= range and (not nearest or distance < nearest) then
                    nearest = distance
                end

            end

        end

        return nearest

    end

    local stockUpdateOrders = Whip.UpdateOrders

    function Whip:UpdateOrders(deltaTime)

        if self:GetHasOrder() and self:GetIsAlive() then

            local ok, err = pcall(function()

                local inside = GetDistanceInside(self:GetOrigin())

                if inside and self.siegeShieldDistance and inside < self.siegeShieldDistance - 0.01 then

                    -- Nearer than a moment ago, inside the range: no further.
                    self:ClearOrders()
                    self.moving = false

                end

                -- (Outside the range it counts as standing on its edge, so the first step in is caught.)
                self.siegeShieldDistance = inside or SiegeShieldRange()

            end)

            if not ok and not self.siegeShieldErrorTold then
                self.siegeShieldErrorTold = true
                Shared.Message("Siege Shield Generator (whip) failed: " .. tostring(err))
            end

        else
            self.siegeShieldDistance = nil
        end

        return stockUpdateOrders(self, deltaTime)

    end

end
