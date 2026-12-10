# M5.2 stage 2: the scenes are the level

Branch `m52-stage2-native-level`, stacked on `m52-stage1-scene-conversion`
(`8ba72b4`). Engine: Godot 4.7.2 stable, Forward+. Measurements are from one
machine (Intel Arc B580, Vulkan) and are not claims about other hardware.

Stage 1 was accepted with two documented deviations; the acceptance and one
correction to its report are recorded at the end of
`docs/REPORT_M52_STAGE1.md`. Its evidence folder is unchanged.

## 1. Result

The game now loads Substation 9-B from Godot scenes by default. The scenes
are the source of the level and are edited in the Godot editor. The code that
used to build the level is legacy tooling outside every export.

{{RESULT_TABLE}}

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
* **Level load from the editor binary is still slower than the legacy
  builder**, as accepted in stage 1: {{EDITOR_LOAD_SENTENCE}}

## 2. What changed

| Area | Before (stage 1) | Now |
|---|---|---|
| Default level | built in code; scenes behind `--level=baked` | scenes; the legacy builder behind `--level=procedural`, editor only |
| Builders and bake tool | `scripts/level/`, `tools/level_baker.gd` | `tools/legacy_level/` (every export excludes `tools/`) |
| Interactables | plain nodes copied into room scenes | instances of 13 component scenes |
| Lamps | a light and loose fixture meshes | instances of 4 fixture scenes (`LightFixture`) |
| Cover, garrison posts, ambience, named places | arrays and a table stored on the level root | `CoverSource`, `SpawnPoint`, `AudioBed`, `LevelMarker` nodes |
| Checkpoints | mission rebuilds the world from its flags | each object saves and restores itself; the mission keeps what belongs to no object |
| Node names | 1,423 of 1,515 top-level nodes auto-named (`Node3D_57`) | named after what they are (`server_rack`, `Box_wall_Collider`, `Sign_DANGER_11_kV`) |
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

All of this was run from the editor in the final acceptance (section 10), the
scene-based level against the legacy builder in the same session and against
the frozen stage 0 references.

| Check | Rule | Result |
|---|---|---|
| Fingerprint against the legacy level, same session | exact, two node-count lines by a required amount | {{X_FP}} |
| Fingerprint against stage 0 | every stage 0 line present, same two lines | {{L_FP}} |
| Component state against the legacy level | every line present; one level variable differs by design | {{X_ST}} |
| Captures against the legacy level, equal shadow slots | 18 poses, unchanged thresholds | {{X_GOLD}} |
| Captures against stage 0 | 15 poses judged, 3 reported | {{L_GOLD}} |
| Door and clearance audit against stage 0 | exact | {{DOORS}} |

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
| `g05_passage_to_hall` | 0.0246 / 1.50 | {{G05}} | 0.002 / 0.5 |
| `g06_hall_deep` | 0.0399 / 2.93 | {{G06}} | |
| `g09_pump_from_gallery` | 0.2054 / 16.13 | {{G09}} | |
| `g13_switchgear_from_gallery` | 0.0024 / 0.20 | {{G13}} | |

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

{{CP_TABLE}}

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
| three kit meshes, two decal textures | 0.8 MiB | never placed |
| the level kits' imported scenes (24 files) | under 0.1 MiB | only the legacy builders load them |

They are excluded in both export presets, not deleted. The audit runs in
`tools/build_release.ps1` and fails the build if the filter ever excludes
something the game can reach: `MatLib` skips a missing texture without a
message, so a wrong exclusion would otherwise only show as a material gone
flat.

{{SIZE_TABLE}}

Not done: the two identical 1.3 MiB textures remain (their materials are
written by the importer), and the mesh files remain uncompressed.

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
  level modes ({{EXIT_MSG}}). It was there in stage 1. Not investigated.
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

Everything below is commit `{{COMMIT}}`, from a fresh clone, tree clean
before and after. Commits after it on this branch add this report and the
evidence folder only.

{{ACCEPT_TABLE}}

The exported build cannot run the legacy builder, so the comparisons against
it are editor runs. `-Level procedural` runs the legacy level against the
frozen references: it shows the old code still builds what stage 0 recorded.

Build provenance is as in stage 1: {{PROVENANCE}}

Fresh clone: {{FRESH}}

### Loading time

{{LOAD_TABLE}}

### Reuse of earlier evidence

The cause of the shadow-slot differences (content-neutral reordering moves
the same poses) was established in stage 1 and was not re-run. The packed
array bug was reproduced in stage 1 and not again. Everything else in this
report was measured on the stage 2 code.

## 11. Not done, by instruction

Stage 3 was not started: the mission is unchanged apart from the checkpoint
hand-over in section 6. No gameplay content was added. `master` was not
touched, no pull request was merged and nothing was released.

## 12. How to reproduce

```powershell
# the regression set, from the editor (about 35 minutes)
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression

# the same on an exported build made from a clean tree
powershell -ExecutionPolicy Bypass -File tools\build_release.ps1 -Preset Validation
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression -Exe dist_validation\Breach_validation.exe

# the legacy level against the frozen references (editor only)
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression -Level procedural

# what the export carries
python -I tools\export_audit\export_audit.py --list
```
