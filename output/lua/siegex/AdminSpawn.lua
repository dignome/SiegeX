-- An admin stands where a Ninja Cloak or jump pack should lie and types !sxspawn cloak: one lies there, until it is
-- taken or the round ends. With !sxspawn cloak save it is also written into SiegeX.json for this map, so it comes
-- back and is there in every round. !sxspawn drone puts a Drone Carrier there for the round. !sxspawn remove takes away the nearest one of either sort. Server only, loaded
-- after ServerConfig.lua. The command needs Shine, which decides who may use it. Only this and !sxset
-- (AdminSet.lua, through C.editFile) ever write an existing SiegeX.json. Manual: output/MANUAL.txt.
local C=SiegeXServerConfig
if not Server or not C or C.spawn then return end
local kFile,kBackup="config://siegex/SiegeX.json","config://siegex/SiegeX.backup.json"
local kMost,kNear,kReach=50,1,4      -- a map and kind; metres: too close to another; how far remove looks
local kinds={
    cloak={key="ninjaCloaks",label="Ninja Cloak"}, pack={key="jumpPacks",label="Jump pack"},
}
local kUsage="Type cloak, pack or drone for one now, cloak save or pack save to keep it on this map, or remove."
local kMostDrones=4      -- Drone Carriers of the marines at a time

local function read(name)
    local file=GetFileExists(name) and io.open(name,"r")
    if not file then return end
    local text=file:read("*all")
    io.close(file)
    return text
end
local function write(name,text)
    local file=io.open(name,"w+")
    if not file then return false end
    file:write(text)
    io.close(file)
    return read(name)==text
end
local function same(a,b)
    if type(a)~="table" or type(b)~="table" then return a==b or type(a)=="number" and type(b)=="number" and math.abs(a-b)<1e-9 end
    for key,value in pairs(a) do if not same(value,b[key]) then return false end end
    for key in pairs(b) do if a[key]==nil then return false end end
    return true
end

-- The data as text. Names stay in the order the file had them, new ones come last.
local function encode(data,old)
    local function rank(key) return old:find("\""..key.."\"",1,true) or math.huge end
    local function line(v)
        if type(v)=="number" then return string.format("%.14g",v) end
        if type(v)~="table" then return json.encode(v) end
        local meta=getmetatable(v)
        local out={}
        if #v>0 or next(v)==nil and meta and meta.__jsontype=="array" then
            for i,item in ipairs(v) do out[i]=line(item) end
            return #out>0 and "[ "..table.concat(out,", ").." ]" or "[ ]",out,true
        end
        local keys={}
        for key in pairs(v) do keys[#keys+1]=tostring(key) end
        table.sort(keys,function(a,b)
            local x,y=rank(a),rank(b)
            if x~=y then return x<y end
            return a<b
        end)
        for i,key in ipairs(keys) do out[i]=json.encode(key)..": "..line(v[key]) end
        return #out>0 and "{ "..table.concat(out,", ").." }" or "{ }",out,false,keys
    end
    -- What fits stays on one line. The file itself and its maps never do.
    local function block(v,indent,wide)
        local text,out,array,keys=line(v)
        if not out or #out==0 or not wide and #text+#indent<=110 then return text end
        local inner=indent.."  "
        for i=1,#out do
            if array then out[i]=inner..block(v[i],inner)
            else out[i]=inner..json.encode(keys[i])..": "..block(v[keys[i]],inner,indent=="" and keys[i]=="maps") end
        end
        return (array and "[" or "{").."\n"..table.concat(out,",\n").."\n"..indent..(array and "]" or "}")
    end
    return block(data,"",true).."\n"
end

-- Reads the file, lets change(data) alter it, and writes it. Returns what went wrong, if anything did.
function C.editFile(change)
    local old=read(kFile)
    local data=old and json.decode(old)
    if type(data)~="table" then return old and "SiegeX.json is not valid JSON. Repair it first." or "SiegeX.json cannot be read." end
    local problem=change(data)
    if problem then return problem end
    local new=encode(data,old)
    if not same(json.decode(new),data) then return "This SiegeX.json cannot be changed safely. Please add it by hand." end
    if not write(kBackup,old) then return "The backup copy cannot be written, so SiegeX.json was left alone." end
    if not write(kFile,new) then return "SiegeX.json could not be written properly. The old one is in SiegeX.backup.json." end
end
-- The same for this map's entry.
local function edit(map,change)
    return C.editFile(function(data)
        if data.maps==nil then data.maps={} end
        if type(data.maps)~="table" or data.maps[map]~=nil and type(data.maps[map])~="table" then return "\"maps\" in SiegeX.json is not as it should be. Repair it first." end
        local entry=data.maps[map] or {}
        local problem=change(entry)
        if problem then return problem end
        data.maps[map]=next(entry)~=nil and entry or nil
    end)
end

local function point(p) return string.format("[ %.2f, %.2f, %.2f ]",p[1],p[2],p[3]) end
local function away(a,b) return math.sqrt((a[1]-b[1])^2+(a[2]-b[2])^2+(a[3]-b[3])^2) end
-- A kind's list in the file: also one alone without the list round it.
local function listOf(value)
    if type(value)~="table" then return {} end
    if value.at or type(value[1])=="number" then return {value} end
    return value
end
local function placeOf(value)
    local at=type(value)=="table" and (value.at or value)
    if type(at)=="table" and type(at[1])=="number" and type(at[2])=="number" and type(at[3])=="number" then return at end
end

local function remove(map,here)
    -- What was only put there for now, unless something from the file is nearer.
    local key,index,best
    local once,gap=SiegeXNearestOnce(here,kReach)
    local function nearest(entry)
        best=kReach
        for _,kind in pairs(kinds) do
            for i,value in ipairs(listOf(entry[kind.key])) do
                local at=placeOf(value)
                if at and away(at,here)<best then key,index,best=kind.key,i,away(at,here) end
            end
        end
    end
    local gone
    local problem=edit(map,function(entry)
        nearest(entry)
        if once and (not key or gap<best) then return "once" end
        if not key then return "Nothing from SiegeX.json lies within "..kReach.." m. The map's own items cannot be removed." end
        local list=listOf(entry[key])
        gone=placeOf(table.remove(list,index))
        entry[key]=#list>0 and list or nil
    end)
    if once and (problem=="once" or not gone) then
        SiegeXDropOnce(once)
        return {"Removed. It was not in SiegeX.json."}
    end
    if problem then return {problem} end
    C.dropPickup(map,key,gone)
    return {"Removed "..key.." "..point(gone).." from "..map.." and from SiegeX.json."}
end

-- A Drone Carrier for the marines (carrier/DroneCarrier.lua), in front of him so that he does not stand in it.
local function drone(player,save,extra)
    if not DroneCarrier then return {"The Drone Carrier is not loaded on this server."} end
    if save or extra~="" then return {"A Drone Carrier is only for the running round. Type drone alone."} end
    if #GetEntitiesForTeam("DroneCarrier",kTeam1Index)>=kMostDrones then return {"The marines already have "..kMostDrones.." Drone Carriers."} end
    local view=player:GetViewCoords().zAxis
    local ahead=Vector(view.x,0,view.z)
    if ahead:GetLength()<.05 then return {"Look ahead, not straight up or down."} end
    ahead:Normalize()
    local from=player:GetOrigin()+Vector(0,1,0)
    local over=from+ahead*2.5
    local free=Shared.TraceRay(from,over+ahead*.9,CollisionRep.Move,PhysicsMask.AllButPCs,EntityFilterOne(player)).fraction==1
    local trace=free and Shared.TraceRay(over,over-Vector(0,100,0),CollisionRep.Move,PhysicsMask.AllButPCs,EntityFilterAll())
    if not free or trace.fraction<=0 or trace.fraction>=1 then return {"No room in front of you. It needs about 3.5 m."} end
    local half=Vector(1.1,.5,1.1)
    local spot=trace.endPoint+Vector(0,SiegeXCarrier.carrierHover,0)
    if Shared.CollideBox(half,trace.endPoint+Vector(0,.8,0),CollisionRep.Move,PhysicsMask.AllButPCsAndRagdolls,EntityFilterOne(player)) then
        return {"Something is in the way in front of you. Turn or move a few steps."}
    end
    local carrier=CreateEntity(DroneCarrier.kMapName,spot,kTeam1Index)
    if not carrier then return {"It could not be made here."} end
    -- A gift must not use up the marines' supply.
    local team=carrier:GetTeam()
    if carrier.supplyAdded and team and team.RemoveSupplyUsed then
        team:RemoveSupplyUsed(carrier.supplyCost or 0)
        carrier.supplyAdded=false
    end
    SiegeXKeepOnce(carrier)
    return {"Drone Carrier for the marines placed at "..point({spot.x,spot.y,spot.z})..", for this round."}
end

-- Returns the lines to tell him.
function C.spawn(player,words)
    local word,extra,save="","",false
    for w in string.gmatch(string.lower(words or ""),"%S+") do
        if w=="save" then save=true elseif word=="" then word=w else extra=w end
    end
    local kind=kinds[word]
    if word~="" and word~="remove" and word~="drone" and not kind then return {kUsage} end
    if not player then return {"Stand on the spot in the game. This cannot be done from the server console."} end
    if player:isa("Commander") then return {"Leave the command structure first and stand on the spot."} end
    if SiegeXPractice and SiegeXPractice.room and SiegeXPractice.inside(player) then return {"The practice arena is not part of the map."} end
    if word=="drone" then return drone(player,save,extra) end
    local from=player:GetOrigin()+Vector(0,.5,0)
    local trace=Shared.TraceRay(from,from-Vector(0,100,0),CollisionRep.Move,PhysicsMask.AllButPCs,EntityFilterAll())
    if not (trace.fraction>0 and trace.fraction<1) then return {"No floor found below you."} end
    local at={}
    for i,v in ipairs({from.x,trace.endPoint.y,from.z}) do at[i]=math.floor(v*100+.5)/100 end
    local map=Shared.GetMapName()
    if word=="remove" then return remove(map,at) end
    if not kind then return {map..": "..point(at),kUsage} end
    if word=="pack" and not SiegeXRefillPacks then return {"This map brings its own jump pack code, so jump packs cannot be added here."} end
    -- Anything of the kind on the floor here, the map's own too. One that is only there for now makes way for a saved one.
    local lies=SiegeXPickupNear(C.pickups[kind.key],at,kNear,save)
    if lies then return {"One lies here already. Move a step, or use remove first."} end
    if not save then
        if extra~="" then return {"Seconds and once only go with save. Example: "..word.." 90 save"} end
        if not SiegeXSpawnOnce(C.pickups[kind.key],Vector(at[1],at[2]+(word=="cloak" and .1 or 0),at[3])) then return {"It could not be made here."} end
        return {kind.label.." placed at "..point(at)..", until it is taken or the round ends. Add save to keep it on this map."}
    end
    local respawn=60
    if extra=="once" then respawn=false
    elseif extra~="" then
        respawn=tonumber(extra)
        if not respawn or not (respawn>=1 and respawn<=3600) then return {"Seconds must be 1 to 3600, or once for one a round. Example: "..word.." 90 save"} end
    end
    local problem=edit(map,function(entry)
        local list=listOf(entry[kind.key])
        if #list>=kMost then return "This map already has "..kMost.." of these in SiegeX.json." end
        for _,value in ipairs(list) do
            local other=placeOf(value)
            if other and away(other,at)<kNear then return "One lies here already. Move a step, or use remove first." end
        end
        list[#list+1]={at=at,respawn=respawn}
        entry[kind.key]=list
    end)
    if problem then return {problem} end
    local once=SiegeXNearestOnce(at,kNear)
    if once then SiegeXDropOnce(once) end
    C.addPickup(map,kind.key,{at=at,respawn=respawn})
    return {string.format("%s placed at %s and saved for %s, %s.",kind.label,point(at),map,respawn and string.format("back %g seconds after it is taken",respawn) or "one a round")}
end

function C.answer(what,fn,client,chat,...)
    local ok,lines=pcall(fn,...)
    if not ok then lines={"failed: "..tostring(lines)} end
    local who=client and client:GetControllingPlayer()
    for _,text in ipairs(lines) do
        Shared.Message("[siegex] "..what.." ("..(who and who:GetName() or "server console").."): "..text)
        if client and chat then Shine:NotifyColour(client,255,160,0,"SiegeX: "..text)
        elseif client then ServerAdminPrint(client,"SiegeX: "..text) end
    end
end
function C.spawnCommand(client,words,chat) C.answer("Spawn",C.spawn,client,chat,client and client:GetControllingPlayer(),words) end
