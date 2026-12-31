-- Apply the same movement to the server and predicting client.
local grav = SiegeXGrav
if not grav or not grav.active then return end

local create = Player.OnCreate
function Player:OnCreate(...)
    create(self, ...)
    self.siegeGravPoint = Vector(0, 0, 0)
    self.siegeGravUntil = 0
end

local function ApplyGravityWell(self, input)

    if (self.siegeGravUntil or 0) <= Shared.GetTime() or not self.siegeGravPoint or not self.GetVelocity or not self.SetVelocity then
        return
    end

    local toWell = self.siegeGravPoint - (self:GetOrigin() + Vector(0, 0.6, 0))
    local distance = toWell:GetLength()

    -- In the middle of the well a player is thrown about: every gravBounceEvery seconds a kick
    -- sideways and up, in a direction worked out from the time and the player (so the server and
    -- the player's own prediction agree on it). The pull then drags him back in.
    if distance < grav.gravBounceRadius then

        local every = grav.gravBounceEvery
        local beat = math.floor(Shared.GetTime() / every)

        if beat ~= self.siegeGravBeat then

            self.siegeGravBeat = beat

            local angle = ((beat * 2.399963 + self:GetId() * 0.7) % (math.pi * 2))
            local speed = grav.gravBounce
            local velocity = self:GetVelocity()

            self:SetVelocity(Vector(math.cos(angle) * speed, math.max(velocity.y, 0) + grav.gravBounceUp, math.sin(angle) * speed))

            if self.SetIsOnGround then
                pcall(self.SetIsOnGround, self, false)
            end

        end

        return

    end

    local direction = toWell / distance
    local velocity = self:GetVelocity()
    local toward = velocity:DotProduct(direction)
    local maxSpeed = grav.gravMaxSpeed

    if toward < maxSpeed then
        local gain = math.min(grav.gravPull * input.time, maxSpeed - toward)
        self:SetVelocity(velocity + direction * gain)
    end

end

local processMove = Player.OnProcessMove
function Player:OnProcessMove(input, ...)
    ApplyGravityWell(self, input)
    return processMove(self, input, ...)
end

Shared.LinkClassToMap("Player", Player.kMapName, {
    siegeGravPoint = "vector",
    siegeGravUntil = "time"
}, true)
