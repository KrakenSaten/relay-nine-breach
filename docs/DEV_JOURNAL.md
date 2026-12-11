# Development journal

Newest entry first. Each entry says what was done, what was found, and exactly
where to continue. Reports (`docs/REPORT_*.md`) hold the results; this file
holds the state of the work between them.

## How to continue (always current)

* Assignment: finish M5.2 stage 2, then stage 3 (data-driven missions), then
  stage 4 (GameRoot), each as its own stacked draft pull request; then the
  foundation consolidation (release build, M5.3 and M6 plans).
* Rules that do not change: never weaken a check to pass; frozen references
  are never written; no force-push, no history rewrite, no merges, no
  releases; the legacy builders stay until stage 5; one GPU test at a time.
* Branches: `m52-stage2-native-level` (PR #4) -> `m52-stage3-mission-data`
  -> `m52-stage4-game-root`. Default branch `m43-quality-pass`.
* Validation: `tools/validate.ps1 -Set regression` (editor),
  `-Exe dist_validation\Breach_validation.exe` (export, after
  `tools/build_release.ps1 -Preset Validation` from a clean tree),
  `-Level procedural` (legacy level). `-Only <wildcard>` repeats single runs.

**Next step:** see the top entry below.

---

## 2026-12-11 (2): stage 2 accepted

* Load time, stage 1 against stage 2 in one session: exported 720 and
  727 ms, editor 1256 and 1346 ms.
* Editor screenshots taken from inside the editor (a temporary plugin saves
  the editor window's own viewport; no screen capture):
  `captures/m52_stage2/editor/`.
* **Acceptance pass 4, `dc7e520`, fresh clone: 33/33 exported, 41/41 editor,
  29/29 legacy level, no engine error, no session change.** Evidence in
  `captures/m52_stage2/acceptance/pass_4_dc7e520/`.
* Report, plan and evidence index updated; PR #4 marked ready for review.

Next step: stage 3 on `m52-stage3-mission-data` (branched from the accepted
stage 2 head). Code is written and parses; nothing has been run yet. First
runs: `--rv_mission_def`, the mission fixture, `--m4mission`, then the
references of the scene-based level have to be recorded again (the level
gained 45 marker nodes) and the full regression set run.

## 2026-12-11 (1): stage 2 open defects

State at start: `b4d0734`, clean, PR #4 draft; no clean acceptance pass.

Done:

* **Steering error** (`The axis ... must be normalized`, `teslabot.gd`
  `_steer`). Cause found and reproduced outside the game: a unit that turns
  toward a fixed direction with `Vector3.slerp` keeps halving the remaining
  angle; about 12 s after it last turned, the cross product of the two
  directions is a subnormal number and the engine cannot normalise the
  rotation axis. From then on the turn makes no progress and the error
  repeats every physics tick. It needs a unit that has turned away from its
  post and come back, which the automated runs never do, and the code is
  unchanged since 0.4.2, so it predates M5. Fixed in `Teslabot.turn_toward`
  (finish the turn below 0.08 degrees); checked by two new conditions in
  `--rv_stability`.
* **Graphics driver changed** on the reference machine on 10 December
  (Vulkan API 1.4.335 -> 1.4.359, between the two reboots that day). Every
  stored capture comparison therefore ended INVALID. The driver moves poses
  by up to 0.003 mean (limit 0.002). References are now kept per driver
  (`validation/README.md`, "A new graphics driver"); the old sets are
  untouched. The stage 0 set for the new driver was recorded by the stage 0
  code (`b4a43a4`) and repeats (worst mean 0.0001, twice). The stage 2 level
  matches it in 15 poses with the same three known shadow-slot poses.
* **Non-repeatable capture and aborted run of pass 2.** Both fell within
  minutes of the only Windows session-state change (Kernel-Power 566,
  reason "InputAccelerometer", 10 December 07:48 local) in a 16-hour window:
  the moment the machine was picked up again after the night. Switching the
  display off during a capture run (twice) did not reproduce a difference, so
  the mechanism is not established; a session change cannot be triggered from
  a script without locking the owner's machine. Mitigation in the runner:
  it keeps display and machine awake, and a run during which the session
  state changed is NOT ACCEPTED whatever it reports.
* **`Parameter "scenario" is null`.** Seen once per binary in pass 2 only, in
  `checkpoint-ammo`, in a session running at 22 fps. Not reproduced in three
  targeted runs nor in a minimal project that reloads a scene while probes
  re-capture. It is logged by the renderer when a reflection probe is still
  queued for capture as its scene is freed; the run it appeared in passed all
  its checks. Left as an engine message, counted under `engine_errors.other`.
* **Checkpoint-dump tests**: all three pass on the scene level (12 checks
  each) and on the legacy level (6 each), through the runner.

Next step: same-session load-time comparison of the stage 1 and stage 2
exports; editor screenshots; one full acceptance pass (export, editor,
legacy) from a fresh clone; report section 9a/10 update; mark PR #4 ready.
