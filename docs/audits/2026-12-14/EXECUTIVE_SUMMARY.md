# RELAY NINE: BREACH — Independent Audit: Executive Summary

| | |
|---|---|
| Audit date | 2026-12-14 |
| Audited commit | `a52121a1a2e22055b332b8ce5239782df53dbc7c` (default branch `m43-quality-pass`, version 0.5.5, Godot 4.7.2 Forward+) |
| Prepared by | AI-assisted independent audit (Claude Code), commissioned by the repository owner. Read-only with respect to the project. |
| Full report | [INDEPENDENT_AUDIT.md](INDEPENDENT_AUDIT.md) (findings BR-01 … BR-43, scorecard, roadmap, verdicts) |
| Backlog | [PRIORITIZED_BACKLOG.md](PRIORITIZED_BACKLOG.md) |

## How far the evidence goes

* **Static review:** the whole repository, its history, GitHub metadata, the only CI log and the project's own documents.
* **Headless validation** (dummy renderer, no GPU):
  * a fresh import: 0 errors, no tracked-file drift;
  * the machine-independent subset of the project's harness: 18 of 19 runs as expected. The four apparent mismatches are one headless-renderer artefact (a MultiMesh bounding box), not level drift;
  * the documented release build of HEAD: `BUILD OK`, a 510.8 MiB unsigned `Breach.exe`, licence notices present, headless start-up check passed.
* **Graphical validation:** **not performed.** The audit machine has no dedicated GPU, and the owner stopped graphical execution part-way through. Only three harness runs finished beforehand (`stability` PASS, `mouse` PASS, `legal` interrupted). No benchmark, golden capture, screenshot or graphical run of the exported build was made.
* **Provisional:** graphics, lighting, animation, audio feel, performance and subjective playability are judged from code, scenes, the project's historical captures and its own measurements. The audit did not play the game.

## Bottom line

BREACH is a **well-engineered single-mission vertical slice, not yet a game**. It has:

* one level (13 rooms) and one mission (an estimated 15–25 minutes, never measured);
* one enemy archetype in four temperaments;
* two weapons and three difficulty levels.

It was built in about three weeks.

Its **systems are better than its presentation and better than its verification**:

* The squad AI is strong.
* Power, light and sound form a genuinely coherent stealth layer.
* Combat is designed around readable, committed enemy charges.
* The code is disciplined: fully typed, layered, missions as data, an honest validation harness.

**What holds it back:**

* The integrated HEAD has never been built by CI or validated on a GPU.
* Its feel and balance have never been measured.
* The visual presentation is carried by haze and tonemapping rather than by art, lighting or animation.
* A few structures block growth: mission-specific global state, a two-weapon assumption, the briefing written as code, and no save system.
* The licence and rights holder are still undecided for a public repository.

**The foundation can support a substantially larger game with targeted refactors; no rewrite is justified.**

## Strongest qualities to preserve

1. **Squad AI.**
   * Perception scales with light; hearing follows noise radii.
   * A director with roles, attack tokens and a mercy rule.
   * Cover with peek positions, room-entry stacks and suppression.
   * Telegraphed, committed charges that a skilled player can dodge.
2. **Functional damage model.** Blinded optics, a damaged arm, limping legs, capacitor overload and armour that comes off as damage accumulates.
3. **Systemic coherence.** Power cuts make rooms dark and shorten robot sight; steam purges obscure rooms; noise depends on stance; reloads are audible to the robots.
4. **Player movement model.** Acceleration curves, jump buffer and coyote time, step-up and mantle, ray-limited lean, interpolated view, resolution-independent mouse look.
5. **Architecture and validation.** A level contract, a mission runner proven on a second test mission, deterministic fingerprints, mutation-style detectors, and PASS/FAIL/INVALID/INCOMPLETE verdicts.

## Most significant findings

The full evidence for each finding is in the report.

| ID | Severity | Finding | Class |
|---|---|---|---|
| BR-01 | High | HEAD has never been built by CI or GPU-validated as a whole; there is no CI on the default branch; PRs were self-merged without protection | Confirmed defect (process) |
| BR-02 | High | No licence, terms or rights holder on a public repository; AI authorship undeclared; naming and trademark risk | Architectural risk (legal), owner decision |
| BR-03 | High | Mission-specific `Game.State`, a two-weapon kit fixed by index, and briefing, HUD and audio hard-coded to one level block content growth | Architectural risk |
| BR-04 | High (provisional) | Positional combat cues inside reverb zones are heard only through the reverb (no dry signal) | Confirmed mechanism; audibility unverified |
| BR-05 | High | The default preset relies on SDFGI, which the project measured as unstable and no visual test covers | Architectural risk, owner decision |
| BR-06 | High (provisional) | No occlusion culling; presets do not scale CPU or draw-call cost; about 2 GB of video memory; untested beyond two high-end GPUs | Architectural risk |
| BR-07 | High | Gameplay tuning never measured; no telemetry; tests run in god mode | Design limitation |
| BR-12 | Medium | ARM64 export presets still report version 0.5.4.0 | Confirmed defect |
| BR-13 | Medium | The export audit runs before the import and misses binary resource links, so its guarantee is weaker than stated | Confirmed defect |
| BR-42 | Medium | Logic tests capture screenshots unconditionally, so they cannot run headless or in GPU-less CI | Architectural risk |

There are **no Critical findings.** No confirmed defect corrupts data, crashes the default configuration, or makes the mission impossible to finish.

## Quality scorecard

**P** = provisional (no direct runtime verification). The justification for each score is in the report, §12.

| Area | Score | Area | Score |
|---|---|---|---|
| Game identity | 6 | Audio | 6 **P** |
| Gameplay | 5 **P** | Atmosphere and immersion | 5 **P** |
| Combat | 6 **P** | User interface | 6 |
| Movement and controls | 6 **P** | Performance | 5 **P** (low confidence; not measured) |
| Enemy AI | 7 | Technical architecture | 6 |
| Level and mission design | 5 **P** | Code quality | 7 |
| Graphics | 5 **P** | Stability | 6 |
| Lighting | 5 **P** | Platform compatibility | 4 |
| Animation | 4 **P** | Test coverage | 6 |
| | | Maintainability | 6 |
| | | Production readiness | 3 |

Scale: 1–3 deficient · 4–5 functional prototype · 6–7 credible indie in active development · 8 polished professional indie.

## Verdicts

| Decision | Verdict | Condition |
|---|---|---|
| Continued development on the existing architecture | **GO** | — |
| Expanding gameplay systems | **CONDITIONAL GO** | After the P0 gate, and after generalising game state and the weapon inventory (BR-03) |
| Additional missions | **CONDITIONAL GO** | After BR-03, persistence (BR-08), an offline navigation bake and a load-time plan (BR-10) |
| Internal playable alpha | **CONDITIONAL GO** | Validate the HEAD build on a GPU machine, fix the ARM64 metadata, ship the telemetry build, label ARM64 experimental |
| Public alpha or demo | **NO-GO (current state)** | Achievable after P0 and the Demo Slice: licence and terms, a validated tagged build, development labels removed, a GI decision, audio clarity, honest platform labelling |
| Commercial release | **NO-GO** | Additionally needs content breadth, persistence, accessibility and controller support, signing, trademark clearance, AI disclosure, a provenance archive and a hardware matrix |

## Recommended next milestone: "DEADBAND Demo Slice"

Make the existing mission demonstrably good before adding content. Adding missions now would multiply unmeasured feel, balance and look, and would inherit the scaling blockers.

* **Entry gate, P0, about 1 week:**
  * CI on the default branch, with headless-safe logic tests;
  * a GPU-validated, tagged 0.5.5 build;
  * the licence decision;
  * the ARM64 metadata fix;
  * local run telemetry.
* **Scope, about 4–6 weeks:**
  * a GI decision and a lighting pass with enemy-readability targets;
  * fixes for combat-audio clarity;
  * tuning of all three difficulties from telemetry;
  * pressure on the objectives;
  * a visual pass on the robots and hero props;
  * removal of development labels.
* **Out of scope:** new missions, enemies, weapons, controller support, ARM64 expansion.

The acceptance criteria are in [PRIORITIZED_BACKLOG.md](PRIORITIZED_BACKLOG.md) and in the report, §14–15.

## Owner decisions this audit does not make

* Licence, rights holder, contribution policy and AI-authorship statement.
* The player-facing enemy name, and a trademark search.
* GI strategy.
* Renderer fallback policy and ARM64 support status.
* Whether to rewrite history for BR-15.
* Relocating `captures/` and renaming the default branch.
* Re-instating an acceptance gate.
* Difficulty targets.
* Save and campaign scope.
* Controller scope.
