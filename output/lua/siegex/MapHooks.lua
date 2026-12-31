local function post(target, file)
    ModLoader.SetupFileHook("lua/" .. target .. ".lua", "lua/siegex/" .. file .. ".lua", "post")
end
post("Player", "ButtonUse")
-- Each water hook delegates to the previous implementation outside
-- SiegeX volumes. No map name or map-specific scripts are required.
post("Mixins/GroundMoveMixin", "water/Swim")
post("Lerk", "water/Lerk")
post("Mixins/ControllerMixin", "water/State")
post("Player", "water/Use")
post("FireMixin", "water/Fire")
post("Weapons/Marine/Flamethrower", "water/Flame")
post("Player_Client", "BreakableHUD")
post("LiveMixin", "precombat/Live")
post("Player", "precombat/Input")
