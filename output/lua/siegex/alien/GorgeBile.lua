-- Gorge bots bile the marines' buildings (loaded after bots/GorgeBrain_Data.lua).
--
-- TEH's Gorge does it only when TechTree:GetHasTech(BileBomb) says so. In TEH Bile Bomb comes with the third biomass and
-- is no longer researched, and for such a tech that function is true only if a building of that kind stands: never. So no
-- Gorge bot ever threw one; it spat at the Command Station (sg_siege2k4, 2026-12-29).
-- Here one more action in its list. It asks whether the Gorge has the weapon in its hands, which is what counts.
-- In range and in sight it comes before healing and building, but not while a marine is on it, a hurt teammate stands by,
-- its own health is low or a hive has to be healed (HiveHealers.lua, 2100).
if not Server or not kGorgeBrainActions or kSiegeConfig.botGorgeBile == false then return end

local kWeight = 2050        -- over TEH's builder (2000)
local kWalk = 4.7           -- the weight on the way there: as TEH's own bombardment
local kSearch = 25          -- metres; buildings the aliens know of this near are gone for
local kFire, kStand = 11, 9 -- metres: throws from here on, and goes no nearer than that
local kMarine, kMate = 8, 8
local kLook = 0.5
-- Metres added to the distance when choosing: less is wanted more.
local kMore = { CommandStation = -3, Sentry = -5, ARC = -8, PowerPoint = 15, MAC = 15 }

local function bileOf(gorge)
    return BileBomb and gorge:GetWeapon(BileBomb.kMapName)
end

local function reach(gorge, target) return (target:GetEngagementPoint() - gorge:GetEyePos()):GetLength() end

local function fit(gorge, target)
    return target and target.GetIsAlive and target:GetIsAlive() and target.GetEngagementPoint and HasMixin(target, "Corrode")
        and target:GetTeamNumber() == GetEnemyTeamNumber(gorge:GetTeamNumber())
        and (not target.GetCanTakeDamage or target:GetCanTakeDamage())
        and not (SiegeXPractice and SiegeXPractice.inside(target))
end

local function choose(bot, gorge)
    local now, last = Shared.GetTime(), bot.sxBile
    if last and now >= last.at and now - last.at < kLook then
        local target = last.id and Shared.GetEntity(last.id)
        if not last.id or fit(gorge, target) then return target or nil end
    end
    local best, bestScore
    local function weigh(target)
        if not fit(gorge, target) then return end
        local distance = reach(gorge, target)
        local seen = distance <= kFire and bot:GetBotCanSeeTarget(target)
        if not seen and target.GetIsSighted and not target:GetIsSighted() then return end
        local score = distance + (kMore[target:GetClassName()] or 0) + (seen and 0 or 8)
            - (last and last.id == target:GetId() and 4 or 0)
        if not best or score < bestScore then best, bestScore = target, score end
    end
    local enemy, origin = GetEnemyTeamNumber(gorge:GetTeamNumber()), gorge:GetOrigin()
    for _, target in ipairs(GetEntitiesWithMixinForTeamWithinRange("Construct", enemy, origin, kSearch)) do weigh(target) end
    for _, target in ipairs(GetEntitiesForTeamWithinRange("ARC", enemy, origin, kSearch)) do weigh(target) end
    bot.sxBile = { at = now, id = best and best:GetId() }
    return best
end

-- Something that comes first?
local function busy(gorge)
    for _, marine in ipairs(GetEntitiesForTeamWithinRange("Player", GetEnemyTeamNumber(gorge:GetTeamNumber()), gorge:GetOrigin(), kMarine)) do
        if marine:GetIsAlive() and not marine:isa("Commander") then return true end
    end
    for _, mate in ipairs(GetEntitiesForTeamWithinRange("Player", gorge:GetTeamNumber(), gorge:GetOrigin(), kMate)) do
        if mate ~= gorge and mate:GetIsAlive() and not mate:isa("Commander") and mate:GetHealthScalar() < 0.5 then return true end
    end
    return false
end

local function perform(move, bot, brain, gorge, action)
    local target, motion = action.target, bot:GetMotion()
    if not fit(gorge, target) then return end
    brain.teamBrain:AssignBotToEntity(bot, target:GetId())
    local distance = reach(gorge, target)
    local seen = bot:GetBotCanSeeTarget(target)

    if distance <= kStand and seen then
        motion:SetDesiredMoveTarget(nil)
    else
        local wait, _, to = HandleAlienTunnelMove(gorge:GetEyePos(), target:GetOrigin(), bot, brain, move)
        if wait then return end
        motion:SetDesiredMoveTarget(to)
    end
    if distance > kFire or not seen then motion:SetDesiredViewTarget(nil) return end

    if brain.sxBiled ~= target:GetId() then
        brain.sxBiled = target:GetId()
        if SiegeXBotDebug then
            SiegeXBotDebug.note(2, string.format("aliens: %s (Gorge) biles the %s from %.0f m", gorge:GetName(), target:GetClassName(), distance))
        end
    end
    local weapon = bileOf(gorge)
    gorge:SetActiveWeapon(BileBomb.kMapName, true)
    local eye = gorge:GetEyePos()
    local direction = Ballistics.GetAimDirection(eye, target:GetEngagementPoint(), kBilebombVelocity)
    if not direction then return end
    -- The point to aim at is as far off as the target: at one metre the aim's own error would be a huge angle.
    if bot.aim and bot.aim:UpdateAim(target, eye + direction * math.max(distance, 1), kBotAccWeaponGroup.Spit)
        and weapon and gorge:GetEnergy() >= weapon:GetEnergyCost()
        and gorge:GetViewCoords().zAxis:DotProduct(direction) > 0.95 then
        move.commands = AddMoveCommand(move.commands, Move.PrimaryAttack)
    end
end

table.insert(kGorgeBrainActions, function(bot, brain, gorge)
    if gorge.isHallucination or not gorge:GetIsAlive() or not bileOf(gorge) or gorge:GetHealthScalar() < 0.5 then return kNilAction end
    if SiegeXPractice and SiegeXPractice.inside(gorge) then return kNilAction end
    if TEHBotHasHumanOrder and TEHBotHasHumanOrder(bot) then return kNilAction end
    local target = choose(bot, gorge)
    if not target then return kNilAction end

    local weight
    if reach(gorge, target) <= kFire and bot:GetBotCanSeeTarget(target) then
        weight = busy(gorge) and kWalk or kWeight
    else
        local rules = GetGamerules()
        if rules and rules.GetFrontDoorsOpen and not rules:GetFrontDoorsOpen() then return kNilAction end
        weight = kWalk
    end
    return { name = "siegex_bile", weight = weight, fastUpdate = true, target = target, perform = perform }
end)
