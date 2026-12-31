-- SiegeX: the "press E to pick up" picture for a Ninja Cloak device that lies on the
-- floor (Cloak.lua). The game looks the picture up by the weapon's class name in a
-- table of its own and stops with a script error on a name it does not know; the device gets the
-- welder's picture, whose shape it has. Runs after lua/GUIActionIcon.lua.


if not Client or not GUIActionIcon or not GUIActionIcon.ShowIcon then return end

local added = false

pcall(function()

    local offsets = debug.getupvaluex(GUIActionIcon.ShowIcon, "kIconOffsets")
    local texts = debug.getupvaluex(GUIActionIcon.ShowIcon, "kItemText")

    if type(offsets) == "table" and offsets["Welder"] ~= nil then

        offsets["NinjaCloak"] = offsets["Welder"]
        added = true

        if type(texts) == "table" then
            texts["NinjaCloak"] = "NINJA CLOAK"
        end

    end

end)

-- If the game's table could not be reached, the name is swapped on the way in.
if not added then

    local stock = GUIActionIcon.ShowIcon

    function GUIActionIcon:ShowIcon(buttonText, weaponType, hintText, holdFraction)

        if weaponType == "NinjaCloak" then
            weaponType = "Welder"
        end

        return stock(self, buttonText, weaponType, hintText, holdFraction)

    end

end
