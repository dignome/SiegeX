-- What teams and players start with. What counts, first to last, for the team and the player each by itself:
--   1. the map's entry in SiegeX.json: "maps": { "sg_x": { "startingResources": { "team", "player", "useMap" } } }
--   2. with useMap, what the map itself sets: StartingTeamRes and StartingPlayerRes on ns2_gamerules
--   3. "startingResources": { "team", "player" } in SiegeX.json
--   4. TEH's own with TEH, else startingTeamRes and startingPlayerRes in sg_Config.lua (those of SiegeX++).
-- With TEH and nothing given by 1 to 3 this file changes nothing. Where something is given, TEH's free refill before
-- the front doors open is off for it: the amount is what they start with, not what they are kept at.
--
-- "freeUntilFront" (all maps or one): true, everything is free until the front doors open, as with TEH: players are kept
-- at 100 and teams at 200. false: never, with TEH too. Not given: TEH's refill as above, none without TEH.
-- "playerIncome": { "enabled", "perTower" } (all maps or one): what a tower gives each player every six seconds, in place
-- of the game's 0.1 or TEH's 0.125. Off by default.
--
-- A team holds 200 at most (kMaxTeamResources). What it starts with above that lies in a bank: whatever the team spends
-- is filled up again every second until the bank is empty. While something is left in it, income and refunds that would
-- not fit under the 200 go into the bank instead of being lost. (After SiegeX++, sg_TeamBank.lua.)
if not Server or SiegeXStartingResources then return end
local R={}
SiegeXStartingResources=R

function R.teh()
    return rawget(_G,"kSiegeTEHInitialTeamRes")~=nil or GetFileExists("lua/CNBalance/SiegeDoorTimes.lua")
end

local kNames={"kPlayingTeamInitialTeamRes","kSiegeTEHInitialTeamRes","kSiegeTEHPreDoorTRes","kMarineInitialIndivRes","kAlienInitialIndivRes","kSiegeTEHPreDoorPRes",
    "kPlayerResPerInterval","kPlayerResEachTower"}
local game          -- the values of the game or TEH, before anything is changed here
local extra=0       -- what goes into each team's bank
local bank={}
R.bank=bank
local free=false    -- SiegeX's own refill until the front doors open
local shut=false    -- that phase is running, SiegeX's or TEH's: the bank waits
local function cap() return tonumber(kMaxTeamResources) or 200 end

-- A setting that a map's entry may give as well.
local function setting(maps,name,all)
    local entry=(kSiegeConfig[maps] or {})[Shared.GetMapName()]
    if entry and entry[name]~=nil then return entry[name] end
    return all
end

-- The amount for the team or for each player, or nil to leave the game's or TEH's own.
function R.amount(kind,rules,teh)
    local config=kSiegeConfig
    local entry=(config.startingMaps or {})[Shared.GetMapName()] or {}
    if entry[kind] then return entry[kind] end
    local useMap=entry.useMap
    if useMap==nil then useMap=config.startingUseMap end
    local field=kind=="team" and "Team" or "Player"
    local map=tonumber(rules["Starting"..field.."Res"])
    if useMap and map and map>0 and map<math.huge then return map end
    return config["starting"..field.."Override"] or not teh and config["starting"..field.."Res"] or nil
end

-- Called when the map is loaded and before every round is set up.
function R.apply(rules)
    local teh=R.teh()
    if not game then
        game={}
        for _,name in ipairs(kNames) do game[name]=rawget(_G,name) end
    end
    for name,value in pairs(game) do _G[name]=value end
    for number in pairs(bank) do bank[number]=nil end
    extra,free,shut=0,false,false
    local team,player=R.amount("team",rules,teh),R.amount("player",rules,teh)
    if team then
        kPlayingTeamInitialTeamRes=math.min(team,cap())
        extra=math.max(0,team-cap())
        if game.kSiegeTEHInitialTeamRes then kSiegeTEHInitialTeamRes=kPlayingTeamInitialTeamRes end
        if game.kSiegeTEHPreDoorTRes then kSiegeTEHPreDoorTRes=0 end
    end
    if player then
        player=math.min(player,tonumber(kMaxPersonalResources) or 100)
        kMarineInitialIndivRes,kAlienInitialIndivRes=player,player
        if game.kSiegeTEHPreDoorPRes then kSiegeTEHPreDoorPRes=0 end
    end
    local wish=setting("startingMaps","freeUntilFront",kSiegeConfig.startingFree)
    if wish==true then
        if game.kSiegeTEHPreDoorTRes and game.kSiegeTEHPreDoorPRes then
            kSiegeTEHPreDoorTRes,kSiegeTEHPreDoorPRes=game.kSiegeTEHPreDoorTRes,game.kSiegeTEHPreDoorPRes
        else free=true end
    elseif wish==false and game.kSiegeTEHPreDoorTRes then
        kSiegeTEHPreDoorTRes,kSiegeTEHPreDoorPRes=0,0
    end
    local income
    if setting("incomeMaps","enabled",kSiegeConfig.playerIncome) then
        income=setting("incomeMaps","perTower",kSiegeConfig.playerIncomePerTower)
        kPlayerResPerInterval=income
        if game.kPlayerResEachTower then kPlayerResEachTower=income end
    end
    local text
    if not teh then
        text=string.format("Running without TEH. Starting resources: teams %s, marines %s, aliens %s",
            tostring(team or kPlayingTeamInitialTeamRes),tostring(kMarineInitialIndivRes),tostring(kAlienInitialIndivRes))
    elseif team or player or income or type(wish)=="boolean" then
        text=string.format("Starting resources: teams %s, players %s",team and tostring(team) or "TEH's own",player and tostring(player) or "TEH's own")
    elseif R.said then text="Starting resources: TEH's own" end
    if text and type(wish)=="boolean" then text=text..(wish and ". Free until the front doors open" or ". Nothing is free before the front doors open") end
    if text and income then text=string.format("%s. Player income %s a tower",text,tostring(income)) end
    if text and text~=R.said then R.said=text Shared.Message("[siegex] "..text) end
end

-- Each class keeps its own copy of the method, so both teams are done. Read both first.
local original
local function install()
    local found={MarineTeam=MarineTeam and MarineTeam.AddTeamResources,AlienTeam=AlienTeam and AlienTeam.AddTeamResources}
    if not found.MarineTeam or not found.AlienTeam then return false end
    original=found
    for class,add in pairs(found) do
        _G[class].AddTeamResources=function(self,amount,...)
            local number=self:GetTeamNumber()
            local kept=bank[number]
            if kept and kept>0 and not shut and amount and amount>0 then
                local over=amount-math.max(0,cap()-self:GetTeamResources())
                if over>0 then bank[number]=kept+over end
            end
            return add(self,amount,...)
        end
    end
    return true
end

local function opening(rules)
    return rules:GetGameStarted() and not (rules.GetFrontDoorsOpen and rules:GetFrontDoorsOpen())
end
local function refill(rules)
    local most=tonumber(kMaxPersonalResources) or 100
    for number=1,2 do
        for _,player in ipairs(GetEntitiesForTeam("Player",number)) do
            local has=player.GetResources and player.SetResources and player:GetResources()
            if type(has)=="number" and has<most then player:SetResources(most) end
        end
    end
    for _,team in ipairs({rules:GetTeam1(),rules:GetTeam2()}) do
        if team:GetTeamResources()<cap() then team:SetTeamResources(cap()) end
    end
end

local round
local function update()
    local rules=GetGamerules and GetGamerules()
    -- The teams are only touched when there is something to put into the bank.
    if not rules or not original and (extra<=0 or not install()) then return end
    if not rules:GetGameStarted() then round=nil return end
    local start=rules:GetGameStartTime()
    for _,team in ipairs({rules:GetTeam1(),rules:GetTeam2()}) do
        local number=team:GetTeamNumber()
        if round~=start then bank[number]=extra end
        local kept=bank[number] or 0
        local amount=shut and 0 or math.min(kept,cap()-team:GetTeamResources())
        if amount>0 then
            bank[number]=kept-amount
            team:SetTeamResources(team:GetTeamResources()+amount)   -- not income: the statistics leave it out
        end
    end
    round=start
end

local nextUpdate,nextBank=0,0
Event.Hook("UpdateServer",function()
    local now=Shared.GetTime()
    if now<nextUpdate then return end
    nextUpdate=now+.2
    local ok,problem=pcall(function()
        local rules=GetGamerules and GetGamerules()
        shut=rules~=nil and (free or (tonumber(rawget(_G,"kSiegeTEHPreDoorTRes")) or 0)>0) and opening(rules)
        if shut and free then refill(rules) end
        if now>=nextBank then nextBank=now+1 update() end
    end)
    if not ok then
        nextUpdate=now+30
        Shared.Message("[siegex] Starting resources: "..tostring(problem))
    end
end)
