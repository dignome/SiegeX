-- Once the siege doors are open there have to be Gorge bots, to heal the hives under ARC fire (HiveHealers.lua).
-- TEH keeps one or two bots for it, but such a bot changes only when it comes by a hive with no enemy about, and the
-- standard game has no such rule. Here the change is made at once, by a Skulk or by a bot that has just come back:
-- nobody gives up an Onos, a Fade or a Lerk for it. A bot keeps the part when it dies.
-- botAlienSiegeGorges in sg_Config.lua: how many at most (2). One from three alien bots on, two from five.
local A = SiegeXAlienBots
if not Server or not A then return end

local kEnemyNear = 15       -- metres; no egg is laid this near to a marine
local kRetry = 3
local chosen, round, tries = {}, nil, {}        -- chosen, tries: by bot

-- What TEH would have the bot be. Its own purchase code asks the same function, so a bot chosen here has to get the
-- answer "Gorge" there as well.
local native
local function hookNative()
    local current = rawget(_G, "SiegeTEHGetBotLifeform")
    if native or type(current) ~= "function" then return end
    native = current
    function SiegeTEHGetBotLifeform(player)
        -- By its owner: a bot that comes back is another player and may buy in its first moment.
        local client = player and next(chosen) and Server.GetOwner(player)
        if client and client.bot and chosen[client.bot] and A.active() then return kTechId.Gorge end
        return native(player)
    end
end

local function isGorge(player)
    return player:isa("Gorge") or player:isa("Embryo") and player.gestationClass == (Gorge and Gorge.kMapName or "gorge")
end

local function marineNear(origin)
    for _, player in ipairs(GetEntitiesForTeamWithinRange("Player", kTeam1Index, origin, kEnemyNear)) do
        if player:GetIsAlive() and not player:isa("Commander") then return true end
    end
    return false
end

local function choose(bots)
    local wanted = math.min(math.floor(tonumber(kSiegeConfig.botAlienSiegeGorges) or 2), math.floor(math.max(0, #bots - 1) / 2))
    local list = {}
    for i, entry in ipairs(bots) do
        local player, rank = entry.player, nil
        if isGorge(player) then rank = chosen[entry.bot] and 1 or 2
        elseif not player:GetIsAlive() or player:isa("Skulk") then
            rank = chosen[entry.bot] and 3 or native and native(player) == kTechId.Gorge and 4 or player:GetIsAlive() and 5 or 6
        end
        if rank and not player.isHallucination then
            local far = math.huge
            for _, hive in ipairs(GetEntitiesForTeam("Hive", kTeam2Index)) do
                if hive:GetIsAlive() then far = math.min(far, (hive:GetOrigin() - player:GetOrigin()):GetLength()) end
            end
            list[#list + 1] = { entry = entry, rank = rank, far = far, index = i }
        end
    end
    table.sort(list, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.far ~= b.far then return a.far < b.far end
        return a.index < b.index
    end)
    chosen = {}
    for i = 1, math.min(wanted, #list) do chosen[list[i].entry.bot] = true end
end

local function change(entry, now, note)
    local bot, player = entry.bot, entry.player
    bot.lifeformEvolution = kTechId.Gorge
    if not player:GetIsAlive() or not player:isa("Skulk") or not player.ProcessBuyAction or now < (tries[bot] or 0)
        or player.GetIsInCombat and player:GetIsInCombat() or marineNear(player:GetOrigin()) then return end
    local tree = player:GetTechTree()
    local node = tree and tree:GetTechNode(kTechId.Gorge)
    local cost = GetCostForTech(kTechId.Gorge)
    if not node or not node:GetAvailable(player, kTechId.Gorge, false) or player:GetResources() < cost then return end
    tries[bot] = now + kRetry
    local opening = rawget(_G, "SiegeXAlienOpening")
    local buy = opening and opening.upgrades and opening.upgrades(player, kTechId.Gorge, player:GetResources() - cost) or {}
    table.insert(buy, 1, kTechId.Gorge)
    local name = player:GetName()
    if player:ProcessBuyAction(buy) then note(name .. " becomes a Gorge to heal the hives") end
end

-- From Siege.lua, every two seconds while the siege doors are open. bots: { bot = , player = }.
function A.keepGorges(bots, now, note)
    local start = GetGamerules():GetGameStartTime()
    if round ~= start then round, chosen, tries = start, {}, {} end
    hookNative()
    choose(bots)
    for _, entry in ipairs(bots) do
        if chosen[entry.bot] then change(entry, now, note) end
    end
end
-- The siege is over (a new round): nobody has the part any more.
function A.dropGorges()
    if next(chosen) then chosen, tries = {}, {} end
end
