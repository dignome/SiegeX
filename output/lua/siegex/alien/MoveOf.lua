-- Each lifeform's brain has its own way of walking (a Lerk flies, a Skulk leaps) in a local function. The only place it
-- shows is where the brain makes its "go to the marker" objective. Each time that is looked at the brain is told what
-- its walk is (brain.sxMove): others wrap these objectives, so one cannot be recognised in the list afterwards.
-- Assault.lua walks the bots with it.
if not Server or type(CreateAlienPheromoneAction) ~= "function" then return end
local create = CreateAlienPheromoneAction
function CreateAlienPheromoneAction(weights, kind, markers, move, ...)
    local objective = create(weights, kind, markers, move, ...)
    if type(objective) ~= "function" or type(move) ~= "function" then return objective end
    return function(bot, brain, ...)
        if brain then brain.sxMove = move end
        return objective(bot, brain, ...)
    end
end
