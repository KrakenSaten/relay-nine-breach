# M5.2 stage 4 evidence

Behind `docs/REPORT_M52_STAGE4.md`. Local paths are replaced by `<work>` and
`<home>`. One machine (Intel Arc B580, Vulkan API 1.4.359).

| Path | What |
|---|---|
| `pass_e481b75/` | The acceptance pass from a fresh clone, stopped before its third set: the pass log, build output, the exported-build set (38 of 39) and the editor set (45 of 47), with every run's `result.json`, logs of the key runs, and the output of the two runs that crashed |
| `final_a1d2d27/` | After the loading change: the build identities of the validation and release exports, the release build output, and the targeted runs on the rebuilt validation export (GameRoot, checkpoints, mission runs, three briefing-flow runs) |
| `loading_modes.txt` | Start times per loading mode |

The legacy-level set was not run in this stage's pass.
