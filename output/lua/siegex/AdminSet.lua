-- An admin changes a setting of SiegeX.json while playing: !sxset bots.arcs 5. The value is checked, written into the
-- file and used as after !sxreload. Without a value it tells what is set. Server only, loaded after ServerConfig.lua and
-- AdminSpawn.lua (which writes the file). In chat it needs Shine, which decides who may use it. Manual: output/MANUAL.txt.
local C=SiegeXServerConfig
if not Server or not C or C.set or not C.editFile then return end
local kLongest=600      -- minutes, as in ServerTimes.lua
local kUsage="Type a setting and its new value: bots.arcs 5. A setting alone tells what it is now, default takes yours out of the file, map. before it means this map only: map.siege 20."
local times={"front","siege","siege2","suddenDeath"}

local function minutes(v)
    if type(v)=="number" and v>0 and v<=kLongest then return v end
    return nil,"minutes from above 0 to "..kLongest
end

-- All that can be set, by its name in small letters: { group, name, field, check }. For one map only: perMap.
local known,perMap,groups={},{},{}
local function add(group,name,field,check,map)
    local label=group and group.."."..name or name
    local item={group=group,name=name,label=label,field=field,check=check}
    known[label:lower()]=item
    local key=group or "general"
    groups[key]=groups[key] or {}
    table.insert(groups[key],item)
    if map then perMap[(map==true and label or name):lower()]=item end
end
for group,list in pairs(C.sections) do
    for name,setting in pairs(list) do add(group,name,setting[1],setting[2],C.other[group]~=nil) end
end
for name,setting in pairs(C.single) do add(nil,name,setting[1],setting[2],C.numbers[name]~=nil) end
for _,name in ipairs(times) do add("times",name,nil,minutes,"short") end
for key,list in pairs(groups) do
    if key~="times" then table.sort(list,function(a,b) return a.name<b.name end) end
end

local function show(item,v)
    if v==nil or v==false and (item.field=="startingTeamOverride" or item.field=="startingPlayerOverride" or item.field=="relevancyDistance" or item.field=="arcRangeOutsideSiege" or item.field=="arcRangeInsideSiege") then return "not set" end
    if item.field=="devourAxe" and type(v)=="boolean" then return v and "axe" or "normal" end
    if type(v)=="number" then return string.format("%.4g",v) end
    if type(v)=="table" then return #v>0 and table.concat(v," ") or "none" end
    return tostring(v)
end
-- "marines.start" lies in a group of its own.
local function steps(name)
    local out={}
    for word in name:gmatch("[^%.]+") do out[#out+1]=word end
    return out
end
-- What is set now, with what a reload has waiting for the next round.
local function current(item,map)
    local values,maps=C.latest()
    if map then
        local entry=type(maps[map])=="table" and maps[map] or {}
        if item.group and item.group~="times" then entry=type(entry[item.group])=="table" and entry[item.group] or {} end
        for _,key in ipairs(steps(item.name)) do
            if type(entry)~="table" then return end
            entry=entry[key]
        end
        return entry
    end
    if item.group=="times" then return (values.serverTimes or {})[item.name] end
    return values[item.field]
end
local function wanted(item)
    if item.field=="preCombatSkip" then
        local names={}
        for i,room in ipairs(SiegeXRooms or {}) do names[i]=room.name end
        return "one or more of "..table.concat(names,", ")..", or none"
    end
    return (select(2,item.check(print)))        -- a function is never a good value, so it says what is
end

-- "a 1, b 2" in lines of a length that chat can show.
local function wrap(head,parts)
    local lines,line={},head
    for i,part in ipairs(parts) do
        local text=part..(i<#parts and ", " or "")
        if #line+#text>110 then lines[#lines+1]=line line="" end
        line=line..text
    end
    lines[#lines+1]=line
    return lines
end
local function listGroup(key,map)
    local parts={}
    for i,item in ipairs(groups[key]) do parts[i]=item.name.." "..show(item,current(item)) end
    return wrap(key..": ",parts)
end
-- arcRangeRooms: ranges of single rooms on the map being played. A room name can have spaces, so the last word is the
-- range and what is before it the room. Some maps have a space too many in a name: it is compared without, and written
-- into the file as the map has it.
local kRooms="arcRangeRooms"
local function plain(name) return (name:lower():gsub("^%s+",""):gsub("%s+$",""):gsub("%s+"," ")) end
local function mapRoom(name)
    for _,room in ipairs(GetLocations and GetLocations() or {}) do
        if plain(room:GetName() or "")==plain(name) and plain(name)~="" then return room:GetName() end
    end
end
local function neat(name) return (name:gsub("%s+$","")) end
local function metres(range) return range and string.format("%.4g",range) or "not set" end
local function roomList(map)
    local list,parts=(C.latest().arcRangeRooms or {})[map] or {},{}
    for name,range in pairs(list) do parts[#parts+1]=neat(name).." "..metres(range) end
    table.sort(parts)
    return list,parts
end
local function rangeOf(list,room)
    for name,range in pairs(list) do if plain(name)==plain(room) then return range end end
end
local function setRoom(words,player)
    local map=Shared.GetMapName()
    local label=map..": "..kRooms
    local list,parts=roomList(map)
    if #words==0 then
        local out=wrap(label.." is ",#parts>0 and parts or {"not set"})
        out[#out+1]="Type a room and its range, 8 to 26 m: map."..kRooms.." Marine Hall 13. here is the room you stand in, default instead of the range takes it out."
        return out
    end
    local function find(name)
        if plain(name)~="here" then
            local room=mapRoom(name)
            return room,not room and "This map has no room named \""..name:sub(1,60).."\". Nothing was changed." or nil
        end
        if not player then return nil,"here works only for a player in the game. Type the room's name." end
        if player:isa("Commander") then return nil,"Leave the command structure first, or type the room's name." end
        if SiegeXPractice and SiegeXPractice.room and SiegeXPractice.inside(player) then return nil,"The practice arena is not part of the map." end
        local room=GetLocationForPoint(player:GetOrigin()+Vector(0,.5,0))
        room=room and room:GetName() or ""
        if plain(room)=="" then return nil,"You stand in no named room." end
        return room
    end
    -- The whole text is a room, also one like "Siege Room 13": what it has now.
    local all=table.concat(words," "):gsub("\"","")
    if plain(all)=="here" or mapRoom(all) then
        local room,problem=find(all)
        if not room then return {problem} end
        return {label..": "..neat(room).." is "..metres(rangeOf(list,room))..". Allowed: a number from 8 to 26, or default."}
    end
    local last=table.remove(words):gsub("\"","")
    if words[#words]=="=" then table.remove(words) end
    local remove=last:lower()=="default"
    local range=tonumber(last)
    if not remove and not range then
        return {"The range is missing, or this map has no room named \""..all:sub(1,60).."\". Type it like this: map."..kRooms.." Marine Hall 13. Nothing was changed."}
    end
    if #words==0 then return {"Type the room too: map."..kRooms.." Marine Hall 13, or here for the room you stand in. Nothing was changed."} end
    if range and not (range>=8 and range<=26) then return {"The range must be a number from 8 to 26. Nothing was changed."} end
    local room,problem=find((table.concat(words," "):gsub("\"","")))
    if not room then return {problem} end
    local before,nothing=rangeOf(list,room),false
    local shown=label..": "..neat(room)
    problem=C.editFile(function(data)
        local maps=data.maps==nil and {} or data.maps
        local entry=type(maps)=="table" and (maps[map]==nil and {} or maps[map])
        if type(entry)~="table" then return "\"maps\" in SiegeX.json is not as it should be. Repair it first." end
        local ranges=entry[kRooms]
        if ranges~=nil and type(ranges)~="table" then return "\""..kRooms.."\" in SiegeX.json is not as it should be. Repair it first." end
        if not ranges then
            ranges={}
            -- The file's list takes the place of SiegeX's own for the map, so that one goes along.
            for name,value in pairs(remove and {} or list) do ranges[name]=value end
        end
        local had=false
        for name in pairs(ranges) do if type(name)=="string" and plain(name)==plain(room) then had=name break end end
        if remove and not had then nothing=true return "same" end
        while had do
            ranges[had]=nil
            had=false
            for name in pairs(ranges) do if type(name)=="string" and plain(name)==plain(room) then had=name break end end
        end
        ranges[room]=range
        local good,wanted=C.roomRanges(ranges)
        if not good then return kRooms.." must be "..wanted..". Nothing was changed." end
        entry[kRooms]=next(ranges)~=nil and ranges or nil
        maps[map]=next(entry)~=nil and entry or nil
        data.maps=next(maps)~=nil and maps or nil
    end)
    if nothing then return {shown.." is not in SiegeX.json. It is "..metres(before).."."} end
    if problem then return {problem} end
    local heard=C.reloadHeard()
    local after=rangeOf((roomList(map)),room)
    local lines={string.format("%s %s, was %s. Saved in SiegeX.json.",shown,after and "set to "..metres(after) or "no longer has a range of its own",metres(before))}
    for i=1,math.min(#heard,4) do lines[#lines+1]=heard[i] end
    return lines
end
-- phaseGates, shieldGenerators, arcRoute: lists of places on the map being played. add takes the floor he stands on, remove
-- the nearest one; numbers instead of either do it from the server console.
local function round(v) return math.floor(v*100+.5)/100 end
local function placeList(kind,map)
    local list,parts={},{}
    for i,p in ipairs((C.latest()[kind.field] or {})[map] or {}) do
        list[i]={p[1],p[2],p[3]}
        local room=GetLocationForPoint and GetLocationForPoint(Vector(p[1],p[2]+.5,p[3]))
        local name=room and neat(room:GetName() or "") or ""
        parts[i]=string.format("%d. %s%.4g %.4g %.4g",i,name~="" and name.." " or "",p[1],p[2],p[3])
    end
    return list,parts
end
-- The floor where he stands or, with three numbers, under that place. Or nil and why not.
local function placeFor(words,numbers,player,help)
    local at
    if #words==0 then
        if not player then return nil,"That works only for a player in the game. Type the numbers instead: "..help.."." end
        if player:isa("Commander") then return nil,"Leave the command structure first." end
        if SiegeXPractice and SiegeXPractice.room and SiegeXPractice.inside(player) then return nil,"The practice arena is not part of the map." end
        at=player:GetOrigin()
    elseif #words==3 and #numbers==3 then at=Vector(numbers[1],numbers[2],numbers[3])
    else return nil,"Type here for the place you stand at, or "..help..". Nothing was changed." end
    local from=at+Vector(0,.5,0)
    local trace=Shared.TraceRay(from,from-Vector(0,4,0),CollisionRep.Move,PhysicsMask.AllButPCs,nil)
    if not (trace.fraction>0 and trace.fraction<1) then return nil,"There is no floor within 3.5 m below that place. Nothing was changed." end
    return trace.endPoint
end
-- marineFront, alienFront: where the bots build their front position on the map being played, from the next round on.
local kFront="marineFront"
local fronts={}
fronts.marinefront={name=kFront,field="botMarineFrontSpot",who="marine",
    problem=function(at) return SiegeXMarineExtras and SiegeXMarineExtras.problem(at,nil,false) end,
    notes=function(at,map)
        local out={}
        local gap=SiegeXMarineExtras and SiegeXMarineExtras.doorGap and SiegeXMarineExtras.doorGap(at)
        if gap and gap<15 then out[1]=string.format("It is only %.0f m from a front door. 15 m or more is better.",gap) end
        for i,p in ipairs((C.latest().botMarineExtraGates or {})[map] or {}) do
            if SiegeXMarineExtras and (Vector(p[1],p[2],p[3])-at):GetLength()<SiegeXMarineExtras.apart then
                out[#out+1]="Extra position "..i.." (phaseGates) is less than "..SiegeXMarineExtras.apart.." m away and will be left out."
            end
        end
        return out
    end}
fronts.alienfront={name="alienFront",field="botAlienFrontSpot",who="alien",
    problem=function(at) return SiegeXAlienBots and SiegeXAlienBots.frontProblem and SiegeXAlienBots.frontProblem(at) end,
    notes=function(at) return SiegeXAlienBots and SiegeXAlienBots.frontNotes and SiegeXAlienBots.frontNotes(at) or {} end}
fronts.arcspot={name="arcSpot",field="botArcSiegeSpot",stand="where the bot commander's ARCs should set up in the siege room",radius=12,
    problem=function(at,radius) if SiegeXMarineArcs and SiegeXMarineArcs.spotProblem then return SiegeXMarineArcs.spotProblem(at,radius) end end,
    notes=function() return {} end}
local function frontText(p)
    if not p then return "none set: the bots look for a place themselves" end
    local room=GetLocationForPoint and GetLocationForPoint(Vector(p[1],p[2]+.5,p[3]))
    local name=room and neat(room:GetName() or "") or ""
    return string.format("%s%.4g %.4g %.4g",name~="" and name.." " or "",p[1],p[2],p[3])..(p[4] and string.format(", radius %.4g m",p[4]) or "")
end
local function setFront(kind,words,player)
    local kFront=kind.name
    local map=Shared.GetMapName()
    local label=map..": "..kFront
    local spots=function() return (C.latest()[kind.field] or {})[map] end
    if #words==0 then
        return {label.." is "..frontText(spots())..".","Stand "..(kind.stand or "where the "..kind.who.." bots should build it").." and type map."..kFront.." here. default takes yours out."}
    end
    local value,extra,radius
    local numbers={}
    local here=words[1]:lower()=="here"
    if here then table.remove(words,1)
    elseif words[1]:lower()=="default" and #words==1 then value=false end
    if value==nil then
        for i,word in ipairs(words) do numbers[i]=tonumber((word:gsub(",$",""))) end
        -- A radius behind the place: here 6, or x y z 6.
        if kind.radius and (here and #words==1 or #words==4) then
            radius=tonumber((table.remove(words):gsub(",$","")))
            numbers[#words+1]=nil
            if not radius or not (radius>=3 and radius<=25) then return {"The radius must be a number from 3 to 25. Nothing was changed."} end
        end
        local at,problem=placeFor(words,numbers,player,"map."..kFront.." x y z")
        if not at then return {problem} end
        problem,extra=kind.problem(at,radius or kind.radius)
        if problem then return {"The bots cannot use this place: "..problem..". Nothing was changed."} end
        value={round(at.x),round(at.y),round(at.z),radius}
    end
    local nothing
    local problem=C.editFile(function(data)
        local maps=data.maps==nil and {} or data.maps
        local entry=type(maps)=="table" and (maps[map]==nil and {} or maps[map])
        if type(entry)~="table" then return "\"maps\" in SiegeX.json is not as it should be. Repair it first." end
        if not value and entry[kFront]==nil then nothing=true return "same" end
        entry[kFront]=value or nil
        maps[map]=next(entry)~=nil and entry or nil
        data.maps=next(maps)~=nil and maps or nil
    end)
    if nothing then return {label.." is not in SiegeX.json. It is "..frontText(spots()).."."} end
    if problem then return {problem} end
    local heard=C.reloadHeard()
    local lines={label.." "..(value and "set" or "taken out")..", saved in SiegeX.json. From the next round: "..frontText(spots()).."."}
    if value then
        for _,note in ipairs(extra or kind.notes(Vector(value[1],value[2],value[3]),map)) do lines[#lines+1]=note end
    end
    for i=1,math.min(#heard,4) do lines[#lines+1]=heard[i] end
    return lines
end
local lists={}
lists.phasegates={name="phaseGates",field="botMarineExtraGates",most=C.mostGates,stand="where the marine bots should build one",
    problem=function(at,others,map)
        if not SiegeXMarineExtras then return end
        -- A new front position may wait for the next round: then that one counts, not the one of this round.
        local front=(C.latest().botMarineFrontSpot or {})[map]
        local waits=front and front~=(kSiegeConfig.botMarineFrontSpot or {})[map]
        local problem=SiegeXMarineExtras.problem(at,others,waits and Vector(front[1],front[2],front[3]) or nil)
        return problem,not problem and waits and SiegeXMarineExtras.problem(at,others) and "It counts from the next round, with the new front position." or nil
    end,
    after=function(what)
        if what~="add" then return "What already stands there stays." end
        if SiegeXMarineCommander and not SiegeXMarineCommander() then return "Only a bot in the marines' command chair builds there." end
        local waits=SiegeXMarineExtras and SiegeXMarineExtras.waits and SiegeXMarineExtras.waits()
        return waits and "It comes after the front position: "..waits.."." or nil
    end}
-- Without a list one generator goes beside the Command Station, an empty list means none.
lists.shieldgenerators={name="shieldGenerators",field="startShieldSpots",most=6,stand="where a finished Shield Generator should stand from the start",empty=true,
    none="not set: one goes beside the first Command Station",
    problem=function(at,others)
        for _,other in ipairs(others) do if (other-at):GetLength()<3 then return "it is less than 3 m from another one" end end
    end,
    after=function(what,list,first)
        if kSiegeConfig.startShieldGenerator==false then return "startingShieldGenerator is false, so there are none on any map." end
        if what=="add" and first then return "The one beside the Command Station is no longer put there by itself. Add its place too if you want both." end
        if what=="remove" and #list==0 then return "So there is none on this map. default brings back the one beside the Command Station." end
    end}
lists.arcroute={name="arcRoute",field="botArcSiegeVia",most=10,stand="on the way the ARCs should take, one point after the other in driving order,",
    problem=function(at,others)
        if others[#others] and (others[#others]-at):GetLength()<5 then return "it is less than 5 m from the point before it" end
        local floor=Pathing.GetClosestPoint(at+Vector(0,.5,0))
        if not floor or (floor-at):GetLength()>1.5 then return "an ARC cannot drive there" end
    end,
    after=function(what) if what=="add" then return "They drive through the points in this order, then to their place in the siege room." end end}
local function setList(kind,words,player)
    local kGates=kind.name
    local map=Shared.GetMapName()
    local label=map..": "..kGates
    local list,parts=placeList(kind,map)
    local before=(C.latest()[kind.field] or {})[map]
    if #words==0 then
        local out=wrap(label.." is ",#parts>0 and parts or {not before and kind.none or "none"})
        out[#out+1]="Stand "..kind.stand.." and type map."..kGates.." add. remove takes out the nearest one, default all of them."
        return out
    end
    local what=table.remove(words,1):lower()
    local numbers={}
    for i,word in ipairs(words) do numbers[i]=tonumber((word:gsub(",$",""))) end
    local function stands()
        if not player then return nil,"That works only for a player in the game. Type the numbers instead: add x y z, or remove 1." end
        if player:isa("Commander") then return nil,"Leave the command structure first." end
        if SiegeXPractice and SiegeXPractice.room and SiegeXPractice.inside(player) then return nil,"The practice arena is not part of the map." end
        return player:GetOrigin()
    end
    local shown,at,problem,late
    if what=="add" or what=="here" then
        what="add"
        if #list>=kind.most then return {label..": there are "..#list.." already, and no more can be used. Take one out first."} end
        if #words==0 then
            at,problem=stands()
            if not at then return {problem} end
        elseif #words==3 and #numbers==3 then at=Vector(numbers[1],numbers[2],numbers[3])
        else return {"Type add alone for the place you stand at, or add x y z. Nothing was changed."} end
        local from=at+Vector(0,.5,0)
        local trace=Shared.TraceRay(from,from-Vector(0,4,0),CollisionRep.Move,PhysicsMask.AllButPCs,nil)
        if not (trace.fraction>0 and trace.fraction<1) then return {"There is no floor within 3.5 m below that place. Nothing was changed."} end
        at=trace.endPoint
        local others={}
        for i,p in ipairs(list) do others[i]=Vector(p[1],p[2],p[3]) end
        problem,late=kind.problem(at,others,map)
        if problem then return {(kind.empty and "One cannot stand here: " or "The bots cannot use this place: ")..problem..". Nothing was changed."} end
        list[#list+1]={round(at.x),round(at.y),round(at.z)}
        shown="added"
    elseif what=="remove" then
        if #list==0 then return {label..": there are none."} end
        local index=#words==1 and numbers[1]
        if #words==0 then
            at,problem=stands()
            if not at then return {problem} end
            local best=20
            for i,p in ipairs(list) do
                local d=(Vector(p[1],p[2],p[3])-at):GetLength()
                if d<best then index,best=i,d end
            end
            if not index then return {"None of them is within 20 m of you. "..table.concat(parts,", ")..". remove 1 takes out the first."} end
        end
        if not index or not list[index] then return {"Type remove alone for the nearest one, or its number: "..table.concat(parts,", ")..". Nothing was changed."} end
        shown="removed "..parts[index]
        table.remove(list,index)
    elseif what=="default" and #words==0 then list,shown=nil,"taken out"
    else return {"Type add, remove or default after map."..kGates..". Nothing was changed."} end
    local nothing
    problem=C.editFile(function(data)
        local maps=data.maps==nil and {} or data.maps
        local entry=type(maps)=="table" and (maps[map]==nil and {} or maps[map])
        if type(entry)~="table" then return "\"maps\" in SiegeX.json is not as it should be. Repair it first." end
        if not list and entry[kGates]==nil then nothing=true return "same" end
        -- An empty list only where it means something: SiegeX has places of its own for the map, or puts one by itself.
        if list and #list==0 then list=(kind.empty or C.own[kind.field][map]) and setmetatable({},{__jsontype="array"}) or nil end
        entry[kGates]=list
        maps[map]=next(entry)~=nil and entry or nil
        data.maps=next(maps)~=nil and maps or nil
    end)
    if nothing then return {label.." is not in SiegeX.json."} end
    if problem then return {problem} end
    local heard=C.reloadHeard()
    local now,after=placeList(kind,map)
    local still=(C.latest()[kind.field] or {})[map]
    local lines=wrap(label.." "..shown..", saved in SiegeX.json. Now: ",#after>0 and after or {not still and kind.none or "none"})
    lines[#lines+1]=late or kind.after(what,now,before==nil)
    for i=1,math.min(#heard,4) do lines[#lines+1]=heard[i] end
    return lines
end
-- siegeRooms, siegeRooms2: names of the map's locations. The first list replaces the rooms SiegeX finds by their names, so it
-- begins with those.
local roomLists={siegerooms={name="siegeRooms",field="siegeRoomMaps",other="siegeRooms2",otherField="siegeRoom2Maps"},
    siegerooms2={name="siegeRooms2",field="siegeRoom2Maps",other="siegeRooms",otherField="siegeRoomMaps"}}
local function has(list,room)
    for i,name in ipairs(list or {}) do if plain(name)==plain(room) then return i end end
end
local function countingRooms(kind,map)
    local latest=C.latest()
    local own=(latest[kind.field] or {})[map]
    local list={}
    for i,name in ipairs(own or {}) do list[i]=name end
    if own or kind.name=="siegeRooms2" then return list,own~=nil end
    for _,room in ipairs(GetLocations and GetLocations() or {}) do
        local name=room:GetName() or ""
        if SiegeXIsSiegeRoomName and SiegeXIsSiegeRoomName(name) and not has(list,name) and not has((latest[kind.otherField] or {})[map],name) then list[#list+1]=name end
    end
    table.sort(list)
    return list,false
end
local function setRooms(kind,words,player)
    local map=Shared.GetMapName()
    local label=map..": "..kind.name
    local list,own=countingRooms(kind,map)
    local function names()
        local rooms,mine=countingRooms(kind,map)
        for i,name in ipairs(rooms) do rooms[i]=neat(name) end
        return #rooms>0 and rooms or {"none"},not mine and kind.name=="siegeRooms" and " (found by their names)" or ""
    end
    if #words==0 then
        local now,how=names()
        local out=wrap(label..how.." is ",now)
        out[#out+1]="Stand in a room and type map."..kind.name.." add or remove, or type the room's name behind it. none: no such room, default: take the list out."
        return out
    end
    local what=table.remove(words,1):lower()
    if what=="here" then what="add" end
    local shown
    if what=="add" or what=="remove" then
        local text=table.concat(words," "):gsub("\"","")
        local room=text~="" and plain(text)~="here" and mapRoom(text)
        if text~="" and plain(text)~="here" and not room then return {"This map has no room named \""..text:sub(1,60).."\". Nothing was changed."} end
        if not room then
            if not player then return {"That works only for a player in the game. Type the room's name behind it."} end
            if player:isa("Commander") then return {"Leave the command structure first, or type the room's name."} end
            if SiegeXPractice and SiegeXPractice.room and SiegeXPractice.inside(player) then return {"The practice arena is not part of the map."} end
            local at=GetLocationForPoint(player:GetOrigin()+Vector(0,.5,0))
            room=at and at:GetName() or ""
            if plain(room)=="" then return {"You stand in no named room."} end
        end
        local index=has(list,room)
        if what=="add" then
            if index then return {label..": "..neat(room).." is one already. Nothing was changed."} end
            if has((C.latest()[kind.otherField] or {})[map],room) then return {neat(room).." is on "..kind.other.." already. Take it out there first. Nothing was changed."} end
            list[#list+1]=room
            shown=neat(room).." added"
        else
            if not index then return {label..": "..neat(room).." is not one of them. Nothing was changed."} end
            table.remove(list,index)
            shown=neat(room).." taken out"
        end
        local good,wanted=C.siegeRooms(list)
        if not good then return {kind.name.." must be "..wanted..". Nothing was changed."} end
    elseif what=="none" and #words==0 then list,shown={},"set to none"
    elseif what=="default" and #words==0 then list,shown=nil,"taken out"
    else return {"Type add, remove, none or default after map."..kind.name..". Nothing was changed."} end
    if list then setmetatable(list,{__jsontype="array"}) end
    local nothing
    local problem=C.editFile(function(data)
        local maps=data.maps==nil and {} or data.maps
        local entry=type(maps)=="table" and (maps[map]==nil and {} or maps[map])
        if type(entry)~="table" then return "\"maps\" in SiegeX.json is not as it should be. Repair it first." end
        if not list and entry[kind.name]==nil then nothing=true return "same" end
        entry[kind.name]=list
        maps[map]=next(entry)~=nil and entry or nil
        data.maps=next(maps)~=nil and maps or nil
    end)
    if nothing then return {label.." is not in SiegeX.json."} end
    if problem then return {problem} end
    local heard=C.reloadHeard()
    local now,how=names()
    local lines=wrap(label.." "..shown..", saved in SiegeX.json. From the next round"..how..": ",now)
    if what=="add" and not own and kind.name=="siegeRooms" and #list>1 then lines[#lines+1]="From now on only the rooms on this list count, whatever a room is called." end
    if what=="add" and kind.name=="siegeRooms2" then
        local second=false
        for _,door in ientitylist(Shared.GetEntitiesWithClassname("FuncDoor")) do second=second or tonumber(door.type)==kSecondSiegeDoorType end
        if not second then lines[#lines+1]="This map has no second siege doors, so the list does nothing more than siegeRooms." end
    end
    for i=1,math.min(#heard,4) do lines[#lines+1]=heard[i] end
    return lines
end
local function listMap(map)
    local parts={}
    for _,item in pairs(perMap) do
        local v=current(item,map)
        if v~=nil then parts[#parts+1]=(item.group=="times" and item.name or item.label).." "..show(item,v) end
    end
    local _,rooms=roomList(map)
    if #rooms>0 then parts[#parts+1]=kRooms.." "..table.concat(rooms,", ") end
    -- Only what comes from the file, not what SiegeX has built in.
    local latest,filed=C.latest()
    filed=type(filed)=="table" and type(filed[map])=="table" and filed[map] or {}
    for _,kind in pairs(lists) do
        if filed[kind.name]~=nil then
            local list=placeList(kind,map)
            parts[#parts+1]=kind.name.." "..(#list>0 and #list or "none")
        end
    end
    for _,kind in pairs(roomLists) do
        if filed[kind.name]~=nil then
            local list=countingRooms(kind,map)
            for i,name in ipairs(list) do list[i]=neat(name) end
            parts[#parts+1]=kind.name.." "..(#list>0 and table.concat(list,", ") or "none")
        end
    end
    for _,kind in pairs(fronts) do
        local front=(latest[kind.field] or {})[map]
        if front and front.server then parts[#parts+1]=kind.name.." "..frontText(front) end
    end
    table.sort(parts)
    if #parts==0 then return {"SiegeX.json has nothing of these for "..map..": "..table.concat(times,", ")..", relevancyDistance, doorLook, shieldGeneratorRange, arcRangeInsideSiege, arcRangeOutsideSiege, arcRangeRooms, marineFront, alienFront, phaseGates, arcSpot, arcRoute, shieldGenerators, siegeRooms, siegeRooms2, startingResources, playerIncome, supply, jumpPackBoost, ninjaCloak."} end
    return wrap(map..": ",parts)
end

local function parse(item,words)
    if item.field=="preCombatSkip" then
        local out=setmetatable({},{__jsontype="array"})
        if #words==1 and words[1]:lower()=="none" then return out end
        for i,word in ipairs(words) do
            word=word:gsub(",$","")
            for _,room in ipairs(SiegeXRooms or {}) do if room.name:lower()==word:lower() then out[i]=room.name end end
            if not out[i] then return end
        end
        return out
    end
    if #words>1 then return end
    local word=words[1]:lower()
    local v=tonumber(word)
    if word=="true" or word=="on" or word=="yes" then v=true
    elseif word=="false" or word=="off" or word=="no" then
        v=false
        if (item.field=="botAlienOpening" or item.field=="preCombatDummy") and word=="off" then v=word end
    elseif v==nil then v=word end
    if (item.check(v))==nil then return end
    return v
end

-- Returns the lines to tell him. The player is only needed for "here".
function C.set(text,player)
    local words={}
    for word in string.gmatch(text or "","%S+") do words[#words+1]=word end
    local names={}
    for key in pairs(groups) do names[#names+1]=key end
    table.sort(names)
    local map
    -- map.siege 20 is what the chatbox suggests, map siege 20 works as well.
    local short=words[1] and words[1]:lower():match("^map%.(.+)$")
    if short then map,words[1]=Shared.GetMapName(),short
    elseif words[1] and words[1]:lower()=="map" then map=Shared.GetMapName() table.remove(words,1) end
    if #words==0 then
        if map then return listMap(map) end
        return {kUsage,"To see what there is, type one of: "..table.concat(names,", ")..", map."}
    end
    local word=table.remove(words,1):lower()
    if #words>0 and words[1]=="=" then table.remove(words,1) end
    if word==kRooms:lower() then return setRoom(words,player) end       -- always for the map being played
    if lists[word] then return setList(lists[word],words,player) end   -- so are these
    if roomLists[word] then return setRooms(roomLists[word],words,player) end
    if fronts[word] then return setFront(fronts[word],words,player) end     -- and these
    local item=(map and perMap or known)[word]
    if not item then
        for _,key in ipairs(names) do if key:lower()==word and not map and #words==0 then return listGroup(key) end end
        -- The name alone is enough when only one group has it.
        local found
        for _,other in pairs(map and perMap or known) do
            if other.name:lower()==word then found=found and "more" or other end
        end
        if found=="more" then return {"More than one group has "..word..". Type the group too, as in preCombat.enabled."} end
        item=found
    end
    if not item then return {"There is no setting \""..word:sub(1,40).."\""..(map and " for one map." or "."),"To see what there is, type one of: "..table.concat(names,", ")..", map."} end
    local label=(map and map..": " or "")..(map and item.group=="times" and item.name or item.label)
    if #words==0 then return {label.." is "..show(item,current(item,map))..". Allowed: "..wanted(item).."."} end

    local value
    local remove=#words==1 and words[1]:lower()=="default"
    if not remove then
        value=parse(item,words)
        if value==nil then return {label.." must be "..wanted(item)..". Nothing was changed."} end
    end
    local before,nothing=current(item,map),false
    local problem=C.editFile(function(data)
        local at=data
        local path={}
        if map then path={"maps",map} end
        if item.group and not (map and item.group=="times") then path[#path+1]=item.group end
        local last=steps(item.name)
        local name=table.remove(last)
        for _,key in ipairs(last) do path[#path+1]=key end
        local parents={}
        for i,key in ipairs(path) do
            if at[key]==nil then
                if remove then nothing=true return "same" end
                at[key]={}
            elseif type(at[key])~="table" then return "\""..key.."\" in SiegeX.json is not as it should be. Repair it first." end
            parents[i]={at,key}
            at=at[key]
        end
        -- Its name before there was a devour group.
        local old=remove and item.field=="devourDamage" and data.devourDamage~=nil
        if remove and at[name]==nil and not old then nothing=true return "same" end
        at[name]=value
        if old then data.devourDamage=nil end
        for i=#parents,1,-1 do
            if remove and next(parents[i][1][parents[i][2]])==nil then parents[i][1][parents[i][2]]=nil end
        end
    end)
    if nothing then return {label.." is not in SiegeX.json. It is "..show(item,before).."."} end
    if problem then return {problem} end
    local heard=C.reloadHeard()
    local after=current(item,map)
    local lines={string.format("%s set to %s, was %s. Saved in SiegeX.json.",label,show(item,after),show(item,before))}
    if item.group=="times" and SiegeXTimesProblem then
        local values,maps=C.latest()
        local wrong=SiegeXTimesProblem(GetGamerules and GetGamerules(),values.serverTimes,maps[Shared.GetMapName()])
        if wrong then lines[#lines+1]="On this map it does not fit yet: "..wrong..". Until that is put right, times from the file are left out here." end
    end
    for i=1,math.min(#heard,4) do lines[#lines+1]=heard[i] end
    return lines
end

-- What Shine's chatbox suggests while an admin types: the names, then words that some setting takes. Shine looks for
-- what he has typed anywhere in them, shows the first three and does not say which setting a value is for.
function C.setNames()
    if not C.names then
        C.names={}
        for _,item in pairs(known) do table.insert(C.names,item.label) end
        for _,item in pairs(perMap) do table.insert(C.names,"map."..(item.group=="times" and item.name or item.label)) end
        table.insert(C.names,"map."..kRooms)
        for _,kinds in ipairs({fronts,lists,roomLists}) do
            for _,kind in pairs(kinds) do table.insert(C.names,"map."..kind.name) end
        end
        table.sort(C.names)
    end
    return C.names
end
function C.setValues()
    local out={"true","false","default","normal","axe","random","saved","onos","off","none","voice1","voice2","classic","custom","siegex","map"}
    for _,room in ipairs(SiegeXRooms or {}) do out[#out+1]=room.name end
    out[#out+1]="add"
    out[#out+1]="remove"
    out[#out+1]="here"
    local seen={}
    for _,room in ipairs(GetLocations and GetLocations() or {}) do       -- for arcRangeRooms
        local name=neat(room:GetName() or "")
        if name~="" and not seen[name] then seen[name]=true out[#out+1]=name end
    end
    return out
end
function C.setCommand(client,words,chat) C.answer("Set",C.set,client,chat,words,client and client:GetControllingPlayer()) end
if Event then
    Event.Hook("Console_sx_set",function(client,...)
        if client and not (Shared.GetCheatsEnabled() or Shared.GetDevMode()) then return end
        C.setCommand(client,table.concat({...}," "))
    end)
end
