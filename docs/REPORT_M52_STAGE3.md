# M5.2 stage 3: the mission is data

Branch `m52-stage3-mission-data`, stacked on `m52-stage2-native-level`
(`8c0a63b`). Engine: Godot 4.7.2 stable, Forward+. Measurements are from one
machine (Intel Arc B580, Vulkan API 1.4.359) and are not claims about other
hardware.

## 1. Result

Operation DEADBAND plays as before, and nothing of it is written into the
game's machinery any more. `scripts/core/mission.gd` (685 lines, one
facility, 60 coordinate literals) is gone. In its place:

| Part | File | What it is |
|---|---|---|
| The mission | `scenes/levels/substation_9b/substation_9b_mission.tres` | A `MissionDef`: 7 stages, 12 triggers, a roster of 28, 7 waves, 3 checkpoints, variables and tunables |
| Its set pieces | `scenes/levels/substation_9b/substation_9b_mission.gd` | A `MissionScript`: the lockdown, the complication, the overload, the blackout, the lift |
| The machinery | `scripts/mission/` | `MissionRunner` and the data classes; no facility, no mission |
| The places | the level scene | 28 `SpawnPoint` and 17 `LevelMarker` nodes |

| Objective | State |
|---|---|
| `MissionDef` resources | Done |
| Generic `MissionRunner` | Done; the same runner plays DEADBAND and the test mission |
| `MissionScript` for mission-specific sequences | Done |
| Objectives, encounters, events and checkpoints as data | Done, with the limits in section 3 |
| Named level markers instead of facility coordinates | Done: no facility position in `scripts/mission/` or `scripts/core/` |
| Substation 9-B separated from generic mission logic | Done |
| DEADBAND and existing gameplay preserved | Shown: section 5 |
| Independent minimal test mission, not in release builds | Done: `scenes/test/mission_fixture/` |
| Acceptance | Criteria met; evidence and its limits in section 7 |

How to write a mission is in `docs/MISSIONS.md`.

## 2. How it is built

A mission moves by **triggers**. A trigger is a station's signal, the player
holding an area, listed units going down, a timer, or the script calling
`fire()`. When one fires, the script hears it first, then the waves and
checkpoints that follow it are run or queued, and if it is a goal of the
current stage and all goals have fired, the next stage is entered. Entering
a stage is itself a trigger (`stage:<id>`), so waves and checkpoints can
follow a stage.

DEADBAND in those terms:

| Stage | Goals | Next |
|---|---|---|
| `infiltrate` | lockdown panel done, breaker A done, breaker B done | `upload` |
| `upload` | console completed | `core` |
| `core` | capacitor stacks 0, 1 and 2 destroyed | `extract` |
| `extract` | lift panel done | `lift` |
| `lift` | `lift_arrived` (fired by the script when its countdown ends) | `board` |
| `board` | `boarded`: 2.0 s inside the extraction area | `done` |
| `done` | ends the mission | |

| Follows | After | What |
|---|---|---|
| console connected | 1, 12, 22 s | `u1`, `u2`, `u3`, sent to the console; only while the upload is running |
| `stage:core` | at once | `k2`, `k3`, `k4` |
| `stage:upload` | 1 s | checkpoint "objectives", where the player stands |
| `stage:core` | 7 s | checkpoint "relay core", at marker `respawn/relay_core` |
| `blackout` (script) | at once | `x1`, `x2`, `x3`; the hunters among them search for the player |
| `blackout` | 9 s | checkpoint "extraction", at marker `respawn/extraction` |
| lift panel done | 0.5, 6.5 s | `l1`, `l2`, searching around marker `dispatch/dock` |

The level's part:

* `Level.spawn_point(id)`: position, facing and patrol route of a
  `SpawnPoint` node. The roster entry adds what is the mission's (present at
  the start, leash, dormant, hunter).
* `Level.marker(id)`, `marker_info(id)`, `marker_series(prefix)`: named
  places. A `LevelMarker` can carry `data`; the nine red beacons of the old
  rooms are markers `beacon/0` … `beacon/8` whose rotation is the beacon's
  facing and whose data says how far the wall is and which ones are omni.
* `Level.station(id)` and `Level.area(id)`: a new level names these freely
  with `station/<id>` and `area/<id>` tags.

The legacy level built in code gets the same places from one table,
`tools/legacy_level/mission_places.gd`, which is where the coordinate
literals of the old mission script went. The conversion tool writes the
nodes from that table.

## 3. What is data and what is not

Data: which stages exist and in which order, what completes each, the
objective text and place where it is fixed, the game state a stage sets, who
is in the roster and with which behaviour, who arrives when and with which
order, where and when checkpoints are taken, the ammunition floor of a
restart, the lift and boarding times.

Script, deliberately (the plan said so, and trying to express these as data
would have meant inventing a scripting language):

* what releasing the lockdown and closing a breaker do to the facility;
* the complication: emergency lighting, the alarm, the sealed door, the
  waking charge-bay units, the blast door, all on their own timeline;
* the core overload and the blackout;
* objectives that are composed (the infiltrate status line, the capacitor
  count, the lift countdown);
* ambient arcs and the beacon pulse;
* what a restart must put back that belongs to no single object.

Three things in the definition are there because DEADBAND needs them and
are honest about being specific: a stage can hold its objective back
(`objective_on_entry`), because the overload shows "get clear" for five
seconds before the extraction objective; a wave can be limited to a game
state, because the upload reinforcements stop when the upload does; and
`HUNT_HUNTERS` orders only the roster's hunters, because the dock guard of
the extraction wave holds its post.

## 4. Changes a reviewer should look at

* **Checkpoints store which goals of the stage have fired.** 0.5.1 decided
  everything from flags. The runner decides stage completion from goals, so
  a checkpoint in the middle of a stage must remember them (key `goals`).
  No DEADBAND checkpoint is taken mid-stage with a goal met, except in the
  briefing test, which saves after the lockdown and one breaker and passes.
* **Stage strings are named constants** in the mission script, and
  **objective text is no longer used as state.** The old condition "the
  objective begins with DESTROY" is a flag set when the capacitor count is
  first shown.
* **Nine signal connections moved.** The stations are connected to the
  runner's one trigger handler instead of nine handlers of the old script.
  The component-state dump records what each signal is connected to, so
  these nine lines differ from every reference recorded before this stage.
  The lineage runs report them without judging them (`$rewired` in
  `tools/validate.ps1`); the references of the scene-based level hold the
  new values and are compared in full.
* **The level scene gained 45 nodes** (17 markers, 28 spawn points), all
  `Marker3D`, none rendered. The scene diff is additions only: the nodes
  were spliced into the file as text, after a first attempt to let a
  headless Godot save the scene dropped its uid and reordered its header.
* **The ten `Post_*` nodes of stage 2 are still unused.** They are the
  original garrison list, which differs slightly from where the mission
  actually places its units, and the comparison with the stage 0 references
  counts them. The mission spawns from the new `Spawn_*` nodes. Remove the
  posts when the lineage runs are retired.
* **`main.gd` chooses the mission** (`DEFAULT_MISSION`) and reads its level
  scene from the definition. `--mission=<path>` is honoured in validation
  runs only. Stage 4 replaces this.

## 4a. The capture harness was not repeatable, and why

The first acceptance pass of this stage failed one run of 35 on the exported
build: `golden-1` differed from its reference in two poses by one brightness
level over about one percent of the pixels, and `golden-2`, fourteen seconds
later with the same executable, matched. Stage 2's pass 2 had failed the same
way, in another room, and that was left "explained by circumstance, not
proven". It is now reproduced and explained:

* The failing run was the only one of 23 in which two frames instead of one
  were drawn before the capture profile took effect.
* Drawing extra frames on purpose (`--golden_pre_frames`) changes the
  captures: 20 extra frames moved a pose of the control room; 60 extra
  frames reproduced pass 2's failure **to the digit** (dock pose, mean
  0.0639, worst tile 2.390).
* Two mechanisms, both in how the engine fills in a scene over its first
  second, neither in the game: reflection probes that capture during
  start-up, and shadow slots that are fitted to what the player's camera saw
  first (`validation/README.md`, "What the capture harness had to learn").

The harness was corrected (`scripts/test/m52_tests.gd`): probes capture
again inside the capture profile, the shadow atlas is emptied there, and a
pose is held for at least 0.8 s. With that, six runs with 0, 0, 0, 1, 60 and
150 extra frames all match the same reference with a worst mean of 0.0002.
The new run `golden-late-start` keeps it that way.

Consequences:

* **The capture references for the current graphics driver were recorded
  again** with the corrected harness: the scene-level set from this branch,
  and the stage 0 sets from the stage 0 code with only the harness
  correction applied (the patch is stored beside them). The frozen sets of
  the old driver are untouched.
* **The comparison with stage 0 is stronger.** With the atlas emptied, slot
  sizes follow the order in which each level holds its lights, so six poses
  instead of three would have had to be "reported, not judged". Instead
  `golden-lineage` now gives every light the same-sized slot on both sides,
  as `cross-golden` always did, and judges all 18 poses (worst mean 0.0014).
* The two non-repeatable runs of stage 2 were this, not the Windows session
  change they coincided with. The runner's rule about session changes stays:
  it costs nothing.

## 5. That nothing changed for the player

| Evidence | Result |
|---|---|
| Level fingerprint against the stage 2 reference | Two lines differ, both counts in the census: `Level|Marker3D` 28 to 73, `Mission|Node` 1 to 2 (the script is a child node). Every collider, mesh, light (the nine beacons included), door, room, probe, marker and the whole `mission_spawns` section (28 units with position, facing, leash, patrol, flags, and the tunables) are identical |
| Captures against the stage 2 references (before the harness correction of section 4a) | 18 of 18, worst mean 0.0000 |
| Captures against the stage 0 code, equal shadow slots | 18 of 18, worst mean 0.0014 |
| Component state against the stage 2 reference | 179 new lines (the new nodes, two new properties on each existing post and one on each existing marker, four new variables of the level) and 10 changed: the nine connections above and the level's marker table, which now holds 26 places instead of 9 |
| `--m4mission`: the whole mission by script | 18 conditions, as in M5.1 |
| Checkpoint tests (`--m4cp`, `--rv_ammocp`, `--rv_cpx`) and the three checkpoint dumps against what 0.5.1 restored | Section 7 |
| The mission played on the legacy level | Section 7 (`-Level procedural`) |

The spawn roster, wave timing and tunables are the "dump before and after"
the plan asked for: the `mission_spawns` section of the fingerprint, which is
compared line for line with the stage 0 reference in every lineage run.

## 6. The test mission

`scenes/test/mission_fixture/`: one room with a partition, one door, one
panel, one spawn point, two markers; a `MissionDef` with two stages and no
script.

1. `reach`: use the panel (a station signal).
2. `clear`: a wave spawns one guard half a second in, a checkpoint is saved
   at a marker; the stage ends when the guard is down (`UNITS_DOWN`).
3. `out`: ends the mission.

`--rv_mission_fixture` plays it to completion with 16 conditions, on the
same `MissionRunner`, unchanged. It also runs the definition check
(`MissionRunner.validate()`) on the fixture and on five broken copies of it
(a unit outside the roster, a stage that leads nowhere, a missing marker, a
missing station, a missing spawn point), each of which must be reported.
`--rv_mission_def` does the same for the shipped mission.

The fixture is in the validation export and not in the release export:
`scenes/test/*` is in the release preset's exclusions and in the export
audit's list of what is not shipped.

What the fixture does not exercise: `AREA_HOLD` and `SCRIPT` triggers
(DEADBAND does), `TIMER` triggers and a restart from the fixture's
checkpoint (nothing does yet).

## 7. Acceptance

Against the plan's criteria:

| Criterion | Result |
|---|---|
| `--m4mission` passes with the same 18 conditions as in M5.1, plus `--m4cp`, `--rv_ammocp`, `--rv_cpx` | Passed: 18, 9, 4 and 4 conditions. `--m4ai` is a capture run without conditions and was not part of the set |
| Spawn roster (28, 17 at the start), wave timing and tunables unchanged, by a dump before and after | Passed: the `mission_spawns` section of the fingerprint is identical to stage 2's and holds every line of stage 0's |
| No facility position in `scripts/mission/` or `scripts/core/` | Passed, by inspection: the `Vector3(` literals left there are offsets (5 cm above the floor, a random search offset, a sound offset below the camera) |
| A minimal test level with a two-stage mission runs to completion through the same runner, and is not shipped | Passed: `mission-fixture`, 16 conditions; excluded from the release preset |

What was run, and on which commit. **This stage has no fresh-clone pass of
its own final commit**; that is stated here rather than repeated as a
footnote.

| Run | Commit | Result |
|---|---|---|
| Regression set from the working tree, scene level | `978248c` (before the harness correction) | 43 of 43 as expected |
| Regression set from the working tree, legacy level | `978248c` | 30 of 30 as expected |
| Acceptance pass from a fresh clone: import, validation export, exported set | `978248c` | Import 0 errors, build verified, 34 of 35: `golden-1` failed (section 4a). The pass was stopped there to investigate |
| After the harness correction: every capture run through the runner | `7e38347` (this stage's final code) | 9 of 9 (scene level), 4 of 4 (legacy level) |
| Acceptance pass of stage 4 from a fresh clone, which contains this stage's code unchanged (stopped before its legacy-level set) | `e481b75` | Import 0 errors. Exported build: 38 of 39, the one failure a stage 4 test condition. Editor: 45 of 47, the two failures engine crashes from stage 4's threaded loading. Every mission, checkpoint, capture, fingerprint and lineage run of this stage passed in both. See `docs/REPORT_M52_STAGE4.md`, section 5 |

Between `978248c` and `7e38347` only the capture harness, the capture
reference sets, `tools/validate.ps1` (two capture runs) and documents
changed; no game code and no scene.

No run logged an engine error. Evidence: `captures/m52_stage3/`.

## 8. Remaining debt

* The briefing and the tactical map are still written for DEADBAND: they
  read the mission's flags and Substation 9-B's stations by name
  (`scripts/ui/briefing.gd`, `briefing_intel.gd`). A second mission needs
  its briefing as data (`docs/ROADMAP_M6.md`, C5).
* `ExpansionState` is still how Substation 9-B's mission objects are named
  (`ex/breakers/0`). New levels use `station/<id>`; the old tags were kept
  because the stage 0 comparisons depend on their registration order.
* `TIMER` triggers and stage timers are not saved in a checkpoint: after a
  restart the stage clock starts again.
* `MissionRunner.validate()` is not run when the game starts, only by the
  tests. A wrong definition fails with an error in the log at the point of
  use.
* The mission script reaches into the runner's main node for the
  environment (`runner.main.env`) to darken the facility at the blackout.
* There is no mission-select screen; one mission is named by the root scene.
* Debt carried from stage 2 is unchanged (section 9 of its report).

## 9. How to reproduce

```powershell
# the mission runs only
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression -Only mission-*

# everything, from the editor; on an exported build; on the legacy level
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression
powershell -ExecutionPolicy Bypass -File tools\build_release.ps1 -Preset Validation
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression -Exe dist_validation\Breach_validation.exe
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression -Level procedural
```
