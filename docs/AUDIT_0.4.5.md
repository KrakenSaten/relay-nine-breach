# Relay Nine: BREACH — independent project audit

Audit date 2026-12-09, of commit `0656e55` (v0.4.5). Review only: nothing was changed during the audit. Preserved here unedited apart from this paragraph, evidence paths and the addendum at the end. The audit screenshots are not stored in the repository; the test log is in `docs/audit_evidence/`.

Evidence labels used throughout:

- **[RUN]** observed by launching the game on this machine (Godot 4.7.2, Arc B580).
- **[CODE]** established by reading the source; not reproduced at runtime.
- **[DOC]** taken from the project's own reports; not independently checked.

## 1. Executive assessment

BREACH is a well-instrumented **single-mission vertical slice**, not yet a game. It has one mission (15–25 minutes by its own estimate), one enemy type, two weapons, no difficulty settings, no persistence and no main menu. Everything was built in five calendar days (45 commits, 34 of them on 2026-11-23).

The slice has real strengths: a readable squad AI with functional damage zones, a noise and room-power stealth layer, a loop-rich facility layout and a strong briefing screen.

Three things keep it from feeling like a commercial indie title:

1. **Content cannot scale.** The whole world is about 2,600 lines of hand-typed coordinates. The Godot editor shows an empty scene. A second mission means rewriting level, mission and bootstrap code.
2. **Shipping basics are missing.** There is no fullscreen or resolution option, no key rebinding, no gamepad, one volume slider, no save, and the export ships without the required licence notices.
3. **Verification looks stronger than it is.** The test suite cannot fail: in my run the scripted mission completed none of its objectives and still printed "done" and exited with code 0.

The development effort has gone disproportionately into capture tooling, audio metrics and reports (622 MB of captures, about 3,300 lines of test code, 3,300 lines of docs) relative to player-facing breadth.

## 2. Verified status and baseline

| Item | Verified value |
|---|---|
| Baseline commit | `0656e553f9f26c94baf6241b1f27a36780bc52da` |
| Branch | `m43-quality-pass` (also the remote default), 11 commits ahead of `master` (`863c058`, v0.4.2), never merged |
| Version | 0.4.5 in `project.godot` and `export_presets.cfg` |
| Engine | Godot 4.7.2 stable, Forward+ (Vulkan); project imports with 0 errors |
| Tags / releases | none; `dist/` is gitignored, so no build or hash in the docs can be checked |
| Code | 15,147 lines of GDScript; 1 scene file containing 1 node |
| Assets | 365 MB: 29 GLB, 201 textures, 198 WAV. Repo 2.1 GB, of which captures 622 MB |
| Project licence | none: no LICENSE file |

Implemented versus documented:

- `docs/ARCHITECTURE.md` still describes "Vertical Slice 0.1": seven rooms, two attack tokens, navmesh radius 0.5, 4 s lift. The code has 13 areas, `MAX_SHOOTERS := 3` (`scripts/ai/director.gd:15`), radius 0.4 (`scripts/level/level_builder.gd:78`) and a 25 s lift (`scripts/core/mission.gd:18`).
- `ASSETS.md` claims to list every asset; it has no entries for M3, M4 or M4.3 content.
- Deferred work that is still open per the reports: code signing, hand-keyed reload clips (promised for M4), checkpoint not restoring alert state, doors or dark rooms, open door leaves missing from the navmesh, ten listed visual problems (`docs/REVIEW_M43.md:150-161`), music and voice, any human playtest of 0.4.5.

## 3. Quality scorecard

| Area | Score | Justification |
|---|---|---|
| Core loop and engagement | 4 | Coherent infiltrate → power → upload → core → extract chain, but it plays once. Upload and lift hold cannot fail (`scripts/level/relay_console.gd:52-69`). |
| Movement, camera, responsiveness | 5 | Solid basics with lean and crouch. No mantle, step-up, coyote time or head-bob option; sensitivity bug below. Feel not hand-tested. |
| Combat and weapons | 5 | Two hitscan guns, 11 rifle attachments with real stat effects, good hit feedback. No melee, grenades or penetration. |
| Enemy AI | 6 | Best system in the project: perception, hearing, tokens, cover, functional damage. One enemy type, and flanking is broken (section 4). |
| Mission design and pacing | 5 | Good branching layout and optional objectives. Scripted waves, no randomisation. |
| Replayability and variety | 2 | One mission, one enemy, fixed spawns, no difficulty, no progression. |
| Environment and lighting | 5 | Strong mood in places (core, corridor). Large flat-shaded boxes, heavy haze and placeholder screens elsewhere. |
| Characters, animation, VFX | 5 | Distinctive Teslabot. Fully procedural animation; no hand-keyed clips. |
| Audio | 5 | Layered gunshots and reverb zones. No music, no voice, no occlusion. |
| HUD, menus, briefing | 6 | Briefing is the most "commercial" screen. Settings menu scores 3 on its own. |
| Architecture | 4 | Clean small autoloads; everything else is coordinate-literal code coupled to one level. |
| Performance and robustness | 4 | Documented 100–150 FPS not reproducible here; a real numerical instability found. |
| QA and tooling | 4 | Broad coverage, but no assertions or exit codes; relies on god mode, teleports and time skips. |
| Distribution readiness | 3 | Unsigned, no licence notices, uncompressed textures, windowed only. |
| **Overall** | **4.5** | A convincing prototype with a prototype's foundations. |

## 4. Confirmed defects, by severity

### High

1. **Robot animation diverges to NaN at low frame rates. [RUN + CODE]**
   - Observed: 65,022 `!v.is_finite()` renderer errors in one 87-second mission run, with back-traces into `scripts/ai/bot_anim.gd:249-250` and `scripts/ai/teslabot.gd:309,333`. Once it starts it never recovers, and robot perception (`head_forward`) is also corrupted.
   - Cause: `_spring()` (`scripts/ai/bot_anim.gd:68-78`) is an explicit integrator with no time-step clamp. It is unstable when stiffness × dt exceeds about 0.83. Stiffness reaches 13 during an attack (`:197,209`), and Godot caps a frame at 66.7 ms with this project's physics settings, giving 0.87.
   - Trigger: any sustained spell below roughly 16 FPS. My machine was in that state for reasons outside the game (see section 10), but min-spec hardware or a long hitch during combat would do the same.
2. **The test suite cannot fail. [RUN + CODE]**
   - In my `--m4mission` run every scripted interaction failed (lockdown not released, breakers not thrown, upload never started, final state `INFILTRATE`), yet the log ends "M4 MISSION TEST done" and the process exited 0. See `docs/audit_evidence/mission_test_log_0.4.5.txt`.
   - The only exit path is `get_tree().quit()` (`scripts/test/autopilot.gd:126`). Results are strings in log files.
   - The benchmark cannot report below 15 FPS, because it measures the engine's clamped delta. It reported 15.0 FPS while real frames took about 800 ms.
3. **Mouse sensitivity changes with window size. [CODE]** `scripts/player/player.gd:203-205` uses `event.relative`, which is scaled by the `canvas_items` stretch factor. A 4K window halves sensitivity.
4. **Release builds ship without licence notices. [CODE]** The export excludes `*.md` and `*.txt` (`export_presets.cfg:11`), no CREDITS or Godot licence file exists in the repo, and there is no in-game credits screen. Godot's MIT licence requires the notice. The docs describe adding the files by hand, a step that is not scripted.
5. **All textures are uncompressed and have no mipmaps. [CODE]** All 201 committed `.import` files have `compress/mode=0`; world textures have `mipmaps/generate=false`. I measured about 2.5 GB dedicated plus 1.1 GB shared video memory for the running game **[RUN]**.

### Medium

6. **Flankers abandon the fight. [CODE]** `scripts/ai/teslabot.gd:895-904`: a robot drops to SEARCH after 4 s without its own sighting, and flank routes are chosen to avoid line of sight.
7. **Stale room-entry state makes robots face the wrong way** for up to 9 s after a state change (`scripts/ai/teslabot.gd:412-426`, `:1070`). **[CODE]**
8. **Attachments are likely duplicated on every loadout change. [CODE]** `scripts/player/weapon.gd:95-111` frees old `att_*` nodes and adds same-named ones in the same frame; Godot renames the new ones, so the next cleanup misses them. Needs a 30-second manual check.
9. **Settings are lost unless you leave via BACK.** Esc keeps them in memory only (`scripts/ui/menus.gd:84-88,223`). **[CODE]**
10. **Ambience stacks on every restart.** `scripts/main.gd:61` starts a new loop on the autoload each scene load; nothing stops the old one (`scripts/core/sfx.gd:154-167`). **[CODE]**
11. **Fire-mode and attachment label is off-screen.** `scripts/ui/hud.gd:297-298`; absent in my screenshots **[RUN]**.
12. **Skipping the title card with a click fires the weapon,** a 42 m noise event at mission start (`scripts/ui/briefing.gd:1009-1010`, `scripts/player/player.gd:393`). **[CODE]**
13. **Prop colliders ignore rotation.** Axis-aligned boxes around rotated props block bullets and movement invisibly (`scripts/level/level_builder.gd:180-192`). The turbine's collider also mismatches its mesh (`:1078`). **[CODE]**
14. **Running the release exe with `--autotest` or `--bench` soft-locks it:** input, pause and end screen are disabled (`scripts/player/player.gd:197,232`, `scripts/ui/menus.gd:76`). **[CODE]**
15. **Corpses simulate forever** at 120 Hz with `move_and_slide` (`scripts/ai/teslabot.gd:718-722,1242`). **[CODE]**

### Low

- Pause inflates mission time and expires AI timers: wall-clock time in `scripts/ai/director.gd:43` and `scripts/core/game.gd:56,73`.
- Checkpoint restore gives back a spent shield and full health, and resets doors and dark rooms (`scripts/core/mission.gd:590-680`).
- Camera pitch can exceed vertical through recoil (`scripts/player/player.gd:179,576`).
- Crosshair shows about 56% of true spread (`scripts/ui/hud.gd:345`).
- Displayed 760 rpm is effectively 720 (`scripts/player/weapon.gd:376`).
- Kill counter credits the player for robot-on-robot and scripted kills (`scripts/ai/teslabot.gd:567`).
- No stage guard on capacitors: the core can be finished before any other objective. Reached only by test teleport in my run **[RUN]**, so latent.

## 5. Technical debt and architectural risks

- **Level as code.** `level_builder.gd`, `expansion.gd` and `dressing.gd` place every box by literal coordinates. Each box is its own mesh, body and shape. The same room and door coordinates are repeated across three or more files. Mission, bootstrap, audio zones and the tactical map each hard-code the same facility again.
- **No occlusion culling** for an indoor game: no occluders or portals. About 97 lights, about 29 with shadows; 5,895 draw calls in the High benchmark **[RUN]**.
- **120 Hz physics with no interpolation**, V-Sync off and no frame cap by default. Player, viewmodel and arm IK all run on the physics tick, so motion judders above 120 FPS and the simulation slows below 15.
- **String-keyed state** for stages, roles and zones; objective text is used as logic (`scripts/core/mission.gd:519`). Mission "stage" strings run parallel to the `Game.State` enum.
- **Single enemy class** with stats as constants; the director reads Teslabot private fields.
- **UI built entirely in code** with Windows system fonts (not bundled), fixed 10–11 px text and hard-coded English.
- **Reproducibility.** Asset generators write to a gitignored `staging/` folder and reference `C:/AAA/...`. CC0 evidence for the audio lives only in that ignored folder.
- **Dead weight.** 60 MB of unused `ao`/`rough` textures ship; several unused variables, signals and legacy fallbacks.

## 6. Gameplay and artistic weaknesses

- **Functional but shallow:** night vision (a battery toggle), deployable shield (one, no preview), fire-mode switch, breach kick, steam valve (single use case), terminals (read flag unused).
- **Stakes:** full health regeneration and no fail states other than death remove tension from the upload and extraction holds.
- **Economy:** the loadout screen opens anywhere with T, which bypasses the armory case and makes attachment choice free.
- **What looks inexpensive:**
  - blank cyan rectangles for every screen and console;
  - untextured primitive machinery (the turbine is a banded cylinder);
  - uniform haze over large flat walls;
  - repeated switchgear cabinets;
  - a first-person rifle whose colour shifts with room lighting (brown in the corridor, red under emergency lights);
  - one robot colourway.
- **Missing for immersion:** music, an antagonist voice for Relay Nine, robot vocalisation beyond a chirp, any human trace beyond five text terminals.

## 7. Strongest features worth preserving

- **The Teslabot damage model:** blinding the optic, crippling the arm or legs, overloading the rear capacitor. This is the game's best idea.
- **Telegraphed arc attacks with attack tokens;** readable, dodgeable, fair.
- **Noise plus room-power stealth:** suppressor, breakers, darkness and steam all feed one perception model.
- **Facility layout:** multiple loops, two crouch-only player routes that robots cannot path.
- **The Operation DEADBAND briefing** and tactical map.
- **The identity:** an electrical substation held by its own control relay. "The facility is the enemy" is what distinguishes BREACH from generic corridor shooters; today it is mostly set dressing.

## 8. Ten highest-value improvements

| # | Improvement | Impact | Effort | Depends on | Regression risk |
|---|---|---|---|---|---|
| 1 | Time-step safety: stable springs with dt clamp, 60 Hz physics with interpolation, V-Sync on by default, `screen_relative` mouse | High | Small | — | Medium (feel and AI cadence retune) |
| 2 | Make tests fail: assertions, non-zero exit codes, one headless smoke run | High | Small | — | None |
| 3 | PC basics: fullscreen and resolution, key rebinding, volume buses, auto-save settings, FPS cap | High | Medium | — | Low |
| 4 | Legal and packaging: scripted export that bundles licence notices, VRAM-compressed mipmapped textures, bundled fonts, project LICENSE | High | Small | — | Low (visual check) |
| 5 | Editor-authored levels: bake the current facility to a `.tscn` once, retire the builders, move mission data to resources | Very high | Large | 2 | High |
| 6 | Two more enemy archetypes on a shared base with data-driven stats | Very high | Large | 5 helps | Medium |
| 7 | Fix AI correctness: flank timeout, entry state, cover leaks, corpse simulation | Medium | Small | 2 | Low |
| 8 | Difficulty levels and encounter variation (spawn sets, patrol variants) | High | Medium | 6 helps | Low |
| 9 | Lean into the identity: Relay Nine reacts to the player (locks doors, cuts lights, reroutes units), with a voice and dynamic music | High | Medium–Large | 5 | Medium |
| 10 | Persistence: disk checkpoints, mission results, a main menu | Medium | Medium | 5 | Medium |

Alternative considered for item 5: keep code-built levels but move coordinates to a data file. I do not recommend it. It keeps designers out of the editor and keeps the collider, navmesh and lighting problems.

## 9. Proposed M5: "Foundation"

Goal: no new content. Make the slice shippable as a demo and make the next mission cheap.

Acceptance criteria:

1. A capped 10 FPS run of the mission test produces zero non-finite errors.
2. Every test mode exits non-zero on failure; a deliberately broken objective makes `--m4mission` fail.
3. One command builds the Windows export, and the output folder contains Godot and third-party licence notices.
4. Settings offers window mode, resolution, V-Sync, FPS cap, rebindable keys and three volume sliders; all persist without pressing BACK.
5. Mouse turn rate per centimetre is identical at 1280×720 and 3840×2160.
6. All world textures are VRAM-compressed with mipmaps; measured video memory under 1.5 GB on High.
7. The facility opens in the Godot editor as a scene; `level_builder.gd`, `expansion.gd` and `dressing.gd` are no longer needed at runtime.
8. Mission objectives, spawns and checkpoints are data that a second mission could reuse without editing `mission.gd`.
9. Defects 6–15 in section 4 are fixed or explicitly waived.
10. `ARCHITECTURE.md` and `ASSETS.md` match the code.
11. One recorded human playthrough on a second GPU vendor, with notes.

## 10. Longer-term roadmap

- **M6 — Variety.** Two enemy archetypes, difficulty levels, a throwable and a melee option, encounter variation.
- **M7 — Second mission.** Built in the editor pipeline to prove it; target under two weeks of work.
- **M8 — Identity.** Reactive Relay Nine, voice and music, environmental storytelling pass, art pass on screens and machinery.
- **M9 — Campaign shell.** Main menu, saves, mission select, three to five missions, progression.
- **M10 — Release candidate.** Signing, installer or store build, hardware matrix, external playtests.

## 11. Not verified

- **Performance.** The documented 100–150 FPS could not be reproduced. During my runs the GPU's 12 GB of video memory was almost full from other applications (the Windows compositor held 6.9 GB and Notepad 2.7 GB), and frames took 150–800 ms with the game using under a third of one CPU core and 9% GPU. My frame-rate figures say nothing about the game's normal performance; the documented ones remain unchecked.
- **Hands-on feel.** I did not play with mouse and keyboard. Movement, recoil, difficulty and pacing judgements come from code and scripted runs.
- **Audio quality by ear.** Not assessed.
- **The exported build.** No export templates were used; all runs were from the editor binary.
- **Defects marked [CODE],** in particular the attachment duplication (8) and door crushing or obstruction behaviour.
- **AI behaviour under normal frame rates.** In my slowed run robots did not engage in 14 s of exposure; I attribute that to the slowdown, not to the AI.
- **Licences of individual audio packs.** The docs say CC0; the per-file evidence is not in the repository.
- **Other GPUs, resolutions other than 1080p, gamepad, long sessions.**

## Addendum (M5.1, 2026-12-09)

Follow-up work in M5.1 reproduced defect 1 on demand and corrected one detail of its diagnosis. See `docs/REPORT_M51.md`.

- The integrator named in defect 1 (`_spring()`) is unstable as described, but it is slow to diverge and was not what flooded the log.
- The trigger was the second explicit integrator in the same file, the hit-reaction spring in `_update_impulses()` (stiffness 16, damping ratio 0.55). It diverges once its time step passes about 74 ms. A robot that is off-screen is animated every other slow frame, so its step reaches 133 ms, and the first stagger or hit then grows by roughly five times per update until it overflows.
- That is why the audit run failed only after robots had been staggered, and why "any sustained spell below roughly 16 FPS" was too broad: it also needs a hit reaction.
- The machine state behind the slow frames in section 11 had cleared by the time M5.1 was validated (about 155 real FPS in the same mission test). The audit's statement that its frame rates say nothing about normal performance stands.
