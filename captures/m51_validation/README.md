# M5.1 validation evidence

Referenced from `docs/REPORT_M51.md`. One machine: Intel Arc B580, 1920x1080 window.

| Path | What it is |
| --- | --- |
| `editor/summary.txt`, `editor/*.result.json` | `tools/validate.ps1 -Set full` on the final code, editor binary |
| `exported/summary.txt`, `exported/*.result.json` | the same set on the exported validation build |
| `reproduction/slowframes_on_0.4.5_animation_code.result.json` | `--rv_slowframes` with the original `scripts/ai/bot_anim.gd` restored: FAIL, 250,576 non-finite errors |
| `reproduction/m4mission_forced_slow_frames_0.5.1.result.json` | the audit's scenario on the fixed code: INVALID (exit 2), 0 engine errors |
| `textures/before.result.json` | renderer memory counters before the texture import change (`environment.texture_mem_mb`) |
| `textures/sbs_*.jpg` | fixed-pose crops, before (left) and after (right) the texture change |
| `legal_licences_screen.jpg` | Settings -> Licences and credits |

Each `result.json` holds the verdict, exit code, every recorded check, engine
error counts and the measured environment. The format is defined in
`scripts/test/validation.gd`.
