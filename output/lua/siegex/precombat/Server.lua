Script.Load("lua/siegex/Lifetime.lua")
local life=SiegeXLifetime
Script.Load("lua/siegex/precombat/Placement.lua")
local P=SiegeXPractice
local waiting,locked={},{}
local function clear(pos,half)
    return not Shared.CollideBox(half,pos,CollisionRep.Move,PhysicsMask.AllButPCsAndRagdolls,EntityFilterAll())
end
local function floorAt(q)
    local hit=Shared.TraceRay(q+Vector(0,2,0),q-Vector(0,6,0),CollisionRep.Move,PhysicsMask.AllButPCsAndRagdolls,EntityFilterAll())
    if hit.fraction>=1 or hit.normal.y<.75 then return end
    local pos=hit.endPoint+Vector(0,.04,0)
    if not SiegeXWater.surface(pos) and clear(pos+Vector(0,1.35,0),Vector(1,1.28,1)) then return pos end
end
local function base(team)
    for _,entity in ipairs(GetEntitiesForTeam(team==1 and "CommandStation" or "Hive",team)) do
        if entity:GetIsAlive() then
            local tech=entity.GetAttached and entity:GetAttached()
            return (tech or entity):GetOrigin()
        end
    end
    -- TEH's Origin Form starts without a Hive. The team's starting tech point is where it would stand.
    local rules=GetGamerules()
    local side=rules and rules[team==1 and "GetTeam1" or "GetTeam2"](rules)
    local point=side and side.GetInitialTechPoint and side:GetInitialTechPoint()
    return point and point:GetOrigin()
end
local function taken(pos,home)
    for _,point in ientitylist(Shared.GetEntitiesWithClassname("TechPoint")) do
        local at=point:GetOrigin()
        if (at-home):GetLength()>2 and (at-pos):GetLength()<4.5 then return true end
    end
    for _,point in ientitylist(Shared.GetEntitiesWithClassname("ResourcePoint")) do
        if (point:GetOrigin()-pos):GetLength()<2.5 then return true end
    end
    return SiegeXOnStairs and SiegeXOnStairs(pos,.6) or false
end
-- Buildings that stand already. floorAt looks at the map only. Infantry Portals keep well away (gap), so that nobody
-- comes back to life on the pad or beside it.
local function crowded(pos,team,gap)
    return gap>0 and #GetEntitiesForTeamWithinRange("InfantryPortal",team,pos,gap)>0
        or #GetEntitiesWithMixinForTeamWithinRange("Construct",team,pos,gap>0 and 2.4 or 1.6)>0
end
local function entrance(team)
    for _,pad in ientitylist(Shared.GetEntitiesWithClassname("SXCombatPad")) do
        if tonumber(pad.activationTeam)==team then return floorAt(pad:GetOrigin()) end
    end
    local home=base(team)
    if not home then return end
    -- Prefer a short, clear approach on the starting tech point's floor.
    -- Keep the centre free for the chair/hive, spawns and starting structures.
    local points=PointArray()
    -- Eight to nine metres off, so that the ground round the chair stays free for buildings, then nearer or farther.
    -- Never on another tech point, a resource node or stairs.
    -- In a small base with a portal everywhere rather nearer to one than no pre-combat.
    for _,gap in ipairs(team==1 and {5,4.2,3.6,3,2.6,0} or {2.6,0}) do
    for _,radius in ipairs({8.5,9,8,9.5,10,7.5,7,6.5,6,5,11,12,13}) do
        for i=0,31 do
            local angle=i*math.pi/16
            local dir=Vector(math.cos(angle),0,math.sin(angle))
            local pos=floorAt(home+dir*radius)
            if pos and math.abs(pos.y-home.y)<1.5 and not crowded(pos,team,gap) and not taken(pos,home) then
                local from=home+dir*3
                local sight=Shared.TraceRay(from+Vector(0,1,0),pos+Vector(0,1,0),
                    CollisionRep.Move,PhysicsMask.AllButPCsAndRagdolls,EntityFilterAll())
                if sight.fraction==1 and Pathing.GetPathPoints(from,pos,points)
                    and #points>0 and (points[#points]-pos):GetLength()<1 then
                    return pos
                end
            end
        end
    end
    end
end
-- Spawn real marine structures with their normal use points, collision,
-- deploy animation and purchase menus. They are not commander-built tech.
local shops={}
local function noTech() end
local function never() return false end
-- The game's own Armory gives health and ammo and leaves armor to the welder. In here it mends that too, once the health
-- is full, as TEH's does: 10 points each time, for whoever stands at it and looks at it. Where the game's (TEH's) has
-- just done so, nothing is added.
local function mends(armory)
    local wants,give=armory.GetShouldResupplyPlayer,armory.ResupplyPlayer
    if not wants or not give then return end
    armory.GetShouldResupplyPlayer=function(self,p)
        if wants(self,p) then return true end
        if not p:GetIsAlive() or p:GetArmor()>=p:GetMaxArmor() or p:GetHealth()<p:GetMaxHealth()
            or HasMixin(p,"Stun") and p:GetIsStunned() then return false end
        local look,there=p:GetViewAngles():GetCoords().zAxis,GetNormalizedVector(self:GetOrigin()-p:GetOrigin())
        return look:DotProduct(there)>.75 and self:GetTimeToResupplyPlayer(p)
    end
    armory.ResupplyPlayer=function(self,p)
        local well,armor=p:GetHealth()>=p:GetMaxHealth(),p:GetArmor()
        give(self,p)
        if not well or armor>=p:GetMaxArmor() or p:GetArmor()>armor then return end
        p:AddArmor(self.kWeldAmount or 10,false)
        self:TriggerEffects("armory_health",{effecthostcoords=Coords.GetTranslation(p:GetOrigin())})
        self.resuppliedPlayers[p:GetId()]=Shared.GetTime()
    end
end
local function shop(class,tech,z)
    local ent=Server.CreateEntity(class.kMapName,{origin=P.world(Vector(-P.plan.shop,0,z)),teamNumber=1})
    if not ent then
        Shared.Message("[SiegeX] Could not create practice "..class.kMapName)
        return
    end
    shops[ent:GetId()]=ent
    -- Practice structures must not use up the live team's supply.
    local team=ent:GetTeam()
    if ent.supplyAdded and team and team.RemoveSupplyUsed then
        team:RemoveSupplyUsed(ent.supplyCost or 0)
        ent.supplyAdded=false
    end
    ent.UpdateTechAvailability=noTech
    ent.GetRequiresPower=never
    ent.GetIsSelectable=never
    ent.GetCanBeRecycled=never
    ent:SetAngles(Angles(0,P.yaw(),0))
    ent:SetTechId(tech)
    ent:SetPowerOn()
    -- Avoid the construction event which credits the live team and stats.
    ent.isGhostStructure=false
    ent.constructionComplete=true
    ent.buildFraction=1
    ent:SetHealth(ent:GetMaxHealth())
    ent:SetArmor(ent:GetMaxArmor())
    ent.deployed=true
    if ent:isa("Armory") then
        mends(ent)
        if ent.OnWarmupCreate then ent:OnWarmupCreate() end
    end
end
local function setupShops()
    shop(AdvancedArmory,kTechId.AdvancedArmory,-5)
    if P.splitLabs then
        -- With TEH every lab sells Jetpacks, Exosuits and the Cannon, so one will do. Its menu goes by what is
        -- unlocked, and in here that is everything (Client.lua). Not a plain lab: TEH's bot commander looks for
        -- those to upgrade. TEH specialises the base class by tech ID, its subclasses cannot be spawned.
        shop(PrototypeLab,kTechId.JetpackPrototypeLab,5)
    else
        shop(PrototypeLab,kTechId.ExoPrototypeLab or kTechId.PrototypeLab,5)
    end
    if SXPracticeCrag then
        local crag=Server.CreateEntity(SXPracticeCrag.kMapName,{origin=P.world(Vector(P.plan.pad,0,5.5))})
        if crag then
            shops[crag:GetId()]=crag
            crag:SetAngles(Angles(0,P.yaw(),0))
        end
    end
end
-- Deal every enabled arena once before any returns, and never the same one
-- twice in a row. The bag survives round resets.
local bag,lastLayout={}
function P.deal() bag={} end        -- the list of arenas to skip may have changed
local function pickLayout(rules)
    -- Values 1 and 2 belonged to two retired arenas. Maps still set to them get a random one.
    local fixed=(tonumber(rules.practiceLayout) or 0)-2
    if SiegeXRooms[fixed] then return fixed end
    if #bag==0 then
        local skip={}
        for _,name in ipairs(kSiegeConfig and kSiegeConfig.preCombatSkip or {}) do skip[string.lower(name)]=true end
        for i,room in ipairs(SiegeXRooms) do
            if not skip[string.lower(room.name)] then bag[#bag+1]=i end
        end
        if #bag==0 then for i=1,#SiegeXRooms do bag[i]=i end end
    end
    local i=math.random(#bag)
    if bag[i]==lastLayout and #bag>1 then i=i%#bag+1 end
    lastLayout=table.remove(bag,i)
    return lastLayout
end
-- Practice water is safe: no air timer and no drowning.
local pools={}
local function fillPools(layout)
    for _,w in ipairs(SiegeXRooms[layout].water or {}) do
        local pool=Server.CreateEntity(SiegeWater.kMapName,{origin=P.world(Vector(w[1],w[2],w[3])),
            angles=Angles(0,P.yaw(),0),scale=Vector(w[4]/.479,w[5]/.479,w[6]/.479),
            action=0,listenMessage="",drownDamage=0})
        if pool then
            pool:SetAngles(Angles(0,P.yaw(),0))
            pool.sxAxes=Angles(0,P.yaw(),0):GetCoords()
            pools[pool:GetId()]=pool
        end
    end
end
local function open(rules)
    local blue,amber=entrance(1),entrance(2)
    if blue and amber and (blue-amber):GetLength()>4 then
        local center,turned=P.findRoom()
        if not center then
            Shared.Message("[SiegeX] No clear space for the arena on this map. Set one in preCombatSpots (sg_Config.lua). Skipping pre-combat.")
            return
        end
        local layout=pickLayout(rules)
        local room=Server.CreateEntity(SXPracticeRoom.kMapName,{origin=center,turned=turned,layout=layout,blue=blue,amber=amber})
        if room and P.room then
            setupShops()
            fillPools(layout)
            Shared.Message("[SiegeX] Pre-combat arena: "..SiegeXRooms[layout].name.." (62 x 42 m)")
            Shared.Message(string.format("[SiegeX] Practice portals Marine (%.2f, %.2f, %.2f) Alien (%.2f, %.2f, %.2f)",
                blue.x,blue.y,blue.z,amber.x,amber.y,amber.z))
        end
        return room
    end
    Shared.Message("[SiegeX] Check ns2siege_combat_teleport positions. No clear portal pair.")
end

local function move(p,pos,yaw)
    p:SetOrigin(pos)
    p:SetVelocity(Vector(0,0,0))
    p:SetBaseViewAngles(Angles(0,0,0))
    p:SetViewAngles(Angles(0,yaw,0))
    p.timeOfLastPhase=Shared.GetTime()
    if HasMixin(p,"LOS") then p:MarkNearbyDirtyImmediately() end
end
-- Resolve before calling methods. A disconnect or team change can already
-- have invalidated the old player userdata, including GetIsDestroyed itself.
local function current(s)
    local p=Shared.GetEntity(s.playerId)
    if p and rawequal(p,s.player) then return p end
    -- Swallowed by an Onos or let out again: the devour has made a new player of him (Devour.lua).
    if not s.swallowed then return end
    local ok,q=pcall(s.client.GetControllingPlayer,s.client)
    if ok and q and rawequal(Shared.GetEntity(q:GetId()),q) and q:GetTeamNumber()==s.team and q:isa("Marine") then
        s.player,s.playerId=q,q:GetId()
        return q
    end
end
local function session(p)
    if not p or not p:isa("Player") then return end
    local s=P.sessions[Server.GetOwner(p)]
    if s and current(s)==p then return s end
end
-- Spawn protection. Each start gives it for up to preCombatProtection seconds. It ends sooner on
-- leaving the own spawn end or attacking. Nobody can hurt a protected player, or be hurt by one.
local function protection()
    return tonumber(kSiegeConfig and kSiegeConfig.preCombatProtection) or 8
end
local function protected(s)
    if not s.shieldEnds or Shared.GetTime()>=s.shieldEnds then return false end
    local p=current(s)
    return p~=nil and P.safe(p)
end
local function tellShield(s,ends)
    local p=current(s)
    if not p then return end
    for client,other in pairs(P.sessions) do
        local viewer=current(other)
        if viewer and Server.GetOwner(viewer)==client then
            Server.SendNetworkMessage(client,"SXPracticeShield",{id=p:GetId(),ends=ends},true)
        end
    end
end
local function dropShield(s)
    local shown=s.shieldEnds
    s.shieldEnds=nil
    if shown then tellShield(s,0) end
end
local function armShield(s)
    dropShield(s)
    if protection()<=0 then return end
    s.shieldEnds=Shared.GetTime()+protection()
    tellShield(s,s.shieldEnds)
end
local function updateShield(s,p,now)
    if not s.shieldEnds then return end
    if now>=s.shieldEnds then s.shieldEnds=nil
    elseif not P.safe(p) then dropShield(s) end
end
-- Leap, Blink and Shadow Step share the secondary attack button.
local function attacks(p,primary,secondary)
    return primary or (secondary and (p:isa("Spider") or not (p:isa("Skulk") or p:isa("Fade") or p:isa("Vokex"))))
end
-- Read each move, before the weapon acts: a single click is shorter than a tick.
local fighters={Marine,JetpackMarine,Exo}
for _,name in pairs(P.forms) do fighters[#fighters+1]=_G[name] end
local handlers={}
for i,cls in ipairs(fighters) do handlers[i]=cls.HandleAttacks_calls end
for i,cls in ipairs(fighters) do
    local normal=handlers[i]
    if normal then
        cls.HandleAttacks_calls=function(self,primary,secondary,...)
            if P.room and (primary or secondary) then
                local s=session(self)
                if s and protected(s) and attacks(self,primary,secondary) then dropShield(s) end
            end
            return normal(self,primary,secondary,...)
        end
    end
end
-- Prefer a clear spot, then the one farthest from any opponent within 20 metres.
local function spawn(team)
    local best,space,gap
    for _,z in ipairs({0,-3,3,-6,6,-11,11,-15,15}) do
        local pos=P.world(Vector(P.side(team)*P.plan.spawn,.15,z))
        local dist,far=9,400
        for _,s in pairs(P.sessions) do
            local other=current(s)
            if other then
                local d=(pos-other:GetOrigin()):GetLengthSquared()
                dist=math.min(dist,d)
                if s.team~=team then far=math.min(far,d) end
            end
        end
        if not space or dist>space or (dist==space and far>gap) then space,gap,best=dist,far,pos end
    end
    return best
end
local function reload(p)
    if p.SetEnergy and p.GetMaxEnergy then p:SetEnergy(p:GetMaxEnergy()) end
    ForEachChildOfType(p,"Weapon",function(w)
        if w.GetClipSize and w.SetClip then w:SetClip(w:GetClipSize()) end
        if w.GetMaxAmmo and w.ammo~=nil then w.ammo=w:GetMaxAmmo() end
    end)
end
local function refill(p)
    if not p:isa("Exo") then p:SetHealth(p:GetMaxHealth()) end
    p:SetArmor(p:GetMaxArmor())
    reload(p)
end
-- Players who touch nothing hold a place others could use. Input.lua hands over every move of a player, and
-- the time of the last one with a key or a turned mouse counts. A start turns the view, which can look like a
-- mouse move, so the second after it is left out: being knocked out again and again does not keep anybody in.
local kIdleWarning=5
function P.noteInput(p,input)
    local s=session(p)
    if not s then return end
    if s.dummy then return P.drive(s,p,input) end
    local move=input.move
    if input.commands~=0 or move.x~=0 or move.y~=0 or move.z~=0
        or s.seenYaw and (s.seenYaw~=input.yaw or s.seenPitch~=input.pitch) then s.lastInput=Shared.GetTime() end
    s.seenYaw,s.seenPitch=input.yaw,input.pitch
end
local function idles(client,s,p,now)
    local most=tonumber(kSiegeConfig and kSiegeConfig.preCombatAFK) or 30
    if most<=0 then return false end
    local input=s.seenYaw and s.lastInput or not s.seenYaw and now      -- no move seen at all: he is not to blame
    s.active=s.active or now
    if input and input>s.active and (not s.moved or input>s.moved+1) then s.active=input end
    if now-s.active>=most then return true end
    local warn=now-s.active>=most-kIdleWarning
    if warn~=(s.idleWarned or false) then
        s.idleWarned=warn
        Server.SendNetworkMessage(client,"SXPracticeIdle",{ends=warn and s.active+most or 0,out=false},true)
    end
    return false
end
local function respawn(p)
    local dummy=(session(p) or {}).dummy
    if dummy then
        move(p,dummy.pos,dummy.yaw)
        refill(p)
        return
    end
    local team=p:GetTeamNumber()
    move(p,spawn(team),P.yaw()-P.side(team)*math.pi*.5)
    refill(p)
    local s=session(p)
    if s then
        s.moved=Shared.GetTime()
        armShield(s)
    end
end
-- Every death in here is for show only. A real one would send the player to the live
-- respawn queue and end the practice session. The body and the death effect
-- stay behind while the player starts again at their own end.
local function fall(p,burst)
    local ok,err=pcall(function()
        p:TriggerEffects("death",{classname=p:GetClassName(),effecthostcoords=Coords.GetTranslation(p:GetOrigin())})
        if CreateRagdoll and not p:isa("Exo") and not burst then CreateRagdoll(p) end
    end)
    if not ok then Shared.Message("[SiegeX] Practice death effect failed: "..tostring(err)) end
end
-- Blown up: nothing of him to be seen, by nobody, until "ends" (0: to be seen again). The game draws every living player
-- whatever SetIsVisible says, so everybody in here is told (Client.lua). He looks on from behind, as after a real death.
local function gone(s,p,ends)
    s.stayEnds=ends>0 and ends or nil
    p:SetIsVisible(ends<=0)
    if p.SetDesiredCameraDistance then p:SetDesiredCameraDistance(ends>0 and 4 or 0) end
    for client,other in pairs(P.sessions) do
        local viewer=current(other)
        if viewer and Server.GetOwner(viewer)==client then
            Server.SendNetworkMessage(client,"SXPracticeGone",{id=p:GetId(),ends=ends},true)
        end
    end
end
-- The wait after a death. The player keeps his place in P.sessions and stays alive and in his own body, held still at
-- his own end, where nobody can hurt him. So there is no queue of its own that he could be left behind in: whatever
-- ends pre-combat, or takes him out of it, returns him to the base like everybody else inside.
local function release(s)
    if not s.waitEnds then return end
    s.waitEnds,s.waitAt=nil,nil
    local p=current(s)
    if s.stayEnds then
        s.stayEnds=nil
        if p then gone(s,p,0) end
    end
    if p and p.RetrieveMove then p:RetrieveMove() end
    local client=p and Server.GetOwner(p)
    if client then Server.SendNetworkMessage(client,"SXPracticeWait",{ends=0},true) end
end
local function hold(s,p)
    move(p,s.waitAt,P.yaw()-P.side(s.team)*math.pi*.5)
    p:BlockMove()
end
-- Xenocide counts on a real death. The game's own never ends the count, so a Skulk who stays alive blew up again with
-- every move. Here it ends with any death in the arena, also one before the blast. His own game keeps a count as well,
-- which only a new weapon ends. That comes with the next tick: the old one may still be in the middle of its blast.
local function defuse(s,p)
    ForEachChildOfType(p,"XenocideLeap",function(w)
        -- (TEH's has stopped by itself already, but not in his own game.)
        if w.xenociding or w.xenocideTimeLeft then w.xenociding,s.renew=false,true end
    end)
end
local function renew(s,p)
    s.renew=nil
    local old={}
    ForEachChildOfType(p,"XenocideLeap",function(w) old[#old+1]=w end)
    for _,w in ipairs(old) do
        local sound=w.XenocideSoundName
        w.XenocideSoundName=nil
        if sound and IsValid(sound) then sound:Stop() DestroyEntity(sound) end
        local name=w:GetMapName()
        p:RemoveWeapon(w)
        DestroyEntity(w)
        p:GiveItem(name,false)
    end
    if p.SetBypassRagdoll then p:SetBypassRagdoll(false) end
    local bite=p:GetWeaponInHUDSlot(1)
    if bite then p:SetActiveWeapon(bite:GetMapName()) end
end
-- After a Xenocide he first stays where he was, unseen, to look at what it did: this much of the wait.
local kStay=1.75
local function down(p,burst)
    local s=session(p)
    if not s then return end
    if s.waitEnds then return end
    local wait=tonumber(kSiegeConfig and kSiegeConfig.preCombatRespawn) or 3
    fall(p,burst)
    defuse(s,p)
    if p.GetIsParasited and p:GetIsParasited() then p:RemoveParasite() end
    if p.GetIsOnFire and p:GetIsOnFire() then
        if p.Extinguish then p:Extinguish() else p:SetGameEffectMask(kGameEffect.OnFire,false) end
    end
    if wait<=0 or not p.BlockMove then respawn(p) return end
    dropShield(s)
    local now=Shared.GetTime()
    s.waitEnds,s.waitAt,s.moved=now+wait,spawn(s.team),now
    refill(p)
    if burst and p.SetIsVisible then
        gone(s,p,now+math.min(kStay,wait*.6))
        p.spawnReductionTime=nil          -- that is for the round's queue
        p:SetVelocity(Vector(0,0,0))
        p:BlockMove()
    else hold(s,p) end
    Server.SendNetworkMessage(Server.GetOwner(p),"SXPracticeWait",{ends=s.waitEnds},true)
end
-- Gives true while he has to wait.
local function waits(s,p,now)
    if not s.waitEnds then return false end
    if now>=s.waitEnds then
        release(s)
        respawn(p)
        return false
    end
    if s.stayEnds then
        if now<s.stayEnds then return true end
        gone(s,p,0)
        s.waitAt=spawn(s.team)
        hold(s,p)
    end
    -- A Jetpack still lifts, and others can push.
    local d=p:GetOrigin()-s.waitAt
    if d.x*d.x+d.z*d.z>1 or math.abs(d.y)>1.5 then hold(s,p) end
    return true
end
local function burn(client,p)
    Server.SendNetworkMessage(client,"SXPracticeBurned",{},true)
    down(p)
end
-- The game builds an exosuit from modules (ModularExo_*); TEH's has a layout.
local function suitOf(p)
    if not P.splitLabs and ModularExo_ConvertNetMessageToConfig and p:isa("Exo") and p.leftArmModuleType then
        return ModularExo_ConvertConfigToNetMessage(ModularExo_ConvertNetMessageToConfig(p))
    end
    return p.layout
end
local function save(p)
    local s={client=Server.GetOwner(p),player=p,playerId=p:GetId(),team=p:GetTeamNumber(),origin=p:GetOrigin(),yaw=p:GetViewAngles().yaw,
        class=p:GetMapName(),hp=p:GetHealth(),armor=p:GetArmor(),layout=suitOf(p),
        hives={p.oneHive,p.twoHives,p.threeHives,p.fourHives},
        energy=p.GetEnergy and p:GetEnergy(),upgrades=p.GetUpgrades and p:GetUpgrades() or {},
        proto=p.GetPrototypeUpgradeList and p:GetPrototypeUpgradeList() or {},
        traits={},form="Skulk",weapons={},cloakReady=p.siegeCloakReadyAt,pack=p.siegeJumpPack,
        fuel=p.siegeJumpEnergy,exhausted=p.siegeJumpExhausted,parasited=p.GetIsParasited and p:GetIsParasited()}
    if s.pack and SiegeJumpPackTake then SiegeJumpPackTake(p) end
    if p:isa("Exo") then
        s.pilot={}
        for _,key in ipairs({"prevPlayerMapName","prevPlayerHealth","prevPlayerMaxArmor","prevPlayerArmor",
            "prevParasited","prevParasitedTime","grenadesLeft","grenadeType","minesLeft"}) do
            s.pilot[key]=p[key]
        end
        s.stored={}
        for _,id in ipairs(p.storedWeaponsIds or {}) do
            local weapon=Shared.GetEntity(id)
            if weapon and weapon:isa("Weapon") and not weapon:GetParent() then
                s.stored[#s.stored+1]={id=id,entity=weapon}
            end
        end
        p.storedWeaponsIds=nil
    end
    if p:isa("Marine") and not p:isa("Exo") then
        local active=p:GetActiveWeapon()
        ForEachChildOfType(p,"Weapon",function(w)
            table.insert(s.weapons,{name=w:GetMapName(),active=w==active,clip=w.GetClip and w:GetClip(),
                ammo=w.ammo,mines=w.minesLeft,grenades=w.grenadesLeft})
        end)
    end
    return s
end
local function prototype(p,ids)
    if not p.SetPrototypeUpgrade then return end
    for _,id in ipairs(ids) do p:SetPrototypeUpgrade(id,true) end
    if p.OnPrototypeUpgradesApplied then p:OnPrototypeUpgradesApplied() end
end
local function clearBuilds(s)
    for _,list in pairs(s.builds or {}) do
        for _,entry in ipairs(list) do
            if rawequal(Shared.GetEntity(entry.id),entry.entity) then DestroyEntity(entry.entity) end
        end
    end
    s.builds=nil
end
local function avatar(s,name,pos,layout)
    clearBuilds(s)
    local p=current(s)
    if not p then return end
    local res=p:GetResources()
    local nextPlayer=life.replace(p,name,s.team,false,pos,type(layout)=="table" and layout or layout and {layout=layout} or nil)
    if not nextPlayer then return end
    s.player,s.playerId=nextPlayer,nextPlayer:GetId()
    -- The shield goes by player id, and a new suit is a new player.
    if s.shieldEnds then tellShield(s,s.shieldEnds) end
    nextPlayer:SetResources(res)
    return nextPlayer
end
local function equip(s)
    local alien=s.team==2
    local cls=alien and _G[s.form] or Marine
    local p=avatar(s,cls.kMapName,spawn(s.team))
    if not p then return false end
    if alien then
        p:ClearUpgrades()
        for _,id in pairs(s.traits) do
            p:GiveUpgrade(id)
        end
        p.oneHive,p.twoHives,p.threeHives=true,true,true
        if p.UpdateArmorAmount then p:UpdateArmorAmount(3,12) end
        if p.UpdateHealthAmount then p:UpdateHealthAmount(0,12) end
    end
    if not alien then
        p:SetMaxArmor(p:GetArmorAmount(3))
    end
    respawn(p)
    return true
end
local function forget(client,s)
    release(s)
    if s.swallowed then P.letGo(s) end
    clearBuilds(s)
    for _,ref in ipairs(s.stored or {}) do
        local weapon=life.live(ref)
        if weapon and weapon:isa("Weapon") and not weapon:GetParent() then DestroyEntity(weapon) end
    end
    P.sessions[client]=nil
end
local function restoreWeapons(p,s)
    local ids={}
    for _,ref in ipairs(s.stored or {}) do
        local weapon=life.live(ref)
        if weapon and not weapon:GetParent() then ids[#ids+1]=ref.id end
    end
    -- An empty table would suppress the normal ejection loadout.
    p.storedWeaponsIds=#ids>0 and ids or nil
    s.stored=nil
end
-- A place next to the team's pad, or nil. Only one a player could walk to from the pad: floor of the level at about the
-- pad's height, inside a named room, room for the largest player, nobody and nothing standing there, a free line from
-- the pad (no wall, building or shut door between) and a way on the bots' walking floor. So never outside the map.
local kBeside={2.6,3.2,4,2.3}
local function beside(p,s)
    local pad=floorAt(P.pad(s.team))
    if not pad then return end
    local up=Vector(0,1.35,0)
    local filter=EntityFilterOneAndIsa(p,"Player")
    local from=Pathing.GetClosestPoint(pad)
    if not from or (from-pad):GetLength()>1.5 then return end
    local turn=math.random()*math.pi*2
    for _,radius in ipairs(kBeside) do
        for i=0,11 do
            local angle=turn+i*math.pi/6
            local q=floorAt(pad+Vector(math.cos(angle)*radius,0,math.sin(angle)*radius))
            if q and math.abs(q.y-pad.y)<.75 and not P.onPad(q,P.pad(s.team),2) and GetLocationForPoint(q+up)
                and #GetEntitiesWithinRange("Player",q,1.25)==0
                and not Shared.CollideBox(Vector(.8,1.25,.8),q+up,CollisionRep.Move,PhysicsMask.AllButPCsAndRagdolls,filter)
                and Shared.TraceCapsule(pad+up,q+up,.5,.5,CollisionRep.Move,PhysicsMask.AllButPCsAndRagdolls,filter).fraction>=1 then
                local floor=Pathing.GetClosestPoint(q)
                local points=PointArray()
                if floor and (floor-q):GetLength()<1 and Pathing.GetPathPoints(from,floor,points) and #points>0
                    and (points[#points]-floor):GetLength()<1 then
                    local length,last=0,from
                    for n=1,#points do length,last=length+(points[n]-last):GetLength(),points[n] end
                    if length<radius*2+1 then return q end
                end
            end
        end
    end
end
-- Back to where he came in from, which is on the pad. aside: next to it, for a player who was AFK.
local function leave(client,s,aside)
    release(s)
    if s.swallowed then P.letGo(s) end
    dropShield(s)
    local p=current(s)
    if p and p:GetIsAlive() and Server.GetOwner(p)==client and p:GetTeamNumber()==s.team then
        local pos=s.origin
        local q=not aside and floorAt(s.origin)
        if q and #GetEntitiesWithinRange("Player",q,1.25)==0 then pos=q
        else
            -- Where he came in from is always a place he can stand on, so that is what counts if nothing else is found.
            local ok,free=life.try("place beside the pad",beside,p,s)
            if ok and free then pos=free end
        end
        p=avatar(s,s.class,pos,s.layout)
        if not p then error("practice player restoration failed") end
        move(p,pos,s.yaw)
        if #s.weapons>0 then
            p:DestroyWeapons()
            for _,item in ipairs(s.weapons) do
                local w=p:GiveItem(item.name,item.active)
                if w then
                    if item.clip and w.SetClip then w:SetClip(item.clip) end
                    if item.ammo then w.ammo=item.ammo end
                    if item.mines then w.minesLeft=item.mines end
                    if item.grenades then w.grenadesLeft=item.grenades end
                end
            end
        end
        -- The Ninja Cloak comes back with his weapons, and goes on recharging as if he had not been away.
        if s.cloakReady then p.siegeCloakReadyAt=s.cloakReady end
        if s.pack and SiegeJumpPackGive then
            SiegeJumpPackGive(p)
            p.siegeJumpEnergy,p.siegeJumpExhausted=s.fuel,s.exhausted
        end
        if s.team==2 then
            p.oneHive,p.twoHives,p.threeHives,p.fourHives=s.hives[1],s.hives[2],s.hives[3],s.hives[4]
            p:ClearUpgrades()
        end
        if p.GiveUpgrade then
            for _,id in ipairs(s.upgrades) do p:GiveUpgrade(id) end
        end
        if s.pilot then
            for key,value in pairs(s.pilot) do p[key]=value end
            restoreWeapons(p,s)
        end
        prototype(p,s.proto)
        -- A parasite caught in here stays here.
        if not s.parasited and p.GetIsParasited and p:GetIsParasited() then p:RemoveParasite() end
        if not s.pilot then p:SetHealth(s.hp) end
        p:SetArmor(s.armor)
        if s.energy then p:SetEnergy(s.energy) end
        locked[client]=true
    end
    forget(client,s)
end
local function leaveSafely(client,s,aside)
    if life.try("leave practice",leave,client,s,aside) then return end
    life.try("end practice wait",release,s)
    -- If the original avatar survived a failed replacement, get it off the arena.
    life.try("practice fallback",function()
        local p=current(s)
        if p and Server.GetOwner(p)==client and p:GetTeamNumber()==s.team then
            move(p,s.origin,s.yaw)
            if s.pilot and p:isa("Exo") then
                restoreWeapons(p,s)
            end
        end
    end)
    life.try("discard practice gear",forget,client,s)
    P.sessions[client]=nil
end
-- Native Buy messages contain tech IDs, not a station ID. Validate against
-- a nearby live practice structure before granting any equipment.
local function nearby(p,kind)
    for id,ent in pairs(shops) do
        if rawequal(Shared.GetEntity(id),ent) and ent:isa(kind) and GetIsUnitActive(ent)
            and (ent:GetOrigin()-p:GetOrigin()):GetLength()<=4 then return ent end
    end
end
local aliases={ClusterGrenade="ClusterGrenadeThrower",GasGrenade="GasGrenadeThrower",
    PulseGrenade="PulseGrenadeThrower",LightMachineGunAcquire="LightMachineGun"}
local function weapon(p,id)
    local name=EnumToString(kTechId,id)
    local cls=_G[aliases[name] or name]
    local map=cls and cls.kMapName or LookupTechData(id,kTechDataMapName)
    if not map then return end
    local w=CreateEntity(map,p:GetEyePos(),1)
    if not w then return end
    if not w:isa("Weapon") then DestroyEntity(w) return end
    local old=p:GetWeaponInHUDSlot(w:GetHUDSlot())
    if old then p:RemoveWeapon(old) DestroyEntity(old) end
    p:AddWeapon(w,true)
    return w
end
-- Purchases are free here, so a changed client could have weapons made without end. A menu needs one message
-- per item: ten at once, then four a second.
local function mayBuy(s)
    local now=Shared.GetTime()
    s.buys=math.min(10,(s.buys or 10)+(now-(s.buysAt or now))*4)
    s.buysAt=now
    if s.buys<1 then return false end
    s.buys=s.buys-1
    s.active=now
    return true
end
-- What an Armory sells the player, by its own list. In the standard game an Advanced Armory has the Jetpack.
local function sells(host,p,id)
    for _,allowed in ipairs(host and host:GetItemList(p) or {}) do
        if id==allowed then return true end
    end
    return false
end
-- An exosuit put together in the game's own menu, free and without research. The game's own sale would take resources
-- and make a new player the arena knows nothing of.
function P.buyExo(p,message)
    if P.splitLabs or not ModularExo_GetIsConfigValid then return false end
    local s=session(p)
    if not s or s.waitEnds or s.team~=1 or not p:GetIsAlive() or not P.safe(p) or not mayBuy(s) then return false end
    local config=ModularExo_ConvertNetMessageToConfig(message)
    -- Without a team it only asks whether such a suit can be built.
    if not ModularExo_GetIsConfigValid(config) or not (nearby(p,"PrototypeLab") or p:isa("Exo") and nearby(p,"Armory")) then return false end
    local suit=avatar(s,Exo.kMapName,spawn(1),ModularExo_ConvertConfigToNetMessage(config))
    if not suit then return false end
    suit:SetMaxArmor(suit:GetArmorAmount(3))
    refill(suit)
    return true
end
function P.buyMarine(p,ids)
    local s=session(p)
    if not s or s.waitEnds or s.team~=1 or not p:GetIsAlive() or p:isa("Exo") or not P.safe(p) then return false end
    local id=ids and ids[1]
    if not id or not current(s) then return false end
    local now=Shared.GetTime()
    if not mayBuy(s) then return false end
    if s.lastPurchase~=now then s.lastPurchase,s.bought=now,{} end
    if s.bought[id] then return false end
    s.bought[id]=true
    local layout=kPrototypeExoCombos and kPrototypeExoCombos[id]
    if not P.splitLabs then
        if id==kTechId.DualMinigunExosuit then layout="MinigunMinigun"
        elseif id==kTechId.DualRailgunExosuit then layout="RailgunRailgun" end
    end
    local carrier
    if layout or id==kTechId.Jetpack or id==rawget(kTechId,"Cannon") then
        if not nearby(p,"PrototypeLab") and (layout or not sells(nearby(p,"Armory"),p,id)) then return false end
        if layout then
            carrier=avatar(s,Exo.kMapName,spawn(1),layout)
            if not carrier then return false end
        elseif id==kTechId.Jetpack then
            if p:isa("JetpackMarine") then return false end
            -- Replace transfers weapons but does not select the old active one.
            local active=p:GetActiveWeapon()
            local activeName=active and active:GetMapName()
            carrier=life.replace(p,JetpackMarine.kMapName,1,true,Vector(p:GetOrigin()))
            if not carrier then return false end
            s.player,s.playerId=carrier,carrier:GetId()
            if s.shieldEnds then tellShield(s,s.shieldEnds) end
            if activeName then carrier:SetActiveWeapon(activeName) end
        else
            carrier=weapon(p,id)
            if not carrier then return false end
        end
        local track=kPrototypeTrackForTechId and kPrototypeTrackForTechId[id]
        local selected={}
        for _,allowed in ipairs(track and kPrototypeUpgradesForTrack[track] or {}) do
            for j=2,#ids do
                if ids[j]==allowed then selected[#selected+1]=allowed break end
            end
        end
        prototype(carrier,selected)
        if layout or id==kTechId.Jetpack then
            p=carrier
            p:SetMaxArmor(p:GetArmorAmount(3))
        end
    else
        local host=nearby(p,"Armory")
        if not host then return false end
        if not sells(host,p,id) or not weapon(p,id) then return false end
    end
    refill(p)
    return true
end
function P.buyAlien(p,ids)
    local s=session(p)
    local now=Shared.GetTime()
    if not s or s.waitEnds or s.team~=2 or current(s)~=p or not p:GetIsAlive() or not P.inside(p)
        or not P.safe(p) or now<(s.nextBuy or 0) or #ids==0 then return false end
    local form,traits=nil,{}
    for _,id in ipairs(ids) do
        local chamber=P.chambers[id]
        if P.forms[id] and not form then
            form=P.forms[id]
        elseif chamber and not traits[chamber] then
            traits[chamber]=id
        else
            return false
        end
    end
    -- A same-lifeform purchase may contain only the newly selected traits.
    if not form then
        for group,id in pairs(s.traits) do traits[group]=traits[group] or id end
    end
    s.active=now
    s.form,s.traits,s.nextBuy=form or s.form,traits,now+.35
    return equip(s)
end

function P.knockout(player,doer)
    if P.digest and P.digest(player) then return true end
    if session(player) then down(player,doer and doer.isa and doer:isa("XenocideLeap")) return true end
end
-- For what does not go through P.damage (the Scansor's tether): is this one to be left alone by that one? So is
-- whoever waits or has his spawn protection, is in his own end, or is not in the arena while the other is.
function P.spares(player,target)
    if not P.room then return false end
    local a,b=session(player),session(target)
    if not a and not b then return false end
    return not a or not b or (a.waitEnds or b.waitEnds or b.swallowed or protected(a) or protected(b) or P.safe(target)) and true or false
end
-- Something a player put down without the game's own build menu: it is his in here, can be shot, and goes with him.
function P.keep(player,entity)
    local s=session(player)
    if not s then return end
    s.builds=s.builds or {}
    local list=s.builds[entity:GetMapName()] or {}
    s.builds[entity:GetMapName()]=list
    table.insert(list,{id=entity:GetId(),entity=entity})
    entity.sxBuilder=s
end
-- Keep native placement, orientation, energy, variants and cooldowns. Divert
-- only the cost, score and per-owner registration during a practice drop.
local function builds(s,id)
    s.builds=s.builds or {}
    local list=s.builds[id] or {}
    s.builds[id]=list
    for i=#list,1,-1 do
        if not rawequal(Shared.GetEntity(list[i].id),list[i].entity) then table.remove(list,i) end
    end
    return list
end
local count=AlienTeam.GetNumDroppedGorgeStructures
function AlienTeam:GetNumDroppedGorgeStructures(player,id,...)
    local s=session(player)
    if s and P.toys[id] then return #builds(s,id) end
    return count(self,player,id,...)
end
for _,key in ipairs({"AddPlayerStructure","AddGorgeStructure"}) do
    local register=AlienTeam[key]
    if register then
        AlienTeam[key]=function(team,p,...)
            if p and p.sxDropping then return end
            return register(team,p,...)
        end
    end
end
for _,key in ipairs({"GetResources","AddResources"}) do
    local normal=Gorge[key]
    if normal then
        Gorge[key]=function(p,...)
            if p.sxDropping then return 100 end
            return normal(p,...)
        end
    end
end
-- AddScore comes from ScoringMixin, which a class only receives with its first
-- instance. Wrap it on the mixin: a Gorge.AddScore set here would have nothing
-- to call yet, and the game would run the mixin's own copy after it anyway.
local addScore=ScoringMixin and ScoringMixin.AddScore
if addScore then
    function ScoringMixin:AddScore(...)
        if self.sxDropping then return end
        return addScore(self,...)
    end
end
for _,name in ipairs({"DropStructureAbility","DropTeamStructureAbility","ProwlerStructureAbility"}) do
    local cls=_G[name]
    local create=cls and cls.CreateStructure
    if create then
        function cls:CreateStructure(coords,p,...)
            local entity=create(self,coords,p,...)
            if entity then entity.sxByGorge=true end           -- for gorge/Group.lua
            if p.sxDropping and entity then
                p.sxDropping.entry={id=entity:GetId(),entity=entity}
            end
            return entity
        end
    end
end
-- A Whip is a team structure. In the arena it is the Gorge's own: no supply, no place in TEH's limit of twelve a team,
-- no commander, no points or resources for whoever destroys it, and none of the health a hit costs it off infestation.
local function ownWhip(whip)
    local team=whip:GetTeam()
    if whip.supplyAdded and team and team.RemoveSupplyUsed then
        team:RemoveSupplyUsed(whip.supplyCost or 0)
        whip.supplyAdded=false
    end
    whip.isHallucination=true           -- TEH leaves those out of its limit and gives nothing for them
    whip.ignoreOrders=true
    whip.GetIsSelectable=never
    whip.GetCanReposition=never
    whip.GetTechAllowed=function() return false,false end
    whip.DeductHealth=function() return false end
    whip.Kill=function(self) DestroyEntity(self) end
end
local drop=DropStructureAbility.DropStructure
function DropStructureAbility:DropStructure(p,origin,dir,ability,...)
    local s=session(p)
    if not s then return drop(self,p,origin,dir,ability,...) end
    local id=ability:GetDropStructureId()
    if s.team~=2 or not P.mayBuild(p,id) or not p:GetIsAlive() or self:GetParent()~=p
        or not P.inside(p) or P.safe(p) or P.toys[id]~=ability or p.sxDropping
        or (origin-p:GetEyePos()):GetLengthSquared()>4 then return false end
    local limit=ability.GetMaxStructures and ability:GetMaxStructures(12) or LookupTechData(id,kTechDataMaxAmount,-1)
    local pending={}
    p.sxDropping=pending
    local ok,result=pcall(drop,self,p,origin,dir,ability,...)
    p.sxDropping=nil
    local entry=pending.entry
    if entry and rawequal(Shared.GetEntity(entry.id),entry.entity) then
        if not ok then
            DestroyEntity(entry.entity)
        else
            local list=builds(s,id)
            if limit>0 and #list>=limit then DestroyEntity(table.remove(list,1).entity) end
            table.insert(list,entry)
            entry.entity.sxBuilder=s
            if entry.entity:isa("Whip") then ownWhip(entry.entity) end
        end
    end
    if not ok then error(result) end
    return result
end
-- The one thing each of TEH's other build weapons can put down in here.
local only={DropTeamStructureAbility=kTechId.Whip,ProwlerStructureAbility=kTechId.Web}
for _,key in ipairs({"DropTeamStructureAbility","ProwlerStructureAbility","AdvancedStructureAbility"}) do
    local cls=_G[key]
    local normal=cls and cls.DropStructure
    if normal then
        function cls:DropStructure(player,origin,dir,ability,...)
            if session(player) then
                if not ability or not only[key] or ability:GetDropStructureId()~=only[key] then return false end
                return DropStructureAbility.DropStructure(self,player,origin,dir,ability,...)
            end
            return normal(self,player,origin,dir,ability,...)
        end
    end
end
-- A practice score belongs to the participant, not a replaceable avatar.
local scores,ranking={},{}
local dirty,nextPublish=false,0
local function joinBoard(client,p,s)
    local id=client:GetUserId()
    if not id or id==0 then id=client end
    local entry=scores[id]
    if not entry then
        entry={kills=0,order=#ranking+1}
        ranking[#ranking+1]=entry
        scores[id]=entry
    end
    entry.name,entry.team=p:GetName(),s.team
    s.score=entry
    dirty=true
end
local function publishScores(now)
    if not dirty or now<nextPublish then return end
    table.sort(ranking,function(a,b)
        if a.kills~=b.kills then return a.kills>b.kills end
        return a.order<b.order
    end)
    local msg={count=math.min(10,#ranking)}
    for i=1,10 do
        local entry=ranking[i]
        msg["name"..i]=entry and entry.name or ""
        msg["kills"..i]=entry and math.min(entry.kills,65535) or 0
        msg["marine"..i]=entry and entry.team==1 or false
    end
    for client,s in pairs(P.sessions) do
        local p=current(s)
        if p and Server.GetOwner(p)==client then
            Server.SendNetworkMessage(client,"SXPracticeScores",msg,true)
        end
    end
    dirty,nextPublish=false,now+.25
end
-- Who killed whom, in the game's own kill feed, for the players in the arena only. The deaths here are for show, so
-- the game sends nothing itself. The text is made by the team, which TEH and the Lerk breath add their pictures to.
local function iconOf(doer)
    local icon
    if doer and doer.GetDeathIconIndex then
        local ok,index=pcall(doer.GetDeathIconIndex,doer)
        icon=ok and type(index)=="number" and index or nil
    end
    return icon or kDeathMessageIcon.None
end
local function feed(target,killer,icon)
    life.try("practice kill feed",function()
        local msg=target:GetTeam():GetDeathMessage(killer,icon or kDeathMessageIcon.None,target)
        for client,s in pairs(P.sessions) do
            local p=current(s)
            if p and Server.GetOwner(p)==client then Server.SendNetworkMessage(client,"DeathMessage",msg,true) end
        end
    end)
end
-- What the game does to somebody who is hit, apart from the damage: the mark on his screen, the flinch, a parasite, an
-- aim knocked off. Each by itself and not the player's OnTakeDamage, which also keeps points and achievements. No alert
-- for the team, and nothing for the bots of the round to remember.
local function feel(target,amount,attacker,doer,point,direction,kind)
    local brain=target.botBrain
    target.botBrain=nil
    life.try("practice hit",function()
        for _,name in ipairs({"Combat","Flinch","Parasite"}) do
            local mixin=_G[name.."Mixin"]
            if mixin and mixin.OnTakeDamage and HasMixin(target,name) then
                mixin.OnTakeDamage(target,amount,attacker,doer,point,direction,kind,true)
            end
        end
        if target:isa("Marine") and (doer:isa("Gore") or doer:isa("Shockwave")) then
            target.interruptAim,target.interruptStartTime=true,Shared.GetTime()
        end
    end)
    target.botBrain=brain
end
-- The game's own DoDamage works out the hit and shows it (hit sound, numbers, red crosshair, blood for everybody near).
-- Only what it takes off goes through "apply" and not the game's TakeDamage, which would kill for real and count for the
-- round's statistics. Gives false when nothing was done.
local function strike(me,apply,doer,amount,target,point,direction,...)
    local struck=false
    local function take(_,total,attacker,from,at,dir,armor,hp,kind)
        struck=true
        if (total or 0)<=0 then return false,0 end
        feel(target,total,attacker,from,at,dir,kind)
        return false,apply(armor or 0,hp or total)
    end
    -- A Gorge's Whip tells the commander in the chair what it hit.
    local tell=SendDamageMessage
    if tell then SendDamageMessage=function(_,...) if me then return tell(me,...) end end end
    target.TakeDamage=take
    local ok,err=pcall(P.strike,doer,amount,target,point,direction,...)
    target.TakeDamage=nil
    SendDamageMessage=tell
    if not ok and not P.strikeFailed then
        P.strikeFailed=true
        Shared.Message("[SiegeX] Practice hit effects failed: "..tostring(err))
    end
    return ok or struck
end
function P.damage(doer,amount,target,point,...)
    if not P.room then return false end
    local attacker=doer:isa("Player") and doer or doer:GetParent()
    if not session(attacker) and HasMixin(doer,"Owner") then attacker=doer:GetOwner() end
    local source=doer.sxBuilder or (attacker and attacker.sxBuilder)
    if source then attacker=current(source) end
    local a,b=session(attacker),target.sxBuilder or session(target)
    if not a and not b then return P.inside(doer) or P.inside(target) end
    if b and (b.waitEnds or b.swallowed) and not target.sxBuilder then return true end
    if not a or not b or a.team==b.team or (not source and protected(a))
        or (not target.sxBuilder and protected(b)) or amount<=0 then return true end
    local exo=target:isa("Exo")
    local beaten=false
    local function apply(armor,hp)
        local hadArmor,hadHealth=target:GetArmor(),target:GetHealth()
        if (not exo and hp>=hadHealth) or (exo and armor>=hadArmor) then
            beaten=true         -- what follows waits until the hit has been shown
            return (exo and 0 or hadHealth)+math.min(armor,hadArmor)*(kHealthPointsPerArmor or 2)
        end
        target:SetArmor(math.max(0,hadArmor-armor))
        if not exo then target:SetHealth(hadHealth-hp) end
        return (exo and 0 or hp)+math.min(armor,hadArmor)*(kHealthPointsPerArmor or 2)
    end
    if not P.strike or not strike(current(a),apply,doer,amount,target,point or target:GetOrigin(),...) then
        local tech=doer.GetTechId and doer:GetTechId()
        local kind=doer.GetDamageType and doer:GetDamageType() or
            (tech and LookupTechData(tech,kTechDataDamageType,kDamageType.Normal)) or kDamageType.Normal
        local _,armor,hp=GetDamageByType(target,attacker,doer,amount,kind,point or target:GetOrigin(),tech)
        apply(armor,hp)
    end
    if b and not target.sxBuilder then b.hurt=Shared.GetTime() end
    if beaten then
        if target.sxBuilder then
            DestroyEntity(target)
            return true
        end
        if a.score then
            a.score.kills=a.score.kills+1
            dirty=true
        end
        b.hitScore=nil
        feed(target,current(a),iconOf(doer))
        down(target)
    else
        if a.score and not target.sxBuilder then
            b.hitScore,b.hitTime,b.hitBy,b.hitIcon=a.score,Shared.GetTime(),a,iconOf(doer)
        end
    end
    return true
end

-- A kill by somebody in the arena that did not come through P.damage.
local function won(s,winner,killer,p,icon)
    if winner and winner.score then
        winner.score.kills=winner.score.kills+1
        dirty=true
    end
    s.hitScore=nil
    feed(p,killer,icon)
end
local function waitAtEnd(s,p)
    local wait=tonumber(kSiegeConfig and kSiegeConfig.preCombatRespawn) or 3
    if wait<=0 or not p.BlockMove then respawn(p) return end
    dropShield(s)
    local now=Shared.GetTime()
    s.waitEnds,s.waitAt,s.moved=now+wait,spawn(s.team),now
    hold(s,p)
    Server.SendNetworkMessage(Server.GetOwner(p),"SXPracticeWait",{ends=s.waitEnds},true)
end
Script.Load("lua/siegex/precombat/Devour.lua")
local carried=SiegeXArenaDevour and SiegeXArenaDevour({current=current,session=session,protected=protected,dropShield=dropShield,
    prototype=prototype,reload=reload,refill=refill,avatar=avatar,spawn=spawn,clearFloor=floorAt,won=won,wait=waitAtEnd})
Script.Load("lua/siegex/precombat/Dummy.lua")
local dummies=SiegeXDummy and SiegeXDummy({current=current,protected=protected,refill=refill,reload=reload,move=move,
    clearFloor=floorAt,save=save,equip=equip,leave=leaveSafely}) or function() end
-- A medpack for a hurt marine every so often: the heal, regeneration, sound and effect of the game's, from nobody and for
-- nothing. The marines' commander has no part in it (below), and it is in none of his statistics. At once when he is low or
-- asks for one, then not again for preCombat.medpackSeconds. The dummy heals by itself.
local kMedBelow=.6
local function medic(s,p,now)
    local every=tonumber(kSiegeConfig and kSiegeConfig.preCombatMedSeconds) or 15
    if every<=0 or s.team~=1 or s.dummy or not p:isa("Marine") or not p.AddRegeneration then return end
    local hp,most=p:GetHealth(),p:GetMaxHealth()
    if s.medAsked and now-s.medAsked>5 then s.medAsked=nil end
    if s.medAt and now-s.medAt<every or hp>=most or hp>=most*kMedBelow and not s.medAsked then return end
    s.medAt,s.medAsked=now,nil
    p:AddHealth(MedPack.kHealth or kMedpackHeal,false,true)
    p:AddRegeneration(MedPack.kRegen)
    p.timeLastMedpack=now
    p:TriggerEffects("medpack_pickup",{effecthostcoords=p:GetCoords()})
end
-- The Crag at the aliens' end (Shared.lua): what one in the round heals, as often, for every alien close to it:
-- about two Onos wide (2.4 m each), not the 14 m of the round. Any lifeform not named here gets the share of its health that the game gives it.
local kCragHeal={Skulk=10,Gorge=15,Lerk=16,Fade=25,Onos=80,Prowler=18}
local kCragReach=5
local nextNurse=0
local function nurse(now)
    if now<nextNurse then return end
    nextNurse=now+(Crag and Crag.kHealInterval or 2)
    local crag
    for id,ent in pairs(shops) do
        if rawequal(Shared.GetEntity(id),ent) and ent:isa("SXPracticeCrag") then crag=ent end
    end
    if not crag then return end
    local healed=false
    for _,s in pairs(P.sessions) do
        local p=s.team==2 and not s.dummy and not s.waitEnds and current(s)
        if p and p:isa("Alien") and p:GetIsAlive() and p:GetHealthScalar()<1
            and (p:GetOrigin()-crag:GetOrigin()):GetLength()<=kCragReach then
            local heal=kCragHeal[EnumToString(kTechId,p:GetTechId())]
                or Clamp(p:GetMaxHealth()*(Crag.kHealPercentage or .042),Crag.kMinHeal or 7,Crag.kMaxHeal or 42)
            if p:AddHealth(heal,false,false,false,nil,true)>0 then healed=true end
        end
    end
    crag.healing=healed
end
-- What a player in here calls out is not for his team or its commander, who can do nothing for him.
for _,class in ipairs({MarineTeam or false,AlienTeam or false}) do
    local alert=class and class.TriggerAlert
    if alert then class.TriggerAlert=function(self,tech,who,...)
        if P.room and who and who.isa and who:isa("Player") and P.inside(who) then
            local s=session(who)
            if s and tech==kTechId.MarineAlertNeedMedpack then s.medAsked=Shared.GetTime() end
            return false
        end
        return alert(self,tech,who,...)
    end end
end
-- The request key does it before that: ammo, structures, orders, mist, drifters and the ping are not asked for from in here at all, nor is
-- the commander's supply drop or TEH's own pack for the marine's resources. A medpack is asked of the arena (medic).
-- Taunts and the like stay. Aliens have no such help in here; theirs are only left out.
local speak=CreateVoiceMessage
if speak then
    function CreateVoiceMessage(p,voice,...)
        if P.room and p and P.inside(p) then
            local data=GetVoiceSoundData(voice)
            local tech=data and data.AlertTechId
            if tech==kTechId.MarineAlertNeedMedpack then
                local s=session(p)
                if s then s.medAsked=Shared.GetTime() end
                local female=data.SoundFemale and p.GetMarineType and p:GetMarineType()==kMarineVariantsBaseType.female
                if data.Sound then StartSoundEffectOnEntity(female and data.SoundFemale or data.Sound,p) end
                return
            end
            if voice==kVoiceId.Ping or tech and tech~=kTechId.None then return end
        end
        return speak(p,voice,...)
    end
end
-- Nor does a commander, person or bot, build, drop, scan or cast anything in here. Refused before it costs or starts a wait.
-- Research and the like have no place on the map and go on.
for _,class in ipairs({MarineCommander or false,AlienCommander or false}) do
    local act=class and class.ProcessTechTreeActionForEntity
    if act then class.ProcessTechTreeActionForEntity=function(self,node,pos,normal,pick,turned,entity,trace,target,...)
        if P.room and node and node:GetRequiresTarget() then
            -- A pack goes to the marine he clicked, wherever the click itself came down.
            local who=target and target~=Entity.invalidId and Shared.GetEntity(target)
            if P.near(pos) or who and P.inside(who) then
                if not self.isBotRequestedAction then
                    self:TriggerInvalidSound()
                    Server.SendNetworkMessage(self,"CommanderError",BuildCommanderErrorMessage("COMMANDERERROR_INVALID_PLACEMENT",pos),true)
                end
                return false,false
            end
        end
        return act(self,node,pos,normal,pick,turned,entity,trace,target,...)
    end end
end
-- The bot commander looks for marines under fire, for medpacks and the nano shield, and for some who can use a cat pack.
-- Nobody else asks this about a marine in here.
local function notHere(mixin,key)
    local stock=mixin and mixin[key]
    if not stock then return end
    mixin[key]=function(self,...)
        if P.room and self:isa("Marine") and P.inside(self) then return false end
        return stock(self,...)
    end
end
notHere(CombatMixin,"GetIsUnderFire")
notHere(CatPackMixin,"GetCanUseCatPack")
local function close()
    scores,ranking,dirty,nextPublish={},{},false,0
    nextNurse=0
    for id,pool in pairs(pools) do
        pools[id]=nil
        if rawequal(Shared.GetEntity(id),pool) then life.try("remove practice pool",DestroyEntity,pool) end
    end
    for id,shop in pairs(shops) do
        shops[id]=nil
        if rawequal(Shared.GetEntity(id),shop) then life.try("remove practice shop",DestroyEntity,shop) end
    end
    for client,s in pairs(P.sessions) do leaveSafely(client,s) end
    local room=P.room
    if room then
        life.try("remove practice room",DestroyEntity,room)
        if rawequal(P.room,room) then P.room=nil end
    end
    waiting,locked={},{}
end
-- Places for a team of this size.
local function places(size)
    local c=kSiegeConfig or {}
    local least=tonumber(c.preCombatMin) or 2
    return math.max(least,math.min(tonumber(c.preCombatMax) or 10,math.ceil(size*(tonumber(c.preCombatShare) or 1/3)-.001)))
end
-- Killed by what somebody in the arena left on him (fire).
function P.burnt(target,attacker)
    local a,b=session(attacker),session(target)
    if P.digest and P.digest(target) then return true end
    if not a or not b or a.team==b.team then return false end
    if b.waitEnds then refill(target) return true end
    if a.score then
        a.score.kills=a.score.kills+1
        dirty=true
    end
    b.hitScore=nil
    feed(target,attacker)
    down(target)
    return true
end
function P.reset()
    P.attempted,P.nextTick,P.endAt,P.grace=false,0,nil,nil
    close()
end
-- The way out: he has to stay on the green pad for a moment, so that nobody leaves by running over it in a fight.
local function exits(s,d,now)
    if s.waitEnds or not P.onPad(d,Vector(P.side(s.team)*P.plan.pad,0,0),1.8) then s.exitAt=nil return false end
    s.exitAt=s.exitAt or now
    return now-s.exitAt>=(tonumber(kSiegeConfig and kSiegeConfig.preCombatExit) or .75)-.001
end
-- When it closes: preCombat.endBeforeFront seconds before the front doors, or sooner when an admin ends it. If that
-- setting is changed while an arena is open, everybody still gets the warning of ten seconds.
local kWarning=10
function P.closesAt(rules)
    local now,round=Shared.GetTime(),rules:GetGameStartTime()
    local before=tonumber(kSiegeConfig and kSiegeConfig.preCombatEndBefore) or 30
    if P.room and P.before and P.before~=before then P.grace=math.min(now+kWarning,P.ends or math.huge) end
    P.before=before
    local ends=math.max(round+rules:GetSiegeDoorTimes()-before,P.room and P.grace or 0)
    if P.endAt and P.endRound==round then ends=math.min(ends,P.endAt) end
    P.ends=ends
    return ends
end
-- An admin ends it for this round (AdminEndPrecombat.lua). Returns what to tell him.
function P.finish(wait)
    local rules=GetGamerules()
    if not P.room or not rules or not rules:GetGameStarted() then return "There is no pre-combat to end." end
    local now,round=Shared.GetTime(),rules:GetGameStartTime()
    local at,ends=now+wait,P.closesAt(rules)
    if ends<=at then
        return string.format("Pre-combat already ends in %d seconds. With \"now\" it ends at once.",math.max(1,math.ceil(ends-now)))
    end
    P.endAt,P.endRound=at,round
    return (wait>0 and string.format("Pre-combat ends in %d seconds.",wait) or "Pre-combat ends now.")..
        " Everybody in it goes back to his base. The next round has it again."
end
function P.tick(rules)
    if not rules:GetGameStarted() then
        if P.attempted then P.reset() end
        return
    end
    local now=Shared.GetTime()
    local ends=P.closesAt(rules)
    local left=ends-now
    if left<=0 or rules.frontDoors or rules.preCombat==false or kSiegeConfig.preCombatEnabled==false then
        if P.room then close() end
        P.attempted=true
        return
    end
    if now<(P.nextTick or 0) then return end
    P.nextTick=now+.1
    if not P.attempted then
        P.attempted=true
        open(rules)
        -- Whoever stands on the new pad by chance has to step off first.
        for _,p in ipairs(GetEntities("Player")) do
            local client=Server.GetOwner(p)
            if client then locked[client]=true end
        end
    end
    if not P.room then return end
    if P.room.ends~=ends then P.room.ends=ends end      -- for the countdown
    local hazard=SiegeXRooms[P.room.layout].hazard
    for client,s in pairs(P.sessions) do
        local p=current(s)
        if not p or Server.GetOwner(p)~=client or not p:GetIsAlive() or p:GetTeamNumber()~=s.team then
            forget(client,s)
        elseif s.renew and not life.try("practice xenocide",renew,s,p) then     -- (not again after an error)
        elseif s.swallowed then
            if not life.try("practice devour",carried,s,p,now) then leaveSafely(client,s) end
        elseif s.dummy then
            if not waits(s,p,now) then P.tend(s,p,now) end
        else
            local d=P.offset(p)
            if exits(s,d,now) then
                leaveSafely(client,s)
            elseif idles(client,s,p,now) then
                leaveSafely(client,s,true)
                Server.SendNetworkMessage(client,"SXPracticeIdle",{ends=0,out=true},true)
            elseif waits(s,p,now) then      -- nothing else to look at
            elseif hazard and d.y<hazard then
                -- Whoever hurt this player in the last few seconds earns the knockout.
                if s.hitScore and now-s.hitTime<5 then
                    s.hitScore.kills=s.hitScore.kills+1
                    dirty=true
                    feed(p,current(s.hitBy),s.hitIcon)
                else feed(p) end
                s.hitScore=nil
                burn(client,p)
            elseif not P.inside(p) or d.x*P.side(s.team)<-P.plan.safe then
                respawn(p)
            else
                updateShield(s,p,now)
                life.try("practice medpack",medic,s,p,now)
            end
        end
    end
    life.try("practice crag",nurse,now)
    if left>kWarning then life.try("practice dummy",dummies,now) end
    -- Everyone on a team counts towards its places, commander, dead players and bots included.
    local size,taken={0,0},{0,0}
    for _,s in pairs(P.sessions) do if not s.dummy then taken[s.team]=taken[s.team]+1 end end
    local nextWaiting,queue={},{}
    for _,p in ipairs(GetEntities("Player")) do
        local team=p:GetTeamNumber()
        local client=Server.GetOwner(p)
        if size[team] then size[team]=size[team]+1 end
        if client and not P.sessions[client] and (team==1 or team==2) and p:GetIsAlive() and
           not client:GetIsVirtual() and not p:isa("Commander") and not p:isa("Embryo") and
           (p:isa("Marine") or p:isa("Exo") or p:isa("Alien")) then
            if not P.onPad(p:GetOrigin(),P.pad(team),1.5) then
                locked[client]=nil
            elseif not locked[client] and left>kWarning then
                local start=waiting[p] or now
                nextWaiting[p]=start
                queue[#queue+1]={p=p,client=client,team=team,start=start}
            end
        elseif client and not P.sessions[client] then
            -- Dead, in the chair, in an egg or on no team: whoever then comes to life on the pad did not go there himself.
            locked[client]=true
        end
    end
    -- Whoever has stood on the pad longest gets the next free place.
    table.sort(queue,function(a,b)
        if a.start~=b.start then return a.start<b.start end
        return a.p:GetId()<b.p:GetId()
    end)
    local limit={places(size[1]),places(size[2])}
    for _,q in ipairs(queue) do
        if now-q.start>=3 and taken[q.team]<limit[q.team] then
            nextWaiting[q.p]=nil
            local s=save(q.p)
            joinBoard(q.client,q.p,s)
            P.sessions[q.client]=s
            local ok,ready=life.try("enter practice",equip,s)
            if ok and ready then taken[q.team]=taken[q.team]+1 else leaveSafely(q.client,s) end
        end
    end
    P.room.blueFull,P.room.amberFull=taken[1]>=limit[1],taken[2]>=limit[2]
    waiting=nextWaiting
    publishScores(now)
end
