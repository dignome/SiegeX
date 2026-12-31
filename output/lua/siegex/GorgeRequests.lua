-- Adapted from TheDudesServerFiles/requests. The server controls sites, costs and tickets.
if SiegeXGorgeRequests then return end
local R = {}
SiegeXGorgeRequests = R
local choices={"Harvester","Whip","Crag","Shade","Shift"}
Shared.RegisterNetworkMessage("SiegeXGorgeOpen",{ticket="integer (1 to 65535)"})
Shared.RegisterNetworkMessage("SiegeXGorgePick",{ticket="integer (1 to 65535)",slot="integer (1 to 6)"})
Shared.RegisterNetworkMessage("SiegeXGorgeClose",{})

local function gorge(p)
    return p and p:GetTeamNumber()==kTeam2Index and p:isa("Gorge") and p:GetIsAlive()
        and not (SiegeXPractice and SiegeXPractice.inside(p))
end
if Client then
    local menu
    Client.HookNetworkMessage("SiegeXGorgeOpen",function(msg)
        if not gorge(Client.GetLocalPlayer()) then return end
        if not menu or not menu.panel then menu=GetGUIManager():CreateGUIScript("GUISiegeXGorgeRequest") end
        if menu then menu:Open(msg.ticket) end
    end)
    Client.HookNetworkMessage("SiegeXGorgeClose",function()
        if menu and menu.panel then menu:Close() end
    end)
    R.gorge=gorge
    R.choices=choices
    return
end
if not Server then return end


local A=SiegeXAlienBots
local state,serial=nil,0
local paid,pauseUntil,limitRound={},{},nil      -- requests that cost something, by user (see charge)
local function release()
    local old=state
    state=nil
    if not old then return end
    for client in pairs(old.menus) do
        Server.SendNetworkMessage(client,"SiegeXGorgeClose",{},true)
    end
end

local function enabled()
    if not kSiegeConfig.gorgeRequests or rawget(_G,"kSiegeMapHasBotLogic")
        or rawget(_G,"kSiegeMapHasStructureRequests") or rawget(_G,"kSiegeMapHasAlienRequests") then return false end
    -- The original server plugin owns ns2_ requests when both are installed.
    if rawget(_G,"DudesAlienRequests") and (Shared.GetMapName() or ""):sub(1,4)=="ns2_" then return false end
    return A.active()
end

local function session()
    if not enabled() then release() return end
    local rules=GetGamerules()
    local com,brain=A.commander()
    if not com or not brain or not brain.ExecuteTechId then release() return end
    local round=rules:GetGameStartTime()
    if not state or state.com~=com or state.round~=round or state.brain~=brain then
        release()
        if limitRound~=round then paid,pauseUntil,limitRound={},{},round end
        state={com=com,brain=brain,round=round,menus={},queue={},nextSpend=0,nextCheck=0}
    end
    return state
end
local function reply(client,text)
    Server.SendNetworkMessage(client,"Chat",BuildChatMessage(false,"Alien command",-1,
        kTeamReadyRoom,kNeutralTeamType,text),true)
end
-- As for the marines' requests (StructureRequest.lua): so many paid requests within the window, then a pause.
-- By Steam id, so that a new Gorge or a new connection does not start afresh. Cleared every round.
local function user(client)
    local id=client:GetUserId()
    return id and id~=0 and id or client
end
local function pauseLeft(client,now) return math.ceil(math.max(0,(pauseUntil[user(client)] or 0)-now)) end
local function charge(q,now)
    local limit=tonumber(kSiegeConfig.gorgeRequestLimit) or 3
    if q.charged or limit<=0 then return end
    q.charged=true
    local id,window,times=user(q.client),tonumber(kSiegeConfig.gorgeRequestWindow) or 120,{}
    for _,at in ipairs(paid[id] or {}) do if now-at<window then times[#times+1]=at end end
    times[#times+1]=now
    if #times>=limit then
        pauseUntil[id]=now+(tonumber(kSiegeConfig.gorgeRequestCoolOff) or 90)
        times={}
    end
    paid[id]=times
end
function R.open(p)
    if not gorge(p) then return false end
    local client=p:GetClient()
    if not client or client:GetIsVirtual() then return false end
    if client:GetControllingPlayer()~=p then return false end
    local s=session()
    if not s then return false end
    local now=Shared.GetTime()
    if now<(p.siegeXNextGorgeMenu or 0) then return true end
    p.siegeXNextGorgeMenu=now+.75
    serial=serial%65535+1
    s.menus[client]={player=p,ticket=serial,opened=now}
    Server.SendNetworkMessage(client,"SiegeXGorgeOpen",{ticket=serial},true)
    return true
end
-- Intercept only the final structure alert. Voice playback, human alerts and
-- TEH's self-service Mist path remain owned by the installed game.
local originalAlert=AlienTeam.TriggerAlert
function AlienTeam:TriggerAlert(tech,player,...)
    if tech==kTechId.AlienAlertNeedStructure and player and player:GetTeam()==self
        and GetGamerules():GetTeam2()==self and R.open(player) then return true end
    return originalAlert(self,tech,player,...)
end

local function remove(s,q,text)
    for i,r in ipairs(s.queue) do
        if r==q then
            table.remove(s.queue,i)
            if text then reply(q.client,q.name..". "..text) end
            return
        end
    end
end
Event.Hook("ClientDisconnect",function(client)
    if not state then return end
    state.menus[client]=nil
    for i=#state.queue,1,-1 do
        if state.queue[i].client==client then table.remove(state.queue,i) end
    end
end)
Server.HookNetworkMessage("SiegeXGorgePick",function(client,msg)
    if not state or not state.menus[client] then return end
    local s=session()
    local menu=s and s.menus[client]
    if not menu or menu.ticket~=msg.ticket then return end
    s.menus[client]=nil
    local now,p=Shared.GetTime(),client:GetControllingPlayer()
    if now>=menu.opened+9 or p~=menu.player or not gorge(p) or client:GetIsVirtual() then return end
    local name=choices[msg.slot]
    if not name and msg.slot~=6 then return end
    -- A pause leaves the request he still has pending alone.
    local pause=name and pauseLeft(client,now) or 0
    if pause>0 then return reply(client,string.format("You can request another structure in %d seconds.",pause)) end
    local cancelled=false
    for i=#s.queue,1,-1 do
        if s.queue[i].client==client then table.remove(s.queue,i) cancelled=true end
    end
    if not name then return reply(client,cancelled and "Request cancelled." or "No pending request.") end
    if GetIsPointInGorgeTunnel(p:GetOrigin()) then return reply(client,"Leave the tunnel before requesting a structure.") end
    local q={client=client,player=p,name=name,id=kTechId[name],pos=p:GetOrigin(),
        room=p:GetLocationName(),expires=now+30,retry=now}
    s.queue[#s.queue+1]=q
    reply(client,name.." requested. Stay within 6 m. Request expires in 30 seconds.")
end)

local function invalid(q,now)
    local p=q.client:GetControllingPlayer()
    if p~=q.player or not gorge(p) then return "Request cancelled." end
    if now>=q.expires then return "Expired. "..(q.reason or "Commander busy.") end
    if (p:GetOrigin()-q.pos):GetLength()>6 or p:GetLocationName()~=q.room
        or GetIsPointInGorgeTunnel(p:GetOrigin()) then return "Cancelled. You left the request area." end
end
-- Once the request owns a node, the automatic resource expansion pass
-- should not buy a second chain or race the requested Harvester.
function R.claimsNode(point)
    if state then
        for _,q in ipairs(state.queue) do
            if q.node==point then return true end
        end
    end
    return false
end

-- Third return is the area that still needs infestation.
local function site(q,com)
    if q.name=="Harvester" then
        local best,dist,dry,dryDist=nil,8,nil,8
        for _,rp in ipairs(GetEntitiesWithinRange("ResourcePoint",q.pos,8)) do
            local pos=rp:GetOrigin()
            local d=(pos-q.pos):GetLength()
            if (q.node==rp or (not q.node and not R.claimsNode(rp))) and not rp:GetAttached()
                and (pos-q.player:GetOrigin()):GetLength()<=8 then
                if GetIsPointOnInfestation(pos) then
                    if d<=dist then best,dist=pos,d end
                elseif d<=dryDist then dry,dryDist=rp,d end
            end
        end
        if best then return best end
        if dry then return nil,nil,dry:GetOrigin(),dry end
        if q.node then return nil,"The requested resource point is occupied or out of reach." end
        return nil,"Stand within 8 m of an empty resource point."
    end
    -- Sample floor positions around the request. The spawn helper can return
    -- an elevated capsule center, so check infestation on the snapped ground.
    local infested=GetIsPointOnInfestation(q.pos)
    local phase=q.phase or 0
    q.phase=(phase+1)%4
    for i=0,9 do
        local pos
        if i<8 and Pathing and Pathing.GetClosestPoint then
            local angle=(i+phase/4)*math.pi/4
            local radius=1.6+((i+phase)%4)*.8
            local probe=Vector(q.pos.x+radius*math.cos(angle),q.pos.y+.37,q.pos.z+radius*math.sin(angle))
            pos=Pathing.GetClosestPoint(probe)
            if pos and (pos-probe):GetLength()>1.5 then pos=nil end
        else
            pos=GetRandomBuildPosition(q.id,q.pos,4)
        end
        if pos then
            local ok,ground,_,err=GetIsBuildLegal(q.id,pos,0,kStructureSnapRadius,com)
            if err=="COMMANDERERROR_WHIP_LIMIT_REACHED" then
                return nil,"Commander Whip limit reached."
            end
            if ground and math.abs(ground.y-q.pos.y)<2 and (ground-q.pos):GetLength()<=4.5
                and (ground-q.player:GetOrigin()):GetLength()<=6 and GetIsPointOnInfestation(ground) then
                local room=GetLocationForPoint(ground)
                if (room and room:GetName() or "")==(q.room or "") then
                    infested=true
                    if ok then return ground end
                end
            end
        end
    end
    if not infested then return nil,nil,q.pos end
    return nil,"No legal site nearby.",nil,nil,true
end

local function blocked(pos)
    return SiegeGetInfestationBlocked and SiegeGetInfestationBlocked(pos)
end

local function cystRoute(target,com)
    for i=1,4 do
        local spot=GetCystBuildPos(target)
        if spot then
            local ok,ground=GetIsBuildLegal(kTechId.Cyst,spot,0,kStructureSnapRadius,com)
            if ok and ground and math.abs(ground.y-target.y)<2 and (ground-target):GetLength()<=4.5
                and not blocked(ground) and not GetIsPointOnInfestation(ground) then
                local points,parent,deferred=A.cystProbe("request",ground)
                if deferred then return nil,nil,true end
                if parent and points and #points>0 then
                    local clear=true
                    for _,point in ipairs(points) do
                        if blocked(point) then clear=false break end
                    end
                    if clear then return ground,#points end
                end
            end
        end
    end
end

local function spread(s,q,com,target,node,now)
    if blocked(target) then return remove(s,q,"Infestation is blocked here until the doors open.") end
    q.retry=now+2
    -- Give the chain time to grow and allow at most one paid replacement.
    if q.cystAt and (now-q.cystAt<9 or q.replaced) then return end
    -- Give a nearby growing cyst (including another Gorge's chain) time to spread.
    for _,cyst in ipairs(GetEntitiesForTeamWithinRange("Cyst",kTeam2Index,target,4.5)) do
        if cyst:GetIsAlive() and cyst:GetIsConnected() and math.abs(cyst:GetOrigin().y-target.y)<2
            and (q.cystAt or not cyst:GetIsBuilt() or now-cyst:GetCreationTime()<10) then
            q.node=node
            if not q.growing then reply(q.client,q.name..". Waiting for nearby infestation.") end
            q.growing=true
            return
        end
    end
    if com:GetIsTechOnCooldown(kTechId.Cyst) then return end
    local spot,count,deferred=cystRoute(target,com)
    if deferred then q.retry=now+.25 return end
    if not spot then
        q.retry=now+4
        if not q.noRoute then reply(q.client,q.name..". No clear cyst route yet. Retrying.") end
        q.noRoute=true
        return
    end
    local reserve=q.name~="Harvester" and A.AlienReserve and A.AlienReserve() or 0
    local needed=count*kCystCost+GetCostForTech(q.id)+reserve
    if com:GetTeamResources()<needed then
        if not q.saving then reply(q.client,q.name..". Waiting for funds for cysts and the structure.") end
        q.saving=true
        return
    end
    -- Both stock and TEH charge the team inside BuildCystChain.
    if com:BuildCystChain(spot) then
        q.replaced=q.cystAt~=nil
        q.node,q.cystAt=node,now
        s.nextSpend=now+2
        charge(q,now)
        reply(q.client,q.name..". Cyst chain placed. Waiting for infestation.")
    end
end

local function freeSupply() return GetMaxSupplyForTeam(2)-GetSupplyUsedByTeam(2) end
local function supply(id) return LookupTechData(id,kTechDataSupply,0) end
local function waiting(com,id)
    local cost=GetCostForTech(id)
    local resources=com:GetTeamResources()
    if resources<cost then return string.format("Need %d team resources. Have %d.",cost,math.floor(resources)) end
    if id~=kTechId.Harvester and A.AlienReserve and resources-cost<A.AlienReserve() then
        return "Saving team resources for Harvesters."
    end
    if com:GetIsTechOnCooldown(id) then return "Structure is on cooldown." end
    local node=com:GetTechTree():GetTechNode(id)
    if not node or not node:GetAvailable() then return "Required tech is not available." end
    local need=supply(id)
    if need>0 and freeSupply()<need then
        return string.format("Need %d supply. %d free.",need,freeSupply()),true
    end
    local allowed,affordable=com:GetTechAllowed(id,node,com)
    if not allowed or not affordable then
        return "Structure unavailable. Check tech requirements or structure limits."
    end
end

-- Only support structures can be consumed. Keep hive defenses, active fights,
-- recently placed structures and units currently helping nearby players.
local function candidate(now)
    if freeSupply()>=30 then return end
    local best,score
    local hives=GetEntitiesAliveForTeam("Hive",2)
    local function protected(e,pos)
        for _,h in ipairs(hives) do
            local room=h:GetLocationName()
            if (room and room~="" and room==e:GetLocationName()) or (pos-h:GetOrigin()):GetLength()<14 then return true end
        end
        for team=1,2 do
            if #GetEntitiesAliveForTeamWithinRange("Player",team,pos,12)>0 then return true end
        end
        local hit=e.GetTimeOfLastDamage and e:GetTimeOfLastDamage()
        return (hit and hit>0 and now-hit<30) or (e.GetIsInCombat and e:GetIsInCombat())
            or (e.GetIsUnderFire and e:GetIsUnderFire()) or e.target or e.moving
            or (e.GetIsRooted and not e:GetIsRooted())
    end
    for i=2,#choices do
        local units={}
        -- Exclude Gorge Toys and any player-built subclasses.
        for _,unit in ipairs(GetEntitiesAliveForTeam(choices[i],2)) do
            if unit:GetClassName()==choices[i] and unit.GetCanConsume and not A.practice(unit) then units[#units+1]=unit end
        end
        for _,e in ipairs(units) do
            if e:GetIsConsuming() or e:GetIsConsumed() then return end
            local pos,born=e:GetOrigin(),e:GetCreationTime()
            if born and now-born>=120 and e:GetIsBuilt() and e:GetCanConsume()
                and not (e.GetIsResearching and e:GetIsResearching()) and supply(e:GetTechId())>0 and not protected(e,pos) then
                local rank=0
                if not GetIsPointOnInfestation(pos) then rank=2
                else
                    for _,other in ipairs(units) do
                        if other~=e and other:GetIsBuilt() and (pos-other:GetOrigin()):GetLength()<10 then rank=1 break end
                    end
                end
                if not best or rank>score or (rank==score and born<best:GetCreationTime()) then
                    best,score=e,rank
                end
            end
        end
    end
    return best
end
local function execute(brain,com,tech,pos,host)
    local previous=com.isBotRequestedAction
    local ok,success=pcall(brain.ExecuteTechId,brain,com,tech,pos,host)
    com.isBotRequestedAction=previous
    if not ok then Shared.Message("[SiegeX] Gorge request failed "..tostring(success)) end
    return ok and success
end

local function pending(s,q)
    for _,r in ipairs(s.queue) do if r==q then return true end end
    return false
end

local idle={name="SiegeXGorgeIdle",weight=0,perform=function() end}
local function evaluate(bot,brain,com)
    if not state or state.com~=com or state.brain~=brain then return idle end
    local s=session()
    if not s or s.com~=com or s.brain~=brain then return idle end
    local now=Shared.GetTime()
    if now<s.nextSpend then return idle end
    local supplyRequest
    for _,q in ipairs(s.queue) do
        if now>=q.retry and not invalid(q,now) then
            local reason,short=waiting(com,q.id)
            local needsCysts=short and (not q.cystAt or (not q.replaced and now-q.cystAt>=9)) and select(3,site(q,com))
            if not reason or needsCysts then
                return {name="SiegeXGorgeRequest",weight=1950,perform=function()
                    local at=Shared.GetTime()
                    if session()~=s or at<s.nextSpend or not pending(s,q) then return end
                    local stop=invalid(q,at)
                    if stop then return remove(s,q,stop) end
                    local wait,needsSupply=waiting(com,q.id)
                    if wait and not needsSupply then return end
                    local pos,why,target,node,retrySite=site(q,com)
                    if target then return spread(s,q,com,target,node,at) end
                    if retrySite then
                        q.retry,q.reason=at+2,why
                        if not q.siteNotice then
                            q.siteNotice=true
                            reply(q.client,q.name..". "..why.." Retrying on infested ground.")
                        end
                        return
                    end
                    if not pos then return remove(s,q,why) end
                    if needsSupply then return end
                    if execute(brain,com,q.id,pos,com) then
                        s.nextSpend=at+2
                        charge(q,at)
                        remove(s,q,"Placed.")
                    else
                        remove(s,q,"Placement rejected. Check the site and structure limits.")
                    end
                end}
            end
            if short and not q.recycled then supplyRequest=supplyRequest or q end
            if q.reason~=reason and now>=(q.notice or 0) then
                reply(q.client,q.name..". "..reason)
                q.notice=now+5
            end
            q.reason,q.retry=reason,now+1
        end
    end
    -- Unlike the original background cleanup, reclaim only for a viable
    -- pending request. Recheck everything if a higher-priority action ran.
    local q=supplyRequest
    if q and kSiegeConfig.gorgeRequestRecycle and now>=s.nextCheck then
        s.nextCheck=now+3
        local target=site(q,com) and candidate(now)
        if target then
            return {name="SiegeXGorgeConsume",weight=1050,perform=function()
                local at=Shared.GetTime()
                if session()~=s or at<s.nextSpend or not pending(s,q) or invalid(q,at)
                    or q.recycled or not kSiegeConfig.gorgeRequestRecycle then return end
                local _,short=waiting(com,q.id)
                if short and site(q,com) and candidate(at)==target
                    and execute(brain,com,kTechId.Consume,target:GetOrigin(),target) then
                    q.recycled=true
                    charge(q,at)
                    s.nextCheck=at+15
                end
            end}
        end
    end
    return idle
end

-- Copy the current actions only for a commander with requests. Leave TEH's
-- shared table and any map-specific action lists unmodified.
local originalActions=AlienCommanderBrain.GetActions
function AlienCommanderBrain:GetActions(...)
    local actions=originalActions(self,...)
    if not state or state.brain~=self or #state.queue==0 or not enabled() then return actions end
    local result={}
    for key,action in pairs(actions) do result[key]=action end
    result[#result+1]=evaluate
    return result
end

-- Higher priority actions can occupy the commander for the entire timeout.
-- Close menus and expire requests independently of the next bot decision.
local nextUpdate=0
Event.Hook("UpdateServer",function()
    if not state then return end
    local now=Shared.GetTime()
    if now<nextUpdate then return end
    nextUpdate=now+0.25
    local s=session()
    if not s then return end
    for client,menu in pairs(s.menus) do
        local p=client:GetControllingPlayer()
        if now>=menu.opened+9 or p~=menu.player or not gorge(p) then
            s.menus[client]=nil
            Server.SendNetworkMessage(client,"SiegeXGorgeClose",{},true)
        end
    end
    for i=#s.queue,1,-1 do
        local q=s.queue[i]
        local why=invalid(q,now)
        if why then remove(s,q,why) end
    end
    if #s.queue==0 and not next(s.menus) and now>=s.nextSpend and now>=s.nextCheck then state=nil end
end)
