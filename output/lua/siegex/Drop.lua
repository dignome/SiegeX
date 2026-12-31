Script.Load("lua/siegex/Lifetime.lua")
local life=SiegeXLifetime
-- Use the game jetpack's physics and deferred Use callback without
-- inheriting Jetpack. TEH bots search for Jetpack subclasses to collect.
class 'SiegeJumpPackDrop' (ScriptActor)
local networkVars = {}
AddMixinNetworkVars(BaseModelMixin, networkVars)
AddMixinNetworkVars(ModelMixin, networkVars)
AddMixinNetworkVars(TeamMixin, networkVars)
AddMixinNetworkVars(SelectableMixin, networkVars)
AddMixinNetworkVars(LOSMixin, networkVars)

SiegeJumpPackDrop.OnCreate = Jetpack.OnCreate
SiegeJumpPackDrop.OnTouch = Jetpack.OnTouch
SiegeJumpPackDrop.OverrideCheckVision = Jetpack.OverrideCheckVision
SiegeJumpPackDrop.GetIsPermanent = Jetpack.GetIsPermanent
if Server then
    SiegeJumpPackDrop.OnUse = life.deferUse
end
function SiegeJumpPackDrop:OnDestroy()
    if Server and self.sxSpawn then
        local spot = self.sxSpawn
        spot.due = spot.timed and (Shared.GetTime() + spot.delay) or math.huge
        self.sxSpawn = nil
    end
    Jetpack.OnDestroy(self)
end

function SiegeJumpPackDrop:GetCheckForRecipient()
    return false
end

SiegeJumpPackDrop.kMapName = "siegejumppackdrop"
SiegeJumpPackDrop.kModelName = PrecacheAsset("models/siege/jump_pack_drop.model")

function SiegeJumpPackDrop:OnInitialized()

    Jetpack.OnInitialized(self)
    self:SetModel(SiegeJumpPackDrop.kModelName)

end

function SiegeJumpPackDrop:GetTechId()
    return kTechId.Jetpack
end

-- Who may take it (human players only, for now):
--   * a plain Marine without a pack;
--   * a Jetpack marine: the jump pack replaces his jetpack, which is left lying where he stood;
--   * a ready-room player who has not been on a team yet (ReadyRoomPlayer, e.g. just connected,
--     with the maps' ready-room packs): he becomes a ready-room marine (as players are in the
--     ready room after a round) and gets the pack.
local function IsFreshReadyRoomPlayer(player)
    return ReadyRoomPlayer ~= nil and player:GetMapName() == ReadyRoomPlayer.kMapName
end

function SiegeJumpPackDrop:GetIsValidRecipient(recipient)
    if recipient == nil or recipient:isa("Exo") or (SiegeJumpPackIsBot and SiegeJumpPackIsBot(recipient)) then
        return false
    end
    if HasMixin(recipient, "Live") and not recipient:GetIsAlive() then
        return false
    end
    if recipient:isa("JetpackMarine") then
        return true
    end
    if recipient:isa("Marine") then
        return not recipient.siegeJumpPack
    end
    return IsFreshReadyRoomPlayer(recipient)
end

-- Use is refused before the round starts unless the thing allows it (Player AttemptToUse): the
-- ready-room packs are taken before any round, so allow it.
function SiegeJumpPackDrop:GetUseAllowedBeforeGameStart()
    return true
end

function SiegeJumpPackDrop:GetCanBeUsed(player, useSuccessTable)
    useSuccessTable.useSuccess = self:GetIsValidRecipient(player)
end

if Server then


    -- Replaces the player with a plain Marine on the same team (weapons, active weapon and health
    -- kept for a Jetpack marine). Returns the new marine.
    local function MakePlainMarine(player, keepWeapons)

        local activeWeapon = keepWeapons and player.GetActiveWeapon and player:GetActiveWeapon()
        local activeWeaponMapName = activeWeapon and activeWeapon:GetMapName()
        local health = keepWeapons and player:GetHealth()

        local marine = life.replace(player,Marine.kMapName, player:GetTeamNumber(), keepWeapons == true, Vector(player:GetOrigin()))

        if marine and keepWeapons then
            if activeWeaponMapName then
                marine:SetActiveWeapon(activeWeaponMapName)
            end
            if health then
                marine:SetHealth(health)
            end
        end

        return marine

    end

    function SiegeJumpPackDrop:OnUseDeferred()

        local player = life.recipient(self)
        if not player or not SiegeJumpPackGive then return end

        local coords = self:GetCoords()
        local ok, result = pcall(function()

            local marine = player

            if player:isa("JetpackMarine") then

                local jetpack = player.GetJetpack and player:GetJetpack()
                local pack = jetpack and {id=jetpack:GetId(),entity=jetpack}
                local teamNumber = player:GetTeamNumber()
                local origin = Vector(player:GetOrigin())

                marine = MakePlainMarine(player, true)

                if not marine then return false end
                if life.live(pack) then
                    DestroyEntity(jetpack)
                end

                -- His jetpack stays behind, so he (or a teammate) can swap back.
                if marine and Jetpack then
                    CreateEntity(Jetpack.kMapName, origin + Vector(0, 0.4, 0), teamNumber)
                end


            elseif not player:isa("Marine") then

                marine = MakePlainMarine(player, false)

            end

            if not marine then return false end
            SiegeJumpPackGive(marine)
            marine:TriggerEffects("pickup", { effecthostcoords = coords })
            return true
        end)

        if not ok then
            Shared.Message("[siegex] Pickup failed: " .. tostring(result))
        elseif result then
            DestroyEntity(self)
        end

    end

end

Shared.LinkClassToMap("SiegeJumpPackDrop", SiegeJumpPackDrop.kMapName, networkVars)
