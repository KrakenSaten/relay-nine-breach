# M5.2 stage 3 evidence

Behind `docs/REPORT_M52_STAGE3.md`. Local paths are replaced by `<work>` and
`<home>`. One machine (Intel Arc B580, Vulkan API 1.4.359).

| Path | What |
|---|---|
| `regression_978248c/` | The whole regression set from the working tree, scene level (43 runs) and legacy level (30 runs): the runner's summary, every run's `result.json`, logs of the mission, capture and lineage runs |
| `pass_978248c_stopped/` | The acceptance pass from a fresh clone that was stopped after its exported-build set: 34 of 35, `golden-1` failed. Build output and the pass log |
| `capture_runs_7e38347/` | Every capture run through the runner after the harness correction, both levels |
| `startup_frames_experiment.txt` | Captures with extra frames drawn before the capture profile, before and after the correction |

The fresh-clone and exported-build evidence for this stage's final code is
the acceptance pass of stage 4 (`captures/m52_stage4/`), which contains it
unchanged.
