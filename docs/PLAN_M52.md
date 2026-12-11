# M5.2 plan: editor-authored scenes, reusable components, data-driven missions

Design only. Nothing in this document is implemented in M5.1.

## Goal and constraint

Move the facility out of code and into Godot scenes, and the mission out of
hard-coded coordinates and into data, **without changing what the player sees,
hears or plays**. The facility geometry, lighting, atmosphere, AI navigation,
mission flow and checkpoints of v0.5.1 are the specification.

The approach is conversion, not re-authoring: the existing builders already
produce the correct level, so the first step is to run them once and save
what they build. Every later step replaces part of that saved result with a
cleaner equivalent and proves that nothing moved.

## Why the current structure cannot stay

Verified in the 0.4.5 audit (`docs/AUDIT_0.4.5.md`, section 5):

* `scenes/main.tscn` is one node. The level exists only after
  `LevelBuilder.build()` runs, so the editor shows nothing and every tweak is
  edit, relaunch, screenshot.
* About 2,600 lines of coordinate literals in `level_builder.gd`,
  `expansion.gd` and `dressing.gd`; the same room and door coordinates are
  repeated across files.
* `mission.gd`, `main.gd`, the audio zones and the tactical map each hard-code
  positions in that one facility (`mission.gd:53-59, 90-121, 309, 466, 479,
  549, 563`; `main.gd:29-39, 66`).
* Other scripts reach into builder state by field name: `level.doors`,
  `level.console`, `level.cover_props`, `level.expansion.breakers`,
  `.capacitors`, `.blast_door`, `.lift_panel`, `.caches`, and more.

## Target structure

```
scenes/
  game.tscn                       GameRoot: level slot, player, HUD, menus
  levels/substation_9b/
    substation_9b.tscn            LevelRoot (level.gd) = the rooms below
    rooms/<room>.tscn             13 rooms: geometry, props, lights, probe,
                                  audio zone, RoomVolume
    substation_9b_mission.tres    MissionDef (data)
    substation_9b_mission.gd      set pieces only this mission has
  components/                     door, room_breaker, main_breaker, terminal,
                                  hold_station, ammo_cache, capacitor_stack,
                                  blast_door, steam_valve, relay_console,
                                  armory, light fixtures, emergency_beacon
scripts/
  level/level.gd                  the Level contract (below)
  level/room_volume.gd            room bounds, lit state, its lights
  level/spawn_point.gd, patrol_route.gd, cover_source.gd, nav_blocker.gd
  mission/mission_def.gd          Resource: stages, spawns, waves, checkpoints
  mission/mission_runner.gd       generic stage machine
  mission/mission_script.gd       base class for per-mission set pieces
```

### Boundaries

| Layer | Owns | May depend on | Must not know about |
| --- | --- | --- | --- |
| Services (autoloads: Game, Settings, Sfx, Fx, MatLib) | cross-cutting state and effects | nothing above them | levels, missions |
| Components | one interactable's behaviour, signals, its own save state | services | the mission, other components |
| Level | rooms, geometry, navigation, markers, component instances | components, services | the mission, the director's decisions |
| Mission (runner + def + script) | objectives, spawns, waves, checkpoints | the Level contract, components' signals | coordinates, node paths inside rooms |
| Director / Teslabot | squad behaviour | the Level contract (cover, doors, nav) | the mission |
| GameRoot | loading a level + mission, player, UI | everything above | any facility-specific value |

Two rules follow from the table and are checkable by grep:

1. `scripts/mission/` and `scripts/core/` contain no `Vector3(` literal that
   is a facility position. Missions refer to places by marker id.
2. Nothing outside `scripts/level/` reads a field of the level other than
   through the contract.

### The Level contract

One script, `level.gd`, on the level root. It is the only surface the rest of
the game uses:

* `door(id) -> Door`, `doors() -> Array`
* `room(name) -> RoomVolume`, `room_at(pos) -> StringName` (replaces the
  `Game.rooms` dictionary filled by the builders)
* `marker(id) -> Transform3D` (player start, respawns, extraction, alarm and
  beacon points, dispatch targets, nav probe points)
* `spawn_point(id) -> SpawnPoint` (position, facing, patrol route, post)
* `station(id) -> Node` (lockdown panel, main breakers, relay console,
  capacitors, lift panel, ammo caches, steam valve, blast door)
* `cover_sources() -> Array[AABB]`
* `nav_region`, `nav_block(id)`, `nav_unblock(id)`, `rebake()`
* `bounds() -> AABB` (for the particle heightfield that `main.gd` sizes by hand)

Nodes are found by group and by an exported `id`, collected once in `_ready`.

### Mission data

`MissionDef` holds what `mission.gd` currently spells out in code:

* stages: id, objective text, objective marker, what completes it;
* spawn table: id, spawn point id, flags (dormant, leash, hunt), group;
* waves: trigger (stage entered, timer), delay, spawn ids;
* checkpoints: stage, respawn marker;
* tunables: upload time, lift time, board time, restore ammo floors.

`MissionRunner` executes any `MissionDef`. Sequences that only this mission
has (the complication, core overload, blackout, emergency lighting) stay as
named functions in `substation_9b_mission.gd`, called by the runner at stage
transitions. The plan deliberately does not try to express those as data.

## Safety net: how "nothing changed" is proved

Stage 0 builds these; every later stage must pass them before it merges.

1. **Level fingerprint.** A harness mode writes a JSON description of the
   loaded level: every static collider (shape, world AABB, layer), every mesh
   instance (mesh AABB, material key, shadow setting), every light (type,
   position, colour, energy, range, shadow, room), doors, room volumes,
   reflection probes, audio zones, markers, cover points, and the navmesh
   (bake parameters, polygon count, total area). Values are rounded to 1 mm
   and sorted, so two fingerprints can be compared as text.
2. **Golden captures.** The existing 13 fixed-pose captures (`--compare`),
   taken in a deterministic mode (fixed seed, light flicker frozen, particles
   off, TAA off), compared by per-image mean difference.
3. **Behaviour.** The M5.1 validation set, the 12-route navigation test
   (`--m4nav`), the checkpoint tests (`--m4cp`, `--rv_ammocp`, `--rv_cpx`),
   the door audit (`--rv_doors`) and the crawlway test (`--rv_crawl`).

All of these report through the M5.1 verdict system, so a stage cannot be
called done on a run that is INVALID or INCOMPLETE.

## Stages

Each stage is one pull request, leaves the game playable, and changes either
structure or behaviour, never both.

### Stage 0: safety net

**Done in v0.5.1 + stage 0; see `docs/REPORT_M52_STAGE0.md`.** As built:

* `--rv_fingerprint` writes the level fingerprint and compares it with
  `validation/baseline/substation_9b/fingerprint.txt` (19 sections, about
  2,900 lines, exact match; a numeric tolerance option exists for stage 1).
* `--rv_golden` takes 18 level-only captures covering every room and compares
  them with the stored references. Two departures from the outline above,
  both forced by measurement: the poses are a new set (the 13 `--compare`
  poses do not cover the M4 rooms and include actors), and SDFGI is switched
  off in the capture profile because it does not render repeatably.
* The level build draws its one random value from a seeded generator during
  validation runs; normal play is unchanged.
* `tools/validate.ps1 -Set regression` runs the M5.1 set, the fingerprint and
  golden comparisons twice each, seven deliberate-change runs that must fail,
  and the navigation, checkpoint (three kinds), door and crawlway tests.

Acceptance, as met:
* Two consecutive fingerprint runs of the unchanged game match the stored
  fingerprint exactly.
* Two consecutive golden runs match the stored captures within thresholds
  derived from eight repeat runs, and every deliberate visible change exceeds
  them.
* The regression set passes on the unchanged game, in the editor and in an
  exported validation build.

### Stage 1: freeze the level into a scene

**Done; see `docs/REPORT_M52_STAGE1.md` for results and for where the
implementation departs from the outline below.** In short: the facility is
`scenes/levels/substation_9b/substation_9b.tscn` plus 13 room scenes, written
by `tools/level_baker.gd`; `--level=baked` loads it and `--level=procedural`
(the default) builds it in code; `Level` is the shared contract, with
`LevelBuilder` and `BakedLevel` as its two implementations. Room volumes are
created by the bake tool, not by the builders, and spawn points, cover sources
and markers are still data on the level root rather than nodes.

Preparation (pure moves, no behaviour change):
* Promote the inner classes in `m4_objects.gd` (`HoldStation`, `BreakerLever`,
  `CapacitorStack`, `BlastDoor`, `SteamValve`, `AmmoCache`) to their own
  script files; a packed scene cannot reliably reference an inner class.
* Move build-time signal connections and lambdas into each object's `_ready`,
  and build-time values into exported properties, so they survive saving.
* Add the marker, spawn point, room volume, cover source and nav blocker
  scripts, and have the builders create those nodes alongside the data they
  already fill (`spawns`, `cover_props`, `Game.add_room`, `_nav_blocks`).

Then:
* Write `tools/bake_level.gd`. It runs the three builders, sets `owner` on
  every node, shares identical `BoxMesh` and `BoxShape3D` resources, saves the
  `MatLib` materials as `.tres` files, sorts nodes under one parent per room,
  and saves `substation_9b.tscn` plus one scene per room.
* Add `level.gd` implementing the contract, and keep `LevelBuilder`'s public
  fields working on top of it as a thin adapter, so `mission.gd`,
  `director.gd`, `main.gd` and the tests do not change in this stage.
* Add a `--level=procedural|baked` switch. Both paths exist for this stage.

Known hard part, to be settled by a short spike before the stage starts:
props are duplicated out of imported `.glb` scenes. Saving them naively embeds
a copy of each mesh in the level scene. The GLB import settings must write
meshes to their own resource files (or each kit piece becomes a small scene)
so the level references meshes instead of containing them.

Acceptance:
* Fingerprint of `--level=baked` equals `--level=procedural`: same collider,
  light, door, room, probe, marker and cover-point lists; navmesh polygon
  count equal and area within 0.5 %.
* Golden captures of the two modes are within the Stage 0 threshold.
* The extended validation set passes in both modes, in the editor and in an
  exported validation build.
* The level opens in the Godot editor and shows the whole facility.
* The level scenes contain no embedded mesh data, and the export is not
  larger than the 0.5.1 export by more than 5 %.
* Level load time is not longer than in procedural mode (same machine,
  healthy run, three runs each).

### Stage 2: rooms and components become the source

**Done; see `docs/REPORT_M52_STAGE2.md` (acceptance pass 4, section 10).**
Where the implementation departs
from the outline below: the component scenes were produced by extending the
conversion tool, not by a separate editor script; lamps became fixture scenes
with a small `LightFixture` script; cover sources, garrison posts, room
ambience and named places became nodes in the level scene; and the mission
still finds its objects through name tags on nodes (ids are stage 3).

* Make `baked` the default. Move the three builders and the bake tool to
  `tools/legacy_level/`, out of the export, still runnable for comparison.
* Replace each baked interactable subtree with an instance of a component
  scene carrying exported properties (id, room, locked, prompt, text). Done by
  a one-off editor script that matches nodes by group, then checked by
  fingerprint.
* Replace repeated light-plus-fixture groups with fixture scenes.
* Give each component `save_state()` and `load_state()`, and have the
  checkpoint code call them. Only the state that 0.5.1 already restores is
  restored; widening checkpoints is a separate, later change.

Acceptance:
* Fingerprint unchanged from Stage 1, apart from a documented list of node
  renames.
* Every interactable in the level is an instance of a scene in
  `scenes/components/`; none is built in code.
* Checkpoint tests pass; the restored state is field-for-field what 0.5.1
  restores.
* A designer can move a prop, re-aim a light and re-label a terminal in the
  editor and see it in game without touching a script (demonstrated on a
  scratch branch, not merged).

### Stage 3: the mission becomes data

**Done; see `docs/REPORT_M52_STAGE3.md` and `docs/MISSIONS.md`.** Where the
implementation departs from the outline below: stages complete on
*triggers* (a station's signal, an area hold, units down, a timer, or the
script), and waves and checkpoints follow triggers, which is what made one
runner serve two missions; the mission's places are `SpawnPoint` and
`LevelMarker` nodes added to the level scene; the test level lives in
`scenes/test/`.

* Add `MissionDef`, `MissionRunner` and `MissionScript`. Convert
  `_define_encounters()`, the stage transitions, the wave timers and the three
  checkpoints of `mission.gd` into `substation_9b_mission.tres`.
* Replace every position in `mission.gd` with a marker or spawn-point id.
* Replace the stage strings with one set of named constants, and remove the
  use of objective text as state (`mission.gd:519`).
* Keep the bespoke sequences as functions in `substation_9b_mission.gd`.

Acceptance:
* `--m4mission` passes with the same 18 required conditions as in M5.1, plus
  `--m4cp`, `--rv_ammocp`, `--rv_cpx` and `--m4ai`.
* The spawn roster (28 specs, 17 at start), wave timing and tunables are
  unchanged, shown by a dump of the mission definition before and after.
* No facility position literal remains in `scripts/mission/` or `scripts/core/`.
* A minimal test level (one room, one door, one hold station, one spawn) with
  a two-stage `MissionDef` runs to completion through the same runner with no
  change to runner code. This level is a test fixture and is not shipped.

### Stage 4: GameRoot

**Implemented; see `docs/REPORT_M52_STAGE4.md`.** Two departures from the
outline below: the level does not load on a thread by default (threaded
loading crashed the engine and is kept as an option, off), and the start-up
time was compared with stage 3, not with 0.5.1. Its acceptance pass was
stopped before the legacy-level set; the report says what was run.

* Replace the wiring in `main.gd._ready` with `game.tscn`, which loads the
  level and mission named by a `MissionDef`.
* Take the remaining facility values out of `main.gd`: particle heightfield
  from `Level.bounds()`, dust volumes as nodes in the rooms, navigation probe
  points from markers, flicker lights by group.
* Load the level on a thread behind the briefing, with a visible progress
  state. The briefing's shader warm-up stays as it is.

Acceptance:
* `main.gd` contains no coordinate literal and no room, door or station name.
* Validation set passes; the briefing flow test (`--rv_briefing`) passes.
* Time from launch to an interactive briefing is not longer than in 0.5.1.

### Stage 5: retire the builders, then use the editor

Only after two further milestones have passed with the baked level:

* Delete `tools/legacy_level/`.
* Editor work that the conversion makes possible, each as its own
  behaviour-changing pull request with its own before/after evidence:
  oriented colliders for rotated props (audit defect 13), occluders for the
  room shells, a baked navigation mesh, open door leaves as navigation
  obstacles.
* Rewrite `docs/ARCHITECTURE.md` for the new structure.

## What M5.2 does not include

New missions, enemy types or weapons; AI changes; a save-game system; a UI
rewrite; any art or audio change; moving the player or the Teslabot into
scenes (possible later, not needed for this goal).

## Risks

| Risk | Effect | Mitigation |
| --- | --- | --- |
| Baked scene embeds mesh data from the GLBs | Large, undiffable scene; slow loads | Spike before Stage 1; acceptance criterion on embedded data and export size |
| Builders are not deterministic | Fingerprints never match | Seed them in Stage 0; Stage 0 acceptance is determinism itself |
| Build-time state that does not serialise (lambdas, metadata, inner classes) | Baked objects load but do nothing | Preparation step of Stage 1; behaviour tests in both modes |
| Hidden dependence on builder field names in tests and AI | Breakage far from the change | Adapter keeps the old fields for Stage 1 and 2; removed only in Stage 3 |
| Scene files too large to review | Reviews become rubber stamps | One scene per room; fingerprints, not scene diffs, are the review evidence |
| Float differences between procedural and baked transforms | False fingerprint mismatches | Round to 1 mm; compare sorted lists |
| Validation on a degraded machine | False confidence or false alarms | M5.1 verdicts: INVALID is never accepted as a pass |

## Order and size

Stage 0 is small and should be done first and alone. Stage 1 is the largest
and carries most of the risk. Stages 2 and 3 are independent of each other
once Stage 1 has merged and can proceed in either order. Stage 4 depends on
both. Stage 5 waits.
