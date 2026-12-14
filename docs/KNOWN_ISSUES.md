# Known issues and technical debt at 0.5.2

> **M6.0 update (2026-12-14).** This file was written at the 0.5.2 baseline
> and is kept as that record; items M6.0 changed are marked in place.
> Corrected: D6 (stage clock and timer triggers are checkpointed), D7 (the
> mission definition is validated when it loads), doors keep their leaf
> position across a checkpoint restart, and the personal path in five
> committed capture logs (section 4, Repository). CI now runs the
> GPU-independent test suite headless on every pull request and every push
> to the default branch. The full record, with what is still open:
> `docs/milestones/M6.0_ENGINEERING_FOUNDATION.md`.

The state of the game and of its validation when M5.2 (stages 2, 3 and 4) was
merged as the 0.5.2 development baseline. 0.5.2 is an internal baseline, not
a release: it was accepted on a manual play session and on the validation
described below, with the limitations in section 2 accepted as they stand.

Each stage report holds the detail (`docs/REPORT_M52_STAGE2.md`,
`_STAGE3.md`, `_STAGE4.md`). Player-facing defects older than M5 are listed in
`docs/AUDIT_0.4.5.md` and scheduled in `docs/PLAN_M53.md`; they are not
repeated here.

## 0. Policy since M5.3A (11 December 2026)

This document first required one complete acceptance pass of the default
branch before any M5.3 code change (sections 2 and 5, as written at the
merge). **The owner has withdrawn that requirement**: M5.3A started from
`v0.5.2` without the pass, and the 80-minute suite is not to be run for it.
Player-facing work is checked with targeted functional tests and by looking
at the result (`docs/REPORT_M53A.md`, section 4).

What that decision does not change:

* Every gap in section 2 is still a gap. The merged default branch has never
  been validated as a whole, and M5.3A adds changes on top of it that were
  checked only by the runs its report lists.
* The risk is accepted, not removed: a regression in an area no targeted run
  covers (the detection runs, the legacy level, the checkpoint lineage, the
  exported build) would not be seen until a full pass is run or a player
  meets it.
* The frozen references and all recorded evidence stay as they are.

## 1. Decisions taken at acceptance

* **The level loads on the main thread.** `GameRoot.threaded_loading` is off
  and stays off. With loader sub-threads, two of about ninety starts ended in
  heap corruption (exit code 0xC0000374); the engine cause was not
  investigated. The threaded path is still in `scripts/game_root.gd` and is
  not safe to enable. Consequence: the loading screen names its step but does
  not animate while the level loads.
* **Capture references are kept per graphics driver.** The driver of the
  reference machine changed on 10 December 2026 (Vulkan API 1.4.335 to
  1.4.359). The original sets are untouched; the sets for the new driver sit
  beside them (`validation/README.md`, "A new graphics driver").
* **The scene-level references were recorded again in stages 3 and 4**
  (fingerprint, component state, checkpoint, captures), because the level
  gained marker and spawn-point nodes. The stage 0 references are unchanged,
  and the uniform-shadow lineage comparison against stage 0 still passes.

## 2. Validation that was not done

| Gap | What exists instead |
|---|---|
| No complete fresh-clone acceptance pass of the final stage 3 commit | Full regression set from the working tree at `978248c` (43/43 scene level, 30/30 legacy level); a fresh-clone exported set, 34 of 35, the failure being the capture harness, corrected afterwards and re-run alone |
| No complete acceptance pass of stage 4 | One pass at `e481b75` stopped after two of three sets (exported 38 of 39, editor 45 of 47); after the loading change, 16 targeted runs on the rebuilt exported build at `a1d2d27`, 15 as expected |
| The legacy-level set was not run for stage 4 | One legacy-level start with the game root, before the loading change, 12 conditions passed |
| The merged default branch was not validated as a whole | Its tree is the stage 4 branch's tree; nothing was run after the merge |
| Start-up time not compared with 0.5.1 | Compared with stage 3 from the editor: about 5.5 s before and after |
| No new gameplay screenshots | Editor screenshots from stage 2 only |

A complete pass is `tools\acceptance_pass.ps1 -WorkDir <new folder>` (about
80 minutes, nothing else rendering, mouse off the game window). It was to be
the first task on this baseline; that requirement is withdrawn (section 0).
It remains the way to close these gaps when the owner asks for it.

Evidence: `captures/m52_stage3/` and `captures/m52_stage4/` were cited by the
stage reports but missing from the repository until M5.3A added them
(`docs/REPORT_M53A.md`, section 6).

## 3. Open defects

| # | Defect | Kind | State |
|---|---|---|---|
| D1 | Heap corruption with threaded level loading | Game (engine) | Avoided by the default; cause unknown |
| D2 | One mouse-hover condition of `briefing-flow` failed in 1 of 7 runs on the exported build | Harness, probably the real pointer over the window | Not investigated |
| D3 | `slowframes` ended without a verdict once in stage 2 | Unknown | Not seen again |
| D4 | `Parameter "scenario" is null` logged once per binary in one stage 2 pass | Engine message at scene free | Not reproduced; the runs passed |
| D5 | A run during which the Windows session state changes may capture differently | Harness / machine | Mechanism not established; such a run is reported NOT ACCEPTED |
| D6 | `TIMER` triggers and stage timers are not stored in a checkpoint | Game | **Corrected in M6.0**: the stage clock and the fired timer and unit-count triggers are saved; `--rv_cpfidelity` tests two restores in a row |
| D7 | A wrong mission definition is reported at the point of use, not at start | Game | **Corrected in M6.0**: `MissionRunner.validate()` runs when the mission loads (error in development builds, warning in release builds; never fatal) |

## 4. Technical debt

Loading and root:

* Asynchronous loading with live progress is not delivered (D1).
* `GameRoot` still creates the player, the HUD and the menus in code.
* The legacy switches (`--level=procedural`, `--bake-level`) live in
  `GameRoot` as two constants naming `tools/legacy_level/`. The legacy
  builders stay until stage 5.
* There is no mission-select screen; the root scene names one mission.

Mission:

* The briefing and the tactical map are written for Operation DEADBAND
  (`scripts/ui/briefing.gd`, `briefing_intel.gd`); the HUD finds the relay
  console by node name. A second mission needs its briefing as data
  (`docs/ROADMAP_M6.md`, C5).
* Substation 9-B's mission objects are still named through `ExpansionState`
  tags (`ex/breakers/0`), kept because the stage 0 comparisons depend on
  their registration order. New levels use `station/<id>`.
* The mission script reaches into the runner's main node for the environment
  to darken the facility at the blackout.

Level and editor:

* Component scripts are not `@tool` scripts: the editor's 3D view shows
  default titles and lamp colours.
* A cover box does not follow its prop, and a prop's collision body is a
  separate sibling; both must be moved with the prop.
* 42 instances keep their differences inside the instance.
* Flat-colour materials and the nodes using them have generated names.
* The editor logs three harmless messages when opening or closing level
  scenes, and rewrites `project.godot` on opening the project: do not commit
  that rewrite unreviewed.
* A baked navigation mesh, occluders and oriented prop colliders (stage 5)
  were not started.

Repository:

* Commit `d5593c0` contains a local temporary path with the short form of a
  Windows user name in an evidence file. The file was corrected in a later
  commit; removing the path from history needs a rewrite, which was not done.
  *M6.0:* five more committed capture logs still held a user-profile path
  (audit BR-15); they were scrubbed, and CI now refuses any tracked file
  with one (`tools/release/check_repository.py`). History still holds the
  old versions; a rewrite is an owner decision (`docs/OWNER_DECISIONS.md`).
* The default branch is still named `m43-quality-pass`.
* The stage branches were kept after the merge.

Interface (added by M5.3A):

* The interface uses Windows system fonts (Bahnschrift, Cascadia Mono).
* Resolution is selectable for the window only; fullscreen puts out the
  display's own resolution. No monitor selection.
* Menu navigation keys, Esc, F3, F11 and the briefing's Enter/Space are not
  rebindable. No gamepad.
* ~~AI timers run on the wall clock during pause.~~ Corrected in M5.3B
  (`Game.now()`).
* The operations panel of the main menu shows one mission with the
  briefing's text.
* `tools/dev/ui_shots.gd` reaches into the menus' private members.

Gameplay (added by M5.3B, `docs/REPORT_M53B.md`):

* Movement, climb and recoil values were set without a play session.
* Mantling lets the operator stand on anything up to 1.35 m; the level was
  not explored for routes this opens. `no_mantle` on a collider excludes it.
* Only the player's view is drawn between physics ticks; units are not.
* ~~Doors return closed after a restart from a checkpoint.~~ Corrected in
  M6.0: a checkpoint keeps where each door leaf stood.
* `tools/dev/play_check.gd` reaches into private members of the player, the
  HUD and the mission.

Robots (added by M5.3C, `docs/REPORT_M53C.md`):

* Difficulty and temperament numbers were set without a play session.
* Temperaments are behaviour, colour and voice on one model; there is no
  second unit type.
* A unit's temperament is fixed by its roster id; a mission has the same
  cast every time.
* `tools/dev/bot_check.gd` reaches into private members of the units and the
  director.

## 5. Starting M5.3

1. ~~One complete acceptance pass of the default branch.~~ Withdrawn by the
   owner on 11 December 2026 (section 0).
2. M5.3A (`docs/REPORT_M53A.md`) is one feature branch and one pull request,
   by the owner's instruction; the "one behaviour change per pull request"
   rule of `docs/PLAN_M53.md` applies again to what follows it unless the
   owner says otherwise.
3. Items D6 and D7 are small and fit M5.3 priority 2.
