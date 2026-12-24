# Missions as data

Since M5.2 stage 3 a mission is three things:

| What | Where | Holds |
|---|---|---|
| `MissionDef` (a resource) | beside its level, e.g. `scenes/levels/substation_9b/substation_9b_mission.tres` | stages, triggers, roster, waves, checkpoints, starting variables, tunables |
| `MissionScript` (optional) | beside it, e.g. `substation_9b_mission.gd` | the set pieces only this mission has |
| `MissionRunner` | `scripts/mission/mission_runner.gd` | the machinery; the same for every mission |

The level owns every coordinate. A mission names places; it never contains one.

## How a mission moves

1. A **trigger** fires.
2. The mission's script hears it first (`on_trigger`) and can refuse it
   (`accept_trigger`).
3. **Waves** and **checkpoints** that follow that trigger are run, or queued
   if they have a delay.
4. If the trigger is a **goal** of the current stage and all goals of the
   stage have now fired, the **next stage** is entered. Entering stage `x`
   fires the built-in trigger `stage:x`, so waves and checkpoints can follow
   a stage as well.

A stage marked `ends_mission` completes the mission when it is entered.

## The definition

Open the `.tres` in the Godot inspector. Each list holds small resources.

**Stages** (`MissionStage`)

| Field | Meaning |
|---|---|
| `id` | name of the stage |
| `game_state` | `Game.State` to switch to on entry; -1 leaves it |
| `objective`, `objective_at`, `objective_offset` | text and place of the objective. Leave the text empty when the script writes it (a count, a timer) |
| `objective_on_entry` | off when the script shows something else first |
| `goals` | trigger ids; all must fire while this stage is current |
| `next` | the stage that follows |
| `ends_mission` | entering it completes the mission |

**Triggers** (`MissionTrigger`)

| Kind | Fires when | Fields |
|---|---|---|
| `STATION_SIGNAL` | a station of the level emits a signal | `station`, `signal_name` |
| `AREA_HOLD` | the living player has stayed inside an area for `seconds` | `area`, `seconds`, `hold_text`, `stage` |
| `UNITS_DOWN` | every listed unit that was spawned is dead | `units`, `stage` |
| `TIMER` | `seconds` after `stage` was entered | `seconds`, `stage` |
| `SCRIPT` | the script calls `runner.fire("<id>")` | |

`stage` restricts a trigger to one stage; area holds, unit counts and timers
need it. A checkpoint keeps the stage clock and which timer and unit-count
triggers of the stage have fired (since M6.0): after a restart a timer fires
at its stage time, counted from when the stage was entered, and one that has
fired does not fire again. Waves and checkpoints still queued (a `delay` not
yet run out) at the save are not kept, so place a checkpoint after them.

**Roster** (`MissionSpawn`): `id`, `point` (a spawn point of the level;
defaults to the id), `at_start`, `leash` (holds its post within this many
metres; 0 roams), `dormant`, `hunt`.

**Waves** (`MissionWave`): `on` (a trigger id or `stage:<id>`), `delay`,
`units`, `order` (`NONE`, `ALERT`, `HUNT`, `HUNT_HUNTERS`) and `order_at`,
plus optional conditions checked when the wave is due (`only_in_game_state`,
`only_in_stage`).

**Checkpoints** (`MissionCheckpoint`): `name`, `on`, `delay`,
`only_in_stage`, and `respawn_marker` (a level marker; its rotation is the
way the player faces). Without a marker the restart is where the player
stood at the save.

**Variables** are the mission's own state (`runner.flags`), saved with every
checkpoint. **Tunables** are named numbers the script reads.
`restore_min_ammo` is the least ammunition a restart gives per weapon slot.

## Places

Wherever a field asks for a place:

| Written as | Is |
|---|---|
| `station:<id>` | a mission object of the level (`Level.station`) |
| `marker:<id>` | a `LevelMarker` node (`Level.marker`) |
| `spawn:<id>` | a `SpawnPoint` node with that id (`Level.spawn_point`) |
| `area:<id>` | a volume (`Level.area`) |
| `player` | where the player is at that moment |

In the level scene:

* a **marker** is a `LevelMarker` node (`Markers/…`) with an `id`; `data`
  holds anything else code needs to know about the place;
* a **spawn point** is a `SpawnPoint` node (`Spawns/…`) with an `id`, a
  `facing` and a `patrol` route;
* a **station** is any node carrying the meta `level_refs` with a tag
  `station/<id>` (Substation 9-B's own objects keep their original tags and
  are known as `console`, `lockdown_panel`, `breakers/0`, …);
* an **area** is an `Area3D` tagged `area/<id>`.

## The script

A script extends `MissionScript` and overrides only what it needs:

| Hook | When |
|---|---|
| `setup()` | once, level loaded, nothing spawned or restored yet |
| `accept_trigger(id)` | a trigger is about to fire; `false` drops it |
| `on_trigger(id)` | a trigger fired |
| `on_progress(stage)` | a goal was met and others remain |
| `on_stage_entered(stage)` | after the stage's objective is shown, before its waves |
| `refresh_objective(quiet)` | the stage has no objective text |
| `process_always(delta)`, `process_active(delta)` | every frame; every frame of play |
| `on_restore_world(cp)`, `on_resume(cp)`, `on_stage_resumed(stage)` | restart from a checkpoint: before the navigation bake; once the player exists; when the saved stage is current again |

The runner offers the script: `fire`, `queue(seconds, callable, label)`,
`spawn`, `hunt`, `dispatch`, `alive`, `place`, `show_objective`,
`set_stage`, `save_checkpoint`, and `flags`, `bots`, `specs`, `def`.

A script belongs to one level and may know its stations and markers by
name. It holds no coordinates. `scripts/mission/` and `scripts/core/` hold
no facility position at all.

## Checking a definition

`MissionRunner.validate()` lists everything a definition refers to that the
definition or the level does not have. It runs every time a mission loads
(since M6.0): a problem is an engine error in a development build and a
warning in a release build, and the mission still starts. `--rv_mission_def`
runs it on the shipped mission and on five deliberately broken copies.

## Who the units are

A unit's temperament (line unit, aggressor, marksman, skirmisher) is not in
the definition: it follows from the unit's roster id, its leash and its
`hunt` flag (`BotProfile.pick`). Posted units become marksmen or line units,
hunters lean toward aggressors and skirmishers. Renaming a roster entry can
therefore change who it is; `tools/dev/bot_check.gd` prints the cast.

## A mission that is not Substation 9-B

To offer a mission in the main menu, add its definition to the `missions`
list (`MainMenu.missions`). The operations panel has one button per entry and
shows the text of the chosen one; the menu passes its path to the game scene
in `Game.selected_mission`.

What sets a mission apart from DEADBAND is in its definition. Every default is
what DEADBAND uses, so its own definition names none of these:

| Field | Meaning |
|---|---|
| `kit` | the two weapons carried, by id (`WeaponDefs.WEAPONS`) |
| `next_mission` | the mission that continues this one: offered on the end screen after a win. The ending mission's script writes what the player takes along into `Game.carry` (`to`: the next mission's id); the next one's script reads it. The main menu clears it |
| `variants` | another make of a weapon carried: weapon id -> key of `WeaponDefs.VARIANTS`; looks, name and sound, not handling |
| `shields`, `torch`, `loadout_menu` | shields at the start; a flashlight instead of night vision; whether attachments can be chosen |
| `briefing` | off: the mission starts without the tactical briefing |
| `prologue` | without a briefing: the story so far, in cards of a few lines, shown once per start from the menu (`scripts/ui/prologue.gd`); `prologue_image`: a picture beside them |
| `operation`, `win_text`, `lose_text` | the end screens |
| `menu_note`, `menu_situation`, `menu_primary`, `difficulty_notes` | the operations panel |

Two hooks of `MissionScript` serve a population the roster does not describe:
`on_spawn()` (the player and the navigation exist; also after a restart) and
`on_save()` (put what must be kept into `flags`).

`night_shift_mission.tres` (SILENT OUTBREAK) uses all of it: the same level
without a robot. Its places are in `night_shift_overlay.tscn`, which its script
adds at run time, so the level scenes are unchanged. See
`docs/concepts/SILENT_OUTBREAK.md`.

The bottles of both SILENT OUTBREAK missions stand at the level's markers
`night/bottle/<n>` and `bottle/<n>` (numbered from 0 without a gap;
`scripts/outbreak/bottle_kit.gd`). `--rv_outbreak` plays the start of either
mission: population, sound, alarm and bottles (`-Only outbreak-*`).

## A story: several missions as one

`scenes/story/story.tres` is a `StoryDef` (`scripts/mission/story_def.gd`): a list
of chapters, each a mission and, if wanted, opening cards of its own in place of
the mission's `prologue`. The main menu offers it above the single operations. While
one is played, `Game.story` holds it and `Game.chapter` the place in it; a chapter
that is won leads straight into the next one (`GameRoot.next_chapter`), and only the last
shows the end screen. The missions do not know about it: what the player takes along
is still `Game.carry`. How a level was left (the dead, the living, bottles, ammunition,
doors, dark rooms) is `StoryMemory`, kept for each level scene in `Game.world` and written
when a chapter ends. All of it, and the last checkpoint, is on disk as well (`StorySave`,
`user://story.sav`): written at the start of a chapter and at every checkpoint, offered
as CONTINUE in the main menu, removed when the story is finished. What a script keeps in
`flags`, `Game.carry` or a checkpoint must therefore be plain values, never objects.
`--rv_story` walks the chain.

The first chapter, `arrival_mission.tres`, is the surface level before the lights go
out: quiet until the one Harald tries to wake in the bunk room gets up. The second,
`sickbay_mission.tres`, has a level of its own (`scenes/levels/sickbay/`, first written by
`tools/sickbay/build_level.py`; the scenes are the source). The third,
`descent_mission.tres`, extends the script of NIGHT SHIFT and borrows the core's set
pieces from DEADBAND; it is the only mission with both robots and infected.

`scenes/test/mission_fixture/` is a test fixture: one room, one door, one
panel, one spawn point, and a two-stage mission with no script. It is played
to completion by `--rv_mission_fixture`:

```powershell
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression -Only mission-*
```

It is in the validation export and not in the release export
(`export_presets.cfg`, `scenes/test/*`).

The mission to play is a property of the root scene (`mission_path` on the
`Game` node of `scenes/game.tscn`); the definition names its level scene, and
`GameRoot` loads both. `--mission=<path>` is honoured in validation runs
only.
