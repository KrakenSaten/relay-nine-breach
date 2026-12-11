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
more. A regression run still compares with these files, as a lineage check:
it shows that the scenes hold what the code built.

| File | Recorded | Used for |
| --- | --- | --- |
| `fingerprint.txt` | stage 0 | `fingerprint-lineage`: every line must still be present; two node-count lines must differ by exactly the documented amounts |
| `golden/` | stage 0 | `golden-lineage`: 15 poses judged with the unchanged thresholds, 3 reported and not judged (below) |
| `doors_audit.txt` | stage 0 | `doors`: exact text match (the scene-based level produces the same audit) |
| `component_state.txt` | stage 1 | only with `-Level procedural` |
| `checkpoint_0_5_1/` | stage 2, with the stage 1 code, before any stage 2 change | `checkpoint-state-*`: every line of what 0.5.1 restored must be present in what is restored now |

The three poses that are reported and not judged against the stage 0 captures
are `g05_passage_to_hall`, `g06_hall_deep` and `g09_pump_from_gallery`. In
those halls more lights want a large shadow-map slot than the atlas has, and
which lights get one depends on the order in which the renderer came to know
them, which follows how the scene tree was put together. It is the same
content with a different shadow resolution on a few lights. The inspection is
in `docs/REPORT_M52_STAGE2.md`; the cause was established in
`docs/REPORT_M52_STAGE1.md`.

From the editor, three more comparisons run against the level built in code
in the same session (`cross-*`): the captures with every light given an equal
shadow slot (all 18 poses judged), and the component state line by line. They
need the legacy builder, which is not in an export.

The fingerprint, the state dumps and the door audit do not depend on the
machine. The golden captures do: they are only comparable on the graphics
adapter, driver, renderer and engine version recorded in `golden.json`. On
anything else the golden runs end INVALID, which is neither a pass nor a
defect.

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
baseline/substation_9b/scene_level/golden/           scene-based level, driver 1.4.335
baseline/substation_9b/scene_level/golden_drivers/<driver>/
```

To add a driver:

* `golden_drivers/<driver>/` must be recorded **by the stage 0 code**, or it
  is not a stage 0 reference: check out commit `b4a43a4` in a second clone,
  import it, and run it with
  `-- --autotest --rv_golden --write_golden=<this repository>/validation/baseline/substation_9b/golden_drivers/<driver>`.
  Run it twice more with `--golden=` on that folder to see that it repeats.
  The folder name is the adapter name and API version in lower case with
  everything but letters, digits and dots replaced by `_`; a run against the
  frozen set prints the name it looks for.
* `scene_level/golden_drivers/<driver>/` is written by `-RecordBaseline`, or
  by `--rv_golden --write_golden=<...>/scene_level/golden` alone, from a
  commit whose fingerprint run passes, so the pixels are known to show the
  same level. An existing set from another driver is kept.

`golden_drivers/intel_r_arc_tm_b580_graphics_1.4.359/` was recorded this way
on 11 December 2026; two further runs of the stage 0 code matched it with a
worst mean of 0.0001.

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
