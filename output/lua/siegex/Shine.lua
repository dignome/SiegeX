-- Keep plugin eligibility identical in server, client and prediction.
-- Pregame registers a predicted data table even before the plugin is enabled.
local shine = rawget(_G, "Shine")
if shine and shine.Hook and type(shine.Hook.Add) == "function" then
    local supported = {
        voterandom = true,
        pregame = true,
        votesurrender = true,
        tournamentmode = true
    }

    -- ExtraIps tests the game mode name inside Initialise, not through an allowlist.
    -- siegex keeps the marine team functions it hooks, so answer "ns2" for that call only.
    local function initialiseAsNS2(plugin)
        if rawget(plugin, "sxInitialise") or type(plugin.Initialise) ~= "function" then return end
        plugin.sxInitialise = plugin.Initialise
        plugin.Initialise = function(self, ...)
            local getGamemode = shine.GetGamemode
            shine.GetGamemode = function() return "ns2" end
            local ran, loaded, reason = pcall(self.sxInitialise, self, ...)
            shine.GetGamemode = getGamemode
            if not ran then error(loaded, 0) end
            return loaded, reason
        end
    end

    shine.Hook.Add("CanPluginLoad", "SiegeX_NS2Plugins", function(plugin, mode)
        if mode ~= "siegex" then return end
        if Server and plugin.__Name == "extraips" then initialiseAsNS2(plugin) return end
        if not supported[plugin.__Name] then return end

        -- Only extend NS2 allowlists. Preserve explicit exclusions and native support.
        local enabled, disabled = plugin.EnabledGamemodes, plugin.DisabledGamemodes
        if enabled and enabled.ns2 and enabled.siegex == nil
            and not (disabled and (disabled.siegex or disabled.ns2)) then
            return true
        end
    end)
end
