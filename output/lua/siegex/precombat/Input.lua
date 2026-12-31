-- Notes the last key or mouse input of the players inside pre-combat, for the AFK check in Server.lua.
-- The game keeps such a time itself (timeLastNotAFK in AFKMixin), but Shine's afkkick plugin replaces the
-- function that writes it with an empty one. It then stood still, and everybody was taken out after 30 seconds.
if not Server then return end
local process=Player.OnProcessMove
function Player:OnProcessMove(input,...)
    local P=SiegeXPractice
    if P and P.noteInput and next(P.sessions) then P.noteInput(self,input) end
    return process(self,input,...)
end
