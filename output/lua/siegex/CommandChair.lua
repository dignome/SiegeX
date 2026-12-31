-- siegex for build 347: a marine who carries the Jump Pack (JumpPack.lua) keeps it when he
-- goes into the command station and comes out again, as a Jetpack marine keeps his jetpack. The
-- game makes him a commander and, on the way out, a new marine; the pack went with the first one.
-- So it is noted on the commander at login and given to the marine he becomes at logout, with the
-- energy it had. Runs after lua/CommandStructure.lua.



if not Server or not CommandStructure then return end

local function GetClient(player)
    return player and Server.GetOwner and Server.GetOwner(player) or nil
end

local stockLoginPlayer = CommandStructure.LoginPlayer
function CommandStructure:LoginPlayer(player, forced)

    local carried
    if player and player.siegeJumpPack == true and player:isa("Marine") and not player:isa("JetpackMarine") then
        carried =
        {
            energy = player.siegeJumpEnergy,
            energyAt = player.siegeJumpEnergyAt,
            exhausted = player.siegeJumpExhausted,
        }
    end

    local client = carried and GetClient(player)

    local result = stockLoginPlayer(self, player, forced)

    if carried and client then
        local commander = client:GetControllingPlayer()
        if commander and commander:isa("Commander") then
            commander.siegeCarriedJumpPack = carried
        end
    end

    return result

end

local stockLogout = CommandStructure.Logout
function CommandStructure:Logout()

    local commander = self.GetCommander and self:GetCommander()
    local carried = commander and commander.siegeCarriedJumpPack
    local client = carried and GetClient(commander)

    local result = stockLogout(self)

    if carried and client and SiegeJumpPackGive then

        local marine = client:GetControllingPlayer()

        if marine and marine:isa("Marine") and not marine:isa("JetpackMarine") and marine:GetIsAlive()
                and not (SiegeJumpPackIsBot and SiegeJumpPackIsBot(marine)) then

            local ok, err = pcall(SiegeJumpPackGive, marine)
            if ok then
                -- With the energy it had when he went in (it recharges from then on).
                if carried.energy ~= nil then
                    marine.siegeJumpEnergy = carried.energy
                    marine.siegeJumpEnergyAt = carried.energyAt or 0
                    marine.siegeJumpExhausted = carried.exhausted == true
                end
            else
                Shared.Message("Siege jump pack: keeping it out of the command station failed: " .. tostring(err))
            end

        end

    end

    return result

end
