-- Gorge bots that Siege.lua sends to a hive under fire: go there and spray it until it is well again.
-- The game's own Gorge heals only what lies within 10 m of it, the nearest first, and one Gorge a target. This is one
-- more action in its list; which bot heals which hive is up to Siege.lua (A.healHive).
-- And hives near a Gorge that are unbuilt or hurt, at any time. The game's Gorge sprays from 3.35 m of the hive's middle
-- only. On sg_cave the hives hang over pits, the nearest floor is 4 m from the middle, and it stood there and waited.
if not Server or type(kGorgeBrainActions) ~= "table" or type(HandleAlienTunnelMove) ~= "function" then return end

local kWeight = 2100        -- over all the Gorge does by itself, TEH's builder (2000) too
local kReach = 5            -- metres from the eye to the hive's middle; the spray heals what has its middle within 6

local function heal(move, bot, brain, gorge, action)
    local hive = action.hive
    local eye = gorge:GetEyePos()
    local motion = bot:GetMotion()

    if (eye - hive:GetOrigin()):GetLength() >= kReach or not bot:GetBotCanSeeTarget(hive) then
        local wait, _, target = HandleAlienTunnelMove(eye, hive:GetOrigin(), bot, brain, move)
        if not wait then
            motion:SetDesiredViewTarget(nil)
            motion:SetDesiredMoveTarget(target)
        end
        return
    end

    brain.teamBrain:UnassignBot(bot)
    motion:SetDesiredMoveTarget(nil)
    motion:SetDesiredViewTarget(hive:GetOrigin())
    if SpitSpray and gorge.SetActiveWeapon then gorge:SetActiveWeapon(SpitSpray.kMapName, true) end
    move.commands = AddMoveCommand(move.commands, Move.SecondaryAttack)
end

local kBuildRange = 40      -- an unbuilt hive this near is built first ...
local kBuilders = 2         -- ... by so many Gorge bots, the nearest
local kHealRange = 14       -- a hurt one this near, as TEH's builder

local function free(bot, gorge)
    if TEHBotHasHumanOrder and TEHBotHasHumanOrder(bot) then return false end
    if gorge.GetIsInCombat and gorge:GetIsInCombat() or gorge:GetHealthScalar() < 0.5 then return false end
    for _, marine in ipairs(GetEntitiesForTeamWithinRange("Player", GetEnemyTeamNumber(gorge:GetTeamNumber()), gorge:GetOrigin(), 15)) do
        if marine:GetIsAlive() and not marine:isa("Commander") then return false end
    end
    return true
end
local function needy(bot, gorge)
    if kSiegeConfig.botHiveBuild == false or not gorge:GetIsAlive() then return end
    if SiegeXPractice and SiegeXPractice.inside(gorge) then return end
    local now, last = Shared.GetTime(), bot.sxNeedyHive
    if last and now >= last.at and now - last.at < 0.5 then
        local hive = last.id and Shared.GetEntity(last.id)
        return hive and hive:isa("Hive") and hive:GetIsAlive() and hive or nil
    end
    local team, origin = gorge:GetTeamNumber(), gorge:GetOrigin()
    local best, bestScore
    for _, hive in ipairs(GetEntitiesForTeam("Hive", team)) do
        local distance = (hive:GetOrigin() - origin):GetLength()
        local building = hive:GetIsAlive() and not hive:GetIsBuilt()
        if building and distance <= kBuildRange or hive:GetIsAlive() and not building and distance <= kHealRange and hive:GetHealthScalar() < 0.95 then
            local nearer = 0
            for _, other in ipairs(GetEntitiesForTeam("Gorge", team)) do
                if other ~= gorge and other:GetIsAlive() and other:GetIsVirtual() and (hive:GetOrigin() - other:GetOrigin()):GetLength() < distance then nearer = nearer + 1 end
            end
            local score = distance - (building and 100 or 0)
            if nearer < kBuilders and (not best or score < bestScore) then best, bestScore = hive, score end
        end
    end
    if best and not free(bot, gorge) then best = nil end
    bot.sxNeedyHive = { at = now, id = best and best:GetId() }
    return best
end

table.insert(kGorgeBrainActions, function(bot, brain, gorge)
    local aliens = rawget(_G, "SiegeXAlienBots")
    local hive = not gorge.isHallucination and (aliens and aliens.healHive and aliens.healHive(bot) or needy(bot, gorge))
    if not hive then return kNilAction end
    return { name = "siegex_heal_hive", weight = kWeight, fastUpdate = true, hive = hive, perform = heal }
end)
