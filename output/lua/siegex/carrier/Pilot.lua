-- A marine flies a Drone Carrier's drone (DroneCarrier.lua has the
-- drone's side of it).
--
--   * Standing within dronePilotNear metres of a carrier of his team that has a drone ready
--     on a pad, and looking towards it, the marine reads "Press E to fly drone" and presses
--     Use: the server gives him that drone.
--   * While he flies it he stands where he is: his keys and mouse go to the drone and not to
--     him (he still turns as he looks). His movement keys fly it where he looks, Jump and
--     Crouch lift and lower it. He sees from the drone; the picture banks when the drone
--     moves sideways and dips a little as it speeds up or brakes.
--   * Use arms the warhead; Use again blows the drone up. Reload lets it go (it flies home).
--
-- The drone tells who flies it and whether it is armed (its network fields pilotId and armed);
-- that is all this file goes by, so nothing can be left hanging when the drone is gone.
--
-- Loaded by sg_Shared.lua, when the game's classes all exist.

Script.Load("lua/siegex/carrier/Settings.lua")

if SiegeXCarrier.dronePilot == false then return end
if not SiegeDrone or not DroneCarrier or not Marine then return end

local kA = SiegeXCarrier

Shared.RegisterNetworkMessage("SiegeDroneFly", { carrier = "entityid" })
Shared.RegisterNetworkMessage("SiegeDroneControl", { side = "float", forward = "float", up = "float", yaw = "float", pitch = "float" })
Shared.RegisterNetworkMessage("SiegeDroneKey", { key = "integer (1 to 2)" })    -- 1 Use, 2 let go

local function GetNearRange()
    return tonumber(kA.dronePilotNear) or 3.5
end

if Server then

    local function SiegeTell(player, text)

        if player and text then
            Server.SendNetworkMessage(player, "Chat", BuildChatMessage(false, "Siege", -1, kTeamReadyRoom, kNeutralTeamType, text), true)
        end

    end

    local function GetMarine(client)

        local player = client and client:GetControllingPlayer()
        if player and player:isa("Marine") and player:GetIsAlive() then
            return player
        end

        return nil

    end

    local function GetDrone(player)

        local drone = player and player.siegeDroneId and Shared.GetEntity(player.siegeDroneId)
        if drone and drone:isa("SiegeDrone") and drone:GetIsAlive() and drone.pilotId == player:GetId() then
            return drone
        end

        return nil

    end

    local function Guarded(what, action)

        local ok, err = pcall(action)
        if not ok then
            Shared.Message("Siege drone flying (" .. what .. ") failed: " .. tostring(err))
        end

    end

    Server.HookNetworkMessage("SiegeDroneFly", function(client, message)

        Guarded("take", function()

            local player = GetMarine(client)
            local carrier = message.carrier and Shared.GetEntity(message.carrier)

            -- (Every request leaves a line in the server log, with how it went.)
            local function Note(text)
                Shared.Message("[siegex] drone flying: " .. text)
            end

            -- (At most twice a second from one marine: a changed client could ask, and fill the log, without end.)
            local now = Shared.GetTime()
            if not player or now < (player.siegeDroneAskAt or 0) then
                return
            end
            player.siegeDroneAskAt = now + 0.5

            if not carrier or not carrier:isa("DroneCarrier") or not carrier:GetIsAlive() then
                Note(player:GetName() .. " asked, but entity " .. tostring(message.carrier) .. " is no living Drone Carrier")
                return
            end

            local distance = (carrier:GetOrigin() - player:GetOrigin()):GetLength()
            if carrier:GetTeamNumber() ~= player:GetTeamNumber() or distance > GetNearRange() + 1.5 then
                Note(string.format("%s asked, but the carrier is the enemy's or too far (%.1f m)", player:GetName(), distance))
                return
            end

            local drone, why = carrier:GivePilotDrone(player)
            if drone then
                Note(player:GetName() .. " flies drone " .. tostring(drone:GetId()))
            else
                Note(player:GetName() .. " got none: " .. tostring(why))
                if why and SiegeTell then
                    SiegeTell(player, why)
                end
            end

        end)

    end)

    Server.HookNetworkMessage("SiegeDroneControl", function(client, message)

        Guarded("steer", function()

            local drone = GetDrone(GetMarine(client))
            if drone then
                drone:SetPilotControl(message.side, message.forward, message.up, message.yaw, message.pitch)
            end

        end)

    end)

    Server.HookNetworkMessage("SiegeDroneKey", function(client, message)

        Guarded("key", function()

            local drone = GetDrone(GetMarine(client))
            if not drone then
                return
            end

            if message.key == 1 then
                drone:PilotUse()
            else
                drone:EndPilot()
            end

        end)

    end)

end

if Client then

    -- What the screen shows (siegex/carrier/GUISiegeDronePilot.lua reads it).
    SiegeDronePilot = SiegeDronePilot or { }

    local droneId           -- the drone the local marine flies
    local nearCarrierId     -- the carrier he could take one from
    local noDroneCarrierId  -- the carrier he stands by that has no drone ready
    local nextLook = 0
    local screen
    local useWasDown, reloadWasDown = true, true
    local nextSend = 0
    local hidView = false
    local ghostId, ghostOutlined = nil, false       -- his own body drawn as a ghost while he flies

    -- For the camera: what the keys ask of the drone, and how far the picture leans by now.
    local wishSide, wishForward = 0, 0
    local roll, nod = 0, 0
    local leanTime = 0

    -- For the look back at the blast: the drone he flew last, where it was and which way he
    -- looked, and until when the screen stays on the place where it went off.
    local lastFlownId, lastFlownAt, lastFlownView, lastFlownArmed
    local letGoAt = -100
    local watchUntil, watchFrom, watchAt, watchView = 0, 0, nil, nil

    local function GetIsWatching()
        return watchAt ~= nil and Shared.GetTime() < watchUntil
    end

    -- When he set his drone off (its fuse runs): the picture pulls back from then on.
    local fuseFrom

    -- The picture from behind and a little above 'at', looking at it: pulled out over the first
    -- quarter of a second after 'since', and not through a wall.
    local function LookBackAt(cameraCoords, at, view, since)

        local back = tonumber(kA.dronePilotWatchBack) or 2.5
        local pull = Clamp((Shared.GetTime() - since) / 0.25, 0, 1)
        pull = pull * (2 - pull)

        local eye = at - view * (0.4 + (back - 0.4) * pull) + Vector(0, 0.7 * pull, 0)

        local trace = Shared.TraceRay(at, eye, CollisionRep.Move, PhysicsMask.Movement, EntityFilterAll())
        if trace.fraction < 1 then
            eye = at + (eye - at) * math.max(0, trace.fraction - 0.1)
        end

        local look = at - eye
        if look:GetLength() < 0.05 then
            look = view
        end

        local coords = Coords.GetLookIn(eye, GetNormalizedVector(look))
        cameraCoords.xAxis = coords.xAxis
        cameraCoords.yAxis = coords.yAxis
        cameraCoords.zAxis = coords.zAxis
        cameraCoords.origin = eye

    end

    local function GetLocalMarine()

        local player = Client.GetLocalPlayer()
        if player and player:isa("Marine") and player:GetIsAlive() then
            return player
        end

        return nil

    end

    local function GetFlownDrone()

        local drone = droneId and Shared.GetEntity(droneId)
        local player = Client.GetLocalPlayer()

        if drone and player and drone:isa("SiegeDrone") and drone.pilotId == player:GetId() then
            return drone
        end

        return nil

    end

    -- Several times a second: which drone is his, which carrier is at hand.
    local function Look()

        local player = GetLocalMarine()
        droneId, nearCarrierId, noDroneCarrierId = nil, nil, nil

        if not player then
            return
        end

        local id = player:GetId()
        for _, drone in ientitylist(Shared.GetEntitiesWithClassname("SiegeDrone")) do
            if drone.pilotId == id then
                droneId = drone:GetId()
                return
            end
        end

        -- The drones that sit ready on a pad.
        local readyAt = { }
        for _, drone in ientitylist(Shared.GetEntitiesWithClassname("SiegeDrone")) do
            if drone.ready and drone:GetTeamNumber() == player:GetTeamNumber() then
                readyAt[#readyAt + 1] = drone:GetOrigin()
            end
        end

        -- The nearest carrier of his team that he stands by and faces. Facing is taken on the
        -- level: the carrier hovers at knee height, and nobody looks at his knees.
        local eye = player:GetEyePos()
        local view = player:GetViewCoords().zAxis
        view = Vector(view.x, 0, view.z)

        local best = GetNearRange()
        local found, foundHasDrone

        for _, carrier in ientitylist(Shared.GetEntitiesWithClassname("DroneCarrier")) do

            if carrier:GetIsAlive() and carrier:GetTeamNumber() == player:GetTeamNumber() then

                local to = carrier:GetOrigin() - eye
                to = Vector(to.x, 0, to.z)
                local distance = to:GetLength()

                local faces = distance < 1.2 or view:GetLength() < 0.05
                    or GetNormalizedVector(to):DotProduct(GetNormalizedVector(view)) > 0.35

                if faces and distance <= best then

                    -- (a docked drone is on the carrier, within a metre and a half of its middle)
                    local hasDrone = false
                    for _, point in ipairs(readyAt) do
                        hasDrone = hasDrone or (point - carrier:GetOrigin()):GetLength() < 1.5
                    end

                    best = distance
                    found, foundHasDrone = carrier:GetId(), hasDrone

                end

            end

        end

        if found and foundHasDrone then
            nearCarrierId = found
        elseif found then
            noDroneCarrierId = found
        end

    end

    local function ShowViewModel(player, show)

        local viewModel = player and player.GetViewModelEntity and player:GetViewModelEntity()
        if viewModel and viewModel.SetIsVisible then
            viewModel:SetIsVisible(show)
        end

    end

    local lookErrorTold = false

    Event.Hook("UpdateClient", function()

        local ok, err = pcall(function()

            local now = Shared.GetTime()
            if now >= nextLook then
                nextLook = now + 0.15
                Look()
            end

            local drone = GetFlownDrone()
            local player = Client.GetLocalPlayer()

            -- The drone he flew is gone (it went off, or was shot down): the screen pulls back
            -- from where it was and stays on the blast for dronePilotWatch seconds. A drone
            -- that is still there has only been let go, and flies home.
            if drone then

                lastFlownId = drone:GetId()
                lastFlownAt = drone:GetOrigin()
                lastFlownArmed = drone.armed == true

                -- The fuse: the way he looked when he set it off is kept, so the picture
                -- holds still while it runs and after.
                if drone.fusing then
                    if not fuseFrom then
                        fuseFrom = now
                    end
                else
                    fuseFrom = nil
                    if player then
                        lastFlownView = player:GetViewCoords().zAxis
                    end
                end
                if player and not lastFlownView then
                    lastFlownView = player:GetViewCoords().zAxis
                end

            elseif lastFlownId then

                local watch = tonumber(kA.dronePilotWatch) or 1

                -- (Only an armed drone goes off. One he let go of himself a moment ago has
                -- only passed out of what the server sends him.)
                if watch > 0 and lastFlownArmed and now - letGoAt > 1.5 and lastFlownAt and lastFlownView
                    and GetLocalMarine() and not Shared.GetEntity(lastFlownId) then
                    watchFrom = fuseFrom or now       -- (already pulled back while the fuse ran)
                    watchUntil = now + watch
                    watchAt, watchView = lastFlownAt, lastFlownView
                end

                lastFlownId = nil
                lastFlownView = nil
                fuseFrom = nil

            end

            SiegeDronePilot.fusing = drone ~= nil and drone.fusing == true

            if watchAt and (now >= watchUntil or not GetLocalMarine()) then
                watchAt, watchView = nil, nil
            end

            local watching = GetIsWatching()
            SiegeDronePilot.watching = watching

            SiegeDronePilot.flying = drone ~= nil
            SiegeDronePilot.armed = drone ~= nil and drone.armed == true
            SiegeDronePilot.near = drone == nil and nearCarrierId ~= nil
            SiegeDronePilot.noDrone = drone == nil and nearCarrierId == nil and noDroneCarrierId ~= nil

            if drone and player then
                SiegeDronePilot.distance = (drone:GetOrigin() - player:GetOrigin()):GetLength()
            end

            if (SiegeDronePilot.flying or SiegeDronePilot.near or SiegeDronePilot.noDrone) and not screen then
                screen = GetGUIManager():CreateGUIScriptSingle("siegex/carrier/GUISiegeDronePilot")
            end

            -- His gun is not in the drone's picture.
            -- His own body, which he sees from the drone (WrapBody below), is drawn to him as a
            -- ghost: see-through, with the blue outline that equipment on the floor has. Only on
            -- his own screen; everybody else sees him as he is.
            local ghostWanted = (drone or watching) and player and kA.dronePilotShowBody ~= false

            if ghostWanted then

                if ghostId ~= player:GetId() then
                    ghostId, ghostOutlined = player:GetId(), false
                    player:SetOpacity(tonumber(kA.dronePilotGhost) or 0.35, "siegeDronePilot")
                end

                local model = not ghostOutlined and kA.dronePilotGhostOutline ~= false and player:GetRenderModel()
                if model and EquipmentOutline_AddModel then
                    EquipmentOutline_AddModel(model, kEquipmentOutlineColor and kEquipmentOutlineColor.TSFBlue)
                    ghostOutlined = true
                end

            elseif ghostId then

                local body = Shared.GetEntity(ghostId)
                if body and body.SetOpacity then

                    body:SetOpacity(nil, "siegeDronePilot")

                    local model = ghostOutlined and body.GetRenderModel and body:GetRenderModel()
                    if model and EquipmentOutline_RemoveModel then
                        EquipmentOutline_RemoveModel(model)
                    end

                end

                ghostId, ghostOutlined = nil, false

            end

            if drone or watching then
                ShowViewModel(player, false)
                hidView = true
            elseif hidView then
                ShowViewModel(player, true)
                hidView = false
            end

        end)

        if not ok and not lookErrorTold then
            lookErrorTold = true
            Shared.Message("Siege drone flying (client) failed: " .. tostring(err))
        end

    end)

    -- The keys.
    local function HandleInput(player, input)

        local useDown = bit.band(input.commands, Move.Use) ~= 0
        local reloadDown = bit.band(input.commands, Move.Reload) ~= 0
        local usePressed = useDown and not useWasDown
        local reloadPressed = reloadDown and not reloadWasDown
        useWasDown, reloadWasDown = useDown, reloadDown

        if not player:GetIsAlive() then
            return
        end

        local drone = GetFlownDrone()

        if drone then

            if usePressed then
                Client.SendNetworkMessage("SiegeDroneKey", { key = 1 }, true)
            elseif reloadPressed then
                Client.SendNetworkMessage("SiegeDroneKey", { key = 2 }, true)
                letGoAt = Shared.GetTime()
            end

            wishSide, wishForward = input.move.x, input.move.z

            local now = Shared.GetTime()
            if now >= nextSend then

                nextSend = now + 0.033

                local up = 0
                if bit.band(input.commands, Move.Jump) ~= 0 then
                    up = up + 1
                end
                if bit.band(input.commands, Move.Crouch) ~= 0 then
                    up = up - 1
                end

                Client.SendNetworkMessage("SiegeDroneControl",
                    { side = input.move.x, forward = input.move.z, up = up, yaw = input.yaw, pitch = input.pitch }, false)

            end

            -- The marine himself does nothing meanwhile.
            input.move = Vector(0, 0, 0)
            input.commands = 0

        elseif GetIsWatching() then

            -- He watches his drone go off: the marine stands still that moment.
            input.move = Vector(0, 0, 0)
            input.commands = 0

        elseif nearCarrierId and usePressed then

            Client.SendNetworkMessage("SiegeDroneFly", { carrier = nearCarrierId }, true)
            Shared.Message("Siege drone flying: asked carrier " .. tostring(nearCarrierId) .. " for a drone")

            -- This press is for the carrier, not for whatever else is in reach.
            input.commands = bit.band(input.commands, bit.bnot(Move.Use))

        end

    end

    -- A class made from Marine (JetpackMarine) has its own copy of Marine's functions from the
    -- moment it was made, and this file is loaded after that: so each marine class is given the
    -- wrapper itself. "inside" keeps it to once a move where one wrapper calls the next.
    local inside = false
    local inputsSeen = 0

    local function WrapInput(class)

        if not class or not class.OverrideInput then
            return
        end

        local stock = class.OverrideInput

        function class:OverrideInput(input)

            if inside then
                return stock(self, input)
            end

            inside = true
            inputsSeen = inputsSeen + 1

            -- Before anything else looks at the keys: while he flies, they are the drone's.
            local ok, err = pcall(HandleInput, self, input)
            if not ok then
                Shared.Message("Siege drone flying (input) failed: " .. tostring(err))
            end

            local done, result = pcall(stock, self, input)
            inside = false

            if not done then
                error(result, 0)
            end

            return result

        end

    end

    WrapInput(Marine)
    WrapInput(JetpackMarine)

    -- The camera: where the drone is, looking where the marine looks (his own view turns at
    -- once with the mouse; the drone follows as the server moves it).
    local function Wrap(class)

        if not class then
            return
        end

        local stock = class.PlayerCameraCoordsAdjustment

        function class:PlayerCameraCoordsAdjustment(cameraCoords)

            if stock then
                cameraCoords = stock(self, cameraCoords)
            end

            if self == Client.GetLocalPlayer() then

                local drone = GetFlownDrone()
                if drone and drone.fusing and fuseFrom and lastFlownView then

                    -- Set off: the picture pulls back and shows the drone until it goes.
                    LookBackAt(cameraCoords, drone:GetOrigin(), lastFlownView, fuseFrom)
                    roll, nod, wishSide, wishForward = 0, 0, 0, 0

                elseif drone then

                    -- The picture leans as the drone would: it banks into a sideways move
                    -- (dronePilotTilt, in radians at full speed; negative turns it the other
                    -- way) and dips its nose a little going forward. Eased, not sudden.
                    local now = Shared.GetTime()
                    local passed = Clamp(now - leanTime, 0, 0.1)
                    leanTime = now

                    local ease = math.min(1, passed * 6)
                    roll = roll + (wishSide * (tonumber(kA.dronePilotTilt) or 0.22) - roll) * ease
                    nod = nod + (wishForward * 0.05 - nod) * ease

                    local x, y, z = cameraCoords.xAxis, cameraCoords.yAxis, cameraCoords.zAxis

                    local cosR, sinR = math.cos(roll), math.sin(roll)
                    local rolledX = x * cosR + y * sinR
                    local rolledY = y * cosR - x * sinR

                    local cosN, sinN = math.cos(nod), math.sin(nod)
                    cameraCoords.xAxis = rolledX
                    cameraCoords.yAxis = rolledY * cosN + z * sinN
                    cameraCoords.zAxis = z * cosN - rolledY * sinN

                    cameraCoords.origin = drone:GetOrigin() + z * 0.40 + y * 0.10

                elseif GetIsWatching() then

                    -- The look back at the blast.
                    LookBackAt(cameraCoords, watchAt, watchView, watchFrom)

                    roll, nod, wishSide, wishForward = 0, 0, 0, 0

                else
                    roll, nod, wishSide, wishForward = 0, 0, 0, 0
                end

            end

            return cameraCoords

        end

    end

    Wrap(Marine)
    Wrap(JetpackMarine)

    -- His own body: the game does not draw a player's body to himself (he looks out of its
    -- eyes). While he flies a drone he looks at the world from elsewhere, so it is drawn, and
    -- he sees himself standing by the carrier as everybody else does.
    local function WrapBody(class)

        if not class or not class.GetDrawWorld then
            return
        end

        local stock = class.GetDrawWorld

        function class:GetDrawWorld(isLocal)

            if kA.dronePilotShowBody ~= false and self == Client.GetLocalPlayer() and (GetFlownDrone() or GetIsWatching()) then
                return true
            end

            return stock(self, isLocal)

        end

    end

    WrapBody(Marine)
    WrapBody(JetpackMarine)

    -- "siegefly" in the console: ask the nearest carrier of one's team for a drone, whatever the
    -- keys and the looking say. For telling apart "the key press is not seen" from "the server
    -- will not hand one over".
    Event.Hook("Console_siegefly", function()

        local ok, err = pcall(function()

            local player = Client.GetLocalPlayer()
            local nearest, nearestDistance

            for _, carrier in ientitylist(Shared.GetEntitiesWithClassname("DroneCarrier")) do

                if player and carrier:GetTeamNumber() == player:GetTeamNumber() then
                    local distance = (carrier:GetOrigin() - player:GetOrigin()):GetLength()
                    if not nearestDistance or distance < nearestDistance then
                        nearest, nearestDistance = carrier, distance
                    end
                end

            end

            if nearest then
                Client.SendNetworkMessage("SiegeDroneFly", { carrier = nearest:GetId() }, true)
                Shared.Message(string.format("Siege drone flying: asked carrier %d (%.1f m away) for a drone; the answer comes in chat or as the drone's view",
                    nearest:GetId(), nearestDistance))
            else
                Shared.Message("Siege drone flying: this client knows of no Drone Carrier of your team")
            end

        end)

        if not ok then
            Shared.Message("Siege drone flying: siegefly failed: " .. tostring(err))
        end

    end)

    -- "siegedrone" in the console: what this side knows about flying a drone, for finding out
    -- why a press of Use does nothing.
    Event.Hook("Console_siegedrone", function()

        local ok, err = pcall(function()

            local player = Client.GetLocalPlayer()
            Shared.Message(string.format("Siege drone flying: you are %s (id %s, team %s, alive %s); near range %.1f m",
                player and player:GetClassName() or "nobody", tostring(player and player:GetId()),
                tostring(player and player:GetTeamNumber()), tostring(player and player:GetIsAlive()), GetNearRange()))
            Shared.Message(string.format("  flying a drone: %s; carrier at hand: %s; carrier at hand without a ready drone: %s",
                tostring(GetFlownDrone() ~= nil), tostring(nearCarrierId), tostring(noDroneCarrierId)))
            Shared.Message(string.format("  key moves seen so far: %d (0 as a marine: the keys do not reach this file)", inputsSeen))

            local carriers, drones = 0, 0

            for _, carrier in ientitylist(Shared.GetEntitiesWithClassname("DroneCarrier")) do
                carriers = carriers + 1
                local distance = player and (carrier:GetOrigin() - player:GetOrigin()):GetLength() or -1
                Shared.Message(string.format("  carrier %d: team %d, alive %s, %.1f m from you",
                    carrier:GetId(), carrier:GetTeamNumber(), tostring(carrier:GetIsAlive()), distance))
            end

            for _, drone in ientitylist(Shared.GetEntitiesWithClassname("SiegeDrone")) do
                drones = drones + 1
                Shared.Message(string.format("  drone %d: team %d, ready %s, flying %s, armed %s, pilot %s",
                    drone:GetId(), drone:GetTeamNumber(), tostring(drone.ready), tostring(drone.flying),
                    tostring(drone.armed), tostring(drone.pilotId)))
            end

            Shared.Message(string.format("  %d carriers and %d drones known to this client", carriers, drones))

        end)

        if not ok then
            Shared.Message("Siege drone flying: siegedrone failed: " .. tostring(err))
        end

    end)

end
