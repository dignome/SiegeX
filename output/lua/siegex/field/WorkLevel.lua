-- Work on another floor. TEH sends a marine to build, weld or buy at a structure by its distance, and one standing on
-- the floor under it counts as there: he stood below and looked up (sg_supersiege9001, 2026-12-25). Such a job is
-- only his while he can get up to it: by a walk, a ladder, a drop or past a building (Walk.lua).
local F = SiegeXFieldBots
if not Server or not F.goes or kSiegeConfig.botWorkLevel == false then return end
local kFloor = 2
local kJobs = { BuildNearbyStructure = true, BuildStructure = true, WeldNearest = true, RepairPower = true, BuyWelder = true, BuyWeapons = true,
    BuyMines = true, BuyHandGrenades = true, BuyJetpack = true, BuyExosuit = true, HealByNearestArmory = true, FollowOrders = true, PlaceMines = true }
local kinds = { "target", "weldTarget", "armory", "structure", "buyTarget", "entity" }

local function place(action)
    if action.order then
        local kind = action.order:GetType()
        if kind ~= kTechId.Construct and kind ~= kTechId.Weld and kind ~= kTechId.AutoConstruct then return end
        local ent = Shared.GetEntity(action.order:GetParam())
        return ent and ent:GetOrigin()
    end
    for _, key in ipairs(kinds) do
        local ent = action[key]
        if type(ent) ~= "number" and ent and type(ent) ~= "string" and type(ent) ~= "boolean" then
            local ok, at = pcall(function() return ent:isa("ScriptActor") and ent:GetOrigin() end)
            if ok and at then return at end
        end
    end
end

local function wrap(list)
    if type(list) ~= "table" or list.sxLevel then return end
    list.sxLevel = true
    for i, evaluate in ipairs(list) do
        list[i] = function(bot, brain, player, ...)
            local action = evaluate(bot, brain, player, ...)
            if type(action) ~= "table" or not kJobs[action.name] or (action.weight or 0) <= 0 then return action end
            player = player or bot:GetPlayer()
            if not player or not player:isa("Marine") or not F.walker(player) then return action end
            local at = place(action)
            if at and math.abs(at.y - player:GetOrigin().y) > kFloor and F.goes(player, at) == false then
                return { name = action.name, weight = 0 }
            end
            return action
        end
    end
end
wrap(rawget(_G, "kMarineBrainActions"))
wrap(rawget(_G, "kMarineBrainObjectiveActions"))
