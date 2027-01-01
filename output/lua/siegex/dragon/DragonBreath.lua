-- SiegeX optional module: Lerk dragon breath.
--
-- A Lerk that holds Reload breathes a long jet of fire: a cone at the mouth that stops widening
-- after a few metres and reaches SiegeXDragon.breathRange, aimed a little below where the Lerk
-- looks. Enemies in it take damage and are set on fire. It costs energy for every tick, and
-- works with any Lerk ability selected.
--
-- This file is the rules: who is burnt, and when, and the fire left on the ground afterwards
-- (see BreathBurn.lua for what keeps burning). The fire itself (the marine flamethrower's
-- flame, fixed to the Lerk's mouth) is drawn by every client from the Lerk's siegeBreathUntil
-- field: see DragonBreath_Lerk.lua.

Script.Load("lua/siegex/dragon/Settings.lua")


-- Is the point inside the jet? A cone from the eye that stops widening at breathWidth.
function SiegeXDragon.reaches(eyePos, direction, point)

    local toPoint = point - eyePos
    local distance = toPoint:GetLength()

    if distance <= 0.01 or distance > SiegeXDragon.breathRange then
        return false
    end

    local along = direction:DotProduct(toPoint)
    if along / distance < SiegeXDragon.breathConeDot then
        return false
    end

    local aside = math.sqrt(math.max(0, distance * distance - along * along))
    return aside <= SiegeXDragon.breathWidth

end

-- Which way the fire goes: the way the Lerk looks, tilted down a little
-- (SiegeXDragon.breathPitchDown degrees), so a Lerk flying over marines reaches them
-- without diving. The clients draw the fire along the same line (DragonBreath_Lerk.lua).
function SiegeXDragon.direction(player)

    local view = player:GetViewCoords()
    local angle = math.rad(SiegeXDragon.breathPitchDown or 0)

    if angle == 0 then
        return view.zAxis
    end

    return view.zAxis * math.cos(angle) - view.yAxis * math.sin(angle)

end

if Server then

    local function GroundFireIcon()
        return kDeathMessageIcon.SiegeXLerkBreath
    end

    -- Fire left on the ground or a wall: the Flame the marine flamethrower leaves, owned by the
    -- Lerk and with the breath's own damage. None within breathGroundFlameSpacing of another.
    -- Returns true if one was made.
    local function LightSurface(player, position, normal, direction)

        if not Flame or (SiegeXDragon.breathGroundFlames or 0) <= 0 then
            return false
        end

        local teamNumber = player:GetTeamNumber()
        if #GetEntitiesForTeamWithinRange("Flame", teamNumber, position, SiegeXDragon.breathGroundFlameSpacing or 1.7) > 0 then
            return false
        end

        local flame = CreateEntity(Flame.kMapName, position, teamNumber)
        if not flame then
            return false
        end

        flame:SetOwner(player)
        flame.GetDeathIconIndex = GroundFireIcon
        flame.kDamage = SiegeXDragon.breathGroundFlameDamage or Flame.kDamage

        -- Laid flat on the surface, as the flamethrower does it.
        local coords = Coords.GetTranslation(position)

        if math.abs(normal:DotProduct(direction)) > 0.9999 then
            direction = normal:GetPerpendicular()
        end

        coords.yAxis = normal
        coords.zAxis = direction
        coords.xAxis = coords.yAxis:CrossProduct(coords.zAxis)

        if coords.xAxis:GetLengthSquared() > 1e-6 then

            coords.xAxis:Normalize()
            coords.zAxis = coords.xAxis:CrossProduct(coords.yAxis)
            coords.zAxis:Normalize()

            flame:SetCoords(coords)

        end

        return true

    end

    function SiegeXDragon.breathe(player, weapon)

        local eyePos = player:GetEyePos()
        local direction = SiegeXDragon.direction(player)
        local range = SiegeXDragon.breathRange

        -- The truce also stops fires from being lit.
        if SiegeGetTruce(player) then
            return
        end

        -- A few new fires per tick at most: where the jet meets the map, and under what it burns.
        local flamesLeft = SiegeXDragon.breathGroundFlames or 0

        if flamesLeft > 0 then

            local wall = Shared.TraceRay(eyePos, eyePos + direction * range, CollisionRep.Default, PhysicsMask.Flame, EntityFilterAll())

            if wall.fraction < 1 and wall.entity == nil then

                local along = direction * 0.55 + wall.normal
                along:Normalize()

                if LightSurface(player, wall.endPoint, wall.normal, along) then
                    flamesLeft = flamesLeft - 1
                end

            end

        end

        local enemyTeam = GetEnemyTeamNumber(player:GetTeamNumber())

        for _, target in ipairs(GetEntitiesWithMixinForTeamWithinRange("Live", enemyTeam, eyePos, range)) do

            if target:GetIsAlive() and target:GetCanTakeDamage()
                and not (SiegeXPractice and SiegeXPractice.spares and SiegeXPractice.spares(player, target)) then

                local point = target.GetEngagementPoint and target:GetEngagementPoint() or target:GetModelOrigin()

                if SiegeXDragon.reaches(eyePos, direction, point) and not GetWallBetween(eyePos, point, target) then

                    local toTarget = point - eyePos
                    toTarget = toTarget / toTarget:GetLength()

                    -- The damage is dealt through the selected ability, which names the damage type.
                    -- The bite counts as spikes (double damage to players) from the last spike shot
                    -- until the next bite; the fire is the same whatever was used last.
                    local spiked = weapon.spiked
                    if spiked then
                        weapon.spiked = false
                    end

                    -- Only the synchronous hit is breath. This ability also deals ordinary
                    -- bite or spike damage while the same victim is still on fire.
                    target.siegeBreathHit = player
                    weapon:DoDamage(SiegeXDragon.breathDamage, target, point, toTarget, "none")
                    target.siegeBreathHit = nil

                    if spiked then
                        weapon.spiked = spiked
                    end

                    -- It burns on: the game's way if it is something that can burn (a marine
                    -- behind the riot guard refuses, and then does not burn), else as a picture
                    -- only (BreathBurn.lua).
                    if HasMixin(target, "Fire") then
                        target:SetOnFire(player, weapon)
                        if target.fireAttackerId == player:GetId() and target.fireDoerId == weapon:GetId() then
                            target.siegeBreathBurnId = player:GetId()
                        end
                    elseif SiegeXDragon.showBurning then
                        SiegeXDragon.showBurning(target)
                    end

                    -- And the ground under it.
                    if flamesLeft > 0 then

                        local ground = Shared.TraceRay(point, point + Vector(0, -2.6, 0), CollisionRep.Default, PhysicsMask.CystBuild, EntityFilterAll())

                        if ground.fraction < 1 then

                            local along = direction * 0.55 + ground.normal
                            along:Normalize()

                            if LightSurface(player, ground.endPoint, ground.normal, along) then
                                flamesLeft = flamesLeft - 1
                            end

                        end

                    end

                end

            end

        end

    end

end

local stockOnReload = Ability.OnReload
function Ability:OnReload(player, ...)

    if not player or not player:isa("Lerk") then
        if stockOnReload then
            return stockOnReload(self, player, ...)
        end
        return
    end

    local now = Shared.GetTime()
    if now - (player.siegeBreathTime or 0) < SiegeXDragon.breathInterval then
        return
    end

    if player:GetEnergy() < SiegeXDragon.breathEnergy then
        return
    end

    player.siegeBreathTime = now
    player:DeductAbilityEnergy(SiegeXDragon.breathEnergy)

    -- Networked (DragonBreath_Lerk.lua): the clients show the fire until this time. Every
    -- tick pushes it on, so the fire goes out shortly after the key is let go.
    player.siegeBreathUntil = now + SiegeXDragon.breathInterval + 0.15

    if Server then
        SiegeXDragon.breathe(player, self)
    end

end
