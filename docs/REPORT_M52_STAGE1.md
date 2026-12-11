# M5.2 stage 1: the facility as Godot scenes

Branch `m52-stage1-scene-conversion`, stacked on `m52-stage0-safety-net`
(`b4a43a4`). Engine: Godot 4.7.2 stable, Forward+. All measurements below were
taken on one machine (Intel Arc B580, Vulkan); nothing here is a claim about
other hardware.

Stage 1 is a conversion, not a redesign. Substation 9B now exists in two
forms that are meant to be the same level:

* **procedural** (`--level=procedural`, still the default): built in code,
  exactly as before;
* **baked** (`--level=baked`): loaded from
  `scenes/levels/substation_9b/substation_9b.tscn` and 13 room scenes that can
  be opened and edited in the Godot editor.

The Stage 0 references (`fingerprint.txt`, `golden/`, `doors_audit.txt`) and
the comparison thresholds are unchanged. One reference file was added
(`component_state.txt`), recorded from the procedural level.

## Summary of results

All runs below are of commit `86efb54`, from a fresh clone, on the regression
set (`tools/validate.ps1 -Set regression`). "As expected" means every run
ended with the exit code and verdict the set expects, including the runs that
must fail (the harness self-tests and the deliberate perturbations).

| Configuration | Runs | Result |
|---|---|---|
| Exported validation build, procedural | 28 | all as expected |
| Exported validation build, baked | 31 | all as expected |
| Editor binary, procedural | 28 | all as expected |
| Editor binary, baked | 31 | all as expected |

| Criterion | Result |
|---|---|
| Whole facility visible and editable in the editor | Yes (screenshots) |
| All 13 rooms as scenes | Yes |
| Fingerprint, baked against the Stage 0 reference | Exact, except one structural line with a required exact difference |
| Component state, baked against procedural | Exact |
| Golden captures, procedural against Stage 0 | 18 of 18 |
| Golden captures, baked against Stage 0 | 14 of 18 judged and matching; 4 reported, not judged |
| Golden captures, baked against procedural, equal shadow slots | 18 of 18 |
| Model meshes embedded in scenes | 0 |
| Material objects, procedural / baked | 122 / 122 |
| Export size against 0.5.1 (526.2 MiB), limit +5 % | 539.6 MiB, +2.5 % |
| Level load, exported build, baked against procedural | 682 ms against 749 ms (median of 5) |
| Level load, editor binary, baked against procedural | 1198 ms against 1150 ms (median of 5) |
| New engine errors | None attributable to the conversion; see "Engine messages" |

One criterion is met only with a documented deviation and one is met in the
exported build but not in the editor. They are listed first so that they are
not missed:

1. **Four of the 18 reference captures differ between baked and the stored
   Stage 0 set** (section "The four golden poses"). The cause is identified,
   reproduced in the procedural level without changing its content, and the
   two modes match in all 18 poses when that cause is removed. The stored
   references and thresholds were not touched; the four poses are reported,
   not judged, in baked mode. This needs the owner's sign-off.
2. **Level load time** (section "Loading time"): met in the exported build (baked is about 9 % faster), **not met when run from the editor binary** (baked is about 4 % slower).
Export size is within the limit (+2.5 % against a 5 % allowance).

## What was built

| Piece | Where | What it is |
|---|---|---|
| Level contract | `scripts/level/level.gd` | Base class `Level`: the data and queries the game, mission and tests use (`door`, `door_ids`, `station`, `marker`, `cover_sources`, `placed_nodes`, `room_names`, `bounds`), navigation baking, nav blocking, room lights, audio beds |
| Procedural implementation | `scripts/level/level_builder.gd` | Now `extends Level`; construction code unchanged in behaviour |
| Baked implementation | `scripts/level/baked_level.gd` | Root script of the level scene; wires the loaded nodes back into the contract |
| Mission state | `scripts/level/expansion_state.gd` | The part of `Expansion` that lives after construction; `Expansion` extends it |
| Mission objects | `scripts/level/objects/*.gd` | Six classes that were inner classes of `m4_objects.gd`; scenes cannot refer to inner classes. `m4_objects.gd` keeps the old names as aliases |
| Room root | `scripts/level/room_volume.gd` | `RoomVolume`: name, bounds, order |
| Bake tool | `tools/level_baker.gd` | Turns the code-built level into scenes; run with `-- --bake-level` (needs a window) |
| Model resources | `tools/glb_external_resources.gd` | Sets the 24 level model files to keep their meshes and materials as separate files |
| Scenes | `scenes/levels/substation_9b/` | Level scene, 13 room scenes, 92 materials, 2 shaders, `bake_report.json` |

`main.gd` chooses the mode from `--level=`. The node names `Level` and
`Mission` are unchanged.

### Scene layout

```
Level (BakedLevel)
  NavRegion        navigation region; mesh is baked at load, as before
  Dynamic          empty at rest; runtime objects are added here
  dock … core      13 RoomVolume scenes, each:
    Static         walls, floors, props; source of the navigation mesh
    Dynamic        doors, terminals, mission objects
    Fixtures       lights and other non-colliding fixtures
```

Each top-level object of the code-built level is filed under the room that
contains the centre of its bounds (nearest room when outside all of them).
Objects that hold references to each other are kept in the same room.

### How references survive

The procedural level keeps its doors, stations, breakers and so on in script
variables. The bake tool records each one as a tag on the node
(`<sequence>|<path>`, for example `000015|level/_nav_blocks/blast`), and
`BakedLevel` reads the tags back in sequence order. This keeps dictionary and
list order the same as in the code-built level, which matters to the mission
and to the tests. References between objects are ordinary exported node
paths.

### What is still not editable as nodes

Spawn points, cover sources and the audio-bed table are data on the level
root (visible in the inspector), not nodes. The plan's outline had them as
marker nodes. Turning them into nodes changes how the game reads them and
was left for Stage 2, where the game switches over to the baked level.

## Mesh-embedding investigation

Question from the plan: when a node from an imported model is saved into a
scene, is its mesh copied into the scene?

**Yes, by default.** Imported model scenes hold their meshes inside the
imported `.scn`. Packing an instance whose scene link has been cleared writes
every mesh into the new scene; a first unmodified bake produced a level of
several hundred megabytes.

**Remedy used:** the importer option that saves each mesh to its own file
(`assets/models/meshes/<model>/<mesh>.res`), set for the 24 model files the
level uses. The baked scenes then refer to those files (989 references, 0
embedded). The bake tool fails if it meets a model mesh that is not a file.

**Second finding: materials.** With meshes in files, each mesh file carried
its own copy of its materials: 121 material objects for 28 distinct
materials. The importer's material extraction was turned on as well, so
materials are separate shared files (`assets/models/materials/`). After
that the procedural level holds 122 material objects, the same as before the
change, and none are stored inside mesh files.

**Consequence that must be known:** once these options are set, the importer
treats the generated mesh and material files as inputs. A clone without them
fails to import (5,750 errors when tried). They are therefore committed:
278 mesh files (33 MB) and 133 material files (269 KB). Re-importing produces
byte-identical files.

## Regression protection

### What is compared

| Check | Reference | Rule |
|---|---|---|
| Level fingerprint (19 sections: nodes, transforms, meshes, materials, collision, lights, navigation, doors, rooms, spawns, cover …) | Stage 0 `fingerprint.txt`, unchanged | Exact text, tolerance 0 |
| Component state (every script variable of every scripted level node, the nodes it refers to, signal connections) | `component_state.txt`, new, recorded from procedural | Exact text |
| Golden captures (18 poses) | Stage 0 `golden/`, unchanged | Mean 0.002, tile 0.5, unchanged |
| Cross-mode captures (18 poses, baked against procedural in the same session) | Produced in the run | Same thresholds |
| Door and clearance audit | Stage 0 `doors_audit.txt`, unchanged | Exact text |
| Behaviour suites (mission, navigation, checkpoint, doors, AI, combat, …) | Their own assertions | Unchanged |

### Fingerprint: one structural line

The baked level matches the Stage 0 fingerprint exactly except for one line:
the count of plain `Node3D` nodes is 722 instead of 670. The difference is 52:
13 rooms, each with a root and three grouping nodes. The runner does not
ignore the line; it requires the difference to be exactly 52
(`--fp_structural=census:Level|Node3D:52`) and compares every other line
exactly. No numeric tolerance is used anywhere in the fingerprint.

### Serialization problems found and fixed

Each of these was caught by the fingerprint, the component-state check or a
behaviour suite, and each was fixed in the conversion, not in the check:

* Node references declared as stored-only were saved as copies of the node.
  They are now exported node paths.
* The blast door's body was saved at the origin; its rest position is
  re-applied on load.
* A headless bake lost instanced-mesh data. The tool refuses to run headless.
* Shader materials were saved with default parameter values written out,
  which changed their identity. Unset parameters are left unset.
* The navigation blockers and the door order were not restored. Both are now
  tagged with sequence numbers.
* The level's shared materials were loaded twice (once from files, once
  created at run time). The level now registers its material files with the
  material library.
* On a fresh checkout, line-ending conversion changed multi-line label text
  and shader source. `.gitattributes` now pins scene, resource and shader
  files.

### The four golden poses and the shadow atlas

**What differs.** In baked mode, 14 of the 18 poses match the stored Stage 0
captures within the unchanged thresholds. Four do not:
`g05_passage_to_hall`, `g06_hall_deep`, `g09_pump_from_gallery`,
`g13_switchgear_from_gallery`. These are the views into the three large
halls. Measured differences are in `captures/m52_stage1/` (the `golden-1`
results of the baked runs).

**Why.** Godot renders the shadows of spot and omni lights into one shared
texture, the shadow atlas. The atlas is split into four quadrants, and each
quadrant into a fixed number of equal slots; the project uses the engine's
default split (4, 4, 16 and 64 slots). A light is given a slot sized for how
large it is on screen. When more lights want a large slot than there are
large slots, the later ones get a smaller slot or, if none is free, displace
another light. "Later" is the order in which the renderer holds its light
instances, and that order follows how the scene tree was assembled: node by
node in code for the procedural level, room scene by room scene for the baked
level. The content of the two levels is the same (fingerprint and component
state match); the order in which the renderer came to know the lights is not.
In the three large halls, and only there, enough shadow-casting lights are in
view for that order to decide which lights get the sharper shadow.

**Evidence that this is the cause and not a content change.**

* The same four poses, and no others, change in the *procedural* level when
  its content is left alone and only the renderer's instance order is
  disturbed (`--perturb=mesh_reenter`, `--perturb=light_order`). Both leave
  the fingerprint unchanged.
* With every quadrant split into 16 equal slots (64 slots of one size), so
  that order cannot decide a slot's size, baked and procedural match in all
  18 poses under the unchanged thresholds.
* Three attempts to make the baked level reproduce the procedural order
  (re-adding lights in recorded order, in three variants) did not reproduce
  it and were removed again.

**What is a validation-profile change and what is normal rendering.** These
must not be confused:

| | Shadow atlas split | Used for | Changes what players see |
|---|---|---|---|
| Normal play, both modes | Engine default (4, 4, 16, 64) | The game | n/a: this is the shipped behaviour, unchanged by Stage 1 |
| Stage 0 capture profile | Engine default, same as play | `golden-1/2` against the stored references | No |
| Cross-mode capture profile (`--golden_shadows=uniform`) | 16, 16, 16, 16 | `golden-cross-*` only | No: it exists only inside the test harness, behind a command-line flag that is read only by the capture code, and is not in the release build |

Nothing in Stage 1 changes how shadows are rendered in the game. No project
setting, quality preset or light was altered; the fingerprint (which covers
every light's properties and the environment) confirms it. The uniform split
is a measuring instrument: it removes the one input that differs between the
modes so that everything else can be compared pixel for pixel.

**What it means for normal rendering.** In normal play, with the default
split, the baked level's three large halls will give the large shadow slots
to a different subset of lights than the procedural level does. Visible
effect: for some lights in those halls, shadow edges are somewhat sharper or
softer than in the other mode. Geometry, light positions, colours,
energies and ranges are identical. Neither allocation was authored: in
Stage 0 the same halls already depended on build order, which is why
content-neutral perturbations move them. The 14 other poses are unaffected
in normal rendering.

**How the runner treats it.** In baked mode the four poses are still compared
with the stored set and their numbers are printed and stored, but they are
not judged (`--golden_known=`); the 14 others are judged as before. The
cross-mode runs judge all 18. In procedural mode nothing changed: all 18
poses are judged against the stored set. The stored captures were not
regenerated and no threshold was changed.

**What the cross-mode check does not prove.** It shows that the two levels
render alike when shadow slots are handed out equally. It does not show that
every frame of normal play is identical, and in the three halls it is not.
Accepting Stage 1 means accepting that difference. If the owner wants the
baked level's default-split captures to become the reference for those four
poses, that is a decision for Stage 2, when the baked level becomes the
source; it was deliberately not taken here.

### Limits of the captures

As in Stage 0, the reference captures are taken with SDFGI off, because
SDFGI is not repeatable from run to run. The captures therefore do not
protect the look of indirect light. The fingerprint does cover the
environment settings and every light's properties.

The fingerprint's material signature does not include detail-texture
properties. No level material uses them at present.

## Problems found only in the exported build

The exported validation build found two things the editor runs could not:

* **Terminal text was missing in the baked level.** Godot 4.7.2 drops
  packed-array script properties of nodes (`PackedStringArray`,
  `PackedInt32Array`) when an export converts a text scene to binary;
  reproduced in a two-file project. Typed arrays survive. The five log
  terminals stored their text as `PackedStringArray`, so the exported baked
  level had terminals with titles and no text. `terminal.gd` now uses
  `Array[String]`. The five lines of `component_state.txt` that print that
  value were re-recorded from the procedural level (the file is new in this
  stage; no Stage 0 reference was touched). No other packed-array script
  property is stored in the level scenes; the bake tool should refuse them,
  which is noted as a follow-up.
* **"Invalid UID" warnings (245 per run)** appeared in an export made from
  the long-lived working copy. They came from that copy's stale UID cache and
  do not occur in a build from a fresh clone, which is what the results below
  use.

## The exported build is tied to the commit

An earlier acceptance pass in this stage ran against a stale executable,
because the build had aborted and an older file was still in place. That
pass was discarded, and the tooling now prevents it:

* `tools/build_release.ps1` fails if the export exits non-zero, logs an
  error, leaves an executable older than the build, or produces one that does
  not start. It writes `BUILD_INFO.json` beside the executable: commit, whether
  the tree was clean, size and SHA-256.
* `tools/validate.ps1 -Exe` runs nothing (exit 2) unless the executable's
  SHA-256 matches `BUILD_INFO.json`, the preset is the validation preset, the
  build came from a clean tree at the repository's current commit, and the
  tree is still clean. `-AllowUnverifiedExe` overrides this and says so in
  the output. Each run set stores `executable.json`.

For the results in this report: the validation executable was built in a
fresh clone at `86efb54919c92957691004bbf908252fa95e0b1c`, tree clean,
SHA-256 `9ee6689dea5fa7026ed59be6f75cd079ab0009d121fd32f8b5dd13210c980cdd`,
and both exported run sets record `"verified": true` against that commit
(`captures/m52_stage1/exported_*/executable.json`,
`BUILD_INFO_validation.json`). Commits after `86efb54` on this branch add
only this report, other documentation and the evidence folder, none of which
is in the exported game.

## Cosmetic variation

In normal play the procedural level seeds its random generator from the
clock, and one thing visibly depends on it: the yaw of office chairs. The
baked level is baked with the fixed reference seed, records the range on each
chair, and applies a fresh random yaw at load when not under test. Under test
both modes use the reference seed. No other cosmetic randomness was found in
the level.

## Resource sharing

Measured by the fingerprint run's sharing report, in the loaded level:

| | Procedural | Baked |
|---|---|---|
| Mesh instances | 1,634 | 1,634 |
| Distinct meshes | 880 | 700 |
| Distinct material objects | 122 | 122 |
| Materials stored inside model mesh files | 0 | 0 |
| Distinct collision shapes | 340 | 266 |
| Model meshes embedded in scenes | n/a | 0 |

The baked level has fewer distinct meshes and shapes because the bake tool
merges identical primitive boxes and shapes within a room (619 to 400 meshes,
337 to 263 shapes at bake time). Their content is unchanged, which the
fingerprint confirms.

## Export size

| Build | Size | Against 0.5.1 |
|---|---|---|
| 0.5.1 release export (M5.1) | 526.2 MiB | |
| Stage 1 release export (`Breach.exe`) | 539.6 MiB (565,795,536 bytes) | +13.4 MiB, +2.5 % |
| Stage 1 validation export | 539.8 MiB (565,986,344 bytes) | |

The plan allows +5 %. The growth is the level's model meshes, which now exist
as separate files as well as inside the imported model scenes, plus the level
scenes themselves. Because the procedural builders still load the model
scenes, both copies ship until Stage 2 removes one path.

## Loading time

Time from creating the level to the end of its `build()` call, as recorded by
the game (`level_ready_ms`). Five runs per mode, modes alternating, one
session, commit `86efb54`. Raw values are in
`captures/m52_stage1/load_times.txt`.

| | Procedural | Baked | Baked against procedural |
|---|---|---|---|
| Exported build, median (min to max) | 749 ms (739 to 757) | 682 ms (675 to 690) | 9 % faster |
| Editor binary, median (min to max) | 1150 ms (1133 to 1181) | 1198 ms (1196 to 1216) | 4 % slower |

The plan's criterion is that the baked level does not load slower. That holds
in the exported build, which is what players run: there the scenes are
binary. It does not hold when the project is run from the editor binary,
where the scenes are parsed from text. The ranges do not overlap in either
case, so both differences are real on this machine. This is one machine and
one session; it is not a general performance claim.

## Fresh clone

Everything in the summary table was produced from a fresh clone of
`86efb54` (checked out without `captures/`, which the game does not read):

* first import: 0 errors, 0 UID warnings;
* validation build made from that clone, tree clean;
* all four regression configurations run from that clone;
* `git status` clean after the import, the builds and all runs.

## Editor

The level scene and the room scenes open in the Godot 4.7.2 editor. The
screenshots in `captures/m52_stage1/` were taken by the editor itself (a
temporary plugin, not in the repository, saved the editor window's image):

* `editor_level.jpg`: the level scene, 13 rooms in the scene tree, level
  properties in the inspector;
* `editor_level_top.jpg`: the same scene from above;
* `editor_room_control.jpg`: one room scene on its own.

Opening the scenes logs two engine messages that do not occur in the game:
`Instance count must be 0 to change the transform format` (once per
instanced-mesh node when the editor loads it) and a `get_node` message when a
scene tab is closed. Neither changes the saved scene.

A room scene opened on its own shows only that room, at its place in the
facility, and without the level's environment, so it looks flat-lit.

**Opening the editor used to change the textures.** With the import files
as they were, the editor re-imported 127 textures on first open (its "used in
3D" detection) and compressed them on the GPU, which gives slightly different
texels than the headless import the references were made with. All 18
captures then failed in both modes until the textures were re-imported
headlessly. The 127 import files are now committed in the state the editor
leaves them (`detect_3d/compress_to=0`, one line each, no other setting
changed), so the detection does not fire. Checked: texture checksums are
identical before and after opening the level in the editor, and the
procedural captures pass.

Still true: the editor rewrites `project.godot` when it opens the project
(reorders it and drops entries equal to engine defaults). That file was
hand-written before Stage 1 and is not part of the conversion, so it was
left alone; do not commit that rewrite without checking it.

## Engine messages

* Game runs, both modes, editor and exported: no script errors, no load
  errors, no UID warnings.
* One exit-time message, `N resources still in use at exit`, appeared in 3 of
  the 118 runs (once each in exported procedural, exported baked and editor
  baked, in three different, unrelated tests). It occurs in procedural mode
  too and after the test has ended. Whether it predates Stage 1 was not
  established; it was not investigated further.
* Editor only: the two messages described under "Editor".

## Deviations, limitations and risks

* **Golden poses**: four poses not judged against the stored set in baked
  mode (above). Needs sign-off.
* **Shadow allocation differs in play** between the modes in the three large
  halls (above).
* **Generated files in Git**: 33 MB of meshes. Changing a model means
  committing its regenerated mesh files. Some file names contain non-ASCII
  characters, inherited from the models' mesh names.
* **The baked scenes are a snapshot.** A change to the builders does not
  reach the baked level until it is re-baked, and a change made in the editor
  does not reach the builders. Until Stage 2 picks one as the source, the
  equivalence checks are what keeps them together.
* **Editing and the checks.** Any real edit to the baked scenes will, as
  intended, fail the fingerprint. Stage 2 has to decide how the references
  move once the scenes become the source.
* **Shader identity** in the fingerprint depends on the shader source bytes,
  including line endings; this is now pinned in `.gitattributes`.
* **Navigation** is still baked at load in both modes, from the same
  geometry; the result is identical. Storing the navigation mesh in the scene
  was not done.
* **Re-baking needs a window.**
* **Re-baking is not byte-stable.** The content comes out the same, but the
  engine gives nodes new internal ids, so a re-bake rewrites most lines of
  the room scenes. For the terminal fix the five scene lines were edited
  directly instead.
* **Packed-array script properties are lost on export** (above). The bake
  tool does not yet refuse them.
* Unrelated legacy defects were not touched, including the one known door
  contact recorded in `doors_audit.txt`.

## Not done, by instruction

Stage 2 and Stage 3 were not started. The procedural builders are intact and
remain the default. `master` was not modified, no PR was merged and nothing
was released.

## How to reproduce

```powershell
# both modes, editor binary
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression -Level baked

# exported validation build
powershell -ExecutionPolicy Bypass -File tools\build_release.ps1 -Preset Validation
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression -Level baked -Exe <path to Breach_validation.exe>

# re-bake the scenes from the code-built level (not headless)
& $godot --path . -- --bake-level
```

## Acceptance and correction (added 2026-12-10, with stage 2)

Nothing above this line was changed after the stage 1 review, and the
evidence in `captures/m52_stage1/` is as it was delivered.

**Accepted.** Stage 1 was accepted by the project owner on 2026-12-10 with
two documented deviations:

1. the shadow-atlas allocation differences in the four golden poses
   `g05_passage_to_hall`, `g06_hall_deep`, `g09_pump_from_gallery` and
   `g13_switchgear_from_gallery` (section "The four golden poses and the
   shadow atlas");
2. the level-load time from the editor binary, 1198 ms against 1150 ms for
   the level built in code, 48 ms slower (section "Loading time"); in the
   exported build the scene-based level was the faster of the two.

**Correction.** The section "Export size" explains the 13.4 MiB growth by
saying that the level's model meshes exist twice in the export, as separate
files and inside the imported model scenes. That is wrong. Measured during
stage 2 on the stage 1 export: the imported model scenes are 1 to 5 KB each
and refer to the mesh files; the meshes are not in them. The whole export
contains one pair of byte-identical files (a 1.3 MiB texture). The growth
came from the mesh data now being stored as separate, uncompressed resource
files (32 MiB) where it had been stored compressed inside the imported
scenes. The measured sizes in that section are correct; the explanation was
not checked before it was written. `docs/REPORT_M52_STAGE2.md` has the
measurement.
