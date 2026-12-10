# M5.1: foundation and stability (v0.5.1)

Branch `m5-foundation`, from `0656e55` (v0.4.5, `m43-quality-pass`). This
milestone adds no content. It fixes the confirmed stability and input defects
from the 0.4.5 audit (`docs/AUDIT_0.4.5.md`), makes the automated validation
able to fail, cuts texture memory, and makes a release build carry its licence
notices. The plan for the structural work that follows is `docs/PLAN_M52.md`.

Evidence for every figure below is in `captures/m51_validation/`. All runs
were on one machine (Intel Arc B580, 1920x1080 window). Nothing here is a
performance claim.

## 1. Repository

* Work is on `m5-foundation`. `m43-quality-pass` and `master` are untouched.
* `master` (`863c058`, v0.4.2) is a strict ancestor of `m43-quality-pass`: 11
  commits ahead, 0 behind. Bringing `master` up to date would be a
  fast-forward with no conflicts. That was not done: which branch is the
  mainline (GitHub's default is `m43-quality-pass`) is the owner's call.
* The audit is preserved as `docs/AUDIT_0.4.5.md` with its test log in
  `docs/audit_evidence/`. Its screenshots are not stored.
* `.gitattributes` now keeps `*.import` files LF. Godot rewrites them with LF
  on Windows, so every import run used to mark 437 files as modified.
* Version metadata is 0.5.1, following the existing milestone numbering.

## 2. Stability

### Robot animation NaN (audit defect 1)

**Cause, confirmed by reproduction.** `BotAnim` stepped two springs with an
explicit integrator and an unbounded time step. The one that failed in
practice is the hit-reaction spring in `_update_impulses()` (stiffness 16,
damping ratio 0.55), which diverges once its step exceeds about 74 ms. An
off-screen robot is animated every other frame, so on a machine below 15 FPS
its step is 133 ms; after the first stagger or hit the joint angle grows about
five-fold per update, overflows to infinity, becomes NaN, and stays NaN. The
aim spring (`_spring()`) has the same flaw with a slower growth rate. This
refines the audit, which named `_spring()`; see the audit's addendum.

**Fix.**
* `scripts/core/spring_math.gd` (new): closed-form solutions for the
  critically damped and under-damped spring. They are exact for any time
  step, so there is no step size at which they diverge.
* `scripts/ai/bot_anim.gd`: both springs use them. At normal frame rates the
  motion is the same to within integration error of the old method.
* Recovery: `BotAnim._sanitize()` runs at the start of each update and resets
  any non-finite spring, impulse or gait value to rest; non-finite inputs
  (time step, aim angles, robot position) are rejected. Bone transforms are
  rebuilt from rest poses every update, so one clean update restores the
  whole robot. `BotAnim.resets` counts recoveries; it stays 0 in every test
  except the one that poisons the state on purpose.

**Proof.** `--rv_slowframes` holds every frame past the engine's 66.7 ms cap
for 40 game-seconds of live combat while every robot is staggered every 3 s.

| Animation code | Result | Non-finite errors from the renderer |
| --- | --- | --- |
| 0.4.5 (original `bot_anim.gd`, same test) | FAIL, exit 1 | 250,576 |
| 0.5.1 | PASS, exit 0 | 0 |

The audit's own scenario (scripted mission with frames forced slow) gave
140,067 errors on the original code and 0 on 0.5.1.

### Other frame-dependent integration, reviewed

| Code | Integrator | Stepped by | Verdict |
| --- | --- | --- | --- |
| `bot_anim.gd` aim and hit springs | was explicit | render frame, thinned by distance | fixed (above) |
| `bot_anim.gd` death topple | explicit, angle clamped | physics tick | bounded by the clamp; unchanged |
| `weapon.gd` kick spring (k 260, c 22) and sway spring (k 140, c 16) | explicit | physics tick (fixed 1/120 s) | stable; would need a tick below about 12 Hz to diverge; unchanged |
| `player.gd` recoil, shake, landing dip | decay and `move_toward` | physics tick | unconditionally stable; unchanged |
| Smoothing by `1 - exp(-k*dt)`, `move_toward` (robots, doors, audio beds, HUD) | exact or clamped | either | unconditionally stable; unchanged |

Nothing else needed changing. The weapon springs were left alone on purpose:
they are safe at the fixed physics rate and changing them would alter weapon
feel.

### Mouse sensitivity (audit defect 3)

`player.gd` read `InputEventMouseMotion.relative`, which Godot scales by the
window's content-scale factor under this project's `canvas_items` stretch, so
turn rate depended on window size. It now reads `screen_relative` (unscaled)
through `Player.look_delta()`, applied by `Player.apply_look()`.

Effect on feel: none in a 1920x1080 window. In any other window size the turn
rate changes to what it is at 1920x1080 (a larger window used to turn slower,
a smaller one faster), so a player used to another size may want to adjust
the sensitivity slider once.

## 3. Validation integrity (audit defect 2)

Before: the harness had no assertions and always exited 0. In the audit, a
mission run in which every objective failed printed "done" and exited 0.

Now (`scripts/test/validation.gd`):

* Every run ends in one verdict, written to `<shots>/result.json` and returned
  as the exit code: 0 PASS (or NO_CHECKS for capture-only modes), 1 FAIL,
  2 INVALID, 3 INCOMPLETE.
* `result.json` is written as INCOMPLETE when the run starts and replaced only
  by a verdict, so a crash, a kill or a hang cannot look like a pass. A
  harness script that fails to load now ends the process with exit 3
  (`main.gd`); before, it left an input-less window open for ever. A watchdog
  ends over-long runs the same way, and the runner kills runs that exceed its
  timeout.
* **Required conditions.** `--m4mission` now records 18 conditions (each
  objective, both checkpoints, navigation opening, mission complete).
* **Legacy tests.** Any upper-case `FAIL`/`FAILED` token that the older tests
  write to the log is counted as a failed check, so they can fail without
  being rewritten.
* **Engine errors.** A logger hook counts engine errors during the run. Any
  non-finite value error or script error fails the run, whatever else passed.
* **Environment vs application.** Real frame times are measured from the
  clock (the engine's own delta is capped and hides slow frames). If more than
  20 % of frames exceed 68 ms, or the average is under 20 FPS, the machine is
  "degraded". Then: a failed timing-dependent check gives INVALID, not FAIL;
  a performance mode gives INVALID; a check marked timing-independent still
  gives FAIL; a run whose checks all hold is PASS with the degradation stated
  in the reason.
* The benchmark now records real frame times, so it can no longer report
  15 FPS for 800 ms frames.

New test modes (`scripts/test/m51_tests.gd`): `--rv_stability` (spring maths
at seven step sizes and seven stiffnesses, 300 hostile steps on every live
robot, deliberate NaN poisoning and recovery), `--rv_slowframes` (above),
`--rv_mouse`, `--rv_legal`, and `--rv_selftest=pass|fail|env|incomplete`,
which prove the harness returns 0, 1, 2 and 3.

`tools/validate.ps1` runs the set and exits non-zero unless every run ends
with both the expected exit code and the expected verdict.

### Results, final code

Editor binary (`captures/m51_validation/editor/`):

| Run | Exit | Verdict | Checks | Machine |
| --- | --- | --- | --- | --- |
| stability | 0 | PASS | 12 | healthy |
| mouse | 0 | PASS | 3 | healthy |
| legal | 0 | PASS | 4 | healthy |
| selftest-pass | 0 | PASS | 1 | healthy |
| selftest-fail | 1 | FAIL (expected) | 1 failed | healthy |
| selftest-env | 2 | INVALID (expected) | 1 failed | degraded (forced) |
| selftest-incomplete | 3 | INCOMPLETE (expected) | - | healthy |
| slowframes | 0 | PASS | 6 | degraded (forced, by design) |
| m4mission | 0 | PASS | 18 | healthy |

Exported validation build, run from a folder outside the project
(`captures/m51_validation/exported/`): the same nine runs, the same exit codes
and verdicts, with `export_build: true` and version 0.5.1 in every
`result.json`. Engine errors: 0 non-finite, 0 script, 0 other in every run.

The same mission run with frames forced slow (`--m4mission --slowframes=110`)
ends INVALID, exit 2, with 0 engine errors: the situation the audit found is
now reported as a machine problem, not as "done".

## 4. Textures

**Finding.** All 201 texture import files had lossless, uncompressed settings
with no mipmaps, while the materials ask for mipmapped anisotropic filtering.

**Policy** (`tools/texture_import_policy.py`, with `--check` for CI and the
release script):

| Kind | Files | Setting |
| --- | --- | --- |
| Colour and data maps (albedo, AO/roughness/metal, emissive) | 93 | VRAM-compressed, high quality (BC7), mipmaps |
| Normal maps | 46 | VRAM-compressed two-channel (RGTC), mipmaps |
| `ao`, `rough`, `metal` maps in `assets/textures/` | 46 | unchanged; never loaded by `MatLib`, now excluded from the export |
| Decals (16) | - | unchanged: small, alpha-edged, and atlased by the renderer |

No texture was resized and no source file was changed or removed. Graphics
presets are untouched.

**Measured** (renderer's own counters, same scene, High preset):

| | Before | After |
| --- | --- | --- |
| Texture memory | 2,632.5 MB | 1,784.2 MB |
| Total video memory | 2,883.6 MB | 2,035.6 MB |

The remaining texture memory is not source textures alone: the counter
includes render targets, shadow atlases, GI and probe buffers.

**Visual check.** Thirteen fixed-pose captures before and after differ by a
mean of 0.8 to 2.1 levels out of 255 per image, which includes frame-to-frame
noise from temporal anti-aliasing, particles and light flicker. Side-by-side
crops are in `captures/m51_validation/textures/`. One visible difference:
surfaces at a distance or a glancing angle are slightly softer, because they
now sample mipmaps instead of aliasing the full-size texture. Whether that is
preferred is an art call; raising anisotropic filtering from 8x to 16x or a
small negative mipmap bias would sharpen it, and neither was changed here.

## 5. Release integrity

See `docs/LICENSING.md` and `docs/RELEASE.md`.

* `scripts/core/legal.gd` assembles the Godot licence, the notices of the
  third-party components in the engine, and the asset credits. The engine
  texts come from the running engine, so they match the shipped version.
* Settings -> Licences and credits shows them in game.
* `tools/build_release.ps1` exports the game, writes the three notice files
  and a player README beside the exe, verifies them, and fails otherwise.
* `legal/THIRD_PARTY_ASSETS.txt` is generated from the per-asset source
  tables by `tools/build_credits.py` (40 Poly Haven assets, 33 OpenGameArt
  packs, all CC0; the script stops on anything else).
* The export presets now include `legal/*.txt` and exclude `*.ps1` and the
  unused texture maps.
* No project licence was chosen. The open decisions are listed in
  `docs/LICENSING.md`.

**Build check.** `tools/build_release.ps1` produced both presets with the
notices verified:

| Build | Size | SHA-256 |
| --- | --- | --- |
| `dist/BREACH_0.5.1/Breach.exe` (Release) | 526.2 MiB | `b0b60303a837df2d28f38cf1ae9574d952d1d910415e4c4fa7ec49e0ee350a28` |
| `dist_validation/Breach_validation.exe` | 526.3 MiB | not recorded (rebuilt during testing) |

The release exe contains `legal/THIRD_PARTY_ASSETS.txt` and no path under
`scripts/test/`, `tools/`, or any `ao.jpg` / `rough.jpg` (checked by searching
the embedded package's file table). The release exe itself was not launched
or played; the validation exe built from the same project was. Builds are
local and were not published.

## 6. Files

| Area | Files |
| --- | --- |
| Stability | `scripts/core/spring_math.gd` (new), `scripts/ai/bot_anim.gd`, `scripts/player/player.gd` |
| Validation | `scripts/test/validation.gd`, `scripts/test/m51_tests.gd`, `tools/validate.ps1`, `tools/find_godot.ps1` (new); `scripts/test/autopilot.gd`, `scripts/test/m4_tests.gd`, `scripts/main.gd` |
| Textures | `tools/texture_import_policy.py` (new); 139 `.import` files |
| Release | `scripts/core/legal.gd`, `legal/THIRD_PARTY_ASSETS.txt`, `tools/build_release.ps1`, `tools/build_credits.py`, `tools/dump_licences.gd`, `tools/release/README.txt` (new); `scripts/ui/menus.gd`, `export_presets.cfg`, `project.godot` |
| Docs | `docs/AUDIT_0.4.5.md`, `docs/REPORT_M51.md`, `docs/PLAN_M52.md`, `docs/LICENSING.md`, `docs/RELEASE.md` (new; old one kept as `RELEASE_0.2.0.md`), `README.md`, `ASSETS.md`, `docs/ARCHITECTURE.md` (header note) |

## 7. Remaining risks and open items

* **One machine.** Every result is from one PC and one GPU. No other vendor,
  resolution or display scaling was tried.
* **No human playthrough of 0.5.1.** The mouse change and the texture change
  were checked by test and by capture, not by play.
* **Play below 15 FPS is still not validated.** With frames forced slow the
  scripted mission does not complete its hold-to-interact steps. The run is
  correctly reported INVALID, and the cause was not investigated: it may be
  the test's aim drifting, or a real frame-rate dependence in the game.
* **Simulation slows below 15 FPS** by design of the current settings (120 Hz
  physics, at most 8 steps per frame). Lowering the tick or adding physics
  interpolation would change feel and AI cadence, so it was left for a
  decision.
* **Environment thresholds are judgement calls** (20 % slow frames, 20 FPS).
  They are constants in `validation.gd`.
* **Only the mission test has explicit required conditions.** The other
  legacy modes fail only through `FAIL` tokens in their logs or engine errors;
  several (captures, tours) assert nothing and report NO_CHECKS.
* **Engine errors other than non-finite values and script errors** are
  counted in `result.json` but do not fail a run. None occurred in the runs
  above.
* **Weapon springs** remain explicit integrators, safe only because the
  physics tick is fixed.
* **Audit defects not in scope and still open:** 6 to 15 in the audit
  (flanker timeout, stale entry state, attachment duplication, settings not
  saved on Esc, ambience stacking on restart, off-screen HUD label, title-card
  click firing the weapon, rotated prop colliders, `--autotest` soft-lock in
  release builds, corpses simulating), and the low-severity list.
* **Decal textures** are still uncompressed (about 64 MB of source data).
* **Licensing decisions** in `docs/LICENSING.md` are open; the build is
  unsigned.
* **Build environment note.** The release script was run with Windows
  PowerShell 5.1. From a Microsoft Store install of PowerShell 7 on the build
  machine, Godot could not see the export templates (a per-app view of
  `%APPDATA%`); if the export step reports missing templates, use
  `powershell.exe`.
