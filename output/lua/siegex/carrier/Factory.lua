-- The carrier on buttons 6 and 7 of the Robotics Factory, where they are free. Not active: nothing in SiegeX
-- loads this file. How to integrate it: MANUAL.txt, section 10.
Script.Load("lua/siegex/carrier/Settings.lua")
if not rawget(kTechId, "DroneCarrier") or not RoboticsFactory then return end

-- Decorate each factory's existing methods, retaining TEH's factory upgrades.
local function install(factory)
    local buttons = factory.GetTechButtons
    function factory:GetTechButtons(...)
        local original = buttons(self, ...)
        if type(original) ~= "table" then return original end
        local result = {}
        for i, value in pairs(original) do result[i] = value end
        if not result[6] or result[6] == kTechId.None then result[6] = kTechId.DroneCarrierTech end
        if not result[7] or result[7] == kTechId.None then result[7] = kTechId.DroneCarrier end
        return result
    end

    local allowed = factory.GetTechAllowed
    function factory:GetTechAllowed(id, ...)
        if id ~= kTechId.DroneCarrier then return allowed(self, id, ...) end
        local legal, affordable = allowed(self, id, ...)
        return legal and #GetEntitiesForTeam("DroneCarrier", self:GetTeamNumber()) < SiegeXCarrier.carrierMax, affordable
    end

    local create = factory.OverrideCreateManufactureEntity
    function factory:OverrideCreateManufactureEntity(id, ...)
        if id ~= kTechId.DroneCarrier then return create(self, id, ...) end
        self.researchId = id
        self.open = true
        self.builtEntity = self:ManufactureEntity()
        return self.builtEntity
    end
end

if ARCRoboticsFactory and ARCRoboticsFactory ~= RoboticsFactory then install(ARCRoboticsFactory) end
install(RoboticsFactory)
