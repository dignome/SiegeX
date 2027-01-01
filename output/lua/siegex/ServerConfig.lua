-- siegex/SiegeX.json in the server's config folder: what a server operator may set. Server only, loaded at the end of sg_Config.lua, so every
-- other file already sees the operator's values. Read again at every map change and by sx_reload. A value that makes no
-- sense is left out and named in the server log; everything not in the file keeps SiegeX's default.
-- Door times (front, siege, siege2, suddenDeath; for all maps in "times", per map in "maps") are applied by ServerTimes.lua. Manual: output/MANUAL.txt.
if not Server or SiegeXServerConfig or not GetFileExists or not io then return end
if not json then Script.Load("lua/dkjson.lua") end

local kFile="config://siegex/SiegeX.json"
local kDefaultFile="SiegeX.default.json"          -- beside MANUAL.txt. Copied to the config folder when there is no SiegeX.json
local C={maps={},spots={marineFront="botMarineFrontSpot",alienFront="botAlienFrontSpot",arcSpot="botArcSiegeSpot",arcRoute="botArcSiegeVia",siegeRooms="siegeRoomMaps",siegeRooms2="siegeRoom2Maps",shieldGenerators="startShieldSpots",arcRangeRooms="arcRangeRooms",phaseGates="botMarineExtraGates"},
    pickups={ninjaCloaks="siegeninjacloakdrop",jumpPacks="siegejumppackdrop"},
    other={startingResources="startingMaps",playerIncome="incomeMaps",supply="supplyMaps",jumpPackBoost="jumpPackMaps",ninjaCloak="ninjaMaps"},
    nested={supply=true}}       -- further names in a map's entry that are not door times
C.numbers={relevancyDistance="relevancyMaps",arcRangeOutsideSiege="arcRangeMaps",arcRangeInsideSiege="arcRangeInsideMaps",shieldGeneratorRange="shieldRangeMaps",doorLook="doorLookMaps"}
SiegeXServerConfig=C
local config=kSiegeConfig
-- Both teams' limit in sg_Config.lua, for each by itself (TeamSupply.lua).
for _,side in ipairs({"Marines","Aliens"}) do
    config["supply"..side.."Start"]=tonumber(side=="Marines" and config.teamSupplyMarines or config.teamSupply) or 200
    config["supply"..side.."PerBase"]=tonumber(config.teamSupplyPerBase) or 40
end

local heard          -- while an admin's reload runs: what it says goes to him as well
function C.say(text)
    if heard then heard[#heard+1]=text end
    Shared.Message("[siegex] SiegeX.json: "..text)
end
local say=C.say

local function whole(name)
    local file=GetFileExists(name) and io.open(name,"r")
    if not file then return end
    local text=file:read("*all")
    io.close(file)
    return text
end

-- The file's content, or nil when it is of no use. A file that is there is only ever read. Without one the default
-- file is copied to its place and used.
local function read(instead)
    local text
    if GetFileExists(kFile) then
        text=whole(kFile)
        if not text then say("cannot be opened, "..instead) return end
    else
        text=whole(kDefaultFile)
        if not text then say("does not exist, and "..kDefaultFile.." is missing from the mod. Nothing is set") return {} end
        local file=io.open(kFile,"w+")
        if file then
            file:write(text)
            io.close(file)
            say("created in the server's config/siegex folder")
        else say("cannot be created. Make a folder named siegex in the server's config folder. The default file is used") end
    end
    local data,_,problem=json.decode(text)
    if type(data)~="table" then
        say("is not valid JSON, "..instead..". "..tostring(problem or ""))
        return
    end
    return data
end

-- What a setting may be. Each gives the value to use, or nil and what was expected.
local function number(least,most,whole,zero)
    return function(v)
        if type(v)=="number" and (v>=least and v<=most or zero and v==0) and (not whole or v%1==0) then return v end
        return nil,(whole and "a whole number" or "a number").." from "..least.." to "..most..(zero and ", or 0" or "")
    end
end
local function switch(v)
    if type(v)=="boolean" then return v end
    return nil,"true or false"
end
-- Seconds, or false for "no such limit".
local function secondsOrOff(v)
    if v==false or type(v)=="number" and v>=0 and v<=600 then return v end
    return nil,"a number from 0 to 600, or false"
end
local function names(v)
    local ok=type(v)=="table"
    for key,name in pairs(ok and v or {}) do ok=ok and type(key)=="number" and type(name)=="string" end
    if ok then return v end
    return nil,"a list of arena names, [ \"Hollow\" ]"
end
local function devourMode(v)
    if v=="random" then return v end
    if v=="axe" or v=="normal" then return v=="axe" end
    return nil,"\"normal\", \"axe\" or \"random\""
end
local function opening(v)
    if v=="saved" or v=="onos" or v=="off" then return v end
    return nil,"\"saved\", \"onos\" or \"off\""
end
local function dummy(v)
    if v=="off" or v=="still" or v=="attack" then return v end
    return nil,"\"off\", \"still\" or \"attack\""
end
local function announcer(v)
    if v=="voice1" or v=="voice2" or v=="classic" or v=="custom" then return v end
    return nil,"\"voice1\", \"voice2\", \"classic\" or \"custom\""
end
local function doorLook(v)
    if v=="siegex" or v=="map" then return v end
    return nil,"\"siegex\" or \"map\""
end
local function point(v,most)
    if type(v)~="table" or #v<3 or #v>(most or 3) then return end
    local out={server=true}
    for i=1,#v do
        if type(v[i])~="number" or math.abs(v[i])>5000 then return end
        out[i]=v[i]
    end
    return out
end
-- Location names. They go to the clients in one text of 256 characters (SiegeRooms.lua).
local function rooms(v)
    local list,size=type(v)=="table" and {} or nil,0
    for key,name in pairs(list and v or {}) do
        if type(key)~="number" or type(name)~="string" or name=="" or name:find("%c") then list=nil break end
        list[key]=name
        size=size+#name+1
    end
    return size<=120 and list or nil,"a list of location names, [ \"Siege Room\", \"Siege Hall\" ], 120 characters in all"
end
-- Ranges by location name. They go to the clients in one text of 256 characters (ArcRange.lua).
local function roomRanges(v)
    local list,size=type(v)=="table" and {} or nil,0
    for name,range in pairs(list and v or {}) do
        if type(name)~="string" or name=="" or name:find("%c") or type(range)~="number" or range<8 or range>26 then list=nil break end
        list[name]=range
        size=size+#name+7
    end
    return size<=250 and list or nil,"location names with a number from 8 to 26, { \"Marine Hall\": 13 }, 250 characters in all with 7 more for each room"
end
C.roomRanges,C.siegeRooms=roomRanges,rooms       -- AdminSet.lua
local function points(most)
    return function(v)
        if type(v)=="table" and type(v[1])=="number" then v={v} end        -- one alone, without the list round it
        local list=type(v)=="table" and #v<=most and {server=true} or nil
        for key,at in pairs(list and v or {}) do
            local p=type(key)=="number" and point(at)
            if not p then list=nil break end
            list[key]=p
        end
        return list,"a list of up to "..most.." points, [ [ x, y, z ], [ x, y, z ] ]"
    end
end
C.mostGates=4                 -- AdminSet.lua
local places={
    arcRangeRooms=roomRanges,
    shieldGenerators=points(6),phaseGates=points(C.mostGates),
    siegeRooms=rooms,siegeRooms2=rooms,
    marineFront=function(v) return point(v),"[ x, y, z ]" end,
    alienFront=function(v) return point(v),"[ x, y, z ]" end,
    arcSpot=function(v)
        local p=point(v,4)
        if p and p[4] and (p[4]<3 or p[4]>25) then p=nil end
        return p,"[ x, y, z ] or [ x, y, z, radius from 3 to 25 ]"
    end,
    arcRoute=function(v)
        local list=type(v)=="table" and {server=true} or nil
        for key in pairs(list and v or {}) do
            local p=type(key)=="number" and point(v[key])
            if not p then list=nil break end
            list[key]=p
        end
        return list,"a list of points, [ [ x, y, z ], [ x, y, z ] ]"
    end,
}

-- Ninja Cloaks and jump packs to put on a map: points, or { at, respawn } with seconds, or false for one a round.
local kMostPickups=50
local kPickupForm="[ x, y, z ] or { \"at\": [ x, y, z ], \"respawn\": seconds from 1 to 3600, or false }"
local function pickups(map,name,value,out)
    if type(value)~="table" or #value==0 and not value.at and next(value)~=nil then say(map..": "..name.." must be a list of "..kPickupForm..". Ignored") return end
    -- One alone, without the list round it.
    if value.at or type(value[1])=="number" and type(value[2])=="number" then value={value} end
    for i=1,#value do
        local v=value[i]
        local at=type(v)=="table" and point(v.at or v)
        local respawn=60
        if at and v.respawn~=nil then respawn=v.respawn end
        local good=respawn==false or type(respawn)=="number" and respawn>=1 and respawn<=3600
        for key in pairs(at and v.at and v or {}) do good=good and (key=="at" or key=="respawn") end
        if not at or not good then say(string.format("%s: %s number %d must be %s. Ignored",map,name,i,kPickupForm))
        elseif i>kMostPickups then say(string.format("%s: %s has more than %d entries. The rest is ignored",map,name,kMostPickups)) break
        else out[#out+1]={mapName=C.pickups[name],label=name,at=at,delay=respawn or nil,timed=respawn~=false} end
    end
end

local sections={
    startingResources={
        useMap={"startingUseMap",switch},
        team={"startingTeamOverride",number(0,2000,true)},
        player={"startingPlayerOverride",number(0,100,true)},
        freeUntilFront={"startingFree",switch},
    },
    playerIncome={
        enabled={"playerIncome",switch},
        perTower={"playerIncomePerTower",number(0,5)},
    },
    preCombat={
        enabled={"preCombatEnabled",switch},
        share={"preCombatShare",number(0.05,1)},
        minPlayers={"preCombatMin",number(1,50,true)},
        maxPlayers={"preCombatMax",number(1,50,true)},
        afkSeconds={"preCombatAFK",number(10,600,false,true)},
        protectionSeconds={"preCombatProtection",number(0,60)},
        respawnSeconds={"preCombatRespawn",number(0,30)},
        endBeforeFront={"preCombatEndBefore",number(10,180)},
        medpackSeconds={"preCombatMedSeconds",number(5,300,false,true)},
        dummy={"preCombatDummy",dummy},
        skip={"preCombatSkip",names},
    },
    supply={
        ["marines.start"]={"supplyMarinesStart",number(0,2000,true)},
        ["marines.perBase"]={"supplyMarinesPerBase",number(0,500,true)},
        ["aliens.start"]={"supplyAliensStart",number(0,2000,true)},
        ["aliens.perBase"]={"supplyAliensPerBase",number(0,500,true)},
    },
    commanderReturn={
        enabled={"commanderReturn",switch},
        seconds={"commanderReturnSeconds",number(5,600)},
    },
    jumpPackBoost={
        speed={"jumpPackSpeed",number(6,20)},
        lift={"jumpPackLift",number(3,12)},
        count={"jumpPackCount",number(1,10,true)},
        recharge={"jumpPackRecharge",number(1,60)},
    },
    ninjaCloak={
        duration={"ninjaDuration",number(5,120)},
        recharge={"ninjaRecharge",number(0,300)},
        touchRange={"ninjaTouchRange",number(.5,5)},
        limitWeapons={"ninjaLimitWeapons",switch},
    },
    devour={
        mode={"devourAxe",devourMode},
        axeChance={"devourAxeChance",number(0,1)},
        axeDamage={"devourDamage",number(1,1000)},
        axeSelfDamage={"devourSelfDamage",number(0,1000)},
    },
    bots={
        arcs={"botArcSiegeCount",number(1,6,true)},
        frontSentries={"botMarineFrontSentries",number(0,3,true)},
        frontPortals={"botMarineFrontPortals",number(0,4,true)},
        frontLab={"botMarineFrontLab",switch},
        fastLabs={"botMarineFastLabs",switch},
        labsReady={"botMarineLabsReady",number(0,900)},
        jetpacksBefore={"botMarineJetpacksBefore",secondsOrOff},
        guardShare={"botMarineGuardShare",number(0,1)},
        exosAfterFront={"botMarineExosAfterFront",switch},
        alienOpening={"botAlienOpening",opening},
        alienBuilders={"botAlienBuilders",number(0,1)},
        onosHealth={"botOnosHealth",number(.1,1)},
        alienAttackLead={"botAlienAttackLead",number(45,600)},
        hiveDefenders={"botAlienHiveDefenders",number(0,1)},
        flankTunnel={"botAlienFlank",switch},
        flankAfter={"botAlienFlankAfter",number(30,900)},
        lerkBite={"botLerkBiteAim",number(0,100)},
        lerkSpikes={"botLerkSpikeAim",number(0,100)},
        lerkHeight={"botLerkFightHeight",number(0,30)},
        lerkShotgun={"botLerkShotgunRange",number(0,30)},
        log={"botDebug",number(0,2,true)},
    },
}
local single={
    startingShieldGenerator={"startShieldGenerator",switch},
    shieldGeneratorRange={"shieldGeneratorRange",number(3,40)},
    gorgeGroup={"gorgeGroup",switch},
    announcer={"announcer",announcer},
    relevancyDistance={"relevancyDistance",number(40,100)},
    doorLook={"doorLook",doorLook},
    arcRangeOutsideSiege={"arcRangeOutsideSiege",number(8,26)},
    arcRangeInsideSiege={"arcRangeInsideSiege",number(8,26)},
}
-- What a reload may change in a running round. The rest waits for the next one: an arena opens only at its start, the
-- bots have built their front, and a door time moved now could open the doors at once.
local live={botMarineExtraGates=true,shieldGeneratorRange=true,shieldRangeMaps=true,jumpPackSpeed=true,jumpPackLift=true,jumpPackCount=true,jumpPackRecharge=true,jumpPackMaps=true,ninjaDuration=true,ninjaRecharge=true,ninjaTouchRange=true,ninjaLimitWeapons=true,ninjaMaps=true,announcer=true,arcRangeOutsideSiege=true,arcRangeMaps=true,arcRangeInsideSiege=true,arcRangeInsideMaps=true,arcRangeRooms=true,numbersGiven=true,gorgeGroup=true,commanderReturn=true,commanderReturnSeconds=true,preCombatShare=true,preCombatMin=true,preCombatMax=true,preCombatAFK=true,preCombatProtection=true,preCombatRespawn=true,preCombatDummy=true,preCombatMedSeconds=true,preCombatEndBefore=true,devourDamage=true,devourSelfDamage=true,devourAxe=true,devourAxeChance=true,
    botArcSiegeCount=true,botMarineFrontSentries=true,botMarineFrontPortals=true,botMarineFrontLab=true,botMarineFastLabs=true,botMarineLabsReady=true,botMarineJetpacksBefore=true,botMarineGuardShare=true,botMarineExosAfterFront=true,botAlienOpening=true,botAlienBuilders=true,botOnosHealth=true,botAlienAttackLead=true,botAlienHiveDefenders=true,botAlienFlank=true,botAlienFlankAfter=true,botLerkBiteAim=true,botLerkSpikeAim=true,botLerkFightHeight=true,botLerkShotgunRange=true,botDebug=true,botMarineLog=true}
C.sections,C.single=sections,single       -- AdminSet.lua
local labels={}
for key,list in pairs(sections) do for name,setting in pairs(list) do labels[setting[1]]=key.."."..name end end
for key,setting in pairs(single) do labels[setting[1]]=key end

-- SiegeX's own values, as they were before the file.
local own={botMarineLog=config.botMarineLog}
for field in pairs(labels) do own[field]=config[field] end
for _,field in pairs(C.spots) do own[field]=config[field] or {} end
C.own=own                     -- AdminSet.lua
local ownRanges={arcRangeMaps=config.arcRangeMaps or {},arcRangeInsideMaps=config.arcRangeInsideMaps or {}}
local function defaults()
    local out={serverPickups={},serverTimes={},startingMaps={},incomeMaps={},supplyMaps={},relevancyMaps={},doorLookMaps={},arcRangeMaps={},arcRangeInsideMaps={},shieldRangeMaps={},jumpPackMaps={},ninjaMaps={},numbersGiven={}}
    for field,list in pairs(ownRanges) do for map,range in pairs(list) do out[field][map]=range end end
    for field,value in pairs(own) do out[field]=value end
    for _,field in pairs(C.spots) do
        out[field]={}
        for map,entry in pairs(own[field]) do out[field][map]=entry end
    end
    return out
end

local function take(config,set,label,setting,value)
    local new,wanted=setting[2](value)
    if new==nil then say(label.." must be "..wanted..". Ignored") return end
    config[setting[1]]=new
    set[#set+1]=label
end

-- "supply" has a group for each team: { marines={ start=1 } } becomes { ["marines.start"]=1 }.
local function flat(key,value)
    if not C.nested[key] or type(value)~="table" then return value end
    local out={}
    for name,v in pairs(value) do
        if type(v)=="table" then for inner,w in pairs(v) do out[tostring(name).."."..tostring(inner)]=w end
        elseif name=="marines" or name=="aliens" then say(key.."."..name.." needs { }. Ignored")
        else out[name]=v end
    end
    return out
end

-- The defaults with the file's values over them, the file's maps, and the names of what it sets.
local function build(data)
    local config,maps,set=defaults(),{},{}
    for key,value in pairs(data) do
        if sections[key] then
            if type(value)~="table" then say(key.." needs { }. Ignored")
            else
                for name,v in pairs(flat(key,value)) do
                    local label=key.."."..tostring(name)
                    if sections[key][name] then take(config,set,label,sections[key][name],v)
                    else say("unknown name \""..label.."\", ignored") end
                end
            end
        elseif single[key] then take(config,set,key,single[key],value)
        elseif key=="devourDamage" then     -- its name before there was a devour group
            if type(data.devour)~="table" or data.devour.axeDamage==nil then take(config,set,key,sections.devour.axeDamage,value) end
        elseif key=="times" then
            if type(value)=="table" then config.serverTimes=value else say("times needs { }. Ignored") end
        elseif key=="maps" then
            if type(value)=="table" then maps=value else say("maps needs { }. Ignored") end
        elseif key~="help" and key~="example" then
            say("unknown name \""..tostring(key).."\", ignored")
        end
    end
    -- Only one of the two given: it wins over the default of the other.
    if config.preCombatMin>config.preCombatMax then
        local p=type(data.preCombat)=="table" and data.preCombat or {}
        if p.maxPlayers==config.preCombatMax then config.preCombatMin=config.preCombatMax
        else config.preCombatMax=config.preCombatMin end
    end
    -- The bot commander's lines in the server log go with the bot log.
    config.botMarineLog=config.botDebug>0
    for map,entry in pairs(maps) do
        for name,field in pairs(type(entry)=="table" and C.spots or {}) do
            if entry[name]~=nil then
                local new,wanted=places[name](entry[name])
                if new then config[field][map]=new
                else say(tostring(map)..": "..name.." must be "..wanted..". Ignored") end
            end
        end
        local list={}
        for _,name in ipairs({"ninjaCloaks","jumpPacks"}) do
            if type(entry)=="table" and entry[name]~=nil then pickups(tostring(map),name,entry[name],list) end
        end
        if #list>0 then config.serverPickups[map]=list end
        for name,field in pairs(C.numbers) do
            if type(entry)=="table" and entry[name]~=nil then
                local new,wanted=single[name][2](entry[name])
                if new then config[field][map]=new config.numbersGiven[name.."/"..map]=true     -- so not SiegeX's own (ArcRange.lua)
                else say(tostring(map)..": "..name.." must be "..wanted..". Ignored") end
            end
        end
        for group,field in pairs(C.other) do
            local given=type(entry)=="table" and entry[group]
            if given and type(given)~="table" then say(tostring(map)..": "..group.." needs { }. Ignored") given=nil end
            for name,v in pairs(flat(group,given or {})) do
                local setting=sections[group][name]
                local label=tostring(map)..": "..group.."."..tostring(name)
                if not setting then say("unknown name \""..label.."\", ignored")
                else
                    local new,wanted=setting[2](v)
                    if new==nil then say(label.." must be "..wanted..". Ignored")
                    else
                        config[field][map]=config[field][map] or {}
                        config[field][map][name]=new
                    end
                end
            end
        end
    end
    table.sort(set)
    return config,maps,set
end
local function load(instead)
    local ok,data=pcall(read,instead)
    if not ok then say("could not be read, "..instead..". "..tostring(data)) return end
    if not data then return end
    local fine,values,maps,set=pcall(build,data)
    if not fine then say("stopped at an error, "..instead..": "..tostring(values)) return end
    return values,maps,set
end

do
    local values,maps,set=load("the defaults are used")
    for field,value in pairs(values or {}) do config[field]=value end
    C.maps=maps or C.maps
    if set and #set>0 then say("set "..table.concat(set,", ")) end
end

local function same(a,b)
    if type(a)~="table" or type(b)~="table" then return a==b end
    for key,value in pairs(a) do if not same(value,b[key]) then return false end end
    for key in pairs(b) do if a[key]==nil then return false end end
    return true
end
local waiting
function C.reload()
    local values,maps=load("the settings in use stay")
    if not values then return end
    local now,later,change={},{},{}
    -- Pre-combat can be switched off in the middle of a round (P.tick in precombat/Server.lua then sends everybody back
    -- and takes the arena and its portals away), but not on: an arena opens only at the start of one.
    local ends=config.preCombatEnabled and not values.preCombatEnabled
    for field,label in pairs(labels) do
        if not same(config[field],values[field]) then
            table.insert((live[field] or ends and field=="preCombatEnabled") and now or C.numbers[field] and change or later,label)
        end
    end
    local map=Shared.GetMapName()
    -- What only a map change can bring, and the rest of the map's entry.
    local function rest(entry)
        if type(entry)~="table" then return entry end
        local out={}
        for name,value in pairs(entry) do if not C.numbers[name] and name~="arcRangeRooms" and name~="phaseGates" and name~="jumpPackBoost" and name~="ninjaCloak" then out[name]=value end end
        return next(out) and out or nil
    end
    for name,field in pairs(C.numbers) do
        if not same((config[field] or {})[map],values[field][map]) then table.insert(live[field] and now or change,map.."."..name) end
    end
    if not same((config.arcRangeRooms or {})[map],values.arcRangeRooms[map]) then table.insert(now,map..".arcRangeRooms") end
    if not same((config.jumpPackMaps or {})[map],values.jumpPackMaps[map]) then table.insert(now,map..".jumpPackBoost") end
    if not same((config.ninjaMaps or {})[map],values.ninjaMaps[map]) then table.insert(now,map..".ninjaCloak") end
    if not same((config.botMarineExtraGates or {})[map],values.botMarineExtraGates[map]) then table.insert(now,map..".phaseGates") end
    if not same(config.serverTimes,values.serverTimes) then table.insert(later,"times") end
    if not same(rest(C.maps[map]),rest(maps[map])) then table.insert(later,map) end
    local logs=config.botDebug~=values.botDebug
    local moved=config.preCombatEndBefore~=values.preCombatEndBefore
    for field in pairs(live) do config[field]=values[field] end
    if ends then config.preCombatEnabled=false end
    if logs and SiegeXBotDebug and SiegeXBotDebug.set then SiegeXBotDebug.set(values.botDebug) end
    waiting={values=values,maps=maps}
    table.sort(now) table.sort(later) table.sort(change)
    local text={}
    if #now>0 then text[1]="In use now: "..table.concat(now,", ") end
    if #later>0 then text[#text+1]="From the next round: "..table.concat(later,", ") end
    if #change>0 then text[#text+1]="From the next map change: "..table.concat(change,", ") end
    say("reloaded. "..(#text>0 and table.concat(text,". ") or "Nothing changes on this map"))
    if ends and SiegeXPractice and SiegeXPractice.room then say("Pre-combat ends now. Everybody in it goes back to his base")
    elseif moved and SiegeXPractice and SiegeXPractice.room and SiegeXPractice.closesAt then
        say(string.format("Pre-combat ends in %d seconds",math.max(0,math.ceil(SiegeXPractice.closesAt(GetGamerules())-Shared.GetTime()))))
    end
end
-- The settings and map entries as they are, with what waits for the next round.
function C.latest()
    if waiting then return waiting.values,waiting.maps end
    return config,C.maps
end
-- Called before a round is set up.
function C.nextRound(rules)
    if not waiting then return end
    for field,value in pairs(waiting.values) do config[field]=value end
    C.maps,waiting=waiting.maps,nil
    if SiegeXPractice and SiegeXPractice.deal then SiegeXPractice.deal() end
    SiegeXApplyServerTimes(rules)
    rules.sxServerSpots=nil     -- the positions go to the floor once the old round's buildings are gone
end
-- For a player the answer goes to his console, or to his chat when he asked there.
function C.reloadHeard()
    heard={}
    local ok,problem=pcall(C.reload)
    if not ok then say("reload failed: "..tostring(problem)) end
    local lines=heard
    heard=nil
    return lines
end
local function command(client,chat)
    local lines=C.reloadHeard()
    for i=1,client and math.min(#lines,6) or 0 do
        if chat then Shine:NotifyColour(client,255,160,0,"SiegeX.json: "..lines[i])
        else ServerAdminPrint(client,"SiegeX.json: "..lines[i]) end
    end
end
if Event then
    Event.Hook("Console_sx_reload",function(client)
        if client and not (Shared.GetCheatsEnabled() or Shared.GetDevMode()) then return end
        command(client)
    end)
end
-- With Shine its admins may do it as players: sh_siegex_reload in the console, !sxreload in chat. Shine
-- checks the player's group before it calls this. Registered at the first tick, when Shine is up.
local function shineCommand()
    local shine=rawget(_G,"Shine")
    if C.shine or not shine or not shine.RegisterCommand then return end
    C.shine=shine:RegisterCommand("sh_siegex_reload","sxreload",function(client)
        command(client,client and shine.IsCommandFromChat and shine:IsCommandFromChat())
    end)
    if C.shine and C.shine.Help then C.shine:Help("Reads SiegeX.json again.") end
    -- sh_siegex_set, !sxset: AdminSet.lua.
    if C.setCommand then
        local set=shine:RegisterCommand("sh_siegex_set","sxset",function(client,name,value)
            C.setCommand(client,(name or "").." "..(value or ""),client and shine.IsCommandFromChat and shine:IsCommandFromChat())
        end)
        if set and set.AddParam then
            set:AddParam{Type="string",Optional=true,Default="",Help="setting",AutoCompletions=C.setNames}
            set:AddParam{Type="string",Optional=true,TakeRestOfLine=true,Default="",Help="value or default",AutoCompletions=C.setValues}
        end
        if set and set.Help then set:Help("Shows or changes a setting in SiegeX.json.") end
    end
    -- sh_siegex_endcombat, !sxendcombat: AdminEndPrecombat.lua.
    if C.endPrecombatCommand then
        local over=shine:RegisterCommand("sh_siegex_endcombat","sxendcombat",function(client,word)
            C.endPrecombatCommand(client,word,client and shine.IsCommandFromChat and shine:IsCommandFromChat())
        end)
        if over and over.AddParam then over:AddParam{Type="string",Optional=true,TakeRestOfLine=true,Default="",Help="now, to skip the warning"} end
        if over and over.Help then over:Help("Ends pre-combat for this round, after a warning of ten seconds.") end
    end
    -- sh_siegex_spawn, !sxspawn: AdminSpawn.lua.
    if not C.spawnCommand then return end
    local spawn=shine:RegisterCommand("sh_siegex_spawn","sxspawn",function(client,words)
        C.spawnCommand(client,words,client and shine.IsCommandFromChat and shine:IsCommandFromChat())
    end)
    if spawn and spawn.AddParam then spawn:AddParam{Type="string",Optional=true,TakeRestOfLine=true,Default="",Help="cloak or pack (with save to keep it), drone, or remove"} end
    if spawn and spawn.Help then spawn:Help("Puts an item where you stand. With save it is kept in SiegeX.json for this map.") end
end

-- Positions may be given at floor or eye height. Once the map stands, put this map's on the floor below.
local function drop(p)
    local from=Vector(p[1],p[2]+.5,p[3])
    local trace=Shared.TraceRay(from,from-Vector(0,4,0),CollisionRep.Move,PhysicsMask.AllButPCs,nil)
    if trace.fraction>0 and trace.fraction<1 then p[2]=trace.endPoint.y return true end
end
-- An item an admin has just put into the file or taken out of it (AdminSpawn.lua): also in what is in use and in what
-- a reload has waiting, so that nothing else in the file is read again.
local function lists(map)
    local out={config}
    if waiting then out[2]=waiting.values end
    for i,values in ipairs(out) do
        values.serverPickups=values.serverPickups or {}
        values.serverPickups[map]=values.serverPickups[map] or {}
        out[i]=values.serverPickups[map]
    end
    return out
end
local function eachMaps(map,key,change)
    for _,maps in ipairs({C.maps,waiting and waiting.maps or nil}) do
        local entry=type(maps[map])=="table" and maps[map] or {}
        local list=type(entry[key])=="table" and entry[key] or {}
        if list.at or type(list[1])=="number" then list={list} end
        change(list)
        entry[key]=#list>0 and list or nil
        maps[map]=next(entry)~=nil and entry or nil
    end
end
function C.addPickup(map,key,value)
    local new={mapName=C.pickups[key],label=key,at=value.at,delay=value.respawn or nil,timed=value.respawn~=false}
    for _,list in ipairs(lists(map)) do list[#list+1]=new end
    eachMaps(map,key,function(list) list[#list+1]=value end)
    if SiegeXAddServerPickup then
        SiegeXAddServerPickup({mapName=new.mapName,origin=Vector(value.at[1],value.at[2]+(key=="ninjaCloaks" and .1 or 0),value.at[3]),
            delay=new.delay,timed=new.timed})
    end
end
function C.dropPickup(map,key,at)
    local function drop(list)
        for i=#list,1,-1 do
            local p=type(list[i])=="table" and (list[i].at or list[i]) or {}
            if (list[i].label or key)==key and p[1]==at[1] and p[2]==at[2] and p[3]==at[3] then table.remove(list,i) return end
        end
    end
    for _,list in ipairs(lists(map)) do drop(list) end
    eachMaps(map,key,drop)
    if SiegeXDropServerPickup then SiegeXDropServerPickup(C.pickups[key],at[1],at[2],at[3]) end
end
function C.mapReady()
    local ok,problem=pcall(shineCommand)
    if not ok then say("no Shine command: "..tostring(problem)) end
    local map=Shared.GetMapName()
    for name,field in pairs(C.spots) do
        local entry=config[field] and config[field][map]
        if entry and entry.server and name~="arcRangeRooms" and name~="phaseGates" then
            for _,p in ipairs((name=="arcRoute" or name=="shieldGenerators") and entry or {entry}) do
                local found=drop(p)
                say(string.format("%s: %s %.1f %.1f %.1f%s",map,name,p[1],p[2],p[3],found and "" or ", no floor found within 3.5 m below"))
            end
        end
    end
    local there
    for _,name in ipairs({"siegeRooms","siegeRooms2"}) do
        local rooms=config[C.spots[name]] and config[C.spots[name]][map]
        if rooms and GetLocations then
            if not there then
                there={}
                for _,room in ipairs(GetLocations()) do there[string.lower(room:GetName() or "")]=true end
            end
            for _,room in ipairs(rooms) do
                if not there[string.lower(room)] then say(map..": "..name..": this map has no location named \""..room.."\"") end
            end
            say(map..": "..name..": "..(#rooms>0 and table.concat(rooms,", ") or "none"))
        end
    end
    if SiegeXRefillPacks==false and (config.jumpPackMaps or {})[map] then say(map.." brings its own jump pack code, jumpPackBoost is ignored") end
    if SiegeXServerPickups then
        local list,count={},{ninjaCloaks=0,jumpPacks=0}
        for _,new in ipairs(config.serverPickups and config.serverPickups[map] or {}) do
            local p={new.at[1],new.at[2],new.at[3]}
            if new.label=="jumpPacks" and not SiegeXRefillPacks then
                if count.jumpPacks==0 then say(map.." brings its own jump pack code, jumpPacks is ignored") end
                count.jumpPacks=count.jumpPacks-1
            elseif not drop(p) then
                say(string.format("%s: %s at %.1f %.1f %.1f not placed, no floor found within 3.5 m below",map,new.label,p[1],p[2],p[3]))
            else
                if new.label=="ninjaCloaks" then p[2]=p[2]+.1 end      -- it lies on its side: its middle, not its underside
                count[new.label]=count[new.label]+1
                list[#list+1]={mapName=new.mapName,origin=Vector(p[1],p[2],p[3]),delay=new.delay,timed=new.timed}
            end
        end
        SiegeXServerPickups(list)
        for _,name in ipairs({"ninjaCloaks","jumpPacks"}) do
            if count[name]>0 then say(string.format("%s: %s placed %d",map,name,count[name])) end
        end
    end
    local known,left={},#(SiegeXRooms or {})
    for _,room in ipairs(SiegeXRooms or {}) do known[string.lower(room.name)]=true end
    for _,name in ipairs(left>0 and config.preCombatSkip or {}) do
        local key=string.lower(name)
        if known[key] then known[key],left=false,left-1
        elseif known[key]==nil then say("preCombat.skip: there is no arena \""..name.."\"") end
    end
    if left==0 and SiegeXRooms and #SiegeXRooms>0 then
        say("preCombat.skip names every arena, so all are used. Set enabled to false to switch pre-combat off")
    end
end
