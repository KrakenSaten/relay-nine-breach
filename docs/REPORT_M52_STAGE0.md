# M5.2 stage 0: safety net

Branch `m52-stage0-safety-net`, on top of `m5-foundation` (`e57c92a`, v0.5.1).
Stage 0 of `docs/PLAN_M52.md` only: a reference description of the facility
and the tests that will prove the scene conversion did not change it. No scene
conversion was started. Evidence: `captures/m52_stage0/`.

All measurements are from one machine (Intel Arc B580, Vulkan 1.4.335,
1920x1080 window). Nothing here is a performance figure.

## 1. State found

* `m5-foundation` and PR #1 were as left: head `e57c92a`, draft, mergeable,
  no reviews. `master` and `m43-quality-pass` untouched.
* Review of M5.1 for blockers found two faults in its own harness, both fixed
  here because stage 0 depends on them:
  * **A test that hit a script error hung until the 15-minute watchdog.** The
    error aborts the test coroutine, so nothing called the verdict. The
    autopilot now ends the run 20 s after the last log line once a script
    error has been reported; the errors make it a FAIL.
  * **The log scan counted an intended state as a failure.** The checkpoint
    test logs the mission state after killing the player on purpose, and that
    state's name is `FAILED`. The test now asserts the intended state as a
    required condition and logs it in lower case. The scan rule is unchanged.
* Nothing else in M5.1 blocks stage 1.

## 2. What was built

| Piece | File | Purpose |
| --- | --- | --- |
| Level fingerprint | `scripts/test/level_fingerprint.gd` | canonical text description of the loaded level, and its comparison |
| Stage 0 test modes | `scripts/test/m52_tests.gd` | `--rv_fingerprint`, `--rv_golden`, `--perturb=`, `--rv_fingerprint_selftest` |
| References | `validation/baseline/substation_9b/` | fingerprint (2,962 lines), 18 captures, door audit; `validation/README.md` explains them |
| Runner | `tools/validate.ps1 -Set regression`, `-RecordBaseline` | 27 runs; see section 5 |
| Verdicts | `scripts/test/validation.gd` | `invalidate(reason)` lets a test declare its reference unusable on this machine (INVALID); `metric()` stores measurements in `result.json` |
| Required conditions | `m4_tests.gd`, `m4_review.gd`, `m4_ammo_tests.gd`, `m43_tests.gd` | the navigation, checkpoint, door and crawlway tests now record explicit conditions; before, a clean pass recorded nothing |

### Fingerprint

19 sections, 2,919 entries: environment (98 settings), rooms (13), colliders
(340), meshes (1,634), multimeshes (1), materials (118), lights (97), probes
(13), doors (12), interactables (37), labels (100), decals (31), audio (9),
particles (6), markers (22), mission spawns (28 plus tunables), cover points
(327), navigation (parameters, totals, walkable area per room), and a node
census by class.

It records content, not structure: no node names, paths or resource file
names, since the conversion will change all of those. Meshes and materials are
identified by what they contain (surface and vertex counts, size, colours,
texture files, flags). Positions are rounded to 1 mm, rotations to 0.001.
Flicker lights are recorded at their authored energy.

Comparison is exact per section. A numeric tolerance (`--fp_tol=`) exists for
stage 1, where transforms saved to a scene file may differ in the last digit;
it is off by default and the run reports which tolerance was used.

### Deterministic level

The level build contains exactly one random call: the yaw of the control-room
chairs (`dressing.gd`, cosmetic, no collider). It now draws from a generator
owned by the builder. During a validation run (`--autotest`, `--bench`) the
generator has a fixed seed; in normal play it is randomised per launch as
before. This is the only change outside `scripts/test/`: 10 lines in
`level_builder.gd` and `dressing.gd`.

### Deterministic captures

`--rv_golden` renders the level and nothing else: robots removed, player, HUD,
effect pools, warm-up decals and particles hidden, light flicker set to its
authored energy and stopped, the scene tree paused, a dedicated camera, a
1920x1080 window. From the High preset it turns off what depends on frame
history: TAA, volumetric-fog reprojection, auto exposure, and SDFGI. Each pose
is rendered for 150 frames before capture (frames, not seconds). Images are
stored at 960x540 (2x2 box filter), lossless.

There are 18 poses, at least one in each of the 13 rooms. The plan said to
reuse the 13 `--compare` poses; those cover only the seven original rooms and
six of them show a robot or the weapon, so a new set was defined.

The profile exists only inside this test mode. It changes nothing in normal
play and nothing in the other test modes.

## 3. A finding about SDFGI

With SDFGI on, the same level in the same state did not render the same way
twice. Whole surfaces came out lit in one run and dark in the next (for
example the face of the blast door): over ten repeat runs the per-image mean
difference reached 10.8 and the worst tile 140, out of 255. The level state at
capture time was verified identical between those runs (same fingerprint), a
longer settle time did not help, and with SDFGI off the difference fell to
0.0002 / 0.05. So the variation is SDFGI's own.

Consequences:

* Golden captures are taken without SDFGI. Global illumination is therefore
  not checked by pixels. Its inputs (geometry, lights, materials, the SDFGI
  settings in the environment section) are checked exactly by the fingerprint.
* Separately from this milestone: SDFGI is what the High and Ultra presets
  use, so the same variation probably shows in normal play. That was not
  checked: the measurement was made in the capture profile, where the camera
  jumps between rooms. Nothing in M5 causes it and nothing was changed. It is
  worth a look when lighting is next worked on.

## 4. Image thresholds

Rule: threshold = 10 x the largest difference between repeat runs of the
unchanged game, rounded up; and it must stay at least 5 x below the smallest
deliberate change. The rule was chosen after the first noise and sensitivity
measurements and before the eight-run measurement below; placeholder constants
used while the mode was being written (0.25 and 2.0) were replaced by it.

| | Mean difference | Worst 32x32 tile |
| --- | --- | --- |
| Run-to-run noise, largest of 8 repeat runs x 18 poses | 0.00017 | 0.047 |
| **Threshold** | **0.002** | **0.5** |
| One prop moved 10 cm (in view of 1 pose) | 0.047 | 3.92 |
| One light at 80 % energy (3 poses affected) | 1.01 | 3.93 |
| One prop hidden | 0.33 | 18.6 |

The smallest deliberate change is 7.8 x the tile threshold and 23 x the mean
threshold. An invisible change (a collider moved 5 cm) leaves the images
within noise, as it should, and is caught by the fingerprint.

All four deliberate changes are caught by the fingerprint, each as exactly one
changed entry in the right section (meshes, lights, colliders).

The noise is not zero because a few passes (volumetric fog, screen-space
reflections) are not bit-reproducible on this adapter.

## 5. Results

`tools/validate.ps1 -Set regression`, final code:

| Group | Runs | Expected | Editor | Exported build |
| --- | --- | --- | --- | --- |
| M5.1 set (stability, mouse, licences, slow frames, mission) | 6 | PASS | 6 PASS | 6 PASS |
| Harness self-tests | 3 | exit 1, 2, 3 | as expected | as expected |
| Fingerprint comparer self-test | 1 | PASS | PASS (9 checks) | PASS |
| Fingerprint against the reference, twice | 2 | PASS | 2 PASS (20 checks each) | 2 PASS |
| Golden captures against the reference, twice | 2 | PASS | 2 PASS (18 checks each) | 2 PASS |
| Deliberate change, fingerprint | 4 | FAIL | 4 FAIL | 4 FAIL |
| Deliberate change, golden | 3 | FAIL | 3 FAIL | 3 FAIL |
| Navigation (12 routes, crawlway closed to robots, spawn points on mesh) | 1 | PASS | PASS (15 checks) | PASS |
| Checkpoint restore: relay core, ammunition, extraction | 3 | PASS | 3 PASS (9, 4, 4 checks) | 3 PASS |
| Door and object audit against the reference | 1 | PASS | PASS | PASS |
| Crawlway traversal by the player | 1 | PASS | PASS (4 checks) | PASS |
| **Total** | **27** | | **27 as expected** | **27 as expected** |

The four fingerprint runs (two in the editor, two in the exported build) all
produced the same file, SHA-256 `c7ab721a3efb...`. The four golden runs
differed from the reference by at most 0.00012 mean and 0.032 worst tile.
Engine errors: none in any run.

### Acceptance criteria (from the plan)

| Criterion | Result |
| --- | --- |
| Two consecutive runs of the unchanged game give identical fingerprints | Met. Both match the stored fingerprint exactly, same SHA-256, editor and exported build |
| Two consecutive deterministic capture sets differ by less than a threshold set from repeat runs | Met. Thresholds from 8 runs; both runs within them |
| The extended validation set passes on the unchanged game | Met: every run ended as expected, in the editor and in an exported validation build |
| Added: the comparisons notice a real change | Met: 7 of 7 deliberate-change runs end FAIL |
| Added: the door audit repeats | Met: identical in repeat runs; one known contact (door D1 against the forklift at 85 degrees, recorded in `REVIEW_M43.md`) is part of the reference |

## 6. Limitations

* **Golden captures are tied to one machine.** They compare only on the same
  adapter, driver, renderer, engine and size; elsewhere the golden runs end
  INVALID and the runner does not pass. The fingerprint, door audit and
  behaviour tests are machine-independent. Stage 1 can be validated on this
  machine; a second machine would need its own recorded captures.
* **A driver or engine update invalidates the captures** until they are
  recorded again (`validation/README.md` says how and when).
* **SDFGI is not pixel-checked** (section 3).
* **Captures show the level at rest**: doors closed, normal lighting. The
  emergency-lighting and blackout states are not captured. Their lights are in
  the fingerprint.
* **The reference level is the seeded one.** Normal play still varies the
  chair yaw per launch, so a player's level differs from the reference in that
  one cosmetic respect. Stage 1 will freeze the seeded variant.
* **Navigation is summarised, not listed**: bake parameters, polygon and
  vertex counts, total area, and walkable area per room. Two meshes with the
  same totals but different polygons would compare equal; the 12-route
  traversal test covers behaviour.
* **Timing-dependent tests** (navigation routes, crawlway, mission) can still
  end INVALID on a degraded machine. That is intended.
* **Still open from M5.1**: play below 15 FPS is unvalidated, and no human has
  played 0.5.1.

Observation, not investigated: 2,889 of the 5,339 m2 of navigation mesh lie
outside every room volume, and the mesh reaches a height of 12.6 m. That
suggests walkable polygons on top of the ceiling slabs. They are unreachable
and harmless to play, but they are baked on every load.

## 7. Readiness for stage 1

Ready to start, with three things to carry in:

1. **Do the mesh-embedding spike first** (plan, stage 1): props are duplicated
   from imported `.glb` scenes and a naive save would embed their meshes.
2. **Keep the root names.** Fingerprint keys carry the scope `Level` or
   `Mission`, taken from the name of the node under the scene root. The baked
   level must keep those names, or the scope rule changes in the same pull
   request with the reviewer's knowledge.
3. **Expect to use the tolerance.** If baked transforms differ in the last
   digit, compare with `--fp_tol=0.0015` and say so in the stage 1 report. The
   comparer's exact and tolerant modes are covered by a self-test. If the
   golden captures differ by more than the thresholds for the same reason,
   that is a stage 1 finding to measure and report, not a reason to edit the
   constants.

Risks carried forward: one reference machine; material and mesh signatures are
new code that has only been exercised on the procedural level; the door audit
reference contains a known defect that stage 5 intends to fix, at which point
the reference changes on purpose.
