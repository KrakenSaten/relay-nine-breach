# Second sound pass: sources

Made by `tools/audio/build_premium.py` (first-party synthesis, deterministic; no downloads). The commands are at the top
of the script. Some sounds have a recording in the mix that was already in the game. Those recordings are CC0 1.0; their
authors and pages are in `SOURCES_AUDIO_M3.md`, `SOURCES_AUDIO_M4.md` and `SOURCES_AUDIO_M43.md`.

`infected_moan_*`, `infected_attack_*`, `life_creak_*`, `air_vent_loop`, `pistol_hush_*`, `shell_hull_*`,
`tesla_shot_*`, `robot_death_*`, `knife_draw_*`, `snowcat_start` and more have been replaced since: see
`SOURCES_AUDIO_GENERATED.md`.

| Sound | Built from |
|---|---|
| `rifle_hush_*` | synthesis; `rifle_supp_close_*`, `rifle_shot_suppressed_*` |
| `shot_room_*_2`, `_3` | `shot_room_*_0`, `_1` with the channels exchanged and another room size |
| `suppressor_fit`, `knife_draw_*`, `knife_stow_*`, `knife_swing_*`, `knife_kill_*`, `claw_hit_*`, `body_fall_*`, `body_lower_*` | synthesis; cloth from `foley_cloth_*`, `cloth_raise` |
| `robot_hit_*`, `robot_weakpoint_*`, `robot_zap_*`, `robot_death_*`, `ricochet_*`, `player_hurt_*`, `tesla_shot_*` | the sound of the same name without a number |
| `infected_*` (voices) | synthesis: `tools/outbreak/synth_audio.py`, finished here |
| `shot_punch_*`, `shell_hull_*`, `knife_hit_*`, `knife_stone_*`, `knife_steel_*`, `flesh_hit_*`, `air_*`, `life_*`, `wind_*`, `snowcat_*`, `dish_jam` | synthesis only |
