-- Pools with "Damage structures" wear down what the marines leave standing in them:
-- structures, MACs, ARCs and empty exosuits (all that alien bile corrodes).
-- Armor takes its usual share. Power nodes belong to the map and are left alone, as are blueprints.
if not Server then return end
if not SiegeXWater then Script.Load("lua/siegex/water/Water.lua") end
local W=SiegeXWater
local nextCheck,wet=0,{}

local function hurtingPool(ent)
    if ent:isa("Player") or ent:isa("PowerPoint") or not HasMixin(ent,"Live") or not ent:GetIsAlive()
        or not ent:GetCanTakeDamage() or (HasMixin(ent,"GhostStructure") and ent:GetIsGhostStructure()) then return end
    -- A little over the floor, so a film of water does no harm.
    local _,pool=W.surface(ent:GetOrigin()+Vector(0,.2,0))
    if pool and pool.damageStructures and pool.structureDamage>0 then return pool end
end

Event.Hook("UpdateServer",function()
    local now=Shared.GetTime()
    if now<nextCheck and now>nextCheck-2 then return end
    nextCheck=now+1
    local rules=GetGamerules()
    local active=false
    if rules and rules:GetGameStarted() then
        for pool in pairs(W.pools) do active=active or pool.damageStructures end
    end
    if not active then wet={} return end
    local hits={}
    for _,ent in ipairs(GetEntitiesWithMixin("Corrode")) do
        local pool=hurtingPool(ent)
        if pool then hits[#hits+1]={id=ent:GetId(),damage=pool.structureDamage} end
    end
    -- A death can remove other entities, so each one is looked up again.
    local current={}
    for _,hit in ipairs(hits) do
        local ent=Shared.GetEntity(hit.id)
        if ent and ent:GetIsAlive() then
            current[hit.id]=true
            -- The commander is told when it starts, not every second.
            ent:DeductHealth(hit.damage,nil,nil,false,false,wet[hit.id]==true)
        end
    end
    wet=current
end)
