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

The fingerprint and the door audit do not depend on the machine. The golden
captures do: they are only comparable on the graphics adapter, driver,
renderer and engine version recorded in `golden.json`. On anything else the
golden runs end INVALID, which is neither a pass nor a defect.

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
