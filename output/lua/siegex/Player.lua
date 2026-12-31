-- Only pickup state is replicated. No upgrade, tech or buy-menu entries.
local fields = {
    siegeJumpPack = "boolean",
    siegeJumpEnergy = "float (0 to 1 by 0.001)",
    siegeJumpEnergyAt = "time",
    siegeJumpExhausted = "boolean",
    siegeJumpHitAt = "time",
    siegeJumpPackId = "entityid"
}
local create = Player.OnCreate
function Player:OnCreate(...)
    create(self, ...)
    self.siegeJumpPack = false
    self.siegeJumpEnergy = 1
    self.siegeJumpEnergyAt = 0
    self.siegeJumpExhausted = false
    self.siegeJumpHitAt = 0
    self.siegeJumpPackId = Entity.invalidId
end
Shared.LinkClassToMap("Player", Player.kMapName, fields, true)
