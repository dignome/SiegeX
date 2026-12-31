-- What alien bots attack when they push for the Command Station. TEH sends them to its origin. When it stands on a
-- raised floor that is built shut, the way ends straight under it, and an Onos within 4 m stops there and gores the
-- ceiling (sg_supersiege9001, 2026-12-25). Then the nearest marine structure that can be walked to is the target.
local F = SiegeXFieldBots
if not Server or not F.canReach or kSiegeConfig.botPushTarget == false then return end

local kNear = 40            -- metres from the Command Station; further off the walk there is all that counts
local kKeep = 4
local kStay = 3             -- seconds after its last blow could land that the Command Station stays the target
local kTries = 16           -- nearest structures looked at; answers are kept, so this is spread over some calls
local chosen = {}           -- Command Station and corner of the map -> answer, shared by all aliens there

local function choose(player, station)
    local origin, goal, now = player:GetOrigin(), station:GetOrigin(), Shared.GetTime()
    if (origin - goal):GetLengthXZ() > kNear then return station end
    -- One that stands at it and strikes it is there, whatever the walk says: shoved to a spot off the walkable floor
    -- beside the station an Onos was sent on to an Infantry Portal (sg_bumrush, 2026-12-30).
    local met = player.sxInReach
    if met and met.id == station:GetId() and now >= met.at and now - met.at < kStay then return station end
    -- A Lerk that sees it can fly there, walk or no walk.
    if player:isa("Lerk") then
        local trace = Shared.TraceRay(player:GetEyePos(), station:GetEngagementPoint(), CollisionRep.Damage, PhysicsMask.Bullets, EntityFilterOne(player))
        if trace.entity == station or trace.fraction == 1 then return station end
    end
    local key = string.format("%d:%d/%d/%d", station:GetId(), math.floor(origin.x / 4), math.floor(origin.y / 2), math.floor(origin.z / 4))
    local last = chosen[key]
    if last and now >= last.at and now - last.at < kKeep then
        local ent = Shared.GetEntity(last.id)
        if ent and ent.GetIsAlive and ent:GetIsAlive() then return ent end
    end
    local open = F.canReach(player, origin, goal)
    if open == nil then return station end
    local target = station
    if not open then
        local others = {}
        for _, ent in ipairs(GetEntitiesWithMixinForTeamWithinRange("Construct", kTeam1Index, origin, kNear)) do
            if ent ~= station and ent:GetIsAlive() and not ent:isa("PowerPoint") and not ent:isa("MAC") and not ent:isa("ARC")
                and not (SiegeXPractice and SiegeXPractice.inside(ent)) then
                others[#others + 1] = { ent = ent, d = (ent:GetOrigin() - origin):GetLength() + math.abs(ent:GetOrigin().y - origin.y) * 5 }
            end
        end
        table.sort(others, function(a, b) return a.d < b.d end)
        for i = 1, math.min(kTries, #others) do
            local way = F.canReach(player, origin, others[i].ent:GetOrigin(), 4)
            if way then target = others[i].ent break end
            if way == nil then return station end
        end
        if target ~= station and not (last and last.id == target:GetId()) then
            local o = target:GetOrigin()
            F.note(string.format("aliens: %s cannot get up to the Command Station; it goes for the %s at %.1f %.1f %.1f",
                player:GetName(), target:GetClassName(), o.x, o.y, o.z))
        end
    end
    if now - (chosen.purged or -100) > 30 or now < (chosen.purged or 0) then chosen = { purged = now } end
    chosen[key] = { at = now, id = target:GetId() }
    return target
end

local function wrap(list)
    if type(list) ~= "table" or list.sxPush then return end
    list.sxPush = true
    for i, evaluate in ipairs(list) do
        list[i] = function(bot, brain, player, ...)
            local action = evaluate(bot, brain, player, ...)
            if type(action) == "table" and action.name == "SiegePush" and action.perform and action.target and not action.sxPush then
                action.sxPush = true
                local perform, station = action.perform, action.target
                action.perform = function(move, b, br, p, act, ...)
                    if act and F.alien(p) and station:GetIsAlive() then
                        act.target = choose(p, station)
                        p.sxPushAt = Shared.GetTime()
                    end
                    return perform(move, b, br, p, act, ...)
                end
            end
            return action
        end
    end
end
for _, name in ipairs({ "Onos", "Lerk", "Fade", "Skulk", "Gorge", "Vokex", "Prowler" }) do
    wrap(rawget(_G, "k" .. name .. "BrainObjectives"))
    wrap(rawget(_G, "k" .. name .. "BrainActions"))
end
