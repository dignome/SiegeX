-- A map may already supply the full pickup module. Check its related
-- hooks together so an unrelated drop hook cannot disable the built-in pack.
local function hasPackModule()
    local function hooks(name)
        return ModLoader.GetFileHooks("lua/" .. name .. ".lua", "post") or {}
    end
    local players, marines = hooks("Player"), hooks("Marine")
    for path in pairs(hooks("Jetpack")) do
        local folder = type(path) == "string" and path:match("^(.+/)Drop%.lua$")
        if folder and players[folder .. "Player.lua"] and marines[folder .. "JumpPack.lua"] then
            return true
        end
    end
    return false
end
local function post(target, file)
    ModLoader.SetupFileHook("lua/" .. target .. ".lua", "lua/siegex/" .. file .. ".lua", "post")
end
post("TechTreeConstants", "CloakId")
post("Player", "CloakPlayer")
post("Jetpack", "CloakDrop")
post("Weapons/Marine/Welder", "Cloak")
post("JetpackMarine", "CloakMarine")
post("MarineWeaponEffects", "CloakEffects")
post("ConstructMixin", "CloakConstruct")
post("GUIAuraDisplay", "CloakAura")
post("GUIActionIcon", "CloakActionIcon")
post("Hud/GUIInventory", "CloakInventory")
post("bots/TeamBrain", "CloakBotBlind")
post("TargetCache", "CloakTargets")

local mapPacks = hasPackModule()
if mapPacks then
    Shared.Message("[siegex] Map supplies jump packs")
else
    post("Player", "Player")
    post("Marine", "JumpPack")
    post("Jetpack", "Drop")
    if Server then
        post("CommandStructure", "CommandChair")
        post("ReadyRoomTeam", "ReadyRoom")
    end
end
if Server then
    SiegeXRefillPacks = not mapPacks
    post("NS2Gamerules", "Refill")
end

-- Optional SiegeX++ weapon support. TEH would supply the acquisition path.
-- Keep this off on all peers unless integrating the weapon.
local enableGravGrenade = false
if enableGravGrenade then
    SiegeXGrav = {
        gravTime = 3, gravRadius = 7, gravPull = 70, gravMaxSpeed = 11,
        gravHop = 1.8, gravHopTime = 0.5, gravBounceRadius = 2.5,
        gravBounce = 8, gravBounceUp = 5, gravBounceEvery = 0.35
    }
    post("Player", "GravPlayer")
    post("Weapons/Marine/PulseGrenadeThrower", "GravGrenade")
end
