-- Door times a server operator may set in SiegeX.json (read by ServerConfig.lua), for all maps in "times" and per map
-- in "maps". Server only. Minutes of the round as played: they are applied after TEH has moved the map's own times.
-- What counts, first to last: the map's entry, "times", the map's own time (with SiegeX's built-in ones).
-- A group with a value that makes no sense is left out whole.
local kLongest=600      -- minutes
local keys={front="FrontDoorTime",siege="SiegeDoorTime",siege2="SiegeDoor2Time",suddenDeath="SuddenDeathTime"}

local function clock(seconds) return string.format("%d:%02d",math.floor(seconds/60),seconds%60) end

-- The times of one group in seconds by field, or nil when there are none to use.
local function read(server,label,entry,second,forAll)
    local out={}
    for key,value in pairs(entry) do
        local field=keys[key]
        if not forAll and (server.spots[key] or server.pickups[key] or server.other[key] or server.numbers[key]) then   -- ServerConfig.lua's
        elseif not field then
            server.say(label.." has the unknown name \""..tostring(key).."\", ignored")
        elseif type(value)~="number" or not (value>0 and value<=kLongest) then
            server.say(string.format("%s: %s must be a number of minutes from above 0 to %d. %s ignored",label,key,kLongest,
                forAll and "All of times is" or "The whole entry is"))
            return
        elseif key=="siege2" and not second then
            if not forAll then server.say(label.." has no second siege door time, siege2 is ignored") end
        else
            out[field]=math.floor(value*60+.5)
        end
    end
    return next(out) and out or nil
end

-- The map's own times with these groups over them, the later over the earlier, and what is wrong with the result.
local function merge(own,second,...)
    local new,given={},nil
    for _,field in pairs(keys) do new[field]=tonumber(own[field]) end
    for i=1,select("#",...) do
        local group=select(i,...)
        for field,seconds in pairs(group or {}) do
            new[field]=seconds
            given=given or field=="SiegeDoor2Time"
        end
    end
    local front,siege,sudden=new.FrontDoorTime,new.SiegeDoorTime,new.SuddenDeathTime
    local wrong=front>siege and "the front doors would open after the siege doors"
        or siege>sudden and "sudden death would come before the siege doors"
        or given and new.SiegeDoor2Time<siege and "the second siege door would open before the first"
    local text=string.format("front %s, siege %s, sudden death %s",clock(front),clock(siege),clock(sudden))
    -- A second door whose time was not given still never opens before the first.
    if second then
        if not wrong then new.SiegeDoor2Time=math.max(siege,new.SiegeDoor2Time) end
        text=text..", second siege "..clock(new.SiegeDoor2Time)
    end
    return new,wrong,text
end

function SiegeXApplyServerTimes(rules)
    local server=SiegeXServerConfig
    if not server then return end
    local say=server.say
    -- The times without the file, to start from again when it is reloaded.
    local own=rules.sxOwnTimes
    if own then
        for _,field in pairs(keys) do rules[field]=own[field] end
    else
        own={}
        for _,field in pairs(keys) do own[field]=rules[field] end
        rules.sxOwnTimes=own
    end
    local name=Shared.GetMapName()
    local second=(tonumber(own.SiegeDoor2Time) or 0)>0
    local entry=server.maps[name]
    if entry~=nil and type(entry)~="table" then
        say(name.." needs { } with door times or positions, ignored")
        entry=nil
    end
    local all=read(server,"times",kSiegeConfig.serverTimes or {},second,true)
    local map=entry and read(server,name,entry,second)
    if not all and not map then return end

    local new,wrong,text=merge(own,second,all,map)
    if wrong then
        -- Leave out one group. The map's entry is the one to keep, if it works by itself.
        local why=wrong.." ("..text..")"
        if map then
            new,wrong,text=merge(own,second,map)
            if not wrong and all then say(name..": "..why..". \"times\" is ignored on this map") end
        end
        if wrong and all then
            new,wrong,text=merge(own,second,all)
            if not wrong then say(name..": "..why..". The whole entry is ignored") end
        end
        if wrong then
            say(name..": "..why..". "..(not map and "\"times\" is ignored on this map" or all and "Its entry and \"times\" are ignored" or "The whole entry is ignored"))
            return
        end
    end
    for _,field in pairs(keys) do rules[field]=new[field] end
    say(name..": "..text)
end
-- What is wrong with these times on this map, or nil. For !sxset (AdminSet.lua), before the next round uses them.
function SiegeXTimesProblem(rules,times,entry)
    local server=SiegeXServerConfig
    if not server or not rules then return end
    local own=rules.sxOwnTimes or rules
    local second=(tonumber(own.SiegeDoor2Time) or 0)>0
    local quiet=setmetatable({say=function() end},{__index=server})
    local all,map=read(quiet,"times",times or {},second,true),type(entry)=="table" and read(quiet,"map",entry,second) or nil
    if not all and not map then return end
    local _,wrong,text=merge(own,second,all,map)
    return wrong and wrong.." ("..text..")"
end
