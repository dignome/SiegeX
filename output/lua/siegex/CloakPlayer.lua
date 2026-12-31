local create = Player.OnCreate
function Player:OnCreate(...)
    create(self, ...)
    self.siegeCloakUntil = 0
    self.siegeCloakReadyAt = 0
end
Shared.LinkClassToMap("Player", Player.kMapName, {
    siegeCloakUntil = "time",
    siegeCloakReadyAt = "time"
}, true)
