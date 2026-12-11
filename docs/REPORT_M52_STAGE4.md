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
| Safe asynchronous loading with visible progress | **Partly.** A loading screen with the steps of the start, and failure reporting, are done. Threaded loading is implemented but off by default: it crashed the engine (section 2a) |
| Briefing behaviour and shader preparation preserved | Shown: the briefing flow test, 27 conditions |
| Reliable initialisation, restart and cleanup | Shown: three restarts in a row; the ambience loop no longer stacks |
| Acceptance | No complete clean pass; what was run is in section 5 |

## 2. What changed

**`scenes/game.tscn`** holds what used to be built in code: the
`WorldEnvironment` (the same values, now editable in the inspector) and a
`Loading` layer. The fingerprint, which records every property of the
environment, is unchanged by the move.

**Start-up** (`GameRoot._ready`, `_start`): definition → its level scene,
loaded behind the loading screen → level, mission, effects, navigation,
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

## 2a. Threaded loading crashed the engine

The first version loaded the level scene with
`ResourceLoader.load_threaded_request(..., use_sub_threads = true)` and
polled its progress. It was fast (2.9 s from the root entering the tree to
ready on a first start, 1.0 to 1.2 s on a restart, from the editor). In the
acceptance pass two of the roughly ninety starts made from the editor ended
with exit code 0xC0000374, heap corruption: one at the very first start,
after the engine had reported a 128 by 128 texture arriving with half its
data, and one at a restart from a checkpoint. Neither happened on the
exported build in that pass, which says little with two events.

Measured afterwards, from the editor (`captures/m52_stage4/loading_modes.txt`):

| Loading | First start | Restart | Crashes |
|---|---|---|---|
| Loader thread with sub-threads | 2.9 s | 1.0 to 1.2 s | 2 in about 90 starts |
| One loader thread | 3.8 s (one start 8.0 s) | 2.0 to 2.6 s | 0 in 32 starts |
| Main thread | 3.55 s | 1.9 to 2.1 s | 0 in 12 starts |

The level now loads on the main thread by default, which is what every
version before this stage did, and the load starts two frames after the
root enters the tree, when the scene it replaced has been freed.
`GameRoot.threaded_loading` switches the single-thread path on; it is not
proven safe (32 clean starts do not clear a fault seen twice in 90) and
gains only a moving progress bar. The cause inside the engine was not
investigated.

What this costs: the loading screen names the step it is on but does not
move while the scene loads (about a second).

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
| `gameroot` (12 conditions from the editor, 9 on an export) | the root scene is `game.tscn` with a `GameRoot`; the loading screen is gone when the game is ready; the environment comes from the scene; `game_root.gd` contains no coordinate literal and names no room, door or station (the source is read, from the editor); after each of three restarts: one ambience loop, the same 6,571 nodes, 52 orphans as at the first start, the same 17 units, and a start no slower than the first |
| `gameroot-missing-mission` | a definition that does not exist ends the run with exit 3 and no result, instead of an open window |
| `briefing-flow` (27 conditions) | the start as a player gets it, driven with real input events: briefing, loadout round trip, DEPLOY, objective review, a restart from a checkpoint (no briefing), a restart of the mission (briefing again). Its conditions now count toward the verdict; before, the run could not fail |

`tools/acceptance_pass.ps1` runs a whole acceptance pass of a pushed branch
from a fresh clone.

## 5. Acceptance

Against the plan's criteria:

| Criterion | Result |
|---|---|
| `main.gd` (now `game_root.gd`) contains no coordinate literal and no room, door or station name | Passed: checked by the `gameroot` run, which reads the source |
| The validation set passes | See below: passed on the exported build and from the editor apart from two engine crashes that led to a change, after which the affected runs were repeated, not the whole set |
| The briefing flow test passes | Passed: 27 conditions, from the editor (3 runs) and on the exported build (3 of 4 runs; one run failed one mouse-hover condition and passed on repeat) |
| Time from launch to an interactive briefing not longer than in 0.5.1 | **Not measured against 0.5.1.** Against stage 3, from the editor, launch to ready: about 5.5 s before and after (stage 3: 5.4 to 5.6 s over five runs; stage 4: 2.0 s of engine start plus 3.55 s in the root) |

**One acceptance pass was started and stopped on instruction before its
third set. There is no complete clean pass of this stage.** What exists:

| Run | Commit | Result |
|---|---|---|
| Fresh clone, first import | `e481b75` | 0 errors, tree clean |
| Validation export, verified against its commit | `e481b75` | built |
| Regression set on the exported build | `e481b75` | 38 of 39. `gameroot` failed one condition: a test defect (it asked the engine for a script's default value, which an exported script does not carry). Corrected in `c213039` |
| Regression set from the editor, scene level | `e481b75` | 45 of 47. `gameroot` and `checkpoint-ammo` ended with exit code 0xC0000374 (heap corruption): **an engine crash caused by this stage's threaded loading** (section 2a) |
| Regression set on the legacy level | | **not run** (stopped) |
| After the loading change: `gameroot` 3 times, briefing flow, `checkpoint-ammo`, from the editor | working tree of `a1d2d27` | all passed |
| After the loading change, exported build rebuilt and verified: `gameroot`, missing mission, six checkpoint runs, `m4mission`, mission definition, test mission, mouse, briefing flow (3 runs) | `a1d2d27` | 15 of 16 runs as expected; the sixteenth is the briefing run with the hover condition |
| Legacy level start with the GameRoot (`--level=procedural --rv_gameroot`), before the loading change | working tree of `cdf48e7` | passed, 12 conditions |

So the code of the final commit differs from the commit the two full sets
ran on by: the loading change in `game_root.gd` (section 2a) and one moved
condition in a test. The runs that exercise loading, restart and
checkpoints were repeated on the final exported build; the rest of the set
was not.

No run other than the two crashes logged an engine error. Evidence:
`captures/m52_stage4/`.

### What is a game defect and what is a harness issue

| Finding | Kind | State |
|---|---|---|
| Engine crash (heap corruption) at start or restart with threaded loading | **Game defect, introduced by this stage** | Removed by loading on the main thread by default; 12 starts from the editor and the exported runs above without a crash. The threaded path remains as an option and is not safe to enable |
| Ambience loop stacking on every restart (audit defect 10) | Game defect, old | Fixed here |
| Robots' turn that never finished (stage 2 report) | Game defect, old | Fixed in stage 2 |
| `gameroot` condition failing on the export | Harness | Fixed |
| Captures depending on start-up timing | Harness | Fixed in stage 3 |
| One mouse-hover condition of the briefing flow failing once in seven runs | Harness, not investigated | Open: probably the real mouse pointer over the window during the run |
| `slowframes` ending without a verdict once in stage 2 | Unknown | Open, not seen again |

## 6. Remaining debt

* **Asynchronous loading is not delivered as a default** (section 2a).
  Loading, instantiating, baking navigation and creating the units all block
  the main thread; the loading screen shows the step but cannot animate.
* `GameRoot` still creates the player, HUD and menus in code.
* The legacy switches (`--level=procedural`, `--bake-level`) live in
  `GameRoot` as two constants naming `tools/legacy_level/`.
* The HUD finds the relay console by node name, and the briefing is written
  for one mission (stage 3 debt).
* A baked navigation mesh, occluders and oriented prop colliders are stage 5
  work and were not started.
