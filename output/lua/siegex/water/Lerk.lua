-- A Lerk in water keeps its own flight: flap, glide and dive, only heavier, and it floats up
-- to the waterline when it does neither. Same as on ns2_0_stargate-xt9. Runs in prediction too.
if not SiegeXWater then Script.Load("lua/siegex/water/Water.lua") end
local W=SiegeXWater
local normalGravity=Lerk.ModifyGravityForce
local normalVelocity=Lerk.ModifyVelocity

local function recentFlap(self)
    return self.lastTimeFlapped and Shared.GetTime()-self.lastTimeFlapped<.2
end

function Lerk:ModifyVelocity(input,velocity,dt)
    normalVelocity(self,input,velocity,dt)
    -- A successful flap refreshes lastTimeFlapped. Holding glide alone doesn't.
    if recentFlap(self) or not W.active() or not W.swimmer(self)
        or not self:GetCanControl() or not W.surface(self:GetEyePos()) then return end
    -- Retain 70% per second regardless of the movement update rate.
    local keep=.70^dt
    velocity.x=velocity.x*keep
    velocity.y=velocity.y*keep
    velocity.z=velocity.z*keep
end

function Lerk:ModifyGravityForce(force)
    normalGravity(self,force)
    if self.gliding or self:GetIsWallGripping() or self:GetCrouching()
        or not W.active() or not W.swimmer(self) or not self:GetCanControl() then return end
    local pos=self:GetOrigin()
    local top=W.surface(pos)
    if not top or top-pos.y<.3 then return end
    -- Let the initial flap impulse play out before floating back to the waterline.
    if recentFlap(self) then return end
    local target=math.max(-1,math.min(1.15,3*(top+.13-self:GetEyePos().y)))
    force.gravity=6*(target-self:GetVelocity().y)
    if force.gravity>0 and target>0 then self.onGround=false end
end
