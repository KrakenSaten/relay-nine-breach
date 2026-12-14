# Development journal

Newest entry first. Each entry says what was done, what was found, and exactly
where to continue. Reports (`docs/REPORT_*.md`) hold the results; this file
holds the state of the work between them.

## How to continue (always current)

* State: the default branch `m43-quality-pass` holds M5.2 (pull requests #4
  to #6, tag `v0.5.2`), M5.3A (#7, 0.5.3), M5.3B (#8, tag `v0.5.4`), M5.3C
  robot AI (#9) and the native Windows ARM64 package (#10), both at version
  0.5.5 (no tag), the independent audit (#11,
  `docs/audits/2026-12-14/`) and the SILENT OUTBREAK concept (#12,
  `docs/concepts/SILENT_OUTBREAK.md`, not authorised for implementation).
  No release was published.
* In progress: **M6.0 engineering foundation** on
  `m6.0-engineering-foundation` (one draft pull request, not merged):
  headless CI, release integrity, checkpoint fidelity, optional local
  telemetry, repository hygiene. Record and audit remediation:
  `docs/milestones/M6.0_ENGINEERING_FOUNDATION.md`. Version stays 0.5.5.
* Open defects, debt and validation gaps: `docs/KNOWN_ISSUES.md` (the 0.5.2
  record, with M6.0 corrections marked) and the M6.0 document. Owner
  decisions (licence, rights holder, names, signing): `docs/OWNER_DECISIONS.md`.
* Policy (owner, 11 December 2026): no complete acceptance pass is required
  before or during M5.3; the full suites are not run for it. Since M6.0 the
  GPU-independent suite runs in CI on every pull request and every push to
  the default branch (`tools/validate.ps1 -Set logic -Headless`). The
  GPU-dependent runs (golden captures, frame-time and input runs, a
  graphical run of the exported build) still need a GPU machine.
* Rules that do not change: never weaken a check to pass; frozen references
  are never written; no force-push, no history rewrite; the legacy builders
  stay until stage 5; one GPU test at a time; `GameRoot.threaded_loading`
  stays off; references are never recorded headless.
* Validation: `tools/validate.ps1 -Set logic -Headless` (any machine, no
  GPU), `-Set regression` (editor, GPU machine),
  `-Exe dist_validation\Breach_validation.exe` (export, after
  `tools/build_release.ps1 -Preset Validation` from a clean tree),
  `-Level procedural` (legacy level). `-Only <wildcard>` repeats single runs.
  A whole pass from a fresh clone: `tools\acceptance_pass.ps1`.

**Next step:** see the top entry below.

---

## 2026-12-14: M6.0, engineering foundation

* Branch `m6.0-engineering-foundation` from `8979ba1`; one draft pull
  request. Engineering only: no gameplay, level, visual or audio change.
* Done: CI on pushes to the default branch; the GPU-independent suite runs
  headless in CI (captures headless-safe, a SKIPPED verdict, a narrowly
  scoped correction for the dummy renderer's MultiMesh bounds); release
  metadata from one version (ARM64 presets corrected); Release builds
  refuse a dirty tree, missing checks or tree drift; the export audit runs
  after the import, follows string resource paths and tests itself;
  actions pinned by SHA, Godot hashes committed and re-checked on every
  run; checkpoints keep the stage clock, fired timers and door leaves;
  mission definitions validated at load; optional local telemetry
  (`docs/TELEMETRY.md`); personal paths scrubbed.
* Not done, and why: everything that needs a GPU (golden captures, the
  frame-time, input and briefing-flow runs, a graphical run of the exported
  build, ARM64 on real hardware), the owner decisions, and BR-03/08/09
  (deferred by scope). Details and the remediation matrix:
  `docs/milestones/M6.0_ENGINEERING_FOUNDATION.md`.
* Next: owner review of the pull request; the GPU validation pass on the
  separate workstation; then M6.1.

---

## 2026-12-11 (10): M5.3B merged; M5.3C, robot AI and combat

* M5.3B: the owner played 0.5.4 and accepted it. Pull request #8 merged into
  `m43-quality-pass` as `fdd10b5`, tagged `v0.5.4`. No release. Entry (9)
  below describes it as not merged; that was its state then.
* M5.3C on `m53c-robot-ai`: three difficulty levels that change behaviour
  and forgiveness (never the units' health), chosen in the operations panel;
  four temperaments shown by colour and voice; the committed charge, state
  colours and state sounds; the overcharge rush; corrections to flanking,
  room-entry state, cover release and wreck simulation.
* Checked with `tools/dev/bot_check.gd` (15 conditions) and single runs of
  the existing set. No full suite. Pictures in `captures/m53c/`.
* Release build 0.5.5 made for a manual session; not published.

**Where to continue**

1. The owner plays 0.5.5 on each difficulty. Balance was set without
   playing: adjust `scripts/core/difficulty.gd` and
   `scripts/ai/bot_profile.gd` from that session first.
2. Review and merge the M5.3C pull request (not merged without approval).
3. The rest of `docs/PLAN_M53.md` (its status table).

## 2026-12-11 (9): M5.3A merged; M5.3B, gameplay and immersion

* M5.3A: the owner played 0.5.3 ("testet OK") and approved the merge. Pull
  request #7 merged into `m43-quality-pass` as `471e6c3`. No tag, no release.
  Entry (8) below describes it as not merged; that was its state then.
* M5.3B on `m53b-gameplay-immersion`: movement (acceleration by case, jump
  buffer, step-up, mantle), the view drawn between physics ticks, viewmodel
  recoil, inertia and light, true-spread crosshair, damage direction
  markers, checkpoints that keep the operator's state and dark rooms,
  simulated time for the units' timers, the loadout duplication fixed.
  Physics stays at 120 Hz.
* Checked with `tools/dev/play_check.gd` (20 conditions) and single runs of
  the existing set. No full suite. Pictures and numbers in `captures/m53b/`.
* Release build 0.5.4 made for a manual session; not published.

**Where to continue**

1. The owner plays 0.5.4. Movement feel, the climb and the recoil were set
   without playing: adjust the constants at the top of `player.gd` and
   `weapon.gd` from that session first.
2. Review and merge the M5.3B pull request (not merged without approval).
3. The rest of `docs/PLAN_M53.md` (its status table).

## 2026-12-11 (8): M5.3A, the PC experience

* The requirement of entry (7) below, "one complete acceptance pass before
  the first code change", is superseded by the owner's instruction for
  M5.3A. Entry (7) is left as written; `docs/KNOWN_ISSUES.md` section 0 says
  what the decision does and does not change.
* Built on `m53a-pc-experience`: main menu scene in front of the game,
  mission launch, credits, exit; settings rebuilt (window modes, resolution,
  V-Sync, frame limit, six graphics options beside the presets, four volume
  groups, mouse and aiming sensitivity, rebindable keys); pause, loadout and
  end screens restyled; return to the main menu. Four interface and input
  defects of the 0.4.5 audit fixed (9, 11, 12, pause clock).
* Checked with the quick set, six single regression runs and a one-off
  settings check; pictures in `captures/m53a/`. No full suite.
* Found on the way: the stage 3 and stage 4 evidence folders were never in
  the repository (`.gitignore`). Added, unchanged.
* Release build 0.5.3 made for a manual session; not published.

**Where to continue**

1. The owner plays 0.5.3; anything found there comes first.
2. Review and merge the M5.3A pull request (not merged without approval).
3. The rest of `docs/PLAN_M53.md`: its status table says what M5.3A covered.

## 2026-12-11 (7): M5.2 accepted and consolidated

* The owner played build 0.5.2 (`a1d2d27`) and accepted it, together with
  the documented validation limitations and main-thread level loading, as
  the internal development baseline.
* `docs/KNOWN_ISSUES.md` added: decisions, validation gaps, open defects and
  debt in one place.
* Pull requests #4, #5 and #6 merged in order into `m43-quality-pass` with
  merge commits; history and evidence kept, stage branches kept. Tag
  `v0.5.2` on the last merge. No regression suite was run for the merge.

**Where to continue**

1. One complete acceptance pass of the default branch
   (`docs/KNOWN_ISSUES.md`, section 2) before the first code change.
2. M5.3, in the order of `docs/PLAN_M53.md`, one behaviour change per pull
   request, each branched from the default branch.

## 2026-12-11 (6): closeout

* The stage 4 acceptance pass (`e481b75`, fresh clone) was stopped on
  instruction after two of three sets: exported 38 of 39 (a test defect,
  fixed), editor 45 of 47 (two engine crashes).
* The crashes were heap corruption from threaded level loading with loader
  sub-threads. The level now loads on the main thread by default
  (`GameRoot.threaded_loading` off). Restart, checkpoint, mission and
  briefing runs repeated on the rebuilt exported build (`a1d2d27`): passed,
  apart from one mouse-hover condition once in three briefing runs.
* Release build 0.5.2 from the fresh clone at `a1d2d27`
  (`dist/BREACH_0.5.2/`, not committed, not published), started for a manual
  session.
* Pull requests: #4 (stage 2, ready), #5 (stage 3, draft), #6 (stage 4,
  draft), stacked in that order.

**Where to continue**

1. Play the 0.5.2 build; anything found there outranks the list below.
2. One complete acceptance pass of `m52-stage4-game-root`, including the
   legacy-level set: `tools\acceptance_pass.ps1 -WorkDir <new folder>`.
   Nothing else may render while it runs, and the mouse should stay off
   the game window during `briefing-flow`.
3. Decide about threaded loading: leave it off, or find the engine fault
   (start with `use_sub_threads` and the textures the level scene pulls in).
4. Review and merge #4, #5, #6 in order.
5. Then `docs/PLAN_M53.md`.

## 2026-12-11 (5): stage 4 implemented

Branch `m52-stage4-game-root`, on top of stage 3.

* `scenes/game.tscn` + `scripts/game_root.gd` replace `main.tscn`/`main.gd`:
  threaded level loading behind a loading screen, level effects from
  markers, failure handling, restart cleanup. Report:
  `docs/REPORT_M52_STAGE4.md`.
* First runs passed at once: `gameroot` (12), missing mission (exit 3),
  test mission (16), briefing flow (27, now counted), `--m4mission` (18),
  fingerprint lineage, legacy level start.
* Baselines recorded again for the scene-based level: fingerprint, state,
  checkpoint dumps (six new markers) and captures (one pose, shadow slot;
  with equal slots all 18 poses match stage 0, worst mean 0.0002).
* Version 0.5.2. Architecture document rewritten; `docs/PLAN_M53.md` and
  `docs/ROADMAP_M6.md` added; `tools/acceptance_pass.ps1` added.

Next step: one acceptance pass of this branch from a fresh clone
(`tools\acceptance_pass.ps1 -WorkDir <new folder>`); it covers stage 3's
code as well, which has no fresh-clone pass of its own after the harness
correction. Then the release build from that clone
(`tools\build_release.ps1 -Preset Release`), sections 5 and 7 of the two
reports, and the pull requests.

## 2026-12-11 (4): the capture harness, corrected

The first acceptance pass of stage 3 (`978248c`) failed `golden-1` on the
exported build (one brightness level over 1 % of two poses) and was stopped.
Investigated before retrying:

* Captures depended on how many frames, and how much time, passed before the
  capture profile took effect. Reproduced on purpose with
  `--golden_pre_frames`; 60 extra frames give stage 2 pass 2's failure to
  the digit. Causes: reflection probes capturing during start-up; shadow
  slots fitted to the player's first view (the renderer re-fits a slot only
  after 500 ms by the clock).
* Tried and rejected: re-capturing probes with `UPDATE_ALWAYS` (captures a
  second generation of reflections, unlike a fresh load); re-enabling each
  light's shadow (does not free the slot); waiting out the re-fit before the
  profile (the dock stays bistable).
* Kept: probes hidden and shown inside the profile; shadow atlas resized and
  restored inside the profile, except with `--golden_shadows=uniform`
  (resizing there left a light without a shadow in one of the two levels);
  every pose held 0.8 s.
* All per-driver capture sets recorded again; the stage 0 sets by the stage
  0 code plus `golden_drivers/stage0_harness_correction.patch`.
  `golden-lineage` now uses equal slots and judges 18 poses.
  New run `golden-late-start`.
* Capture runs through the runner: 9 of 9 (scene level), 4 of 4 (legacy).

Next step: the acceptance pass of stage 3 again, from a fresh clone.

## 2026-12-11 (3): stage 3 implemented

Branch `m52-stage3-mission-data`, from the accepted stage 2 head.

* `scripts/core/mission.gd` is replaced by `scripts/mission/` (runner and
  data classes), `substation_9b_mission.tres` and `substation_9b_mission.gd`.
  Design and reasons: `docs/REPORT_M52_STAGE3.md`; how to write a mission:
  `docs/MISSIONS.md`.
* The level scene gained 45 `Marker3D` nodes (17 markers, 28 spawn points),
  spliced in as text. Do not let a headless `ResourceSaver.save` rewrite a
  level scene: it dropped the uid and reordered the header.
* First runs passed at once: mission definition (7), test mission (16),
  `--m4mission` (18). Fingerprint against stage 2: two census counts differ,
  nothing else. Captures: worst mean 0.0000.
* References of the scene-based level recorded again (fingerprint, component
  state, three checkpoint dumps; not the captures, which did not change).
* Lineage allowances in `tools/validate.ps1`: `Marker3D` 28 -> 73,
  `Mission|Node` +1, and nine signal-connection lines reported, not judged.
* Development run of the whole regression set from the working tree: 43 of
  43 (scene level), 30 of 30 (legacy level).

Next step: the acceptance pass from a fresh clone of the branch (import with
`--headless --import`, `tools/build_release.ps1 -Preset Validation`, then the
three sets of `tools/validate.ps1`: `-Exe`, plain, `-Level procedural`); then the report's section
7, the pull request (stacked on `m52-stage2-native-level`), and stage 4 on
`m52-stage4-game-root`, where `scenes/game.tscn`, `scripts/game_root.gd`,
the loading screen and `--rv_gameroot` are written but have never been run.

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
