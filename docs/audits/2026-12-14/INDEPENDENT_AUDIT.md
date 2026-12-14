# RELAY NINE: BREACH — Independent Comprehensive Project Audit

> **Audited commit:** `a52121a1a2e22055b332b8ce5239782df53dbc7c` (default branch `m43-quality-pass`, version 0.5.5). Everything here describes that commit. Later commits may have changed any of it.
>
> Companion documents: [EXECUTIVE_SUMMARY.md](EXECUTIVE_SUMMARY.md) · [PRIORITIZED_BACKLOG.md](PRIORITIZED_BACKLOG.md)

| | |
|---|---|
| Audit date | 2026-12-14 |
| Subject | `KrakenSaten/relay-nine-breach`, default branch `m43-quality-pass`, HEAD `a52121a1a2e22055b332b8ce5239782df53dbc7c` (merge of PR #10, 2026-12-12), version 0.5.5 |
| Engine | Godot 4.7.2-stable (official build `ed1daf0bf`), Forward+ |
| Audit environment | An x64 Windows 11 laptop with an integrated GPU only (no dedicated GPU). Graphical execution was stopped at the owner's instruction; see "How to read this report". |
| Method | Static review of the whole repository and its history, GitHub metadata and the only CI log, headless engine runs of the project's own validation harness, and inspection of historical captures. During the audit no source, scene or asset was modified, and nothing was committed, pushed, tagged or published. This edition was added afterwards in a documentation-only pull request. |
| Evidence | Raw logs, result files, diffs and helper scripts are kept locally by the repository owner and are not committed (Appendix C). |
| Prepared by | An AI-assisted independent audit (Claude Code), commissioned by the repository owner. It was read-only with respect to the project. |
| This edition | Repository edition, sanitized for publication. Finding IDs, severities, scores, verdicts and source references are unchanged from the local original. The editorial corrections and the sanitization are listed in Appendix D. |

---

## How to read this report

**Execution constraint.** Part-way through the audit, the owner told it to stop all graphical execution, because the audit machine has no dedicated GPU and is not meant for game execution or benchmarking. Every graphical process was stopped at once. After that, only headless (dummy-renderer) engine runs, static analysis and existing artefacts were used. As a result:

* **Graphics, lighting, animation, audio feel, performance and subjective playability are provisional.** They are judged from source code, scene files, the project's historical captures and benchmark records, and the project's own measurements. They were not experienced or re-measured here.
* Nothing in this report claims that the audit *played* the game.

**Evidence labels**, used throughout:

| Label | Meaning |
|---|---|
| **[CODE]** | Read in the source, scenes or configuration at HEAD `a52121a`. |
| **[HEADLESS]** | Observed in a headless engine run on the audit machine (Godot 4.7.2, dummy renderer, no window, no GPU work). |
| **[RUN-PARTIAL]** | Observed in the three graphical harness runs that finished before the stop instruction (stability, mouse, legal). Incidental. Not repeated. |
| **[CI]** | GitHub Actions log or artefact metadata (run 49034322989). |
| **[GIT]** | Repository history or GitHub API. |
| **[CAPTURE]** | Visual inspection of historical screenshots or golden captures committed to the repository. |
| **[DOC]** | Taken from the project's own reports. Not independently re-verified. |
| **[HYPOTHESIS]** | Inference that still needs runtime confirmation. |

**Headless and graphical validation are different things.** This report uses them as follows:

| Mode | What ran | What it can establish | What it cannot establish |
|---|---|---|---|
| Static review [CODE] [GIT] [CI] [DOC] | The whole repository, its history, GitHub metadata, the only CI log, the project's documents | Structure, defects in code paths, process facts | Runtime behaviour |
| **Headless engine runs** [HEADLESS] | Asset import; machine-independent harness runs (Appendix A); the documented release build and its `--headless --quit` start-up check (Appendix B) | Logic, level and checkpoint consistency against stored references; that HEAD imports, builds and starts | Rendering, lighting, audio, input feel, frame rate, GPU memory, anything a player sees or hears |
| Graphical runs [RUN-PARTIAL] | Only `stability`, `mouse` and part of `legal`, before the stop instruction | Their checks, plus incidental memory and load-time readings | Performance (no benchmark was run) |
| **GPU validation** | **Not performed** | — | Golden captures, the gameplay-chain runs that take screenshots, benchmarks, graphical runs of the exported build, ARM64 runs. Section 17 lists them as the separate GPU-machine pass. |

Three read-only specialist reviewers (rendering and level, UI/UX and audio, release/security/licensing) worked in parallel during the audit. The lead auditor spot-checked their material claims against source, and corrected one of them (see BR-22). Their helper scripts and a copy of the CI log are kept with the local audit evidence.

---

## 1. Executive summary

RELAY NINE: BREACH is a **well-engineered single-mission vertical slice**, not yet a game. It has:

* one level (Substation 9-B: 13 rooms, 12 doors);
* one mission (Operation DEADBAND: 7 stages, 28 robot units, an estimated 15–25 minutes, never measured);
* one enemy archetype (the Teslabot, in four behavioural "temperaments");
* two hitscan weapons (a carbine with 11 attachment options, and a pistol);
* three difficulty levels.

All of it was produced in about three weeks: 130 commits between 2026-11-23 and 2026-12-12, 103 of them carrying AI co-author trailers.

**What is genuinely good**

* **A coherent systemic core.** Power, light, sight and sound are linked. Cutting a room's power makes it dark, which shortens robot sight from 26 m to 9 m. The player's noise radii feed robot hearing. Electric enemies telegraph with light and sound.
* **The AI is the project's strongest system.** It has perception with light, hearing, a squad director with attack tokens, roles, cover and peeking, room-entry stacking, suppression, functional damage zones and readable committed charges.
* **The engineering discipline is real.** There is a documented layered architecture, the mission is data, the level is native Godot scenes behind a level contract, every function signature is typed, and a validation harness exits with honest PASS / FAIL / INVALID / INCOMPLETE verdicts. The headless runs in this audit confirm that the level, the component state and the three checkpoint restorations on HEAD still match their stored references.

**What prevents professional quality**

1. **It has never been verified as an integrated whole on a GPU, and its feel has never been measured.** The current HEAD (M5.3C robot AI plus the ARM64 work) has never been built by CI, and no acceptance pass of it is recorded. This audit built it headlessly with the documented procedure (`BUILD OK`) and ran the headless-capable logic gates, which are consistent with their references. Nothing has yet run it graphically. The only CI package is a 0.5.4 build from before M5.3C merged. Movement, recoil, difficulty and temperament values were, by the project's own record, "set without a play session".
2. **The presentation is carried by fog and tonemapping, not by art, lighting design or animation** (provisional, from captures):
   * heavy haze, flat beige halls and primitive hero props;
   * robots that read as toy-like boxes next to photo-scanned props;
   * a default graphics preset (High) built on SDFGI, which the project itself measured as unstable and which no visual test covers;
   * fully procedural animation with no authored clips.
3. **Content breadth and the structures for it are thin.**
   * There is one mission, and the global game state enum is that mission's states.
   * The weapon system assumes exactly two weapons by array index.
   * The briefing, map, HUD and weapon audio are hard-coded to Substation 9-B.
   * There is no persistent save.
4. **It is not release-ready.**
   * There is no licence or rights-holder decision for a public repository.
   * There is no CI on the default branch.
   * The single executable is an unsigned 510 MiB file.
   * Builds are labelled "DEVELOPMENT".
   * The ARM64 package metadata is wrong (0.5.4.0).
   * The renderer and GPU support envelope is verified on only two high-end GPUs.

**Can the foundation support a substantially larger game?** **Yes, with targeted refactors and no rewrite.** The level contract and the MissionRunner already run a second, non-Substation test mission (`mission-fixture`, 16 checks PASS [HEADLESS]). The blockers to scale are specific and fixable:

* mission-specific global state;
* the two-weapon assumption;
* the briefing as code;
* a 1,663-line enemy god class with code-only animation;
* main-thread level loading, because the threaded path crashed the engine;
* no occlusion culling;
* no save system.

**Single most valuable next milestone:** **"DEADBAND Demo Slice"** — make the existing mission demonstrably good before adding content. Its entry gate is an integrated CI build of HEAD. Its scope is:

* a lighting and GI decision plus a lighting pass for enemy readability;
* combat-audio clarity fixes;
* a robot visual pass;
* instrumented playtests to tune the three difficulties;
* removal of development presentation.

No new missions. Details are in section 15.

**Verdicts** (section 16): continued development on the existing architecture **GO**; expanding gameplay systems **CONDITIONAL GO**; more missions **CONDITIONAL GO**; internal playable alpha **CONDITIONAL GO**; public alpha or demo **NO-GO for now**; commercial release **NO-GO**.

---

## 2. Current verified project baseline

| Item | Verified value | Source |
|---|---|---|
| Audit workspace | A fresh, isolated clone of the public repository. No pre-existing local work was involved. | [GIT] |
| Visibility / licence | Public. No licence (`licenseInfo: null`). No LICENSE, CONTRIBUTING or SECURITY file. | [GIT] |
| Default branch | `m43-quality-pass` (named after an old milestone). `master` is at v0.4.2, 96 commits behind. 10 merged feature branches were kept (12 remote branches in all). No branch protection. | [GIT] |
| HEAD | `a52121a`, "Merge pull request #10 … Windows ARM64", 2026-12-12 23:39 +01:00 | [GIT] |
| Version | `config/version="0.5.5"` (project.godot). x64 presets 0.5.5.0. **ARM64 presets 0.5.4.0.** | [CODE] |
| Tags / releases | `v0.5.2` (`df605ee`), `v0.5.4` (`fdd10b5`). No tag for 0.5.3 or 0.5.5. **No releases.** | [GIT] |
| Pull requests | 10, all merged between 2026-12-10 and 2026-12-12, all self-authored and self-merged with no review decision. 0 open. 0 issues. | [GIT] |
| Commits | 130. Author names: KrakenSaten 73, "BREACH Dev" 45, "ARM64 PoC" 12. 103 commits carry `Co-Authored-By: Claude` trailers. Activity 2026-11-23 → 2026-12-12. | [GIT] |
| CI | One workflow (`windows-builds.yml`: PR, manual dispatch, `v*` tags only). **Exactly one run ever** (49034322989, PR #10, success). It built the merge ref of PR #10 onto 0.5.4, *before* PR #9 (M5.3C) merged 21 s ahead of PR #10. The current HEAD has never been built by CI. | [CI][GIT] |
| Engine | Godot 4.7.2-stable, standard (non-.NET), Forward+. Vulkan on x64; Direct3D 12 on ARM64 through a custom `windows_arm64` feature tag. Physics at 120 Hz. | [CODE] |
| Autoloads | `Settings`, `MatLib`, `Sfx`, `Fx`, `Game` | [CODE] |
| Code size | Game GDScript 14,423 lines in 59 files; test harness 5,791; tool GDScript 4,525; 33 Python tools | [CODE] |
| Repository size | Git pack 1.01 GiB, plus about 201 MiB LFS. `captures/` is 640 MB on disk (59 % of packed blobs); `assets/` 400 MB. | [GIT] |
| Fresh import (audit machine, headless) | 7 min 56 s, exit 0, **0 errors**, **no tracked-file drift** after import | [HEADLESS] |
| Exported executable | **Built by this audit from HEAD with the documented procedure** (`tools\build_release.ps1 -Preset Release`, headless, 1 min 40 s on top of the cached import): `BUILD OK`, `tree_clean: true`. `Breach.exe` is 510.8 MiB (535,628,936 bytes) with an embedded PCK. FileVersion 0.5.5.0. FileDescription "…(M4 mission, M5.1 foundation; development build)". **Authenticode: NotSigned.** Licence notices present; headless start-up check passed. Not run graphically. | [HEADLESS] |
| Documentation | 36 docs plus reports per milestone. Detailed, but partly stale: `KNOWN_ISSUES.md` is "at 0.5.2"; `DEV_JOURNAL.md`'s "always current" section says PR #9 is unmerged; `RELEASE.md` and `LICENSING.md` are "as of v0.5.1". | [CODE] |
| Known limitations (self-declared) | Threaded loading crashes the engine; checkpoints live in memory only; doors return closed after a checkpoint restart; stage timers are not checkpointed; no gamepad; system fonts; balance untested by play; the acceptance pass was waived by the owner on 2026-12-11. | [DOC] |

**Game content at HEAD** [CODE]

* **Level:** one, Substation 9-B. It is built from about 1,400 MeshInstance3D, 285 StaticBody3D and 81 placed lights (27 shadowed). There are 13 reflection probes and no lightmaps, VoxelGI or occluders.
* **Mission:** one, `substation_9b_deadband`. Stages: infiltrate → upload → core → extract → lift → board → done. 12 triggers, 3 checkpoints, 28 roster units (17 present at the start).
* **Enemy:** Teslabot. 300 HP, zone multipliers (head 2.0, core 2.7, torso 0.85), breakable optic, arm and legs, capacitor overload with area damage. Temperaments are line, aggressor, marksman and skirmisher.
* **Player kit:**
  * VK-9 carbine: 30 damage, 760 RPM, 30 + 150 rounds, 11 attachment options;
  * P-12 pistol;
  * deployable shield, night vision with a battery, door breach kick, lean, crouch, sprint, mantle up to 1.35 m.
* **Difficulty:** RECRUIT, OPERATOR and VETERAN. Difficulty changes behaviour and forgiveness, never enemy health.

---

## 3. Overall assessment of the game

**Is it a coherent game, a promising prototype, or a set of technical demonstrations?** It is a **promising, coherent prototype: a vertical slice**. It is not a collection of demos, because the systems serve one fantasy: a lone operator infiltrating a powered industrial facility guarded by electric machines. It is not yet a game, because it offers one 15–25-minute path, its tuning is unmeasured, and its presentation is below the quality of its systems.

**Creative direction** is clear in writing and largely in systems:

* the "grid incident response" interface language;
* OPERATION DEADBAND / SIGNAL LOST framing;
* power and darkness as a stealth resource;
* robots whose weak points (optic, capacitor) are thematically electric.

What the direction lacks is a **presentation layer that carries it**:

* no music;
* no voice, and no antagonist presence beyond beeps;
* no authored animation;
* an art pass that relies on haze.

**Development pattern.** Effort has gone disproportionately into infrastructure:

* 5,791 lines of test harness;
* 640 MB of captures;
* about 36 milestone documents;
* refactors (M5.1, M5.2).

Comparatively little has gone into content, art and play-tuning. The refactors were good investments; the documentation volume now exceeds its upkeep (several "current" documents are stale). The project would gain most by shifting effort to player-facing quality and measured play.

---

## 4. Strongest existing qualities (preserve these)

1. **Squad AI design** [CODE]
   * Perception scales with light (26 m lit, 9 m dark, 18 m with infrared once alert), stance and peripheral angle.
   * Hearing is driven by `Game.noise`, with weapon-specific radii (suppressor ×0.25).
   * The director shares the last known position, assigns roles (assault / flanker / cover / overwatch / pusher), and hands out at most 2–3 attack tokens with spacing between wind-ups. It removes one shooter while the player is badly hurt (the "mercy" rule).
   * Cover points come with peek positions, and doors get room-entry stacks.
   * Suppression from near misses works, and units push a reloading player.
   * Charges are telegraphed and then **committed**: the aim stops tracking for the last 10–30 % of a 0.40–0.62 s wind-up, so a player who reads the cue can dodge. This is mature, fair-play design (`teslabot.gd:775-847`, `director.gd:215-243`).
2. **Functional damage model**
   * Shooting the optic blinds a robot (sight ×0.35, aim error up).
   * Shooting the arm slows its charge and spoils its aim.
   * Shooting a leg makes it limp and pushes it into a cover role.
   * Killing it through the core overloads the capacitor and damages nearby units.
   * Armour plates pop off as each zone takes damage.

   Damage is readable and rewards precision (`teslabot.gd:591-739`).
3. **Systemic coherence of stealth and power**: breaker panels cut room power (dark rooms), steam purges obscure rooms, noise radii are tied to stance and movement, and a reload is audible to units.
4. **Player movement model** [CODE]
   * Acceleration by case (accelerate, decelerate, reverse, sprint, air).
   * Jump buffer and coyote time; step-up and mantle with headroom checks.
   * Lean limited by a ray so the camera cannot pass through walls.
   * The view is drawn between physics ticks to remove judder at 120 Hz physics.
   * Mouse look uses `screen_relative`, so turn rate does not depend on resolution ([RUN-PARTIAL] `mouse` PASS 3/3).
   * A click-through latch stops the click that closes a menu from firing.
5. **Layered gunfire audio** [CODE]: close signature, mechanism, an authored room tail chosen by room size class, and raycast early reflections placed at the actual walls (`weapon.gd:886-942`).
6. **Architecture that already scales in the right places** [CODE][HEADLESS]
   * Missions are `MissionDef` resources (stages, triggers, waves, checkpoints) with optional script hooks.
   * Levels expose a contract (`door()`, `station()`, `marker()`, `spawn_point()`, `save_components()` …).
   * A second test mission on a one-room fixture level runs through the same runner (16 checks PASS).
   * A malformed mission definition is reported (`mission-definition`, 7 checks PASS, including 5 deliberate-error detections).
7. **Validation honesty**
   * The harness distinguishes FAIL from INVALID (machine too slow) and INCOMPLETE.
   * Self-tests prove each verdict can be produced (4/4 as expected [HEADLESS]).
   * Deliberate-change detectors must fail (prop shift, collider shift and scene lint: all failed as required [HEADLESS]).
   * Exported builds are only accepted if `BUILD_INFO.json` ties them to the commit.
8. **Release engineering intent**
   * Licence notices are generated from the engine and verified.
   * A per-asset provenance record exists, with every one of the 198 WAVs traced.
   * Godot downloads are SHA-512 checked; releases are draft-only.
   * A texture-format guard stops ARM64-host ETC2/ASTC imports.
9. **Interface identity** [CODE][CAPTURE]: the briefing (live tactical map, mission clock), the main menu over a live relay-core backdrop, and a consistent amber/cyan/red mono-kicker style read as a game, not as tooling.

---

## 5. Most significant weaknesses

1. **No measured play.** Feel, balance and difficulty are unmeasured: values were "set without a play session" ([DOC] `KNOWN_ISSUES.md` §4). There is no telemetry, and the automated mission tests run in god mode with teleports (`m4_tests.gd:3-9`).
2. **The integrated build has never been GPU-validated, and there is no CI on the default branch** (BR-01). This audit's headless build and logic runs are the only checks of HEAD so far.
3. **Visual presentation** (provisional):
   * haze-flattened, low-contrast halls;
   * world-triplanar materials with no unique detail;
   * primitive hero props;
   * robots that look toy-like up close;
   * the default GI (SDFGI) unvalidated and measured unstable (BR-05);
   * no occlusion culling (BR-06).
4. **Content breadth**: one level, one mission, one enemy type, two weapons, fixed spawns, a fixed cast, and objectives that cannot fail (BR-18).
5. **Structures that block content growth**: mission-specific `Game.State`, the two-weapon array assumption, briefing and HUD tied to Substation 9-B, and coordinate-locked tests (BR-03).
6. **No persistence** (BR-08). Quitting loses all progress; the pause menu tells the player so.
7. **Animation pipeline**: everything is procedural code; there is no AnimationTree or authored clip path for enemies or reloads (BR-09).
8. **Legal and release posture**: no licence or terms, undeclared AI authorship, the player-facing name "Teslabot", an unsigned 510 MiB executable, and development labels in the build (BR-02, BR-28, BR-39).

---

## 6. Technical findings, ordered by severity

There are no **Critical** findings: no confirmed defect corrupts data, crashes the game in its default configuration, or makes the mission impossible to finish. The known engine heap corruption only occurs on the threaded loading path, which is switched off (BR-10).

Each finding gives:

* severity · area · type (Confirmed defect / Architectural risk / Design limitation / Subjective);
* location and evidence;
* failure scenario or weakness;
* impact;
* recommended fix;
* complexity (S / M / L);
* whether it blocks a public release;
* confidence.

### High

**BR-01 · The release candidate (HEAD) has never been built by CI or validated on a GPU as an integrated whole; CI does not run on the default branch**
High · release process · Confirmed defect (process)

* **Location:** `.github/workflows/windows-builds.yml:18-22` (triggers: `pull_request`, `workflow_dispatch`, `push: tags: v*`); branch settings; `docs/KNOWN_ISSUES.md` §0 and §2.
* **Evidence:**
  * The only CI run built `refs/pull/10/merge` on top of 0.5.4. Its log says "Building 'Windows Release' 0.5.4".
  * PR #9 (M5.3C: 13 script files, +540 lines) merged at 22:39:27, and PR #10 merged at 22:39:48.
  * `git rev-parse 11ee4f4^{tree}` ≠ `a52121a^{tree}`: 35 files and 1,168 lines differ.
  * The owner waived the acceptance pass on 2026-12-11, and the project records that "the merged default branch has never been validated as a whole".
  * All PRs were self-merged without review, and there is no branch protection. [CI][GIT][DOC]
* **Partly closed by this audit:** HEAD *does* build. The documented release build succeeded headlessly from a clean tree, and every headless-capable logic gate is consistent with its references (Appendix A). The gameplay-chain runs (`m4mission`, `checkpoint`, `navigation`, `gameroot`), the visual gates and any graphical run of the exported executable remain undone, and nothing in the repository process would have caught a failure.
* **Failure scenario:** a regression from combining M5.3C with the ARM64 changes (shared files such as `settings.gd`, presets and validation references) ships unnoticed.
* **Impact:** any 0.5.5 package handed to testers is an untested combination, and the GPU-dependent gates cannot run in CI at all.
* **Fix:**
  1. Add a `push` trigger on the default branch.
  2. Make the headless-runnable harness subset a CI job (see BR-42).
  3. Require that check through branch protection.
  4. Tag a release only after the full set has passed on a GPU machine against `-Exe` of that commit.
* **Complexity:** S. **Blocks public release:** Yes. **Confidence:** High.

**BR-02 · No licence, terms or rights-holder for a public repository and its builds; undeclared AI authorship; naming risk**
High · legal · Architectural risk

* **Evidence:**
  * `licenseInfo: null`; no LICENSE file.
  * `docs/LICENSING.md:42-50` lists this as an open owner decision.
  * The export presets name the holder as "Relay Nine: BREACH contributors" / "Relay Nine Project" (`export_presets.cfg:37,40`), which is no legal entity.
  * 57 commits use placeholder identities (`dev@breach.local`, `arm64-poc@localhost`).
  * 103 commits carry AI co-author trailers, and `LICENSING.md:69-71` says the repository "does not say either way".
  * "Teslabot" is player-facing in the briefing, end screen, settings, credits and legal notice (`briefing.gd:20,426`; `menus.gd:372`), and is close to a well-known commercial product name.
  * "Relay Nine" has not been cleared (`LICENSING.md:73`). [GIT][CODE]
* **Failure scenario:** an outside contribution arrives with no inbound grant; a storefront requires AI-content disclosure; a trademark complaint about the enemy name.
* **Impact:** blocks clean ownership, outside contributions and storefront submission.
* **Fix:**
  * Record a licence decision ("all rights reserved" is a valid choice) and a real rights holder.
  * Add a contribution policy.
  * Write an authorship and AI-use statement.
  * Rename the player-facing enemy name before any commercial release (internal identifiers can stay).
  * Run a trademark search for the title.
* **Complexity:** S (the decisions are the owner's). **Blocks public release:** Yes (licence and terms); commercial: also naming and AI disclosure. **Confidence:** High on the facts, Medium on legal impact.

**BR-03 · Mission-specific global state and fixed-size player kit block a second mission and new weapons**
High (for expansion) · architecture · Architectural risk

* **Evidence** [CODE]:
  * `Game.State` is the DEADBAND mission's own state list (`game.gd:12`: `BRIEFING, INFILTRATE, HACK, EXTRACT, COMPLETE, FAILED, CORE`). Components and UI key off it:
    * `relay_console.gd:45,53` (the console only works in `INFILTRATE`);
    * `hud.gd:241` (the upload box only shows in `HACK`);
    * `briefing.gd:757`.
    This breaks the documented rule that "components … must not know about the mission" (`ARCHITECTURE.md`, Layers).
  * Weapons are exactly two, by index:
    * `player.gd:184-190` (`for wid in ["rifle","pistol"]`), `:257` (only `weapons[0]` takes a loadout), `:296` (`_request_switch(1 - current)`);
    * `game_root.gd:230`;
    * `ammo_cache.gd:46-77` (rifle = `weapons[0]`, pistol = `weapons[1]`);
    * `mission_runner._restore_ammo` (by index).
  * Mission content is hard-coded in generic UI and audio:
    * `briefing.gd` ("OPERATION DEADBAND", hard-coded routes and labels);
    * `briefing_intel.gd:8-17,125-128` (names, map origin, route coordinates; a static `_plan` cache);
    * `menus.gd:368-372`;
    * `hud.gd:243` (`find_child("RelayConsole")`);
    * `weapon.gd:871-874` (`ROOM_CLASS` maps Substation 9-B room names to reverb classes);
    * `player.gd:798` (`"crawl"`).
  * The harness is coordinate-locked to Substation 9-B (`autopilot.gd` and `m4_tests.gd` teleport to literal positions).
* **Failure scenario:** a second mission with its own stages cannot express its states without editing the autoload. A third weapon or a weapon pick-up breaks switching, caches and checkpoint ammo. The briefing for mission 2 shows DEADBAND data. The regression set cannot test mission 2.
* **Impact:** every content addition costs refactoring first. The `ROADMAP_M6` estimates will be optimistic unless this comes first.
* **Fix:**
  * Replace `Game.State` with a generic run state (`BRIEFING / ACTIVE / COMPLETE / FAILED`) plus mission-owned stage IDs; components read `MissionRunner.stage` or signals.
  * Introduce an inventory of weapon slots, with ammunition kept by ammo type.
  * Turn the briefing into data (`MissionDef` → `BriefingDef`).
  * Let the level own its room-to-acoustics table.
  * Make the tests use level markers instead of literals.
* **Complexity:** M. **Blocks public release:** No. **Blocks expansion:** Yes. **Confidence:** High.

**BR-04 · Positional gameplay sounds inside reverb zones are heard only through the reverb (no dry signal)**
High (provisional) · audio · Confirmed mechanism; audibility needs a runtime A/B listen

* **Evidence** [CODE][DOC]:
  * The pooled 3D players use `area_mask = 1 << 5` (`sfx.gd:34`).
  * Every room has a reverb `Area3D` with `reverb_bus_amount = 1.0` and `uniformity 0.6` (e.g. `antechamber.tscn:225-233`).
  * The reverb buses run `dry = 0.0` with a 0.15 high-pass (`sfx.gd:239-247`).
  * The project's own measurement (`REVIEW_M44_AMBIENCE.md:15-17`) established that in Godot 4.7 a 3D player inside a non-overriding reverb area sends no dry signal. Only the room beds were fixed (`level.gd:248-252`).
  * The same document lists robot sounds, impacts, doors and player foley as "same engine behaviour … left unchanged" (`:73`).
* **Failure scenario:** the Teslabot charge tell (0.40–0.62 s), the alert chirp, footsteps and reload foley reach the player as diffuse, high-passed reverb. Onset clarity and direction are smeared.
* **Impact:** degrades the main readability channel of a CQB game against its main threat.
* **Fix:** let the zones override the bus to a dry-plus-send path, or give gameplay cues `area_mask = 0` with an explicit reverb send. Then compare by ear.
* **Complexity:** S. **Blocks public release:** Yes (quality). **Confidence:** High on the mechanism, Medium on perceived severity (the owner approved the current sound in a play session).

**BR-05 · The default graphics preset depends on SDFGI, which the project measured as unstable, and no visual test covers it**
High · rendering · Architectural risk

* **Evidence:**
  * The default preset is High (`settings.gd:32`); High and Ultra enable SDFGI (`settings.gd:411-423`).
  * `REPORT_M52_STAGE0.md:86` (§3): with an identical level state, "whole surfaces came out lit in one run and dark in the next" (mean difference 10.8, worst tile 140/255).
  * Golden captures therefore switch SDFGI off (`m52_tests.gd:405-409`), and `WINDOWS_ARM64.md` lists SDFGI as not verified.
  * Interior walls are 0.25–0.35 m thick against `sdfgi_min_cell_size 0.15`. [CODE][DOC]
* **Failure scenario:** the look most players get shows leaks, or surfaces that light inconsistently from run to run. Nothing in the pipeline would notice.
* **Impact:** first impressions and visual consistency.
* **Fix:**
  * Make the GI decision explicitly: either SDFGI on Ultra only with authored fill lights for High, or per-room VoxelGI. LightmapGI does not suit switchable rooms.
  * Then add a converged, player-profile capture set with a perceptual metric.
* **Complexity:** M–L. **Blocks public release:** Yes (at least the decision plus a normal-play check). **Confidence:** Medium.

**BR-06 · No occlusion culling; presets do not scale CPU or draw-call cost; the performance envelope is unverified beyond two high-end GPUs**
High (provisional) · performance and platform · Architectural risk

* **Evidence:**
  * No `OccluderInstance3D` and occlusion culling is off (`project.godot`) [CODE].
  * About 1,400 room meshes; each Teslabot is about 87 separately animated mesh parts.
  * Presets change GI, SSR, SSAO, fog, anti-aliasing, the shadow atlas and the LOD threshold, but not light count, shadow casters, visibility ranges, particles or decals (`settings.gd:400-440`).
  * 5,895 draw calls on High [DOC `AUDIT_0.4.5.md:106`].
* **Historical benchmarks** [DOC]:
  * Arc B580, 1080p: Low 153 / Medium 145 / High 125 / Ultra 103 FPS (`REPORT_M4.md` §8).
  * A combat capture shows "55 FPS (18.0 ms, min 13)" at High [CAPTURE `captures/m53c/charge_committed.jpg`].
  * NVIDIA N1X: Vulkan Low 105 vs Medium 102 vs High 84 FPS. Low is barely faster than Medium. Emulated x64: 33–41 FPS on all presets (`WINDOWS_ARM64.md`).
* **Memory:**
  * Recorded texture memory is 1.24–1.98 GB (most often 1,784 MB) across hundreds of historical result files [DOC].
  * On the audit machine (integrated GPU), 1.81–2.00 GB texture and 2.05–2.24 GB video memory at level load on default settings [RUN-PARTIAL].
  * The static texture assets account for only about 0.4–0.5 GB, so most of this is render targets, GI, shadow, probe and fog buffers [HYPOTHESIS].
* **Failure scenario:** on CPU-bound machines or 2–4 GB GPUs no preset rescues the frame rate. Integrated GPUs share memory with the system.
* **Fix:**
  * Add per-room occluders; the walls are boxes, so this is cheap.
  * Merge robot parts per bone.
  * Add per-preset light, shadow-caster and visibility-range budgets.
  * Measure memory per preset.
  * Define and test a minimum specification on AMD, older NVIDIA and an integrated GPU.
* **Complexity:** M. **Blocks public release:** No, but Yes if a minimum spec is advertised. **Confidence:** High on the structure; performance numbers are provisional.

**BR-07 · Gameplay tuning has never been measured; tests cannot measure fairness or fun**
High · design and process · Design limitation

* **Evidence:**
  * `KNOWN_ISSUES.md` §4: "Movement, climb and recoil values were set without a play session"; "Difficulty and temperament numbers were set without a play session".
  * Playtime is estimated, not measured (`REPORT_M4.md` §7).
  * The mission tests run in god mode with logged teleports and time skips (`m4_tests.gd:3-9`, `autopilot.gd:55`).
  * There is no telemetry: no per-death cause, no time per stage, no damage-source log for normal play. [DOC][CODE]
* **Impact:** the qualities that matter most to players (fairness, pacing, difficulty curve) are unknown, while the infrastructure for structural regressions is extensive.
* **Fix:**
  * Add lightweight, local-only run telemetry: stage times, deaths with killer, distance and difficulty, shots and hits, checkpoint restarts. Write it to `user://` and add an opt-in export.
  * A handful of owner sessions per difficulty then gives real tuning data without a large manual test campaign.
  * Add an AI-vs-AI or "non-god autopilot" survival simulation as a balance smoke test.
* **Complexity:** S–M. **Blocks public release:** Yes (quality). **Confidence:** High.

### Medium

**BR-08 · No persistent save; checkpoints live in memory only**
Medium · systems · Design limitation

* **Evidence:** `ARCHITECTURE.md` "Checkpoints live in memory only". The only file I/O is `user://settings.cfg` (`settings.gd:234`). The quit dialog says "Progress in this mission, checkpoints included, is not kept" (`menus.gd:271`). [CODE]
* **Impact:** acceptable for one 20-minute mission; it blocks a campaign.
* **Fix:**
  * Serialise `Game.checkpoint`. It is already a plain Dictionary of primitives plus `Transform3D`, so JSON or `ConfigFile` works with version tagging.
  * Add campaign progress (missions unlocked, best stats).
* **Complexity:** S–M. **Blocks public release:** No (demo), Yes (campaign). **Confidence:** High.

**BR-09 · A single enemy god class and a code-only animation pipeline**
Medium · architecture and content pipeline · Architectural risk

* **Evidence:**
  * `teslabot.gd` is 1,663 lines. It covers perception, decisions, combat, steering, door handling, damage, armour debris, death simulation, audio and LOD.
  * Animation is fully procedural: `bot_anim.gd` (IK gait, springs), `fp_arms_skinned.gd`, and code-choreographed reloads (`weapon.gd`).
  * No `AnimationTree` is used for enemies.
  * Temperaments are parameter sets on the same body (`bot_profile.gd`). [CODE]
* **Impact:** a second enemy archetype (a drone, a heavy unit) means writing a new body, animation and AI in code. Animators cannot contribute. Reload fidelity is limited by code choreography.
* **Fix:**
  * Split Teslabot into components: Perception, Brain/StateMachine, Locomotion, Weapon, DamageModel, Presentation.
  * Make the archetype a resource.
  * Allow authored `AnimationTree` clips alongside the procedural layers (hit reactions and IK can stay procedural).
* **Complexity:** M–L. **Blocks public release:** No. **Confidence:** High.

**BR-10 · Main-thread level loading; the threaded path crashes the engine**
Medium · loading · Architectural risk

* **Evidence:**
  * `GameRoot.threaded_loading` is false (`game_root.gd:33,106-113`), because the threaded path caused heap corruption (0xC0000374) in 2 of about 90 starts [DOC `KNOWN_ISSUES.md` D1]. The cause was not investigated.
  * Level-ready time measured 6.9–10.7 s in editor runs on the audit machine [RUN-PARTIAL], against 1.9 s headless [HEADLESS], which suggests resource and GPU work dominates.
  * The navigation mesh is baked at load from the colliders (`game_root.gd:178`).
  * The loading screen cannot animate during the load, and a failed load has no exit button (`loading_screen.gd`, `game_root.gd:147-153`).
* **Impact:** larger levels mean longer frozen loads, possible "Not Responding" on Windows, and no path to streaming.
* **Fix:**
  * Reproduce the crash on 4.7.2 and report it upstream (or test the current 4.x).
  * Bake the navigation mesh offline (planned "stage 5").
  * Give the failure screen a way back.
* **Complexity:** M. **Blocks public release:** No. **Blocks larger environments:** Yes. **Confidence:** High.

**BR-11 · The visual regression gate is hardware-locked and does not test what ships**
Medium · QA · Architectural risk

* **Evidence:**
  * Captures are judged only against the same adapter and driver; any other machine ends INVALID (`validation/README.md`).
  * Sets exist for the Intel Arc B580 (recorded *before* the door-frame correction, so stale) and the NVIDIA N1X.
  * The capture profile disables SDFGI, TAA, FXAA, auto-exposure and fog reprojection, freezes flicker, and hides robots, effects, HUD and viewmodel (`m52_tests.gd:30-46,387-462`).
  * CameraAttributes (exposure) are not fingerprinted (`level_fingerprint.gd:301-316`).
  * CI has no GPU (`windows-builds.yml:15-16`). [CODE][DOC]
* **Impact:** it is an excellent refactor-equivalence check, but a weak guard for lighting, exposure, material and preset regressions, and it cannot run anywhere but two machines.
* **Fix:**
  * Add a player-profile capture set (GI on and converged, exposure frozen at its converged value) with SSIM or FLIP tolerances.
  * Add state poses (dark room, emergency, blackout).
  * Fingerprint the environment and camera attributes.
  * Re-record the Intel sets.
* **Complexity:** M. **Blocks public release:** No. **Confidence:** High.

**BR-12 · ARM64 release metadata is stale (0.5.4.0) and nothing checks preset consistency**
Medium · release · Confirmed defect

* **Evidence:**
  * `export_presets.cfg:125-126,170-171`: `file_version` and `product_version` are `"0.5.4.0"` for both ARM64 presets.
  * `export_path` is `dist/BREACH_0.5.4_arm64` (line 102).
  * Every preset's `file_description` still says "M4 mission, M5.1 foundation".
  * `build_release.ps1` reads `config/version` only for the folder name. [CODE]
* **Impact:** an ARM64 0.5.5 executable reports 0.5.4.0 in Windows file properties.
* **Fix:** generate preset versions from `project.godot`, or fail the build on a mismatch.
* **Complexity:** S. **Blocks public release:** Yes (trivial). **Confidence:** High.

**BR-13 · The export audit runs before the import, so on a clean checkout it under-reports reachable files**
Medium · release tooling · Confirmed defect

* **Evidence:**
  * `build_release.ps1:90` runs `export_audit.py` in step 1; the import is step 2 (line 97 onward).
  * `dump_dependencies.gd` resolves `uid://` references, which needs `.godot/uid_cache.bin`.
  * In the same CI job: "reachable by the shipped game: **442**" before the import against **543** after (CI log lines 292 / 338). [CI][CODE]
* **Failure scenario:** an exclude-filter change drops a resource that is reachable only through `uid://`, the clean-checkout build reports nothing wrong, and the game silently loses an asset.
* **The audit also misses binary-resource edges after import.** In this audit's build, the post-import audit reported 441 exported files (160.4 MiB) as "unreachable", 133 MiB of them under `assets/models/ph` (build log kept with the local evidence). Tracing one example disproves that: `control.tscn` → `assets/models/meshes/SchoolChair_01/SchoolChair_01_Mesh.res` (a binary `RSRC` file containing `res://assets/models/materials/SchoolChair_01/SchoolChair_01.tres`) → `assets/models/ph/SchoolChair_01_*_1k.jpg`. The textures are reachable. This is not dead weight; the tool fails to follow binary mesh → material dependencies. The same list also names 82 files under `scenes/levels/substation_9b` and decals that the effects code loads by path at run time. Static reachability is unreliable here in general.
* **Impact:** the audit's "nothing the game can reach is excluded" guarantee is weaker than it states, both before the import (`uid://`) and after it (binary edges). Someone trusting its "unreachable" list to slim the build would strip textures in use.
* **Fix:**
  * Run the audit after the import, and fail if the UID cache is missing.
  * Resolve dependencies by loading binary `.res` files (or follow `ResourceLoader.get_dependencies` recursively for the remapped path).
  * Add a known-reachable chain (scene → mesh `.res` → material → texture) as a self-test of the audit.
* **Complexity:** S. **Blocks public release:** No. **Confidence:** High.

**BR-14 · Platform support claims exceed what has been demonstrated**
Medium · platform · Design limitation

* **Evidence:**
  * The CI ARM64 check is the PE machine type plus `Breach.exe --headless --quit` (`windows-builds.yml:126-131`). That uses dummy rendering and audio drivers, so Direct3D 12, shaders, input and audio are never exercised.
  * ARM64 hardware evidence is one ASUS ProArt P14 with an NVIDIA RTX Spark N1X, described in prose; no result files are committed. Direct3D 12 performance is "pending", and the D3D12-to-Vulkan fallback has never been triggered (`WINDOWS_ARM64.md`).
  * x64 hardware: Intel Arc B580 and NVIDIA N1X only. There is no AMD, no older NVIDIA, no integrated-GPU run, no Snapdragon/Adreno (the mainstream Windows-on-ARM hardware) and no Linux / Steam Deck.
  * The renderer fallback policy is undefined (`RELEASE.md:110-111`, "cannot start the game"), and shipped code never checks the active renderer.
  * The UI depends on Windows system fonts (Bahnschrift, Cascadia) (`ui_kit.gd:35-54`). [CODE][CI][DOC]
* **What *is* sound:** native ARM64 and x64 emulation are clearly separated (distinct presets, a feature tag, zip names and PE checks), and the guard against ETC2/ASTC-only textures is good.
* **Fix:**
  * Label ARM64 "experimental".
  * Commit hardware result files.
  * Test on Snapdragon X, AMD and an Intel iGPU.
  * Set the fallback flags explicitly and show a friendly message on an unsupported renderer.
  * Bundle OFL fonts.
* **Complexity:** M. **Blocks public release:** No, if labelled honestly. **Confidence:** High.

**BR-15 · A personal path remains in committed files, although the docs say it was removed**
Medium · privacy · Confirmed defect

* **Evidence:** several committed capture logs still contain a local user-profile path, and the same path is in history. `KNOWN_ISSUES.md:121-123` says "The file was corrected", but only one file was fixed. [GIT] *Redacted in this edition: the exact files and occurrence counts are in the local audit evidence, so that this public document does not point to them.*
* **Fix:** scrub the affected files now (a repository-wide search for local user-profile paths finds them). A history rewrite is optional, and it is an owner decision.
* **Complexity:** S. **Blocks public release:** No (low sensitivity), but advisable. **Confidence:** High.

**BR-16 · No controller support; menu keys are fixed**
Medium · input · Design limitation

* **Evidence:**
  * Binding accepts only `InputEventKey` and `InputEventMouseButton` (`settings.gd:453-460`); the rebinding screen drops other events (`settings_screen.gd:520`).
  * Look is mouse-only (`player.gd:283`).
  * Esc is tested as a physical key (`menus.gd:106`).
  * Menu navigation keys and the briefing's Enter/Space cannot be rebound. [CODE]
* **Impact:** no Steam Deck or couch play; accessibility suffers.
* **Fix:** add a joypad bind slot, analogue look with curves, `ui_cancel` routing and glyphs.
* **Complexity:** L. **Blocks public release:** No for a keyboard-and-mouse PC demo. **Confidence:** High.

**BR-17 · Accessibility and readability gaps**
Medium · UI · Design limitation

* **Evidence** [CODE]:
  * Briefing labels are 9–12 px and map labels 10–11 px at 1080p (`briefing.gd:166,244,…`; `tactical_map.gd:207,…`), with no UI scale option. At 1280×720 they render at about 6–8 physical pixels.
  * No captions for gameplay sounds, and no message log.
  * Aim, sprint, lean and interact are hold-only; crouch is toggle-only.
  * "Camera motion" turns off only bob and roll. Recoil and hit shake, the sprint FOV kick, the hurt chromatic split and the vignette cannot be turned off.
  * No reduced-flashing option, although lights flicker at 0.03–0.4 s intervals (`game_root.gd:319-325`) and there are arcs and muzzle flashes.
  * No colour-blind mode or crosshair customisation.
  * No localisation: string literals, no `tr()`.
  * Ultrawide gets *Hor−* FOV (`KEEP_WIDTH`, `player.gd:143`): about 46° vertical at 21:9 and 90° (BR-23).
* **Good:** cues are redundant by shape and sound, not colour-only; three difficulty levels with clear summaries; rebinding; invert-Y; separate ADS sensitivity; an FOV slider.
* **Complexity:** M. **Blocks public release:** No (demo); partly for commercial. **Confidence:** High.

**BR-18 · Objectives that cannot fail; limited tension systems**
Medium · mission design · Design limitation

* **Evidence:**
  * The upload pauses ("jammed") while a robot is within 3 m, but never regresses or fails (`relay_console.gd:72-87`).
  * The lift hold is a countdown.
  * Waves are scripted on fixed triggers.
  * The cast is fixed by roster-id hash (`bot_profile.gd:pick`).
  * Spawns are fixed. [CODE]
* **Impact:** the mission's dramatic beats rely on the player's death as the only failure; replays play out identically.
* **Fix:**
  * Add upload regression or failure under pressure.
  * Add timed reinforcement escalation.
  * Seed spawn and patrol variants and the temperament mix per run, with a seed in the debrief.
* **Complexity:** S–M. **Blocks public release:** No. **Confidence:** High.

**BR-19 · HUD messages overwrite each other, and HUD timers run during pause**
Medium · UI · Confirmed defect

* **Evidence:**
  * There is a single message label, overwritten by every `Game.say` (`hud.gd:235-237`).
  * The hold-progress text is re-sent every frame (`mission_runner.gd:374`).
  * A 2 s checkpoint message can replace a 5–7 s story line.
  * The HUD is PROCESS_MODE_ALWAYS, so message and damage-wedge timers expire and the low-HP heartbeat keeps playing in the pause and settings screens (`hud.gd:49,348-366`).
  * There is no focus-loss pause. [CODE]
* **Fix:** a message queue with priorities, timers that stop in pause, a log in the pause menu, and auto-pause on `NOTIFICATION_APPLICATION_FOCUS_OUT`.
* **Complexity:** S. **Blocks public release:** No. **Confidence:** High.

**BR-20 · The robot eye light and charge light shine through walls and into the fog**
Medium (provisional) · rendering · Likely defect

* **Evidence:** the eye light is a `SpotLight3D` with range 9 m and 24°, `shadow_enabled = false` and `light_volumetric_fog_energy = 0.6` (`teslabot.gd:186-195`); the charge omni is also unshadowed. [CODE]
* **Failure scenario:** a red cone or fog shaft leaks into the player's room and gives away a robot behind a wall. Information is leaked unintentionally, and the art reads as broken.
* **Fix:** no fog contribution, a shorter range, or a fake emissive cone mesh.
* **Complexity:** S. **Blocks public release:** No. **Confidence:** Medium (engine behaviour; not run).

**BR-21 · Steam purge is invisible on the Low preset**
Medium · rendering and gameplay consistency · Confirmed defect

* **Evidence:** `steam_valve.gd:20-23` animates a `FogVolume`, and fog volumes render only with volumetric fog, which Low disables (`settings.gd:416-417`). Robots are still blinded (`Game.obscure_room`). [CODE]
* **Impact:** on Low, gameplay and visuals disagree: the player cannot see the cover that the robots are "blinded" by.
* **Fix:** a particle or mesh fallback when volumetric fog is off.
* **Complexity:** S. **Blocks public release:** No. **Confidence:** High.

**BR-22 · Shooting out a room's breaker does not re-capture that room's reflection probe**
Low–Medium · rendering · Confirmed defect (narrowed by the lead auditor)

* **Evidence:** `breaker.gd:_kill` → `Game.set_room_lit(room, false)`, which only toggles `light.visible` (`game.gd:117-123`). The probes are update-once. `_refresh_probes()` exists and runs for emergency lighting and blackout (`substation_9b_mission.gd:244,343`), but **not** for per-room power cuts. [CODE]
* **Impact:** metal floors and ceilings (metallic 0.8–0.9) keep reflecting lamps in a room the player just darkened, which undercuts the power-cut mechanic visually.
* **Fix:** call the probe refresh from `set_room_lit`, or dim probe intensity for dark rooms.
* **Complexity:** S. **Blocks public release:** No. **Confidence:** High on the code path, Medium on visibility.

**BR-23 · Ultrawide players get less vertical view**
Medium · camera · Design limitation

* **Evidence:** `camera.keep_aspect = KEEP_WIDTH` with a horizontal FOV of 70–110° (`player.gd:143`, `settings.gd:183`). At 21:9 and 90° the vertical FOV is about 46°, against 59° at 16:9. [CODE]
* **Fix:** Hor+ (`KEEP_HEIGHT` with a 16:9-equivalent FOV), and update the crosshair spread maths (`hud.gd:384`).
* **Complexity:** S. **Blocks public release:** No. **Confidence:** High.

**BR-24 · Shadow atlas contention and an inaccurate claim in the docs**
Medium · rendering · Design limitation plus a documentation defect

* **Evidence:**
  * 27 statically shadowed lights on the default quadrant split. Shadow resolution in the halls depends on the order lights were registered (`REPORT_M52_STAGE1.md:185-245`).
  * Slots are re-fitted after 0.5 s, so shadow sharpness pops as the player turns.
  * On Low (a 2048 atlas) slots are 512 px or less.
  * `ARCHITECTURE.md` claims "only about a dozen cast shadows". [CODE][DOC]
* **Fix:** per-preset atlas subdivisions; fewer shadowed key lights with unshadowed fill; correct the doc.
* **Complexity:** S–M. **Blocks public release:** No. **Confidence:** High.

**BR-25 · The material approach caps asset quality**
Medium · art pipeline · Design limitation

* **Evidence** (`matlib.gd:19-51,108-127,261-307`) [CODE]:
  * Every level surface uses world-space triplanar projection from 21 CC0 sets: no authored UVs, no unique detail, and the floor repeats every 4 m.
  * That costs about 12 texture fetches per pixel on walls and floors.
  * The worn-paint shader blends tangent-space normals from object-space projections without reorienting them.
  * The hazard shader uses an unfiltered `step(fract())`, so it shimmers when TAA is off (Low and Medium).
  * The same shader source is duplicated in code and in baked `.gdshader` files.
* **Impact:** the "smeared floor" and flat-wall look seen in the captures is structural, not a tuning problem.
* **Fix:** author UV-mapped hero geometry and trim sheets for the key spaces, keep triplanar for filler, reorient normals, and keep one shader source of truth.
* **Complexity:** M–L. **Blocks public release:** No. **Confidence:** High on the code; the visual effect is subjective.

**BR-26 · Repository weight and hygiene**
Medium · repository · Confirmed

* **Evidence** [GIT]:
  * The pack is 1.01 GiB, and `captures/` is 59 % of packed blobs.
  * About 181 MiB of videos were committed as normal blobs before LFS, so they are duplicated in history.
  * 278 importer-written `.res` meshes are committed; they are host-dependent (the ARM64 import changed 18), although they reproduced cleanly on x64 here.
  * The default branch is named `m43-quality-pass`; `master` is stale; 10 merged feature branches were not deleted.
  * 53 CRLF and 119 LF source files are mixed, and the level fingerprint depends on `matlib.gd` staying CRLF.
  * 42 non-ASCII file names (`…BézierCurve_NNN.res`).
* **Impact:** slow clones, fragile tooling, confusing branch semantics.
* **Fix:** move `captures/` to release assets or a separate repository, rename the default branch to `main`, archive `master`, add `.gitattributes` normalisation with explicit exceptions, and rename the non-ASCII sub-resources.
* **Complexity:** M (L if history is rewritten). **Blocks public release:** No. **Confidence:** High.

**BR-27 · "Current" documentation is stale or contradictory**
Medium · documentation · Confirmed

* **Evidence** [CODE]:
  * `DEV_JOURNAL.md` "How to continue (always current)" says M5.3C is "not merged".
  * `KNOWN_ISSUES.md` is "at 0.5.2".
  * `RELEASE.md` and `LICENSING.md` are "as of v0.5.1"; LICENSING item 5 says a model "is still exported", but it is excluded.
  * `RELEASE.md:55-57` says CI builds "of each architecture" on matching runners; in fact the x64 runner builds both.
  * README says the regression set takes about 30 minutes; `validate.ps1` says about 20.
  * The shadow-count claim is wrong (BR-24).
* **Impact:** the documentation looks authoritative, so stale statements mislead future work, including AI-assisted work.
* **Fix:** one living status document; mark milestone reports as historical; add a version-consistency check.
* **Complexity:** S. **Blocks public release:** No. **Confidence:** High.

**BR-42 · Most logic tests cannot run headless or in CI, because test functions capture screenshots unconditionally**
Medium · QA · Architectural risk

* **Evidence** [HEADLESS][CODE]:
  * `autopilot.shot()` awaits `RenderingServer.frame_post_draw` (`autopilot.gd:277-282`), which a headless engine never emits. `legal` stalled at exactly that step.
  * Of the logic tests, `m4mission` (9 captures), `checkpoint`, `navigation`, `gameroot` and `checkpoint-ammo` (1 each) all capture. They could not be run here, and they cannot run on GPU-less CI runners.
* **Impact:** the most important behavioural checks (the full objective chain, checkpoint death and restart, navigation routes, restarts) can only run on a GPU workstation, by hand.
* **Fix:** make `shot()` a no-op under `DisplayServer.get_name() == "headless"`, and add a `-Headless` mode to `validate.ps1`. The logic subset then becomes a CI gate (pairs with BR-01).
* **Complexity:** S. **Blocks public release:** No. **Confidence:** High.

**BR-43 · Checkpoint fidelity gaps (known, still open)**
Medium · systems · Confirmed defect (self-declared)

* **Evidence:**
  * Stage TIMER triggers and stage clocks are not stored (`KNOWN_ISSUES` D6; `mission_runner._timed` and `_stage_t` are not in `save_checkpoint`).
  * Doors return closed after a restore.
  * `MissionRunner.validate()` runs only in tests, so a wrong definition fails at the point of use (D7).
  * Restored ammunition is clamped to each weapon's base reserve, by index (`_restore_ammo`). [CODE][DOC]
* **Fix:** save the stage clock, timers and door state; call `validate()` at load in debug builds and log the problems in release builds.
* **Complexity:** S. **Blocks public release:** No. **Confidence:** High.

### Low

| ID | Finding | Location / evidence | Impact | Fix (complexity) | Blocks public release | Conf. |
|---|---|---|---|---|---|---|
| BR-28 | Release build presents as a development build | `main_menu.gd:287` "BUILD %s · DEVELOPMENT"; credits "Relay Nine Project / Made for this project" (`credits_screen.gd:46-51`); permanent HUD key strip (`hud.gd:340-341`). The executable's own FileDescription reads "…M4 mission, M5.1 foundation; development build" [HEADLESS, built exe] | Unprofessional first impression | Feature-gated footer, real credits (S) | Yes (trivial) | High |
| BR-29 | Test and dev flags reachable in release builds | `--autotest`/`--bench` enable sandbox mode and disable player input (`game.gd:32`, `player.gd:281`); `--mission=` with `--autotest`; `--skip-menu`; `--quality=`; `--nosdfgi`. The `validation` feature tag is defined but never checked | Low risk (local flags only), but confusing support cases | Gate on `OS.has_feature("validation") or OS.has_feature("editor")` (S) | No | High |
| BR-30 | A failed level load is a dead end | `game_root.gd:147-153`, `loading_screen.fail()` only shows text; no button or input | Player must Alt+F4 | Add "Back to menu" (S) | No | High |
| BR-31 | Alt+Enter may activate the focused menu button | Fullscreen toggle in `_unhandled_key_input` (`settings.gd:157-164`) runs after GUI `ui_accept` | Possible accidental Deploy or Exit | Handle in `_shortcut_input` (S) | No | Medium (runtime unverified) |
| BR-32 | Esc from the loadout returns to the pause menu instead of resuming | `menus.gd:111-113,123,255-256` | Minor friction | Return to the state the loadout came from (S) | No | High |
| BR-33 | Settings file robustness | `bool()` on Variants (`settings.gd:177,184-185,189`) aborts a load part-way on hand-edited values; non-atomic save (`:234`) | Silent reset of settings | Typed parsing, write to temp then rename (S) | No | Medium |
| BR-34 | Voice stealing has no priority | 40-voice 3D pool and 40-voice weapon pool with round-robin steal (`sfx.gd:86-87,120-121`). At 760 RPM the rifle uses about 38 voices/s | Tells may be cut during heavy fire | Priority classes, reserved voices for tells (M) | No | Medium |
| BR-35 | Small effect defects | Overload scorch decal always at y = 0 (`fx.gd:366`), wrong on galleries at y = 4.2; bullet decals parented to the root, so they float when doors swing (`fx.gd:178-198`); shell casings have no collision and "tink" wherever they are after 0.45 s (`weapon.gd:685-698`) | Visual polish | Raycast placement, parent decals to the hit body (S) | No | High |
| BR-36 | Dead fallbacks and unused content | 47 `ResourceLoader.exists("res://assets/audio/…")` fallbacks in game code; the M3 shot-audio path cannot trigger (`weapon.gd:891-893`); unused audio (`extraction_alarm`, `shot_distant_*`, `robot_scuff_*`); `tools/glb_external_meshes.gd.uid` is orphaned | Maintenance noise | Remove the fallbacks, prune assets (S) | No | High |
| BR-37 | Two environments with different tonemappers; runtime shaders cannot be pre-baked | Menu: ACES at exposure 1.12 (`main_menu.gd:97-134`); game: AgX at 1.45 plus auto-exposure (`game.tscn`); runtime `Shader.new()` in `matlib.gd` | Inconsistent look; shader-compile hitches (one 1,447 ms first frame seen [RUN-PARTIAL]) | One shared Environment; `.gdshader` resources; ubershader/pipeline warm-up check (S) | No | Medium |
| BR-38 | Supply chain not hardened | Actions pinned by tag, not SHA; the Godot SHA-512 list comes from the same release; cached tools are not re-hashed after a cache hit; no build attestation | Low | Pin SHAs, commit the expected hashes, attest (S) | No | High |
| BR-39 | Release build allowed from a dirty tree or without Python checks; unsigned 510 MiB single executable | `build_release.ps1:72-95`; `codesign/enable=false` | SmartScreen and antivirus friction; unverifiable builds | Refuse dirty or Python-less Release builds; plan code signing (S / M) | Yes for commercial (signing) | High |
| BR-40 | Encapsulation leaks | 30 cross-object private-member accesses in game code (e.g. `w._flash`, `w._reload_t`, `player._land_dip`, `player._crouch_blend`); `tools/dev/*.gd` reach into private members (self-declared) | Refactors break silently | Public accessors (S) | No | High |
| BR-41 | Player, HUD and menus are built entirely in code | `player.gd:121-208`, `game_root.gd:184-194`, all of `ui/*.gd` | Designers cannot iterate in the editor; very long functions (`settings_screen._input` 277 lines, `player._physics_process` 188 lines) | Gradual move to scenes (M) | No | High |

### Classification index

This index groups the findings above without changing them. For the Low items, which carry no type in the table, the classification is assigned in this edition.

**Confirmed defects.** Established in code, configuration, CI or history; their impact may still be provisional.
BR-01 (process), BR-04 (mechanism confirmed; audibility unverified), BR-12, BR-13, BR-15, BR-19, BR-21, BR-22, BR-24 (documentation part), BR-26, BR-27, BR-28, BR-29 (by design), BR-30, BR-32, BR-35, BR-36, BR-39, BR-40, BR-43

**Architectural risks.** Sound today, but they will cost the project as it grows or ships.
BR-02 (legal), BR-03, BR-05, BR-06, BR-09, BR-10, BR-11, BR-33, BR-34, BR-38, BR-42

**Design limitations and recommendations.** Deliberate or missing features, not errors.
BR-07, BR-08, BR-14, BR-16, BR-17, BR-18, BR-23, BR-24 (atlas design), BR-25, BR-37, BR-41

**Unverified hypotheses.** These need a runtime check, and most need a GPU:
* the audibility of BR-04 and BR-34;
* SDFGI behaviour in normal play (BR-05);
* the performance envelope and memory attribution on mid- and low-end GPUs (BR-06);
* the robot light leak (BR-20);
* the Alt+Enter activation (BR-31);
* environment state after a restart from blackout;
* FSR2 ghosting on transparent effects;
* the UI font fallback under Proton;
* the renderer fallback chain on 4.7.2;
* the rest of the export audit's "unreachable" list beyond the one traced chain (BR-13).

**Remaining owner decisions.**
* Licence, rights holder, contribution policy and AI-authorship statement (BR-02).
* The player-facing enemy name and a trademark search (BR-02).
* GI strategy for the default preset (BR-05).
* Renderer fallback policy and ARM64 support status (BR-14).
* Whether to rewrite history for BR-15.
* Relocating `captures/` and renaming the default branch (BR-26).
* Validation policy: re-instating an acceptance gate (BR-01).
* Difficulty targets for tuning (BR-07).
* Save and campaign scope (BR-08).
* Controller scope (BR-16).

**GPU-dependent validation.** Not performed here; see the run list in §17.
* Golden captures.
* `m4mission`, `checkpoint`, `navigation`, `gameroot`, `checkpoint-ammo`, `briefing-flow`, `slowframes` and `legal`.
* Benchmarks per preset.
* A graphical run of the exported x64 build.
* An ARM64 build and run (Snapdragon).
* The BR-04 A/B listen.
* Visual checks for BR-05, BR-20 and BR-22.

---

## 7. Gameplay and creative assessment

*Provisional throughout: derived from code, data and captures, not from play.*

### Game identity and creative direction

* **Identity:** a single-operator infiltration of a power substation guarded by electric security robots.

  Most independent tactical shooters (police or military CQB against humans) build tension from human unpredictability. BREACH builds it from **legible machines**: telegraphed charges, functional weak points, and power and darkness as a resource. That is a genuinely distinct identity, and it is reflected in the mechanics, not just the theme.
* **What weakens the identity:**
  * no music and no antagonist voice (Relay Nine is present only as beeps);
  * the enemy's look (tan bevelled boxes) undersells the threat;
  * the name "Teslabot" borrows rather than owns.
* **Verdict:** a clear creative direction that the systems support well and the presentation supports weakly.

### Player motivation, pacing and tension

* **Structure:** infiltrate (release the lockdown and restore two breakers) → upload (40 s, defend the console) → complication (seal the countermeasure door, destroy three capacitor stacks with gunfire) → blackout → call the lift and hold → board.

  It has a proper twist in the middle and a change of lighting state (the emergency red, then the blackout), which is good pacing craft.
* **Tension sources:**
  * stealth (noise, darkness), with 17 units at the start and wave reinforcements;
  * the attack-token rhythm;
  * the mercy rule.
* **Weaknesses:** the defend and hold objectives cannot fail (BR-18); there are no stakes beyond death; there is no scoring, rating or debrief beyond stats.
* **Replayability is low:**
  * one route through fixed objectives;
  * a fixed cast (temperament by roster-id hash) and fixed spawns;
  * difficulty is the only variable.

  The three-difficulty design is thoughtful: behaviour and forgiveness change, health never does.

### Combat

* **Enemy:**
  * 300 HP robots. The rifle does 30 damage; torso hits are ×0.85, so about 12 torso hits (about 0.95 s of on-target automatic fire) per kill, 5 head hits, or 4 core hits. At OPERATOR the player dies to 4 arcs, with regeneration after 6 s.
  * Armour plates popping off give progressive feedback. Hit markers distinguish normal, weak-point and kill hits, with sound.
  * This is "armoured machine" pacing, deliberate rather than bullet-sponge, but untuned by play.
* **Readability:**
  * The charge tell (light, emitter glow, crackle, and a pitch that encodes wind-up speed) and the white committed flash are excellent design.
  * BR-04 (reverb-only audio) and BR-20 (light leaks) work against them.
  * The haze seen in captures reduces enemy legibility at 10–15 m [CAPTURE].
* **Variety:** one enemy body; four temperaments that differ in colour, pitch, preferred range, role and aggression; two weapons. No grenades or utilities beyond shield, night vision and breach; no melee; no penetration.
* **Conclusion:** the *design* of combat is above typical indie standard. Its *breadth* is prototype-level, and its *feel* is unverified.

### Movement and controls

* The model is well built (section 4.4). Lean is speed-capped at 3 m/s, and ADS slows the player to 2.7 m/s × weapon factor.
* Mantling to 1.35 m onto any non-door collider may open unintended routes. The project says the level was not explored for these [DOC].
* No gamepad (BR-16); hold-only actions (BR-17).

### Enemy AI and navigation

* **AI:** the strongest system (section 4.1).
* **Weaknesses:**
  * it is one archetype;
  * profiling instrumentation stays in the hot path (`Fx.events` dictionary writes every think, `teslabot.gd:919-923`);
  * there is no visual debug overlay in the shipped code.
* **AI LOD:** ticks at 40 Hz beyond 22 m; animation is thinned by distance and frustum.
* **Navigation:**
  * The mesh is baked at load from the colliders; doors are blocked or unblocked.
  * The crawlway is excluded from robot paths (a design rule, tested).
  * Every route and spawn lies on the mesh: the project's `navigation` test claims this, but it could not be run headlessly here (BR-42).

### Health, damage, equipment and ammunition

* **Health:** 100 HP, with a regeneration delay of 4.5 / 6 / 8 s by difficulty.
* **Checkpoint floors:** a minimum of 60 / 40 / 30 HP, and minimum ammunition × 1.35 / 1.0 / 0.8.
* **Caches:** stocked × 1.25 / 1.0 / 0.8, with carry limits enforced.
* **Shields and night vision:** the shield is checkpointed (a standing shield counts as carried); the night-vision battery drains in 75 s and recharges in 40 s.
* Coherent and data-driven.

### Interaction, doors and traversal

* Hold-to-interact with progress; a reach animation for the support hand; door breach (kick) with noise; locked doors stop robots.
* Doors return closed after a checkpoint restart (BR-43).

### Pause, restart and death

* Pause freezes the simulation clock (`Game.now()`), and the units' timers use it.
* Death → FAILED → after 2.5 s the end screen, offering a restart from the checkpoint or of the mission.
* A restart reloads the scene with `Game.checkpoint` pending.
* The headless checkpoint-state runs confirm that what each of the three checkpoints restores matches the stored references [HEADLESS].
* Gaps: no focus-loss pause; HUD timers run during pause (BR-19).

### Distinctions

| Confirmed defects (gameplay-facing) | Design limitations | Subjective preferences |
|---|---|---|
| BR-19, BR-21, BR-22, BR-35, BR-43 | BR-08, BR-16, BR-17, BR-18, BR-23 | robot TTK, haze density, the absence of music |

---

## 8. Graphics and audio assessment

*Provisional: static analysis plus historical captures. Files inspected: `captures/m53c/charge_committed.jpg`, `captures/m53a/11_hud.jpg`, `captures/m53c/overload.jpg`, `captures/m53b/viewmodel_normal_before_after.jpg`, and golden captures `g03_corridor`, `g06_hall_deep`, `g10_pump_floor`, `g17_core_from_entry` (NVIDIA D3D12 set).*

### Rendering architecture [CODE]

* **Pipeline:** Forward+.
* **Lighting:** fully dynamic. 81 placed lights, 27 shadowed (20 spot, 4 cube-omni, 3 dual-paraboloid), plus runtime lights: emergency beacons, two per robot, a short-lived one per impact flash, night vision and the viewmodel. No baked GI, VoxelGI or occluders.
* **GI and reflections:** SDFGI at High (16 rays) and Ultra (32 rays + SSIL); a constant ambient. 13 box-projected update-once reflection probes; SSR from High.
* **Post-processing:** AgX tonemapping at exposure 1.45 with auto-exposure, glow, volumetric fog (density 0.022) from Medium.
* **Anti-aliasing and scaling:** FXAA on Low and Medium; TAA on High and Ultra. FSR2 below 0.99 render scale, and Low is capped at 0.77, so FXAA runs on top of FSR2 (BR-37).
* **Viewmodel:** on render layer 2, with its own neutral fill light.

### Visual presentation

* **Strongest image:** the corridor (concrete, green wainscot, hazard posts, cable trays, a floor stencil and good depth).
* **Halls, pump and dock:** flat, beige and hazy. Upper volumes sink into murk, and the floor reads as smeared blotches (BR-25). Hero props are primitive; the turbine is a banded cylinder, which `ROADMAP_M6` A2 itself acknowledges.
* **Core:** a strong focal point (the tesla coil), but its single-hue blue grade is inconsistent with the rest of the level.
* **Robots:** readable silhouettes, but bevelled box plates that look toy-like next to photo-scanned Poly Haven props and a fairly detailed rifle.
* **Viewmodel and HUD:** clean and readable.
* **Overall:** cohesive in direction but carried by fog and tonemapping. **Priority order:**
  1. **Lighting.** It is the biggest lever and the biggest correctness risk: BR-05, BR-20, BR-22, BR-24, and the haze budget.
  2. **Asset quality:** hero machinery, robot surfacing, trim sheets.
  3. **Rendering technology,** only where it serves those two: occlusion (BR-06) and the GI decision.
  4. **Art direction:** sound; it needs a written lighting and colour brief, not a redesign.

  Expensive features such as ray tracing or full lightmapping are **not** recommended.

**Editor vs export.** No discrepancy could be observed here. Structural risks:

* runtime-generated materials and shaders (`MatLib.remap_scene`, `Shader.new()`) cannot be pre-baked;
* the editor uses the project-level 8192 shadow atlas while the game's default preset uses 4096, so editor shadows look sharper than the game's (BR-37);
* the ARM64 texture-format trap, which the build script guards against.

The project's own exported-build captures are SHA-verified against their commit (`captures/m52_stage4/pass_e481b75/exe_baked/executable.json`) [DOC].

**Z-fighting.** The door-frame and wall coplanarity, which showed under Direct3D 12, was real and is fixed (`7a376c3`). A scan of all 13 room scenes found no duplicate boxes and no visible coplanar pairs with different materials (a reviewer's scan script, kept with the local evidence).

### Audio [CODE]

* **Assets:** 198 WAVs at 48 kHz, QOA-compressed.
* **Buses** are built at runtime: Master ← Effects ← (Weapons, four reverb buses); Ambience; Interface. A hard limiter on Master.
* **Voice pools:** 40 positional, 12 non-positional, 40 weapon, 12 wall-slap.
* **Strengths:**
  * room-aware layered gunfire with early reflections;
  * a charge tell whose pitch encodes wind-up time;
  * state-change servo and hydraulic sounds;
  * a capacitor whine before an overcharge rush;
  * room ambience beds muffled through walls;
  * a reload-noise mechanic.
* **Weaknesses:**
  * BR-04 (wet-only cues inside reverb zones);
  * no occlusion or obstruction for one-shot sounds, so robots behind walls sound as if they were in line of sight;
  * no priority voice management (BR-34);
  * **no music** and no ducking;
  * no voice: neither antagonist nor handler;
  * gameplay cues share the Interface bus with menu clicks (`sfx.gd:111-112`), so muting the UI mutes the objective chimes and hit markers.
* **Missing readability cues:** an edge-of-screen indicator or caption for off-screen alert, charge and rush; an optional noise meter. Today the damage wedge appears only after a hit.

---

## 9. Architecture and maintainability assessment

### Structure [CODE]

* **Layers:** Services (autoloads) → Components (`scenes/components`, `scripts/level`) → Level (`Level` contract, `BakedLevel` adopts scene nodes) → Mission (`MissionDef`, `MissionRunner`, optional `MissionScript`) → Director and Teslabot → GameRoot.
* The documented dependency rules are mostly honoured. The exceptions are known and listed: briefing and HUD tied to Substation 9-B; the mission script reaching into the runner's main node for the Environment (`substation_9b_mission.gd:340-342`); and `Game.State` (BR-03).
* **Signals and events:** 29 signals, 70 connections. `Game` is the event hub (`noise`, `message`, `objective_changed`, `reload_heard`, …). The noise bus is a good decoupling choice.
* **Global state:** `Game` holds the run state, statistics, rooms, lighting state, the checkpoint, the selected mission and the simulation clock. Room lighting state in an autoload is a smell, because it belongs to the level.

### Code quality metrics [CODE]

* **Strengths:**
  * 695 of 695 functions have return-type annotations;
  * consistent naming;
  * substantive comments that explain *why*;
  * numerically careful springs: a critically damped, step-size-independent integrator, proven by the `stability` test (14 checks PASS [RUN-PARTIAL]);
  * no real TODO, FIXME or HACK markers.
* **Weaknesses:**
  * god classes: `teslabot.gd` 1,663 lines, `briefing.gd` 1,118, `weapon.gd` 995, `player.gd` 967;
  * functions over 80 lines: 15, the longest 277 lines;
  * 30 private-member reach-ins (BR-40);
  * 47 asset-existence fallbacks (BR-36);
  * 0 `assert`s and 8 `push_error`s in game code; error handling is mostly "return quietly".

### Can it support a substantially larger game?

| Target | Supportable? | Prerequisites |
|---|---|---|
| Multiple missions | **Yes, after BR-03.** The runner and level contract are proven by the fixture mission. | Generic run state; briefing as data; a mission-select screen; level-owned acoustics; persistence (BR-08) |
| Larger environments | **Conditionally** | Occlusion (BR-06); offline navigation mesh bake; fixing or working around the threaded-loading crash (BR-10); shadow and light budgets per area |
| Additional weapons | **After refactor** | Inventory and slot abstraction; ammunition by type (BR-03); the weapon data model (`weapon_defs.gd`) is already data-driven |
| Additional enemy types | **After refactor** | Component split of Teslabot; an archetype resource; animation pipeline (BR-09) |
| More advanced systems | **Yes.** The noise, director and token systems are extensible. | Telemetry (BR-07) |
| Longer campaigns | **Not yet** | Persistent saves and versioned save data (BR-08) |

**No wholesale rewrite is justified.** The evidence shows specific, local coupling, not structural failure.

---

## 10. Performance and platform assessment

### What was measured here (incidental, before the stop instruction) [RUN-PARTIAL]

Editor-run harness, Vulkan on the audit machine's integrated GPU, 1920×1080 window, default (High) settings, sandboxed:

* Level ready after 6.9–10.7 s.
* Texture memory 1,809–2,001 MB; video memory 2,049–2,237 MB.
* One 1,447 ms frame at the start of the `stability` run (shader compilation and first frames).

No benchmark was run. **These are not performance measurements** and must not be read as frame-rate evidence for this or any machine.

### Headless [HEADLESS]

* Level build to ready: 1.9 s, with no rendering.
* Fresh asset import: 7 min 56 s.

### Historical, from the project [DOC]

* **Arc B580 (desktop):** 103–153 FPS averages by preset in a 2026-11 fly-through, with p99 14–17 ms.
* **N1X ARM64:** Vulkan 84–105 FPS; x64 under emulation 33–41 FPS (CPU-bound).
* **Combat capture at High:** 55 FPS with a 13 FPS minimum [CAPTURE].

### Bottlenecks (structural, not measured here)

1. No occlusion culling, with about 1,400 meshes and about 6,000 draw calls on High (BR-06).
2. Per-robot cost: 87 meshes, two lights and procedural animation. AI LOD exists.
3. Shadowed-light count and shadow atlas re-fitting (BR-24).
4. SDFGI and volumetric fog on the default preset.
5. A new OmniLight3D is created and freed for each impact flash: `Fx.flash()` at `fx.gd:162-175`, called from `impact()` for most surface kinds. That adds light churn during firefights.
6. Main-thread load and runtime navigation bake (BR-10).

### Platform

* Windows x64 with Vulkan: verified by the project on two GPUs only.
* Windows ARM64 native with Direct3D 12: verified on one NVIDIA device.
* Native and emulated paths are clearly separated.
* The current HEAD has been built only for x64, only by this audit, and only headlessly. CI has never built it, no ARM64 package of it exists, and no package of it has been run graphically (BR-01, BR-14).
* No native dependencies or GDExtensions (good).
* Settings and save compatibility: settings are clamped on load, not versioned (BR-33).

**Not demonstrated:** AMD, older NVIDIA, Intel iGPU gameplay, Snapdragon/Adreno, Linux / Proton / Steam Deck, renderer fallback, long sessions, sleep and resume.

---

## 11. Security, licensing and release-readiness assessment

### Security [GIT][CODE]

* The full history (130 commits) was searched for token patterns (`ghp_`, `github_pat_`, `AKIA`, private keys, `xox`, `sk-`, `AIza`), credential keywords and secret-like file names. **No secrets were found.**
* The shipped game has **no network or process execution code**: no `HTTPRequest`, `StreamPeer`, TCP/UDP, `OS.execute` or `shell_open` outside `scripts/test`. The only write is `user://settings.cfg`.
* Network access exists only in excluded developer tools (`tools/m2/audio_fetch.py`, `fetch_polyhaven_m2.py`).
* Workflow permissions are least-privilege: `contents: read`, and write only on the tag-only draft-release job.
* **Privacy:** a personal path remains in 5 committed files (BR-15).

### Licensing and provenance [CODE]

* **Engine notices:** generated from the engine itself (`scripts/core/legal.gd`), written next to the executable by the build, verified, and shown in-game.
  * `legal` checks: 4/4 OK [RUN-PARTIAL]. The verdict was INCOMPLETE because the run was stopped; headless, the run stalls at its screenshot step.
* **Assets:** all 198 WAVs have per-file source entries. 22 texture sets, 18 Poly Haven models and 33 OpenGameArt sources match `legal/THIRD_PARTY_ASSETS.txt`. First-party models and decals trace to generators in `tools/`.
* **Gaps:**
  * the icon and branding have no recorded source;
  * the OpenGameArt CC0 evidence (`staging/…/SOURCE.json`) is not in Git, and has no checksums or page snapshots;
  * the Blender built-in font used for stencils is unconfirmed;
  * `build_credits.py` checks the docs, not the shipped files;
  * the first-party generators need the git-ignored `staging/` folder and Blender 5.3, so they are not reproducible from a clean checkout.

  None of these is a confirmed violation; they are provenance gaps.
* **Repository licence and authorship:** see BR-02.

### Release readiness

* **A clean checkout produces a working release package using the documented procedure.** This was verified on HEAD by this audit, following the README exactly: fresh clone; official Godot 4.7.2 plus templates; `build_release.ps1`.
  * The import took 7 min 56 s with 0 errors and no tracked-file drift.
  * The export reported `BUILD OK`, with the texture policy, notice freshness and export audit all green.
  * The executable carries the generated engine and asset notices.
  * The headless start-up check passed, and the tree was still clean afterwards.
  * CI did the same for 0.5.4.

  Caveats:
  * The README does not say that Python is required for three of the build checks (without it they are skipped with a warning).
  * The README requires templates that are 1.28 GB to download (only the Windows files are needed).
  * The exported executable has not been run graphically.
* **Not done:**
  * no GPU validation of the 0.5.5 executable (BR-01);
  * the export audit runs before the import (BR-13);
  * ARM64 metadata is wrong (BR-12);
  * Release builds are permitted from a dirty tree or without Python checks, and are unsigned (BR-39);
  * development labels (BR-28);
  * test flags reachable in release builds (BR-29).
* **Installation:** a portable zip with one 510 MiB executable and a player README. No installer, which is acceptable for a demo.

---

## 12. Evidence-based quality scorecard

Scale: 1–3 deficient · 4–5 functional prototype · 6–7 credible indie in active development · 8 polished professional indie · 9 exceptional · 10 industry-leading. **P** = provisional (no direct runtime verification available here; judged from code, data, captures and project records).

| Area | Score | Justification |
|---|---|---|
| Game identity | 6 | A distinct "legible machines + power/darkness" identity carried by systems and UI. No music or voice; the enemy look and name undersell it. |
| Gameplay | 5 **P** | A rich tactical verb set and coherent systems, but one 15–25 min mission (estimated), objectives that cannot fail, a fixed cast, no persistence, and unmeasured tuning. |
| Combat | 6 **P** | Committed telegraphed charges, functional damage zones, tokens and suppression are above indie norm. One enemy body, two hitscan guns, feel never measured. |
| Movement and controls | 6 **P** | Well-engineered model (buffering, step-up, mantle, interpolated view, resolution-independent mouse, rebinding). No gamepad, hold-only options, Hor− ultrawide, values untuned. |
| Enemy AI | 7 | The project's best system: perception with light, hearing, director, roles, cover, entries, suppression, temperaments. One archetype, god class, verified only by scripted god-mode runs. |
| Level and mission design | 5 **P** | A looped 13-room facility with a crawlway, power and darkness play, and a twist with lighting-state changes. One level, fixed spawns, no failure states for the objectives. |
| Graphics | 5 **P** | A cohesive industrial direction, but haze-flattened, world-triplanar surfaces, primitive hero props and toy-like robots. |
| Lighting | 5 **P** | Some strong moments (corridor, core, emergency red). Default GI measured unstable; light leaks, probe staleness, shadow contention. |
| Animation | 4 **P** | Technically clever procedural IK gait, springs and death topple; no authored animation anywhere; code-choreographed reloads. |
| Audio | 6 **P** | Excellent layered gunfire and readable tells. Wet-only positional cues (BR-04), no occlusion, no music or voice, no voice priority. |
| Atmosphere and immersion | 5 **P** | Strong concept and UI framing; presentation relies on fog; silence without score; no narrative presence. |
| User interface | 6 | A distinct, coherent briefing and menus; live settings, rebinding, true-spread crosshair, damage direction. Development labels, small text, no UI scale, no controller, message overwriting. |
| Performance | 5 **P** (low confidence) | Good historical numbers on a high-end desktop GPU. No occlusion; presets do not scale CPU cost; about 2 GB video memory; untested on mid- and low-end hardware. **Not measured in this audit.** |
| Technical architecture | 6 | A real layering, mission as data, level contract and generic game root. Mission-specific global state, two-weapon coupling, god classes, code-built player and UI. |
| Code quality | 7 | Fully typed signatures, consistent style, explanatory comments, numerically careful. Long functions, private reach-ins, dead fallbacks. |
| Stability | 6 | Clean import; the stability, mouse and headless logic runs pass; known engine crash avoided by configuration. The integrated HEAD has never had a full run. |
| Platform compatibility | 4 | Windows x64 and ARM64 separation done well, but demonstrated on two GPUs and one ARM device; no AMD, Snapdragon or Linux; no renderer fallback policy. |
| Test coverage | 6 | Large harness with honest verdicts, deterministic fingerprints, mutation-style detectors and self-tests. Hardware-locked visual gates, god-mode tests, no CI execution, most logic tests not headless-capable, nothing for balance or feel. |
| Maintainability | 6 | Data-driven missions and extensive docs. Docs drift, a 1 GiB repository, coordinate-locked tests, process depends on one owner plus AI agents without review. |
| Production readiness | 3 | No licence or terms decision, HEAD never built by CI or GPU-validated, unsigned 510 MiB executable, development labels, no persistence, one mission, unverified hardware envelope. |

---

## 13. Prioritised development backlog

| Priority | Item | Findings | Effort |
|---|---|---|---|
| P0 | CI on the default branch, plus a headless logic gate (make `shot()` headless-safe) | BR-01, BR-42 | S |
| P0 | GPU-validate a CI-built HEAD package (full set, `-Exe`) on a GPU machine; tag 0.5.5 only then | BR-01 | S |
| P0 | Licence, rights-holder and contribution decision; AI-authorship statement | BR-02 | S (owner) |
| P0 | Fix the ARM64 version metadata, plus a version-consistency check; move the export audit after the import | BR-12, BR-13 | S |
| P0 | Scrub personal paths from `captures/` | BR-15 | S |
| P0 | Local run telemetry (stage times, deaths with cause, difficulty, restarts) | BR-07 | S–M |
| P1 | GI decision and lighting pass (haze budget, enemy readability, probe refresh, eye-light leak, steam on Low) | BR-05, BR-20, BR-21, BR-22, BR-24 | M–L |
| P1 | Combat-audio clarity (dry plus send for cues, voice priority, occlusion low-pass) | BR-04, BR-34 | S–M |
| P1 | Tuning pass from telemetry on all three difficulties; objective pressure (upload regression, escalation) | BR-07, BR-18 | M |
| P1 | Robot visual pass (surfacing, materials, emissive language) and hero props | BR-25 | M–L |
| P1 | Remove development presentation; failed-load exit; message queue and pause behaviour | BR-28, BR-30, BR-19 | S |
| P1 | Occlusion culling and per-preset budgets | BR-06 | M |
| P2 | Generic run state, weapon inventory, briefing as data, level-owned acoustics, marker-based tests | BR-03 | M |
| P2 | Persistent saves and campaign progress | BR-08 | S–M |
| P2 | Enemy archetype split and animation pipeline; a second enemy type | BR-09 | M–L |
| P2 | Second mission and level, offline navigation bake, threaded-load investigation | BR-10 | L |
| P2 | Music and voice layer | §8 | M |
| P3 | Accessibility (UI scale, captions, hold/toggle, motion and flash options, Hor+) | BR-17, BR-23 | M |
| P3 | Controller support | BR-16 | L |
| P3 | Platform matrix (AMD, iGPU, Snapdragon, Proton); renderer fallback; bundled fonts | BR-14 | M |
| P3 | Code signing, installer, storefront assets; trademark clearance; provenance archive | BR-02, BR-39 | M |
| P3 | Repository slimming and branch hygiene; documentation consolidation | BR-26, BR-27 | M |

---

## 14. Recommended development roadmap

### P0 — Critical foundations ("Release truth")

* **Objective:** every build that leaves the machine is a known, validated commit, under a stated legal footing, with play data.
* **Scope:** BR-01, BR-02, BR-12, BR-13, BR-15, BR-42, plus telemetry from BR-07.
* **Dependencies:** a GPU machine for the full set (the reference workstation).
* **Player benefit:** indirect: fewer regressions, and tuning based on data.
* **Technical risk:** low.
* **Effort:** about 1 week.
* **Acceptance criteria:**
  1. Every push to the default branch builds both packages and runs the headless logic subset green, including `m4mission`, `checkpoint`, `navigation` and `gameroot` once captures are headless-safe.
  2. `v0.5.5` is tagged on a commit whose `validate.ps1 -Set full -Exe` passed on GPU hardware, with result files committed.
  3. A LICENSE (or "all rights reserved") file and a rights holder are in the presets.
  4. The ARM64 presets report 0.5.5.0, and the build fails on a mismatch.
  5. No committed file contains a local user-profile path.
  6. A completed run writes a telemetry file.

### P1 — High-value player-facing improvements ("DEADBAND Demo Slice")

* **Objective:** make the existing mission demo-grade.
* **Scope:** the GI decision and lighting pass; combat-audio clarity; a tuning pass from telemetry; objective pressure; the robot and hero-prop visual pass; removing development presentation; occlusion culling.
* **Dependencies:** P0 (CI gate, telemetry).
* **Player benefit:** the largest available: first impressions, readability, fairness.
* **Technical risk:** medium (GI choice, art throughput).
* **Effort:** about 4–6 weeks.
* **Acceptance criteria:**
  * The High preset ships with a validated GI path. A player-profile capture set (GI converged, exposure frozen) passes on two GPU vendors.
  * The charge tell is audible dry from all rooms (A/B recordings committed).
  * Telemetry from at least 6 owner sessions (2 per difficulty) shows completion and death rates within the targets set up front, for example RECRUIT ≥ 90 % first-attempt completion and VETERAN with a median of 2 or more checkpoint restarts.
  * No "DEVELOPMENT" string in a Release build.
  * Draw calls on High in the busiest hall cut by 40 % or more from the measured baseline.
  * The objective chain is still green in CI.

### P2 — Content and gameplay expansion

* **Objective:** a second mission and a second enemy type, without rework.
* **Scope:** BR-03, BR-08, BR-09, BR-10, a music and voice layer, then mission 2 (a new level) and enemy 2 (for example a drone or heavy unit) and one new weapon or utility.
* **Dependencies:** P0 and P1. The first PR must make mission 1 run through the generalised structures with an identical fingerprint and checkpoint state.
* **Player benefit:** variety and replayability.
* **Technical risk:** medium–high (loading, scale, animation).
* **Effort:** about 8–12 weeks.
* **Acceptance criteria:**
  * Mission 2 is authored entirely as scenes plus a `MissionDef`, a `BriefingDef` and an optional script, with no edits to autoloads or generic UI.
  * Tests are parametrised by level markers.
  * A save survives quitting and restarting the game.
  * The second enemy reuses the perception, brain and damage components.

### P3 — Professional polish and release preparation

* **Objective:** a public demo, then commercial readiness.
* **Scope:** accessibility, controller support, the platform matrix and renderer fallback, bundled fonts, code signing and installer, storefront and AI disclosure, trademark clearance, provenance archive, repository slimming and documentation consolidation.
* **Dependencies:** P1 for the demo; P2 for commercial release.
* **Player benefit:** reach and trust.
* **Technical risk:** low–medium.
* **Effort:** about 4–6 weeks, spread across releases.
* **Acceptance criteria:**
  * UI scale 80–150 %; captions for the alert, charge and rush.
  * Hold/toggle options for aim, sprint and crouch; a reduced-flashing option.
  * Hor+ FOV; full gamepad play-through.
  * Validated on AMD, NVIDIA, an Intel iGPU and Snapdragon (ARM64 marked experimental until then).
  * A signed executable; the trademark search done; licence evidence archived.

---

## 15. The single most valuable next milestone

### "DEADBAND Demo Slice" (P1), entered through the P0 gate

**Why this one.** The game's systems are already better than its presentation and better than its verification. Adding missions now would multiply three unmeasured things (feel, balance, look) and inherit the scaling blockers before they are fixed. Making the existing 20 minutes demonstrably good:

* attacks the weaknesses players notice first (presentation, readability, fairness);
* gives the owner real tuning data without a large manual test campaign, because telemetry turns each ordinary play session into evidence;
* yields a shareable demo that validates the identity before content investment.

**Gate (about 1 week, P0):**

* CI on the default branch plus the headless logic gate;
* a validated 0.5.5 build;
* the licence decision;
* telemetry.

**Core scope (4–6 weeks):**

1. Decide the GI strategy, then a lighting pass per room with a haze budget and enemy-readability targets. Fix the probe refresh, eye-light leak and Low-preset steam.
2. Give combat cues a dry path (BR-04), voice priority, and a simple obstruction low-pass.
3. Tune all three difficulties from telemetry; add upload pressure (regression or escalation).
4. Robot surfacing pass and two or three hero props (the turbine, the core machinery).
5. Remove development labels; fix the message queue and pause behaviour; make a failed load exitable.

**Explicitly out of scope:** new missions, enemies, weapons, controller support, or ARM64 expansion.

**Done when:** the P1 acceptance criteria in section 14 are met.

---

## 16. Verdicts

| Decision | Verdict | Conditions and justification |
|---|---|---|
| Continued development on the existing architecture | **GO** | The layering, mission-as-data and level contract are sound and proven by a second test mission. Coupling is local and fixable (BR-03, BR-09). |
| Expanding gameplay systems | **CONDITIONAL GO** | After the P0 gate (CI and headless logic tests, so expansions are regression-checked), and after generalising `Game.State` and the weapon inventory (BR-03) before any new weapon or objective type. |
| Expanding the game with additional missions | **CONDITIONAL GO** | Only after BR-03 (generic run state, briefing as data, level-owned acoustics, marker-based tests), BR-08 (persistence), and an offline navigation bake plus a load-time plan (BR-10). Ideally after the Demo Slice proves the core. |
| Internal playable alpha | **CONDITIONAL GO** | Validate the HEAD build on a GPU machine first (BR-01; the build itself works), fix the ARM64 metadata (BR-12), and ship testers the telemetry build (BR-07). Label ARM64 experimental. |
| Public alpha or demo | **NO-GO (current state)** | Becomes achievable after P0 plus the P1 Demo Slice: licence and terms (BR-02), a validated tagged build, development labels removed, the GI decision, audio clarity, scrubbed personal paths, honest platform labelling, and at least one non-reference GPU vendor verified. |
| Commercial production release | **NO-GO** | Additionally requires content breadth (P2), persistence, accessibility and controller support, code signing, trademark clearance (BR-02), AI-authorship disclosure, a provenance archive, and a tested hardware matrix. |

---

## 17. Remaining uncertainties and validation limitations

1. **No gameplay was experienced.** Feel, difficulty, pacing, atmosphere, audio mix and visual quality are provisional judgements from code, data and historical captures.
2. **Graphical execution stopped at the owner's instruction**, roughly 15 minutes after it began. Only `stability` (PASS 14/14), `mouse` (PASS 3/3) and a partial `legal` (4/4 checks OK; verdict INCOMPLETE because it was stopped) completed. Their memory and load-time figures are incidental. **No performance benchmark, golden capture, graphical run of an exported build, or screenshot was produced by this audit.**
3. **Headless coverage is partial:**
   * Tests that capture screenshots (`m4mission`, `checkpoint`, `navigation`, `gameroot`, `checkpoint-ammo`, `briefing-flow`, `legal`, all golden captures, `slowframes`) cannot run headless (BR-42) and were not run.
   * The headless fingerprint and checkpoint-state runs differ from their references by exactly one line, a MultiMesh bounding box the dummy renderer reports as zero. That is an artefact of headless execution, not level drift; every other section matched exactly. The detector runs still failed as required.
4. **The exported 0.5.5 x64 build was produced and inspected headlessly** (metadata, notices, signature status, headless start-up), but **never run graphically**. The ARM64 package was not built: its metadata defect (BR-12) is established from the presets. Editor-versus-export rendering differences could not be examined.
5. **The "unreachable 160 MiB" figure** from the post-import export audit was traced and is most likely a false negative of the audit tool (BR-13), not real dead weight. Only one chain was traced end to end; the rest of the list was not checked file by file.
6. **SDFGI instability, the light and probe leaks, FSR2 ghosting, the Alt+Enter behaviour, the font fallback under Proton, and the environment state after a restart from blackout** (`reload_current_scene` reusing a mutated sub-resource: unverified, low confidence) all need short runs on target hardware.
7. **Historical numbers** (benchmarks, texture memory, hardware results on ARM64) are the project's own records and were not reproduced.
8. **Legal points** (trademark, AI authorship, copyright) are risk flags, not legal advice.

**For the separate GPU-machine validation pass (recommended), in order:**

1. `tools\build_release.ps1 -Preset Validation` from a clean HEAD.
2. `tools\validate.ps1 -Set regression -Exe dist_validation\Breach_validation.exe` (closes BR-01).
3. A per-preset `--bench` and `--bench-path=m4` on the exported build, recording video memory.
4. An A/B listen of BR-04 in the dock and the hall.
5. Visual checks for BR-05, BR-20 and BR-22 in the hall, corridor and switchgear rooms.
6. An ARM64 run on a Snapdragon device.

---

## Appendix A — Headless validation results (this audit)

Godot 4.7.2 `--headless` (dummy renderer), HEAD `a52121a`, project harness, judged like `validate.ps1` (exit code **and** verdict). Each run is `godot --headless --path <project> -- --autotest <mode> [args] --shots=<dir>`, with the same arguments that `tools/validate.ps1` passes. The runner script and the per-run logs are kept with the local audit evidence.

| Run | Exit | Verdict | Expected | Result | Seconds | Note |
|---|---|---|---|---|---|---|
| mission-definition | 0 | PASS | 0 PASS | as expected | 5 | 7 checks: definition sound; roster 28 units / 17 at the start; 5 deliberate errors detected |
| selftest-pass / -fail / -env / -incomplete | 0 / 1 / 2 / 3 | PASS / FAIL / INVALID / INCOMPLETE | same | as expected | 3 each | The harness can produce every verdict |
| fingerprint-comparer | 0 | PASS | 0 PASS | as expected | 3 | 9 checks |
| scene-lint | 0 | PASS | 0 PASS | as expected | 3 | |
| detect-scene-lint | 1 | FAIL | 1 FAIL | as expected | 3 | The deliberately bad scene is refused |
| fingerprint (scene level) | 1 | FAIL | 0 PASS | **headless artefact** | 6 | 22 of 23 sections exact (1,634 meshes, 340 colliders, 97 lights, 16 navigation, 13 probes …). The one diff is a MultiMesh bounding box that the dummy renderer reports as `0,0,0` (diff kept with the local evidence). |
| detect-fingerprint-prop_shift / collider_shift | 1 | FAIL | 1 FAIL | as expected | 5 | Deliberate changes caught |
| component-state | 0 | PASS | 0 PASS | as expected | 4 | Every scripted node's state matches the reference |
| mission-fixture | 0 | PASS | 0 PASS | as expected | 4 | 16 checks: the runner plays a non-Substation level and mission |
| gameroot-missing-mission | 3 | MISSING | 3 MISSING | as expected | 2 | A missing mission ends the run cleanly (exit 3) |
| checkpoint-state ×3 (objectives / relay core / extraction) | 1 | FAIL | 0 PASS | **headless artefact** | 12 / 21 / 32 | The same single MultiMesh bounding-box line; everything else each checkpoint restores matches the reference and the 0.5.1 lineage |
| checkpoint-extraction | 0 | PASS | 0 PASS | as expected | 41 | Player dies after the extraction checkpoint → restart → exact units, stage and counts restored |
| doors | 0 | PASS | 0 PASS | as expected | 8 | Door and object audit matches the reference (40 findings) |
| crawlway | 0 | PASS | 0 PASS | as expected | 26 | Four crawlway legs traversed, no stalls |
| legal | — | — | 0 PASS | **not runnable headless** | — | Stalls at the screenshot step (BR-42); its four content checks were OK |

Not run (they capture screenshots, or need a GPU): `m4mission`, `checkpoint`, `navigation`, `gameroot`, `checkpoint-ammo`, `briefing-flow`, `slowframes`, all golden captures.

**Reading.** On HEAD `a52121a`, every machine-independent structural and logic gate that can run headlessly is consistent with the stored references. The only differences are attributable to the headless renderer. This closes part of the "never validated as a whole" gap (BR-01), but not the gameplay-chain and visual parts.

## Appendix B — Release build of HEAD (this audit, headless)

`tools/build_release.ps1 -Preset Release -Arch x64` on a clean tree at `a52121a`, with the official Godot 4.7.2 x64 editor and templates (SHA-512 verified) and Python 3.12 present. Headless throughout:

| Step | Result |
|---|---|
| Texture import policy | 0 files off-policy (93 colour/data maps, 46 normal maps) |
| Asset notice freshness | `legal/THIRD_PARTY_ASSETS.txt` up to date |
| Export audit | "nothing the game can reach is excluded". The tool's "441 unreachable files" are largely false negatives (BR-13). |
| Export | `BUILD OK` after 1 min 40 s (import cached) |
| Package | `Breach.exe` 510.8 MiB, `BUILD_INFO.json` (commit `a52121a`, `tree_clean: true`, `startup_checked: true`), `GODOT_LICENSE.txt`, `GODOT_THIRD_PARTY_NOTICES.txt`, `THIRD_PARTY_ASSETS.txt`, `README.txt` |
| PE metadata | FileVersion and ProductVersion 0.5.5.0; FileDescription stale ("M4 mission, M5.1 foundation; development build"); company "Relay Nine Project" |
| Signature | NotSigned |
| Start-up | `Breach.exe --headless --quit` exit 0 (script check). No graphical start. |
| Working tree after build | 0 tracked changes (`dist/` is git-ignored) |

## Appendix C — Evidence availability

The supporting evidence is **not committed**. It holds raw diagnostic logs, machine-specific paths and large artefacts. The repository owner keeps it locally, together with the unabridged original of this report. It comprises:

| Evidence | Supports |
|---|---|
| A record of the audited commit | Baseline (§2) |
| The fresh headless import log | §2, BR-01 |
| The three graphical harness runs completed before the stop instruction | [RUN-PARTIAL] items, §10 |
| Headless run logs, `result.json` files, fingerprint and checkpoint diffs, a summary table | Appendix A, BR-01, BR-42 |
| The headless run that stalled at the screenshot step | BR-42 |
| The release build log and `BUILD_INFO.json` of the 0.5.5 x64 package built by the audit (never distributed: unsigned, licence undecided) | Appendix B, BR-12, BR-13, BR-28, BR-39 |
| The full log of the only CI run (also available on GitHub Actions while it is retained) | BR-01, BR-13 |
| Repository weight by folder | BR-26 |
| The reviewers' static scans (light and shadow census, coplanar and duplicate geometry, texture import summary) | §8, BR-24, BR-25 |
| The specific files and counts behind BR-15 | BR-15 |

Anyone with the repository can regenerate most of it: the headless runs (Appendix A), the build (Appendix B) and the scans read only the committed tree at `a52121a`.

## Appendix D — Editorial notes for this repository edition

**Editorial corrections.** Statements about the build were made consistent with the audit's own headless release build of HEAD (`BUILD OK`, Appendix B):

* Executive summary point 1, weakness 2, the BR-01 title, §10 ("built for neither architecture"), the Production readiness scorecard row, the P0 backlog row and the internal-alpha verdict now say "never built by CI / never GPU-validated" instead of "never built".
* §17 now says "graphical run of an exported build" (a headless start-up check did run).
* The header's Method row says that this edition was added afterwards in a documentation-only pull request.

None of these changes a finding ID, severity, score or verdict.

**Additions.**

* The audited-commit banner.
* The headless versus graphical validation table.
* The classification index at the end of §6.
* This appendix.

**Sanitization.**

* Removed: local machine paths, the audit machine's model and configuration, the hash of the locally built executable, and evidence file paths.
* Redacted: the specific files behind BR-15.
* No raw logs, credentials or binary artefacts are included.
* The quoted placeholder commit identities (BR-02) are public in the repository history and contain no personal data.
