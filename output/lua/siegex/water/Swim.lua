if not SiegeXWater then Script.Load("lua/siegex/water/Water.lua") end
local W=SiegeXWater
local normalMove=GroundMoveMixin.UpdateMove

-- Scale travel only. Scaling stored velocity every tick compounds Fade's slowdown.
local normalPosition=GroundMoveMixin.UpdatePosition
function GroundMoveMixin:UpdatePosition(input,velocity,dt)
    if (self:isa("Lerk") or (self:isa("Fade") and self:GetIsBlinking())
        or (self:isa("Vokex") and self.GetIsShadowStepping and self:GetIsShadowStepping())
        or (self:isa("Prowler") and self.GetIsRappelling and self:GetIsRappelling()))
        and W.active() and W.swimmer(self) and W.surface(self:GetEyePos()) then
        dt=dt*.75
    end
    return normalPosition(self,input,velocity,dt)
end

-- Shared movement runs both during prediction and on the server.
function GroundMoveMixin:UpdateMove(input)
    -- The Lerk's own movement keeps flaps, glides and dives; Lerk.lua makes it heavier in water.
    if self:isa("Lerk") then return normalMove(self,input) end
    if not W.active() or not W.swimmer(self) then return normalMove(self,input) end
    local top,pool=W.surface(self:GetOrigin())
    -- Blink uses Fade:ModifyVelocity, which normal swimming bypasses.
    local fade=top and self:isa("Fade")
    if fade and self:GetIsBlinking() then return normalMove(self,input) end
    -- So does a Prowler's grapple: its pull and reel are in Prowler:ModifyVelocity.
    if top and self:isa("Prowler") and self.GetIsRappelling and self:GetIsRappelling() then
        return normalMove(self,input)
    end
    -- A shallow Gorge or Fade bot loses swim thrust before it can clear the bank.
    -- Assist only a held jump aimed out of an open pool, at the sump perimeter.
    local exit=false
    if top and (self:isa("Gorge") or (fade and Server and self:GetIsVirtual()))
        and bit.band(input.commands,Move.Jump)~=0
        and bit.band(input.commands,Move.Crouch)==0 then
        local pos=self:GetOrigin()
        local dir=self:GetViewCoords():TransformVector(input.move)
        local len=math.sqrt(dir.x*dir.x+dir.z*dir.z)
        if len>.1 and top-pos.y<1.2 then
            local ahead=pos+Vector(dir.x,0,dir.z)*(.95/len)
            exit=not W.surface(ahead)
        end
    end
    if not top or (not exit and top-self:GetOrigin().y<.3) or not self:GetCanControl()
        or (self.GetIsOnLadder and self:GetIsOnLadder()) then
        return normalMove(self,input)
    end
    -- TEH caches the next Shadow Step direction in ModifyVelocity even
    -- before the ability starts. Keep that cache fresh without adding land
    -- movement to swimming. During the step use TEH's full movement path.
    if self:isa("Vokex") and self.GetIsShadowStepping then
        if self:GetIsShadowStepping() then return normalMove(self,input) end
        self:ModifyVelocity(input,self:GetVelocity(),input.time)
    end
    local wish=self:GetViewCoords():TransformVector(input.move)
    -- Skulks are the fast swimmers: 6 m/s in a pool of the default 4.6.
    local speed=pool.swimSpeed*(self:isa("Skulk") and 6/4.6 or 1)
    local target=wish*(speed/math.max(1,wish:GetLength()))
    if bit.band(input.commands,Move.Crouch)~=0 then
        target.y=-pool.diveSpeed
    elseif bit.band(input.commands,Move.Jump)~=0 then
        target.y=pool.riseSpeed
    elseif math.abs(wish.y)<.12 then
        target.y=math.max(-1,math.min(1.15,3*(top+.13-self:GetEyePos().y)))
    end
    local v=self:GetVelocity()
    v=v+(target-v)*(1-math.exp(-6*input.time))
    if exit then v.y=math.max(v.y,pool.riseSpeed) end
    if v.y>0 then self.onGround=false end
    self:UpdatePosition(input,v,input.time)
    self:SetVelocity(v)
end
