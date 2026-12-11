# M5.2 stage 4: the game root

Branch `m52-stage4-game-root`, stacked on `m52-stage3-mission-data`. Engine:
Godot 4.7.2 stable, Forward+. Measurements are from one machine (Intel Arc
B580, Vulkan API 1.4.359) and are not claims about other hardware.

## 1. Result

The game starts from `scenes/game.tscn`. Its root, `GameRoot`
(`scripts/game_root.gd`), loads the level and the mission a `MissionDef`
names and knows no facility. `scenes/main.tscn` and `scripts/main.gd` are
gone.

| Objective | State |
|---|---|
| Native `game.tscn` and reusable `GameRoot` | Done: the environment and the loading screen are scene nodes; the mission to play is a property of the root |
| Generic level and mission loading | Done: `mission_path` → `MissionDef.level_scene` |
| No facility-specific bootstrap | Done: ambience, dust volumes and the debris field are declared by the level; checked by a test that reads the script |
| Safe asynchronous loading with visible progress | Done: the level scene loads on a loader thread behind a loading screen; a missing or wrong definition or scene is reported instead of hanging |
| Briefing behaviour and shader preparation preserved | Shown: the briefing flow test, 27 conditions |
| Reliable initialisation, restart and cleanup | Shown: three restarts in a row; the ambience loop no longer stacks |
| Acceptance | Section 5 |

## 2. What changed

**`scenes/game.tscn`** holds what used to be built in code: the
`WorldEnvironment` (the same values, now editable in the inspector) and a
`Loading` layer. The fingerprint, which records every property of the
environment, is unchanged by the move.

**Start-up** (`GameRoot._ready`, `_start`): definition → threaded load of
its level scene with progress → level, mission, effects, navigation,
director, player, HUD, menus, units → shader warm-up behind the loading
screen → briefing, or straight back into play after a restart from a
checkpoint. The order of everything after the load is the order `main.gd`
had.

**What the level now declares** instead of the bootstrap script knowing it:

| Was in `main.gd` | Is now |
|---|---|
| `Sfx.loop_2d("ambience_facility", -11.0)` | `ambience_loop`, `ambience_db` on the level root |
| particle heightfield at a fixed place and size | marker `fx/debris_field` (centre, `data.size`); without it, the bounds of all rooms |
| five `Fx.motes(...)` calls with coordinates | markers `dust/0` … `dust/4` (`data.size`, `data.amount`) |
| navigation readiness probed between two fixed points | a path from the player's start to the first unit's post |
| level scene path | `MissionDef.level_scene` |
| mission path | `mission_path` on the root node |

The level built in code gets the same from `tools/legacy_level/mission_places.gd`.

**Failure handling.** A definition that does not exist, a level scene that
does not exist, is not a scene or whose root is not a `Level`: the loading
screen says which, and a validation run ends with exit code 3.

**Restart.** On entry the root clears the services' references to the
previous player and director and sets the game state to "briefing", because
frames are now drawn while a level loads. On exit it frees the ambience loop
it started. Audit defect 10 (ambience stacking on every restart) is fixed by
that: one loop after each of four starts, where there used to be one more
each time.

**Version** 0.5.2.

## 3. Intentional baseline changes

* **Fingerprint, component state, checkpoint dumps of the scene-based
  level:** recorded again. Against stage 3 the fingerprint differs in one
  line (`Level|Marker3D` 73 to 79: the six new markers); the component
  state gains 14 lines (the markers, two new level properties) and two
  change (the level's marker tables). The lineage allowance for `Marker3D`
  is 79.
* **Captures of the scene-based level:** recorded again. One pose of 18
  (`g09_pump_from_gallery`) differs from stage 3 (mean 0.205, in the shadow
  of a grating), identically in every run. It is the shadow-slot effect
  documented since stage 1: that pose's light gets a different-sized shadow
  slot because the renderer now meets the level's lights in a different
  order. With every light given the same-sized slot, stage 4 matches the
  stage 0 code in all 18 poses with a worst mean of 0.0002.
* The frozen references and the stage 0 sets are untouched.

## 4. Tests added

| Run | What it shows |
|---|---|
| `gameroot` (12 conditions) | the root scene is `game.tscn` with a `GameRoot`; the loading screen is gone when the game is ready; the environment comes from the scene; `game_root.gd` contains no coordinate literal and names no room, door or station (the source is read, from the editor); after each of three restarts: one ambience loop, the same 6,571 nodes, 52 orphans as at the first start, the same 17 units, and a start no slower than the first |
| `gameroot-missing-mission` | a definition that does not exist ends the run with exit 3 and no result, instead of an open window |
| `briefing-flow` (27 conditions) | the start as a player gets it, driven with real input events: briefing, loadout round trip, DEPLOY, objective review, a restart from a checkpoint (no briefing), a restart of the mission (briefing again). Its conditions now count toward the verdict; before, the run could not fail |

`tools/acceptance_pass.ps1` runs a whole acceptance pass of a pushed branch
from a fresh clone.

## 5. Acceptance

ACCEPTANCE_SECTION

## 6. Remaining debt

* Loading is threaded for the level scene only. Instantiating it, baking
  navigation and creating the units still block the main thread for about a
  second; the loading screen shows the step but cannot animate through it.
* `GameRoot` still creates the player, HUD and menus in code.
* The legacy switches (`--level=procedural`, `--bake-level`) live in
  `GameRoot` as two constants naming `tools/legacy_level/`.
* The HUD finds the relay console by node name, and the briefing is written
  for one mission (stage 3 debt).
* A baked navigation mesh, occluders and oriented prop colliders are stage 5
  work and were not started.
