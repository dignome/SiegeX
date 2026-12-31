-- An admin ends the running pre-combat: !sxendcombat, or !sxendcombat now. Only for this round: no setting is
-- changed, and the next round opens an arena as usual. P.finish in precombat/Server.lua does it, the same way as
-- before the front doors open. Shine decides who may use it, by a permission of its own (sh_siegex_endcombat).
local C = SiegeXServerConfig
if not Server or not C then return end

local kWarning = 10         -- seconds everybody is told before
function C.endPrecombat(words)
    local word = (words or ""):lower():gsub("%s+", "")
    if word ~= "" and word ~= "now" then return { "Use !sxendcombat for a warning of " .. kWarning .. " seconds, or !sxendcombat now." } end
    local P = SiegeXPractice
    if not P or not P.finish then return { "There is no pre-combat to end." } end
    return { P.finish(word == "now" and 0 or kWarning) }
end
function C.endPrecombatCommand(client, words, chat) C.answer("End pre-combat", C.endPrecombat, client, chat, words) end
if Event then
    Event.Hook("Console_sx_endcombat", function(client, word)
        if client and not (Shared.GetCheatsEnabled() or Shared.GetDevMode()) then return end
        C.endPrecombatCommand(client, word)
    end)
end
