Script.Load("lua/siegex/Lifetime.lua")
local life=SiegeXLifetime
-- Use the game jetpack's physics and deferred Use callback without
-- inheriting Jetpack. TEH bots search for Jetpack subclasses to collect.
class 'SiegeNinjaCloakDrop' (ScriptActor)
local networkVars = {}
AddMixinNetworkVars(BaseModelMixin, networkVars)
AddMixinNetworkVars(ModelMixin, networkVars)
AddMixinNetworkVars(TeamMixin, networkVars)
AddMixinNetworkVars(SelectableMixin, networkVars)
AddMixinNetworkVars(LOSMixin, networkVars)

SiegeNinjaCloakDrop.OnCreate = Jetpack.OnCreate
SiegeNinjaCloakDrop.OnTouch = Jetpack.OnTouch
SiegeNinjaCloakDrop.OverrideCheckVision = Jetpack.OverrideCheckVision
SiegeNinjaCloakDrop.GetIsPermanent = Jetpack.GetIsPermanent
if Server then
    SiegeNinjaCloakDrop.OnUse = life.deferUse
end
function SiegeNinjaCloakDrop:OnDestroy()
    if Server and self.sxSpawn then
        local spot = self.sxSpawn
        spot.due = spot.timed == false and math.huge or Shared.GetTime() + (spot.delay or 60)
        self.sxSpawn = nil
    end
    Jetpack.OnDestroy(self)
end

function SiegeNinjaCloakDrop:GetCheckForRecipient()
    return false
end

SiegeNinjaCloakDrop.kMapName = "siegeninjacloakdrop"
SiegeNinjaCloakDrop.kModelName = PrecacheAsset("models/siege/ninja_device.model")

function SiegeNinjaCloakDrop:OnInitialized()

    Jetpack.OnInitialized(self)
    self:SetModel(SiegeNinjaCloakDrop.kModelName)

end

function SiegeNinjaCloakDrop:GetTechId()
    return kTechId.NinjaCloak
end


function SiegeNinjaCloakDrop:GetIsValidRecipient(player)
    if not player or not player:isa("Marine") or player:isa("Exo") or not player:GetIsAlive() then
        return false
    end
    local client = player.GetClient and player:GetClient()
    return not (client and client:GetIsVirtual()) and not player:GetWeaponInHUDSlot(4)
        and not SiegeNinjaHasDevice(player)
end

function SiegeNinjaCloakDrop:GetCanBeUsed(player, result)
    result.useSuccess = self:GetIsValidRecipient(player)
end

if Server then
    function SiegeNinjaCloakDrop:OnUseDeferred()
        local player = life.recipient(self)
        if player then
            if player:GiveItem(NinjaCloak.kMapName, true) then
                DestroyEntity(self)
            end
        end
    end
end

Shared.LinkClassToMap("SiegeNinjaCloakDrop", SiegeNinjaCloakDrop.kMapName, networkVars)
