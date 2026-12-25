# Validation references

This folder is hidden from Godot (`.gdignore`) and is not part of any export.
`tools/validate.ps1 -Set regression` compares the running game against what
is stored here. Background and measurements: `docs/REPORT_M52_STAGE0.md`,
`docs/REPORT_M52_STAGE1.md`, `docs/REPORT_M52_STAGE2.md`.

There are two sets of references for Substation 9-B.

## `baseline/substation_9b/scene_level/`: the level the game ships

Recorded from the scene-based level (stage 2). This is what a regression run
compares with, and what `-RecordBaseline` writes.

| File | What it is | Compared how |
| --- | --- | --- |
| `fingerprint.txt` | Every collider, mesh, material, light, door, room, probe, label, decal, audio emitter, marker, spawn, cover point and the navigation mesh of the loaded level, one line each, rounded to 1 mm | exact text match per section |
| `golden/*.webp`, `golden/golden.json` | 18 level-only captures, one or more per room, taken in the deterministic capture profile; stored at 960x540, lossless | per image: mean difference <= 0.002 and worst 32x32 tile <= 0.5 (8-bit levels) |
| `component_state.txt` | What every scripted node of the level holds after load: each script variable, the nodes it refers to, and what its signals are connected to | exact text match |
| `checkpoint/checkpoint_<name>_fingerprint.txt`, `..._state.txt` | The fingerprint and the component state of the level right after a restart from each of the three checkpoints (`objectives`, `relay core`, `extraction`) | exact text match |

## `baseline/substation_9b/`: frozen history

Recorded from the level as the old code built it. Nothing writes here any
more. Until 2026-12-25 a regression run compared with these files as a lineage
check, to show that the scenes held what the code built. That lineage ended
with the furniture, light and sound pass of 23-24 December 2026 (see "When the
level is edited on purpose" below): the baked level is no longer compared with
`fingerprint.txt`, `golden/` or `checkpoint_0_5_1/`, and the `cross-*` runs
against the level built in code are gone. The files stay as history; only
`doors_audit.txt` is still compared, and `-Level procedural` (legacy tooling)
still uses the rest.

| File | Recorded | Used for |
| --- | --- | --- |
| `fingerprint.txt` | stage 0 | until 2026-12-25 `fingerprint-lineage`: every line must still be present; two node-count lines must differ by exactly the documented amounts. Now only with `-Level procedural` |
| `golden/` | stage 0 | until 2026-12-25 `golden-lineage`: 15 poses judged with the unchanged thresholds, 3 reported and not judged (below). Now only with `-Level procedural` |
| `doors_audit.txt` | stage 0 | `doors`: exact text match (the scene-based level produces the same audit) |
| `component_state.txt` | stage 1 | only with `-Level procedural` |
| `checkpoint_0_5_1/` | stage 2, with the stage 1 code, before any stage 2 change | until 2026-12-25 the 0.5.1 half of `checkpoint-state-*`: every line of what 0.5.1 restored must be present in what is restored now. Now only with `-Level procedural` |

The three poses that are reported and not judged against the stage 0 captures
are `g05_passage_to_hall`, `g06_hall_deep` and `g09_pump_from_gallery`. In
those halls more lights want a large shadow-map slot than the atlas has, and
which lights get one depends on the order in which the renderer came to know
them, which follows how the scene tree was put together. It is the same
content with a different shadow resolution on a few lights. The inspection is
in `docs/REPORT_M52_STAGE2.md`; the cause was established in
`docs/REPORT_M52_STAGE1.md`.

Until 2026-12-25, three more comparisons ran from the editor against the level
built in code in the same session (`cross-*`): the captures with every light
given an equal shadow slot (all 18 poses judged), and the component state line
by line. They needed the legacy builder, which is not in an export, and were
retired with the lineage.

The fingerprint, the state dumps and the door audit do not depend on the
machine. The golden captures do: they are only comparable on the graphics
adapter, driver, renderer and engine version recorded in `golden.json`. On
anything else the golden runs end INVALID, which is neither a pass nor a
defect.

## What a validation run starts from

Since M5.3A the project's start scene is the main menu. A validation run
(`--autotest`, `--bench`) changes to `scenes/game.tscn` at once and never
shows it. It also runs "sandboxed": `Settings` reads no settings file, writes
none and does not move or resize the window, so a run does not depend on what
the player of that machine has chosen (before M5.3A a run read the player's
field of view, sensitivity and quality).

## Headless runs (M6.0)

`tools/validate.ps1 -Set logic -Headless` compares the level fingerprint, the
component state and the checkpoint dumps with these references without a GPU
(the dummy renderer of `--headless`), and CI does so on every pull request.
Two things differ from a run with a renderer, and nothing else:

* **MultiMesh bounds.** The dummy renderer keeps a MultiMesh's instance
  buffer but reports no bounds, so every headless fingerprint used to differ
  from the references in the one `multimeshes` line (audit BR-42). Headless,
  and only headless, the fingerprint rebuilds those bounds from the instance
  buffer as the renderers do; the result matches the recorded references to
  the millimetre. A level built in code (`-Level procedural`) fills its
  MultiMesh through the renderer only, so its fingerprint cannot be taken
  headless: those runs are in the "rendering" category.
* **No pictures.** Golden captures are not taken (the runs are listed as
  SKIPPED and never count as passed), and a logic test's incidental
  captures are listed under `captures_skipped` in its `result.json`.

References are never recorded headless (`-RecordBaseline -Headless` is
refused), and a headless pass is not GPU validation.

## `fixtures/`

Small inputs for runs that must fail. `scene_lint/` holds a scene whose node
stores a packed array; `detect-scene-lint` expects the lint to refuse it.

## Reading a failure

* Fingerprint, component state, checkpoint dumps: the run folder contains the
  text and a `*_diff.txt`. Lines starting `-` exist only in the reference,
  `+` only in the current level.
* Golden: the run folder contains the captures as `.webp`; `result.json` lists
  the mean and worst-tile difference of every pose and where the worst tile is.
* Doors: `doors_audit.txt` in the run folder, to diff against the reference.
* Scene lint: the log names the scene, the node and the property.

## Recording new references

```powershell
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression -RecordBaseline
```

Only when the level is meant to change (a moved prop, a new light) and the
change has been reviewed. It writes `scene_level/` only. The pull request
that changes the level must contain the regenerated references, so the
reviewer sees the fingerprint diff.

### A new graphics driver

Captures are comparable only with references from the same adapter and driver;
a run against a set from another driver ends INVALID. The driver of the
reference machine changed on 10 December 2026 (Vulkan API 1.4.335 to 1.4.359),
which moves individual poses by up to 0.003 mean, more than the 0.002 limit.

A set recorded with another driver is neither judged against nor overwritten.
The set for the current driver lives beside it, and the capture run picks it
up by itself:

```
baseline/substation_9b/golden/                       stage 0, driver 1.4.335 (frozen)
baseline/substation_9b/golden_drivers/<driver>/      stage 0 code, later drivers
baseline/substation_9b/golden_uniform_drivers/<driver>/   the same with equal shadow slots
baseline/substation_9b/scene_level/golden/           scene-based level, driver 1.4.335
baseline/substation_9b/scene_level/golden_drivers/<driver>/
```

The sets for driver 1.4.359 were recorded with the capture harness as
corrected in M5.2 stage 3 (below): the two frozen sets were recorded with the
harness as it was, and cannot be recorded again on a driver that no longer
exists here.

To add a driver:

* `golden_drivers/<driver>/` must be recorded **by the stage 0 code**, or it
  is not a stage 0 reference: check out commit `b4a43a4` in a second clone,
  apply `golden_drivers/stage0_harness_correction.patch` (the capture
  harness correction and nothing else: it touches one test script), import,
  and run it with
  `-- --autotest --rv_golden --write_golden=<this repository>/validation/baseline/substation_9b/golden_drivers/<driver>`.
  Run it again with `--golden=` on that folder to see that it repeats.
* `golden_uniform_drivers/<driver>/` likewise, with `--golden_shadows=uniform`
  added to both commands. It is what `golden-lineage` compares with.
  The folder name is the adapter name and API version in lower case with
  everything but letters, digits and dots replaced by `_`; a run against the
  frozen set prints the name it looks for.
* `scene_level/golden_drivers/<driver>/` is written by `-RecordBaseline`, or
  by `--rv_golden --write_golden=<...>/scene_level/golden` alone, from a
  commit whose fingerprint run passes, so the pixels are known to show the
  same level. An existing set from another driver is kept.

The sets for `intel_r_arc_tm_b580_graphics_1.4.359` were recorded this way on
11 December 2026; a further run of the stage 0 code matched each with a worst
mean of 0.0002 or less.

### Supplementary sets: NVIDIA RTX Spark N1X (12 December 2026)

Recorded on the Windows ARM64 test machine (ASUS ProArt P14, NVIDIA driver
621.14) after the door-frame correction (commit `7a376c3`), with
`-RecordBaseline` from validation builds of commit `302f800`:

| Set | Renderer | Package that uses it |
| --- | --- | --- |
| `scene_level/golden_drivers/nvidia_rtx_spark_n1x_6144_core_blackwell_rtx_gpu_12_0/` | Direct3D 12 | Windows ARM64 (default renderer) |
| `scene_level/golden_drivers/nvidia_rtx_spark_n1x_6144_core_blackwell_rtx_gpu_1.4.357/` | Vulkan 1.4.357 | Windows x64 (under emulation there) |

They supplement the Intel sets and replace nothing. There are no NVIDIA sets
for the stage 0 references (`golden_drivers/`, `golden_uniform_drivers/`),
so on NVIDIA `golden-lineage` ends INVALID.

**Needs the Intel Arc B580:** the Intel sets of `scene_level/` (`golden/`,
`golden_drivers/intel_r_arc_tm_b580_graphics_1.4.359/`) were recorded before
the door-frame correction. On that machine `golden-1`, `golden-2` and
`golden-late-start` will fail on the poses that show a door frame until the
set for its driver is recorded again there (`-RecordBaseline`, which writes the
set of the driver it runs on). `golden-lineage` on that machine judges 13 of
18 poses (see [lineage_exceptions/](lineage_exceptions/README.md)).

### What the capture harness had to learn (stage 3)

Three things made a capture depend on how the game happened to start, each
found by a run that failed without the game having changed:

* **Reflection probes** capture the level once, one after another, over the
  first hundred or so frames. How many of those frames fall before the
  capture profile takes effect (units removed, flicker frozen) depends on the
  machine. The harness now takes the probes out and puts them back inside
  the profile, so they capture from nothing in scene order, as at load.
* **Shadow slots** are kept by the light that got them, and the renderer
  re-fits a slot only once it is half a second old by the clock. The first
  pose therefore showed what the player's camera had seen before the profile
  took over, and for how long. The harness empties the shadow atlas inside
  the profile (except when all slots are the same size), and holds every
  pose for at least 0.8 s before capturing it.
* `--golden_pre_frames=<n>` draws n more frames before the profile; the run
  `golden-late-start` uses it to show the result no longer depends on that.

Because lights are held in a different order in the level built in code and
in the scenes, slots of different sizes can never be made to match between
the two. `golden-lineage` and `cross-golden` therefore give every light the
same-sized slot on both sides and judge all 18 poses.

Never raise the thresholds in `scripts/test/m52_tests.gd` to make a run pass.
They come from a measurement; if the measurement is out of date, repeat it and
record the new numbers in the report.

## When the level is edited on purpose

The first intended edit to the scenes ends the lineage: the level no longer is
what the old code builds, and `fingerprint-lineage`, `golden-lineage`, the
`cross-*` runs and the 0.5.1 half of `checkpoint-state-*` will fail for that
reason alone. That is the moment to retire them: remove those runs from the
regression set in `tools/validate.ps1` in the same pull request as the edit,
say so in its description, and leave the frozen files in place as history.
Until then they stay, because they are what proves the conversion.

Alternatively an approved edit can be excused exactly, so the lineage keeps
judging everything else: see [lineage_exceptions/](lineage_exceptions/README.md).
The door-frame correction of 12 December 2026 was handled that way.

**Done on 2026-12-25.** The furniture, light and sound pass of 23-24 December
2026 (decals, lights, sound emitters, colliders and new materials in every
room of Substation 9-B) changed hundreds of lines the stage 0 and 0.5.1
references hold. The owner chose to end the lineage rather than excuse the
pass line by line. `fingerprint-lineage`, `golden-lineage`, the `cross-*` runs
and the 0.5.1 half of `checkpoint-state-*` were removed from the regression
set, the frozen files were kept, and the references of the scene-based level
were recorded again on the Intel Arc B580 (driver 1.4.359), which also replaced
that driver's captures from before the door-frame correction. From now on an
intended edit only needs `-RecordBaseline` in the same pull request.

The arms locker in the level draws a new four-digit code at every start, and
a note shows it. The state dump leaves both `code` variables out, and the
fingerprint writes the note's text as `<code>`, so the references repeat.
