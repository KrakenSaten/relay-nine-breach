# M5.2 stage 0 evidence

Referenced from `docs/REPORT_M52_STAGE0.md`. One machine: Intel Arc B580, Vulkan 1.4.335, 1920x1080 window.

| Path | What it is |
| --- | --- |
| `editor/summary.txt`, `editor/*.result.json` | `tools/validate.ps1 -Set regression` on the final code, editor binary: 27 runs |
| `exported/summary.txt`, `exported/*.result.json` | the same set on the exported validation build |
| `noise/repeat_*.result.json` | eight repeat golden runs of the unchanged game, used to set the image thresholds (`metrics.golden`) |
| `example_fingerprint_diff_prop_shift.txt` | what a fingerprint failure looks like: one prop moved 10 cm |
| `golden_contact_sheet.jpg` | the 18 reference captures, reduced |
| `sdfgi_run_to_run.jpg` | why SDFGI is off in the capture profile: reference, a second run of the same level, and their difference (x4), for three poses |

The references themselves are in `validation/baseline/substation_9b/`.
