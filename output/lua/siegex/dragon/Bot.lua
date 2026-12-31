if not Server then return end
Script.Load("lua/siegex/dragon/Settings.lua")
local kInterval = SiegeXDragon.breathInterval
local function GetTargetPoint(target)
    return target.GetEngagementPoint and target:GetEngagementPoint() or target:GetOrigin()
end

local function GetEnemies(player, eyePos, range)

    local list = { }

    for _, target in ipairs(GetEntitiesWithMixinForTeamWithinRange("Live", GetEnemyTeamNumber(player:GetTeamNumber()), eyePos, range)) do
        -- (Not a marine under the Ninja Cloak: the bot's brain does not know of him, and these
        -- rules must not either - a Lerk that happened to face him breathed fire at him.)
        local hidden = SiegeNinjaGetIsCloaked and SiegeNinjaGetIsCloaked(target)

        if not hidden and target:GetIsAlive() and target:GetCanTakeDamage() then
            list[#list + 1] = target
        end
    end

    return list

end

local function UseBreath(lerk)

    local weapon = lerk:GetActiveWeapon()
    if not weapon or not weapon.OnReload or not SiegeXDragon.reaches or not SiegeXDragon.direction then
        return
    end

    if lerk:GetEnergy() < SiegeXDragon.botMinEnergy then
        return
    end

    local eyePos = lerk:GetEyePos()
    local direction = SiegeXDragon.direction(lerk)

    for _, target in ipairs(GetEnemies(lerk, eyePos, SiegeXDragon.breathRange)) do

        local point = GetTargetPoint(target)

        if SiegeXDragon.reaches(eyePos, direction, point) and not GetWallBetween(eyePos, point, target) then
            weapon:OnReload(lerk)
            return
        end

    end

end

local function Update()

    local rules = GetGamerules and GetGamerules()
    if not rules or not rules:GetGameStarted() then
        return
    end

    -- Nothing to do during the truce: every one of these is refused while the doors are shut.
    if kSiegeConfig.truce and SiegeGetDoorsShut() then
        return
    end

    for _, bot in ipairs(rawget(_G, "gServerBots") or { }) do

        local player = bot.GetPlayer and bot:GetPlayer()

        if player and player:GetTeamNumber() == kTeam2Index and player:GetIsAlive() and player:isa("Lerk") and not (SiegeXPractice and SiegeXPractice.inside(player)) then
            UseBreath(player)
        end

    end

end

local nextCheck = 0

Event.Hook("UpdateServer", function()

    local now = Shared.GetTime()
    if now < nextCheck then
        return
    end
    nextCheck = now + kInterval

    -- One failure must not stop the server's other updates, nor repeat every tick.
    local ok, err = pcall(Update)
    if not ok then
        Shared.Message("SiegeX Lerk breath bot stopped: " .. tostring(err))
        nextCheck = math.huge
    end

end)
