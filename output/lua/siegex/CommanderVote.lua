-- "Add commander bots" in the vote menu. The game allows this vote only when the game mode is called "ns2" and answers
-- "The current game mode does not support this vote" in SiegeX, whose game_setup.xml says "siegex".
if not Server then return end

function VotingAddCommanderBotsAllowed()
    return true
end
