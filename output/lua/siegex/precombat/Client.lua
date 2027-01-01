Script.Load("lua/siegex/Lifetime.lua")
local life=SiegeXLifetime
local P=SiegeXPractice
Script.Load("lua/siegex/precombat/ExitSign.lua")
-- Let the native OnUse and BuyMenu functions choose their own GUI.
-- Limit the free prices and unlocks to the local practice buyer.
local function shopping(team)
    if not P.room then return false end
    local p=Client.GetLocalPlayer()
    return p and p:GetTeamNumber()==(team or 1) and P.inside(p)
end
local function practiceValue(key,value,team)
    local normal=_G[key]
    if not normal then return end
    _G[key]=function(...)
        if shopping(team) then return value end
        return normal(...)
    end
end
practiceValue("MarineBuy_IsResearched",true)
practiceValue("MarineBuy_GetCosts",0)
practiceValue("GetPrototypeCost",0)
practiceValue("GetArmoryEffectiveCost",0)
-- The game's exosuit menu: every module and both arms, for nothing.
practiceValue("ModularExo_GetIsTechResearched",true)
local suitValid=ModularExo_GetIsConfigValid
if suitValid then
    function ModularExo_GetIsConfigValid(...)
        local valid,reason,cost,picture=suitValid(...)
        if cost and shopping() then cost=0 end
        return valid,reason,cost,picture
    end
end
practiceValue("AlienBuy_IsAlienResearched",true,2)
practiceValue("AlienBuy_GetAlienResearchProgress",0,2)
practiceValue("AlienBuy_GetAlienCost",0,2)
local available=AlienBuy_GetTechAvailable
function AlienBuy_GetTechAvailable(id,...)
    if shopping(2) then return P.chambers[id]~=nil end
    return available(id,...)
end
-- The game's own purchase drops every id the live tech tree has not unlocked yet. Before the
-- hives have chambers that is every upgrade, so nothing was sent at all. The menu marks the
-- upgrades already worn, so its selection is the complete set. Naming the lifeform, even the
-- current one, makes the server take that set as it is instead of merging it.
local purchase=AlienBuy_Purchase
function AlienBuy_Purchase(list)
    if not shopping(2) then return purchase(list) end
    local form=Client.GetLocalPlayer():GetTechId()
    local ids={}
    for _,item in ipairs(list) do
        if item.Type=="Alien" then form=IndexToAlienTechId(item.Alien)
        elseif item.Type=="Upgrade" and P.forms[item.TechId] then form=item.TechId        -- a lifeform with a button of its own
        elseif item.Type=="Upgrade" and P.chambers[item.TechId] then ids[#ids+1]=item.TechId end
    end
    if not P.forms[form] then return end
    table.insert(ids,1,form)
    Client.SendNetworkMessage("Buy",BuildBuyMessage(ids),true)
end
-- The arena's one lab sells everything, whatever kind it is (Server.lua): it is called just a Prototype Lab.
local labName=P.splitLabs and PrototypeLab and PrototypeLab.GetUnitNameOverride
if labName then
    function PrototypeLab:GetUnitNameOverride(...)
        if P.room and P.inside(self) then return GetDisplayNameForTechId(kTechId.PrototypeLab,"Prototype Lab") end
        return labName(self,...)
    end
end
local normalTech=GetHasTech
function GetHasTech(player,id,...)
    if P.room and player==Client.GetLocalPlayer() and shopping() then
        for _,tech in pairs(kPrototypeSpecialityForTrack or {}) do
            if tech==id then return true end
        end
        for _,tech in pairs(kPrototypeExperimentalForTrack or {}) do
            if tech==id then return true end
        end
    end
    return normalTech(player,id,...)
end
local hud,started,blocked,leaving,seenRoom
local function model(list,path,pos,turned)
    local render=Client.CreateRenderModel(RenderScene.Zone_Default)
    table.insert(list,render)
    render:SetModel(Shared.LoadModel(path))
    local coords=turned and Angles(0,P.yaw(),0):GetCoords() or Coords.GetTranslation(pos)
    coords.origin=pos
    render:SetCoords(coords)
    render:SetIsVisible(true)
    return render
end
local hues={
    blue=Color(.05,.58,1,1), amber=Color(1,.29,.035,1), ["return"]=Color(.06,1,.51,1)
}
local function portal(room,name,pos,inside)
    local list=inside and room.meshes or room.portals
    model(list,P.models[name],pos)
    local orbit=model(list,P.models[name.."_orbit"],pos)
    local signal=model(list,P.models[name.."_signal"],pos)
    orbit:SetIsVisible(false)
    signal:SetIsVisible(false)
    local light=Client.CreateRenderLight()
    table.insert(room.padEffects,{pos=pos,inside=inside,orbit=orbit,signal=signal,light=light,phase=0})
    light:SetType(RenderLight.Type_Point)
    light:SetCastsShadows(false)
    light:SetColor(hues[name])
    light:SetRadius(3.25)
    light:SetCoords(Coords.GetTranslation(pos+Vector(0,.75,0)))
    light:SetIsVisible(false)
end
local function animatePads(room,p,inside,team)
    local now=Shared.GetTime()
    local dt=math.min(.1,math.max(0,now-(room.lastPadTime or now)))
    room.lastPadTime=now
    local origin=p:GetOrigin()
    for _,fx in ipairs(room.padEffects) do
        local distance=(origin-fx.pos):GetLengthSquared()
        local visible=fx.inside==inside and distance<40*40
        if visible~=fx.visible then
            fx.orbit:SetIsVisible(visible)
            fx.signal:SetIsVisible(visible)
            fx.visible=visible
        end
        local lit=visible and distance<16*16
        if lit~=fx.lit then fx.light:SetIsVisible(lit) fx.lit=lit end
        if visible then
            local charge=0
            if not inside and started and (team==1 or team==2)
                and P.onPad(origin,fx.pos,1.5) and P.onPad(origin,P.pad(team),1.5) then
                charge=math.min(1,math.max(0,(now-started)/3))
            end
            fx.phase=(fx.phase+dt*(1+3*charge*charge))%(math.pi*20)
            local pulse=.5+.5*math.sin(fx.phase*2)
            local orbit=Angles(0,fx.phase*1.2,0):GetCoords()
            orbit.origin=fx.pos
            fx.orbit:SetCoords(orbit)
            local signal=Angles(0,-fx.phase*.5,0):GetCoords()
            signal.origin=fx.pos+Vector(0,.035+.16*pulse+.22*charge,0)
            fx.signal:SetCoords(signal)
            if lit then fx.light:SetIntensity(1.6+.7*pulse+2.2*charge) end
        end
    end
end
function P.show(room)
    room.portals,room.padEffects={},{}
    portal(room,"blue",room.blue,false)
    portal(room,"amber",room.amber,false)
end
-- Themed arenas carry their own props, lights, effects and ambience.
local function dress(room)
    local data=SiegeXRooms[room.layout]
    room.entered=Shared.GetTime()
    for _,p in ipairs(data.props or {}) do
        local render=Client.CreateRenderModel(RenderScene.Zone_Default)
        table.insert(room.meshes,render)
        render:SetModel(Shared.LoadModel(p[1]))
        local coords=P.coords(p[2],p[3],p[4],p[5],p[7])
        coords.xAxis,coords.yAxis,coords.zAxis=coords.xAxis*p[6],coords.yAxis*p[6],coords.zAxis*p[6]
        render:SetCoords(coords)
        render:SetIsVisible(true)
    end
    for _,l in ipairs(data.lights or {}) do
        local light=Client.CreateRenderLight()
        table.insert(room.lights,light)
        if l[1]==1 then
            light:SetType(RenderLight.Type_AmbientVolume)
            local up,down,side=Color(l[7][1],l[7][2],l[7][3],1),Color(l[8][1],l[8][2],l[8][3],1),Color(l[9][1],l[9][2],l[9][3],1)
            light:SetDirectionalColor(RenderLight.Direction_Up,up)
            light:SetDirectionalColor(RenderLight.Direction_Down,down)
            for _,dir in ipairs({"Right","Left","Forward","Backward"}) do
                light:SetDirectionalColor(RenderLight["Direction_"..dir],side)
            end
            light:SetColor(Color(1,1,1,1))
        else
            light:SetType(RenderLight.Type_Point)
            light:SetCastsShadows(false)
            light:SetColor(Color(l[7],l[8],l[9],1))
        end
        light:SetRadius(l[5])
        light:SetIntensity(l[6])
        light:SetCoords(Coords.GetTranslation(P.world(Vector(l[2],l[3],l[4]))))
        light:SetIsVisible(true)
    end
    room.effects,room.ambience={},{}
    for _,e in ipairs(data.fx or {}) do
        local cinematic=Client.CreateCinematic(RenderScene.Zone_Default)
        table.insert(room.effects,cinematic)
        cinematic:SetCinematic(e[1])
        cinematic:SetCoords(P.coords(e[2],e[3],e[4],e[5]))
        cinematic:SetRepeatStyle(Cinematic.Repeat_Endless)
    end
    for _,s in ipairs(data.sounds or {}) do
        local index=Shared.GetSoundIndex(s[1])
        if index and index~=0 then
            local pos=P.world(Vector(s[2],s[3],s[4]))
            local sound
            local ok,started=pcall(function()
                sound=Client.CreateSoundEffect(index)
                if not sound then return false end
                sound:Start()
                sound:SetCoords(Coords.GetTranslation(pos))
                sound:SetPositional(true)
                sound:SetRolloff(SoundSystem.Rolloff_Linear)
                sound:SetMaxDistance(s[7])
                sound:SetMinDistance(s[6])
                return life.volume(sound,0)
            end)
            if ok and started then
                table.insert(room.ambience,{sound=sound,pos=pos,volume=s[5],far=s[7],set=0})
            else
                life.sound(sound)
            end
        end
    end
end
-- Follow the player's ambient volume option and fall silent past each sound's range.
local function updateAmbience(room,p)
    if not room.ambience then return end
    local now=Shared.GetTime()
    for i=#room.ambience,1,-1 do
        local s=room.ambience[i]
        local reach=math.min(1,math.max(0,(s.far-(p:GetEyePos()-s.pos):GetLength())/4))
        local volume=s.volume*reach*(Client.kAmbientVolume or 1)
        if volume~=s.set and now>=(s.nextUpdate or 0) then
            if life.volume(s.sound,volume) then
                s.set=volume
                s.nextUpdate=now+1/30
            else
                table.remove(room.ambience,i)
                life.sound(s.sound)
            end
        end
    end
end
local function interior(room)
    local pos=room:GetOrigin()
    room.meshes,room.lights={},{}
    model(room.meshes,P.models[string.lower(SiegeXRooms[room.layout].name)],pos,room.turned)
    for _,sign in ipairs({-1,1}) do
        portal(room,"return",P.world(Vector(P.plan.pad*sign,.025,0)),true)
    end
    model(room.meshes,Egg.kModelName,P.world(Vector(P.plan.pad,0,-5.5)),room.turned)      -- (the Crag stands at 5.5)
    dress(room)
end
local function removeLights(room,inside)
    for i=#(room.padEffects or {}),1,-1 do
        local fx=room.padEffects[i]
        if fx.inside==inside then
            table.remove(room.padEffects,i)
            if fx.light then life.try("portal light",Client.DestroyRenderLight,fx.light) end
        end
    end
end
local function release(room,key,destroy)
    local items=room[key]
    room[key]=nil
    for _,item in ipairs(items or {}) do life.try("release "..key,destroy,item) end
end
local function clearInterior(room)
    removeLights(room,true)
    release(room,"meshes",Client.DestroyRenderModel)
    release(room,"lights",Client.DestroyRenderLight)
    release(room,"effects",Client.DestroyCinematic)
    release(room,"ambience",function(entry) life.sound(entry.sound) end)
end
-- One reliable snapshot per change, including when a player joins mid-round.
local scores,board
Client.HookNetworkMessage("SXPracticeScores",function(msg)
    scores=msg
end)
local function clearBoard()
    if board then GUI.DestroyItem(board.root) end
    board,scores=nil,nil
end
local function showBoard()
    if not scores or scores.count==0 or Input_GetIsBindingDown("Scoreboard") then return end
    local scale=GUIScale(1)
    if not board or board.scale~=scale then
        if board then GUI.DestroyItem(board.root) end
        local root=GUIManager:CreateGraphicItem()
        root:SetAnchor(GUIItem.Right,GUIItem.Center)
        root:SetLayer(kGUILayerLocationText)
        root:SetColor(Color(.015,.035,.055,.78))
        board={root=root,scale=scale}
        local function label(x,y,right,color)
            local item=GUIManager:CreateTextItem()
            item:SetFontName(Fonts.kAgencyFB_Small)
            item:SetScale(GetScaledVector())
            GUIMakeFontScale(item)
            item:SetTextAlignmentX(right and GUIItem.Align_Max or GUIItem.Align_Min)
            item:SetTextAlignmentY(GUIItem.Align_Center)
            item:SetPosition(Vector(x*scale,y*scale,0))
            item:SetColor(color)
            root:AddChild(item)
            return item
        end
        local white=Color(.96,.98,1,1)
        label(12,18,false,white):SetText("PRE-COMBAT")
        label(255,18,true,white):SetText("SCORE")
        for i=1,10 do
            local y=21+i*26
            local rank=label(30,y,true,Color(.64,.73,.82,1))
            rank:SetText(tostring(i))
            board[i]={rank=rank,name=label(41,y,false,white),kills=label(255,y,true,white)}
        end
    end
    if board.data~=scores then
        board.data=scores
        local height=(40+26*scores.count)*scale
        board.root:SetSize(Vector(268*scale,height,0))
        board.root:SetPosition(Vector(-286*scale,-height*.5,0))
        for i=1,10 do
            local line=board[i]
            local visible=i<=scores.count
            line.rank:SetIsVisible(visible)
            line.name:SetIsVisible(visible)
            line.kills:SetIsVisible(visible)
            if visible then
                local name=scores["name"..i]
                local label=line.name
                local n=string.UTF8Length(name)
                while n>1 and label:GetTextWidth(name)*label:GetScale().x>164*scale do
                    n=n-1
                    name=string.UTF8Sub(name,1,n).."..."
                end
                label:SetText(name)
                label:SetColor(scores["marine"..i] and Color(.36,.81,1,1) or Color(1,.65,.27,1))
                line.kills:SetText(tostring(scores["kills"..i]))
            end
        end
    end
    board.root:SetIsVisible(true)
end
-- Lava death: a red flash that fades, with a line of text.
local burnedAt,flash
Client.HookNetworkMessage("SXPracticeBurned",function() burnedAt=Shared.GetTime() end)
local function showBurn()
    local age=burnedAt and Shared.GetTime()-burnedAt or 10
    if age>=1.5 then
        if flash then flash:SetIsVisible(false) end
        return
    end
    if not flash then
        flash=GUIManager:CreateGraphicItem()
        flash:SetLayer(kGUILayerLocationText)
        flash:SetPosition(Vector(0,0,0))
    end
    flash:SetSize(Vector(Client.GetScreenWidth(),Client.GetScreenHeight(),0))
    flash:SetColor(Color(.75,.12,0,.85*(1-age/1.5)))
    flash:SetIsVisible(true)
end
-- Spawn protection: the nano shield over the player's body, so opponents hold their fire, and over
-- the player's own weapon or claws in first person. The server sends when it
-- ends, or 0 when leaving the spawn end or an attack cuts it short.
local kShield=PrecacheAsset("cinematics/vfx_materials/nanoshield.material")
local kShieldView=PrecacheAsset("cinematics/vfx_materials/nanoshield_view.material")
local kShieldExoView=PrecacheAsset("cinematics/vfx_materials/nanoshield_exoview.material")
local shields={}
local function bodyModel(id)
    local ent=Shared.GetEntity(id)
    return ent and ent._renderModel,kShield
end
local function viewModel(id)
    local p=Client.GetLocalPlayer()
    if not p or p:GetId()~=id then return end
    local view=p:GetViewModelEntity()
    return view and view._renderModel,p:isa("Exo") and kShieldExoView or kShieldView
end
local parts={body=bodyModel,view=viewModel}
local function strip(id,shield,name)
    local part=shield[name]
    shield[name]=nil
    if not part or not part.material then return end
    -- The game carries the layers over when it swaps the model, so take it off the present one.
    local model=parts[name](id)
    if model then life.try("remove spawn shield",model.RemoveMaterial,model,part.material) end
    life.try("release spawn shield",Client.DestroyRenderMaterial,part.material)
end
local function unshield(id)
    local shield=shields[id]
    shields[id]=nil
    if shield then for name in pairs(parts) do strip(id,shield,name) end end
end
local function clearShields()
    for id in pairs(shields) do unshield(id) end
end
-- Outside the arena. The message can come before the player is seen to be inside, so it is kept.
local function hideShields()
    local now=Shared.GetTime()
    for id,shield in pairs(shields) do
        for name in pairs(parts) do strip(id,shield,name) end
        if now>=shield.ends then shields[id]=nil end
    end
end
Client.HookNetworkMessage("SXPracticeShield",function(msg)
    unshield(msg.id)
    if msg.ends>0 then shields[msg.id]={ends=msg.ends} end
end)
local function updateShields()
    local now=Shared.GetTime()
    for id,shield in pairs(shields) do
        if now>=shield.ends then
            unshield(id)
        else
            for name,find in pairs(parts) do
                local model,path=find(id)
                local part=shield[name]
                if model and not (part and (part.failed or part.model==model)) then
                    strip(id,shield,name)
                    part={model=model}
                    shield[name]=part
                    part.failed=not life.try("show spawn shield",function()
                        part.material=Client.CreateRenderMaterial()
                        part.material:SetMaterial(path)
                        model:AddMaterial(part.material)
                    end)
                end
            end
        end
    end
end
-- Blown up by their own Xenocide: not drawn until they are back at their own end.
local gone={}
Client.HookNetworkMessage("SXPracticeGone",function(msg)
    gone[msg.id]=msg.ends>0 and msg.ends or nil
end)
local drawn=Skulk and Skulk.OnGetIsVisible
if drawn then
    function Skulk:OnGetIsVisible(visible,...)
        drawn(self,visible,...)
        local ends=next(gone) and gone[self:GetId()]
        if not ends then return end
        if Shared.GetTime()<ends+1 then visible.Visible=false else gone[self:GetId()]=nil end      -- (+1: the message that ends it was lost)
    end
end
-- Idle players: when they are taken out (0 when they moved again), and that it happened.
local idleEnds,idleOut
Client.HookNetworkMessage("SXPracticeIdle",function(msg)
    idleEnds=msg.ends>0 and msg.ends or nil
    idleOut=msg.out and {} or nil
end)
-- Knocked out: when he may go on. 0 when it is over, or he was taken out of the arena.
local waitEnds
Client.HookNetworkMessage("SXPracticeWait",function(msg)
    waitEnds=msg.ends>0 and msg.ends or nil
end)
-- The last ten seconds, or five seconds before an idle player is taken out: a large countdown over the
-- middle of the view, above the buy menus.
local ending
local function hideEnding()
    if ending then for _,item in ipairs(ending) do item:SetIsVisible(false) end end
end
local function clearEnding()
    if ending then for _,item in ipairs(ending) do life.try("practice countdown",GUI.DestroyItem,item) end end
    ending=nil
end
local function showEnding(title,line)
    local height=Client.GetScreenHeight()
    if ending and ending.height~=height then clearEnding() end
    if not ending then
        ending={height=height}
        for i,font in ipairs({Fonts.kAgencyFB_Large,Fonts.kAgencyFB_Medium}) do
            local item=GUIManager:CreateTextItem()
            ending[i]=item
            item:SetFontName(font)
            item:SetScale(GetScaledVector())
            GUIMakeFontScale(item)
            item:SetAnchor(GUIItem.Middle,GUIItem.Top)
            item:SetTextAlignmentX(GUIItem.Align_Center)
            item:SetTextAlignmentY(GUIItem.Align_Center)
            item:SetPosition(Vector(0,height*.24+(i-1)*GUIScale(42),0))
            item:SetLayer(kGUILayerCountDown)
            item:SetColor(i==1 and Color(1,.45,.1,1) or Color(.96,.98,1,1))
        end
    end
    if ending.title~=title then ending[1]:SetText(title) end
    if ending.line~=line then ending[2]:SetText(line) end
    ending.title,ending.line=title,line
    for _,item in ipairs(ending) do item:SetIsVisible(true) end
end
-- Whether the player looks at the pad from up to 30 metres, with nothing in between.
local function looksAt(p,pad)
    local eye=p:GetEyePos()
    local to=pad+Vector(0,1,0)-eye
    local dir=p:GetViewCoords().zAxis
    local along=to:DotProduct(dir)
    if along<=0 or along>30 or (to-dir*along):GetLength()>1.75 then return false end
    return Shared.TraceRay(eye,pad+Vector(0,1,0),CollisionRep.Default,PhysicsMask.AllButPCsAndRagdolls,EntityFilterAll()).fraction>=.98
end
-- Whether he stands before the pad: on its floor, facing it, nothing of the map in between. On sg_atcs the base has a
-- floor under the pad, where the line showed at the Prototype Lab.
local kNear,kLevel=9,2.2
local function before(p,pad)
    local to=pad-p:GetOrigin()
    if to:GetLength()>kNear or math.abs(to.y)>kLevel then return false end
    if P.onPad(p:GetOrigin(),pad,1.5) then return true end
    local dir=p:GetViewCoords().zAxis
    local across=math.sqrt((to.x*to.x+to.z*to.z)*(dir.x*dir.x+dir.z*dir.z))
    if across>.01 and (to.x*dir.x+to.z*dir.z)/across<.64 then return false end      -- 50 degrees to either side
    return Shared.TraceRay(p:GetEyePos(),pad+Vector(0,1,0),CollisionRep.Default,PhysicsMask.AllButPCsAndRagdolls,EntityFilterAll()).fraction>=.98
end
local lastText,lastWarning
function P.hide(room)
    clearEnding()
    P.clearExit()
    lastText,lastWarning=nil,nil
    clearShields()
    clearInterior(room)
    removeLights(room,false)
    release(room,"portals",Client.DestroyRenderModel)
    room.padEffects=nil
    if board then life.try("practice scores",GUI.DestroyItem,board.root) end
    if flash then life.try("practice flash",GUI.DestroyItem,flash) end
    if hud then life.try("practice HUD",GUI.DestroyItem,hud) end
    board,scores,burnedAt,flash,hud,started,blocked=nil,nil,nil,nil,nil,nil,nil
    idleEnds,idleOut,waitEnds,leaving=nil,nil,nil,nil
end
Event.Hook("ClientDisconnected",function()
    if P.room then
        P.room.sxVisualFailure=true
        P.hide(P.room)
    end
end)
local function draw(message,warning)
    if not hud then
        hud=GUIManager:CreateTextItem()
        hud:SetFontName(Fonts.kAgencyFB_Small)
        hud:SetAnchor(GUIItem.Middle,GUIItem.Top)
        hud:SetTextAlignmentX(GUIItem.Align_Center)
        hud:SetPosition(Vector(0,GUIScale(125),0))
        hud:SetLayer(kGUILayerLocationText)
        GUIMakeFontScale(hud)
    end
    if not lastText or warning~=lastWarning then
        hud:SetColor(warning and Color(1,.45,.1,1) or Color(.7,1,.95,1))
    end
    if message~=lastText then hud:SetText(message) end
    lastText,lastWarning=message,warning
    hud:SetIsVisible(true)
end
Event.Hook("UpdateClient",function()
    if board then board.root:SetIsVisible(false) end
    if hud then hud:SetIsVisible(false) end
    hideEnding()
    P.hideExit()
    local room=P.room
    if not room or room.sxVisualFailure then return end
    local p=Client.GetLocalPlayer()
    if not p then return end
    local inside=P.inside(p)
    if inside and not room.meshes and not life.try("practice interior",interior,room) then
        room.sxVisualFailure=true
        P.hide(room)
        return
    end
    if not inside and room.meshes then clearInterior(room) end
    if inside then
        updateAmbience(room,p)
        updateShields()
    else
        hideShields()
    end
    local team=p:GetTeamNumber()
    animatePads(room,p,inside,team)
    showBurn()
    -- As on the server: whoever comes to life on the pad, or stands there when it appears, has to step off first.
    if seenRoom~=room then seenRoom,blocked,started=room,true,nil end
    if team~=1 and team~=2 or p:isa("Commander") or not p:GetIsAlive() or p:isa("Embryo") then blocked,started=true,nil return end
    local front=SiegeGetTimes()
    if not front then return end
    -- The server says when it closes (P.closesAt). 0 for the first moment of an arena.
    local left=(room.ends or 0)>0 and room.ends-Shared.GetTime() or math.huge
    if inside then
        started,blocked=nil,true
        -- The same pad and size as on the server.
        if not waitEnds and P.onPad(P.offset(p),Vector(P.side(team)*P.plan.pad,0,0),1.8) then
            leaving=leaving or Shared.GetTime()
        else leaving=nil end
        local arena=SiegeXRooms[room.layout]
        local title=arena.name.."   |   Green pad at your end to return"
        if arena.hint and Shared.GetTime()-(room.entered or 0)<10 then title=arena.name.."   |   "..arena.hint end
        local burned=burnedAt and Shared.GetTime()-burnedAt<3
        if leaving then title=string.format("LEAVING PRE-COMBAT   |   Hold position %.1fs",math.max(0,(tonumber(kSiegeConfig and kSiegeConfig.preCombatExit) or .75)-(Shared.GetTime()-leaving))) end
        if burned then title="KILLED BY LAVA   |   Back at your end" end
        if left<=10 then
            showEnding("PRE-COMBAT ENDS IN "..math.max(0,math.ceil(left)),"You will be returned to your base")
        elseif waitEnds and Shared.GetTime()<waitEnds then
            showEnding("RESPAWN IN "..math.max(1,math.ceil(waitEnds-Shared.GetTime())),"")
        elseif idleEnds then
            showEnding("AFK - LEAVING PRE-COMBAT IN "..math.max(0,math.ceil(idleEnds-Shared.GetTime())),"Move to stay in")
        end
        local hint=team==1 and "Use the Armory and Prototype Lab at blue spawn" or "Press "..(BindingsUI_GetInputValue("Buy") or "B").." to evolve free at amber spawn"
        if p.buyMenu then return end
        P.showExit(p,P.world(Vector(P.side(team)*P.plan.pad,0,0)))
        showBoard()
        if p:isa("Gorge") and not P.safe(p) then hint="Build outside the protected spawns   |   Return to amber to evolve" end
        local shield=shields[p:GetId()]
        if shield then
            hint=hint..string.format("\nSPAWN PROTECTION %.1fs   |   Ends if you attack or leave your spawn",math.max(0,shield.ends-Shared.GetTime()))
        end
        draw(title.."\n"..hint,burned)
    else
        local pos=p:GetOrigin()
        idleEnds,waitEnds,leaving=nil,nil,nil
        local onPad=P.onPad(pos,P.pad(team),1.5)
        if not onPad then started,blocked=nil,nil end
        -- He stands beside the pad, or on it where there was no room. The line stays until he moves.
        if idleOut then
            idleOut.at=idleOut.at or Vector(pos)
            if (pos-idleOut.at):GetLength()>1 then idleOut=nil end
        end
        if left<=10 then return end
        local near=before(p,P.pad(team))
        if idleOut then
            draw("You were AFK and taken out of pre-combat   |   "..(onPad and "Step off to re-enter" or "Stand on the pad to re-enter"),true)
            return
        end
        if P.full(team) then
            if near or looksAt(p,P.pad(team)) then
                draw(string.format("Pre-warmup is full - front door opens in %d seconds",math.ceil(front)),true)
            end
            return
        end
        if not near then return end
        if blocked then draw("Step off, then stand on the pad again to enter pre-combat")
        elseif P.onPad(pos,P.pad(team),1.5) then
            started=started or Shared.GetTime()
            draw(string.format("PRE-COMBAT   |   Hold position %.1fs",math.max(0,3-(Shared.GetTime()-started))))
        else draw("PRE-COMBAT   |   Stand on the pad for 3 seconds") end
    end
end)
