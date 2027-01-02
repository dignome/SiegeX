# SiegeX

A siege game mode for Natural Selection 2, build 347+, tested to be compatible with Siege2.0-TEH. The front doors open first, the siege doors later, and sudden death ends long rounds.

SiegeX adds siege doors and their timer, breakable doors, swimmable water, a pre-combat arena, map pickups, a Shield Generator for the marines at the start, siege behavior for the bots, and settings for server operators.

## What you need

* SiegeX, Workshop 3861831829    e62ee095
* A siege map (Most sg_ maps that work with SiegePlusPlus will work with SiegeX)

Supports running with Siege2.0-TEH, for its weapons, lifeforms, balance and bot plans.

On the server and the clients alike. Section 1 of output/MANUAL.txt says what differs without TEH. Do not run SiegePlusPlus (876735654) beside it.

## Where things are

* [GETTING-STARTED.md](GETTING-STARTED.md): setting up a server, replacing SiegePlusPlus, basic settings and admin commands
* output: the mod itself, as published on the Workshop
* output/MANUAL.txt: the manual for server operators, map makers and mod authors
* output/CREDITS.txt: origins, credits and the licence notice of ns2siege+
* source: build scripts, tests, and sources of models and sounds. Not needed to play

To run it from this repository, use output as the mod root. The game should select siegex and the 347 game files; a build_344 mount indicates the wrong setup.

## Licence

The MIT licence in LICENSE covers only SiegeX's own work. SiegeX also contains code and assets by others, among them ns2siege+ by ZycaR and [CN] Siege++++ by T1Mba, and modified code of Natural Selection 2 by Unknown Worlds Entertainment. Those stay under their owners' terms. See Origin and credits at the end and output/CREDITS.txt.

Six texture files from Natural Selection 1 are under the GNU General Public License, version 3 (output/GPL-3.0.txt). output/CREDITS.txt lists them.

## Map pickups

Place siegejumppackdrop at each pickup location. The mod supplies the entity, model, movement, recharge, HUD and refill. No map Lua or Armory changes are required. A map that registers matching Player.lua, JumpPack.lua and Drop.lua hooks from one folder retains its own jump-pack module and refill logic.

Each siegejumppackdrop has its own Respawn delay (seconds), Timed respawn and Refill on round reset. Older placements default to 60 seconds with both options enabled. A zero delay refills on the next check (every quarter second). Turn off Timed respawn for one pickup per round. Turn off Refill on round reset to carry the timer into the next round. Turn both off for a single pickup per map load. These fields affect SiegeX-managed jump packs only.

Use a pack as a marine. While running, crouch and jump within half a second. Check the energy meter, three quick boosts, exhaustion and recharge. Verify the spot refills after 60 seconds or immediately on round reset. An empty map should have no packs and the standard TEH purchase menus.

`"jumpPackBoost": { "speed": 13, "lift": 7, "count": 3, "recharge": 12 }` in SiegeX.json, for all maps or in a map's entry, sets the boost: metres a second forward (6 to 20) and upward (3 to 12), boosts in a full pack (1 to 10) and seconds from empty to full (1 to 60). In use at once. `SiegeJumpPackBoost(name)` in lua/siegex/JumpPack.lua gives the value; clients get it on the game info entity. Test: source/test_jump_pack_boost.py.

A server operator can add jump packs and Ninja Cloaks to any map with `jumpPacks` and `ninjaCloaks` in SiegeX.json (MANUAL.txt, section 4). ServerConfig.lua puts them on the floor at the first server tick and hands them to `SiegeXServerPickups` in Refill.lua, which treats them like the map's own spots. Test: source/test_config_pickups.py.

## Round test

Check the server log for the active build, map pickup count and adjusted times. TEH shortens front times above four minutes and shifts later events. Check door collision and pathing, truce, countdowns, breakables, early opening and sudden death. With cheats enabled during a round use frontdoor, siegedoor, siegedoor2 (if configured) and suddendeath in that order. Repeat after reset.

## Door looks

`doorLook` in SiegeX.json, for all maps or in a map's entry, from the next map change: `siegex` (default) shows front, siege and sudden death doors for which the map has only the standard Eclipse door as SiegeX's (`doorModelFront`, `doorModelSiege`, `doorModelSuddenDeath` in lua/sg_Config.lua), `map` leaves every door as the map has it. Doors a map maker chose, plugs deeper than `doorPlugDepth` and second siege doors stay in both. Test: source/test_door_look.py.

## Shield Generator and Tesla Coil

One fully built Shield Generator spawns near the marine starting tech point each
round. It costs no resources, needs no power and stays destroyed until the next
round. SiegeX retries placement for up to 15 seconds if the base is crowded.
`startShieldSpots` in lua/sg_Config.lua (sg_bumrush has two), or `shieldGenerators` in a map's entry in
SiegeX.json, sets how many there are on a map and where. Test: source/test_shield_places.py.
The generator blocks Contamination and advancing Whips within 12 m and reduces
Xenocide damage there by one third. `shieldGeneratorRange` in SiegeX.json changes the
12 m, 3 to 40, for all maps or one, and is in use at once (`SiegeShieldRange()` in
lua/siegex/defenses/ShieldGenerator.lua; clients get it as `ShieldRange` on the game
info entity). Test: source/test_shield_range.py.

Its hum is `source/soundsrc/shield-generator3.mp3`. `python source/soundsrc/make_shield_bank.py` packs it into
`sound/sgx_shield.fev` (no FMOD tools needed). The loudness is `kHumVolume` in lua/siegex/defenses/ShieldGenerator.lua,
heard in full within 3 m and gone at 14 m. `source/models/paint_shield_generator.py` paints the textures from the older
ones in `backups/shield-hum-textures-2026-12-25` and gives the core its own moving material.

The Tesla Coil is available for future TEH integration. SiegeX never spawns it.
Neither structure appears in a build menu.

The minimap uses the SiegeX++ icons. The original 80-pixel build icons are in
`source/ui/shield_generator_icon.png` and `source/ui/tesla_coil_icon.png` for
future TEH integration. SiegeX leaves the game's build menu texture alone.

## Empty commander's chair

`"commanderReturn": { "enabled": true, "seconds": 30 }` in SiegeX.json (on by default): with `enabled` a team without a commander during a round gets a commander bot after that time (lua/siegex/CommanderReturn.lua). It sits down at once, and a person can take the chair back. Not in Origin Form (in Combat Engineers it is, for scans, beacon, sentries and ARCs; MarineBots.lua then buys nothing the mode forbids), not on a map with a commander plan of its own, not with nobody on the server. The bot is made directly, because TEH's OnConsoleAddBots adds marine commanders only for CommNom or a vote. Test source/test_commander_return.py.

The game's own vote "add commander bots" works in SiegeX (lua/siegex/CommanderVote.lua); the game allows it only in the mode "ns2". Test source/test_commander_vote.py (argument: the game's ns2/lua folder).

## Devoured marine

With TEH a marine could stay swallowed with no Onos: an Exo remembers its pilot's body, and one who was swallowed when he got it was given that body back when the Exo was lost. lua/siegex/DevourRescue.lua (`devourRescue`) prevents that, makes any marine swallowed by nobody for a second (his Onos died, for one) a marine again, and takes away a stomach view left as a weapon. Test source/test_devour_rescue.py (argument: TEH's lua folder).

The bot commander drops no medpack and no Area Heal for a marine inside an Onos (lua/siegex/DevourNoMed.lua). Everything else is TEH's: what a person drops, or a drop meant for a marine beside the Onos, may heal him too.

A server chooses with `"devour": { "mode": "random", "axeChance": 0.33, "axeDamage": 75, "axeSelfDamage": 15 }` in SiegeX.json. Mode `normal` (`devourAxe = false` in lua/sg_Config.lua) leaves TEH's own view, sounds and kill icon. Mode `axe` is described below. Mode `random` picks one of the two for every marine swallowed, the axe with the chance `axeChance` (0 to 1, default 0.33). It is the default. The mode travels to the clients with the weapon (`sxNormal`), so each marine keeps the one he was swallowed with. The damage is the axe's; without the axe a blow does TEH's own (`kDevourPunchDamage`, 30 at present). `axeSelfDamage` is the health each axe blow costs the marine himself (0 to 1000, default 15; TEH's own is 5 and stays so without the axe).

With TEH mounted and mode `axe`, a marine swallowed by an Onos stands in a closed stomach he can look round in, with his own NS2 arms (his skin) and axe. Attack swings, slashes and slams the axe in turn, alt-attack slams it two-handed; all are NS2's own axe animations. Cuts open where he looks, the wall flinches, and the acid rises as he is digested. TEH's stomach view model still runs unseen and deals every blow, so strike rate and the health it costs him (5) stay TEH's. A blow does 75 damage to the Onos (`devourDamage` in lua/sg_Config.lua; TEH's own is 30), plus 10% per weapons upgrade level. TEH's bots hold attack, so they chop too. He hears TEH's gulp as he goes down and its stomach sound for as long as he is inside, a little louder as he is digested (both from TEH's sound/Devour.fev).

`lua/siegex/DevourAxe.lua` draws it all, for the marine himself only. `lua/siegex/DevourWatch.lua` passes TEH's sound geometry switch on once instead of with every frame, and leaves out hit effects at broken positions; test source/test_devour_watch.py. `source/models/make_stomach.py` makes the chamber, the acid and their textures. `source/models/make_devour_timing.py` makes the unseen view model from TEH's. In a .surface_shader the engine draws nothing, without a message in the editor log, if the code calls `frac` or declares several values in one statement (`float a = 0, b = 0;`).

## Optional Grav Grenade

The SiegeX++ marine grenade is staged for TEH integration. The switch
`enableGravGrenade` in `output/lua/siegex/Packs.lua` defaults to false.
With it off, SiegeX registers no grenade IDs, classes, messages or movement fields.
Enabling it on all peers registers the `gravgrenade` weapon and
`gravgrenadeprojectile` projectile. TEH would still need to grant the weapon.
There is no purchase, research, pickup or loadout hook. Leave the switch off if
TEH provides its own implementation.

## Ninja Cloak

Place siegeninjacloakdrop at each spawn. Use it with an empty slot 4 as a marine. Select slot 4 and press primary attack to cloak for up to 30 seconds. Attacking, taking damage, enemy contact or switching it off starts a 15-second recharge. The map pickup refills after 60 seconds or on round reset. The carried device can be dropped like a weapon. No purchase, beacon or parasite changes. Alien bots forget a cloaked marine until they hear him (CloakBotBlind.lua). Whips and Hydras leave him alone while he moves at 2.8 m/s or less, which includes walking crouched (CloakTargets.lua).

`"ninjaCloak": { "duration": 30, "recharge": 15, "touchRange": 1.7, "limitWeapons": true }` in SiegeX.json, for all maps or in a map's entry, sets how it works, in use at once (`SiegeNinjaSetting(name)` in lua/siegex/Cloak.lua; clients get the two times on the game info entity). With limitWeapons, on by default, whoever carries the device has only a starting weapon (rifle, TEH's Submachine Gun and Light Machine Gun), pistol or revolver, axe or knife, welder and hand grenades. The rest is put down when he takes it, twice a second after that, and he can buy or pick up nothing else but a Jetpack. Not in pre-combat. A marine who goes into pre-combat with the device gets it back with his other gear, and its recharge goes on. Test: source/test_cloak_settings.py.

Front, siege and sudden death have a voice line; both siege doors share one. `announcer` in SiegeX.json (in use at once) picks the set: `voice1` (the voice of SiegeX++'s recordings, lowered, with the echo and tone measured on the classic lines; source/soundsrc/make_announcer_voice.py), `voice2` (default: a British voice with the same echo and tone, made with Kokoro) `classic` (SiegePlusPlus's siegeroom lines, 13 dB louder) or `custom` (the lines another mod gives with `SiegeXSetAnnouncer{ front=, siege=, siege2=, sudden=, frontSoon=, siegeSoon=, siege2Soon=, suddenSoon= }`, MANUAL.txt section 12; voice2 where none is given). SiegeX's own are in sound/sgx_doors.fev, built by source/soundsrc/make_door_bank.py. The choice goes to the clients with every SiegeMessage. Countdown warnings are text only, unless a custom set has sounds for them. Test: source/test_announcer.py.

The Drone Carrier from SiegeX++ is in lua/siegex/carrier. An admin puts one down for the round with `!sxspawn drone`. It is not in the Robotics Factory. MANUAL.txt, section 10, describes how another mod can integrate it there; carrier/Factory.lua, FactoryTree.lua and Bot.lua are for that and are not loaded. A drone notes where it has flown and goes home the same way, with short cuts where it has a clear view; only when a door has shut behind it is it put back on its pad. Drones are stopped by every door and breakable cover, and what a pilot's client sends is checked on the server. `python source/models/paint_drone_carrier.py output/models/siege` lays out and paints the textures of the ship and its drones (shapes unchanged). Its motor sounds are made by source/soundsrc/make_drone_sounds.py, which writes them into sound/siege345; how loud they are is droneFlyVolume and droneTakeoffVolume in carrier/Settings.lua.

The dragon Lerk from SiegeX++ is in lua/siegex/dragon and is not active: nothing loads it. MANUAL.txt, section 11, describes how another mod can integrate it. Run source/test_dragon_lerk.py after a change.

## Placeable map mechanics

The complete editor_setup.xml in the SiegeX output folder includes the NS2 classes and SiegeX additions. In NS2Editor mount SiegeX through File > Mod folders, remove competing siege definitions and reopen the level. For Spark Editor use the SiegeX mod configuration with its output folder mounted above NS2. Leave the base game's files unchanged.

Select ns2_gamerules to edit times in seconds from round start. Place ns2siege_funcdoor entities and choose their Door Type. Multiple doors can share each time.

| Field | Editor default (seconds) | Door Type |
| --- | ---: | --- |
| FrontDoorTime | 300 | Front door |
| SiegeDoorTime | 900 | Siege door |
| SiegeDoor2Time | 0 | Second siege door |
| SuddenDeathTime | 1200 | Sudden death |

`RelevancyDistance` on ns2_gamerules sets how far away players still receive other players and structures, in metres, from 40 to 100. Maps without it use the game's 40. `relevancyDistance` in SiegeX.json, for all maps or one, goes before it.

Siege rooms are known by name (`siegeRoomNames`), except a room the aliens have a tech point in (allowed team 2): `SiegeXIsSiegeRoomName(name)` in siegex/SiegeRooms.lua, server and client. `siegeRooms` in a map's entry of SiegeX.json (`siegeRoomMaps`, network field `SiegeRooms`) lists them by whole name instead, `siegeRooms2` (`siegeRoom2Maps`, `SiegeXIsSecondSiegeRoomName`) those behind the second siege doors. ARC range: `arcRangeOutsideSiege` while an ARC stands outside the siege rooms, `arcRangeInsideSiege` while it stands in one (SiegeX.json for all maps or one, siegex/ArcRange.lua). A map brings its own with `ArcRangeOutsideSiege` and `ArcRangeInsideSiege` on ns2_gamerules, after its entry in SiegeX.json and before the values for all maps: sg_siege2k4 13 m outside, sg_geeksiege_v332 20 m outside and 15 m in the siege rooms. SiegeX has 22 m in the siege rooms of sg_bumrush built in (`arcRangeMaps`, `arcRangeInsideMaps` in sg_Config.lua). `arcRangeRooms` in a map's entry (or in sg_Config.lua, `{ [map] = { ["Room"] = 13 } }`) gives single rooms a range by location name; it comes before all of these. Clients get it as `ArcRangeRooms`. Clients get the number through the game info entity (`ArcRangeOutside`, `ArcRangeInside`), for the commander's circle. `SiegeXArcReach(point)` tells how far an ARC at a point reaches; use it instead of `ARC.kFireRange` for a spot. `SiegeXArcReachIn(name)` does so for a room, `SiegeXArcSiegeReach()` is the reach in the siege rooms without a range of their own. Test: source/test_arc_range.py.

Set SiegeDoor2Time above zero to enable the second siege group. It opens no earlier than SiegeDoorTime. For example, 720 and 900 schedule the two siege groups at 12 and 15 minutes when the front is set to 240. TEH adjusts later times if it shortens the front timer. Maps without a second siege group can leave SiegeDoor2Time at zero.

* ns2siege_water works immediately as ordinary water. Resize like a location box, with the origin at bottom centre. Use yaw only. Action defaults to None. Drain starts full and lowers to Target height. Fill starts empty and raises to Target height. Drain then refill starts full, lowers, waits and returns to full. Heights are metres above the floor, limited to the box. Zero means empty when draining or full when filling. Travel takes 4 seconds each way and the default hold is 25 seconds. One-way actions reset next round.
* Drain time and Fill time override Default movement time independently. Zero inherits the default. Each movement can last 0.1 to 120 seconds. Drain then refill also uses Seconds before refill (0 to 600).
* Drain and fill have independent FMOD event fields. Use a looping event for continuous playback. A one-shot plays once. Each sound follows the water surface and stops when its movement ends. Set Action volume (0 to 100%, default 50%) or mute either action separately. These controls leave swimmer and impact sounds alone. Custom banks must be mounted on both server and client.
* Each pool also controls swim, rise and dive speeds (0.1 to 30 m/s), air supply, drowning damage, surface visibility, tint opacity and underwater muffling. Set damage to zero for safe water with no air timer.
* Surface material replaces the olive sump surface of one pool with any .material. It is stretched over the pool and moves with the water. Underwater tint colour sets the screen colour for swimmers. Splash and bubble colour picks the olive, blue or clear set of effects (source/make_water_colours.py makes them). Each of the six effects (entry splash, surfacing, wake, bubbles of others, own bubbles, bullet splash) can also be any .cinematic of the map mod's own. The easy way: copy the files from cinematics/siegex_water into your mod under another folder, change them in the editor and choose them on the pool. For a surface of your own, turn off Show water surface.
* Damage structures (off by default) wears down marine structures, MACs, ARCs and empty exosuits standing in the water during a round, by Structure damage per second (default 10, armor takes its usual share). Power nodes and blueprints are left alone.
* Skulks swim 30% faster than the pool's swim speed. A drowning Onos, Fade or Vokex loses at least a tenth of its maximum health per second, unless drowning damage is zero. A Prowler's grapple pulls in water.
* Lerks keep flapping, gliding and diving in water, at three quarters of their travel speed, and float up to the surface when they do neither. The pool's swim, rise and dive speeds do not apply to them.
* Players in the ready room can swim too. They have no air timer, do not drown and cannot use water switches.
* To trigger an action, set a matching Emit message and Listen message, match channels and put the receiver origin within the emitter radius. ns2siege_water_switch defaults to water on channel 0. Face its local -Z side toward players. A stock button_emitter works too. Give separate pools distinct messages for independent operation.
* ns2siege_button emits a signal when pressed. Activation team defaults to All teams. Choose Marines only or Aliens only to restrict the Use prompt and activation. Face local -Z toward players and set Target message to match a listener. Leave blank to disable. Set HUD label, channel and radius as needed. One press sends one signal. Its busy model and HUD follow its own cooldown (1 second by default), or stay activated until reset with Once per round. Use water for a configured ns2siege_water, a start message for ns2siege_timer, or a custom Lua listener message. For a countdown tied to the actual pool cycle, use ns2siege_water_switch.
* ns2siege_button is silent by default. Place a sound_effect within its Emit radius and select an FMOD event. Match Play on message to the button's Target message and Listen channel to Emit channel. For example, use water on channel 0 for both the pool and a nearby sound_effect. Each matching sound plays at its own position.
* ns2siege_weldable emits after 180 cumulative weld seconds by default. Target message starts blank. Set it to water for a pool, or any other listener message. A custom Lua entity can use SignalListenerMixin and RegisterSignalListener to handle the message on the server. All matching listeners within the emit radius receive it. Turn off Once per round to rearm after the cooldown. For immediate early siege, match the target message and channel to Open siege on message and Early siege listen channel on ns2_gamerules. Place a timer in between for a delay.
* Place ns2siege_crouchspot over a passage too low to stand in, from wall to wall and about 2 m deep. Marine, Fade and Vokex bots duck in it, Exo and Onos bots go round or stop before it (`goAround`). Players are not affected. Server only, `botCrouchSpots` in lua/sg_Config.lua, siegex/field/CrouchSpots.lua. Test: source/test_crouch_spots.py (argument: the TEH folder; with a level file and the folder of level.py also on sg_isolation's real floor).
* Place ns2siege_breakable for vents, hatches, walls or custom breakables.
* Place ns2siege_breakabledoor for a sliding door one team uses and the other breaks, with its own times to shut, open and take damage, and signals.

SiegeX supplies its own models, materials, cinematics and sound banks. Place the entities directly on any siege map. No separate map asset pack is required. Avoid overlapping water volumes from different implementations. Keep existing map-specific scripting only where the level needs it.

### Door cleanup volumes

Place ns2siege_funcmaid across the area to protect. Active until selects the front, first siege or second siege opening. The second siege option stays inactive when SiegeDoor2Time is zero or absent. During the selected period the volume removes newly placed cysts, contamination, tunnel entrances and drifter eggs. Blocks infestation also prevents infestation inside the volume.

Kill on message (default maid_kill) operates independently of the door timer. It kills eligible live entities with origins inside the volume, including players on either team. Weapons and power nodes are excluded. With TEH, a Prowler gets the kill for a marine it reeled in within the last 5 seconds, as with a death trigger. Test: source/test_maid_credit.py (argument: TEH's lua folder).

### Signal timer

Place ns2siege_timer inside the source emitter's radius. Match Start message and Listen channel to the source. Set Target message, Emit channel and Emit radius for the destination. A blank target disables the timer. The timer runs only during a live round and resets each round.

* Initial delay controls the first send. Set Repeat interval to zero for one send per start, or enter the time between sends. Total sends per start includes the first send. Zero allows unlimited repeats. Missed repeats are skipped.
* Start at round start runs the timer automatically. A new start while running is ignored unless Restart while running is enabled. A separate Stop message on the listen channel cancels the countdown. Avoid wiring timers in a cycle.
* For a five-second early opening, have the weldable send start_siege_timer to the timer. Set Initial delay to 5 and Target message to open_siege. Set Open siege on message on ns2_gamerules to open_siege. Use channel 0 throughout. The timer's radius must reach ns2_gamerules. Later openings and sudden death move earlier by the same amount. The normal siege schedule still applies if it opens first.

### Water audio

Each ns2siege_water can use different audio. Leave all audio paths blank to keep SiegeX defaults. An individual FMOD event takes priority over a bank. Unmatched categories fall back to their bundled sounds.

1. Mount the custom .fev, its sample banks and its matching .soundinfo file on the server and clients. Enter a path such as sound/my_water.fev in Sound bank.
2. For one category, choose it in Use sound bank for. All events in the bank become alternatives for that category. Event names can be arbitrary.
3. For a mixed bank, choose Automatic by event name. Use category folders or numbered events, for example /plunge/large, /water/plunge_01 and /water/plunge_02. Only matching events are used. The picker avoids immediate repeats when there are multiple choices.

| Editor sound | Category |
|---|---|
| Entry splash | plunge |
| Surfacing | surface |
| Surface stroke | stroke_abovewater |
| Underwater stroke | stroke_underwater |
| Bubbles | bubbles |
| Low air warning | air_low |
| Underwater ambience | submerged |
| Projectile splash | impact |
| Drain | drain |
| Fill | fill |

Use looping events for underwater ambience. Use one-shots for splashes, strokes, breathing bubbles, impacts and the low-air warning. Each client selects its own variations. Mute drain, Mute fill and Action volume affect only water movement.

## Ninja Cloak in an armory

SiegeX does not sell the Ninja Cloak. It only lies on maps. The pictures for an armory are there in case Siege2.0-TEH wants to sell it: `ui/buymenu_marine/NinjaCloak_Button.dds` (882 x 114, plain and lit) and `NinjaCloak_Bigicon.dds` (660 x 334), made by `source/models/make_ninja_menu.py`. They fit TEH's own extra-button code in `lua/MotionTracker/GUIMarineBuyMenu.lua`, with an entry like its BI9's:

```lua
local kTechIdInfo = debug.getupvaluex(GUIMarineBuyMenu._GetButtonPixelCoordinatesForTechID, "kTechIdInfo")
kTechIdInfo[kTechId.NinjaCloak] =
{
    ButtonTextureIndex = 0,
    BigPictureIndex = 0,
    Description = "Attack to cloak for thirty seconds. Attacking, being hit or being touched by an alien ends it.",
    ButtonPath = PrecacheAsset("ui/buymenu_marine/NinjaCloak_Button.dds"),
    ButtonPixelWidth = 882,
    ButtonPixelHeight = 114,
    BigInfoPath = PrecacheAsset("ui/buymenu_marine/NinjaCloak_Bigicon.dds"),
    BigInfoWidth = 660,
    BigInfoHeight = 334,
    techItem = kTechId.NinjaCloak,
    itemType = "Utility"
}
```

This is only the menu entry. Selling it also needs a price, a buy node in the tech tree and the purchase itself, on TEH's side. `kTechId.NinjaCloak` exists only while SiegeX is loaded, so check with `rawget(kTechId, "NinjaCloak")` first.

## Corrections to published maps

lua/siegex/MapFixes.lua changes single entities of a named map while it loads, only if the entity still is as published, and logs `[siegex] Map fix: ...`. So far: sg_bumrush, whose Siege location ended short of its power node, so the node powered nothing in the room. Test: source/test_map_fixes.py <sg_bumrush.level>.

`mapSuddenDeathTime` in lua/sg_Config.lua gives a map its own sudden death, in seconds of the round as played, whatever the map and TEH make of it. So far: sg_froyo 1200. Test: source/test_map_times.py <TEH folder>.

## Errors in play

Doors open one by one, each protected, so one that fails does not keep the others shut. It is tried again once a second and after ten tries put in its open place. Marine bot walking, MAC paths, the front guard, the cloak's bot blindness and the ARC code switch themselves off after an error and are back in the next round (`SiegeXLifetime.round`, counted in ResetGame). Each writes a line to the server log. The arena's search for space reads the level file once the map has loaded. Test: source/test_round_recovery.py.

## Sudden death rules

Once sudden death starts nobody can place a Hive or Command Station (`commandStructureRules`), and finished Hives and Command Stations do not heal and cannot be welded (`suddenDeathNoRepair`). It holds for commanders, Gorges (Origin Form too), Combat Engineers and bots. One placed before sudden death can still be finished and gets its health. Eggs follow TEH's rules: the commander may spawn them, Gorges may not drop them. Code: sg_TechData.lua, sg_SuddenDeath.lua, sg_CommandStructure.lua, sg_CommandStation.lua, siegex/SuddenDeathDrops.lua. Test: source/test_sudden_death.py.

## Settings for server operators

A map without an `alienFront` gets one from alien/AutoFront.lua: worked out while the front doors are shut, by the door on the shortest way from the hives to the marines. `botAlienAutoFront` in sg_Config.lua. Test: source/test_auto_front.py.

SiegeX keeps its files in the folder `siegex` inside the server's config folder. It reads `siegex/SiegeX.json` there at every map change, and copies `output/SiegeX.default.json` there if it does not exist. An existing file is only written by an admin's `!sxset` and `!sxspawn` (sh_siegex_set, sh_siegex_spawn, Shine only, sx_set in the server console; lua/siegex/AdminSet.lua, AdminSpawn.lua). `!sxset bots.arcs 5` checks the value, writes it and reloads. It takes its names and limits from ServerConfig.lua, so a new setting there needs nothing more. `!sxset map.arcRangeRooms Marine Hall 13` (or `default`, or `here` for the room he stands in) sets one room's ARC range; the last word is the range, the rest the room, which is checked against the map and written as the map spells it. With Shine's chatbox the names are suggested while typing (AutoCompletions of the command). Test: source/test_admin_set.py (arguments: the game's core/lua folder, Shine's lua/shine folder). `!sxspawn cloak` or `pack` puts one where he stands for the running round, with `save` also into the file for this map, and `remove` takes the nearest one away. It keeps every other value, checks the new text before it writes and leaves the old file in `siegex/SiegeX.backup.json`. The default holds the Ninja Cloak of sg_geeksiege_v332, which is no longer in the map, and an extra marine position each on sg_descent, sg_supersiege9001 and sg_undermine. output/MANUAL.txt ships with the mod and explains every setting: pre-combat (on/off, places, AFK, protection, arenas to skip), the starting Shield Generator, devour mode and damage, bot numbers and log level, door times for all maps (`times`), and per map the door times and bot positions (`marineFront`, `alienFront`, `arcSpot`, `arcRoute`).

lua/siegex/ServerConfig.lua reads the file at the end of sg_Config.lua and writes the values over `kSiegeConfig`, so all other code just reads its setting. It loads on the server only: a setting that clients read too (door looks, command structure distance) must not be added there without sending it to them. A position from the file needs no room name; the room it lies in counts, and it is put on the floor at the first server tick. lua/siegex/ServerTimes.lua applies the door times after TEH's shift; they win over `mapSuddenDeathTime`. `sx_reload` (server console), or `sh_siegex_reload` / `!sxreload` for Shine admins, reads the file again. Settings in the `live` list of ServerConfig.lua change at once, the others in `C.nextRound`, called by ResetGame. Code that copies one of these settings when it loads would miss a reload, so read it from `kSiegeConfig` when it is used. A new setting needs a line in ServerConfig.lua, its example and MANUAL.txt. Section 8 of the manual lists the per-map values built into sg_Config.lua: run source/make_manual_values.py after changing one.

Tests: source/test_server_config.py (argument: the game's core/lua folder) and source/test_map_times.py (argument: the TEH folder).

## Button and weldable models

Choose a Ready model on ns2siege_button or an Unwelded model on ns2siege_weldable. Scale and the starting model's bounds determine the interaction area. The button faces local -Z. The weld panel stays solid. Keep the same pivot and orientation across states.

* For a static control, choose a custom starting model and leave the other model and graph blank. The bundled button has a built-in busy appearance. Select its ready model in both fields to keep it static.
* For a model swap, set Activated model or Welded model. It appears during cooldown or until round reset for a once-per-round control. An instant button has no cooldown state.
* For animation, choose a compatible Spark .animation_graph for the starting model. A valid graph takes priority over swapping models. Set Animation input to the graph's boolean input name, such as activate. In the graph, transition from idle to the action when the input becomes true and let the clip finish before returning to idle.
* A successful press or the final weld sets the input true for 0.2 seconds by default. Animation pulse controls the input duration independently of clip length. Set it to 0 to hold the input until rearm or round reset. An instant button still pulses for 0.2 seconds. Signals fire immediately without waiting for the clip.

## Breakable models

Place ns2siege_breakable and choose an Intact model. Effective HP of 0 and Breakable by set to Model default use these settings. Either can be overridden independently.

| Model under models/siegex/map_assets/ | Effective HP | Attackers |
| --- | --- | --- |
| vent_grate.model | 2500 | Both teams |
| hatch.model | 10000 | Aliens |
| siege_wall.model | 30000 | Aliens |
| Any custom model from a mounted mod or the game | 2500 | Both teams |

* For a static model leave all Damage model fields empty. For the bundled vent or hatch also disable Use bundled damage stages.
* For staged damage choose up to three replacement models with the same pivot and orientation. Each replaces the previous model at or below its remaining HP percentage. Defaults are 75%, 50% and 25%. A large hit goes directly to the appropriate stage. One or more custom entries replace the entire bundled sequence.
* Scale applies to all stages and the solid box. The box uses the intact bounds or the bundled dimensions. To override it, set all three Collision size components in metres and position Collision centre relative to the model origin before scaling. Minimum thickness is 0.04 m. Leave the opening clear of solid map geometry.
* Set Broken model to show a non-solid remnant at zero HP, such as an empty vent frame. It uses the intact pivot and scale and works with or without intermediate stages. Leave it blank to disappear on destruction. A missing model also falls back to disappearing.
* Both options clear collision and send the optional Emit message on destruction. A round reset restores the intact model, collision and full health.

### Breakable audio

Set Sound bank on ns2siege_breakable to a mounted .fev such as sound/my_grates.fev. Include the matching .soundinfo and sample banks. Use one-shot events. Looping events are skipped.

* Automatic by event name groups damage_01, damage_02 and break_01, break_02. The folders /damage/ and /break/ also accept arbitrary event names.
* Select Damage or Break to use every event in a bank for just that category.
* Damage sound and Break sound can each pin one event, overriding that category's random selection. Leave a field blank for the bank or the original behavior. Vents and hatches have bundled sounds. The siege wall and custom models are silent unless assigned sounds.

The server chooses one variation per hit or destruction so listeners hear the same event.

## Alien field bots

SiegeX helps retreating Skulks, Lerks, Fades and Onos choose a built Crag or Hive. The installed game still chooses when to retreat and how to traverse tunnels. Ground movement includes Onos yielding, sidesteps, ledge checks, multilevel goal selection, vertical stuck recovery and path start correction.

Alien team memory ignores marine targets until 15 seconds before front opens and filters targets inside type 1 cleanup volumes until siege opens. Eligible locked enemy breakables must have maximum health below breakableDoorTargetBelow (default 4500) and have reached their damageFrom moment. ns2siege_breakabledoor has armorHealth: damage its armor takes before its health, whole again each round, not repaired by welding. Build 347 uses its path blocker lookup. TEH uses a short forward trace and its existing attack action when idle. On both, a bot of any lifeform whose target or destination can only be reached through such a shut door goes to the door and strikes it until it is open (field/BreakDoor.lua), also when it already sees a marine behind it; a marine on its own side comes first, and a bot under 65% health does not. Heavy siege walls remain outside this rule. Same-name location queries are combined during alien bot decisions only.

The switches are grouped under botFieldEnabled in lua/sg_Config.lua. Slop Siege is excluded. Add other custom field AI maps to botFieldPlanMaps or set kSiegeMapHasBotLogic on the server. Commander opt-outs are separate. Run source/test_field_bots.py with Python, lupa.luajit21 and the TEH mod directory as an optional argument. The tests use simulated map geometry and entities.

## Alien bot commander

Without TEH, alien/Opening.lua lets half of the alien bots build as Gorges and has them change for an opening attack two minutes before the front doors open (`botAlienOpening`, `botAlienBuilders`, `botAlienAttackLead`; `alien...` under `bots` in SiegeX.json). Starting resources are TEH's own with TEH, and 600 a team and 100 a player without it. `startingResources` in SiegeX.json (team, player, useMap, freeUntilFront; for all maps or one) goes before both, and `playerIncome` (enabled, perTower) sets what a tower gives each player. lua/siegex/StartingResources.lua keeps what is above 200 and fills it in as the team spends. SiegeX adds hive expansion after five harvesters or 90 seconds, cyst chains (resource nodes that lie together share one cyst in their middle, and nothing more is laid while it grows; test: source/test_shared_cysts.py), reserved harvester funds, hive upgrades and chambers. Biomass follows the buttons on each hive, including TEH recovery. The commander supports held ground with Whips and tunnels, keeps paired tunnel ends in different rooms at least 40 metres apart and looks for spots outside siege ARC range.

Alien Res nodes take priority, including nodes past the first ten. Hive purchases respect the reserve unless the last hive is under attack below half health. An uncontested configured front stays active after opening even if the garrison has not arrived.

The scout tracks the marine front. The siege squad starts at the actual opening, including an early weld. It keeps contesting the room until a completed Crag and a working two-ended tunnel are present, and returns if either is lost. The main attack targets a weakened Command Station. Sudden death concentrates the squad on command structures. A hive attacked below half health draws a share of the bots (`botAlienHiveDefenders`, `hiveDefenders` under `bots` in SiegeX.json, a third), nearest first: to the hive when marines are at it, else to the ARCs that reach it. Up to three Gorge bots (`botAlienHiveHealers`) go to a hive under fire from 80 % health down and heal it (alien/HiveHealers.lua, a post hook on GorgeBrain_Data.lua). From the siege doors on Skulk bots and bots that have just died become Gorges until there are two (`botAlienSiegeGorges`, one with three or four bots; alien/SiegeGorges.lua); the siege room squad and at least one attacker go on. Once the siege doors are open the commander attempts Contamination in the siege room when available, a tunnel and a Crag, without waiting for aliens there (`botAlienSiegeRoomAliens` sets how many must be). With every tunnel the team may have in use, a new front or the siege room gets the oldest forward exit SiegeX placed this round (`botAlienFrontTunnelMove`): the new exit is put down first, the entrance by the hive stays, and the exit at the position to fall back to is spared. Exits by a hive are never moved.

The server requires a seated alien commander bot in a live round outside Origin Form. Slop Siege opts out through the map list and its SlopsiegeAlienCommander table. Other maps with their own alien plan can set kSiegeMapHasAlienPlan to true or be added to botAlienPlanMaps in lua/sg_Config.lua. Set botAlienEnabled to false to disable all of its modules or botAlienLog to true for diagnostics.

## Gorge structure requests

With a bot in the hive, a human Gorge can choose Request Structure from the X menu. Keys 1 through 5 request a Harvester, Whip, Crag, Shade or Shift. Key 6 cancels a pending request. Escape closes the menu. Each Gorge can have one request pending for 30 seconds. Stay alive in the same room within 6 metres of the request point and outside tunnels.

Harvesters need a free node within 8 metres of both the request point and the Gorge. The commander prefers existing infestation. On bare ground it tries to cyst to the resource node or the Gorge's request area. It checks the route against closed siege volumes and waits until it can afford the chain and the structure together. The commander lays at most one chain per request, then waits for infestation and rechecks placement within the original 30 seconds. Placed cysts remain if the request expires or is cancelled.

The bot respects tech, cooldowns, supply and funds reserved for Harvesters. One player gets three paid requests in 120 seconds, then a pause of 90 (`gorgeRequestLimit`, `gorgeRequestWindow`, `gorgeRequestCoolOff` in lua/sg_Config.lua), as marines do. If supply runs short, each valid request can trigger recycling of one eligible support structure at least two minutes old. Hive defenses, active fights and structures near players are protected. Set gorgeRequestRecycle to false to disable recycling.

This adaptation of TheDudes Server Files requires gorgeRequests and botAlienEnabled. Human commanders, Origin Form, Slop Siege, pre-combat and maps with their own alien plan keep their usual handling. Server maps can also set kSiegeMapHasAlienRequests, kSiegeMapHasStructureRequests or kSiegeMapHasBotLogic. On ns2_ maps with the original Dudes request plugin installed, that plugin handles the request. Run source/test_gorge_requests.py with Python and lupa.luajit21 for simulated client and bot checks.

## Gorge attack group

Ported from SiegeX++. `gorgeGroup` in SiegeX.json (default true, sx_reload uses it at once) switches it on or off. A Gorge leads the Whips and chambers it put down itself: Whips with TEH (Crags, Shifts and Shades too in Origin Form), or the structures of the Gorge Toys mod. The standard game alone gives a Gorge nothing that walks. What the commander or a structure request placed is not included.

* Both keys are the player's own setting in Options, Mods, SiegeX (lua/siegex/menu, test source/test_group_keys.py): Assignment, G unless changed, and Waypoint, H unless changed.
* Assignment while looking at one within 12 m: into the group or out of it, six at most. Every member has a small ring on the Gorge's screen.
* Assignment elsewhere: lead the group. The Gorge stands still and can be killed. Its movement keys move a ring, the group walks to it and fights when it stands. Neither the ring nor a structure passes a shut door. At most 70 m from the Gorge. The key again lets go, and the group stays.
* Waypoint: attack waypoint where the Gorge stands, or at the ring while it leads. Three at most (`gorgeGroupWaypointMax`, up to 8): one more removes the oldest, and a group that was on its way there goes on to the next. The group attacks marines and their structures within 15 m of it and goes on after 8 seconds with nothing to attack. A target it gets nowhere with for 15 seconds (`gorgeGroupWaypointGiveUp`: no nearer by a metre and no damage done) is left alone; with nothing else there it goes on at once, with other targets after 30 seconds in all without getting anywhere.
* Waypoint held: clear the waypoints, the group stays. Assignment held: clear the group. It also ends when the Gorge dies, evolves or enters pre-combat.

TEH's own rules stay: a Whip off infestation loses a quarter of its health for each hit on a player and 7 % for each on anything else, and chambers lose health off infestation. A working Shield Generator stops the Whips at 12 m. Code: lua/siegex/gorge/Group.lua, GUISiegeXGorgeGroup.lua, settings `gorgeGroup...` in lua/sg_Config.lua. A place with no way to it is asked for once a second, not every tick. Test: source/test_gorge_group.py.

siegex/gorge/WebAim.lua stops a script error of TEH's when a Gorge points a Whip or another team building at a Web. Test: source/test_web_aim.py (argument: the game's core/lua).

## Marine structure requests

In a live round with a bot in the marine chair, choose Request Structure in the X menu. Press 1 for a Resource Tower, 2 for a Phase Gate, 3 for an Armory or 4 for an Observatory. Weapon bindings also work. Escape cancels and the menu closes after eight seconds. A human commander or an empty chair keeps the installed game's regular handling. Practice players and bot requesters bypass the picker.

The commander looks for a free node within 12 metres or tries the marine's position and nearby sites up to six metres away. It checks research and existing buildings within 15 metres. Requested Armories and Phase Gates default to one each per named room, with four Phase Gates maximum across the team. These restrictions apply only to requests.

Requests wait in order for up to 90 seconds. Team resources are reserved for the first request and released before the normal commander purchase. The bot rechecks the requesting marine's current location. Losing the requester, changing commanders, timing out or failing placement releases funds in the current round. After three accepted requests within 120 seconds, that marine waits 90 seconds. Adjust the structureRequest settings in lua/sg_Config.lua.

Slop Siege is excluded. Add other custom maps to structureRequestPlanMaps or set kSiegeMapHasStructureRequests, kSiegeMapHasMarinePlan or kSiegeMapHasBotLogic on the server. To run the simulated tests, use Python with lupa.luajit21 and source/test_structure_requests.py. Optional arguments are the TEH Workshop mod directory and the stock NS2 lua directory.

## Marine bots

Building places: the bot commander builds nothing on stairs and ramps or right at their ends (`botBuildOffStairs`). In the base it also uses corners and dead ends, wherever a building cuts nothing off with 0.9 m to spare round it, takes the most tucked away of a few good places, and keeps every building within reach on foot. It tests the squares of the base's floor itself, from the real floor up: the game's own search finds nothing under a ceiling of about 3.3 m or when the Command Station's origin lies a hair under the floor. It keeps off the pre-combat portal. When no such place is left on the Command Station's floor, it goes on on another floor of the same room that can be walked to, within 17.5 m of the station (`botBuildOtherFloor`); Infantry Portals and Command Stations stay on the station's floor. A search walks the whole floor for at most five places (seven with the other floor), so a full base does not cost a hitch; the first portals and Command Stations are exempt. Human commanders are not affected. `botMarineFactorySpot` gives a map its own place for factories. `botMarineBuildSpots` does the same for the other buildings of the base: a list for each kind, tried in order, `any` for spare places, and `keepClear`, floor on which only Infantry Portals and Command Stations are built (`keepClearOfAll = true`: no portals but the first ones, and no factories either). A place that is taken or would cut something off is passed over, one where the game turns down three orders rests for a minute (asking for a place does not count, only orders), and with all of them used the normal search goes on. Set for sg_supersiege9001 and sg_bumrush. What players ask for is not affected. Tests: source/test_base_spots.py, source/test_build_stairs.py (optional arguments: a level file of sg_isolation and the folder of level.py).

Hives over pits (`botHiveBuild`, siegex/alien/HiveHealers.lua, siegex/field/DrifterBuild.lua): up to two Gorge bots within 40 m build an unbuilt hive first and spray it from up to 5 m of its middle, and a Drifter builds one from up to 4.7 m beside it. The game's own limits, 3.35 m and 3 m, are out of reach where a hive hangs over a pit without pathing floor (sg_cave).

Alien bots leave passages open (`botAlienPassage`, siegex/alien/Passage.lua): a commander or Gorge bot does not put a Crag, Shift, Shade, Whip, upgrade chamber or tunnel entrance where it would cut the floor round it in two, counting what stands there already. In a forward position taken in the attack (siegex/alien/Front.lua) the tunnel comes first.

Siege doors open (siegex/alien/Assault.lua, `botAlienAssault`): the alien fighters go for the siege room (`botAlienSiegeSquad` at least, or the share `botAlienSiegeShare`) or the marines' Command Station. Buildings elsewhere are left alone, marines are fought when they are near, retreating and evolving come first. The bot commander contaminates the siege room and puts a tunnel there without waiting for aliens in it (`botAlienSiegeRoomAliens`), away from the marines seen.

Forward position of the aliens after the front doors (siegex/alien/Front.lua): while the marines' front stands, rooms behind it do not count. Once it is lost and aliens are there it becomes the forward position: contamination, tunnel, Crag and Whips.

Tunnel behind the marines (`botAlienFlank`, `botAlienFlankAfter`, bots.flankTunnel and bots.flankAfter in SiegeX.json, siegex/alien/Flank.lua): when the marines' front has not been pushed back or lost three buildings for two minutes, or neither front has moved for three minutes whatever was lost and put up again, a bot commander contaminates a quiet room nearer to their base than the front, puts a tunnel exit on that infestation and contaminates again until it is grown. A Crag and a Shade follow beside the exit (`botAlienFlankSupport`), and the contamination goes on until the exit is mature and spreads infestation of its own. Quiet goes by what the aliens have seen. The place is 16 m or more from power nodes, resource nodes and known marine buildings (`kHidden`), as the infestation (7.5 m) and the bile of a contamination would show there; without one, the furthest from them. Half of the fighters go through, the others keep to the front. After a failure another room is tried; the tunnel of the aliens' own front is never given up for it.

Alien bots without a way (`botAlienWay`, siegex/field/AlienWay.lua): while the front doors are shut a bot whose goal cannot be reached on foot goes to the commander's forward position, or stays, instead of walking at the wall. An Onos that does not leave a 3 m circle for 5 seconds is led out to a side from where its route is wide enough; after 20 seconds with no marine within 25 m it is put there. The same goes for a Gorge that is stuck, on top of a Veil for instance, unless it is healing or spitting where it stands.

Tunnels of the bot commander at home (siegex/alien/SiegeSafe.lua, siegex/alien/TunnelRooms.lua): a place in the hive room is first put to the game's own building check, as close to a wall it refuses most of them without a word, and between two orders the search goes on. Under a ceiling of 3.3 m or less the game's own search finds no place at all, so SiegeX also looks at the floor itself, square by square beside the harvesters; the bot log says why places were turned down. After 12 seconds without a place it is the resource room. The commander no longer asks for a second end at home beside the first; that end is kept for the forward position. Tests: source/test_alien_tunnels.py.

Blocked builders: a builder without progress is sent to a place round the building from which the use trace meets it (`standFor`), then helped a second's work a second; after 12 s without any such place he builds from up to 3.5 m, only past the marines' own buildings, never through a wall or a door. The first Robotics Factory in base ranks right after the front gate. Test: source/test_build_blocked.py.

The front position of the map being played can be set in the game with `!sxset map.marineFront here` (siegex/AdminSet.lua `setFront`): checked like an extra position, used from the next round. `arcSpot` (with a radius: `here 6`), `arcRoute`, `shieldGenerators`, `siegeRooms` and `siegeRooms2` can be set the same way (`fronts`, `lists`, `roomLists` in siegex/AdminSet.lua); an ARC spot has to have ground in firing range of a standing hive (`spotProblem` in siegex/MarineArcs.lua). `!sxset map.alienFront here` does the same for the aliens, checked by `frontProblem` in siegex/alien/Front.lua (floor, infestation allowed, not on the marines' side while the front doors are shut). Extra positions (`botMarineExtraGates`, `phaseGates` in a map's entry of SiegeX.json, `!sxset map.phaseGates add`): after the front position the bot commander builds a gate, an Armory, a battery and sentries at up to four more places, with the front's own rules (`runExtra` in siegex/MarineBots.lua swaps `spot` and its records for one of them each second). MarineGuard.lua guards one only while the aliens' front (`SiegeXAlienBots.frontPoint`) is within 50 m; one under fire gets up to two bots that hold nothing. Test: source/test_extra_gates.py.

Exos after the front (`botMarineExosAfterFront`, bots.exosAfterFront in SiegeX.json, siegex/ExoAfterFront.lua): marine bots neither buy nor mount an Exo until the front position is built (gate, Armory, wanted portals, battery and sentries, nothing unbuilt within 14 m but a lab), at the latest 10 s before the front doors open, as TEH's instant Exo ends there. Test: source/test_exo_after_front.py.

Labs with TEH (`botMarineFastLabs`, bots.fastLabs in SiegeX.json, siegex/FastLabs.lua): the bot commander orders an Armory at once, the Advanced Armory as soon as it stands, then two Prototype Labs and their Jetpack and Exosuit upgrades, before the rest of TEH's plan. The labs are ordered 60 s and the upgrades started 10 s before `botMarineLabsReady` (bots.labsReady, 150 s), so that Exos, which cannot build, do not come before the front stands. With `botMarineFastLabs` off TEH's order stays, but the Jetpack lab is ready `botMarineJetpacksBefore` (bots.jetpacksBefore, 30 s, false for no limit) before the front doors open at the latest: what is missing is ordered 140 s (Armory), 110 s (Advanced Armory) and 90 s (lab) before that. Until the Advanced Armory is on its way the Armory does no other research (at most the first two minutes), and the Cannon lab waits for the other two. TEH's plan counts how often it thought of a step, not how often it ordered it, and lets the step rest for a minute after eight times, which held the Armory and its upgrade back. Test: source/test_fast_labs.py.

A marine, Onos or Gorge bot stranded on top of a building (a finished power node can lift its builder) steps off to the floor after 2 seconds (`botStepOff`, siegex/field/Sidestep.lua); the ledge guard held him there before. Test: source/test_step_off.py.

Lerk bots in a fight (siegex/field/LerkFight.lua): hit chances (`botLerkBiteAim`, `botLerkSpikeAim`, bots.lerkBite and bots.lerkSpikes in SiegeX.json), the height they stay under (`botLerkFightHeight`, bots.lerkHeight) and the distance kept with a shotgun near (`botLerkShotgunRange`, bots.lerkShotgun). TEH has an older copy of the game's Lerk brain and aim; the defaults are the values of build 347. Without TEH only the aim part does anything, and with the defaults nothing. Test: source/test_lerk_fight.py.

Onos and Lerk bots at a structure stay there and bite it as soon as a blow gets there (`botOnosGore`, `botLerkBite`, siegex/field/AtStructure.lua). The game's Onos ran on against a Command Station and was thrown about as stuck; the Lerk flew past and came again. While its blows reach the Command Station, and 3 s after, siegex/field/PushTarget.lua does not send it on to another building. The bot log tells what came of an Onos's blows: how many landed, how many hit something else (a MAC, a marine) and what they took off the building's health and armour. A MAC or marine in front of the building does not count as out of reach, an Onos does not charge in the last 9 m to a building and brakes and stands when it is there (Sidestep.lua took it for stuck and walked it aside, up onto the Command Station; test_onos_stands.py), and aims beside the middle or down when it stands on a ledge or on top. One that loses reach does not jump for 3 s, and one that strikes from on top of a building is not made to step off. Gorge bots bile marine buildings from 9 to 11 m (`botGorgeBile`, siegex/alien/GorgeBile.lua): TEH's own ask TechTree:GetHasTech(BileBomb), which is never true for a tech unlocked by biomass. Tests: source/test_at_structure.py, source/test_gorge_bile.py.

Shut in: an Exo bot whose raised base is built shut steps off a ledge as other marines do (`botExoDrop`, siegex/field/Walk.lua). An idle bot that sets out for a neighbouring room no way leads to, such as the siege room behind shut doors, goes to the front position, or to another room without one (`botExploreWay`, siegex/field/ExploreWay.lua). Test: source/test_explore_way.py.

Low ledges (`botHopLedge`, siegex/field/Walk.lua): a marine or Exo bot that gets nowhere before a step of 0.4 to 1 m (Exo 1.2 m) his route leads over jumps onto it, an Exo by holding the button for its boosters. Test: source/test_hop_ledge.py.

Arrived bots stand still (`botStandAtGoal`, siegex/field/Walk.lua): marines and Exos within 0.5 m of a goal that stays where it is, or held up behind teammates who stand on it, stop and keep their look. The game's walker stops only within 1 cm and TEH's pushes ask for the same point for ever, so they twitched to and fro. Test: source/test_stand_at_goal.py.

Building: a marine bot whose use key reaches the building he is sent to stands still, looks at a spot of it he can hit and holds the key (`botBuildUse`, siegex/field/BuildUse.lua). TEH and the game leave a gap at small buildings where a bot neither walks nor builds, and a bot with a place to walk to loses sight of the building between two decisions, so he stood there with his weapon out. With the bot log on, a builder who stands at a building for four seconds without progress is named, with what is in the way. A brain that takes the Rifle out while the key is held would leave him without the build tool for good, and nothing grows without it; he then begins to use anew. A builder half a step out of reach behind another marine goes round to a free side, or does something else when there is none. A marine by a linked Phase Gate also takes work at its other end, however far that is on foot. Test: source/test_build_use.py with TEH's own order code.

Walking: marine and Exo bots follow one route on their own floor (`botWalk`, siegex/field/Walk.lua) in place of the game's steering, which takes a marine more above or below his goal than beside it for stuck and sends him off at random with a jump. That threw them off stairs and raised bases and left them "building" from the floor below. Goals beside a ledge or inside a building are moved to the nearest floor on the goal's level, bots keep off ledges and walk straight into a Phase Gate from close by (`botPhaseGateWalkIn`). MACs fly straight to a place near them when nothing is in the way and stay on their own storey otherwise (`botMacPaths`). A MAC starts building from 1.4 m past the edge of the building's hole in the pathing floor, on the building's own floor (`botMacBuild`): the game's 1 m for the Prototype Lab, Observatory and Shield Generator lies inside that hole. The bot commander's buildings go on the floor asked for and leave 2.3 m to walk past on one side (`botBuildRoom`, siegex/BuildRoom.lua). It looks for a Command Station place only where a tech point is free. A marine on foot takes a ladder (the map's `ladder` entities) when no walk leads to his goal; he climbs on the outer side of the ladder's box, clear of a floor that overhangs it, and steps in at the top; a ladder he fails on is left alone for 90 seconds. Exos and Jetpack marines do not. When buildings shut a marine in on a raised floor he steps off the nearest ledge from which his goal can be walked to, and a MAC shut in the same way flies over. Big commander buildings and the starting Shield Generator are not put where they would cut part of the base off; if every place does, the one that cuts off least is taken. A commander bot put on its team from outside (CommNom) gets its brain switched on, which the game does only for its own join. source/sim_cut_off.py runs the sg_supersiege9001 base. The check follows the floor for 45 m and counts what would lose its way out; a place that shuts in more than 25 square metres is refused outright. In the line at a Phase Gate those on the gate's own floor go first, and one who gets no nearer for 6 seconds lets the next one through (`botGateQueue`). Aliens pushing for a Command Station they cannot get up to attack the nearest structure they can reach (`botPushTarget`). source/test_frozen.py runs both on sg_supersiege9001. A building on a narrow strip can shut the pathing floor though there is room to walk past: marines and Exos are taken round it where they fit, and placement keeps such a gap open. Marine bots leave work on another floor that they cannot get up to (`botWorkLevel`). Resource nodes count as the marines' when a marine standing outside the base can walk to them, too. The bot commander builds a Command Station on each free tech point of the base (`botMarineBaseStations`, seconds; after the front gate) and upgrades its stations in the order of `botMarineChairs`. source/test_base_ways.py and source/test_chairs.py check them. `botMarineFactorySpot` gives a map its own place for Robotics Factories, for bases ARCs cannot drive out of (sg_supersiege9001: the lower floor of Marine Start; source/test_factory.py). On every map a factory is put with open floor in front where there is any. At the front the gate, portals, armory, battery and sentries keep `botMarineFrontDoorGap` (14 m) from the front door where there is room, off the marines' way in and out of passages. A `botMarineFrontSpot` entry can have `guns={ x, y, z }`, a place of its own for the battery and sentries; source/sim_front_room.py shows both on sg_supersiege9001. All of it works from the pathing floor, with no per-map settings. source/sim_raised_walk.py, source/sim_raised_places.py and source/sim_ladder.py run it on the floors of sg_siege2k4 and sg_supersiege9001, against the game's own steering (arguments: TEH folder, sg_siege2k4 folder).

With botMarineMAC enabled, a bot commander can buy one instantly completed Robotics Factory on powered ground near the starting chair after an Infantry Portal is operational. The opening requires funds for both the factory and one MAC. Existing factories are reused. MACs use normal production, supply and team resources. The commander trains four MACs in sequence, as supply allows, and replaces losses before siege opens. All four MACs prioritize reachable unfinished structures anywhere on the map. They split between available jobs or help finish the same structure. With no construction available they follow and weld living Exos, spreading out when possible. New construction takes priority over escorting. The opening and MAC assignments respect the same human and map opt-outs as marine construction.

With `botMarineBaseMac` (default true, lua/sg_Config.lua) one MAC stays in the base from two MACs on: it only works within 35 m of the starting tech point, takes the base's buildings before its extractors, escorts nobody and flies home when drawn away. The other MACs go out as before. Only with a bot commander. Test source/test_base_mac.py.

SiegeX adds server-side construction and forward orders to the installed marine AI. The dispatcher sends up to two available bots per structure, one per extractor, including orders for socketed power nodes with consumers. Destroyed power nodes count too: TEH destroys the nodes of random rooms at every reset, and marines (no welder needed) and MACs get a Weld order to repair one as soon as a marine structure in its room needs power. The node beside the front position comes early once the front gate has been placed. After front opens the dispatcher commits at most half the bots, rounded up, to new work. Builders need a route to the work site. After 45 seconds without progress, the dispatcher waits six seconds before reassigning and excludes the failed builders for 30 seconds. Only untouched SiegeX blueprints repeatedly unreachable from base for 90 seconds are candidates for recycling. Existing explicit orders take precedence.

With a bot commander, forward setup starts after 45 seconds. The commander uses the map positions in botMarineFrontSpot or searches near front doors from marine base. It checks base infrastructure, researches Phase Tech, places a pair of gates and a forward armory, then adds a Robotics Factory at base if needed and a battery with up to three sentries at the front. The sentries face the nearest full-size front door that leads into their room; vent covers that open with it are ignored. In a room without a front door they all face the sentry battery. Last comes a Prototype Lab (`botMarineFrontLab`), with TEH once the base has the Jetpack, Exosuit and Cannon labs: every lab sells what the team has unlocked, so it is not upgraded. From `botMarineGuardLead` (60) seconds before the front doors open until the siege doors do, `botMarineGuardShare` (half, rounded up) of the marine bots hold the ground round the front gate (siegex/MarineGuard.lua): they build, heal, buy and fight there and do not chase. TEH otherwise sends every idle marine to the shut door. The others are free. Exos are guards like the rest and shoot from their post at what they see within 40 m (`botMarineGuardExos`). Between the armory and the battery it puts `botMarineFrontPortals` (2) Infantry Portals at the front where the rules allow one away from a Command Station (TEH's do). The game brings marines back at the portal nearest the aliens. While aliens hold the front, marines come back at the other portals, unless a player picked his own spawn point. These purchases use normal team resources and placement rules. Unoccupied ground can be fortified before front opens. After opening, marines must be present and outnumber nearby aliens. The base gate must deploy before the forward gate is bought. Both must be active and linked before forward support purchases. TEH and SiegeX check spending against the next opening purchase. Idle bots rally from 15 seconds before opening through 30 seconds after, then shift to siege when it opens. Sudden death focuses attacks on weakened Hives. Both sides defend command structures under attack below half health.

Six of the original SiegeX++ front positions are unchanged. Undermine, Super Siege 9001, Tachihata, Sorrow Siege, Veil, Cave, Isolation, Geothermal, ATCS, Descent and Froyo use measured floor positions after the server checks the location name, power node and route from marine base. Slop Siege is excluded by default. Other maps can set kSiegeMapHasBotLogic for both commanders, kSiegeMapHasMarinePlan or kSiegeMapHasAlienPlan per team, or use the botMarinePlanMaps and botAlienPlanMaps lists. The dispatcher leaves human commanders in control. If a measured position fails validation the commander searches the front doors instead.

With TEH mounted, SiegeX drops the two ENFixes replacements that hide TEH's current commander brains (see sg_Filehook.lua). TEH's build orders then run for the bot commanders, including Combat Builder. After Mines the Armory keeps Combat Builder first for at most a minute. ARC orders and the MAC queue share one Robotics Factory, one order at a time.

Run source/test_commander_phases.py with Python and lupa.luajit21 to simulate commander transitions. Run source/test_teh_brains.py for the hook order, burning under water and the shared factory. Its optional arguments are the TEH mod directory, the stock ns2/lua directory and core/lua.

The forward gate is placed by a fixed pattern around the front position (closest first, four facings) before random positions are tried, and gets up to botMarineGateBuilders builders ahead of other work.

Resource nodes: with `botMarineNodes` the bot commander puts an extractor on every free node the marines can walk to while the front doors are shut, all at once, and puts lost ones up again when no alien is near and no infestation covers the node (TEH's own extractor orders are refused there too). TEH's own limits (four until minute 3, six until minute 5, one node at a time) then only apply to nodes past the doors. Marines build the base first and the outer nodes after it. MACs can start on them earlier.

Supply: with TEH, the marines get `teamSupplyMarines` (260) and the aliens `teamSupply` (200; TEH's own is 120 for both) plus `teamSupplyPerBase` (40) for every built command station or hive, set in lua/sg_Config.lua and applied by lua/sg_BalanceMisc.lua. `supply` in SiegeX.json sets start and perBase for each team, for all maps or one (lua/siegex/TeamSupply.lua, server only; players get the limit through TeamInfo, whose range lua/siegex/SupplyRange.lua widens to 3000). The bot commander still keeps enough free for the base armory, observatory and gate and for the front gate and armory. At 300 with one base, four MACs, the front gate, armory and sentry battery all fit. The practice shops in the pre-combat arena use no supply.

A bot commander's ARCs follow siegex/MarineArcs.lua, adapted from SiegeX++. On maps listed in `botArcSiegeVia` they first drive through the points given there (sg_geothermal: the Last Stand siege door). The ARC factory upgrade waits until botArcSiegeBuildLead + botArcSiegeFactoryLead seconds before the siege doors open (240 by default) and the first ARC until botArcSiegeBuildLead (120). ARCs wait in base, then drive to the siege room once the siege doors are open, deploy and shell the hive. TEH's own ARC parking by the doors is switched off for bot commanders. Specialised ARC conversions wait until the siege ARCs stand. Set botArcSiege to false for TEH's behaviour. Human commanders and maps with their own marine plan are not affected.

Shut siege and front doors block their whole width on the pathing mesh, for bots and human orders alike. TEH's ObstacleMixin only knows round obstacles, so sg_ObstacleMixin.lua adds the box itself. A slow door (more than `doorSlowSeconds`, 5, to make room) stays on the mesh after its time until a bot can walk through: a rising one until 2.2 m are free under it, a sinking one until 0.4 m are left of it, and a sideways one takes its obstacle along. Timers and messages do not change. 0 switches it off. source/test_slow_doors.py runs the doors of sg_geothermal, sg_atcs and sg_fort_siege_v2.

Bot log: off by default. With `bots.log` 1 or 2 in SiegeX.json (or `botDebug` in lua/sg_Config.lua) the server writes one file per round, `siegex/logs/bots/siegex_bots_<map>_<date>.txt`, under its config folder. It covers the field bots and bot commanders of both teams: purchases, refusals with the reason, build times, deaths, stuck bots, resource towers with the reason every free node is not taken, a snapshot of both teams every 30 seconds, and a summary with time spent per action, places where bots got stuck, server time per part of the bot code, and the 15 slowest moments with time, bot, action, purchases asked for, path queries and place searches. Level 2 adds every change of action, 0 turns it off. Server console commands: `sx_bots` prints both teams now, `sx_botdebug 0|1|2` changes the level, `sx_bot <name>` follows one bot. Players can only use them with cheats or dev mode. Code: siegex/BotDebug.lua, test: source/test_bot_debug.py.

Set botMarineBuild or botMarineFront to false in lua/sg_Config.lua to disable either feature. botMarineFrontDefenses controls the factory, battery and sentries. botMarineLog puts the marine commander's decisions in the server log; it is off by default and SiegeX.json's `bots.log` switches it along.

## Pre-combat

The front-door countdown controls a free practice arena. Set `preCombat` on ns2_gamerules to false to disable it for a map; a server operator can switch it off in SiegeX.json, and `!sxset preCombat.enabled false` ends a running one at once (switched on again it waits for the next round). Choose `practiceLayout` 0 for random each round, or fix one arena from the table below. Random deals every arena once before any returns and never repeats one twice in a row. To leave arenas out of the random pick on a server, list their names under `preCombat.skip` in SiegeX.json (default: `preCombatSkip` in lua/sg_Config.lua). No map edit is required if there is enough space. The server reads the mounted version 10 .level once at load. It searches outside the square minimap footprint but within the bounds of the map's faces, including detached rooms. The arena floor is 62 x 42 metres and needs a clear 68 x 16 x 48 metre box (X, Y, Z), including buffers. If no static site fits, the search tries a 90-degree turn (48 x 16 x 68). If nothing fits beside the overview, it looks for an empty corner inside the overview square, then for empty space at least 15 metres above the level.

To choose the position yourself, add the map to `preCombatSpots` in lua/sg_Config.lua as `{ x, floor y, z, quarter turn }`. A set position is used first. If it touches the level the search takes over and the server log says so. sg_siege007, sg_undermine, de_dust_siege and sg_siegeg4b2s come with measured positions. The search rejects overlapping face boxes and reserves space around entities. At round start it checks moving doors, collision and nearby navigation. The server logs the chosen floor position. If the file cannot be read or no candidate passes, pre-combat stays off. Moving the entry pads cannot create arena space. Geometry bounds are an estimate of playable limits. Verify the chosen site in Spark.

| `practiceLayout` | Arena | Setting |
| ---: | --- | --- |
| 3 | Foundry | Workshops around a molten channel split into three halls, with a deck route above and crawl holes between rooms. The lava kills, with a body and a death effect, and you start again at your end with your equipment. If an opponent hurt you in the last 5 seconds they earn the knockout |
| 4 | Floodworks | A dry core between two canals. Swim under the bulkheads, or use offset doors, galleries and crawl holes. No drowning. Exos and the Onos do not fit the flooded culverts |
| 5 | Greenhouse | Hedge maze in daylight, with low burrows, two raised banks and potting sheds. Hedges block shots, loose leaves do not |
| 6 | Hollow | Crystal warren. Tunnels wind between rocks that stop short of the roof, so climbers and fliers can cross over. Ramps lead to a ring around the central pillar |

Values 1 and 2 belonged to two retired arenas and now give a random one.

SiegeX looks for dry ground toward each team's base from the front doors, then tries near the starting structures. In TEH's Origin Form, which starts without a Hive, the aliens' starting tech point is used. Check the results on each map. Place one ns2siege_combat_teleport per team to specify exact positions. Use flat, unobstructed ground on the correct side of the door. If no pair or no empty room space is found, the round continues without practice.

Stand on your team's pad for three seconds. Walk off to cancel. Only live human field players can enter. The green pad behind your spawn shield, with the word EXIT over it, returns you after 0.75 seconds on it (`preCombatExit` in lua/sg_Config.lua); running over it does not. Step off the entrance before rejoining. Entry closes 40 seconds before front opens, and everyone in the arena sees a large ten-second countdown, over the buy menus too. At 30 seconds everyone returns and both sets of pads disappear.

* It ends 30 seconds before the front doors open: `endBeforeFront` in SiegeX.json (10 to 180) or `preCombatEndBefore` in lua/sg_Config.lua. The last ten seconds are counted down.
* An admin ends it for the running round with !sxendcombat (ten seconds warning) or !sxendcombat now, sx_endcombat in the server console (siegex/AdminEndPrecombat.lua, `P.finish`). No setting changes.
* Places are limited per team and follow its size: a third of the team, bots included, but at least 2 and at most 10 (`preCombatShare`, `preCombatMin` and `preCombatMax` in lua/sg_Config.lua). When a team's places are taken, anyone at or looking at its portal reads "Pre-warmup is full - front door opens in XX seconds". When someone leaves, whoever has stood on the pad longest goes in.
* A player who touches neither keys nor mouse for 30 seconds is taken out and put down beside their pad (on it when there is no safe room), with a large warning for the last 5 seconds. Buying counts as activity, reading a menu does not. Change `preCombatAFK` in lua/sg_Config.lua, or set it to 0 to switch it off.
* Marines start with level 3 weapons and armor. Stand by the Advanced Armory to select weapons or the Prototype Lab to change suit. Select the suit first, since changing it resets weapons. Switch out of an Exo to use handheld weapons.
* At amber spawn press Buy (B by default) for the normal alien evolve menu. Choose a lifeform and up to one upgrade per chamber.
* Gorges can place Hydras, Clogs, Webs, Babbler Eggs and, with TEH, Spore Mines and up to three Whips (slot 5) outside both protected spawns. Arena Whips use no team supply, do not count towards TEH's limit of twelve, take no orders and lose no health by hitting. Test: source/test_arena_gorge.py (argument: the lua folder of TEH's siege pack). Energy and cooldowns apply. Practice structures clear when you evolve or leave.
* With TEH, all grenade launcher rounds, shotgun cartridges and pistol fire modes are open in the arena, whatever the live team has researched.
* Practice purchases and Gorge drops cost no live resources. Team structures, ejection and self-destruct remain disabled.
* Every start gives up to 8 seconds of spawn protection, shown as the nano shield on your body and, in first person, on your own weapon or claws. Nobody can hurt you, and you can't hurt them. It ends at once when you leave your spawn or attack; Leap, Blink and Shadow Step do not count as attacks. After that you can be hurt in your spawn too. You get it on entry, after every knockout and after evolving. Change `preCombatProtection` in lua/sg_Config.lua, or set it to 0 to switch it off.
* You start at the spot farthest from any opponent waiting outside your end.
* Hits look and sound as in the round: hit sound, damage numbers, red crosshair, blood, flinch, the mark showing where a hit came from, and parasites (gone again after a death or on leaving). The game's own DoDamage shows them; only the damage itself goes past its TakeDamage, so nobody dies for real and nothing counts for the round's statistics (`strike` in siegex/precombat/Server.lua). Burning to death in there is for show too.
* An Onos can devour in there (TEH's or SiegeX++'s, the latter at any biomass), always in the axe version whatever `devour.mode` says. The marine chops at the Onos from inside; beaten, it lets him out where it stood. Digested, he waits and starts again like after any other death. Either way he has the weapons he had (siegex/precombat/Devour.lua). Nobody is swallowed who waits, is protected or is in his own end.
* A hurt marine gets a medpack on him below 60% health, or when he asks for one, at most every 15 seconds: `medpackSeconds` in SiegeX.json (5 to 300, 0 for none) or `preCombatMedSeconds` in lua/sg_Config.lua. It costs the team nothing. The bot commander drops nothing for marines in there, and what they call out does not reach the team or its commander. Players in there cannot ask their commander for anything (ammo, structures, orders, mist, drifters) and cannot ping; the marines' medpack key asks the arena. No commander, person or bot, can build, drop, scan or cast anything in the arena, also where SiegeX++ lets him build without walkable ground (`P.near` in siegex/precombat/Shared.lua).
* The marines' armory in there also mends armor, 10 points every 0.8 seconds once the health is full, for a marine who stands at it and looks at it. TEH's armories do that everywhere; in the standard game only this one does (`mends` in siegex/precombat/Server.lua).
* TEH's Prowler can put up its webs in there, as the Gorge can: free, seven at most, not in either spawn end, and gone when it evolves or leaves (`P.mayBuild` in siegex/precombat/Shared.lua).
* A Crag stands at the aliens' end, across from the marines' armory. It heals every alien within 5 m of it (about two Onos wide, `kCragReach` in siegex/precombat/Server.lua), as much and as often as a Crag in the round (every two seconds; Skulk 10, Gorge 15, Lerk 16, Fade 25, Onos 80). It cannot be destroyed, belongs to no team and the bots do not know of it (`SXPracticeCrag` in siegex/precombat/Shared.lua, `nurse` in Server.lua).
* Alone in there? `!sxset preCombat.dummy still` puts a bot of the other team in your half as a target, `attack` also makes it fire or bite (an alien dummy only reaches you close by), `off` takes it away. Also `dummy` in SiegeX.json or `preCombatDummy` in lua/sg_Config.lua; off by default. It needs a living bot on the other team, heals four seconds after the last hit, and goes back to its place in the round when a player of its team comes in or nobody is left (siegex/precombat/Dummy.lua).
* After a Xenocide the Skulk first stays where it blew up for 1.75 of those seconds, its body gone for everybody, seen from behind as after a real death, safe, to look at what it did (`kStay` in siegex/precombat/Server.lua).
* After a death you wait three seconds at your own end, held still and safe from harm, with a large countdown; then you start again with full health and spawn protection. Change it with `respawnSeconds` in SiegeX.json or `preCombatRespawn` in lua/sg_Config.lua, 0 for none. A waiting player is still counted as inside, so when pre-combat ends he returns to the base with everybody else.
* The game's own kill feed shows who killed whom, with the weapon, to the players in the arena only. A fall into the lava shows whoever hurt that player in the last five seconds, otherwise just the name. No real scores or statistics are touched.
* The board on the right lists the ten best by score, one point for each opponent knocked out. A Gorge also scores for its Hydras, Whips, Babblers, nests and spore mines.
* A knockout refills you back at your end. Entering enemy spawn sends you home within the arena.

Test with both teams and verify portal sides, model visibility, movement, return equipment and the final countdown in game before deploying a map. Rebuild the portals and glow atlas with source/precombat/build.py. Foundry, Floodworks, Greenhouse and Hollow come from source/precombat/arenas.py, which writes their meshes, collision, props, lights, effects and materials. Run it, then compile each script in source/precombat/arena_build to output/models/siegex/precombat. These arenas reference stock NS2 textures, props, effects and sounds, so no stock files are shipped.

## Origin and credits

SiegeX is based on SiegeX++, which is based on [CN] Siege++++. The siege game mode
goes back to ns2siege+ by ZycaR.

* ns2siege+ by ZycaR (2016). The original mode: siege doors, cleanup volumes, round
  times and the door timer bar. SiegeX still contains parts of its code.
  https://github.com/ZycaR/NS2_SiegePlus
* SiegePlusPlus by Nin (Workshop 876735654). Continues ns2siege+. A few lines in SiegeX
  match it, so it is probably a step between ns2siege+ and [CN] Siege++++.
  https://github.com/TheRealNin/SiegePlusPlus
* [CN] Siege++++ by T1Mba (Workshop 2974818616). The direct base of SiegeX++.
* SiegeMod by Kyle Abent (2015), from the NS2 CustomEntitesMod by JimWest (2012). The
  breakable door (ns2siege_breakabledoor) is modelled on theirs.
  https://github.com/KyleAbent/ns2siege
* TheDudes Server Files. The Gorge structure requests are adapted from it.
* Natural Selection 2 by Unknown Worlds Entertainment. The game's own code and assets.

Some textures come from ns.wad, the texture file of Natural Selection 1: circuit01, nsgrate2,
the switch faces (nos_switch) and wall_lab6. They are copyright (C) 2014 Unknown Worlds
Entertainment, Inc. and used under the GNU General Public License, version 3. The files, the
changes made to them and their source are listed in output/CREDITS.txt.

The MIT notice of ns2siege+ is in output/CREDITS.txt, which is published with the mod. Keep that file and the headers in the files based on ns2siege+.
