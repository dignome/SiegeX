-- Use the shared barrel point so the server, prediction and remote views
-- agree even when only the Marine's legs are in the pool.
local function wetBarrel(weapon)
    if SiegeXWater and SiegeXWater.active() and weapon:GetParent() then
        local pos=weapon:GetBarrelPoint()
        if SiegeXWater.surface(pos) then return pos end
    end
end

local submergedScale=.25
local stockRange=Flamethrower.GetRange
function Flamethrower:GetRange()
    local reach=stockRange(self)
    return wetBarrel(self) and reach*submergedScale or reach
end

if Client then
    -- Both one-shot bubble assets are precached by siegex/water/Water.lua.
    local function bubbles(pos,name)
        local top,pool=SiegeXWater.surface(pos)
        if not top or top-pos.y<.21 then return end
        local fx=Client.CreateCinematic(RenderScene.Zone_Default)
        fx:SetCinematic(SiegeXWater.effect(pool,name))
        fx:SetCoords(Coords.GetTranslation(pos))
        fx:SetRepeatStyle(Cinematic.Repeat_None)
    end

    local render=Flamethrower.OnUpdateRender
    function Flamethrower:OnUpdateRender(...)
        render(self,...)
        local trail=self.trailCinematic
        if not trail then return end
        local muzzle=self.createParticleEffects and wetBarrel(self)
        if not muzzle then
            if trail.sxDryLength then
                trail.trailLength=trail.sxDryLength
                trail.sxDryLength=nil
            end
            return
        end
        -- The game recreates this trail when switching perspectives.
        trail.sxDryLength=trail.sxDryLength or trail.trailLength
        trail.trailLength=trail.sxDryLength*submergedScale
        local now=Shared.GetTime()
        if self.sxBubbleTime and now>=self.sxBubbleTime and now-self.sxBubbleTime<.16 then return end
        self.sxBubbleTime=now
        local p=self:GetParent()
        local eye=p:GetEyePos()
        local finish=eye+p:GetViewCoordsZAxis()*self:GetRange()
        local trace=Shared.TraceRay(eye,finish,CollisionRep.Damage,PhysicsMask.Flame,EntityFilterTwo(p,self))
        local stream=trace.endPoint-muzzle
        if (trace.endPoint-eye):GetLength()<.55 then return end
        bubbles(muzzle+stream*.08,"exhale")
        bubbles(muzzle+stream*.45,"breath")
        bubbles(muzzle+stream*.86,"breath")
    end
end
