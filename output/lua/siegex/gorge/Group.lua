-- A Gorge leads its own Whips and chambers as an attack group. Ported from SiegeX++ (sg_gg_Group.lua).
--
-- The structures are those the Gorge put down itself: with Siege2.0-TEH its Whips (and in Origin Form its Crags, Shifts
-- and Shades), with the Gorge Toys mod GorgeWhip, GorgeCrag, GorgeShift and GorgeShade. The standard game alone gives a
-- Gorge nothing that can walk, so nothing shows there.
--
--   * Looking at one of its own, built, and tapping the assignment key (G): it joins the group; again, it leaves. gorgeGroupMax at most.
--   * Tapping that key while looking at none of them: the Gorge LEADS the group. It stays where it stands and can be killed.
--     Its movement keys move a ring on the ground, the picture follows the ring, and the group walks to it. The ring stays
--     within gorgeGroupLead metres of the group and gorgeGroupRange of the Gorge. The key again lets the group go.
--   * The waypoint key (H) with a group: an ATTACK WAYPOINT where the Gorge stands (while it leads: at the ring, and the leading ends). The
--     group walks to each in turn, goes for marines and their structures there, and moves on when nothing is left.
--     gorgeGroupWaypointMax at most: one more removes the oldest.
--   * Waypoint key held: the waypoints are cleared, the group stays. Assignment key held: the group is cleared. It also ends when the Gorge dies, evolves or enters pre-combat. The structures stay.
--
-- Each player sets both keys in Options, Mods, SiegeX (siegex/menu).
-- The group fights by itself, as those structures always do. A Whip cannot strike while it walks.
-- On by default. gorgeGroup in SiegeX.json switches all of it on or off. The server decides: with it off no client shows anything.
-- Settings: gorgeGroup... in sg_Config.lua. Loaded by sg_Shared.lua.

if not Gorge or SiegeXGorgeGroupLoaded then return end
SiegeXGorgeGroupLoaded = true

local kA = kSiegeConfig
local kMaxSlots = 8

local function Number(name, default)
    return tonumber(kA[name]) or default
end

local stateFields = { leading = "boolean", count = "integer (0 to 8)" }
for slot = 1, kMaxSlots do
    stateFields["id" .. slot] = "entityid"
end

Shared.RegisterNetworkMessage("SiegeXGroupKey", { key = "integer (1 to 5)" })        -- 1 the group key, 2 let go, 3 clear the group (the key held), 4 an attack waypoint (H), 5 clear the waypoints (H held)
Shared.RegisterNetworkMessage("SiegeXGroupControl", { marker = "vector" })     -- where the Gorge has put its marker
Shared.RegisterNetworkMessage("SiegeXGroupState", stateFields)
Shared.RegisterNetworkMessage("SiegeXGroupAim", { id = "entityid" })            -- the structure the Gorge looks at, if it can be grouped
Shared.RegisterNetworkMessage("SiegeXGroupNote", { text = "string (160)" })      -- what just happened, for the middle of the Gorge's screen

local kMaxWaypoints = 8
local waypointFields = { count = "integer (0 to 8)", current = "integer (0 to 8)", fighting = "boolean", waiting = "boolean" }
for slot = 1, kMaxWaypoints do
    waypointFields["p" .. slot] = "vector"
end
Shared.RegisterNetworkMessage("SiegeXGroupWaypoints", waypointFields)    -- the attack waypoints, for the rings on the Gorge's screen

local function GetClasses()
    return kA.gorgeGroupClasses or { "Whip", "Crag", "Shift", "Shade" }
end

-- How far from the marker the places of a group of this many are.
local function GetSpread(count)
    return count > 1 and (1.0 + 0.35 * count) or 0
end

-- What shuts a way and is no part of the level itself. An open one has moved aside and is not hit.
local kDoors = { "FuncDoor", "SiegeBreakableDoor", "SXBreakable", "SXWeldable", "Door" }

local function IgnoreAllButDoors(entity)

    for _, name in ipairs(kDoors) do
        if entity:isa(name) then
            return false
        end
    end
    return true

end

-- The shut door between two points on the floor, if there is one.
local function GetDoorBetween(from, to)

    if (to - from):GetLength() < 0.02 then
        return nil
    end

    for _, height in ipairs({ 0.6, 1.3 }) do
        local up = Vector(0, height, 0)
        local trace = Shared.TraceRay(from + up, to + up, CollisionRep.Move, PhysicsMask.Movement, IgnoreAllButDoors)
        if trace.fraction < 1 and trace.entity then
            return trace.entity
        end
    end
    return nil

end

if Server then

    -- One of the structures a group is made of, and put down by this Gorge. (What a player built as commander stays his
    -- when he leaves the chair. That is not meant: sxByGorge is set where a Gorge drops something, precombat/Server.lua.)
    local function GetIsGroupable(entity, player)

        if not entity or not entity.isa or not entity.GetOwner or entity:GetOwner() ~= player or entity.sxBuilder then
            return false
        end
        if not entity.sxByGorge and string.sub(entity:GetClassName(), 1, 5) ~= "Gorge" then
            return false
        end

        for _, className in ipairs(GetClasses()) do
            if entity:isa(className) then
                return (not entity.GetIsAlive or entity:GetIsAlive()) and (not entity.GetIsBuilt or entity:GetIsBuilt())
            end
        end

        return false

    end

    -- The structure of its own the Gorge looks at, if any.
    local function GetAimed(player)

        local eye = player:GetEyePos()
        local reach = eye + player:GetViewCoords().zAxis * Number("gorgeGroupPick", 12)
        local trace = Shared.TraceRay(eye, reach, CollisionRep.Damage, PhysicsMask.Bullets, EntityFilterOneAndIsa(player, "Babbler"))

        if trace.fraction < 1 and GetIsGroupable(trace.entity, player) then
            return trace.entity
        end

        return nil

    end

    local groups = { }      -- by the Gorge's entity id: { ids, leading, wanted, marker, ordered, nextStep }

    -- Said in the middle of the Gorge's screen.
    local function Tell(player, text)

        Server.SendNetworkMessage(player, "SiegeXGroupNote", { text = string.sub(text, 1, 159) }, true)

    end

    local function SendState(player, group)

        local message = { leading = group ~= nil and group.leading == true, count = 0 }
        for slot = 1, kMaxSlots do
            message["id" .. slot] = Entity.invalidId
        end

        for slot, id in ipairs(group and group.ids or { }) do
            if slot <= kMaxSlots then
                message["id" .. slot] = id
                message.count = slot
            end
        end

        Server.SendNetworkMessage(player, "SiegeXGroupState", message, true)

    end

    local function GetMember(id)

        local member = Shared.GetEntity(id)
        if member and (not member.GetIsAlive or member:GetIsAlive()) then
            return member
        end

        return nil

    end

    -- A led structure takes move orders and walks at the group's speed.
    local function SetLed(member, led)

        if led then

            local speed = Number("gorgeGroupSpeed", 3.5)
            member.OnOverrideOrder = function() end
            member.GetMaxSpeed = function() return speed end

            -- The game looks for a way again every tick while it finds none, twice for each structure. A place that
            -- could not be reached is asked for once a second instead.
            local check = not member.sxGroupLed and member.CheckTarget
            if check then

                local failed, again
                member.CheckTarget = function(self, point, ...)

                    local now = Shared.GetTime()
                    if failed and now < again and (failed - point):GetLength() < 0.1 then
                        return false
                    end

                    local found = check(self, point, ...)
                    failed, again = not found and Vector(point) or nil, now + 1
                    return found

                end

            end

            member.sxGroupLed = true

        elseif member.sxGroupLed then

            member.OnOverrideOrder = nil
            member.GetMaxSpeed = nil
            member.CheckTarget = nil
            member.sxGroupLed = nil

            if member.ClearOrders then
                member:ClearOrders()
            end

        end

    end

    -- ---------------------------------------------------------------------------------------
    -- Whips of a group fight off infestation too (gorgeGroupWhipBareRate of their usual rate)
    -- ---------------------------------------------------------------------------------------
    -- A stock whip only roots (and so only strikes) on infestation or once it is mature. A young
    -- (not mature) whip in an attack group roots wherever it stands still; off infestation each
    -- attack it starts keeps the next one back until a full attack time divided by the rate has
    -- passed. On infestation (a cyst's or a hive's), and a mature whip anywhere: the stock whip.

    local function GetIsGroupWhip(entity)

        local id = entity:GetId()
        for _, group in pairs(groups) do
            for _, memberId in ipairs(group.ids) do
                if memberId == id then
                    return true
                end
            end
        end

        return false

    end

    local function GetIsBare(whip)
        return not (whip.GetGameEffectMask and whip:GetGameEffectMask(kGameEffect.OnInfestation))
    end

    local whipHooked = { }      -- the functions put in place here (not wrapped twice)
    local kWhipAttackTime

    local function HookWhips()

        for _, name in ipairs({ "Whip", "GorgeWhip" }) do

            local class = rawget(_G, name)

            local rootState = class and class.UpdateRootState
            if rootState and not whipHooked[rootState] then

                local hooked = function(self, ...)

                    if not GetIsBare(self) or (self.GetIsMature and self:GetIsMature()) or not GetIsGroupWhip(self) then
                        return rootState(self, ...)
                    end

                    local order = self.GetCurrentOrder and self:GetCurrentOrder()
                    local moving = order ~= nil and order:GetType() == kTechId.Move

                    if self.rooted and moving then
                        self:Unroot()
                    elseif not self.rooted and not moving and not (self.GetIsTeleporting and self:GetIsTeleporting()) then
                        self:Root()
                    end

                end

                whipHooked[hooked] = true
                class.UpdateRootState = hooked

            end

            local attacks = class and class.UpdateAttacks
            if attacks and not whipHooked[attacks] then

                local hooked = function(self, ...)

                    if not GetIsBare(self) or (self.GetIsMature and self:GetIsMature()) or not GetIsGroupWhip(self) then
                        return attacks(self, ...)
                    end

                    local couldStart = (self.GetCanStartSlapAttack and self:GetCanStartSlapAttack())
                        or (self.GetCanStartBombardAttack and self:GetCanStartBombardAttack())

                    local result = attacks(self, ...)

                    if couldStart and (self.slapping or self.bombarding) then

                        if not kWhipAttackTime then
                            local length = Shared.GetAnimationLength and Shared.GetAnimationLength(Whip.kModelName, "attack")
                            kWhipAttackTime = (length and length > 0) and length or 1.5
                        end

                        local rate = math.max(0.05, math.min(1, Number("gorgeGroupWhipBareRate", 0.5)))
                        local nextStart = Shared.GetTime() + kWhipAttackTime / rate
                        self.nextSlapStartTime = math.max(self.nextSlapStartTime or 0, nextStart)
                        self.nextBombardStartTime = math.max(self.nextBombardStartTime or 0, nextStart)

                    end

                    return result

                end

                whipHooked[hooked] = true
                class.UpdateAttacks = hooked

            end

        end

    end

    local function Prune(group)

        local left = { }
        for _, id in ipairs(group.ids) do
            if GetMember(id) then
                left[#left + 1] = id
            end
        end

        local changed = #left ~= #group.ids
        group.ids = left
        return changed

    end

    local function StopLeading(player, group, why)

        if not group.leading then
            return
        end

        group.leading = false

        for _, id in ipairs(group.ids) do
            local member = GetMember(id)
            if member then
                SetLed(member, false)
            end
        end

        if player then

            if player.ConfigureRelevancy then
                player:ConfigureRelevancy(Vector(0, 0, 0), 0)
            end

            SendState(player, group)

            if why then
                Tell(player, why)
            end

        end

    end

    -- Won, lost or drawn: nobody leads a group any more (the next thing is the ready room).
    local function GetIsRoundOver()

        local rules = GetGamerules and GetGamerules()
        local state = rules and rules.GetGameState and rules:GetGameState()

        return state ~= nil and (state == kGameState.Team1Won or state == kGameState.Team2Won or state == kGameState.Draw)

    end

    local function GetGorge(client)

        local player = client and client:GetControllingPlayer()
        if player and player:isa("Gorge") and player:GetIsAlive() and kA.gorgeGroup
            and not (SiegeXPractice and SiegeXPractice.inside(player)) then
            return player
        end

        return nil

    end

    -- What it is called in a message. (Not the game's display name: the server has no table of
    -- names, and asking for one there is a script error - which at first stopped every "added"
    -- message, and the news of the group with it, on its way to the Gorge.)
    local kNames = { GorgeWhip = "Whip", GorgeCrag = "Crag", GorgeShift = "Shift", GorgeShade = "Shade" }

    local function Name(entity)
        local className = entity:GetClassName()
        return kNames[className] or className
    end

    local Centre        -- (the middle of the group: below)

    -- ---------------------------------------------------------------------------------------
    -- Attack waypoints (H)
    -- ---------------------------------------------------------------------------------------

    local function SendWaypoints(player, group)

        if not player then
            return
        end

        local points = group and group.waypoints or { }
        local message = { count = math.min(#points, kMaxWaypoints), current = 0, fighting = false, waiting = false }

        for slot = 1, kMaxWaypoints do
            message["p" .. slot] = points[slot] and Vector(points[slot]) or Vector(0, 0, 0)
        end

        if group and group.wpIndex then
            message.current = math.min(group.wpIndex, kMaxWaypoints)
            -- "fighting" only while it has something to fight; "waiting" while there is nothing left
            -- and it waits out the idle time before it goes on.
            message.fighting = group.wpPhase == "fight" and group.wpTargetId ~= nil
            message.waiting = group.wpPhase == "fight" and group.wpTargetId == nil
        end

        Server.SendNetworkMessage(player, "SiegeXGroupWaypoints", message, true)

    end

    local function GetHasWaypoints(group)
        return group ~= nil and group.wpIndex ~= nil and group.waypoints ~= nil and group.waypoints[group.wpIndex] ~= nil
    end

    -- The waypoints are done with (finished, or the Gorge leads the group again): the group stays
    -- where it is.
    local function EndWaypoints(player, group, why)

        local had = GetHasWaypoints(group)

        group.waypoints, group.wpIndex, group.wpPhase = { }, nil, nil
        group.wpOrdered, group.wpTargetId, group.wpIdleSince = nil, nil, nil
        group.wpSkip, group.wpTries, group.wpProgressAt = nil, nil, nil

        if had and not group.leading then
            for _, id in ipairs(group.ids) do
                local member = GetMember(id)
                if member then
                    SetLed(member, false)
                end
            end
        end

        SendWaypoints(player, group)

        if player and why then
            Tell(player, why)
        end

    end

    local function OnGroupKey(player)

        -- (TEH's own Whips root and strike anywhere, and pay for it with health.)
        if Number("gorgeGroupWhipBareRate", 0.5) > 0 and not DropTeamStructureAbility then
            HookWhips()
        end

        local id = player:GetId()
        local group = groups[id]
        if not group then
            group = { ids = { }, leading = false, nextStep = 0, player = player }
            groups[id] = group
        end

        if group.leading then
            StopLeading(player, group, "You let your attack group go. It stays where it is.")
            return
        end

        Prune(group)

        local aimed = GetAimed(player)
        local limit = math.min(kMaxSlots, Number("gorgeGroupMax", 6))

        if aimed then

            local aimedId = aimed:GetId()
            local at
            for index, memberId in ipairs(group.ids) do
                if memberId == aimedId then
                    at = index
                end
            end

            if at then
                table.remove(group.ids, at)
                SetLed(aimed, false)
                Tell(player, string.format("%s taken out of your attack group (%d left).", Name(aimed), #group.ids))
            elseif #group.ids >= limit then
                Tell(player, "Your attack group is full (" .. limit .. ").")
            else
                table.insert(group.ids, aimedId)
                if GetHasWaypoints(group) then
                    SetLed(aimed, true)
                    group.wpOrdered = nil       -- (sent along with the rest at the next step)
                end
                Tell(player, string.format("%s added to your attack group (%d of %d). Look away and press the key again to lead it.", Name(aimed), #group.ids, limit))
            end

            SendState(player, group)
            return

        end

        if #group.ids == 0 then
            Tell(player, "Look at one of your own whips or chambers and press this key to add it to your attack group.")
            SendState(player, group)
            return
        end

        if GetIsRoundOver() then
            SendState(player, group)
            return
        end

        -- Leading it again overrides the waypoints.
        if GetHasWaypoints(group) then
            EndWaypoints(player, group)
        end

        group.leading = true
        group.marker, group.ordered, group.nextStep = nil, nil, 0

        for _, memberId in ipairs(group.ids) do
            SetLed(GetMember(memberId), true)
        end

        SendState(player, group)
        Tell(player, "You lead your attack group: your movement keys move its marker and it walks there; it fights when it stands. The same key lets it go.")

    end

    local function Guarded(what, action)

        local ok, err = pcall(action)
        if not ok then
            Shared.Message("[SiegeX] Gorge attack group (" .. what .. ") failed: " .. tostring(err))
        end

    end

    -- H: an attack waypoint where the Gorge stands (while it leads: where its marker is).
    local function OnWaypointKey(player)

        local id = player:GetId()
        local group = groups[id]
        if group then
            Prune(group)
        end

        if not group or #group.ids == 0 then
            Tell(player, "You have no attack group: look at one of your whips or chambers and press your group assignment key (G, or as set in Options, Mods, SiegeX) to add it.")
            return
        end

        group.waypoints = group.waypoints or { }

        local point
        if group.leading then
            point = group.marker or Centre(group)
            StopLeading(player, group)
        end
        point = point or player:GetOrigin()

        if Pathing and Pathing.GetClosestPoint then
            local onMesh = Pathing.GetClosestPoint(point)
            if onMesh and (onMesh - point):GetLength() < 4 then
                point = onMesh
            end
        end

        if not GetHasWaypoints(group) then
            group.waypoints = { }
            group.wpIndex, group.wpPhase, group.wpOrdered, group.wpSince = 1, "walk", nil, Shared.GetTime()
            group.wpTargetId, group.wpIdleSince = nil, nil
            for _, memberId in ipairs(group.ids) do
                local member = GetMember(memberId)
                if member then
                    SetLed(member, true)
                end
            end
        end

        -- Full: the oldest makes room. Was the group still on its way there or fighting there, it goes on to the next.
        local dropped = false
        while #group.waypoints >= math.max(1, math.min(kMaxWaypoints, Number("gorgeGroupWaypointMax", 3))) do
            table.remove(group.waypoints, 1)
            dropped = true
            if group.wpIndex > 1 then
                group.wpIndex = group.wpIndex - 1
            else
                group.wpPhase, group.wpOrdered, group.wpSince = "walk", nil, Shared.GetTime()
                group.wpTargetId, group.wpIdleSince = nil, nil
            end
        end

        table.insert(group.waypoints, Vector(point))
        group.nextStep = 0

        SendWaypoints(player, group)
        Tell(player, string.format(dropped and "Attack waypoint %d set, the oldest one removed."
            or "Attack waypoint %d set: the group goes there, fights whatever is near, then goes on to the next. The assignment key leads it again.", #group.waypoints))

    end

    Server.HookNetworkMessage("SiegeXGroupKey", function(client, message)

        Guarded("key", function()

            local player = GetGorge(client)
            local now = Shared.GetTime()
            if not player or now < (player.sxGroupKeyAt or 0) then
                return
            end
            player.sxGroupKeyAt = now + 0.15

            if message.key == 1 then
                OnGroupKey(player)
            elseif message.key == 4 then
                OnWaypointKey(player)
            elseif message.key == 5 then

                -- H held: no more waypoints. The group stays together where it is.
                local group = groups[player:GetId()]
                if GetHasWaypoints(group) then
                    EndWaypoints(player, group, "Attack waypoints cleared. Your attack group stays where it is.")
                elseif group and #group.ids > 0 then
                    Tell(player, "There are no attack waypoints to clear.")
                end

            elseif message.key == 3 then

                -- The key held: the group is no more (its structures stay where they are).
                local group = groups[player:GetId()]
                if group and #group.ids > 0 then
                    StopLeading(player, group)
                    EndWaypoints(player, group)
                    group.ids = { }
                    SendState(player, group)
                    Tell(player, "Attack group cleared.")
                else
                    SendState(player, nil)      -- (none here: his screen is told so, whatever it shows)
                end

            else
                local group = groups[player:GetId()]
                if group then
                    StopLeading(player, group, "You let your attack group go. It stays where it is.")
                else
                    SendState(player, nil)      -- (none here: his screen is told so, whatever it shows)
                end
            end

        end)

    end)

    Server.HookNetworkMessage("SiegeXGroupControl", function(client, message)

        local player = GetGorge(client)
        local group = player and groups[player:GetId()]

        if group and group.leading and message.marker then
            group.wanted = Vector(message.marker)
        end

    end)

    Centre = function(group)

        local sum, count = Vector(0, 0, 0), 0
        for _, id in ipairs(group.ids) do
            local member = GetMember(id)
            if member then
                sum = sum + member:GetOrigin()
                count = count + 1
            end
        end

        if count == 0 then
            return nil
        end

        return sum / count

    end

    local function LeadBabblers(player, centre, now)

        if kA.gorgeGroupBabblers == false or not Babbler or not kBabblerMoveType then
            return
        end

        for _, babbler in ipairs(GetEntitiesForTeam("Babbler", player:GetTeamNumber())) do

            if babbler:GetIsAlive() and babbler.GetOwner and babbler:GetOwner() == player then

                -- (Left to themselves they run back to their owner.)
                babbler.freeRoamUntil = now + 3

                if babbler.moveType ~= kBabblerMoveType.Attack
                    and (babbler:GetOrigin() - centre):GetLength() > 3.5 then

                    local angle = math.random() * math.pi * 2
                    local spot = centre + Vector(math.cos(angle) * 1.8, 0.2, math.sin(angle) * 1.8)
                    if babbler.OrderMove then
                        babbler:OrderMove(spot)
                    elseif not babbler:GetIsClinged() and babbler.SetMoveType then      -- TEH's babblers: the loose ones
                        babbler:SetMoveType(kBabblerMoveType.Move, nil, spot)
                    end

                end

            end

        end

    end

    -- Each of the group to its own place round a point, 'radius' out (its places in a ring).
    local function SendGroupTo(group, point, radius)

        local count = #group.ids

        for index, id in ipairs(group.ids) do

            local member = GetMember(id)
            if member and member.GiveOrder then

                local angle = (index - 1) / math.max(1, count) * math.pi * 2
                local spot = point + Vector(math.cos(angle) * radius, 0, math.sin(angle) * radius)

                if Pathing and Pathing.GetClosestPoint then
                    local onMesh = Pathing.GetClosestPoint(spot)
                    if onMesh and (onMesh - spot):GetLength() < 4 then
                        spot = onMesh
                    end
                end

                -- (Its place must not be on the far side of a door the point is in front of.)
                if GetDoorBetween(point, spot) then
                    spot = point
                end

                member:GiveOrder(kTechId.Move, nil, spot, nil, true, true)

            end

        end

    end

    -- These structures walk along their path without touching anything, and the last bit of a path to a place behind a
    -- shut door goes straight through it. So each one is stopped in front of the door.
    local function StopAtDoors(group)

        group.placed = group.placed or { }

        for _, id in ipairs(group.ids) do

            local member = GetMember(id)
            local last = group.placed[id]
            local at = member and member:GetOrigin()

            if at and last and (at - last):GetLength() > 0.02 and (at - last):GetLength() < 3 then

                local step = at - last
                if GetDoorBetween(last, at + step * (0.7 / step:GetLength())) then

                    if GetDoorBetween(last, at) then
                        member:SetOrigin(last)
                        at = last
                    end
                    if member.ClearOrders then
                        member:ClearOrders()
                    end

                end

            end

            group.placed[id] = at and Vector(at) or nil

        end

    end

    -- The nearest marine or marine structure to fight near the group at a waypoint.
    local function GetWaypointTarget(group, centre, waypoint)

        local reach = Number("gorgeGroupWaypointFight", 15)
        local leash = Number("gorgeGroupWaypointLeash", 25)
        local best, bestDistance

        local around = GetEntitiesWithMixinForTeamWithinRange("Live", kTeam1Index, centre, reach)

        -- The one they are after stays one when the way to it leads them further off for a while. Let go each time, they
        -- turned back to the waypoint, saw it again and set out again, without end.
        local current = group.wpTargetId and Shared.GetEntity(group.wpTargetId)
        if current and current.GetTeamNumber and current:GetTeamNumber() == kTeam1Index and HasMixin(current, "Live")
            and (current:GetOrigin() - centre):GetLength() > reach then
            around[#around + 1] = current
        end

        for _, enemy in ipairs(around) do

            -- Not a destroyed power node (it stays in the world, dead, until welded back up), nor
            -- anything that can't be hurt, nor one the group already gave up on (out of reach).
            local fit = enemy:GetIsAlive() and not enemy:isa("Commander")
                and not (group.wpSkip and group.wpSkip[enemy:GetId()])
                and (not enemy.GetCanTakeDamage or enemy:GetCanTakeDamage())
                and enemy:GetHealth() > 0
                and not (enemy.GetIsGhostStructure and enemy:GetIsGhostStructure())
                and not (enemy:isa("PowerPoint") and not (enemy.GetIsSocketed and enemy:GetIsSocketed()))
                and not (enemy:isa("PowerPoint") and enemy.GetPowerState and enemy:GetPowerState() == PowerPoint.kPowerState.destroyed)
                and (enemy:isa("Player") or HasMixin(enemy, "Construct"))
                and (enemy:GetOrigin() - waypoint):GetLength() <= leash

            if fit then
                local distance = (enemy:GetOrigin() - centre):GetLength()
                if not bestDistance or distance < bestDistance then
                    -- (Not one behind a shut door. The door itself can be one.)
                    local door = GetDoorBetween(centre, enemy:GetOrigin())
                    if not door or door == enemy then
                        best, bestDistance = enemy, distance
                    end
                end
            end

        end

        return best

    end

    -- Seconds the group has been after this target without getting anywhere: neither nearer to it by a metre than ever
    -- before, nor has it lost any health. Kept for each target of a waypoint, also when it is lost from sight in between.
    local function GetInVain(group, target, nearest, now)

        group.wpTries = group.wpTries or { }
        local id = target:GetId()
        local try = group.wpTries[id]
        local health = target:GetHealth() + (target.GetArmor and target:GetArmor() or 0)

        if not try then
            try = { spent = 0, last = now, best = nearest, health = health }
            group.wpTries[id] = try
            group.wpProgressAt = group.wpProgressAt or now
        end

        local gap = now - try.last
        try.last = now
        try.spent = try.spent + (gap >= 0 and gap < 8 and gap or 0)

        if nearest < try.best - 1 or health < try.health - 0.5 then
            try.spent = 0
            try.best = math.min(try.best, nearest)
            group.wpProgressAt = now
        end
        try.health = health

        return try.spent

    end

    -- On to the next waypoint, or done.
    local function GoOn(player, group, why)

        if group.waypoints[group.wpIndex + 1] then
            group.wpIndex = group.wpIndex + 1
            group.wpPhase, group.wpOrdered, group.wpIdleSince, group.wpTargetId = "walk", nil, nil, nil
            SendWaypoints(player, group)
            Tell(player, string.format("Attack group: %son to waypoint %d of %d.", why or "", group.wpIndex, #group.waypoints))
        else
            EndWaypoints(player, group, "Your attack group has done its last waypoint and stays there.")
        end

    end

    local function StepWaypoints(player, group, now)

        if Prune(group) then
            SendState(player, group)
        end

        local centre = Centre(group)
        if not centre then
            EndWaypoints(player, group, "Your attack group is gone.")
            return
        end

        local waypoint = group.waypoints[group.wpIndex]

        if group.wpPhase == "walk" then

            if not group.wpOrdered then
                group.wpOrdered = true
                group.wpSince = now
                SendGroupTo(group, waypoint, GetSpread(#group.ids))
            end

            local there = Vector(centre.x - waypoint.x, 0, centre.z - waypoint.z):GetLength() <= Number("gorgeGroupWaypointArrive", 3) + GetSpread(#group.ids) * 0.5
                and math.abs(centre.y - waypoint.y) < 4

            if there or now - (group.wpSince or now) >= Number("gorgeGroupWaypointStuck", 25) then
                group.wpPhase, group.wpTargetId, group.wpIdleSince = "fight", nil, nil
                group.wpSkip, group.wpTries, group.wpProgressAt = { }, { }, now
                SendWaypoints(player, group)
            end

        else

            local target = GetWaypointTarget(group, centre, waypoint)

            if target then

                group.wpIdleSince = nil

                -- How close the nearest of the group is to it.
                local nearest
                for _, id in ipairs(group.ids) do
                    local member = GetMember(id)
                    if member then
                        local distance = (member:GetOrigin() - target:GetOrigin()):GetLength()
                        nearest = nearest and math.min(nearest, distance) or distance
                    end
                end

                local isNew = group.wpTargetId ~= target:GetId()
                if isNew then
                    group.wpTargetId = target:GetId()
                    SendWaypoints(player, group)
                    if not (group.wpTries and group.wpTries[target:GetId()]) then
                        Shared.Message(string.format("[SiegeX] Gorge attack group: waypoint %d fights %s %.1f m away.",
                            group.wpIndex, target:GetClassName(), nearest or -1))
                    end
                end

                -- They get nowhere with it (up a ledge, behind a wall, no way there): given up for this waypoint. With
                -- nothing else to fight there, or after twice that time in all, the group goes on at once.
                local limit = Number("gorgeGroupWaypointGiveUp", 15)
                if GetInVain(group, target, nearest or 1000, now) >= limit then

                    group.wpSkip = group.wpSkip or { }
                    group.wpSkip[target:GetId()] = true
                    Shared.Message(string.format("[SiegeX] Gorge attack group: waypoint %d gives up on %s (out of reach).",
                        group.wpIndex, target:GetClassName()))
                    group.wpTargetId = nil
                    if now - (group.wpProgressAt or now) >= limit * 2 or not GetWaypointTarget(group, centre, waypoint) then
                        GoOn(player, group, "cannot get at what is there, ")
                    else
                        SendGroupTo(group, waypoint, GetSpread(#group.ids))
                        SendWaypoints(player, group)
                    end

                -- Sent at it when it is another one, or none of the group is within reach of it any
                -- more (a whip strikes only when it stands, so they are not sent on while one is close
                -- enough).
                elseif isNew or not nearest or nearest > 5 then
                    SendGroupTo(group, target:GetOrigin(), math.max(2.5, GetSpread(#group.ids)))
                end

            else

                -- What it fought is gone: back to their places round the waypoint (not left trying
                -- to stand where the target was), and the wait before going on starts.
                if group.wpTargetId then
                    group.wpTargetId = nil
                    SendGroupTo(group, waypoint, GetSpread(#group.ids))
                    SendWaypoints(player, group)
                end

                group.wpIdleSince = group.wpIdleSince or now

                if now - group.wpIdleSince >= Number("gorgeGroupWaypointIdle", 8) then

                    GoOn(player, group)

                end

            end

        end

        LeadBabblers(player, centre, now)

    end

    local function Step(player, group, now)

        if Prune(group) then
            SendState(player, group)
        end

        local centre = Centre(group)
        if not centre then
            StopLeading(player, group, "Your attack group is gone.")
            return
        end

        -- The server sends the Gorge what is round its group, not round itself.
        if player.ConfigureRelevancy then
            player:ConfigureRelevancy(centre - player:GetOrigin(), 0)
        end

        -- The marker, as the Gorge's machine has it, if that is a place it may be.
        local wanted = group.wanted
        group.wanted = nil

        if wanted and (wanted - centre):GetLength() <= Number("gorgeGroupLead", 12) + 5
            and (wanted - player:GetOrigin()):GetLength() <= Number("gorgeGroupRange", 70) + 5
            and not GetDoorBetween(group.marker or centre, wanted) then
            group.marker = wanted
        end

        -- The group is sent to the marker whenever it has moved since they were last sent.
        local marker = group.marker
        if marker and (not group.ordered or (marker - group.ordered):GetLength() > 0.6) then

            group.ordered = Vector(marker)

            SendGroupTo(group, marker, GetSpread(#group.ids))

        end

        LeadBabblers(player, centre, now)

    end

    -- Tells a Gorge what of its own it looks at. Its own machine does not know whose a structure is.
    local aims = setmetatable({ }, { __mode = "k" })
    local nextAim = 0

    local function SendAims()

        for _, gorge in ipairs(GetEntitiesForTeam("Gorge", kTeam2Index)) do

            local client = Server.GetOwner(gorge)
            if client and not client:GetIsVirtual() then

                local group = groups[gorge:GetId()]
                local aimed = GetGorge(client) == gorge and not (group and group.leading) and GetAimed(gorge)
                local id = aimed and aimed:GetId() or Entity.invalidId

                if (aims[client] or Entity.invalidId) ~= id then
                    aims[client] = id
                    Server.SendNetworkMessage(gorge, "SiegeXGroupAim", { id = id }, true)
                end

            end

        end

    end

    local toldAt = 0
    local function Failed(err)

        local now = Shared.GetTime()
        if now >= toldAt then
            toldAt = now + 30
            Shared.Message("[SiegeX] Gorge attack group failed: " .. tostring(err))
        end

    end

    Event.Hook("UpdateServer", function()

        local now = Shared.GetTime()

        if now >= nextAim then
            nextAim = now + 0.2
            local ok, err = pcall(SendAims)
            if not ok then
                nextAim = now + 5
                Failed(err)
            end
        end

        for id, group in pairs(groups) do

            local ok, err = pcall(function()

                local player = Shared.GetEntity(id)
                player = player and player:isa("Gorge") and player or nil

                if not player or player ~= group.player or GetGorge(Server.GetOwner(player)) ~= player then

                    -- Dead, evolved, gone, in pre-combat or switched off: the group is nobody's.
                    if player ~= group.player then player = nil end
                    StopLeading(player, group)
                    EndWaypoints(player, group)
                    group.ids = { }
                    if player then
                        SendState(player, group)
                    end
                    groups[id] = nil
                    return

                end

                if group.leading and GetIsRoundOver() then
                    StopLeading(player, group)
                end

                if (group.leading or GetHasWaypoints(group)) then
                    if now >= (group.nextDoorCheck or 0) then
                        group.nextDoorCheck = now + 0.1
                        StopAtDoors(group)
                    end
                else
                    group.placed = nil
                end

                if group.leading and now >= group.nextStep then

                    group.nextStep = now + 0.4
                    Step(player, group, now)

                elseif GetHasWaypoints(group) and now >= group.nextStep then

                    group.nextStep = now + 0.4
                    StepWaypoints(player, group, now)

                end

            end)

            if not ok then

                -- Only this group ends. Its structures take orders as before.
                groups[id] = nil
                for _, memberId in ipairs(group.ids) do
                    pcall(function() SetLed(GetMember(memberId), false) end)
                end
                pcall(function()
                    group.player:ConfigureRelevancy(Vector(0, 0, 0), 0)
                    group.leading, group.ids, group.waypoints, group.wpIndex = false, { }, { }, nil
                    SendState(group.player, group)
                    SendWaypoints(group.player, group)
                end)
                Failed(err)

            end

        end

    end)

end

if Client then

    -- What the screen shows (siegex/gorge/GUISiegeXGorgeGroup.lua reads it).
    SiegeXGorgeGroup = SiegeXGorgeGroup or { }

    local ids = { }
    local leading = false
    local centre                -- where the group is, eased
    local marker                -- where the Gorge has put its marker (while it leads)
    local focus                 -- what the picture looks at: the marker, eased
    local keyWasDown = true
    local keyDownAt, keyHeldDone
    local wishSide, wishForward, wishYaw = 0, 0, 0     -- what the movement keys ask of the marker
    local nextSend = 0
    local rings = { }           -- the rings on the ground: [1] the marker's, then one for each of the group
    local nextLook = 0
    local hidView = false
    local screen
    local leadFrom = 0
    local gorgeId               -- the Gorge all of this belongs to

    Client.HookNetworkMessage("SiegeXGroupState", function(message)

        ids = { }
        for slot = 1, math.min(message.count or 0, kMaxSlots) do
            ids[#ids + 1] = message["id" .. slot]
        end

        if message.leading and not leading then
            leadFrom = Shared.GetTime()
            marker, focus = nil, nil
        end

        leading = message.leading == true

    end)

    local waypoints = { }       -- the attack waypoints, from the server
    local waypointCurrent = 0
    local waypointDownAt, waypointHeldDone      -- H

    Client.HookNetworkMessage("SiegeXGroupWaypoints", function(message)

        waypoints = { }
        for slot = 1, math.min(message.count or 0, kMaxWaypoints) do
            waypoints[slot] = Vector(message["p" .. slot])
        end
        waypointCurrent = message.current or 0
        SiegeXGorgeGroup.waypointCount = #waypoints
        SiegeXGorgeGroup.waypointCurrent = waypointCurrent
        SiegeXGorgeGroup.waypointFighting = message.fighting == true
        SiegeXGorgeGroup.waypointWaiting = message.waiting == true

    end)

    -- The waypoint key, from siegex/gorge/GUISiegeXGorgeGroup.lua (which gets the keys): an attack waypoint. True when
    -- the key was taken.
    function SiegeXGorgeGroupWaypointKey(down)

        -- Coming up again: a tap sets one. (Held long enough: ReadKey has cleared them.)
        if not down then
            local tapped = waypointDownAt ~= nil and not waypointHeldDone and #ids > 0
            local used = waypointDownAt ~= nil
            waypointDownAt = nil
            if tapped then
                Client.SendNetworkMessage("SiegeXGroupKey", { key = 4 }, true)
            end
            return used
        end

        local player = Client.GetLocalPlayer()
        if not player or not player:isa("Gorge") or not player:GetIsAlive() or #ids == 0 then
            return false
        end

        if (ChatUI_EnteringChatMessage and ChatUI_EnteringChatMessage())
            or (MainMenu_GetIsOpened and MainMenu_GetIsOpened())
            or (player.GetBuyMenuIsDisplaying and player:GetBuyMenuIsDisplaying()) then
            return false
        end

        if not waypointDownAt then
            waypointDownAt, waypointHeldDone = Shared.GetTime(), false
        end
        return true

    end

    local aimedId = Entity.invalidId
    Client.HookNetworkMessage("SiegeXGroupAim", function(message)
        aimedId = message.id
    end)

    Client.HookNetworkMessage("SiegeXGroupNote", function(message)
        SiegeXGorgeGroup.note = message.text
        SiegeXGorgeGroup.noteUntil = Shared.GetTime() + 4
    end)

    local function GetLocalGorge()

        -- (Not in the ready room: a Gorge stays one there when the round is over.)
        local player = Client.GetLocalPlayer()
        if player and player:isa("Gorge") and player:GetIsAlive() and player:GetTeamNumber() ~= kTeamReadyRoom then
            return player
        end

        return nil

    end

    local function GetIsLeading()
        return leading and GetLocalGorge() ~= nil
    end

    local function ShowViewModel(player, show)

        local viewModel = player and player.GetViewModelEntity and player:GetViewModelEntity()
        if viewModel and viewModel.SetIsVisible then
            viewModel:SetIsVisible(show)
        end

    end

    -- A ring on the ground (the commander's selection ring, as a decal), or none.
    local function SetRing(index, at, radius)

        local ring = rings[index]

        if not at then
            if ring then
                ring:SetExtents(Vector(0, 0, 0))
            end
            return
        end

        if not ring then

            ring = Client.CreateRenderDecal()
            ring.material = Client.CreateRenderMaterial()
            ring.material:SetMaterial(Commander.kAlienCircleDecalName)
            ring:SetMaterial(ring.material)
            rings[index] = ring

        end

        ring:SetCoords(Coords.GetTranslation(at))
        ring:SetExtents(Vector(1, 1, 1) * radius)

    end

    -- The floor under a point, or nil.
    local function Floor(point)

        local trace = Shared.TraceRay(point + Vector(0, 1.2, 0), point - Vector(0, 6, 0), CollisionRep.Move, PhysicsMask.Movement, EntityFilterAll())
        if trace.fraction < 1 then
            return trace.endPoint
        end

        return nil

    end

    -- The marker goes where the movement keys say, at the pace the group walks at (it cannot be
    -- run ahead of them): not through a wall, not off the floor, not too far from the group or
    -- the Gorge.
    local function MoveMarker(player, passed)

        -- The movement keys, read from the keyboard itself (as the group key is), and the way
        -- the Gorge looks; what the last move carried is the fallback.
        local side, forward, yaw = wishSide, wishForward, wishYaw

        if Input_GetIsBindingDown then

            local function Down(name)
                return Input_GetIsBindingDown(name) == true and 1 or 0
            end

            side = Down("MoveLeft") - Down("MoveRight")
            forward = Down("MoveForward") - Down("MoveBackward")

            local angles = player.GetViewAngles and player:GetViewAngles()
            if angles then
                yaw = angles.yaw
            end

        end

        local wish = Vector(side, 0, forward)
        if not marker or not centre or passed <= 0 or wish:GetLength() < 0.2 then
            return
        end

        local direction = Angles(0, yaw, 0):GetCoords():TransformVector(wish)
        direction.y = 0

        if direction:GetLength() < 0.01 then
            return
        end

        direction:Normalize()

        local to = marker + direction * (Number("gorgeGroupSpeed", 3.5) * passed)

        local wall = Shared.TraceRay(marker + Vector(0, 0.6, 0), to + Vector(0, 0.6, 0) + direction * 0.4, CollisionRep.Move, PhysicsMask.Movement, EntityFilterAll())
        local floor = wall.fraction >= 1 and not GetDoorBetween(marker, to + direction * 0.8) and Floor(to)

        if floor
            and ((floor - centre):GetLength() <= Number("gorgeGroupLead", 12) or (floor - centre):GetLength() < (marker - centre):GetLength())
            and ((floor - player:GetOrigin()):GetLength() <= Number("gorgeGroupRange", 70) or (floor - player:GetOrigin()):GetLength() < (marker - player:GetOrigin()):GetLength()) then
            marker = floor
        end

    end

    -- The group key, read from the keyboard itself: one press, one message.
    local function ReadKey(player)

        -- A tap (acted on when the key comes up) is the group key; held for gorgeGroupClearHold
        -- seconds it clears the group.
        local down = Input_GetIsBindingDown ~= nil and Input_GetIsBindingDown("SiegeXGroupAssign") == true
        local now = Shared.GetTime()

        local usable = player and not (ChatUI_EnteringChatMessage and ChatUI_EnteringChatMessage()) and not (MainMenu_GetIsOpened and MainMenu_GetIsOpened())
            and not (player.GetBuyMenuIsDisplaying and player:GetBuyMenuIsDisplaying())

        if down and not keyWasDown then
            keyDownAt, keyHeldDone = now, false
        end

        if not usable or #ids == 0 then
            waypointDownAt = nil
        elseif waypointDownAt and not waypointHeldDone and now - waypointDownAt >= Number("gorgeGroupClearHold", 0.7) then
            waypointHeldDone = true
            Client.SendNetworkMessage("SiegeXGroupKey", { key = 5 }, true)
        end

        if down and usable and keyDownAt and not keyHeldDone and #ids > 0
            and now - keyDownAt >= Number("gorgeGroupClearHold", 0.7) then
            keyHeldDone = true
            Client.SendNetworkMessage("SiegeXGroupKey", { key = 3 }, true)
        end

        if not down and keyWasDown and keyDownAt and not keyHeldDone and usable then
            Client.SendNetworkMessage("SiegeXGroupKey", { key = leading and 2 or 1 }, true)
        end

        if not down then
            keyDownAt = nil
        end

        keyWasDown = down

    end

    local told = false

    Event.Hook("UpdateClient", function(deltaTime)

        local ok, err = pcall(function()

            local player = GetLocalGorge()
            local now = Shared.GetTime()

            -- (Another Gorge than before, as after the ready room or pre-combat, has no group: the
            -- server has let the old one's go and has nobody to tell.)
            local id = player and player:GetId() or nil
            local another = gorgeId ~= nil and id ~= gorgeId
            gorgeId = id

            if not player or another then
                ids, leading, centre, marker, focus = { }, false, nil, nil, nil
                waypoints, waypointCurrent, aimedId = { }, 0, Entity.invalidId
                SiegeXGorgeGroup.waypointCount = 0
            end

            ReadKey(player)

            -- Where the group is: the middle of those of it this machine knows of.
            local sum, count = Vector(0, 0, 0), 0
            for _, id in ipairs(ids) do
                local member = Shared.GetEntity(id)
                if member and (not member.GetIsAlive or member:GetIsAlive()) then
                    sum = sum + member:GetOrigin()
                    count = count + 1
                end
            end

            if count > 0 then
                local at = sum / count
                if centre and (at - centre):GetLength() < 8 then
                    centre = centre + (at - centre) * math.min(1, (deltaTime or 0.02) * 6)
                else
                    centre = at
                end
            end

            -- While it leads: the marker starts where the group is, and the picture follows it.
            local leadingNow = GetIsLeading()

            if leadingNow and centre then

                if not marker then
                    marker = Floor(centre) or Vector(centre)
                end

                if focus and (marker - focus):GetLength() < 10 then
                    focus = focus + (marker - focus) * math.min(1, (deltaTime or 0.02) * 8)
                else
                    focus = Vector(marker)
                end

                MoveMarker(player, Clamp(deltaTime or 0, 0, 0.1))

                if now >= nextSend then
                    nextSend = now + 0.1
                    Client.SendNetworkMessage("SiegeXGroupControl", { marker = marker }, false)
                end

            elseif not leadingNow then
                marker, focus = nil, nil
                wishSide, wishForward = 0, 0
            end

            -- The rings: the marker's, as wide as the group will stand round it, and a small
            -- one under each of the group.
            SetRing(1, leadingNow and marker and (marker + Vector(0, 0.1, 0)) or nil, GetSpread(#ids) + 1.2)

            for slot = 1, kMaxSlots do

                local member = player and ids[slot] and Shared.GetEntity(ids[slot])
                local alive = member and (not member.GetIsAlive or member:GetIsAlive())

                SetRing(slot + 1, alive and (member:GetOrigin() + Vector(0, 0.1, 0)) or nil, 0.9)

            end

            -- The attack waypoints still to come: a small ring at each (the one it is on a
            -- little larger).
            for slot = 1, kMaxWaypoints do

                local point = player and waypoints[slot]
                local ahead = point and slot >= waypointCurrent and waypointCurrent > 0

                SetRing(kMaxSlots + 1 + slot, ahead and (point + Vector(0, 0.1, 0)) or nil, slot == waypointCurrent and 1.6 or 1.1)

            end

            local state = SiegeXGorgeGroup
            state.leading = GetIsLeading()
            state.count = #ids
            state.ids = ids
            state.limit = math.min(kMaxSlots, Number("gorgeGroupMax", 6))

            if player and centre then
                state.distance = (centre - player:GetOrigin()):GetLength()
            end

            if player and now >= nextLook then

                nextLook = now + 0.15

                local aimed = not state.leading and aimedId ~= Entity.invalidId and Shared.GetEntity(aimedId)
                state.aimedName = nil
                state.aimedIn = false

                if aimed then

                    state.aimedName = (GetDisplayName and GetDisplayName(aimed)) or aimed:GetClassName()

                    for _, id in ipairs(ids) do
                        state.aimedIn = state.aimedIn or id == aimedId
                    end

                end

            elseif not player then
                state.aimedName = nil
            end

            if (state.leading or state.count > 0 or state.aimedName or state.note) and not screen then
                screen = GetGUIManager():CreateGUIScriptSingle("siegex/gorge/GUISiegeXGorgeGroup")
            end

            if state.leading then
                ShowViewModel(player, false)
                hidView = true
            elseif hidView then
                ShowViewModel(player, true)
                hidView = false
            end

        end)

        if not ok and not told then
            told = true
            Shared.Message("[SiegeX] Gorge attack group (client) failed: " .. tostring(err))
        end

    end)

    -- The movement keys, while it leads: they move the marker, not the Gorge.
    local function HandleInput(player, input)

        if not player:GetIsAlive() or not GetIsLeading() then
            return
        end

        -- (The marker itself is moved once a frame, in UpdateClient: a move has no length of
        -- time yet at this point.)
        wishSide, wishForward, wishYaw = input.move.x, input.move.z, input.yaw

        -- The Gorge itself does nothing meanwhile.
        input.move = Vector(0, 0, 0)
        input.commands = 0

    end

    local stockInput = Gorge.OverrideInput
    local inside = false

    function Gorge:OverrideInput(input)

        if not inside then

            inside = true
            local ok, err = pcall(HandleInput, self, input)
            inside = false

            if not ok then
                Shared.Message("[SiegeX] Gorge attack group (input) failed: " .. tostring(err))
            end

        end

        return stockInput and stockInput(self, input) or input

    end

    -- The camera: behind and above the marker, looking the way the Gorge looks.
    local stockCamera = Gorge.PlayerCameraCoordsAdjustment

    function Gorge:PlayerCameraCoordsAdjustment(cameraCoords)

        if stockCamera then
            cameraCoords = stockCamera(self, cameraCoords)
        end

        if self == Client.GetLocalPlayer() and GetIsLeading() and (focus or centre) then

            local view = cameraCoords.zAxis
            local back = Number("gorgeGroupCameraBack", 6)
            local up = Number("gorgeGroupCameraUp", 2.2)

            -- (Pulled out over the first third of a second.)
            local pull = Clamp((Shared.GetTime() - leadFrom) / 0.35, 0, 1)
            pull = pull * (2 - pull)

            local at = (focus or centre) + Vector(0, 1.2, 0)
            local eye = at - view * (back * pull) + Vector(0, up * pull, 0)

            -- (A shut door stops the picture too, or it would show what is behind it.)
            local trace = Shared.TraceRay(at, eye, CollisionRep.Move, PhysicsMask.Movement, IgnoreAllButDoors)
            if trace.fraction < 1 then
                eye = at + (eye - at) * math.max(0, trace.fraction - 0.1)
            end

            cameraCoords.origin = eye

            -- (For the health shown of what this picture looks at: siegex/gorge/GUISiegeXGorgeGroup.lua.)
            SiegeXGorgeGroup.cameraEye = eye
            SiegeXGorgeGroup.cameraView = view

        end

        return cameraCoords

    end

    -- Its own body is drawn to it meanwhile: it looks at the world from elsewhere.
    local stockDrawWorld = Gorge.GetDrawWorld

    function Gorge:GetDrawWorld(isLocal)

        if self == Client.GetLocalPlayer() and GetIsLeading() then
            return true
        end

        return stockDrawWorld and stockDrawWorld(self, isLocal)

    end

end
