-- A record of what every bot does, for finding out why. Marine and alien field bots, both bot
-- commanders. It changes nothing in the game.
--
-- Off unless bots.log is set in SiegeX.json. One file per round, under the server's config folder (the game
-- lets server scripts write nowhere else but its temp folder):
--     siegex/logs/bots/siegex_bots_<map>_<date>.txt
-- Level 1 (botDebug = 1): purchases and refusals with the reason, build times, deaths, bots that
-- are stuck, resource towers and why free nodes are not taken, a team snapshot every 30 seconds and a summary at the end of the round.
-- Level 2 adds every change of action. 0 switches it off.
--
-- Server console (players only with cheats or dev mode):
--     sx_bots             print both teams now
--     sx_botdebug 0|1|2   change the level
--     sx_bot <name>       follow one bot twice a second; sx_bot alone stops it
if not Server or SiegeXBotDebug then return end

local config=kSiegeConfig
local D={level=tonumber(config.botDebug) or 0}
SiegeXBotDebug=D

local kFolder="siegex/logs/bots/"
local kSnapshot=30          -- seconds between team snapshots
local kStuckTime=8          -- seconds without getting anywhere
local kStuckRange=1.5       -- metres that count as getting somewhere
local kMaxBytes=6*1024*1024
local kTick=1/60            -- seconds of a server tick
local kSlow=0.008           -- a piece of bot code that takes longer can be listed as a slow moment
local kSlowest=15           -- so many are listed
local kSlowEach=4           -- and so many of one kind
local kTeams={[1]="MARINES",[2]="ALIENS"}
-- Too many or too small to follow one by one.
local kQuiet={Cyst=true,Clog=true,Hydra=true,BabblerEgg=true,Web=true,SporeMine=true,Mine=true,PowerPoint=true}
local kSupport={MedPack=true,AmmoPack=true,CatPack=true,Scan=true,Cyst=true,NanoShield=true}

local R                     -- this round
local clockBase
local broken=false

local function clock()
    local t=math.max(0,Shared.GetTime()-(clockBase or Shared.GetTime()))
    return string.format("%d:%02d",math.floor(t/60),math.floor(t%60))
end
local function techName(id)
    local ok,name=pcall(EnumToString,kTechId,id)
    return ok and name or tostring(id)
end
local function room(pos)
    local loc=pos and GetLocationForPoint(pos)
    local name=loc and loc:GetName() or ""
    return name~="" and name or "no room"
end
local function at(pos)
    return string.format("%s (%.0f %.0f %.0f)",room(pos),pos.x,pos.y,pos.z)
end
local function add(t,key,n)
    t[key]=(t[key] or 0)+(n or 1)
end
-- "a 5, b 3" with the largest first.
local function ranked(t,limit,form)
    local list={}
    for key,n in pairs(t) do list[#list+1]={key,n} end
    table.sort(list,function(a,b)
        if a[2]~=b[2] then return a[2]>b[2] end
        return tostring(a[1])<tostring(b[1])
    end)
    local out={}
    for i=1,math.min(limit or #list,#list) do
        out[i]=form and form(list[i][1],list[i][2]) or list[i][1].." "..list[i][2]
    end
    return #out>0 and table.concat(out,", ") or "none"
end

local function write(text)
    if not R or R.full then return end
    R.bytes=R.bytes+#text+1
    if R.bytes>kMaxBytes then
        R.full=true
        text="file is full, nothing more is written for this round"
    end
    R.lines[#R.lines+1]=text
end
local function flush()
    if not R or #R.lines==0 or not R.file then return end
    local text=table.concat(R.lines,"\n").."\n"
    R.lines={}
    local ok=pcall(function() R.file:write(text) R.file:flush() end)
    if not ok then R.file=nil end
end
local function line(text) write("["..clock().."] "..text) end

-- For the bot code itself: something decided. The same text within 20 seconds is written once.
function D.note(team,text)
    if D.level<1 or not R then return end
    local now=Shared.GetTime()
    local key=team..text
    if R.noted[key] and now-R.noted[key]<20 then return end
    R.noted[key]=now
    line((kTeams[team] or "BOTS").." rule: "..text)
end
-- Why a search keeps turning things down. Counted, and written every ten seconds.
function D.reject(topic,reason)
    if D.level<1 or not R then return end
    R.rejects[topic]=R.rejects[topic] or {}
    add(R.rejects[topic],reason)
end
-- Milliseconds spent in a piece of bot code.
function D.spent(label,seconds)
    if not R then return end
    local c=R.cost[label]
    if not c then c={n=0,total=0,max=0} R.cost[label]=c end
    c.n,c.total=c.n+1,c.total+seconds
    if seconds>c.max then c.max=seconds end
    if seconds>kTick then c.over=(c.over or 0)+1 end
end
-- What went on in the piece that is being timed now.
local timing,paths,pathTime,places,placeTime,asked=false,0,0,0,0,nil
local function slow(label,seconds,about,who)
    -- No more than kSlowEach of one kind, or one part of the code fills the whole list.
    local list,low,same,least=R.slow,nil,0,nil
    for i,v in ipairs(list) do
        if not low or v.s<list[low].s then low=i end
        if v.label==label then
            same=same+1
            if not least or v.s<list[least].s then least=i end
        end
    end
    if same>=kSlowEach then low=least elseif #list<kSlowest then low=nil end
    if low and seconds<=list[low].s then return end
    local ok,text=pcall(who or tostring,about or "")
    text=string.format("[%s] %s %.1f ms%s%s",clock(),label,1000*seconds,ok and text~="" and ": "..text or "",asked and ", asked for "..asked or "")
    if paths>0 then text=text..string.format(", %d paths %.1f ms",paths,1000*pathTime) end
    if places>0 then text=text..string.format(", %d place searches %.1f ms",places,1000*placeTime) end
    list[low or #list+1]={s=seconds,text=text,label=label}
end
local function timed(label,who,fn,...)
    local about=D.about
    D.about=nil
    if D.level<1 or not R then return fn(...) end
    local t,p,pt,q,qt,k=timing,paths,pathTime,places,placeTime,asked
    timing,paths,pathTime,places,placeTime,asked=true,0,0,0,0,nil
    local start=Shared.GetSystemTimeReal()
    local a,b,c=fn(...)
    local seconds=Shared.GetSystemTimeReal()-start
    if R then
        D.spent(label,seconds)
        if seconds>kSlow then slow(label,seconds,about,who) end
    end
    timing,paths,pathTime,places,placeTime,asked=t,p,pt,q,qt,k
    return a,b,c
end
-- D.about, set just before, says which part of it this call is.
function D.time(label,fn,...) return timed(label,nil,fn,...) end
-- Path queries and searches for a building place are counted, but only inside a timed piece.
local watching=false
local function watch()
    if watching then return end
    watching=true
    local path=Pathing.GetPathPoints
    Pathing.GetPathPoints=function(...)
        if not timing then return path(...) end
        local start=Shared.GetSystemTimeReal()
        local a,b,c=path(...)
        paths,pathTime=paths+1,pathTime+Shared.GetSystemTimeReal()-start
        return a,b,c
    end
    local place=rawget(_G,"GetRandomBuildPosition")
    if not place then return end
    function GetRandomBuildPosition(...)
        if not timing then return place(...) end
        local start=Shared.GetSystemTimeReal()
        local a,b,c=place(...)
        places,placeTime=places+1,placeTime+Shared.GetSystemTimeReal()-start
        return a,b,c
    end
end
-- A purchase tried for a commander. host and node may be missing.
function D.purchase(team,id,ok,pos,why)
    if D.level<1 or not R then return end
    local T=R.teams[team]
    if not T then return end
    local name=techName(id)
    if ok then
        add(T.bought,name)
        if not T.first[name] then T.first[name]=clock() end
        if kSupport[name] and D.level<2 then return end
        local where=pos and (pos.x~=0 or pos.z~=0) and " at "..at(pos) or ""
        line(string.format("%s commander: %s%s",kTeams[team],name,where))
    else
        why=why or "refused by the game"
        add(T.refused,name.." ("..why..")")
        add(T.refusedNow,name.." ("..why..")")
    end
end

local function isBot(player)
    local owner=player and Server.GetOwner(player)
    return owner~=nil and owner:GetIsVirtual()
end
local function newTeam()
    return {bought={},first={},refused={},refusedNow={},seen={},float=0,samples=0,actions={},
        towerLine={},freeWhy={},freeSamples=0,free={},freeNodes=0}
end
-- A bot that has left the server is still a key in R.bots, and touching it is an error (all marine bots were replaced in
-- the middle of a round and the log switched itself off, 2026-12-30). Its line in the summary stays.
local function ask(bot) return bot:GetPlayer() end
local function playerOf(bot)
    local ok,player=pcall(ask,bot)
    if ok then return player end
    R.bots[bot]=nil
end
local function rowFor(bot,player)
    local row=R.bots[bot]
    if not row then
        row={name=player:GetName(),team=player:GetTeamNumber(),actions={},stuck=0,stucks=0,kills=0,
            deaths=0,lived=0,classes={},moved=0,idle=0}
        R.bots[bot]=row
        R.order[#R.order+1]=row
    end
    return row
end
local function actionOf(bot)
    local brain=bot.brain
    local action=brain and brain.lastAction
    return action and tostring(action.name) or "nothing"
end
-- What the bot was told to do, or where its legs are going.
local function goalOf(bot,player)
    local pos=player:GetOrigin()
    local order=player.GetCurrentOrder and player:GetCurrentOrder()
    local text,target="",nil
    if order then
        local ent=order:GetParam() and Shared.GetEntity(order:GetParam())
        target=ent and ent.GetOrigin and ent:GetOrigin() or order:GetLocation()
        text=" order "..techName(order:GetType())..(ent and ent.GetClassName and " "..ent:GetClassName() or "")
    end
    local motion=bot.GetMotion and bot:GetMotion()
    local legs=motion and motion.desiredMoveTarget
    if legs then target=legs end
    if target then text=text..string.format(" -> %s, %.0f m",room(target),(target-pos):GetLength()) end
    return text,legs
end
local function weaponOf(player)
    local weapon=player.GetActiveWeapon and player:GetActiveWeapon()
    return weapon and weapon.GetClassName and " "..weapon:GetClassName() or ""
end
local function describe(bot,player,row,now)
    local goal=goalOf(bot,player)
    return string.format("%s %s%s %d/%d in %s | %s %.0fs%s%s%s",player:GetName(),player:GetClassName(),weaponOf(player),
        math.floor(player:GetHealth()),math.floor(player:GetArmor()),room(player:GetOrigin()),
        row.action or "nothing",now-(row.since or now),goal,
        player.GetIsInCombat and player:GetIsInCombat() and " | in combat" or "",
        row.stuckSince and string.format(" | STUCK %.0fs",now-row.stuckSince) or "")
end

-- Wraps one brain once: the time it takes, and for commanders every purchase.
local function wrap(bot,player,commander,now)
    local brain=bot.brain
    if not brain or brain.sxDebug then return end
    if commander and player:GetTeamNumber()==1 and not brain.sxPurchases then
        -- Outside SiegeX's own purchase rules, so their refusals are seen. Maps without them: soon.
        brain.sxDebugWait=brain.sxDebugWait or now+10
        if now<brain.sxDebugWait then return end
    end
    brain.sxDebug=true
    local label=commander and (player:GetTeamNumber()==1 and "marine commander brain" or "alien commander brain")
        or player:GetClassName().." brains"
    local update=brain.Update
    local function who()
        local p,action=playerOf(bot),brain.lastAction
        return (p and p:GetName().." in "..room(p:GetOrigin()) or "a bot that left")..", "..tostring(action and action.name or "no action")
    end
    brain.Update=function(self,...) return timed(label,who,update,self,...) end
    if not commander or not brain.ExecuteTechId then return end
    local team=player:GetTeamNumber()
    local native=brain.ExecuteTechId
    brain.ExecuteTechId=function(self,com,id,pos,host,...)
        -- The alien rules are put on the class after this brain exists. Always use the current one.
        local call=team==2 and AlienCommanderBrain and AlienCommanderBrain.ExecuteTechId or native
        if D.level<1 or not R then return call(self,com,id,pos,host,...) end
        D.refusal=nil
        if not asked or #asked<60 then asked=(asked and asked..", " or "")..techName(id) end
        -- Read before the call: a purchase changes both answers.
        local allowed,afford=true,true
        local node=com:GetTechTree():GetTechNode(id)
        if node and host and host.GetTechAllowed then allowed,afford=host:GetTechAllowed(id,node,com) end
        local result,more=call(self,com,id,pos,host,...)
        -- Some calls return nothing even when they worked. The money tells.
        local need=LookupTechData(id,kTechDataSupply,0) or 0
        local full=need>0 and rawget(_G,"GetSupplyUsedByTeam") and GetSupplyUsedByTeam(team)+need>GetMaxSupplyForTeam(team)
        local why=D.refusal or (full and not result and "no supply left") or (not allowed and "not allowed now") or (not afford and "too expensive")
            or "position or rule refused"
        D.refusal=nil
        local silent=techName(id)=="Cyst" or techName(id):find("BuildTunnel",1,true)
        D.purchase(team,id,result or (silent and allowed and afford),pos,why)
        return result,more
    end
end

local pathAt=0
local function stuck(bot,player,row,legs,now)
    local pos=player:GetOrigin()
    local busy=player.GetIsInCombat and player:GetIsInCombat()
    -- An egg cannot walk, and one that is devoured neither: not stuck.
    local far=legs and (legs-pos):GetLengthXZ()>3 and not player:isa("Embryo") and not player:isa("DevouredPlayer")
    if not far or busy or not row.anchor or (pos-row.anchor):GetLength()>kStuckRange then
        if row.stuckSince then
            line(string.format("%s free again after %.0fs in %s",row.name,now-row.stuckSince,at(pos)))
            row.stuckSince=nil
        end
        row.anchor,row.anchorAt=Vector(pos),now
        return
    end
    if row.stuckSince then row.stuck=row.stuck+1 return end
    if now-row.anchorAt<kStuckTime then return end
    row.stuckSince,row.stucks=row.anchorAt,row.stucks+1
    row.stuck=row.stuck+(now-row.anchorAt)
    local spot=string.format("%s %d %d %d",room(pos),math.floor(pos.x/4+.5)*4,math.floor(pos.y/4+.5)*4,math.floor(pos.z/4+.5)*4)
    add(R.stuckSpots,kTeams[row.team].." "..spot)
    local way=""
    if now>=pathAt then
        pathAt=now+1
        local points=PointArray()
        local found=Pathing.GetPathPoints(pos,legs,points) and #points>0
        way=not found and ", no way there on the pathing mesh"
            or (points[#points]-legs):GetLengthXZ()>2 and string.format(", the way ends %.0f m short",(points[#points]-legs):GetLengthXZ())
            or ", there is a way"
    end
    line("STUCK "..describe(bot,player,row,now)..way)
end

local function sample(bot,now)
    local player=playerOf(bot)
    if not player then return end
    local team=player:GetTeamNumber()
    if team~=1 and team~=2 then return end
    local commander=player:isa("Commander")
    wrap(bot,player,commander,now)
    local T=R.teams[team]
    if commander then
        local action=actionOf(bot)
        add(T.actions,action)
        T.action=action
        T.commander=player:GetName()
        return
    end
    local row=rowFor(bot,player)
    if not player:GetIsAlive() then
        row.action,row.since,row.anchor,row.stuckSince,row.born=nil,nil,nil,nil,nil
        return
    end
    row.born=row.born or now
    row.lived=row.lived+1
    add(row.classes,player:GetClassName())
    local action=actionOf(bot)
    add(row.actions,action)
    if action~=row.action then
        if D.level>=2 and row.action then
            line(string.format("%s: %s -> %s%s in %s",row.name,row.action,action,goalOf(bot,player),room(player:GetOrigin())))
        end
        row.action,row.since=action,now
    end
    local pos=player:GetOrigin()
    if row.last then row.moved=row.moved+math.min(30,(pos-row.last):GetLength()) end
    row.last=Vector(pos)
    local _,legs=goalOf(bot,player)
    if not legs and not (player.GetCurrentOrder and player:GetCurrentOrder())
        and not (player.GetIsInCombat and player:GetIsInCombat()) then row.idle=row.idle+1 end
    stuck(bot,player,row,legs,now)
end

-- Structures: placed, finished, left standing unbuilt.
local function structures(now)
    for team=1,2 do
        local T=R.teams[team]
        local present={}
        for _,ent in ipairs(GetEntitiesWithMixinForTeam("Construct",team)) do
            local class=ent:GetClassName()
            if not kQuiet[class] and not (SiegeXPractice and SiegeXPractice.inside(ent)) then
                local id=ent:GetId()
                present[id]=true
                local s=T.seen[id]
                if not s or s.class~=class then
                    s={class=class,at=now,built=ent:GetIsBuilt(),pos=Vector(ent:GetOrigin())}
                    T.seen[id]=s
                    if not s.built then line(string.format("%s placed %s at %s",kTeams[team],class,at(s.pos))) end
                elseif not s.built and ent:GetIsBuilt() then
                    s.built=true
                    line(string.format("%s finished %s in %s, %.0fs after it was placed",kTeams[team],class,room(s.pos),now-s.at))
                elseif not s.built and now-s.at>=(s.warn or 30) then
                    s.warn=(s.warn or 30)*2
                    local near,working=0,{}
                    for _,row in ipairs(R.order) do
                        if row.team==team and row.last and (row.last-s.pos):GetLength()<8 then near=near+1 end
                    end
                    for bot in pairs(R.bots) do
                        local p=playerOf(bot)
                        local order=p and p.GetCurrentOrder and p:GetCurrentOrder()
                        if order and order:GetParam()==id then working[#working+1]=p:GetName() end
                    end
                    line(string.format("%s UNBUILT %s in %s after %.0fs: %d%% done, sent: %s, bots within 8 m: %d",kTeams[team],class,
                        room(s.pos),now-s.at,math.floor((ent.GetBuiltFraction and ent:GetBuiltFraction() or 0)*100),
                        #working>0 and table.concat(working,", ") or "nobody",near))
                end
            end
        end
        for id,s in pairs(T.seen) do
            if not present[id] then
                if not s.lost then line(string.format("%s %s gone from %s%s",kTeams[team],s.class,room(s.pos),s.built and "" or " before it was finished")) end
                T.seen[id]=nil
            end
        end
    end
end

-- Resource towers. For every free node, what keeps this team's bot commander from taking it.
-- The marine reasons follow the commander's own "extractor" action, in its order.
local kTowers={"Extractor","Harvester"}
local function marineTeamWhy(com,count,minutes,sudden,early)
    if sudden then return "sudden death" end
    local node=com:GetTechTree():GetTechNode(kTechId.Extractor)
    if not node or not node:GetAvailable() then return "extractors are not available" end
    local cost,res=GetCostForTech(kTechId.Extractor),com:GetTeamResources()
    if res<cost then return "not enough resources",string.format("needs %d, has %d",cost,math.floor(res)) end
    local portal=false
    for _,ip in ipairs(GetEntitiesForTeam("InfantryPortal",1)) do
        if ip:GetIsAlive() and ip:GetIsBuilt() and GetIsUnitActive(ip) then portal=true break end
    end
    if not portal then return "no working Infantry Portal" end
    local cap=minutes<3 and 4 or minutes<5 and 6 or math.huge
    if not early and count>=cap then
        return "the commander's limit for this time is reached",string.format("%d until minute %d",cap,minutes<3 and 3 or 5)
    end
end
-- The commander weighs a single node at a time: in the first minute the one nearest its Command
-- Station, later the one nearest any marine. When that one is no good it takes none at all.
local function marinePick(com,nodes,early)
    local froms={}
    for _,ent in ipairs(GetEntitiesForTeam(early and "CommandStation" or "Player",1)) do
        if ent:GetIsAlive() and not ent:isa("Commander") and not (SiegeXPractice and SiegeXPractice.inside(ent)) then
            froms[#froms+1]=ent
        end
    end
    local best,pick,who
    for _,point in ipairs(nodes) do
        local rt=point:GetAttached()
        if not rt or (rt:isa("Extractor") and rt.GetIsGhostStructure and rt:GetIsGhostStructure()) then
            for _,ent in ipairs(froms) do
                local d=(ent:GetOrigin()-point:GetOrigin()):GetLength()
                if not best or d<best then best,pick,who=d,point,ent end
            end
        end
    end
    return pick,best,who,#froms
end
local function contains(team,name)
    local ok,result=pcall(function()
        local list=GetLocationGraph():GetNaturalRtsForTechpoint(GetTeamBrain(team).initialTechPointLoc)
        return list and list:Contains(name) or false
    end)
    return ok and result,ok
end
local function marineNodeWhy(brain,point,minutes,early,now,distance,who)
    local name=point:GetLocationName()
    if point:GetAttached() then return "an unbuilt extractor stands on it" end
    if not name or name=="" then return "the node lies in no named room" end
    if GetIsPointOnInfestation(point:GetOrigin()) then return "infestation covers it" end
    if minutes<5 and contains(2,name) then return "one of the aliens' starting nodes, left alone until minute 5" end
    if early then
        local own,known=contains(1,name)
        if known and not own then return "first minute: only the marines' starting nodes" end
    else
        -- Rooms can be missing from the game's own room tables on custom maps.
        local ok,safe=pcall(brain.GetIsSafeToDropInLocation,brain,name,1,false)
        if not ok then return "the bot has no data for this room" end
        if not safe then return "aliens or their structures are in the room" end
        local range=rawget(_G,"kMarinesNearbyRange") or 12
        if distance>=range then return "no marine near it",string.format("nearest is %.0f m off, needs %d m",distance,range) end
    end
    local lost=brain.structurePoofTimes and brain.structurePoofTimes[name]
    if lost and now<=lost+(rawget(_G,"kPoofRetryDelay") or 8) then return "a blueprint was just lost there" end
    -- Nothing stops the commander. Can the marines get there to build it?
    local way=R.ways[point:GetId()]
    if not way or now-way.at>=30 then
        local points=PointArray()
        local goal=point:GetOrigin()
        way={at=now,found=Pathing.GetPathPoints(who:GetOrigin(),goal,points) and #points>0 and (points[#points]-goal):GetLengthXZ()<=3}
        R.ways[point:GetId()]=way
    end
    return "nothing in the way, the commander did something else",(R.teams[1].action or "nothing")..(way.found and "" or "; no way there on foot from the nearest marine")
end
local function towers(rules,now)
    local minutes=(now-rules:GetGameStartTime())/60
    local open,_,sudden=SiegeXBotPhase(rules)
    local nodes={}
    for _,point in ientitylist(Shared.GetEntitiesWithClassname("ResourcePoint")) do nodes[#nodes+1]=point end
    R.nodes=#nodes
    local counts={}
    for team=1,2 do
        local T,n,done=R.teams[team],0,0
        for _,rt in ipairs(GetEntitiesForTeam(kTowers[team],team)) do
            if rt:GetIsAlive() then
                n=n+1
                if rt:GetIsBuilt() then done=done+1 end
            end
        end
        if n~=T.towers then
            if #T.towerLine<40 then T.towerLine[#T.towerLine+1]=n.." at "..clock() end
            if n>(T.towers or 0) then T.towerAt,T.towerTold=now,nil end
            T.towers=n
        end
        T.towersBuilt,T.towersMost=done,math.max(T.towersMost or 0,n)
        counts[team]=n
    end
    for team=1,2 do
        local T=R.teams[team]
        local side=team==1 and rules:GetTeam1() or rules:GetTeam2()
        local com=side:GetCommander()
        T.freeNodes,T.free=0,{}
        local botCom=com and isBot(com)
        local brain
        for _,bot in ipairs(botCom and gCommanderBots or {}) do if playerOf(bot)==com then brain=bot.brain end end
        local early=minutes<=1
        local teamWhy,teamDetail,pick,pickWhy,pickDetail
        if brain and team==1 then
            -- SiegeX takes the nodes on the marines' side itself, without the commander's limit.
            teamWhy,teamDetail=marineTeamWhy(com,kSiegeConfig.botMarineNodes and SiegeXMarineNodeWhy and 0 or counts[1],minutes,sudden,early)
            if not teamWhy then
                local distance,who,able
                pick,distance,who,able=marinePick(com,nodes,early)
                if able==0 then teamWhy="no marine is alive"
                elseif pick then pickWhy,pickDetail=marineNodeWhy(brain,pick,minutes,early,now,distance,who) end
            end
        end
        for _,point in ipairs(nodes) do
            local attached=point:GetAttached()
            if not attached or (team==1 and attached:isa("Extractor") and attached.GetIsGhostStructure and attached:GetIsGhostStructure()) then
                T.freeNodes=T.freeNodes+1
                if brain then
                    local why,detail
                    if team==1 then
                        if SiegeXMarineNodeWhy and not teamWhy then why,detail=SiegeXMarineNodeWhy(point) end
                        if not why then why,detail=teamWhy,teamDetail end
                        if not why and point==pick then why,detail=pickWhy,pickDetail
                        elseif not why then
                            why="waits, the commander only weighs one node at a time"
                            detail="now "..room(pick:GetOrigin())..": "..pickWhy
                        end
                    elseif SiegeXAlienBots and SiegeXAlienBots.active() and SiegeXAlienBots.nodeWhy then
                        why,detail=SiegeXAlienBots.nodeWhy(point)
                    else
                        why="the map's or the game's own alien plan decides"
                    end
                    if not open and why:find("no way",1,true) then detail=(detail and detail..", " or "").."front doors are shut" end
                    local name=room(point:GetOrigin())
                    local key=name.."\0"..why
                    local group=T.free[key]
                    if not group then group={room=name,why=why,detail=detail,n=0} T.free[key]=group end
                    group.n=group.n+1
                    add(T.freeWhy,why)
                    T.freeSamples=T.freeSamples+1
                end
            end
        end
        -- A minute without a new tower while there are free nodes.
        T.towerAt=T.towerAt or now
        if brain and T.freeNodes>0 and now-T.towerAt>=60 and now>=(T.towerTold or 0) then
            T.towerTold=now+60
            local reasons={}
            for _,g in pairs(T.free) do add(reasons,g.why,g.n) end
            line(string.format("%s NO NEW RT for %.0fs, have %d, %d nodes free: %s",kTeams[team],now-T.towerAt,T.towers,T.freeNodes,
                ranked(reasons,4,function(k,n) return k.." x"..n end)))
        end
    end
end

local function near(pos,team)
    local n=0
    for _,p in ipairs(GetEntitiesForTeamWithinRange("Player",team,pos,15)) do
        if p:GetIsAlive() and not p:isa("Commander") then n=n+1 end
    end
    return n
end
local function botOf(player)
    for bot,row in pairs(R.bots) do
        if playerOf(bot)==player then return bot,row end
    end
end
local function killed(target,attacker,doer)
    if not target or not target.GetOrigin or not target.GetTeamNumber then return end
    local team=target:GetTeamNumber()
    if (team~=1 and team~=2) or (SiegeXPractice and SiegeXPractice.inside(target)) then return end
    local pos=target:GetOrigin()
    local by=attacker and (attacker:isa("Player") and attacker:GetName().." ("..attacker:GetClassName()..")"
        or attacker.GetClassName and attacker:GetClassName()) or "nobody"
    if doer and doer~=attacker and doer.GetClassName then by=by.." with "..doer:GetClassName() end
    if attacker and attacker:isa("Player") and target:isa("Player") then
        local _,row=botOf(attacker)
        if row and row.team~=team then row.kills=row.kills+1 end
    end
    if target:isa("Player") then
        local _,row=botOf(target)
        if not row then return end
        row.deaths=row.deaths+1
        line(string.format("DIED %s (%s) in %s, by %s, while %s; within 15 m %d friends, %d enemies; lived %.0fs",row.name,
            target:GetClassName(),at(pos),by,row.action or "nothing",math.max(0,near(pos,team)-(target:GetIsAlive() and 1 or 0)),near(pos,3-team),
            row.born and Shared.GetTime()-row.born or 0))
    else
        local s=R.teams[team].seen[target:GetId()]
        if s then
            s.lost=true
            line(string.format("%s LOST %s in %s%s, by %s",kTeams[team],s.class,at(pos),s.built and "" or " (unfinished)",by))
        end
    end
end

local function snapshot(rules,now,out)
    local front,siege,sudden=rules:GetSiegeDoorTimes()
    local open,siegeOpen,suddenOpen=SiegeXBotPhase(rules)
    local elapsed=now-rules:GetGameStartTime()
    local function door(name,isOpen,due) return name.." "..(isOpen and "open" or string.format("in %.0fs",due-elapsed)) end
    out("---- "..door("front",open,front)..", "..door("siege",siegeOpen,siege)..", "..door("sudden death",suddenOpen,sudden))
    for team=1,2 do
        local T=R.teams[team]
        local side=team==1 and rules:GetTeam1() or rules:GetTeam2()
        local com=side:GetCommander()
        local built,unbuilt,rooms={}, {}, {}
        for _,ent in ipairs(GetEntitiesWithMixinForTeam("Construct",team)) do
            local class=ent:GetClassName()
            if not kQuiet[class] and not (SiegeXPractice and SiegeXPractice.inside(ent)) then add(ent:GetIsBuilt() and built or unbuilt,class) end
        end
        local alive,total=0,0
        for _,p in ipairs(GetEntitiesForTeam("Player",team)) do
            if not p:isa("Commander") then
                total=total+1
                if p:GetIsAlive() then alive=alive+1 add(rooms,room(p:GetOrigin())) end
            end
        end
        local supply=rawget(_G,"GetSupplyUsedByTeam") and string.format(", supply %d of %d",GetSupplyUsedByTeam(team),GetMaxSupplyForTeam(team)) or ""
        out(string.format("%s %d res%s, %d of %d alive, commander: %s",kTeams[team],math.floor(side:GetTeamResources()),supply,alive,total,
            not com and "none" or (isBot(com) and "bot " or "human ")..com:GetName()..(isBot(com) and ", "..(T.action or "nothing") or "")))
        out("  built: "..ranked(built))
        if next(unbuilt) then out("  unbuilt: "..ranked(unbuilt)) end
        out("  rooms: "..ranked(rooms))
        out(string.format("  RTs: %d (%d finished) of %d nodes, %d free",T.towers or 0,T.towersBuilt or 0,R.nodes or 0,T.freeNodes))
        local free={}
        for _,g in pairs(T.free) do free[#free+1]=g end
        table.sort(free,function(a,b) return a.room..a.why<b.room..b.why end)
        for _,g in ipairs(free) do
            out(string.format("    free in %s%s: %s%s",g.room,g.n>1 and " x"..g.n or "",g.why,g.detail and " ("..g.detail..")" or ""))
        end
        if next(T.refusedNow) then out("  refused since the last snapshot: "..ranked(T.refusedNow,8,function(k,n) return k.." x"..n end)) end
        for _,bot in ipairs(gServerBots or {}) do
            local player=playerOf(bot)
            local row=R.bots[bot]
            if player and row and player:GetTeamNumber()==team and not player:isa("Commander") then
                out("  "..(player:GetIsAlive() and describe(bot,player,row,now) or row.name.." is dead"))
            end
        end
    end
end

local function summary(rules)
    local length=math.max(1,Shared.GetTime()-R.start)
    write("")
    write(string.format("==== SUMMARY after %s ====",clock()))
    for team=1,2 do
        local T=R.teams[team]
        write("")
        write(kTeams[team].." commander "..(T.commander or "(no bot)"))
        write("  bought: "..ranked(T.bought,nil,function(k,n) return k..(n>1 and " x"..n or "").." ("..T.first[k]..")" end))
        write("  refused: "..ranked(T.refused,15,function(k,n) return k.." x"..n end))
        write(string.format("  RTs: most at once %d of %d nodes; count over time: %s",T.towersMost or 0,R.nodes or 0,
            #T.towerLine>0 and table.concat(T.towerLine,", ") or "none"))
        if T.freeSamples>0 then
            write("  free nodes not taken because: "..ranked(T.freeWhy,8,function(k,n) return string.format("%s %.0f%%",k,100*n/T.freeSamples) end))
        end
        write(string.format("  100 or more resources unused for %.0f%% of the round",100*T.float/math.max(1,T.samples)))
        write("  its actions: "..ranked(T.actions,8,function(k,n) return string.format("%s %.0f%%",k,100*n/math.max(1,T.samples)) end))
        for _,row in ipairs(R.order) do
            if row.team==team then
                local lived=math.max(1,row.lived)
                write(string.format("  %s: %d kills, %d deaths, alive %ds, walked %.0f m, idle %.0f%%, stuck %d times for %.0fs, as %s",row.name,row.kills,
                    row.deaths,row.lived,row.moved,100*row.idle/lived,row.stucks,row.stuck,ranked(row.classes,3,function(k) return k end)))
                write("      "..ranked(row.actions,6,function(k,n) return string.format("%s %.0f%%",k,100*n/lived) end))
            end
        end
    end
    write("")
    write("Places where bots got stuck: "..ranked(R.stuckSpots,12,function(k,n) return k.." x"..n end))
    write("Server time (average ms per call, worst ms, share of the round, calls longer than a tick of 16.7 ms):")
    local list={}
    for label,c in pairs(R.cost) do list[#list+1]={label,c} end
    table.sort(list,function(a,b) return a[2].total>b[2].total end)
    for _,v in ipairs(list) do
        local c=v[2]
        write(string.format("  %s: %.3f, %.1f, %.2f%%, %d",v[1],1000*c.total/c.n,1000*c.max,100*c.total/length,c.over or 0))
    end
    if #R.slow>0 then
        table.sort(R.slow,function(a,b) return a.s>b.s end)
        write("Slowest moments, at most "..kSlowest..":")
        for _,v in ipairs(R.slow) do write("  "..v.text) end
    end
end

local function say(text) Shared.Message("[SiegeX bot log] "..text) end

local function begin(rules)
    local start=rules:GetGameStartTime()
    clockBase=start
    R={start=start,lines={},bytes=0,noted={},rejects={},cost={},slow={},bots={},order={},stuckSpots={},phase={},
        teams={[1]=newTeam(),[2]=newTeam()},nextSnapshot=start+kSnapshot,nextFlush=0,nextBuild=0,nextReject=0,nextTowers=0,ways={}}
    watch()
    local ok,stamp=pcall(os.date,"%Y-%m-%d_%H-%M-%S")
    local name=string.format("siegex_bots_%s_%s.txt",Shared.GetMapName(),ok and stamp or tostring(math.floor(Shared.GetSystemTime())))
    local opened,file=pcall(io.open,"config://"..kFolder..name,"w")
    R.file=opened and file or nil
    if R.file then say("writing "..kFolder..name.." in the server's config folder")
    else say("could not open "..kFolder..name..", so this round is not recorded") end
    local front,siege,sudden=rules:GetSiegeDoorTimes()
    write(string.format("SiegeX bot log, level %d, map %s, build %s, front %.0f, siege %.0f, sudden death %.0f",D.level,Shared.GetMapName(),
        tostring(Shared.GetBuildNumber()),front,siege,sudden))
    local plan=rawget(_G,"MarineComPlan") and MarineComPlan.Get and MarineComPlan.Get(rules:GetTeam1())
    if plan then write("TEH marine plan: "..(plan.done and "everything" or tostring(plan.name))) end
end
local function finish(rules)
    if R and D.level>0 then
        line("round over")
        local ok,err=pcall(summary,rules)
        if not ok then write("summary failed: "..tostring(err)) end
        flush()
        if R.file then pcall(function() R.file:close() end) say("round recorded") end
    end
    R=nil
end

local hooked=false
local function hookKills()
    if hooked or not NS2Gamerules or not NS2Gamerules.OnEntityKilled then return end
    hooked=true
    local native=NS2Gamerules.OnEntityKilled
    function NS2Gamerules:OnEntityKilled(target,attacker,doer,...)
        if R and D.level>0 then
            local ok,err=pcall(killed,target,attacker,doer)
            if not ok then D.fault(err) end
        end
        return native(self,target,attacker,doer,...)
    end
end

-- The log must never be the thing that breaks a round.
local faults=0
function D.fault(err)
    faults=faults+1
    if faults<=3 then say("error: "..tostring(err)) end
    if faults>=20 and not broken then
        broken=true
        D.level=0
        say("switched off after repeated errors")
    end
end

local function update(rules,now)
    hookKills()
    local open,siege,sudden=SiegeXBotPhase(rules)
    for name,state in pairs({["front doors"]=open,["siege doors"]=siege,["sudden death"]=sudden}) do
        if state and not R.phase[name] then R.phase[name]=true line("======== "..name) end
    end
    for _,bot in ipairs(gServerBots or {}) do sample(bot,now) end
    for team=1,2 do
        local T,side=R.teams[team],team==1 and rules:GetTeam1() or rules:GetTeam2()
        T.samples=T.samples+1
        if side:GetTeamResources()>=100 then T.float=T.float+1 end
    end
    if now>=R.nextBuild then R.nextBuild=now+2 structures(now) end
    if now>=R.nextTowers then R.nextTowers=now+10 towers(rules,now) end
    if now>=R.nextReject then
        R.nextReject=now+10
        for topic,reasons in pairs(R.rejects) do
            line(topic.." turned down: "..ranked(reasons,8,function(k,n) return k.." x"..n end))
        end
        R.rejects={}
    end
    if now>=R.nextSnapshot then
        R.nextSnapshot=now+kSnapshot
        snapshot(rules,now,line)
        R.teams[1].refusedNow,R.teams[2].refusedNow={},{}
    end
    if now>=R.nextFlush then R.nextFlush=now+5 flush() end
end

local follow,nextFollow
local function followOne(now)
    if now<(nextFollow or 0) then return end
    nextFollow=now+.5
    for bot,row in pairs(R.bots) do
        local player=playerOf(bot)
        if player and player:GetIsAlive() and row.name:lower():find(follow,1,true) then
            local text=describe(bot,player,row,now)..string.format(" | at %.1f %.1f %.1f",player:GetOrigin().x,player:GetOrigin().y,player:GetOrigin().z)
            line("FOLLOW "..text)
            say(text)
            return
        end
    end
end

local nextUpdate=0
Event.Hook("UpdateServer",function()
    if D.level<1 then return end
    local now=Shared.GetTime()
    if now<nextUpdate and not follow then return end
    local rules=GetGamerules and GetGamerules()
    if not rules or not rules.GetSiegeDoorTimes or not rules.GetTeam1 then return end
    if not rules:GetGameStarted() then
        if R then finish(rules) end
        nextUpdate=now+1
        return
    end
    if R and R.start~=rules:GetGameStartTime() then finish(rules) end
    if not R then
        local ok,err=pcall(begin,rules)
        if not ok then R=nil nextUpdate=now+10 D.fault(err) return end
    end
    if follow then
        local ok,err=pcall(followOne,now)
        if not ok then follow=nil D.fault(err) end
    end
    if now<nextUpdate then return end
    nextUpdate=now+1
    local start=Shared.GetSystemTimeReal()
    local ok,err=pcall(update,rules,now)
    if not ok then D.fault(err) end
    D.spent("this log",Shared.GetSystemTimeReal()-start)
end)

local function command(name,fn)
    Event.Hook("Console_"..name,function(client,...)
        if client and not (Shared.GetCheatsEnabled() or Shared.GetDevMode()) then return end
        local ok,err=pcall(fn,...)
        if not ok then say(tostring(err)) end
    end)
end
command("sx_bots",function()
    if not R then say("no round is being recorded") return end
    snapshot(GetGamerules(),Shared.GetTime(),say)
end)
function D.set(level)
    level=math.max(0,math.min(2,math.floor(level)))
    if level==0 and R then finish(GetGamerules()) end
    D.level,broken,faults=level,false,0
end
command("sx_botdebug",function(level)
    level=tonumber(level)
    if level then D.set(level) end
    say("level "..D.level)
end)
command("sx_bot",function(name)
    follow=name and name~="" and name:lower() or nil
    say(follow and "following "..name or "following nobody")
end)
