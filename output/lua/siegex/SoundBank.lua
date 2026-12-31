-- Shared custom FMOD bank lookup for map entities.
SiegeXSoundBank = {}
local Bank = SiegeXSoundBank

local function indexOf(path)
    return Shared.GetSoundIndex(path)
end
function Bank.resolve(path)
    if not path or path=="" then return 0 end
    local ok,id=pcall(indexOf,path)
    if ok and id and id>0 then return id end
    Shared.Message("[siegex] Unavailable sound event "..tostring(path))
    return 0
end

-- Parse the companion file once per bank. Never open a path outside sound/.
local manifests={}
local function events(bank)
    if manifests[bank] then return manifests[bank] end
    local list,seen={},{}
    manifests[bank]=list
    if not bank:match("^sound/[^:]+%.fev$") or bank:find("..",1,true) or bank:find("\\",1,true) then
        Shared.Message("[siegex] Expected a sound bank path like sound/my_water.fev")
        return list
    end
    local info=bank:sub(1,-5)..".soundinfo"
    local ok,data=pcall(function()
        local file=io.open(info,"r")
        if not file then return end
        local contents=file:read("*all")
        file:close()
        return contents
    end)
    if not ok or not data then
        Shared.Message("[siegex] Cannot read "..info..", using defaults")
        return list
    end
    for path in data:gmatch("[^\r\n]+") do
        path=path:match("^%s*(.-)%s*$")
        if path:sub(1,1)=="/" and not seen[path] then
            seen[path]=true
            list[#list+1]=path
        end
    end
    return list
end

-- MapLoadEntity runs while new assets can still be registered. Entity
-- initialization, including recreation on reset, only looks up indices.
local registered={}
local function register(path)
    if type(path)~="string" or not path:match("^sound/.+%.fev/.+") or registered[path] then return end
    registered[path]=true
    local ok,err=pcall(Shared.PrecacheSound,path)
    if not ok then Shared.Message("[siegex] Cannot precache "..path..": "..tostring(err)) end
end
function Bank.precache(values)
    for key,value in pairs(values) do
        if type(key)=="string" and key:match("Sound$") then register(value) end
    end
    local bank=values.soundBank
    if bank and bank~="" then
        for _,event in ipairs(events(bank)) do register(bank..event) end
    end
end

local function category(path,fields)
    -- Accept /water/plunge_01, /sump/drain1 and /plunge/any_name.
    local lower=path:lower()
    local name=lower:match("([^/]+)$") or ""
    local stem=name:gsub("[_%-]?%d+$","")
    if fields[stem] then return stem end
    local folder=lower:match("/([^/]+)/[^/]+$")
    if fields[folder] then return folder end
end

-- The order of categories matches the editor choice values.
function Bank.load(entity,categories,fields,accept)
    local function resolveEvent(path)
        local id=Bank.resolve(path)
        if id>0 and accept and not accept(path) then return 0 end
        return id
    end
    if Server then
        for _,pair in ipairs(categories) do
            entity[fields[pair[1]]]=resolveEvent(entity[pair[2].."Sound"])
        end
    end
    local bank=entity.soundBank
    if not bank or bank=="" then return end
    local selected=categories[entity.bankCategory or 0]
    local lists={}
    entity.sxEvents=lists
    for _,path in ipairs(events(bank)) do
        local key=selected and selected[1] or category(path,fields)
        if key and entity[fields[key]]==0 then
            local id=resolveEvent(bank..path)
            if id>0 then
                lists[key]=lists[key] or {}
                table.insert(lists[key],id)
            end
        end
    end
end

function Bank.pick(entity,key,history,fields)
    if not entity then return end
    local fixed=entity[fields[key]]
    if fixed and fixed>0 then return Shared.GetSoundName(fixed) end
    local list=entity.sxEvents and entity.sxEvents[key]
    if not list then return end
    local previous=history[key]
    local i=1
    if #list>1 then
        if previous and previous<=#list then
            i=math.random(#list-1)
            if i>=previous then i=i+1 end
        else
            i=math.random(#list)
        end
    end
    history[key]=i
    return Shared.GetSoundName(list[i])
end

