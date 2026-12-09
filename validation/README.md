# Validation references

This folder is hidden from Godot (`.gdignore`) and is not part of any export.
`tools/validate.ps1 -Set regression` compares the running game against what
is stored here. Background and measurements: `docs/REPORT_M52_STAGE0.md`.

## `baseline/substation_9b/`

| File | What it is | Compared how |
| --- | --- | --- |
| `fingerprint.txt` | Every collider, mesh, material, light, door, room, probe, label, decal, audio emitter, marker, spawn, cover point and the navigation mesh of the loaded level, one line each, rounded to 1 mm | exact text match per section |
| `golden/*.webp`, `golden/golden.json` | 18 level-only captures, one or more per room, taken in the deterministic capture profile; stored at 960x540, lossless | per image: mean difference <= 0.002 and worst 32x32 tile <= 0.5 (8-bit levels) |
| `doors_audit.txt` | What the door and object clearance audit finds (including the one known, accepted contact) | exact text match |
| `component_state.txt` | What every scripted node of the level holds after load: each script variable, the nodes it refers to, and what its signals are connected to (added in stage 1, recorded from the procedural level) | exact text match |

The fingerprint and the door audit do not depend on the machine. The golden
captures do: they are only comparable on the graphics adapter, driver,
renderer and engine version recorded in `golden.json`. On anything else the
golden runs end INVALID, which is neither a pass nor a defect.

## The two level modes

`tools/validate.ps1 -Level baked` runs the same set against the level loaded
from `scenes/levels/` instead of the level built in code. The references are
the same files. Three things differ, and all three are spelled out in the
runner and in `docs/REPORT_M52_STAGE1.md`:

* **One fingerprint line is expected to differ.** The baked level has 52 more
  plain grouping nodes (13 rooms, each a root with three groups). The run
  requires the census line `Level|Node3D` to differ by exactly 52 and compares
  everything else exactly.
* **Four golden poses are reported, not judged, against the stored set**
  (`g05`, `g06`, `g09`, `g13`: the three large halls). There, more lights want
  a large shadow map than the atlas has slots for, and which lights get them
  depends on the order the renderer holds its instances in. That order is not
  the same for a level built in code and a level loaded from scenes, and it
  could not be reproduced. The other 14 poses are judged as usual.
* **Three extra runs compare baked with procedural directly**, pose by pose,
  with every light given the same-sized shadow slot (`--golden_shadows=uniform`).
  All 18 poses are judged there, with the unchanged thresholds.

## Reading a failure

* Fingerprint: the run folder contains `fingerprint.txt` and
  `fingerprint_diff.txt`. Lines starting `-` exist only in the reference,
  `+` only in the current level. `git diff --no-index` on the two fingerprint
  files shows the same thing.
* Golden: the run folder contains the captures as `.webp`; `result.json` lists
  the mean and worst-tile difference of every pose and where the worst tile is.
* Doors: `doors_audit.txt` in the run folder, to diff against the reference.

## Recording new references

```powershell
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -RecordBaseline
```

Only when the level is meant to change (a moved prop, a new light) and the
change has been reviewed. The pull request that changes the level must contain
the regenerated references, so the reviewer sees the fingerprint diff. During
the M5.2 conversion the references are the specification: a structural change
that needs new references has, by definition, changed the level.

Golden captures also have to be recorded again after a graphics driver or
engine update on the reference machine. Do that from a commit whose
fingerprint run passes, so the pixels are known to show the same level.

Never raise the thresholds in `scripts/test/m52_tests.gd` to make a run pass.
They come from a measurement; if the measurement is out of date, repeat it and
record the new numbers in the report.
