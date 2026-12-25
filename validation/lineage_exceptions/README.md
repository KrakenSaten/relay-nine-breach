# Approved level changes against older references

**History.** The lineage these exceptions served was ended on 2026-12-25
(see `validation/README.md`, "When the level is edited on purpose"): the baked
level is no longer compared with the frozen references, and
`tools/validate.ps1` no longer passes this file to any run. It is kept as the
record of the door-frame decision.

The frozen references in `baseline/substation_9b/` (stage 0, and the 0.5.1
checkpoint dumps) and, from the editor, the level built in code describe the
level as it was before any intended edit. `validation/README.md` says the
first intended edit ends that lineage. Where the owner approves an edit but
wants the lineage kept, the edit is listed here and excused exactly, nothing
more.

## `2026-12-12_door_frames.txt`

The 12 env-kit door frames had their jamb faces in the same plane as the wall
ends of their 1.50 m openings (24 depth ties). Commit `7a376c3` scales each
frame node to 0.99 along its local X axis. Approved by the project owner on
12 December 2026, as part of the Windows ARM64 integration.

What it excuses, and where (`tools/validate.ps1`):

| Run | Exception | Everything else |
| --- | --- | --- |
| `fingerprint-lineage` | `--fp_changed`: the 12 listed mesh lines must be in the stage 0 file and their listed replacements in the level now, exactly | judged as before |
| `checkpoint-state-*` (0.5.1 half only) | the same list | judged as before |
| `golden-lineage` | `--golden_known`: `g01_dock`, `g03_corridor`, `g04_office`, `g10_pump_floor`, `g11_tunnel` reported, not judged | the other 13 poses judged with the unchanged limits |
| `cross-fingerprint`, `cross-golden` (editor only) | the same two | judged as before |

The five poses are the ones the edit moves past the limits (mean 0.002, worst
tile 0.5) on an NVIDIA RTX Spark N1X, Vulkan 1.4.357, captured before and
after the edit with equal shadow slots: g01 mean 0.0123, g03 0.0677, g04
0.0121, g10 0.0166, g11 0.0163. The other 13 stayed within the limits there
(largest: g13, mean 0.0015). The stage 0 captures are from an Intel Arc B580,
where this was not measured; if `golden-lineage` fails on one of the 13 there,
measure it the same way before adding a pose.

The scene-level references (`scene_level/`) are not excused: they were
re-recorded for the edit (fingerprint and checkpoint dumps), and they are
compared in full.
