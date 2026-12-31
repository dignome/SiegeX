-- siegex for build 347: a marine who carries the Jump Pack (JumpPack.lua) keeps it in the
-- ready room, as a Jetpack marine keeps his jetpack there (round over, or F4). The game makes him a
-- new player for the ready room; the old one's pack goes with the old one, so the new one is given
-- a pack (full energy). A dead marine has lost his pack already, as he would a jetpack. When he
-- joins a team from the ready room he starts without it again, as with a jetpack. Runs after
-- lua/ReadyRoomTeam.lua.



if not Server or not ReadyRoomTeam then return end

local stockReplaceRespawnPlayer = ReadyRoomTeam.ReplaceRespawnPlayer
function ReadyRoomTeam:ReplaceRespawnPlayer(player, origin, angles)

    -- (Also a commander who went into the command station with one: CommandChair.lua.)
    local hadPack = player ~= nil and ((player.siegeJumpPack == true and player:isa("Marine")
        and not player:isa("JetpackMarine") and player:GetIsAlive())
        or (player.siegeCarriedJumpPack ~= nil and player:isa("Commander")))

    local success, newPlayer = stockReplaceRespawnPlayer(self, player, origin, angles)

    if hadPack and newPlayer and newPlayer:isa("Marine") and not newPlayer:isa("JetpackMarine")
            and SiegeJumpPackGive and not (SiegeJumpPackIsBot and SiegeJumpPackIsBot(newPlayer)) then

        local ok, err = pcall(SiegeJumpPackGive, newPlayer)
        if not ok then
            Shared.Message("Siege jump pack: keeping it in the ready room failed: " .. tostring(err))
        end

    end

    return success, newPlayer

end
