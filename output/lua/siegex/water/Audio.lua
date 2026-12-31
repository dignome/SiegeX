-- One event, a mapped bank, then the bundled event list, in priority order.
local W=SiegeXWater
local categories={
    {"plunge","plunge"},
    {"surface","surface"},
    {"stroke_abovewater","strokeAbovewater"},
    {"stroke_underwater","strokeUnderwater"},
    {"bubbles","bubbles"},
    {"air_low","airLow"},
    {"submerged","submerged"},
    {"impact","impact"},
    {"drain","drain"},
    {"fill","fill"},
}

local fields={}
for _,pair in ipairs(categories) do fields[pair[1]]=pair[2].."Index" end
function W.addSoundFields(vars)
    vars.soundBank="string (128)"
    vars.bankCategory="integer (0 to 10)"
    for _,field in pairs(fields) do vars[field]="resource" end
end
function W.initSoundFields(pool)
    pool.soundBank=""
    pool.bankCategory=0
    for _,field in pairs(fields) do pool[field]=0 end
end

Script.Load("lua/siegex/SoundBank.lua")
function W.loadSounds(pool)
    SiegeXSoundBank.load(pool,categories,fields)
end

function W.override(pool,key,history)
    return SiegeXSoundBank.pick(pool,key,history,fields)
end

function W.byId(id)
    if id and id~=Entity.invalidId then
        local pool=Shared.GetEntity(id)
        if pool and W.pools[pool] then return pool end
    end
end
