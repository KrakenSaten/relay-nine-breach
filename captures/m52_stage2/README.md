# M5.2 stage 2 evidence

Behind `docs/REPORT_M52_STAGE2.md`. Pass 4 is the acceptance pass; the two
earlier passes are kept because runs failed in them. Local paths are replaced by `<work>` and
`<home>`. One machine (Intel Arc B580).

| Path | What |
|---|---|
| `acceptance/pass_4_dc7e520/` | The acceptance pass, same layout as the two below, with the build identity (`BUILD_INFO_validation.json`) |
| `acceptance/pass_1_0bf5546/`, `acceptance/pass_2_a1abc36/` | The two earlier completed passes: per configuration the runner's `summary.txt`, `summary.json`, `executable.json`, every run's `result.json`, logs of the comparison runs and every diff file a failed run wrote; build output; the pass log with the load-time samples |
| `load_times.txt` | Level load samples of passes 1 and 2 |
| `load_times_stage1_vs_stage2.txt` | Stage 1 against stage 2 in one session: 7 alternating runs each, exported and editor |
| `editor/` | The level in the Godot editor: the hall, the facility from above, a door instance selected with its properties in the inspector, a room scene, a component scene. Pictures of the editor window taken from inside the editor |
| `editing/` | The editing demonstration: editor screenshots before and after each of three edits, the resulting five-line patch, what the fingerprint saw in the game, and the office before and after in the game |
| `known_poses_shadow_atlas.jpg`, `known_pose_g06_detail.jpg` | The four poses stage 1 flagged: stage 0 reference, scene-based level, difference times 8; and one shadow edge at full size |
| `export_audit_before.txt` | What the export carried that the game cannot reach, before the exclusions |
| `play_session_37ebc27.log.txt` | Excerpt of the log of a manual play session, with the repeated engine error |

The third pass (`96b768e`) was interrupted after its build and left no results.
