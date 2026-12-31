-- Bot Onos with less health and armor: botOnosHealth (SiegeX.json: bots.onosHealth), a share of the game's own.
-- With TEH a share of TEH's: its siege pack gives every lifeform 1.5 times the health and armor, bots too, so 0.67
-- takes that away again. An Onos played by a person is never touched.
-- Base, biomass and Carapace are all cut by the same share, and so is what heals or shields by the base health.
if not Server or not Onos then return end

local kEvery = 0.25

for _, name in ipairs({ "GetBaseHealth", "GetBaseArmor", "GetHealthPerBioMass", "GetExtraHealth", "GetBaseCarapaceArmorBuff", "GetCarapaceBonusPerBiomass" }) do
    local stock = Onos[name]
    if stock then
        Onos[name] = function(self, ...)
            local value = stock(self, ...)
            local share = self.sxHealthShare
            return share and math.floor(value * share + 0.5) or value
        end
    end
end

local function apply(onos, share)
    local old = onos.sxHealthShare or 1
    if old == share then return end
    onos.sxHealthShare = share ~= 1 and share or nil
    -- Both keep how full they are.
    onos:AdjustMaxHealth(math.max(1, math.floor(onos:GetMaxHealth() * share / old + 0.5)))
    onos:AdjustMaxArmor(math.floor(onos:GetMaxArmor() * share / old + 0.5))
    -- What of it came from biomass, so that the next level adds only its own part.
    if onos.biomassHealth then onos.biomassHealth = onos.biomassHealth * share / old end
    -- The same in TEH's BiomassHealthMixin (GetExtraHealth), which keeps whole numbers.
    if onos.extraHealth then onos.extraHealth = math.floor(onos.extraHealth * share / old + 0.5) end
end

local nextAt, failed = 0, false
Event.Hook("UpdateServer", function()
    local now = Shared.GetTime()
    if failed or now < nextAt and nextAt - now <= kEvery then return end
    nextAt = now + kEvery
    local ok, err = pcall(function()
        local share = math.max(0.1, math.min(1, tonumber(kSiegeConfig.botOnosHealth) or 1))
        for _, onos in ipairs(GetEntitiesForTeam("Onos", kTeam2Index)) do
            local owner = onos:GetIsAlive() and Server.GetOwner(onos)
            if owner then apply(onos, owner:GetIsVirtual() and share or 1) end
        end
    end)
    if not ok then
        failed = true
        Shared.Message("[siegex] bot Onos health is off: " .. tostring(err))
    end
end)
