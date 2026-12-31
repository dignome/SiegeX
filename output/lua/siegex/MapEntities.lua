Script.Load("lua/Mixins/SignalEmitterMixin.lua")
Script.Load("lua/Mixins/SignalListenerMixin.lua")
Script.Load("lua/siegex/Collision.lua")
Script.Load("lua/siegex/ControlModel.lua")
Script.Load("lua/siegex/Button.lua")
Script.Load("lua/siegex/Timer.lua")
Script.Load("lua/siegex/Breakable.lua")
Script.Load("lua/siegex/Weldable.lua")
Script.Load("lua/siegex/CrouchSpot.lua")
if Client then Script.Load("lua/siegex/PanelHUD.lua") end
if Server or Client then Script.Load("lua/siegex/MapFixes.lua") end
Script.Load("lua/siegex/water/Water.lua")
Script.Load("lua/siegex/water/Pool.lua")
Script.Load("lua/siegex/water/Impacts.lua")
Script.Load("lua/siegex/water/Effects.lua")
Script.Load("lua/siegex/water/Structures.lua")
Script.Load("lua/siegex/precombat/Shared.lua")
Script.Load("lua/siegex/SuddenDeathDrops.lua")

-- Custom map assets must be ready before MapPostLoad creates the entities.
-- Bundled defaults are already registered when their scripts load.
if Server then
    local seen={}
    local function register(path,extension,precache)
        if type(path)=="string" and not seen[path] and path:lower():match(extension) and GetFileExists(path) then
            seen[path]=true
            precache(path)
        end
    end
    local function model(path)
        register(path,"%.model$",Shared.PrecacheModel)
    end
    Event.Hook("MapLoadEntity",function(name,group,values)
        if name=="ns2siege_breakable" then
            model(values.model)
            for i=1,3 do model(values["damageModel"..i]) end
            model(values.brokenModel)
            SiegeXSoundBank.precache(values)
        elseif name=="ns2siege_water" then
            SiegeXSoundBank.precache(values)
            register(values.surfaceMaterial,"%.material$",PrecacheAsset)
            for _,field in pairs(SiegeXWater.effectFields) do
                register(values[field],"%.cinematic$",PrecacheAsset)
            end
        elseif name=="ns2siege_button" or name=="ns2siege_weldable" then
            model(values.model)
            model(values.activeModel)
            register(values.actionGraph,"%.animation_graph$",Shared.PrecacheAnimationGraph)
        end
    end)
end
