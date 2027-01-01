-- A bot as a target in pre-combat, for trying out weapons alone (preCombat.dummy in SiegeX.json, or
-- !sxset preCombat.dummy still | attack | off). While only one team has players in the arena, a bot of the other team is
-- put into that team's half. It is a real player with a session like anybody else's, so that every hit looks and sounds
-- as on a player, and it goes back to where it was when the last one leaves, a player of its own team comes in,
-- the setting is switched off or pre-combat ends. It takes no place and is not on the board.
-- Loaded by precombat/Server.lua, which hands over what it needs.
function SiegeXDummy(H)
    local P=SiegeXPractice
    local kRetry=3              -- seconds until the next look for a bot or a place
    local kRest=4               -- seconds without a hit until it is as good as new
    local nextTry,told=0,{}

    local function mode()
        local m=kSiegeConfig and kSiegeConfig.preCombatDummy
        return (m=="still" or m=="attack") and m or nil
    end

    -- A place on the ground floor of that side's half, seen from its end if there is one.
    local function place(side)
        local first
        for _,x in ipairs({16,14,18,12,20}) do
            for _,z in ipairs({0,-3,3,-6,6,-9,9,-12,12,-15,15,-18,18}) do
                local pos=H.clearFloor(P.world(Vector(side*x,.2,z)))
                local y=pos and (pos-P.room:GetOrigin()).y
                if y and y>-.2 and y<.7 then
                    first=first or pos
                    for _,from in ipairs({z,0,-9,9}) do
                        local eye=P.world(Vector(side*22,1.6,from))
                        if Shared.TraceRay(eye,pos+Vector(0,1,0),CollisionRep.Move,PhysicsMask.AllButPCsAndRagdolls,
                            EntityFilterAll()).fraction>=1 then return pos end
                    end
                end
            end
        end
        return first
    end

    -- The plainest body of the team: a marine on foot before one with a jetpack, a Skulk before the rest.
    -- Only bodies the arena itself gives out: not one inside an Onos, nor another mod's own (a Spider).
    local function pick(team)
        local usual={}
        if team==1 then usual[Marine.kMapName],usual[JetpackMarine.kMapName]=true,true
        else for _,name in pairs(P.forms) do usual[_G[name].kMapName]=true end end
        local best,client
        for _,p in ipairs(GetEntities("Player")) do
            local c=Server.GetOwner(p)
            if c and c:GetIsVirtual() and not P.sessions[c] and p:GetTeamNumber()==team and p:GetIsAlive()
                and usual[p:GetMapName()] then
                local plain=p:GetMapName()==(team==1 and Marine or Skulk).kMapName
                if not best or plain then best,client=p,c end
                if plain then break end
            end
        end
        return best,client
    end

    local function say(team,text)
        for client,s in pairs(P.sessions) do
            if s.team==team and not s.dummy and not told[client] and BuildChatMessage then
                told[client]=true
                Server.SendNetworkMessage(client,"Chat",BuildChatMessage(false,"Pre-combat",-1,kTeamReadyRoom,kNeutralTeamType,text),true)
            end
        end
    end

    -- Every tick of the arena.
    local function update(now)
        local wanted=mode()
        local people,dummy={0,0},{}
        for client,s in pairs(P.sessions) do
            if s.dummy then dummy[s.team]=client else people[s.team]=people[s.team]+1 end
        end
        for team=1,2 do
            local client=dummy[team]
            if client and (not wanted or people[team]>0 or people[3-team]==0) then
                H.leave(client,P.sessions[client])
            elseif not client and wanted and people[team]==0 and people[3-team]>0 and now>=nextTry then
                nextTry=now+kRetry
                local side=P.side(3-team)
                local p,bot=pick(team)
                local pos=p and place(side)
                if not p then
                    say(3-team,"The test dummy needs a living bot on the other team.")
                elseif not pos then
                    say(3-team,"There is no room for the test dummy in this arena.")
                else
                    local s=H.save(p)
                    s.dummy={pos=pos,yaw=P.yaw()+side*math.pi*.5}
                    P.sessions[bot]=s
                    local ok,ready=pcall(H.equip,s)
                    if not ok or not ready then
                        if not ok then Shared.Message("[SiegeX] Practice dummy: "..tostring(ready)) end
                        H.leave(bot,s)
                    end
                end
            end
        end
        if not wanted then told={} end
    end

    -- It stays where it is put, and is whole again a few seconds after the last hit.
    function P.tend(s,p,now)
        local d=p:GetOrigin()-s.dummy.pos
        if d.x*d.x+d.z*d.z>.5 or math.abs(d.y)>1.5 then H.move(p,s.dummy.pos,s.dummy.yaw) end
        if now<(s.dummy.nextCare or 0) then return end
        s.dummy.nextCare=now+1
        H.reload(p)
        if s.hurt and now-s.hurt>=kRest then
            s.hurt=nil
            H.refill(p)
        end
        local weapon=p.GetWeaponInHUDSlot and p:GetWeaponInHUDSlot(1)
        if weapon and p:GetActiveWeapon()~=weapon then p:SetActiveWeapon(weapon:GetMapName()) end
    end

    -- Whom it can hit: out of his own end, not protected, near enough and in sight.
    local function victim(s,p)
        local eye,best,dist,aim=p:GetEyePos(),nil,s.team==1 and 25 or 2.2
        for _,other in pairs(P.sessions) do
            local q=other.team~=s.team and not other.waitEnds and H.current(other)
            if q and q:GetIsAlive() and not P.safe(q) and not H.protected(other) then
                local at=q.GetEngagementPoint and q:GetEngagementPoint() or q:GetOrigin()+Vector(0,.8,0)
                local d=(at-eye):GetLength()
                if d<dist and Shared.TraceRay(eye,at,CollisionRep.Move,PhysicsMask.AllButPCsAndRagdolls,EntityFilterAll()).fraction>=1 then
                    best,dist,aim=q,d,at-eye
                end
            end
        end
        return best,aim
    end

    -- Its moves, in place of what the bot had in mind: it stands, and with "attack" fires for a second out of three.
    function P.drive(s,p,input)
        if s.swallowed then input.commands=Move.PrimaryAttack return end        -- it chops its way out
        input.move,input.commands=Vector(0,0,0),0
        local yaw,pitch=s.dummy.yaw,0
        if mode()=="attack" and not s.waitEnds then
            local q,aim=victim(s,p)
            if q then
                yaw,pitch=GetYawFromVector(aim),GetPitchFromVector(aim)
                if s.team==2 or Shared.GetTime()%3<1 then input.commands=Move.PrimaryAttack end
            end
        end
        input.yaw,input.pitch=yaw-p:GetBaseViewAngles().yaw,pitch
    end

    return update
end
