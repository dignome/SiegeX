# Getting started with SiegeX

For server operators: replacing SiegePlusPlus with SiegeX, the basic settings, who may use the admin commands, and a map list. Everything else is in [output/MANUAL.txt](output/MANUAL.txt).

## 1. Replace SiegePlusPlus

1. Stop the server and make a copy of its config folder, the one with `MapCycle.json`.
2. Take SiegePlusPlus out everywhere and put SiegeX in its place. Look in `MapCycle.json`, both in the list at the top and in the entries of single maps, and in the server's start command (`-mods`). An ID can be written either way:

   | Mod | Workshop number | Mod ID |
   |---|---|---|
   | SiegePlusPlus, remove | 876735654 | 3441eca6 |
   | **SiegeX, add** | 3861831829 | e62ee095 |

   Never run SiegePlusPlus and SiegeX together.
3. Replace the two map mod ID's that do not work with SiegeX as they are, sg_fort_siege_v2 and sg_isolation. See Maps below.
4. Start the server. The first start makes `siegex/SiegeX.json` in the config folder, and the server log says `[siegex] SiegeX.json: created`.

Section 5 has a complete `MapCycle.json` to start from. Keep your other mods, such as Shine, in the list at the top. Players download the mods when they join.

### Maps

**Two published map mods are known not to work with SiegeX** in their older versions. Replace their IDs with those of the republished versions, which are compatible. The map names stay the same:

| Map | Take out | Put in | What changed |
|---|---|---|---|
| sg_fort_siege_v2 | 3814472064 / e35c3980 | **3850688575 / e584d83f** | Water effects from SiegeX added, dependency on SiegePlusPlus removed |
| sg_isolation | 1704642197 / 659ac695 | **3863389094 / e646a3a6** | One invalid map entity removed, dependency on SiegePlusPlus removed |

Never load the old and the new version of a map together.

These work with SiegeX as they are:

| Map | Workshop number | Mod ID |
|---|---|---|
| sg_slopsiege007 | 3804742166 | e2c7c216 |
| sg_tachihata | 1101004284 | 419ffdfc |
| sg_supersiege9001 | 1306233922 | 4ddb8c42 |
| sg_sorrow_siege | 974547082 | 3a16688a |
| sg_cave | 1099636271 | 418b1e2f |

More maps that are known to work with SiegeX:

| Map | Workshop number | Mod ID |
|---|---|---|
| sg_geeksiege_v332 * | 3861714826 | e62d178a |
| sg_siege2k4 * | 3853692583 | e5b2aea7 |
| sg_trimsiege | 3854681789 | e5c1c6bd |
| sg_geothermal | 3851355471 | e58f054f |
| sg_atcs | 1214454333 | 48631a3d |
| sg_bumrush | 1256699296 | 4ae7b5a0 |
| sg_undermine | 1333025529 | 4f745af9 |
| sg_veil | 1240189097 | 49ebc8a9 |
| sg_descent | 3850966536 | e5891608 |
| sg_froyo | 1280405580 | 4c51704c |
| sg_siege007 | 971111115 | 39e1facb |

\* New maps, converted from the first Natural Selection to NS2. They use features of SiegeX.

### Starting resources

SiegeX does not use the amounts a map sets for SiegePlusPlus unless you ask for it with `"startingResources": { "useMap": true }`.

## 2. Basic settings in SiegeX.json

This file is created when you first run the SiegeX mod.  Only parameters you want to adjust should be added to the config, defaults should be mostly sane.

The file is `siegex/SiegeX.json` in the config folder. Put in only what you want to change. What you leave out keeps SiegeX's default. Nothing under `"example"` in the new file is used: copy settings out of it to the top level.

```json
{
  "times": { "front": 4, "siege": 18, "suddenDeath": 25 },
  "startingResources": { "team": 400, "player": 50 },
  "preCombat": { "enabled": true, "maxPlayers": 8 },
  "startingShieldGenerator": true,
  "shieldGeneratorRange": 12,
  "commanderReturn": { "enabled": true, "seconds": 30 },
  "announcer": "voice2",
  "bots": { "arcs": 4 },
  "maps": {
    "sg_froyo": { "siege": 15, "suddenDeath": 20 }
  }
}
```

| Setting | What it does |
|---|---|
| `times` | When the doors open and sudden death starts, in minutes, on every map. Left out: each map's own times |
| `startingResources` | What each team and each player starts with |
| `preCombat` | The practice arena before the front doors open: on or off, and places per team |
| `startingShieldGenerator` | A finished Shield Generator in the marine base each round |
| `shieldGeneratorRange` | How far it reaches, 3 to 40 metres |
| `commanderReturn` | A bot takes an empty commander's chair after so many seconds |
| `announcer` | `voice2` (British), `voice1` (American), `classic` or `custom` |
| `bots` | How the bots play. `arcs`: how many ARCs the bot commander gets ready, 1 to 6 |
| `maps` | Settings for one map. They go before the general ones |

The file is read at every map change, or at once with `sx_reload` in the server console. A mistake is ignored, and the server log says which. If the whole file has no effect, look for a missing or extra comma.

## 3. Who may use the commands: Shine groups

The chat commands need Shine Administration. Groups and players are in `shine/UserConfig.json` in the config folder. SiegeX has four permissions:

| Permission | Chat command | What it allows |
|---|---|---|
| `sh_siegex_set` | `!sxset` | Show and change settings. Writes to SiegeX.json |
| `sh_siegex_spawn` | `!sxspawn` | Place items on the map. With `save` it writes to SiegeX.json |
| `sh_siegex_reload` | `!sxreload` | Read SiegeX.json again |
| `sh_siegex_endcombat` | `!sxendcombat` | End pre-combat for this round |

This is an example, not a whole file. Add the lines to the groups you have:

```json
{
  "Groups": {
    "SuperAdmin": { "IsBlacklist": true, "Commands": [], "Immunity": 100 },
    "Admin": {
      "IsBlacklist": false,
      "Commands": [ "sh_kick", "sh_ban", "sh_siegex_set", "sh_siegex_spawn", "sh_siegex_reload", "sh_siegex_endcombat" ],
      "Immunity": 50
    },
    "Mod": {
      "IsBlacklist": false,
      "Commands": [ "sh_kick", "sh_siegex_endcombat" ],
      "Immunity": 10
    }
  },
  "Users": {
    "12345678": { "Group": "SuperAdmin" },
    "23456789": { "Group": "Admin" }
  }
}
```

* `"IsBlacklist": false`: the group may use only what is in `Commands`. Add the SiegeX permissions here.
* `"IsBlacklist": true`: the group may use everything except what is in `Commands`. Such a group can use SiegeX's commands already.
* The number under `Users` is the player's NS2 ID, not the long 17-digit Steam number. `STEAM_0:X:Y` and `[U:1:N]` work too.
* Give `sh_siegex_set` and `sh_siegex_spawn` only to people you trust with the server's settings.

Then type `sh_reloadusers` in the server console, or change the map.

**Coming from SiegePlusPlus:** Shine can keep separate settings for each game mode. If you have `shine/BaseConfig_siege++.json` or a folder `shine/plugins/siege++`, SiegeX does not read them. Copy them to `shine/BaseConfig_siegex.json` and `shine/plugins/siegex`. If you have neither, there is nothing to do. `UserConfig.json` is the same for all game modes.

## 4. Commands in the game

Type these in chat. The answer comes back to you there.

| Command | What it does |
|---|---|
| `!sxset` | List what can be set |
| `!sxset bots` | Show a group of settings and their values |
| `!sxset bots.arcs 5` | Change a setting |
| `!sxset bots.arcs default` | Go back to SiegeX's default |
| `!sxset times.siege 18` | Siege doors at 18:00 on all maps |
| `!sxset map.siege 20` | Siege doors at 20:00 on this map only |
| `!sxset shieldGeneratorRange 15` | Shield Generator range on all maps |
| `!sxset map.marineFront here` | The marine bots build their front where you stand |
| `!sxset map.phaseGates add` | An extra marine bot position where you stand |
| `!sxset preCombat.enabled false` | Turn pre-combat off |
| `!sxset preCombat.dummy still` | Put a bot in pre-combat as a target while you are in there alone. `attack`: it also fights back. `off`: none |
| `!sxendcombat` | End pre-combat for this round, with ten seconds of warning. `!sxendcombat now`: at once |
| `!sxspawn cloak` | A Ninja Cloak where you stand, for this round |
| `!sxspawn pack save` | A jump pack that stays on this map |
| `!sxspawn remove` | Take away the nearest placed item |
| `!sxreload` | Read SiegeX.json again after changing it by hand |

`!sxset` saves the change to SiegeX.json. Some settings count at once, others from the next round, such as door times and starting resources, and the answer says which. All commands are in sections 4 and 5 of the manual.

In the server console, without Shine: `sx_set bots.arcs 5`, `sx_reload` and `sx_endcombat`.

## 5. Example MapCycle.json with maps that work

This is a server with SiegeX and Siege2.0-TEH, and the 18 siege maps known to work with SiegeX. The two files below do the same: use one of them, or copy the lines you want into your own.

The `mods` list at the top is loaded on every map (example is for TEH server operator):

| Mod | Workshop number | Mod ID |
|---|---|---|
| NSL badges | 2899635443 | acd4ecf3 |
| Siege2.0-TEH | 3829798851 | e44617c3 |
| Shine Administration with extra plugins, for TEH servers | 3737055618 | debef182 |
| Roll the dice for TEH, a Shine plugin | 3799270735 | e274454f |
| **SiegeX** | 3861831829 | e62ee095 |

Without Siege2.0-TEH you need only SiegeX, and Shine for the chat commands: `[ 3861831829, 117887554 ]`, or `[ "e62ee095", "706d242" ]`.

With Workshop numbers. They have no quotes:

```json
{
  "mods": [ 2899635443, 3829798851, 3737055618, 3799270735, 3861831829 ],
  "mode": "order",
  "time": 45,
  "maps": [
    { "map": "sg_fort_siege_v2",  "mods": [ 3850688575 ] },
    { "map": "sg_isolation",      "mods": [ 3863389094 ] },
    { "map": "sg_slopsiege007",   "mods": [ 3804742166 ] },
    { "map": "sg_tachihata",      "mods": [ 1101004284 ] },
    { "map": "sg_supersiege9001", "mods": [ 1306233922 ] },
    { "map": "sg_sorrow_siege",   "mods": [ 974547082 ] },
    { "map": "sg_cave",           "mods": [ 1099636271 ] },
    { "map": "sg_geeksiege_v332", "mods": [ 3861714826 ] },
    { "map": "sg_siege2k4",       "mods": [ 3853692583 ] },
    { "map": "sg_trimsiege",      "mods": [ 3854681789 ] },
    { "map": "sg_geothermal",     "mods": [ 3851355471 ] },
    { "map": "sg_atcs",           "mods": [ 1214454333 ] },
    { "map": "sg_bumrush",        "mods": [ 1256699296 ] },
    { "map": "sg_undermine",      "mods": [ 1333025529 ] },
    { "map": "sg_veil",           "mods": [ 1240189097 ] },
    { "map": "sg_descent",        "mods": [ 3850966536 ] },
    { "map": "sg_froyo",          "mods": [ 1280405580 ] },
    { "map": "sg_siege007",       "mods": [ 971111115 ] }
  ]
}
```

The same with hexadecimal mod IDs. These need quotes:

```json
{
  "mods": [ "acd4ecf3", "e44617c3", "debef182", "e274454f", "e62ee095" ],
  "mode": "order",
  "time": 45,
  "maps": [
    { "map": "sg_fort_siege_v2",  "mods": [ "e584d83f" ] },
    { "map": "sg_isolation",      "mods": [ "e646a3a6" ] },
    { "map": "sg_slopsiege007",   "mods": [ "e2c7c216" ] },
    { "map": "sg_tachihata",      "mods": [ "419ffdfc" ] },
    { "map": "sg_supersiege9001", "mods": [ "4ddb8c42" ] },
    { "map": "sg_sorrow_siege",   "mods": [ "3a16688a" ] },
    { "map": "sg_cave",           "mods": [ "418b1e2f" ] },
    { "map": "sg_geeksiege_v332", "mods": [ "e62d178a" ] },
    { "map": "sg_siege2k4",       "mods": [ "e5b2aea7" ] },
    { "map": "sg_trimsiege",      "mods": [ "e5c1c6bd" ] },
    { "map": "sg_geothermal",     "mods": [ "e58f054f" ] },
    { "map": "sg_atcs",           "mods": [ "48631a3d" ] },
    { "map": "sg_bumrush",        "mods": [ "4ae7b5a0" ] },
    { "map": "sg_undermine",      "mods": [ "4f745af9" ] },
    { "map": "sg_veil",           "mods": [ "49ebc8a9" ] },
    { "map": "sg_descent",        "mods": [ "e5891608" ] },
    { "map": "sg_froyo",          "mods": [ "4c51704c" ] },
    { "map": "sg_siege007",       "mods": [ "39e1facb" ] }
  ]
}
```
