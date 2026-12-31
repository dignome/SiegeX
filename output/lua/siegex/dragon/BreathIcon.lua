-- Same index in all VMs, independent of the selected Lerk ability.
if not rawget(kDeathMessageIcon, "SiegeXLerkBreath") then
    local index = #kDeathMessageIcon + 1
    rawset(kDeathMessageIcon, index, "SiegeXLerkBreath")
    rawset(kDeathMessageIcon, "SiegeXLerkBreath", index)
end
