-- Keep TEH's gameplay, UI and bot implementations. Extend only siege behavior.
local function Post(target, file)
    ModLoader.SetupFileHook(target, file, "post")
end

-- TEH's ENFixes replaces its own current commander brains with older copies, to beat
-- SiegePlusPlus. SiegeX does not use that mod. Drop only those two replacements, so TEH's
-- build orders load: Combat Builder, ARCs for the doors and the siege.
if Server then
    for _, plan in ipairs({ "Marine", "Alien" }) do
        local brain = "CommanderBrain_Data.lua"
        local target = "lua/bots/" .. plan .. brain
        if GetFileExists("lua/CNBalance/" .. plan .. "ComPlan.lua")
            and ModLoader.GetFileHooks(target, "replace") == "lua/ENFixes/" .. plan .. brain then
            ModLoader.RemoveFileHook(target, nil, "replace")
            Shared.Message("[siegex] Using TEH's current " .. plan .. " commander build orders")
        end
    end
end

Post("lua/BalanceMisc.lua", "lua/sg_BalanceMisc.lua")
-- Room for a higher supply limit in what the players are told.
ModLoader.SetupFileHook("lua/TeamInfo.lua", "lua/siegex/SupplyRange.lua", "pre")
Post("lua/TeamInfo.lua", "lua/siegex/SupplyRangeEnd.lua")
Post("lua/GameInfo.lua", "lua/sg_GameInfo.lua")
Post("lua/NS2Gamerules.lua", "lua/sg_NS2Gamerules.lua")
Post("lua/DamageMixin.lua", "lua/sg_DamageMixin.lua")
Post("lua/CommandStructure.lua", "lua/sg_CommandStructure.lua")
Post("lua/CommandStation.lua", "lua/sg_CommandStation.lua")
Post("lua/ObstacleMixin.lua", "lua/sg_ObstacleMixin.lua")
Post("lua/Cyst.lua", "lua/sg_Cyst.lua")
Post("lua/DrifterEgg.lua", "lua/sg_DrifterEgg.lua")
Post("lua/CommAbilities/Alien/Contamination.lua", "lua/sg_Contamination.lua")
Post("lua/TunnelEntrance.lua", "lua/sg_TunnelEntrance.lua")
Post("lua/TechTree_Server.lua", "lua/sg_TechTree_Server.lua")
Post("lua/TechData.lua", "lua/sg_TechData.lua")
Post("lua/GUIWorldText.lua", "lua/sg_GUIScriptLoader.lua")
Post("lua/ConcedeSequence.lua", "lua/sg_ConcedeSequence.lua")
Post("lua/VotingAddCommanderBots.lua", "lua/siegex/CommanderVote.lua")

Post("lua/bots/CommanderBrain.lua", "lua/siegex/BuildRoom.lua")
Post("lua/bots/MarineCommanderBrain_Senses.lua", "lua/siegex/MarineBase.lua")

Post("lua/bots/CommonAlienActions.lua", "lua/siegex/alien/MoveOf.lua")
Post("lua/bots/GorgeBrain_Data.lua", "lua/siegex/alien/HiveHealers.lua")
Post("lua/bots/GorgeBrain_Data.lua", "lua/siegex/alien/GorgeBile.lua")

-- Options, Mods, SiegeX: the keys of the Gorge's attack group.
Post("lua/BindingsDialog.lua", "lua/siegex/menu/Bindings.lua")
Post("lua/InputHandler.lua", "lua/siegex/menu/InputKeys.lua")
Post("lua/menu2/NavBar/Screens/Options/Mods/ModsMenuData.lua", "lua/siegex/menu/ModsMenu.lua")

-- The marine swallowed by TEH's Devour chops with his axe.
Post("lua/Combat/DevouredViewModel.lua", "lua/siegex/DevourAxe.lua")
-- Nobody stays swallowed when no Onos has him.
Post("lua/Exo.lua", "lua/siegex/DevourRescue.lua")
-- The bot commander drops him no medpacks in there.
Post("lua/MedPack.lua", "lua/siegex/DevourNoMed.lua")
Post("lua/bots/CommanderBrain.lua", "lua/siegex/DevourNoMed.lua")

-- Starting defenses have no research, build nodes or purchase handlers.
Post("lua/Globals.lua", "lua/siegex/defenses/Blips.lua")
Post("lua/Observatory.lua", "lua/siegex/defenses/ShieldGenerator.lua")
Post("lua/Sentry.lua", "lua/siegex/defenses/TeslaCoil.lua")
Post("lua/MarineStructureEffects.lua", "lua/siegex/defenses/Effects.lua")
Post("lua/Whip.lua", "lua/siegex/defenses/Whip.lua")
Post("lua/GUIMinimap.lua", "lua/siegex/defenses/Minimap.lua")
Post("lua/bots/BotUtils.lua", "lua/siegex/defenses/BotBlips.lua")

-- The Drone Carrier: only an admin can put one down. For the Robotics Factory see MANUAL.txt, section 10.
Post("lua/TechData.lua", "lua/siegex/carrier/TechData.lua")
Post("lua/MAC.lua", "lua/siegex/carrier/DroneCarrier.lua")
Post("lua/MarineStructureEffects.lua", "lua/siegex/carrier/Effects.lua")
Post("lua/TechTreeButtons.lua", "lua/siegex/carrier/Buttons.lua")
Post("lua/MapBlip.lua", "lua/siegex/carrier/Activity.lua")
Post("lua/GUIMinimap.lua", "lua/siegex/carrier/Minimap.lua")
