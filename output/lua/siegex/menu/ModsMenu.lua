-- SiegeX's page in Options, Mods. Loaded after the game's own list of pages, which is made for this.
-- The keys have a group of their own: G and H are also Drop and Request Order, which a Gorge with a group does not need,
-- and in the game's group the menu would mark them as used twice.
local function Key(name, option, default, label)
    return
    {
        name = name,
        class = OP_Keybind,
        params =
        {
            optionPath = "input/" .. option,
            optionType = "string",
            default = default,
            bindGroup = "siegexGorgeGroup",
        },
        properties = { { "Label", label } },
    }
end

table.insert(gModsCategories,
{
    categoryName = "siegex",
    entryConfig =
    {
        name = "siegexModEntry",
        class = GUIMenuCategoryDisplayBoxEntry,
        params = { label = "SIEGEX" },
    },
    contentsConfig = ModsMenuUtils.CreateBasicModsMenuContents
    {
        layoutName = "siegexOptions",
        contents =
        {
            Key("siegexGroupAssign", "SiegeXGroupAssign", "G", "GORGE GROUP: ASSIGNMENT"),
            Key("siegexGroupWaypoint", "SiegeXGroupWaypoint", "H", "GORGE GROUP: WAYPOINT"),
        },
    },
})
