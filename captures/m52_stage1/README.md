# M5.2 stage 1 evidence

Results behind `docs/REPORT_M52_STAGE1.md`. All from commit `86efb54`, fresh
clone, one machine (Intel Arc B580). Local paths are replaced by `<work>` and
`<home>`.

| Path | What |
|---|---|
| `exported_procedural/`, `exported_baked/` | Regression set on the exported validation build: `summary.txt` (the runner's table), `summary.json`, `executable.json` (which executable, which commit), every run's `result.json`, and the logs of the fingerprint, component-state and golden runs |
| `editor_procedural/`, `editor_baked/` | The same on the editor binary |
| `BUILD_INFO_validation.json`, `BUILD_INFO_release.json` | What the build script recorded for the two exports |
| `load_times.txt` | Level load time samples |
| `known_poses_shadow_atlas.jpg` | The four poses that differ from the stored references in baked mode: stored reference, baked with the default shadow split, their difference times 8, then procedural and baked with the uniform split |
| `editor_level.jpg`, `editor_level_top.jpg`, `editor_room_control.jpg` | The level scene and one room scene open in the Godot editor |

Runs that are expected to fail (`selftest-*`, `detect-*`) are part of the set;
`summary.txt` shows the expected and the actual outcome of each.
