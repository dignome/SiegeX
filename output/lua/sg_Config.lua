-- Map times are authoritative. TEH applies its own front-door adjustment.
kSiegeConfig = {
    -- How far players, structures and so on are sent to a player, in metres. false: what the map sets, else the game's 40.
    relevancyDistance = false,
    -- How far an ARC reaches while it stands outside the siege rooms, in metres (siegex/ArcRange.lua). false or 26: the full range.
    arcRangeOutsideSiege = false,
    -- The same while it stands in a siege room.
    arcRangeInsideSiege = false,
    -- What is heard when the doors open and at sudden death: "voice1", "voice2", "classic"
    -- (the lines of the old Siege mods) or "custom" (those of another mod, SiegeXSetAnnouncer in sg_NetworkMessages.lua). SiegeX.json: announcer. The server tells the clients with each message.
    announcer = "voice2",
    -- Both for single maps, before the one for all. sg_siege2k4 and sg_geeksiege_v332 have theirs in the map (ns2_gamerules).
    arcRangeMaps = { },
    -- sg_bumrush: with 26 m only a strip 2 m wide of the hive room is out of range, too little for the aliens' tunnels and chambers.
    arcRangeInsideMaps = { sg_bumrush = 22 },
    -- And for single rooms, by location name, before those two: sg_mymap = { ["Marine Hall"] = 13 }.
    arcRangeRooms = { },
    -- Starting resources without TEH, as in SiegeX++. A team holds 200, the rest is filled in as it spends
    -- (siegex/StartingResources.lua). With TEH its own count.
    startingTeamRes = 600,
    startingPlayerRes = 100,        -- the most a player can hold
    startingUseMap = false,         -- true: what the map sets on ns2_gamerules goes before these. startingResources.useMap in SiegeX.json
    startingTeamOverride = false,   -- a number counts with TEH too. startingResources.team in SiegeX.json
    startingPlayerOverride = false, -- startingResources.player
    startingFree = "auto",          -- everything free until the front doors open. "auto": as TEH has it, else no. startingResources.freeUntilFront
    playerIncome = false,           -- true: a tower gives each player playerIncomePerTower every six seconds. playerIncome in SiegeX.json
    playerIncomePerTower = 0.125,   -- TEH's. The game has 0.1, SiegeX++ 0.175
    -- Supply limit of both teams with TEH (its own: 120 and 40). SiegeX.json may set each team's: "supply".
    teamSupply = 200,
    teamSupplyMarines = 260,        -- the marines' in place of it: with one tech point 240 left none for the front battery (sg_atcs)
    teamSupplyPerBase = 40,         -- added for every built command station or hive
    defaultFrontDoorTime = 420,
    defaultSiegeDoorTime = 1200,
    defaultSuddenDeathTime = 1540,
    -- Sudden death on single maps, in seconds of the round as played (after TEH's shift), in place of the map's own.
    -- A server can set its own times per map in SiegeX.json (siegex/ServerTimes.lua), which goes before this.
    mapSuddenDeathTime =
    {
        sg_froyo = 1200,            -- the map has it at the same moment as its siege doors (18:00 with TEH)
    },
    devourAxe = "random",           -- true: SiegeX stomach, arms and axe for a devoured marine. false: TEH's own devour. "random": by chance. devour.mode in SiegeX.json
    devourAxeChance = 0.33,         -- with "random": how often it is the axe, 0 to 1. devour.axeChance in SiegeX.json
    startShieldGenerator = true,    -- a finished Shield Generator in the marine base each round
    shieldGeneratorRange = 12,      -- metres it covers. shieldGeneratorRange in SiegeX.json, for all maps or one
    shieldRangeMaps = { },
    -- The jump pack's boost (siegex/JumpPack.lua). jumpPackBoost in SiegeX.json, for all maps or one.
    jumpPackSpeed = 13,             -- metres a second forward
    jumpPackLift = 7,               -- metres a second upward
    jumpPackCount = 3,              -- boosts in a full pack
    jumpPackRecharge = 12,          -- seconds from empty to full
    jumpPackMaps = { },
    -- The Ninja Cloak (siegex/Cloak.lua). ninjaCloak in SiegeX.json, for all maps or one.
    ninjaDuration = 30,             -- seconds the cloak lasts
    ninjaRecharge = 15,             -- seconds after its end before it works again
    ninjaTouchRange = 1.7,          -- metres: an alien or Drifter this near ends it
    ninjaLimitWeapons = true,       -- who carries it has only a starting weapon, pistol, axe, welder and hand grenades
    ninjaMaps = { },
    -- Where they stand on a map, any number of them up to six. Not in the list: one beside the first Command Station.
    startShieldSpots =
    {
        -- Three tech points up to 21 m apart, and the round starts at any of them. A generator covers 12 m: one in the
        -- corner by the west one, one at the east wall between the other two.
        sg_bumrush = { { -65.4, -3.26, -54 }, { -41.2, -3.26, -64.5 } },
    },
    devourDamage = 75,              -- damage per blow with the axe, before weapon upgrades (nil: TEH's own, as without the axe). devour.axeDamage in SiegeX.json
    devourSelfDamage = 15,          -- health each blow with the axe costs the marine himself (nil: TEH's own, 5). devour.axeSelfDamage in SiegeX.json
    devourRescue = true,            -- a marine who counts as swallowed with no Onos is made a marine again (siegex/DevourRescue.lua)
    truce = true,
    truceInWarmup = false,
    lockEarlyTech = true,
    commandStructureRules = true,
    commandStructureSafeRadius = 25,
    suddenDeathNoRepair = true,
    maidCleanup = true,
    maidBlocksInfestation = true,
    doorMinimapBlip = true,
    doorOutline = true,
    doorObstacleBox = true,
    doorSlowSeconds = 5,            -- a door that needs longer than this to make room stays shut for bots and ARCs until then (0 = off)
    -- "siegex": a door for which the map only has the standard Eclipse door is shown as the ones below. "map": every map
    -- keeps its own. doorLook in SiegeX.json, for all maps or one (sg_FuncDoor.lua, once as the map loads).
    doorLook = "siegex",
    doorLookMaps = {},
    doorModelFront = "skull",
    doorModelSiege = "skull",
    doorModelSuddenDeath = "window",
    doorKeepMapModel = true,
    doorDefaultModels = {},
    doorPlugDepth = 2.5,
    doorFitLog = false,
    breakableDoorObstacle = true,
    breakableDoorHitSounds = true,
    breakableDoorTargetBelow = 4500,
    breakableDoorUseOpenTime = 3,
    breakableDoorWeldDelay = 10,
    breakableDoorOpenBeforeFront = true,
    breakableDoorBotsPass = true,
    -- Alien field bots. Map scripts can also set kSiegeMapHasBotLogic.
    botFieldEnabled = true,
    botFieldPlanMaps = { "sg_slopsiege007" },
    botFieldLog = false,
    botRetreatToCrag = true,
    botOnosYield = true,
    botOnosYieldTime = 4,
    botOnosYieldDistance = 6,
    botSidestep = true,
    botLedgeGuard = true,
    botStepOff = true,              -- a marine, Onos or Gorge bot stranded on top of a building steps off it, ledge guard or not
    botMoveTargetLevel = true,
    botLevelStuck = true,
    botPathStart = true,
    botStandAtGoal = true,          -- they stand still once they have arrived, instead of turning to and fro on the spot (needs botWalk)
    botExoDrop = true,              -- a shut-in Exo bot steps off a ledge like the other marines (needs botWalk)
    botExploreWay = true,           -- an idle marine or Exo bot does not set out for a room no way leads to
    botBuildUse = true,             -- a marine bot in reach of what he is to build stands still and holds the use key on it
    botHopLedge = true,             -- they jump onto a low ledge their route leads over, Exos with the boosters (needs botWalk)
    botWalk = true,                 -- marine and Exo bots follow one route on their own floor (field/Walk.lua)
    botCrouchSpots = true,          -- bots duck in ns2siege_crouchspot; Exos and Onos go round it (field/CrouchSpots.lua)
    botPhaseGateWalkIn = true,      -- marines walk straight into a gate from close by
    botMacPaths = true,             -- MACs keep to their own floor beside ledges and structures
    botMacBuild = true,             -- MACs start building from beside a building, on its own floor
    botGateQueue = true,            -- a marine who cannot reach the Phase Gate does not hold up the line
    botWorkLevel = true,            -- marine bots leave work on a floor they cannot get to
    -- Command Stations of the bot commander (TEH): one on each free tech point of the base from this many seconds
    -- on, once the front gate stands (0 = never), and what they become, first to last.
    botMarineBaseStations = 90,
    botMarineChairs = { "ElectronicSupply", "ExplosiveSupply", "StandardSupply", "ArmorSupply" },
    botPushTarget = true,           -- aliens that cannot get up to the Command Station attack what they can reach
    -- Where the bot commander puts its Robotics Factories, for bases ARCs cannot drive out of. The front looks north
    -- (+z) and needs free floor.
    botMarineFactorySpot =
    {
        -- Marine Start, the lower floor. Up by the Command Station an Extractor shuts the only way down for ARCs.
        sg_supersiege9001 = { -11.5, -40.23, -138.5 },
        -- Marine Start, the lower floor. The platform of the Command Stations is small, and only stairs lead off it.
        sg_isolation = { -57, 16.26, 71 },
    },
    -- The map's own places for the other buildings of the base, tried in this order before the bot commander looks for
    -- itself. `any` = spare places for all of them. keepClear = floor it leaves free: x and z of two corners, and the
    -- height. Infantry Portals and Command Stations go there all the same.
    botMarineBuildSpots =
    {
        sg_supersiege9001 =
        {
            -- The balcony of the power node, then the lower floor of Marine Start.
            ArmsLab = { { -22, -33.32, -127.3 }, { -7, -40.23, -143.3 } },
            PrototypeLab = { { -14.6, -33.32, -127.3 }, { -7, -40.23, -131 }, { -7, -40.23, -127.8 }, { -26, -40.23, -128.2 } },
            Armory = { { -7, -40.23, -139.6 } },
            Observatory = { { -10.4, -40.23, -143.4 } },
            PhaseGate = { { -14.5, -40.23, -143 } },
            any = { { -22.4, -40.23, -128.2 }, { -26, -40.23, -132.2 }, { -18.3, -33.32, -129.6 } },
            -- The only walkway to the Command Stations, and their platform: an aisle 4 m wide with four portals in it.
            keepClear = { { -25, -146, -4, -142.4, -36.37 }, { -9.5, -146, 2, -126, -36.37 } },
        },
        sg_bumrush =
        {
            -- The ground round the west tech point: the way from the raised base to its ramp goes past there on both
            -- sides. With a Command Station on it, a Phase Gate, a portal and a lab beside it shut the whole base in.
            keepClear = { { -67.5, -63.5, -55, -52, -3.26 } },
            keepClearOfAll = true,  -- also of Infantry Portals and factories
        },
    },
    botMarineFastLabs = true,       -- with TEH: Armory, Advanced Armory, then the Jetpack and Exosuit labs before the rest of its plan
    botMarineLabsReady = 150,       -- and both labs are to be ready this many seconds into the round. 0: as soon as it goes
    botMarineJetpacksBefore = 30,   -- with TEH the Jetpack lab is ready this many seconds before the front doors open at the latest, also with botMarineFastLabs off. false: no such limit
    botBuildOffStairs = true,       -- the marine bot commander builds nothing on stairs and ramps or right before them
    botBuildOtherFloor = true,      -- with the Command Station's floor full it uses another floor of the same room
    botBuildRoom = true,            -- the marine bot commander's buildings leave bridges and passages open
    botDoorBlind = true,
    botDoorBlindLead = 15,
    botSiegeRoomBlind = true,
    botDoorTarget = true,
    botRoomNames = true,

    -- Alien commander. Maps can also set kSiegeMapHasAlienPlan at runtime.
    botAlienEnabled = true,
    botAlienLog = false,
    botAlienPlanMaps = { "sg_slopsiege007" },
    botAbilityResearch = true,
    botAlienBasics = true,
    botAlienBasicsWalk = 110,
    botAlienBasicsEnemyRange = 15,
    botAlienBasicsCystWait = 12,
    botAlienBasicsFirst = 10,
    botAlienBasicsReserve = 15,
    botAlienBasicsPerCheck = 2,
    botAlienBasicsHold = true,
    botAlienBasicsHoldFor = 4,
    botSiegeSafe = true,
    botSiegeSafeMargin = 3,
    botSiegeSafeHiveRoom = true,    -- what has to move goes to a part of the hives' rooms out of range first, then to the resource room
    botHiveBuild = true,            -- Gorge and Drifter bots build a hive that hangs over a pit from its edge
    botAlienWay = true,             -- alien bots without a way do not walk at the wall; a held up Onos or Gorge is led out
    botLerkBite = true,             -- a Lerk bot comes down at a structure and bites it instead of flying past
    botLerkBiteAim = 40,            -- hit chance in percent of a Lerk bot's bite at the lowest skill level (field/LerkFight.lua); 0: the game's or TEH's own
    botLerkSpikeAim = 46,           -- the same for its spikes
    botLerkFightHeight = 2.1,       -- metres over the floor a Lerk bot stays under in a fight (with TEH; 0: TEH's 24)
    botLerkShotgunRange = 16,       -- metres a Lerk bot keeps from its target while a shotgun is near (with TEH; 0: TEH's own)
    botGorgeBile = true,            -- Gorge bots bile marine buildings (TEH's own never do)
    botOnosGore = true,             -- an Onos bot at a structure stands still and gores it instead of running against it
    botAlienPassage = true,         -- what alien bots build does not close a passage (alien/Passage.lua)
    botAlienTunnelRooms = true,
    botAlienTunnelMinApart = 40,
    botAlienHive = true,
    botAlienHiveHarvesters = 5,
    botAlienHiveSeconds = 90,
    botAlienSiege = true,
    -- A commander's chair empty this many seconds during a round gets a commander bot (siegex/CommanderReturn.lua).
    commanderReturn = true,
    commanderReturnSeconds = 30,
    botAlienSiegeSquad = 2,         -- siege doors open: so many fighters at least go to the siege room ...
    botAlienSiegeShare = 0.34,      -- ... or this share of them if that is more; the others to the Command Station
    botAlienAssault = true,         -- they go there and leave marine buildings elsewhere alone (alien/Assault.lua)
    botAlienHiveDefenders = 0.34,   -- siege doors open: share of the fighters that go to a hive attacked below half health,
                                    -- or to the ARCs that reach it when no marine is at the hive
    botAlienSiegeGorges = 2,        -- siege doors open: so many bots at most are kept Gorges (one from 3 bots on, two from 5)
    botAlienHiveHealers = 3,        -- Gorge bots at most that go and heal a hive under fire. 0: none are sent
    botAlienSiegeDrifters = true,
    botAlienSiegeDrifterEvery = 10,
    botAlienSiegeRenew = 12,
    botAlienHomeRange = 80,
    botAlienHiveTypes = true,
    botAlienChambers = 3,
    botAlienChamberEvery = 8,
    botAlienBioMass = true,
    botAlienSiegeRoom = true,
    botAlienSiegeRoomAliens = 0,    -- so many aliens have to be in the siege room before it is contaminated and gets a tunnel
    botAlienSiegeContaminateEvery = 20,
    botAlienSiegeTunnel = true,
    botAlienSiegeCrag = true,
    botAlienSiegeThenAttack = true,
    botAlienFront = true,
    botAlienAutoFront = true,       -- a map that is not in the list: the commander works out a place itself (alien/AutoFront.lua)
    botAlienFrontSpot =
    {
        sg_fort_siege_v2 = { -155.0, -5.69, 45.8 },
        sg_siege2k4 = { 139.68, 0.81, 164.51 },
        sg_trimsiege = { -30.03, -9.76, 33.87 },
        sg_geeksiege_v332 = { 110.45, 0.0, 94.375 },
        -- Front Room, 11 m from the aliens' side of the front door.
        sg_isolation = { -105, 16.26, 204 },
        -- The cave behind the aliens' front door, 10 m from it.
        sg_cave = { -136.5, -10.17, -201.5 },
        -- The bay in Storage beside the way to the front doors, 15 m from the nearest one.
        sg_tachihata = { -12.72, -1.63, -238.89 },
        -- Red Hallway, where the bots set up by themselves on 2026-12-30.
        sg_atcs = { 65.5, 129.9, 16 },
    },
    -- Alien bots before the front doors open, without TEH (alien/Opening.lua): some build as Gorges, then all but the
    -- support change for the attack. "saved" into what each can pay, "onos" into Onos as with TEH, "off" none of it.
    botAlienOpening = "saved",
    botOnosHealth = 1,              -- share of the game's health and armor a bot's Onos has, 0.1 to 1; with TEH a share of TEH's (0.67 undoes its x1.5)
    botAlienBuilders = 0.5,         -- share of the bots that build as Gorges at first
    botAlienAttackLead = 120,       -- seconds before the front doors open: change for the attack
    botAlienAttack = true,
    botAlienAttackSpot = { },
    botAlienAttackRange = 25,
    botAlienAttackClear = 15,
    botAlienAttackRenew = 12,
    botAlienAttackSightedOnly = true,
    botAlienAttackPlayers = true,
    botAlienScout = true,
    botAlienScoutFollow = true,
    botAlienScoutSiege = true,
    botAlienScoutDodge = true,
    botAlienFrontPlayers = 2,
    botAlienFrontMin = 40,
    botAlienFrontHold = 10,
    botAlienFrontAdvance = 20,
    botAlienFrontWhips = 2,
    botAlienFrontTunnel = true,
    botAlienFrontTunnelMove = true, -- all tunnels in use: the oldest forward exit moves to a new front, not the last one before it
    botAlienFrontRebuy = 30,
    botAlienFlank = true,           -- the front does not move: contamination and a tunnel in a room behind the marines (alien/Flank.lua)
    botAlienFlankAfter = 120,       -- seconds without progress before that
    botAlienFlankSupport = true,    -- a Crag and a Shade beside that tunnel
    botAlienFrontCystWait = 20,
    botAlienFrontLost = 20,
    siegeRoomNames = { "siege", "seige" },      -- but not a room with an alien tech point (siegex/SiegeRooms.lua)
    -- For single maps, the whole names: { sg_mymap = { "Reactor" } }. Nothing else counts there then, but for the second list.
    siegeRoomMaps = { sg_siege2k4 = { "Siege Room One" } },
    -- The siege rooms behind the second siege doors (door type 3). They are siege rooms like the others, only later ones.
    siegeRoom2Maps = { sg_siege2k4 = { "Siege Room Two" } },
    botArcSiegeSpot =
    {
        sg_fort_siege_v2 = { -1.0, -5.69, -72.0, 14 },
        sg_geothermal = { -128.3, 0.31, -31.0, 6 },
        sg_atcs = { 91.0, 129.4, 4.7, 5 },
        sg_undermine = { -78.5, -7.72, -97.0, 6 },
        sg_trimsiege = { 9.17, -1.96, -6.47, 4 },
    },
    -- A map's way in for the ARCs: points { x, y, z } they drive through, in order, before their spots
    -- in the siege room. Those already passed are left out.
    botArcSiegeVia =
    {
        -- Through the siege door from Last Stand, not the Marine Res doors, which open very slowly.
        sg_geothermal = { { -140.8, 0.41, 13.0 } },
    },
    -- A bot marine commander's ARCs: built late, kept in base until the siege doors are open,
    -- then driven to the siege room. Human commanders and botMarinePlanMaps are left alone.
    botArcSiege = true,
    botArcSiegeCount = 4,           -- ARCs to have ready
    botArcSiegeBuildLead = 120,     -- seconds before the siege doors open: first ARC
    botArcSiegeFactoryLead = 120,   -- ... and the ARC factory upgrade this much earlier
    botArcSiegeSaveLead = 60,       -- ... optional research waits for the ARC money from this much earlier

    -- Human Gorges with a bot in the hive. Also honors botAlienPlanMaps.
    gorgeRequests = true,
    gorgeRequestLimit = 3,      -- paid requests of one player within the window (seconds), then the pause. 0: no limit
    gorgeRequestWindow = 120,
    gorgeRequestCoolOff = 90,
    gorgeRequestRecycle = true, -- only for a pending request short on supply

    -- A Gorge leads its own Whips and chambers (siegex/gorge/Group.lua). SiegeX.json: gorgeGroup.
    gorgeGroup = true,
    gorgeGroupClasses = { "Whip", "Crag", "Shift", "Shade" },   -- and what is built on them (Gorge Toys)
    gorgeGroupClearHold = 0.7,      -- seconds Drop is held to clear the group, H to clear the waypoints
    gorgeGroupMax = 6,              -- structures in one group (8 at the very most)
    gorgeGroupPick = 12,            -- metres at which one can be taken in or out
    gorgeGroupSpeed = 3.5,          -- metres a second, the whole group
    gorgeGroupLead = 12,            -- metres the marker may be from the group
    gorgeGroupRange = 70,           -- metres the marker may be from the Gorge
    gorgeGroupWaypointMax = 3,      -- attack waypoints (H), 8 at the very most; one more removes the oldest
    gorgeGroupWaypointArrive = 3,   -- metres from a waypoint that count as there
    gorgeGroupWaypointStuck = 25,   -- seconds on the way after which it counts as there anyway
    gorgeGroupWaypointFight = 15,   -- metres from the group it looks for something to attack
    gorgeGroupWaypointLeash = 25,   -- ... no further than this from the waypoint
    gorgeGroupWaypointIdle = 8,     -- seconds with nothing to attack before it goes on
    gorgeGroupWaypointGiveUp = 15,  -- seconds of getting nowhere with a target (no nearer, no damage) after which it is left alone
    gorgeGroupWhipBareRate = 0.5,   -- without TEH: a young Whip of a group also strikes off infestation, at this rate (0: not)
    gorgeGroupBabblers = true,      -- the Gorge's loose babblers run along
    gorgeGroupCameraBack = 6,
    gorgeGroupCameraUp = 2.2,

    -- Human marines requesting buildings from the bot commander.
    structureRequest = true,
    structureRequestPlanMaps = { "sg_slopsiege007" },
    structureRequestWait = 90,
    structureRequestLimit = 3,
    structureRequestWindow = 120,
    structureRequestCoolOff = 90,
    structureRequestGateMax = 4,
    structureRequestGatePerRoom = true,
    structureRequestArmoryPerRoom = true,

    -- Marine bots. The regular commander still runs the economy and tech tree.
    botMarinePlanMaps = { "sg_slopsiege007" },
    botMarineBuild = true,
    botMarineNodes = true,          -- extractors on every free node the marines can reach before the front doors open
    botMarineMAC = true,
    botMarineBaseMac = true,        -- from two MACs on, one stays in the base to build there
    botMarineBuilders = 2,
    botMarineGateBuilders = 3,      -- on the phase gate at the front position, before other work
    botMarineBuildRange = 150,
    botMarineBuildGiveUp = 45,
    botMarineFront = true,
    botMarineFrontAfter = 45,
    botMarineFrontDoorGap = 14,     -- metres the front structures keep from the front door where there is room
    botMarineFrontReserve = 0,
    botMarineFrontRebuy = 45,
    botMarineFrontDefenses = true,
    botMarineFrontSentries = 3,
    botMarineGuardShare = 0.5,      -- share of the marine bots that hold the front gate, 0 for none
    botMarineGuardExos = true,      -- Exos are among them; false: Exos always go for the attack
    botMarineExosAfterFront = true, -- marine bots get into Exos once the front position is built, at the latest 10 s before the front doors open
    botMarineGuardLead = 60,        -- seconds before the front doors open that they take their posts
    botMarineFrontPortals = 2,      -- Infantry Portals at the front gate, 0 for none (needs TEH)
    botMarineFrontLab = true,       -- a Prototype Lab at the front once the base has unlocked what it sells
    botMarineLog = false,           -- the marine commander's decisions in the server log; SiegeX.json's bots.log switches it too
    -- Both teams' bots and bot commanders: a file per round in siegex/logs/bots under the server's
    -- config folder (siegex_bots_<map>_<date>.txt). 0 off, 1 normal, 2 every change of action.
    botDebug = 0,
    -- Marine-side ground positions in metres. The first seven are SiegeX++ overrides.
    botMarineFrontSpot =
    {
        -- The fort's courtyard (floor at y -5.69), between the west drawbridge and the keep in the
        -- middle; the two front doors are in its north and south walls (z 58.9 and 23.9).
        sg_fort_siege_v2 = { -101.0, -5.69, 41.4 },
        -- Fissure, the open floor 10 m from the power node, 23 m from the nearest front door (the user's marker of 2026-12-30).
        sg_undermine = { -187.79, 5.28, -93.46, room="Fissure" },
        -- The Great-ish Wall, on top of the hump across the middle of the room (y 0, the room's
        -- floor is at -6.5; the top runs x 37 to 79, z -77.6 to -84.5). East of the power node
        -- (57.7, -79.0). The front doors are 25 m north.
        sg_bumrush = { 61.0, 0.0, -81.1 },
        -- Marine Main Door, on the raised floor by the marines' front door (y 1.63; the trench
        -- with the door and the water is at y -4.88).
        sg_siegeg4b2s = { 176.5, 1.63, 76.8 },
        sg_geeksiege_v332 = { 176.5, 1.63, 76.8 },
        -- Marine Front Door, on the raised floor (y 6.50) in the room on the marines' side of the
        -- front door (the user's marker, 2026-12-09).
        sg_siege2k4 = { 111.75, 6.50, 123.78 },
        -- Workshop, the raised walkway on the marines' side (floor at y -6.56) between the front
        -- door and the back door (the user's marker of 2026-12-12).
        sg_trimsiege = { -73.61, -6.56, 46.46 },

        -- Workshop floors measured against the navigation mesh. Verify the named
        -- room, power node and route at round start before using these positions.
        -- The corner by the power node, behind the block in the middle of the room: out of sight of the
        -- front door (x -92), 25 m from it, beside the corridor the marines come in by. guns: the sentry battery's own
        -- place, in the lane north of the block, 16 m from the door with the doorway in view.
        sg_supersiege9001 = { -67.4, -40.23, -41.2, room="Front Door", guns={ -78.5, -40.23, -39 } },
        sg_tachihata = { -21.5, -0.81, -186, room="Front Door" },
        sg_sorrow_siege = { 69, -1.42, 16, room="Marine Side" },
        sg_veil = { -2, -2.36, -44, room="C-12" },
        -- The user's marker of 2026-12-29: south of the round building, by the way in from the Reactor, 50 m from the door.
        sg_cave = { -99.25, -9.75, -143.55, room="Tachi's Place" },
        -- The user's markers of 2026-12-26.
        sg_isolation = { -41.97, 16.26, 189.8, room="Shipping" },
        sg_geothermal = { -58.13, -18.34, -115.81, room="Geothermal Door" },
        sg_atcs = { 60.4, 125.82, 54.45, room="Middle Hallway" },
        sg_descent = { 61.1, -1.52, -129.63, room="Launch Control" },
        sg_froyo = { -19.97, -6.1, -377.4, room="Water Flow" },
        -- Slop Siege's CommanderBotOpening front centre, for copies without its own AI.
        sg_slopsiege007 = { 14, 40, 52, room="Marine Door Room" },
    },
    -- Further places that the marine bots build and hold once the front position stands: a Phase Gate, an Armory, a battery
    -- and sentries (MarineBots.lua). Up to four a map: sg_mymap = { { x, y, z }, { x, y, z } }. Servers add theirs with
    -- phaseGates in SiegeX.json or !sxset map.phaseGates. None are built in: SiegeX.default.json brings that of sg_undermine.
    botMarineExtraGates = {},
    -- Arena names left out of the random pre-combat pick, e.g. { "Hollow" }.
    preCombatSkip = {},
    -- false: no arena on any map. A map's own preCombat switch can still turn it off for that map.
    preCombatEnabled = true,
    -- How many of each team may be in pre-combat at once: this share of the team, bots included, but at
    -- least preCombatMin and at most preCombatMax. It follows the team sizes. A share of 1 with a high
    -- maximum lets everybody in. Nobody is sent out when a team shrinks.
    preCombatShare = 1 / 3,
    preCombatMin = 2,
    preCombatMax = 10,
    -- A player who touches nothing for this many seconds is taken out of pre-combat. 0 switches it off.
    preCombatAFK = 30,
    -- Seconds nobody can hurt a pre-combat player after each start. Leaving the own spawn or attacking
    -- ends it early. 0 switches it off.
    preCombatProtection = 8,
    -- Seconds a player waits after a death in pre-combat before he starts again. 0: at once.
    preCombatRespawn = 3,
    -- A hurt marine in pre-combat gets a medpack when he is below 60% health or asks for one, at most every this many seconds.
    -- It costs his team nothing and has nothing to do with the commander, who drops none there. 0: none.
    preCombatMedSeconds = 15,
    -- For trying out weapons alone: while only one team has players in pre-combat, a bot of the other team is put there
    -- as a target. "still": it stands there. "attack": it also shoots or bites whoever it can. "off": none.
    preCombatDummy = "off",
    -- Pre-combat ends this many seconds before the front doors open. 10 to 180 in SiegeX.json.
    preCombatEndBefore = 30,
    -- Seconds a player has to stand on the green pad to leave pre-combat.
    preCombatExit = 0.75,
    -- Measured arena positions, checked before any search: { x, floor y, z, quarter turn }.
    -- The room needs 65 x 45 m clear (45 x 65 with a quarter turn), from 3.5 m below the floor to 12.5 m above.
    preCombatSpots = {
        sg_siege007 = { 76.9, 40, -58.4, true },
        sg_undermine = { -22.7, -53, -85.1, true },
        de_dust_siege = { 11, -1.5, -133 },
        sg_siegeg4b2s = { 236.5, 26, 83 }
    }
}

kFrontDoorType = 0
kSiegeDoorType = 1
kSuddenDeathDoorType = 2
-- A second set of siege doors, opened at the map's SiegeDoor2Time (ns2_gamerules; a map without
-- that time has no such step and doors of this type are left to the map's own code, as before).
kSecondSiegeDoorType = 3

kSignalFuncMaid = "func_maid_signal"

local function GetInfo()
    return GetGameInfoEntity and GetGameInfoEntity() or nil
end

-- True while a round is running.
function SiegeGetRoundStarted()
    local info = GetInfo()
    return info ~= nil and info:GetGameStarted() == true
end

-- Seconds left until the front doors, the siege doors and sudden death, then the round length.
-- Returns nil when the game info entity does not exist yet.
function SiegeGetTimes()
    local info = GetInfo()
    if info and info.GetSiegeTimes then
        return info:GetSiegeTimes()
    end
    return nil
end

function SiegeGetDoorsShut()

    local front, siege = SiegeGetTimes()
    if not front then
        return false
    end

    if not SiegeGetRoundStarted() then
        return kSiegeConfig.truceInWarmup == true and front > 0 and siege > 0
    end

    return front > 0 and siege > 0

end

-- Does the truce hold for this one (a player, or what is hit)? Not in the pre-combat arena: that is there to fight while
-- the doors are shut.
function SiegeGetTruce(entity)

    local arena = SiegeXPractice
    if arena and arena.room and entity and arena.inside(entity) then
        return false
    end

    return kSiegeConfig.truce and SiegeGetDoorsShut() or false

end

-- True once sudden death has started in the running round.
function SiegeGetSuddenDeath()

    if not SiegeGetRoundStarted() then
        return false
    end

    local _, _, suddenDeath = SiegeGetTimes()
    return suddenDeath ~= nil and suddenDeath <= 0

end

-- Read the running schedule, including TEH adjustments and weld signals.
-- Combat begins at either opening. Each route still requires its own door.
function SiegeXBotPhase(rules)
    local front, siege, sudden = rules:GetSiegeDoorTimes()
    local elapsed = Shared.GetTime() - rules:GetGameStartTime()
    local function open(method, deadline)
        if method then return method(rules) end
        return deadline ~= nil and elapsed >= deadline
    end
    return open(rules.GetFrontDoorsOpen, front), open(rules.GetSiegeDoorsOpen, siege),
        open(rules.GetSuddenDeathActivated, sudden)
end

-- The server operator's SiegeX.json goes over the values above.
if Server and Script then
    Script.Load("lua/siegex/ServerConfig.lua")
    Script.Load("lua/siegex/AdminSpawn.lua")
    Script.Load("lua/siegex/AdminSet.lua")
    Script.Load("lua/siegex/AdminEndPrecombat.lua")
end
