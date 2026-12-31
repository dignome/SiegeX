-- Derived from ns2siege+ Custom Game Mode, ZycaR (c) 2016. MIT License,
-- Copyright (c) 2012 LoDC. The full notice and all credits are in CREDITS.txt.
--
-- siegex for build 347: shared entry point. Runs on the server, the client and the prediction VM.
--
-- Based on SiegeX++, itself based on [CN] Siege++++ by T1Mba (Steam Workshop 2974818616).

-- The stock game has to exist before the siege entities are defined on top of it.
if Server then
    Script.Load("lua/Server.lua")
elseif Client then
    Script.Load("lua/Client.lua")
elseif Predict then
    Script.Load("lua/Predict.lua")
end

Script.Load("lua/sg_Config.lua")
Script.Load("lua/sg_NetworkMessages.lua")
Script.Load("lua/siegex/StructureRequest.lua")
Script.Load("lua/sg_FuncDoor.lua")
Script.Load("lua/sg_BreakableDoor.lua")
Script.Load("lua/sg_BreakableDoorEffects.lua")
Script.Load("lua/sg_FuncMaid.lua")
Script.Load("lua/sg_InfestationBlock.lua")
Script.Load("lua/siegex/SiegeRooms.lua")
Script.Load("lua/siegex/ArcRange.lua")

if Server then
    Script.Load("lua/sg_SuddenDeath.lua")
    Script.Load("lua/siegex/RangeGuard.lua")
    Script.Load("lua/siegex/BotDebug.lua")
    Script.Load("lua/siegex/MarineBots.lua")
    Script.Load("lua/siegex/FastLabs.lua")
    Script.Load("lua/siegex/MarineArcs.lua")
    Script.Load("lua/siegex/MarineGuard.lua")
    Script.Load("lua/siegex/ExoAfterFront.lua")
    Script.Load("lua/siegex/AlienBots.lua")
    Script.Load("lua/siegex/alien/Opening.lua")
    Script.Load("lua/siegex/alien/OnosHealth.lua")
    Script.Load("lua/siegex/FieldBots.lua")
    Script.Load("lua/siegex/CommanderReturn.lua")
    Shared.Message("[siegex] Active game files build " .. tostring(Shared.GetBuildNumber()))
    if Shared.GetBuildNumber() ~= 347 then
        Shared.Message("[siegex] Expected 347. Check the selected game mode and remove competing siege mods.")
    end
end

Script.Load("lua/siegex/GorgeRequests.lua")
Script.Load("lua/siegex/carrier/Pilot.lua")
Script.Load("lua/siegex/gorge/Group.lua")
Script.Load("lua/siegex/gorge/WebAim.lua")

kDoorTypeToSiegeMessage = {}
kDoorTypeToSiegeMessage[kFrontDoorType] = kSiegeMessageTypes.FrontDoorOpened
kDoorTypeToSiegeMessage[kSiegeDoorType] = kSiegeMessageTypes.SiegeDoorOpened
kDoorTypeToSiegeMessage[kSecondSiegeDoorType] = kSiegeMessageTypes.SecondSiegeDoorOpened
