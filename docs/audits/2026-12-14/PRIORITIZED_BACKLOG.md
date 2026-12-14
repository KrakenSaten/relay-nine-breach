# RELAY NINE: BREACH — Prioritized Backlog and Roadmap (from the 2026-12-14 independent audit)

**Audited commit:** `a52121a1a2e22055b332b8ce5239782df53dbc7c` (version 0.5.5). The finding IDs (BR-xx), severities and evidence are in [INDEPENDENT_AUDIT.md](INDEPENDENT_AUDIT.md), and the overview is in [EXECUTIVE_SUMMARY.md](EXECUTIVE_SUMMARY.md). This file is a planning aid. It changes nothing and implements nothing.

## Legend

| Class | Meaning |
|---|---|
| **Defect** | Confirmed defect, established in code, configuration, CI or history |
| **Risk** | Architectural risk: sound today, costly as the project grows or ships |
| **Design** | Design limitation or recommendation |
| **Hypothesis** | Unverified; needs a runtime check before or while fixing it |
| **Owner** | Needs an owner decision; the audit does not make it |
| **GPU** | Done-ness can only be confirmed on a GPU-equipped machine |

Effort: S ≈ under 2 days, M ≈ 1–2 weeks, L ≈ several weeks (one developer, AI-assisted).

---

## P0 — Critical foundations ("Release truth", about 1 week)

| # | Item | Findings | Class | Effort | GPU |
|---|---|---|---|---|---|
| P0-1 | Add a `push` trigger on the default branch. Make `autopilot.shot()` a no-op when headless and add a headless mode to `validate.ps1`. Run the logic subset as a required CI check under branch protection | BR-01, BR-42 | Defect, Risk | S | — |
| P0-2 | GPU-validate a CI-built HEAD package (`validate.ps1 -Set full`, then `-Set regression -Exe`) on a GPU machine. Commit the result files. Tag 0.5.5 only then | BR-01 | Defect | S | **GPU** |
| P0-3 | Licence or "all rights reserved", a real rights holder in the export presets, a contribution policy, an AI-authorship statement | BR-02 | Owner | S | — |
| P0-4 | Fix the ARM64 preset version (0.5.4.0) and the stale `file_description`. Fail the build on a version mismatch | BR-12 | Defect | S | — |
| P0-5 | Run the export audit after the import and fail without a UID cache. Make the audit follow binary `.res` dependencies, with a known-reachable self-test | BR-13 | Defect | S | — |
| P0-6 | Scrub local user-profile paths from committed capture logs (history rewrite optional) | BR-15 | Defect, Owner | S | — |
| P0-7 | Local-only run telemetry: stage times, deaths with cause, distance and difficulty, shots and hits, checkpoint restarts, written to `user://`, opt-in export | BR-07 | Design | S–M | — |

**Acceptance criteria (P0).**

1. Every push to the default branch builds both packages and runs the headless logic subset green, including `m4mission`, `checkpoint`, `navigation` and `gameroot` once captures are headless-safe.
2. `v0.5.5` is tagged on a commit whose `validate.ps1 -Set full -Exe` passed on GPU hardware, with result files committed.
3. A LICENSE (or "all rights reserved") file exists, and a rights holder is set in the presets.
4. The ARM64 presets report 0.5.5.0, and the build fails on a mismatch.
5. No committed file contains a local user-profile path.
6. A completed run writes a telemetry file.

---

## P1 — High-value player-facing improvements ("DEADBAND Demo Slice", about 4–6 weeks)

**Recommended single next milestone.** Its entry gate is P0.

| # | Item | Findings | Class | Effort | GPU |
|---|---|---|---|---|---|
| P1-1 | **Decide the GI strategy** (SDFGI on Ultra only plus authored fill lights for High, or per-room VoxelGI). Then do a per-room lighting pass with a haze budget and enemy-readability targets | BR-05, BR-24 | Owner, Risk, Design | M–L | **GPU** |
| P1-2 | Lighting correctness: re-capture probes on a per-room power cut; robot eye and charge lights must not leak through walls or into fog; steam-purge fallback on Low | BR-22, BR-20, BR-21 | Defect, Hypothesis | S | **GPU** (verification) |
| P1-3 | Combat-audio clarity: a dry plus send path for positional cues inside reverb zones, voice priority with reserved voices for tells, a simple obstruction low-pass | BR-04, BR-34 | Defect, Hypothesis, Risk | S–M | **GPU** (A/B listen on target hardware) |
| P1-4 | Tune all three difficulties from telemetry. Add objective pressure (upload regression or escalation, timed reinforcements) | BR-07, BR-18 | Design, Owner (targets) | M | — |
| P1-5 | Robot visual pass (surfacing, materials, emissive language) and two or three hero props (turbine, core machinery); trim sheets for key spaces | BR-25 | Design | M–L | **GPU** (review) |
| P1-6 | Remove development presentation (menu footer, credits, HUD key strip, executable description); make a failed load exitable; message queue; pause-safe HUD timers; auto-pause on focus loss | BR-28, BR-30, BR-19 | Defect | S | — |
| P1-7 | Occlusion culling (per-room occluders) and per-preset budgets for lights, shadow casters and visibility ranges; merge robot parts per bone | BR-06 | Risk | M | **GPU** (measurement) |

**Acceptance criteria (P1).**

* The High preset ships with a validated GI path. A player-profile capture set (GI converged, exposure frozen) passes on two GPU vendors.
* The charge tell is audible dry from all rooms (A/B recordings committed).
* Telemetry from at least 6 owner sessions (2 per difficulty) shows completion and death rates within targets set up front. Examples: RECRUIT ≥ 90 % first-attempt completion; VETERAN median ≥ 2 checkpoint restarts.
* No "DEVELOPMENT" string in a Release build.
* Draw calls on High in the busiest hall are cut by at least 40 % from the measured baseline.
* The objective chain is still green in CI.

---

## P2 — Content and gameplay expansion (about 8–12 weeks)

| # | Item | Findings | Class | Effort | GPU |
|---|---|---|---|---|---|
| P2-1 | Generic run state (BRIEFING / ACTIVE / COMPLETE / FAILED) plus mission-owned stage IDs; weapon inventory and slots with ammo by type; briefing as data (`BriefingDef`); level-owned acoustics table; marker-based tests | BR-03 | Risk | M | — |
| P2-2 | Persistent, versioned saves (serialise the checkpoint) and campaign progress. Close the BR-43 checkpoint gaps first | BR-08 | Design | S–M | — |
| P2-3 | Split Teslabot into components (perception, brain, locomotion, weapon, damage model, presentation); an archetype resource; authored `AnimationTree` clips alongside procedural layers; a second enemy type | BR-09 | Risk | M–L | **GPU** (review) |
| P2-4 | Second mission and level; offline navigation bake; reproduce and report the threaded-loading crash, or work around it | BR-10 | Risk | L | **GPU** (validation) |
| P2-5 | Music and voice layer (score, handler or antagonist presence), with ducking | §8 | Design | M | — |

**Acceptance criteria (P2).**

* The first PR makes mission 1 run through the generalised structures with an identical fingerprint and checkpoint state.
* Mission 2 is authored entirely as scenes plus a `MissionDef`, a `BriefingDef` and an optional script, with no edits to autoloads or generic UI.
* Tests are parametrised by level markers.
* A save survives quitting and restarting the game.
* The second enemy reuses the perception, brain and damage components.

---

## P3 — Professional polish and release preparation (about 4–6 weeks, spread across releases)

| # | Item | Findings | Class | Effort | GPU |
|---|---|---|---|---|---|
| P3-1 | Accessibility: UI scale 80–150 % with a 14 px floor; captions for alert, charge and rush; hold or toggle for aim, sprint and crouch; reduced-flashing and motion options; colour and crosshair options; Hor+ FOV | BR-17, BR-23 | Design | M | — |
| P3-2 | Controller support: joypad bindings, analogue look, `ui_cancel` routing, glyphs | BR-16 | Design, Owner (scope) | L | — |
| P3-3 | Platform matrix (AMD, Intel iGPU, older NVIDIA, Snapdragon/Adreno, Proton); an explicit renderer fallback policy with a friendly message; bundled OFL fonts; ARM64 labelled experimental until verified | BR-14 | Design, Owner | M | **GPU** |
| P3-4 | Code signing, an installer, storefront assets and AI disclosure; trademark clearance; a provenance archive (OpenGameArt evidence, icon origin, font licence) | BR-02, BR-39 | Owner, Defect | M | — |
| P3-5 | Repository slimming: move `captures/` out, a default branch named `main`, archive `master`, line-ending normalisation with exceptions, ASCII sub-resource names. Consolidate documentation into one living status document | BR-26, BR-27 | Defect, Owner | M | — |

**Acceptance criteria (P3).**

* UI scale and captions are shipped; hold or toggle options and reduced flashing are available; Hor+ FOV.
* A full gamepad play-through is possible.
* Validated on AMD, NVIDIA, an Intel iGPU and Snapdragon (ARM64 marked experimental until then).
* The executable is signed, the trademark search is done, and licence evidence is archived.

---

## Small fixes to schedule alongside related work (Low)

Each is independent and S-sized. The classification is from the report's index.

| Finding | Fix | Class |
|---|---|---|
| BR-29 | Gate `--autotest`, `--bench`, `--mission`, `--skip-menu`, `--quality` and `--nosdfgi` on the `validation` or `editor` feature | Defect (by design) |
| BR-31 | Handle the fullscreen toggle in `_shortcut_input` (verify Alt+Enter at runtime first) | Hypothesis |
| BR-32 | Esc from the loadout returns to where it was opened | Defect |
| BR-33 | Typed parsing of the settings file; atomic save | Risk |
| BR-35 | Raycast-placed overload scorch; parent bullet decals to moving bodies; shell casings that land | Defect |
| BR-36 | Remove the 47 asset-existence fallbacks, the dead M3 audio path, unused audio and the orphan `.uid` | Defect (maintenance) |
| BR-37 | One shared Environment resource; `.gdshader` resources instead of runtime `Shader.new()`; check shader warm-up | Design |
| BR-38 | Pin actions by SHA; commit the expected Godot SHA-512 values; re-hash after a cache restore; build attestation | Risk |
| BR-40 | Public accessors instead of cross-object private-member access | Defect (maintenance) |
| BR-41 | Move the player, HUD and menus gradually to scenes; split the longest functions | Design |
| BR-43 | Checkpoint the stage clock, timers and door state; run `MissionRunner.validate()` at load | Defect |

---

## Owner decisions (not made by the audit)

| Decision | Related | Needed by |
|---|---|---|
| Licence or "all rights reserved", rights holder, contribution policy, AI-authorship statement | BR-02 | P0 |
| Re-instate an acceptance gate before tags (the full set on a GPU machine) | BR-01 | P0 |
| Whether to rewrite history for the leaked path | BR-15 | P0 (optional) |
| Difficulty and completion targets for tuning | BR-07 | P1 |
| GI strategy for the default preset | BR-05 | P1 |
| Player-facing enemy name and a trademark search ("Teslabot", "Relay Nine", "BREACH") | BR-02 | Before any commercial or storefront release |
| Save and campaign scope | BR-08 | P2 |
| Controller scope (keyboard-and-mouse only, or Steam Deck) | BR-16 | P3 |
| Renderer fallback policy; ARM64 support status | BR-14 | P3 (label at the demo) |
| Relocate `captures/`; rename the default branch | BR-26 | P3 |

---

## GPU-dependent validation (to run on a suitable machine, in this order)

None of this was performed by the audit; the audit machine has no dedicated GPU.

1. `tools/build_release.ps1 -Preset Validation` from a clean HEAD.
2. `tools/validate.ps1 -Set regression -Exe dist_validation/Breach_validation.exe`. Closes the remaining part of BR-01 (`m4mission`, `checkpoint`, `navigation`, `gameroot`, `checkpoint-ammo`, `briefing-flow`, `slowframes`, `legal`, golden captures).
3. Per-preset `--bench` and `--bench-path=m4` on the exported build, recording video memory (BR-06).
4. An A/B listen of BR-04 in the dock and the hall.
5. Visual checks of BR-05 (SDFGI in normal play), BR-20 (light leak) and BR-22 (probe after a power cut) in the hall, corridor and switchgear.
6. An ARM64 build and run on a Snapdragon device (BR-14).
7. Spot checks of the remaining hypotheses: environment state after a restart from blackout, FSR2 ghosting, Alt+Enter (BR-31), and the UI font fallback under Proton.
