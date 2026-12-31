
-- TEH's Gorges carry the cysts on to a free resource node (CNBalance/OriginGorgeBuilder.lua, B.CystPoint). For each such node
-- they ask for a path from every connected cyst, the nearest first, until one of them allows a next cyst. With two nodes freed
-- far off that came to 229 to 246 paths and 22 to 24 ms in one tick (sg_undermine, 2026-12-30). Here only kPerCall cysts are
-- tried at a time; the next call for that node goes on with those after them. When none was any good the node rests.
if not Server then return end
local builder = rawget(_G, "OriginGorgeBuilder")
if not builder or not builder.CystPoint or builder.sxSeeds then return end
builder.sxSeeds = true

local kPerCall = 12
local kRest = 8             -- seconds until a node is looked at again when no cyst led on to it
local kForget = 20          -- seconds after which the search for a node begins anew
local stock = builder.CystPoint
local nodes = {}

function builder.CystPoint(player, node, ...)
    local now = Shared.GetTime()
    local id = node:GetId()
    local state = nodes[id]
    if not state or now < state.at or now - state.at > kForget then
        state = { skip = 0, at = now, rest = 0 }
        nodes[id] = state
    end
    if now < state.rest then return nil end
    state.at = now
    local goal, native = node:GetOrigin(), Pathing.GetPathPoints
    local count, cut = 0, false
    Pathing.GetPathPoints = function(from, to, ...)
        -- Other questions, for a cyst's own parent, are none of this.
        if (to - goal):GetLength() > 0.01 then return native(from, to, ...) end
        count = count + 1
        if count <= state.skip then return false end
        if count > state.skip + kPerCall then cut = true return false end
        return native(from, to, ...)
    end
    local ok, point = pcall(stock, player, node, ...)
    Pathing.GetPathPoints = native
    if not ok then error(point, 0) end
    if point then state.skip = 0
    elseif cut then state.skip = state.skip + kPerCall
    else state.skip, state.rest = 0, now + kRest end
    return point
end
