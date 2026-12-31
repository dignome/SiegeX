-- The line at a Phase Gate. TEH lets one marine at a time walk in: the one nearest in a straight line. A marine on
-- the floor under a raised gate is nearest and never gets there, and everyone on the gate's own level stood and
-- waited for him until the round was over (sg_supersiege9001, 2026-12-25). Here those on the gate's level come
-- first, a first in line who gets nowhere makes room, and a gate that cannot be walked to is not chosen.
local F = SiegeXFieldBots
if not Server or not MarineTeamBrain or not MarineTeamBrain.SortPGQueue or kSiegeConfig.botGateQueue == false then return end

local kLevel = 2            -- metres over or under the gate that make another floor
local kTurn = 6             -- seconds the first in line has to get nearer
local kBack = 10            -- seconds he then waits behind the others
local stockSort = MarineTeamBrain.SortPGQueue

function MarineTeamBrain:SortPGQueue(gateId, ...)
    stockSort(self, gateId, ...)
    local queue = self.phaseGateQueues and self.phaseGateQueues[gateId]
    local gate = queue and #queue > 1 and Shared.GetEntity(gateId)
    if not gate or not F.enabled() then return end
    local now, at = Shared.GetTime(), gate:GetOrigin()
    self.sxTurns = self.sxTurns or {}
    self.sxBack = self.sxBack or {}
    local ranks = { {}, {}, {} }
    for _, id in ipairs(queue) do
        local player = Shared.GetEntity(id)
        local waits = self.sxBack[id]
        if waits and (now >= waits or waits - now > kBack) then self.sxBack[id], waits = nil, nil end
        local rank = (not player or math.abs(player:GetOrigin().y - at.y) > kLevel) and 3 or waits and 2 or 1
        table.insert(ranks[rank], id)
    end
    local n = 0
    for _, rank in ipairs(ranks) do
        for _, id in ipairs(rank) do n = n + 1 queue[n] = id end
    end
    local first = queue[1]
    local player = Shared.GetEntity(first)
    if not player then return end
    local distance = (player:GetOrigin() - at):GetLength()
    local turn = self.sxTurns[gateId]
    if not turn or turn.id ~= first or now < turn.at or distance < turn.distance - 0.7 then
        self.sxTurns[gateId] = { id = first, at = now, distance = distance }
    elseif now - turn.at > kTurn then
        self.sxBack[first], self.sxTurns[gateId] = now + kBack, nil
        table.remove(queue, 1)
        queue[#queue + 1] = first
        F.note(string.format("marines: %s gets no nearer to the Phase Gate at %.1f %.1f %.1f; the next in line goes first",
            player:GetName(), at.x, at.y, at.z))
    end
end

-- The gate a marine would set out for, unless it stands on another floor he cannot get to: then he walks.
local stockNearest = FindNearestPhaseGate
if stockNearest and F.canReach then
    function FindNearestPhaseGate(marine, favored, fromPos, ...)
        local distance, gate = stockNearest(marine, favored, fromPos, ...)
        if not gate or fromPos or not marine.isa or not marine:isa("Marine") or not F.walker(marine) then return distance, gate end
        local origin, at = marine:GetOrigin(), gate:GetOrigin()
        if math.abs(origin.y - at.y) <= kLevel then return distance, gate end
        if F.goes(marine, at) == false then return nil, nil end
        return distance, gate
    end
end
