# M5.2 stage 2: the scenes are the level

> **Status: complete.** Acceptance pass 4 (`dc7e520`, 11 December 2026) is
> clean in all three configurations: 33 of 33 runs on the exported build, 41
> of 41 from the editor, 29 of 29 on the legacy level, no engine error in any
> run. Sections 9a and 10 say what was open after the earlier passes and what
> became of each item, including the two that are explained but not proven.

Branch `m52-stage2-native-level`, on `m43-quality-pass` (which holds stage 1,
`8ba72b4`, since 10 December). Engine: Godot 4.7.2 stable, Forward+. Measurements are from one
machine (Intel Arc B580, Vulkan) and are not claims about other hardware.

Stage 1 was accepted with two documented deviations; the acceptance and one
correction to its report are recorded at the end of
`docs/REPORT_M52_STAGE1.md`. Its evidence folder is unchanged.

## 1. Result

The game now loads Substation 9-B from Godot scenes by default. The scenes
are the source of the level and are edited in the Godot editor. The code that
used to build the level is legacy tooling outside every export.

| Objective | State |
|---|---|
| Scene-based level is the default; scenes are the source | Done |
| Builders and bake tool in legacy tooling, outside the export | Done |
| Reusable interactable and lighting component scenes | Done: 17 scenes, 85 instances |
| Cover sources, spawn points, audio beds as editable nodes | Done; the mission does not read spawn points yet (stage 3) |
| Component-level checkpoint serialization, behaviour unchanged | Done; all three checkpoints hold in pass 4, in every configuration |
| No unnecessary resources in the export | Done: 28.8 MiB of unreachable assets excluded; there were no duplicates of the kind stage 1 described |
| Level edited in Godot without touching scripts | Demonstrated |
| Final acceptance validation | Done: pass 4, `dc7e520` (section 10) |

Things a reviewer should know before reading further:

* **The baked visual baseline is new and deliberately so.** The scene-based
  level has its own reference captures, recorded after the three remaining
  shadow-slot differences from stage 0 were inspected (section 5).
* **Checkpoint equivalence was measured, not argued** (section 6), and the
  measurement found one way in which a restart now differs from 0.5.1 in
  principle, though not in any state the game can reach.
* **Two defects were found by trying to use the editor for real** and fixed:
  the editor silently emptied every reverb zone's bus on save, and nothing
  would have noticed (section 7).
* **Stage 1's explanation of the export growth was wrong** (section 8).
* **Level load time against stage 1, same session:** equal on the exported
  build (720 ms and 727 ms), 7 % slower on the editor binary (section 10).
* **The graphics driver of the reference machine changed during the stage.**
  Capture references are now kept per driver; the original sets are
  untouched (section 10).

## 2. What changed

| Area | Before (stage 1) | Now |
|---|---|---|
| Default level | built in code; scenes behind `--level=baked` | scenes; the legacy builder behind `--level=procedural`, editor only |
| Builders and bake tool | `scripts/level/`, `tools/level_baker.gd` | `tools/legacy_level/` (every export excludes `tools/`) |
| Interactables | plain nodes copied into room scenes | instances of 13 component scenes |
| Lamps | a light and loose fixture meshes | instances of 4 fixture scenes (`LightFixture`) |
| Cover, garrison posts, ambience, named places | arrays and a table stored on the level root | `CoverSource`, `SpawnPoint`, `AudioBed`, `LevelMarker` nodes |
| Checkpoints | mission rebuilds the world from its flags | each object saves and restores itself; the mission keeps what belongs to no object |
| Node names | most top-level nodes auto-named (`Node3D_57`) | named after what they are (`server_rack`, `Box_wall_Collider`, `Sign_DANGER_11_kV`) |
| Scene files | as the bake tool wrote them | as the editor saves them: a save changes only what was edited |
| Validation | one reference set | frozen stage 0 set for lineage; own set for the scene-based level |
| Export | everything | 28.8 MiB of unreachable assets left out, guarded by an audit |

### Architecture

```
Level (scripts/level/level.gd)             the contract: doors, stations, markers, cover,
  BakedLevel (baked_level.gd)              navigation, ambience, component state
  LevelBuilder (tools/legacy_level/)       legacy; not exported

scenes/levels/substation_9b/substation_9b.tscn
  NavRegion, Dynamic
  13 room scenes        Static / Dynamic / Fixtures
  Markers  Cover  Spawns  Ambience
scenes/components/      17 scenes, 85 instances in the rooms
```

`BakedLevel.build()` creates nothing. In one pass over the scene tree it
registers rooms, markers, cover sources, posts, ambience beds and lamps, and
resolves the name tags through which the mission still finds its objects.
`main.gd` loads the legacy builder by path and only if the file exists, so an
export has no reference to it.

### Component library

`scenes/components/README.md` lists the scenes and the properties to set on an
instance. How they were made: the conversion tool takes each interactable and
each lamp the old code builds, writes the first of a kind as the component
scene (script properties reset to their defaults, nothing level-specific on
it), and replaces every one of them by an instance. Whatever an instance
differs in is stored on the instance; nothing is dropped. So the fingerprint
can show that the instances are what the code built.

| | Count |
|---|---|
| Component scenes | 17 (13 interactables, 4 lamps) |
| Instances | 85 |
| Instances that differ only in root properties | 43 |
| Instances with differences inside (stored with *Editable Children*) | 42: 40 lamps (colour, energy, range, angle of their light; bracket geometry of wall lamps) and 2 ammunition caches (collision box and part positions follow the crate's orientation) |

Where an object shows one of its properties, the script now applies it at
start (`refresh()`): a terminal's screen title, a room breaker's plate, a main
breaker's designation, a door's lock lamp, a cache's read-out. That is what
lets a designer change the property alone.

Not converted: lights without a fixture, emergency beacons (the mission owns
and creates part of them), signs, props. They are ordinary nodes.

## 3. Editing the level without touching scripts

Done on a scratch branch that is not part of this pull request, through the
editor's own API (the same calls the inspector and the 3D view make), then
saved with the editor:

1. the office terminal re-labelled (`title`, `lines`);
2. an office ceiling lamp re-aimed (fixture rotated 28 degrees);
3. the server rack and its collision body moved 1.2 m.

The saved scene differs from the committed one in **five lines**
(`captures/m52_stage2/editing/edit.patch`). No script changed. In the game
(`fingerprint_diff.txt` in the same folder):

* the terminal's prompt reads `[F] READ DUTY ROSTER` and its screen shows the
  new title;
* the spot light points along the new direction, its housing with it;
* the rack, its collider and the navigation mesh moved: the office's walkable
  area went from 172.58 to 172.00 m2;
* one cover point is gone, because the rack's cover box did not move with it.
  That is a limitation: cover boxes are separate nodes (section 9).

Editor screenshots before and after each edit, and the office in the game
before and after, are in `captures/m52_stage2/editing/`.

`docs/LEVEL_EDITING.md` is the working guide.

## 4. Equivalence with the level the code builds

Results are from acceptance pass 1 (`0bf5546`; section 10): the scene-based
level against the legacy builder in the same session and against the frozen
stage 0 references.

| Check | Rule | Result |
|---|---|---|
| Fingerprint against the legacy level, same session | exact, two node-count lines by a required amount | pass 1: held (20 sections exact, both lines by the required amount) |
| Fingerprint against stage 0 | every stage 0 line present, same two lines | pass 1: held, editor and export |
| Component state against the legacy level | every line present; one level variable differs by design | pass 1: held (0 lines missing or changed; 251 lines only in the scene-based level) |
| Captures against the legacy level, equal shadow slots | 18 poses, unchanged thresholds | pass 1: 18 of 18; worst pose mean 0.0004, tile 0.053 |
| Captures against stage 0 | 15 poses judged, 3 reported | pass 1: 15 of 15 judged, editor and export |
| Door and clearance audit against stage 0 | exact | pass 1: held, editor and export |

The two node-count lines of the census, and why:

| Line | Stage 0 | Now | Difference | Made of |
|---|---|---|---|---|
| `Level\|Node3D` | 670 | 847 | +177 | 52 room and grouping nodes (stage 1), 47 lamp fixtures, 4 containers, 74 cover sources |
| `Level\|Marker3D` | 0 | 28 | +28 | 9 named places, 10 garrison posts, 9 ambience beds |

The one state line that differs by design is the level's ambience table: the
legacy level keeps 13 entries including silent rooms and reverb-bus names it
never reads; the scene-based level has one entry per `AudioBed`. The players
that result are in the fingerprint and are identical.

The fingerprint gained a section in this stage (`reverb`, section 7). The
stage 0 file does not have it, which is why the comparison with stage 0 is
"every line present" and the exact comparison is the one against the legacy
level in the same session.

## 5. The baked visual baseline and the shadow-slot differences

Stage 1 left four poses that differ from the stage 0 captures because of how
the renderer hands out shadow-map slots. Stage 2 changed the scene tree again
(lamps became fixtures), so the first question was what they look like now.

| Pose | Stage 1: mean / worst tile | Stage 2: mean / worst tile | Limits |
|---|---|---|---|
| `g05_passage_to_hall` | 0.0246 / 1.50 | 0.0253 / 1.50 | 0.002 / 0.5 |
| `g06_hall_deep` | 0.0399 / 2.93 | 0.0390 / 2.93 | |
| `g09_pump_from_gallery` | 0.2054 / 16.13 | 0.0060 / 0.55 | |
| `g13_switchgear_from_gallery` | 0.0024 / 0.20 | within limits (0.0001 / 0.01 when first measured) | |

`g13` is now within the limits and is judged again. Three remain.

**Inspection** (`captures/m52_stage2/known_poses_shadow_atlas.jpg`: stage 0
reference, the scene-based level, and their difference times 8). In all
three the difference is confined to thin lines along shadow edges: railing
posts and the plinth edge in the hall, the pump bases in the pump station.
No surface is lit in one image and dark in the other, no shadow is missing,
no object differs. At full size the stage 0 capture shows a stair-stepped
shadow edge on the turbine plinth where the scene-based level has a smooth
one: the same shadow from a smaller slot. So the two levels differ in which
lights have the larger shadow maps, and in nothing else that can be seen.

**Decision taken.** The scene-based level has its own captures, in
`validation/baseline/substation_9b/scene_level/golden/`, recorded after that
inspection and after the fingerprint, component-state and cross-mode capture
comparisons had passed. All 18 poses are judged against them with the
unchanged thresholds. The stage 0 captures stay where they are and stay in
use as a lineage check (15 judged, 3 reported).

**What this does not cover.** As before, captures are taken with SDFGI off.
And the sensitivity that caused all this remains: after the editing
demonstration, in which one office lamp was turned, the captures of the pump
station and the switchgear hall moved by 0.004 and 0.002 mean (just over the
limit) although nothing in those rooms had changed. Anyone recording new
references after a lighting edit should expect that.

## 6. Checkpoints

### What changed

`save_checkpoint` stores `level.save_components()`: for every object that has
`save_state()`, what it returned. On a restart `load_components()` hands each
object its state back, and the object applies it.

| Object | Saves | Restores as |
|---|---|---|
| Door | `locked`, `lock_reason` | lock and lamp; never the swing (doors come back closed, as before) |
| Hold panel (lockdown, lift) | used or not | |
| Main breaker | closed or not | closed, lever down, lamps set, no effects |
| Relay console | powered; upload finished | finished: progress 1.0, screen red |
| Blast door | opened | open, no animation |
| Capacitor stack | destroyed | destroyed, no explosion |
| Ammunition cache | rifle and pistol stock | stock, read-out, lamp, cans |
| Steam valve | nothing | (0.5.1 restores nothing; the cooldown resets) |
| Room breaker panel | nothing | (0.5.1 does not keep a room's power cut across a restart) |

What stays in the mission, because it belongs to no single object: navigation
blockers at doors, the lockdown display, the position of the D3 leaf, and the
lighting states of the complication and the dead core.

### How equivalence was checked

Before any stage 2 change, a new test (`--rv_cpstate=<checkpoint>`) was run on
the stage 1 code: it plays the mission's own events up to a checkpoint (with
one ammunition cache partly and one fully emptied first), dies, restarts, and
writes the level fingerprint and the component state of the restored level.
Those six files are `validation/baseline/substation_9b/checkpoint_0_5_1/`:
what 0.5.1 restores, field by field. The test is repeatable to the line
(units are kept out of the restored scene and the alarm pulse is stopped, or
doors and beacons would differ by timing).

After the change, the same test must find every one of those lines in what
is restored now.

| Checkpoint | Pass 1, export | Pass 1, editor | Pass 4: export, editor, legacy level |
|---|---|---|---|
| `objectives` | held | held | held, held, held |
| `relay core` | held | **failed**: one reflection probe 2 mm off | held, held, held |
| `extraction` | held | held | held, held, held |

"Held" means both comparisons: exact against the scene-level reference, and
every line of the 0.5.1 dump present. The failure was the test, not the
restore: after a lighting change the mission nudges each reflection probe by
2 mm, staggered over 1.5 s, to make it capture again, and the dump caught
one mid-way. Worse, the references had been recorded the same way and held
one nudged probe each for two checkpoints, which pass 2 then exposed on a
differently loaded machine (all three configurations failed `extraction`).
The test now puts the probes back before reading the level, and the 0.5.1
references were recorded again from the stage 1 code (`e6a46a5`) with only
that correction: they differ from the earlier ones in one probe line in two
of six files. Pass 4 ran with the corrected test and references.

Lines that exist now and not in the 0.5.1 dumps are new variables and node
kinds (the labels a terminal and a breaker now refer to, markers, cover
sources and so on), plus the reverb lines of the fingerprint.

### A difference in principle

0.5.1 rebuilt the world from the mission's flags. With `power = 1` it closed
breaker A whichever breaker the player had closed. An object now restores
what it was. No checkpoint is taken with one breaker closed (the first
checkpoint needs both), so no restart can show the difference; it is noted
because "field-for-field" is true of every reachable state, not of every
conceivable one.

The test itself found the mirror image of this while it was being written:
it fired a panel's signal without marking the panel used, and 0.5.1's
flag-based restore papered over that where the new one did not. The test was
corrected to do what a real hold does.

## 7. Defects found by using the editor

**Reverb zones lost their bus on every editor save.** The four reverb buses
are created when the game starts. The editor does not know them, so on saving
a room it wrote each zone's `reverb_bus_name` back as empty: one save, and the
room has no reverb. Nothing reported it, and the level fingerprint did not
record reverb zones, so no check would have failed. Fixed: the bus name is
also stored as node metadata, which the editor keeps, and applied at load;
the fingerprint has a `reverb` section; the regression set compares the
fingerprint of the scenes with the legacy level directly. Verified by
opening and saving all 31 scenes in the editor and comparing afterwards.

**The first editor save rewrote every reference.** The bake tool's files had
no resource ids on their references; the editor adds them. A first save of
the office changed 65 lines for 5 lines of edits. All 31 scenes are now
committed as the editor saves them; the demonstration's diff is the 5 lines.
The editor save was checked to be lossless: apart from the ids and the
reverb property above, it changed nothing, and fingerprint, component state
and captures are unchanged.

**Packed arrays** (found in stage 1): the conversion tool now refuses a
packed array stored on a node, as a script variable or as metadata; the name
tags are plain arrays; and `--rv_scene_lint` reads every level and component
scene and fails on one. A fixture scene with a `PackedStringArray` proves the
lint fails when it should (`detect-scene-lint`).

## 8. Export contents

### Correction to stage 1

Stage 1 said the level's model meshes were in the export twice. They were
not. Measured on the stage 1 export (unpacked, 435.2 MiB in 1,617 files): the
imported model scenes are 1 to 5 KB each; one pair of files in the whole
export is byte-identical (a 1.3 MiB texture referenced by two materials of one
model). The 13.4 MiB by which stage 1 grew is the mesh data stored as
separate uncompressed files (32 MiB) instead of compressed inside the
imported scenes.

### What was removed

So there were no duplicates of that kind to eliminate. What the export did
carry was assets nothing can reach. `tools/export_audit/export_audit.py`
works that out from the files: the main scene, every path the shipped scripts
name (patterns and folder-plus-name included), and everything those depend
on. With the builders out of the export it found 44 files, 28.8 MiB:

| | In the export | What |
|---|---|---|
| `assets/textures/book_pattern/` | 16.0 MiB | a texture set no material uses |
| fire extinguisher model | 12.4 MiB | textures, mesh, materials; never placed |
| three kit meshes, two decal textures | 0.4 MiB | never placed |
| the level kits' imported scenes | under 0.1 MiB | only the legacy builders load them |

They are excluded in both export presets, not deleted. The audit runs in
`tools/build_release.ps1` and fails the build if the filter ever excludes
something the game can reach: `MatLib` skips a missing texture without a
message, so a wrong exclusion would otherwise only show as a material gone
flat.

| Build | Size | Against 0.5.1 (526.2 MiB) |
|---|---|---|
| Stage 1 release export | 539.6 MiB | +2.5 % |
| Stage 2 release export, built in pass 1 at `0bf5546` | 510.7 MiB (535,497,520 bytes) | -2.9 % |

The later commits changed test code and reference files only, neither of
which is in a release export; the release build of pass 2 at `a1abc36` has
the same size to the byte.

Not done: the two identical 1.3 MiB textures remain (their materials are
written by the importer), and the mesh files remain uncompressed.

## 9a. What was open after pass 2, and what became of it

1. **No clean acceptance pass.** Closed: pass 4 (section 10).
2. **Engine error during real play** (`The axis ... must be normalized`,
   2,373 times in one session, from `teslabot.gd` `_steer`). **Cause found,
   reproduced outside the game, fixed.** A unit turning toward a fixed
   direction with `Vector3.slerp` keeps halving the remaining angle. About
   12 s after it last turned, the cross product of the two directions is a
   subnormal number, the engine can no longer normalise the rotation axis,
   the turn stops making progress and the error repeats on every physics tick
   from then on. It needs a posted unit that turned away and came back, which
   a play session produces and the automated runs do not. The file is
   byte-identical back to 0.4.2, so the defect predates M5 and is unrelated
   to the level. `Teslabot.turn_toward` now finishes a turn once less than
   0.08 degrees remain; `--rv_stability` has two new conditions for it (14
   in total).
3. **`Parameter "scenario" is null`** on a scene reload (pass 2, once in each
   binary, in `checkpoint-ammo`). **Not reproduced**: not in three targeted
   repeats of that test, not in a minimal project that reloads a scene while
   reflection probes are re-capturing, and not in any of the 103 runs of
   pass 4. It is logged by the renderer when a reflection probe is still
   queued for capture as its scene is freed. The two runs it appeared in
   passed all their checks, in a session that ran at 22 FPS. It stays an
   engine message that a slow enough machine may show again; nothing in the
   game depends on it.
4. **Non-repeatable capture (`golden-2`) and a run that ended without a
   verdict (`slowframes`), pass 2.** *Correction, added in stage 3: the
   capture failure has since been reproduced to the digit and traced to the
   capture harness (reflection probes and shadow slots that depend on how
   long the game took to start); see `docs/REPORT_M52_STAGE3.md`, section
   4a. The paragraph below is what was known when stage 2 was accepted; the
   aborted `slowframes` run remains unexplained.* **Explained by
   circumstance, not proven.** Both fell within five minutes of the only change of Windows
   session state in a 16-hour window (Kernel-Power event 566, reason
   "InputAccelerometer", 10 December 07:48 local time): the moment the
   machine was picked up again after the night. Before and after it, the same
   runs repeat exactly, in every pass. Switching the display off in the
   middle of a capture run, twice, did **not** reproduce a difference, so the
   mechanism is not established; a session change itself cannot be triggered
   from a script without locking the owner's machine. What was done instead:
   the runner keeps display and machine awake for the length of a set, and a
   run during which the session state changed is listed as NOT ACCEPTED
   whatever it reports (`tools/validate.ps1`).
5. **Loading performance against stage 1.** Measured like for like
   (section 10).
6. **Editor overview screenshots.** Taken: `captures/m52_stage2/editor/`
   (the facility from above, a room, a component, an instance selected with
   its exported properties in the inspector).
7. **A local path is in the branch history.** Unchanged, by instruction:
   commit `d5593c0` holds work files containing the temporary folder path
   with the short form of the owner's Windows user name. They were scrubbed
   in `37ebc27` and removed after; removing the old commit needs a history
   rewrite, which is the owner's decision.

## 9. Remaining debt

Editor:

* Component scripts are not `@tool` scripts. In the editor's 3D view a
  terminal shows the component's default title, a door its default lamp
  colour; the game shows the real ones.
* Opening a scene with an instanced-mesh node logs
  `Instance count must be 0 to change the transform format` once; closing a
  scene tab logs a `get_node` message; closing the editor after opening many
  scenes logs `7 RIDs of type "Texture" were leaked`. None changes a file.
  Not investigated further.
* The editor rewrites `project.godot` when it opens the project (reorders it,
  drops entries equal to engine defaults). Unrelated to the level; do not
  commit that rewrite unreviewed.
* A cover box does not follow the prop it was made for, and a prop's
  collision body is a separate sibling (named `<prop>_Collider`); both must be
  moved with the prop.
* 42 instances keep their differences inside the instance. A lamp's colour or
  range is edited on the light node inside the fixture, not on the fixture.
* Flat-colour materials have names such as `flat_141617ff_0_80_0_40`, and
  nodes using them are named after them.

Game and tooling:

* The mission still finds its objects by name tags on nodes, and spawn posts
  are not yet what the mission spawns from. Both are stage 3.
* `N resources still in use at exit` appears at exit in a few runs, in both
  level modes (in pass 1: one run of the exported set and one of the editor set). It was there in stage 1. Not investigated.
* Navigation is baked at load, not stored.
* The bake tool is not byte-stable (the engine assigns new node ids), and
  running it discards editor edits. It is legacy; the header says so.
* Reference captures of the three large halls depend on the complete set of
  lights (section 5).
* The first intended edit to the level ends the lineage checks against
  stage 0; `validation/README.md` says what to do then.
* Godot 4.7.2 drops packed-array script properties of nodes on export. The
  lint guards the level and component scenes only.
* Room power cuts are not kept across a checkpoint, and the flag-based quirks
  of 0.5.1 are otherwise preserved. Stage 2 did not widen checkpoints.

## 10. Acceptance runs

**Pass 4 is the acceptance pass.** Four passes were started, each from a
fresh clone with the tree clean before and after and the exported build
verified against its commit. Evidence for passes 1, 2 and 4 is in
`captures/m52_stage2/acceptance/`.

| Pass | Commit | Exported, scenes (33 runs) | Editor, scenes (41) | Editor, legacy level (29) |
|---|---|---|---|---|
| 1 | `0bf5546` | all as expected | 40; `checkpoint-state-relay_core` failed | all as expected |
| 2 | `a1abc36` (test fix) | 30; `checkpoint-state-extraction` failed, `slowframes` ended without a verdict, `golden-2` failed | 40; `checkpoint-state-extraction` failed | 28; `checkpoint-state-extraction` failed |
| 3 | `96b768e` (test and reference fix) | interrupted after the build: no results | not run | not run |
| **4** | `dc7e520` | **all 33 as expected** | **all 41 as expected** | **all 29 as expected** |

Between pass 3 and pass 4 the code changed in three places: the robots' turn
(section 9a, item 2), the capture harness (reference sets per graphics
driver, below) and the runner (stay awake, session changes, `-Only`). The
scenes did not change. No run of pass 4 logged an engine error, and no
session change fell inside it.

What the failures were:

* **Checkpoint dumps** (pass 1 and pass 2): the probe-nudge timing described
  in section 6. Understood and corrected; all three hold in pass 4.
* **`slowframes` in pass 2** stopped after its first log line with no verdict
  and no error output. Windows logged a Kernel-Power event (id 566) within
  seconds of its start. Run twice afterwards on the same executable, it
  passed. See section 9a, item 4.
* **`golden-2` in pass 2**: two poses (`g01_dock` mean 0.064, `g06_hall_deep`
  0.004) differed in the second of two identical capture runs, four minutes
  after that event; `golden-1` had matched exactly. Three repeats afterwards
  matched. See section 9a, item 4: explained by circumstance, not proven.
  In pass 4 `golden-1` and `golden-2` gave the same worst mean to nine
  digits in both binaries.
* Pass 2 also logged `Parameter "scenario" is null`
  (`_render_reflection_probe_step`) once in `checkpoint-ammo`, in the export
  and in the editor. Not seen in pass 1 or pass 4. See section 9a, item 3.

What may be relied on: pass 4, for everything in this report.

The exported build cannot run the legacy builder, so the comparisons against
it are editor runs. `-Level procedural` runs the legacy level against the
frozen references: it shows the old code still builds what stage 0 recorded.

Build provenance is as in stage 1. Pass 1: validation executable built at
`0bf554614885f604aaeac6028a689d9b6f3a7579` from a clean tree, SHA-256
`22b68cd106021659215a312bfe88d1b803f51541560dbeb4298678d34c8041dc`, verified
by the runner. Pass 2: `a1abc366833071178cbe2c7763482da94d2b6cfc`, SHA-256
`5f00253bc4bee3335fe8b1356feb6013605a586f609603b9f3fe892ac4b6d802`. Pass 4:
`dc7e52030508f0ee067680e9640fda575dec4924`, SHA-256
`24c60479ef693b151aa0f798618160ea83e497ec47ca048d8f0d043796ef1621`.

Fresh clone (passes 1, 2 and 4): first import with 0 errors and 0 UID warnings;
`git status` clean after import, builds and all runs.

### The graphics driver changed

On 10 December the graphics driver of the reference machine was replaced
(Intel Arc, Vulkan API 1.4.335 to 1.4.359), between two restarts that day.
The capture harness refuses to compare against references from another
driver, so every stored comparison ended INVALID, as it should. Measured
with the stage 0 code on both: the new driver moves individual poses by up
to 0.0029 mean, above the 0.002 limit.

References are therefore kept per driver. A set recorded with another driver
is neither judged against nor overwritten; the set for the current driver
lives beside it (`validation/README.md`, "A new graphics driver"):

* `validation/baseline/substation_9b/golden_drivers/<driver>/` was recorded
  **by the stage 0 code** (`b4a43a4`, checked out in a second clone), so it
  is a stage 0 reference in the same sense as the original. Two further runs
  of that code matched it with a worst mean of 0.0001.
* `.../scene_level/golden_drivers/<driver>/` was recorded from the stage 2
  level at a commit whose fingerprint run passes.

On the new driver the stage 2 level matches the stage 0 set in 15 poses and
differs in the same three shadow-slot poses as before (section 5), with the
same magnitudes (worst mean 0.039). The frozen sets were not touched.

### Loading time

Stage 1 against stage 2, like for like: both validation exports built in the
same session from clean trees, the scene-based level in both, 7 runs each,
alternating. Median level-ready time in ms
(`captures/m52_stage2/load_times_stage1_vs_stage2.txt`):

| | Stage 1 (`8ba72b4`) | Stage 2 (`27718ca`) | |
|---|---|---|---|
| Exported build | 720 (702 to 804) | 727 (709 to 843) | +1 %, inside the spread |
| Editor binary | 1256 (1226 to 1310) | 1346 (1331 to 1453) | +7 %, 90 ms |

On the build that ships, stage 2 loads the level as fast as stage 1. From
the editor binary it is 90 ms slower; that was not investigated further (85
instanced component scenes are the obvious candidate).

The two earlier passes, for the record (median of 5,
`captures/m52_stage2/load_times.txt`): exported 712 and 743, editor 1323 and
1370, legacy level from the editor 1513 and 1588.

### Reuse of earlier evidence

The cause of the shadow-slot differences (content-neutral reordering moves
the same poses) was established in stage 1 and was not re-run. The packed
array bug was reproduced in stage 1 and not again. Everything else in this
report was measured on the stage 2 code.

## 11. Not done, by instruction

Within this stage the mission is unchanged apart from the checkpoint
hand-over in section 6 (stage 3 is a separate pull request). No gameplay content was added. `master` was not
touched, no pull request was merged and nothing was released.

## 12. How to reproduce

```powershell
# the regression set, from the editor (about 25 minutes)
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression

# the same on an exported build made from a clean tree
powershell -ExecutionPolicy Bypass -File tools\build_release.ps1 -Preset Validation
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression -Exe dist_validation\Breach_validation.exe

# the legacy level against the frozen references (editor only)
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression -Level procedural

# one run again, after a machine problem
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression -Only golden-2

# what the export carries
python -I tools\export_audit\export_audit.py --list
```
