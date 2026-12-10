# M5.2 stage 2 evidence (work in progress)

Behind `docs/REPORT_M52_STAGE2.md`. Stage 2 has no clean acceptance pass;
this folder holds what was measured. Local paths are replaced by `<work>` and
`<home>`. One machine (Intel Arc B580).

| Path | What |
|---|---|
| `acceptance/pass_1_0bf5546/`, `acceptance/pass_2_a1abc36/` | The two completed acceptance passes: per configuration the runner's `summary.txt`, `summary.json`, `executable.json`, every run's `result.json`, logs of the comparison runs and every diff file a failed run wrote; build output; the pass log with the load-time samples |
| `load_times.txt` | Level load samples of both passes |
| `editing/` | The editing demonstration: editor screenshots before and after each of three edits, the resulting five-line patch, what the fingerprint saw in the game, and the office before and after in the game |
| `known_poses_shadow_atlas.jpg`, `known_pose_g06_detail.jpg` | The four poses stage 1 flagged: stage 0 reference, scene-based level, difference times 8; and one shadow edge at full size |
| `export_audit_before.txt` | What the export carried that the game cannot reach, before the exclusions |
| `play_session_37ebc27.log.txt` | Excerpt of the log of a manual play session, with the repeated engine error |

The third pass (`96b768e`) was interrupted after its build and left no results.
