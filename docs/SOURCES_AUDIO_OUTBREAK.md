# SILENT OUTBREAK audio (assets/audio/so_*) - sources and processing

Rebuild: `python -I tools/outbreak/audio_outbreak.py` (no downloads; every recording was already in staging/audio/raw/, see docs/SOURCES_AUDIO*.md). It rewrites all so_*.wav in assets/audio/, this file and the audition montage staging/outbreak_audio_preview.mp3 (not a game asset). `python -I tools/outbreak/audio_outbreak.py so_moan so_groan` rebuilds only the named families.
All recordings are CC0 1.0 (licence recorded in staging/audio/raw/<id>/SOURCE.json, verified on the asset page when fetched). Everything else is synthesized by tools/outbreak/audio_outbreak.py (first-party work of this project). No CC-BY / CC-BY-SA / unclear material is used.
Format: 16-bit PCM WAV, 48 kHz, no dither; mono for every positional sound, stereo only for the so_amb_* beds. Variants are name_0, name_1, ... (Sfx.stream() picks one at random).
Loops (so_feed_loop, so_grab_struggle_loop, so_amb_*) have no fades and need loop mode set on import.

## Voice synthesis

Infected voices are source-filter synthesis, not recordings: a Rosenberg glottal-flow pulse train generated period by period (jitter 2-4 %, shimmer 12-45 %, alternating-period doubling for roughness, blend into vocal fry at 29-48 Hz), pitch-synchronous aspiration plus turbulent breath noise (a brighter colour for inhalation), a false-fold rasp (noise amplitude-modulated at f0/2), five cascade formant resonators morphing between vowel targets with slow formant wobble and a higher-pole correction, applied as a time-varying minimum-phase filter (1024-sample Hann frames, hop 256, linear convolution per frame, overlap-add), lip-closure low-pass, a breathy 2-8.5 kHz aspiration bypass, 20-30 Hz throat flutter, wet clicks (Poisson impulses through 1.7/3.6 kHz resonances), Minnaert bubble gurgles, and mild tanh saturation for the loud calls. Six individuals (f0 66-128 Hz, formant scale 0.90-1.13, different breathiness and jitter) are rotated over the variants. The alert tell (so_inhale) deliberately uses one template for every infected so it stays recognisable.

Objective voice checks (per file in the table): b100_3k = share of energy 100-3000 Hz; octaves = energy of the octaves 75-150 ... 4800-9600 Hz relative to the loudest octave; YIN analysis of active 40 ms frames: voiced = share with aperiodicity < 0.25, HNR = median harmonics-to-noise ratio of voiced frames (natural breathy / rough voice: about 5-12 dB; a clean synthetic buzz would be 20+ dB), f0 = median, range = 5-95 % f0 range in semitones, step = median frame-to-frame f0 change in semitones (no constant pitch). Low-f0 readings (40-60 Hz) are vocal fry and period doubling.

## Source assets

| id (raw/ dir) | asset | author | licence | page |
|---|---|---|---|---|
| oga_100_metal_wood_rubberduck | 100 CC0 metal and wood SFX | rubberduck | CC0 | https://opengameart.org/content/100-cc0-metal-and-wood-sfx |
| oga_100_sfx2_rubberduck | 100 CC0 SFX #2 | rubberduck | CC0 | https://opengameart.org/content/100-cc0-sfx-2 |
| oga_100_sfx_rubberduck | 100 CC0 SFX | rubberduck | CC0 | https://opengameart.org/content/100-cc0-sfx |
| oga_10_clicks_switches | 10 Clicks and Switches | StarNinjas | CC0 | https://opengameart.org/content/10-clicks-and-switches |
| oga_75_breaking_rubberduck | 75 CC0 breaking / falling / hit sfx | rubberduck | CC0 | https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx |
| oga_door_lock_cough_e | Door Lock Sounds | Cough-E | CC0 | https://opengameart.org/content/door-lock-sounds |
| oga_door_set_qubodup | Door Open, Door Close Set | qubodup | CC0 | https://opengameart.org/content/door-open-door-close-set |
| oga_fantozzi_steps | Fantozzi's Footsteps (Grass/Sand & Stone) | Fantozzi (Submitted by qubodup) | CC0 | https://opengameart.org/content/fantozzis-footsteps-grasssand-stone |
| oga_kenney_rpg | 50 RPG sound effects | Kenney | CC0 | https://opengameart.org/content/50-rpg-sound-effects |
| oga_metal_clangs_bart | Metal clang sounds | bart | CC0 | https://opengameart.org/content/metal-clang-sounds |
| oga_metal_impact_bmaczero | Metal Impact Sounds | BMacZero | CC0 | https://opengameart.org/content/metal-impact-sounds |
| oga_metal_steps_thimras | Metal footsteps on concrete | Thimras | CC0 | https://opengameart.org/content/metal-footsteps-on-concrete |
| oga_workshop_bart | 68 Workshop Sounds | bart | CC0 | https://opengameart.org/content/68-workshop-sounds |

## Loudness

Level = max 100 ms RMS (hop 10 ms, dBFS) per family target, every variant set to the same value (= family median); the three beds use long-term RMS. Peaks are held at or under -1 dBFS by a look-ahead gain-riding limiter (one-shots) - no clipping. Loops: seam = end->start sample step as a percentile of all in-file steps (anything under ~P99 is inaudible) and the RMS difference of the last/first 50 ms. Beds: quiet = share of 100 ms windows more than 6 dB under the long-term RMS; floor = 10th percentile of 100 ms levels (space between events).

| file | ch | s | peak dBFS | max 100 ms RMS | RMS | target | notes |
|---|---|---|---|---|---|---|---|
| so_breath_idle_0 | 1 | 3.69 | -20.3 | -30.0 | -36.5 | -30 | b100_3k 0.99; octaves -18/-13/-1/0/-5/-21/-22 dB; voiced 0.07, HNR 6.5 dB, f0 43 Hz, range 2.8 st, step 1.02 st |
| so_breath_idle_1 | 1 | 3.83 | -20.1 | -30.0 | -37.5 | -30 | b100_3k 0.99; octaves -17/-13/-1/0/-8/-22/-22 dB; voiced 0.09, HNR 5.6 dB, f0 42 Hz, range 2.5 st, step 0.79 st |
| so_breath_idle_2 | 1 | 2.81 | -20.0 | -30.0 | -37.9 | -30 | b100_3k 0.99; octaves -21/-17/-7/0/-9/-21/-25 dB; voiced 0.15, HNR 6.0 dB, f0 44 Hz, range 6.2 st, step 1.27 st |
| so_breath_idle_3 | 1 | 3.01 | -20.1 | -30.0 | -38.2 | -30 | b100_3k 0.99; octaves -31/-15/-2/0/-9/-22/-22 dB; voiced 0.05, HNR 5.2 dB, f0 41 Hz, range 2.5 st, step 0.66 st |
| so_breath_idle_4 | 1 | 3.69 | -18.9 | -30.0 | -36.6 | -30 | b100_3k 0.99; octaves -19/-15/-5/0/-4/-21/-24 dB; voiced 0.10, HNR 5.7 dB, f0 47 Hz, range 7.2 st, step 1.66 st |
| so_breath_idle_5 | 1 | 3.43 | -19.7 | -30.0 | -37.9 | -30 | b100_3k 0.99; octaves -19/-12/0/0/-9/-24/-23 dB; voiced 0.05, HNR 5.7 dB, f0 42 Hz, range 2.6 st, step 0.84 st |
| so_groan_0 | 1 | 2.11 | -6.7 | -22.0 | -25.3 | -22 | b100_3k 0.90; octaves -3/-1/0/-4/-20/-32/-32 dB; voiced 0.65, HNR 8.3 dB, f0 68 Hz, range 11.8 st, step 0.21 st |
| so_groan_1 | 1 | 2.59 | -6.7 | -22.0 | -27.1 | -22 | b100_3k 0.95; octaves -3/-6/0/-3/-21/-33/-34 dB; voiced 0.56, HNR 7.8 dB, f0 56 Hz, range 8.6 st, step 0.38 st |
| so_groan_2 | 1 | 1.69 | -8.3 | -22.0 | -26.7 | -22 | b100_3k 0.95; octaves -3/0/0/-6/-10/-29/-32 dB; voiced 0.56, HNR 9.1 dB, f0 87 Hz, range 17.3 st, step 0.24 st |
| so_groan_3 | 1 | 2.29 | -6.1 | -22.0 | -26.4 | -22 | b100_3k 0.91; octaves -1/-4/0/-2/-22/-33/-33 dB; voiced 0.57, HNR 8.5 dB, f0 50 Hz, range 8.7 st, step 0.34 st |
| so_groan_4 | 1 | 1.95 | -8.5 | -22.0 | -26.4 | -22 | b100_3k 0.93; octaves -4/0/0/-2/-16/-30/-32 dB; voiced 0.58, HNR 7.3 dB, f0 48 Hz, range 15.9 st, step 0.38 st |
| so_groan_5 | 1 | 2.47 | -6.0 | -22.0 | -26.5 | -22 | b100_3k 0.91; octaves -4/-7/0/-3/-20/-32/-34 dB; voiced 0.55, HNR 7.6 dB, f0 45 Hz, range 6.4 st, step 0.36 st |
| so_groan_6 | 1 | 2.41 | -7.0 | -22.0 | -25.5 | -22 | b100_3k 0.93; octaves -1/-1/0/-5/-8/-28/-32 dB; voiced 0.61, HNR 7.7 dB, f0 67 Hz, range 11.0 st, step 0.28 st |
| so_groan_7 | 1 | 1.59 | -7.5 | -22.0 | -27.9 | -22 | b100_3k 0.94; octaves -3/-6/0/-3/-22/-33/-33 dB; voiced 0.55, HNR 8.9 dB, f0 54 Hz, range 8.0 st, step 0.22 st |
| so_orient_0 | 1 | 0.47 | -13.2 | -24.0 | -28.3 | -24 | b100_3k 0.98; octaves -20/-7/0/-3/-2/-13/-19 dB; voiced 0.11, HNR 5.9 dB, f0 45 Hz, range 1.8 st, step 0.43 st |
| so_orient_1 | 1 | 0.41 | -12.2 | -24.0 | -27.8 | -24 | b100_3k 0.98; octaves -19/-7/0/-2/-2/-13/-18 dB; voiced 0.05, HNR 5.8 dB, f0 44 Hz, range 0.0 st, step 0.00 st |
| so_orient_2 | 1 | 0.49 | -12.8 | -24.0 | -27.3 | -24 | b100_3k 0.98; octaves -14/-8/0/0/0/-13/-17 dB; voiced 0.13, HNR 5.2 dB, f0 40 Hz, range 1.2 st, step 0.91 st |
| so_orient_3 | 1 | 0.37 | -13.8 | -24.0 | -27.6 | -24 | b100_3k 0.98; octaves -20/-7/0/-2/0/-11/-17 dB; voiced 0.12, HNR 5.2 dB, f0 44 Hz, range 7.3 st, step 5.15 st |
| so_inhale_0 | 1 | 0.84 | -10.3 | -22.0 | -26.7 | -22 | b100_3k 0.84; octaves -52/-11/-2/-5/0/0/-11 dB; voiced 0.00, HNR 0.0 dB, f0 0 Hz, range 0.0 st, step 0.00 st |
| so_inhale_1 | 1 | 0.89 | -10.3 | -22.0 | -26.9 | -22 | b100_3k 0.86; octaves -48/-11/0/-5/-1/-1/-10 dB; voiced 0.01, HNR 5.0 dB, f0 40 Hz, range 0.0 st, step 0.00 st |
| so_inhale_2 | 1 | 0.93 | -10.8 | -22.0 | -27.2 | -22 | b100_3k 0.87; octaves -49/-12/0/-5/0/-1/-10 dB; voiced 0.01, HNR 5.5 dB, f0 42 Hz, range 0.0 st, step 0.00 st |
| so_inhale_3 | 1 | 0.96 | -9.9 | -22.0 | -26.6 | -22 | b100_3k 0.85; octaves -51/-11/-1/-5/0/-1/-10 dB; voiced 0.02, HNR 6.0 dB, f0 42 Hz, range 0.0 st, step 0.00 st |
| so_moan_0 | 1 | 1.85 | -6.5 | -14.0 | -19.9 | -14 | b100_3k 1.00; octaves -17/-11/-5/0/-17/-22/-36 dB; voiced 0.57, HNR 7.4 dB, f0 121 Hz, range 24.9 st, step 0.14 st |
| so_moan_1 | 1 | 2.20 | -5.2 | -14.0 | -20.3 | -14 | b100_3k 1.00; octaves -12/-8/-5/0/-18/-24/-36 dB; voiced 0.66, HNR 7.2 dB, f0 96 Hz, range 21.5 st, step 0.19 st |
| so_moan_2 | 1 | 1.51 | -7.4 | -14.0 | -21.0 | -14 | b100_3k 1.00; octaves -26/-14/-7/0/-13/-21/-36 dB; voiced 0.59, HNR 7.0 dB, f0 147 Hz, range 32.2 st, step 0.32 st |
| so_moan_3 | 1 | 1.73 | -5.8 | -14.0 | -19.1 | -14 | b100_3k 1.00; octaves -14/-9/-4/0/-17/-22/-36 dB; voiced 0.56, HNR 7.2 dB, f0 121 Hz, range 21.8 st, step 0.24 st |
| so_moan_4 | 1 | 1.41 | -5.3 | -14.0 | -19.7 | -14 | b100_3k 1.00; octaves -38/-18/-10/0/-10/-22/-36 dB; voiced 0.53, HNR 7.4 dB, f0 223 Hz, range 31.9 st, step 0.27 st |
| so_moan_5 | 1 | 2.08 | -6.3 | -14.0 | -20.1 | -14 | b100_3k 0.99; octaves -11/-6/-2/0/-17/-25/-35 dB; voiced 0.56, HNR 7.4 dB, f0 80 Hz, range 21.5 st, step 0.25 st |
| so_pursuit_0 | 1 | 0.77 | -8.7 | -16.0 | -21.1 | -16 | b100_3k 0.99; octaves -12/-8/-5/0/-9/-17/-23 dB; voiced 0.14, HNR 5.5 dB, f0 47 Hz, range 7.3 st, step 0.45 st |
| so_pursuit_1 | 1 | 1.26 | -9.0 | -16.0 | -20.5 | -16 | b100_3k 0.99; octaves -10/-6/-3/0/-10/-20/-22 dB; voiced 0.23, HNR 6.1 dB, f0 56 Hz, range 8.0 st, step 1.78 st |
| so_pursuit_2 | 1 | 0.82 | -10.1 | -16.0 | -21.5 | -16 | b100_3k 0.99; octaves -23/-11/-3/0/-8/-15/-21 dB; voiced 0.10, HNR 6.3 dB, f0 42 Hz, range 4.2 st, step 1.88 st |
| so_pursuit_3 | 1 | 0.76 | -8.5 | -16.0 | -20.0 | -16 | b100_3k 0.99; octaves -9/-5/-1/0/-8/-17/-22 dB; voiced 0.14, HNR 6.8 dB, f0 60 Hz, range 10.7 st, step 6.67 st |
| so_pursuit_4 | 1 | 0.79 | -9.3 | -16.0 | -20.7 | -16 | b100_3k 0.99; octaves -30/-14/-5/0/-7/-15/-21 dB; voiced 0.12, HNR 6.1 dB, f0 50 Hz, range 26.8 st, step 13.96 st |
| so_pursuit_5 | 1 | 0.69 | -7.5 | -16.0 | -20.0 | -16 | b100_3k 0.98; octaves -9/-4/-2/0/-7/-18/-20 dB; voiced 0.15, HNR 6.2 dB, f0 54 Hz, range 17.5 st, step 2.19 st |
| so_attack_0 | 1 | 0.51 | -8.2 | -14.0 | -18.9 | -14 | b100_3k 1.00; octaves -32/-20/-12/0/-16/-21/-29 dB; voiced 0.17, HNR 5.7 dB, f0 41 Hz, range 1.8 st, step 1.30 st |
| so_attack_1 | 1 | 0.75 | -7.3 | -14.0 | -18.7 | -14 | b100_3k 1.00; octaves -20/-13/-5/0/-16/-22/-29 dB; voiced 0.15, HNR 6.1 dB, f0 42 Hz, range 5.8 st, step 0.68 st |
| so_attack_2 | 1 | 0.46 | -8.3 | -14.0 | -19.1 | -14 | b100_3k 1.00; octaves -35/-22/-15/0/-13/-20/-28 dB; voiced 0.23, HNR 5.7 dB, f0 42 Hz, range 34.3 st, step 0.75 st |
| so_attack_3 | 1 | 0.59 | -6.9 | -14.0 | -17.5 | -14 | b100_3k 0.99; octaves -14/-9/-4/0/-16/-23/-27 dB; voiced 0.13, HNR 5.3 dB, f0 45 Hz, range 17.6 st, step 5.22 st |
| so_death_0 | 1 | 1.07 | -6.6 | -20.0 | -24.7 | -20 | b100_3k 0.95; octaves -9/-11/-1/0/-14/-26/-29 dB; voiced 0.01, HNR 4.8 dB, f0 41 Hz, range 0.0 st, step 0.00 st |
| so_death_1 | 1 | 0.90 | -10.7 | -20.0 | -24.2 | -20 | b100_3k 0.98; octaves -13/-12/-4/0/-11/-23/-30 dB; voiced 0.05, HNR 4.9 dB, f0 42 Hz, range 3.2 st, step 3.61 st |
| so_death_2 | 1 | 1.50 | -8.1 | -20.0 | -25.4 | -20 | b100_3k 0.96; octaves -9/-10/-1/0/-12/-24/-29 dB; voiced 0.05, HNR 6.0 dB, f0 42 Hz, range 2.1 st, step 1.01 st |
| so_death_3 | 1 | 1.20 | -7.4 | -20.0 | -24.8 | -20 | b100_3k 0.99; octaves -15/-12/-7/0/-10/-22/-30 dB; voiced 0.00, HNR 0.0 dB, f0 0 Hz, range 0.0 st, step 0.00 st |
| so_wake_0 | 1 | 1.30 | -10.2 | -22.0 | -27.3 | -22 | b100_3k 0.85; octaves -1/-2/0/-2/-10/-17/-20 dB; voiced 0.35, HNR 7.6 dB, f0 68 Hz, range 10.1 st, step 0.24 st |
| so_wake_1 | 1 | 1.81 | -8.8 | -22.0 | -27.2 | -22 | b100_3k 0.81; octaves 0/-2/0/-3/-12/-19/-20 dB; voiced 0.41, HNR 8.1 dB, f0 58 Hz, range 11.5 st, step 0.35 st |
| so_wake_2 | 1 | 1.44 | -9.4 | -22.0 | -26.9 | -22 | b100_3k 0.83; octaves 0/-3/0/-2/-6/-15/-18 dB; voiced 0.39, HNR 8.1 dB, f0 61 Hz, range 10.6 st, step 0.43 st |
| so_batter_0 | 1 | 0.74 | -1.3 | -12.0 | -17.3 | -12 |  |
| so_batter_1 | 1 | 0.71 | -1.4 | -12.0 | -16.4 | -12 |  |
| so_batter_2 | 1 | 0.61 | -1.2 | -12.0 | -18.1 | -12 |  |
| so_batter_3 | 1 | 0.61 | -1.0 | -12.0 | -18.5 | -12 |  |
| so_bodyfall_0 | 1 | 0.93 | -8.9 | -18.0 | -25.4 | -18 |  |
| so_bodyfall_1 | 1 | 0.71 | -6.7 | -18.0 | -24.1 | -18 |  |
| so_bodyfall_2 | 1 | 0.83 | -8.5 | -18.0 | -24.8 | -18 |  |
| so_knife_slash_0 | 1 | 0.25 | -9.9 | -24.0 | -27.9 | -24 |  |
| so_knife_slash_1 | 1 | 0.25 | -11.6 | -24.0 | -27.8 | -24 |  |
| so_knife_slash_2 | 1 | 0.25 | -11.0 | -24.0 | -27.8 | -24 |  |
| so_knife_stab_0 | 1 | 0.44 | -1.9 | -18.0 | -21.8 | -18 |  |
| so_knife_stab_1 | 1 | 0.42 | -6.3 | -18.0 | -22.9 | -18 |  |
| so_knife_stab_2 | 1 | 0.35 | -8.4 | -18.0 | -22.8 | -18 |  |
| so_knife_stab_3 | 1 | 0.45 | -5.5 | -18.0 | -21.4 | -18 |  |
| so_takedown_0 | 1 | 1.42 | -8.8 | -20.0 | -24.3 | -20 |  |
| so_takedown_1 | 1 | 1.40 | -8.6 | -20.0 | -24.2 | -20 |  |
| so_shove_0 | 1 | 0.40 | -7.4 | -18.0 | -23.3 | -18 |  |
| so_shove_1 | 1 | 0.40 | -7.7 | -18.0 | -23.4 | -18 |  |
| so_shove_2 | 1 | 0.40 | -8.7 | -18.0 | -23.1 | -18 |  |
| so_player_breath_0 | 1 | 2.52 | -21.0 | -30.0 | -37.8 | -30 |  |
| so_player_breath_1 | 1 | 2.59 | -19.8 | -30.0 | -37.6 | -30 |  |
| so_player_breath_2 | 1 | 2.40 | -19.8 | -30.0 | -36.7 | -30 |  |
| so_player_breath_3 | 1 | 2.25 | -18.8 | -30.0 | -36.5 | -30 |  |
| so_player_breath_hard_0 | 1 | 2.18 | -13.8 | -24.0 | -30.1 | -24 |  |
| so_player_breath_hard_1 | 1 | 2.33 | -14.1 | -24.0 | -30.6 | -24 |  |
| so_player_breath_hard_2 | 1 | 2.35 | -13.7 | -24.0 | -30.5 | -24 |  |
| so_player_breath_hard_3 | 1 | 2.74 | -14.4 | -24.0 | -29.4 | -24 |  |
| so_throw_0 | 1 | 0.30 | -13.0 | -24.0 | -28.1 | -24 |  |
| so_throw_1 | 1 | 0.30 | -12.0 | -24.0 | -28.1 | -24 |  |
| so_bottle_break_0 | 1 | 0.90 | -1.3 | -12.0 | -19.8 | -12 |  |
| so_bottle_break_1 | 1 | 0.85 | -1.2 | -12.0 | -16.9 | -12 |  |
| so_bottle_break_2 | 1 | 0.83 | -1.3 | -12.0 | -16.7 | -12 |  |
| so_bolt_clang_0 | 1 | 0.80 | -2.3 | -14.0 | -20.6 | -14 |  |
| so_bolt_clang_1 | 1 | 0.80 | -2.4 | -14.0 | -20.4 | -14 |  |
| so_bolt_clang_2 | 1 | 0.80 | -3.0 | -14.0 | -18.6 | -14 |  |
| so_drip_0 | 1 | 0.60 | -18.4 | -30.0 | -34.7 | -30 |  |
| so_drip_1 | 1 | 0.60 | -18.7 | -30.0 | -35.0 | -30 |  |
| so_drip_2 | 1 | 0.60 | -18.0 | -30.0 | -35.1 | -30 |  |
| so_drip_3 | 1 | 0.60 | -19.0 | -30.0 | -35.3 | -30 |  |
| so_drip_4 | 1 | 0.60 | -19.4 | -30.0 | -34.5 | -30 |  |
| so_drip_5 | 1 | 0.60 | -17.4 | -30.0 | -35.2 | -30 |  |
| so_feed_loop | 1 | 4.00 | -15.8 | -26.0 | -36.8 | -26 | seam P75, edge 0.8 dB |
| so_grab_struggle_loop | 1 | 3.00 | -6.4 | -16.0 | -22.3 | -16 | seam P84, edge 0.7 dB |
| so_flashlight_on | 1 | 0.16 | -7.1 | -26.0 | -28.0 | -26 |  |
| so_flashlight_off | 1 | 0.16 | -5.2 | -26.0 | -28.0 | -26 |  |
| so_supp_thread | 1 | 1.60 | -10.7 | -22.0 | -28.6 | -22 |  |
| so_supp_seat | 1 | 0.30 | -6.3 | -22.0 | -26.8 | -22 |  |
| so_pickup_ammo | 1 | 0.60 | -6.7 | -22.0 | -27.3 | -22 |  |
| so_pickup_item | 1 | 0.75 | -5.9 | -22.0 | -26.7 | -22 |  |
| so_heal | 1 | 2.20 | -4.6 | -22.0 | -33.1 | -22 |  |
| so_listen_in | 1 | 0.60 | -22.8 | -32.0 | -36.2 | -32 |  |
| so_listen_out | 1 | 0.60 | -22.8 | -32.0 | -36.5 | -32 |  |
| so_title_hit | 1 | 4.00 | -12.2 | -18.0 | -29.0 | -18 |  |
| so_amb_dead_facility | 2 | 28.00 | -3.8 | -17.6 | -30.0 | -30 | seam P19, edge 1.5 dB; quiet 67 %, floor -40.1 dBFS |
| so_amb_pump_dark | 2 | 26.00 | -8.5 | -18.8 | -28.0 | -28 | seam P68, edge 0.2 dB; quiet 15 %, floor -34.6 dBFS |
| so_amb_distant_infected | 2 | 30.00 | -3.4 | -17.9 | -30.0 | -30 | seam P61, edge 0.6 dB; quiet 67 %, floor -43.5 dBFS |

## Output files

### so_breath_idle_0..5.wav
- processing: formant synthesis (voice(): Rosenberg glottal pulses with jitter/shimmer); ragged breath cycles, inhale/exhale colour, one throat catch, creaky weakly-voiced exhales, wet clicks
- source: fully synthesized (tools/outbreak/audio_outbreak.py)

### so_groan_0..7.wav
- processing: formant synthesis (voice(): Rosenberg glottal pulses with jitter/shimmer); low irregular groan, closed/half-open vowels (mm/uh/oh), vocal fry ending, rasp, throat flutter; six individuals
- source: fully synthesized (tools/outbreak/audio_outbreak.py)

### so_orient_0..3.wav
- processing: formant synthesis (voice(): Rosenberg glottal pulses with jitter/shimmer); sharp ingressive catch ending in a glottal stop + short creak
- source: fully synthesized (tools/outbreak/audio_outbreak.py)

### so_inhale_0..3.wav
- processing: formant synthesis (voice(): Rosenberg glottal pulses with jitter/shimmer); THE TELL: one shared template - rising wet ingressive inhale (breath colour oh->uh->eh->ih, faint rough ingressive phonation 170->280 Hz under the noise, a noise band gliding 0.9 -> 3.2 kHz), rising saliva crackle and bubbles, abrupt glottal stop; variants differ only by 5 % pitch/formant scale and seed
- source: fully synthesized (tools/outbreak/audio_outbreak.py)

### so_moan_0..5.wav
- processing: formant synthesis (voice(): Rosenberg glottal pulses with jitter/shimmer); alert call: pressed rising-falling moan (x1.8-2.2 of base f0), brief upward voice break, light period doubling, rasp, fry tail, +4 dB presence at 2.9 kHz
- source: fully synthesized (tools/outbreak/audio_outbreak.py)

### so_pursuit_0..5.wav
- processing: formant synthesis (voice(): Rosenberg glottal pulses with jitter/shimmer); 2-4 rough snarl/grunt bursts with period doubling and heavy rasp, sharp intakes between
- source: fully synthesized (tools/outbreak/audio_outbreak.py)

### so_attack_0..3.wav
- processing: formant synthesis (voice(): Rosenberg glottal pulses with jitter/shimmer); lunge: intake then explosive harsh snarl, saturated, growl/fry decay
- source: fully synthesized (tools/outbreak/audio_outbreak.py)

### so_death_0..3.wav
- processing: formant synthesis (voice(): Rosenberg glottal pulses with jitter/shimmer); final exhale in vocal fry with a hitch, throat gurgle (Minnaert bubbles), mouth closing
- source: fully synthesized (tools/outbreak/audio_outbreak.py)

### so_wake_0..2.wav
- processing: formant synthesis (voice(): Rosenberg glottal pulses with jitter/shimmer); Sleeper rising: catching inhale with glottal stop, then a low groan with fry
- source: fully synthesized (tools/outbreak/audio_outbreak.py)

### so_batter_0..3.wav
- processing: synthesized door strike (chest/fist body thump, damped steel-door plate modes, latch rattle click train) layered with bart 'clang' (slowed 0.85x, LP 1.8 kHz), rubberduck metal_slam_01 (LP), qubodup DoorClose04 and Cough-E LockedDoorHandleJiggle (HP 400 Hz); variants 0-1 double fist hits, 2-3 single shoulder hits
- source: "Metal clang sounds" by bart, file `clangs/clang - Marker #10.wav` - https://opengameart.org/content/metal-clang-sounds - licence CC0
- source: "100 CC0 metal and wood SFX" by rubberduck, file `100-CC0-wood-metal-SFX/metal_slam_01.ogg` - https://opengameart.org/content/100-cc0-metal-and-wood-sfx - licence CC0
- source: "Door Open, Door Close Set" by qubodup, file `qubodup-DoorSet/qubodup-DoorSet/flac/qubodup-DoorClose04.flac` - https://opengameart.org/content/door-open-door-close-set - licence CC0
- source: "Door Lock Sounds" by Cough-E, file `DoorLockSounds/DoorLockSounds/LockedDoorHandleJiggle.wav` - https://opengameart.org/content/door-lock-sounds - licence CC0
- source: "Metal clang sounds" by bart, file `clangs/clang - Marker #11.wav` - https://opengameart.org/content/metal-clang-sounds - licence CC0
- source: "Metal clang sounds" by bart, file `clangs/clang - Marker #5.wav` - https://opengameart.org/content/metal-clang-sounds - licence CC0
- source: "Metal clang sounds" by bart, file `clangs/clang - Marker #7.wav` - https://opengameart.org/content/metal-clang-sounds - licence CC0

### so_bodyfall_0..2.wav
- processing: three synthesized body impacts (knees, torso, limb: low sine thumps + low-passed noise) with Kenney dropLeather, rubberduck breaking/falling hit (LP 3 kHz), Fantozzi stone scuff and Kenney cloth
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/dropLeather.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "75 CC0 breaking / falling / hit sfx" by rubberduck, file `sfx_breaking_and_falling/bfh1_hit_07.ogg` - https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx - licence CC0
- source: "Fantozzi's Footsteps (Grass/Sand & Stone)" by Fantozzi (Submitted by qubodup), file `Fantozzi-footsteps/Fantozzi-footsteps/flac/Fantozzi-StoneL1.flac` - https://opengameart.org/content/fantozzis-footsteps-grasssand-stone - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth1.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth3.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "75 CC0 breaking / falling / hit sfx" by rubberduck, file `sfx_breaking_and_falling/bfh1_hit_02.ogg` - https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx - licence CC0
- source: "Fantozzi's Footsteps (Grass/Sand & Stone)" by Fantozzi (Submitted by qubodup), file `Fantozzi-footsteps/Fantozzi-footsteps/flac/Fantozzi-StoneR2.flac` - https://opengameart.org/content/fantozzis-footsteps-grasssand-stone - licence CC0
- source: "Fantozzi's Footsteps (Grass/Sand & Stone)" by Fantozzi (Submitted by qubodup), file `Fantozzi-footsteps/Fantozzi-footsteps/flac/Fantozzi-StoneL3.flac` - https://opengameart.org/content/fantozzis-footsteps-grasssand-stone - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth2.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0

### so_knife_slash_0..2.wav
- processing: synthesized: noise through a moving log-Gaussian band (1.5 -> 5 kHz -> back), bell envelope, low air layer
- source: fully synthesized (tools/outbreak/audio_outbreak.py)

### so_knife_stab_0..3.wav
- processing: synthesized puncture tick + low thud + bubble squelch and drag friction, with rubberduck 'footstep_wet' squelch (LP 4.2 kHz)
- source: "100 CC0 SFX #2" by rubberduck, file `sfx_100_v2/sfx100v2_footstep_wet_01.ogg` - https://opengameart.org/content/100-cc0-sfx-2 - licence CC0
- source: "100 CC0 SFX #2" by rubberduck, file `sfx_100_v2/sfx100v2_footstep_wet_02.ogg` - https://opengameart.org/content/100-cc0-sfx-2 - licence CC0
- source: "100 CC0 SFX #2" by rubberduck, file `sfx_100_v2/sfx100v2_footstep_wet_03.ogg` - https://opengameart.org/content/100-cc0-sfx-2 - licence CC0

### so_takedown_0.wav, so_takedown_1.wav
- processing: Kenney cloth grab + hand slap, muffled struggle (synth infected voice through a hand: LP 650 Hz), stone scuff, knife-stab layer, fry exhale with gurgle, cloth settle
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth1.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth2.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "Fantozzi's Footsteps (Grass/Sand & Stone)" by Fantozzi (Submitted by qubodup), file `Fantozzi-footsteps/Fantozzi-footsteps/flac/Fantozzi-StoneR1.flac` - https://opengameart.org/content/fantozzis-footsteps-grasssand-stone - licence CC0
- source: "100 CC0 SFX #2" by rubberduck, file `sfx_100_v2/sfx100v2_footstep_wet_02.ogg` - https://opengameart.org/content/100-cc0-sfx-2 - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth3.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "100 CC0 SFX #2" by rubberduck, file `sfx_100_v2/sfx100v2_footstep_wet_03.ogg` - https://opengameart.org/content/100-cc0-sfx-2 - licence CC0

### so_shove_0..2.wav
- processing: Kenney cloth burst, synthesized chest impact, restrained male effort grunt (player formant voice, closed mouth)
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth1.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth2.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth4.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0

### so_player_breath_0..3.wav
- processing: formant synthesis (voice(): Rosenberg glottal pulses with jitter/shimmer, player speaker); calm-tense nose-in / mouth-out breath with a slight 9 Hz shake
- source: fully synthesized (tools/outbreak/audio_outbreak.py)

### so_player_breath_hard_0..3.wav
- processing: formant synthesis (voice(): Rosenberg glottal pulses with jitter/shimmer, player speaker); exerted mouth panting, slightly voiced exhales
- source: fully synthesized (tools/outbreak/audio_outbreak.py)

### so_throw_0.wav, so_throw_1.wav
- processing: synthesized arm swish (moving band 400 -> 1.5 kHz) + Kenney cloth4 sleeve
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth4.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0

### so_bottle_break_0..2.wav
- processing: rubberduck glass breaking + glass falling (HP 1.5 kHz) + rubberduck '100 SFX #2' glass, synthesized bottle-body pop / floor thump and scattered shard tinkles
- source: "75 CC0 breaking / falling / hit sfx" by rubberduck, file `sfx_breaking_and_falling/bfh1_glass_breaking_01.ogg` - https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx - licence CC0
- source: "75 CC0 breaking / falling / hit sfx" by rubberduck, file `sfx_breaking_and_falling/bfh1_glass_falling_02.ogg` - https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx - licence CC0
- source: "100 CC0 SFX #2" by rubberduck, file `sfx_100_v2/sfx100v2_glass_05.ogg` - https://opengameart.org/content/100-cc0-sfx-2 - licence CC0
- source: "75 CC0 breaking / falling / hit sfx" by rubberduck, file `sfx_breaking_and_falling/bfh1_glass_breaking_04.ogg` - https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx - licence CC0
- source: "75 CC0 breaking / falling / hit sfx" by rubberduck, file `sfx_breaking_and_falling/bfh1_glass_falling_04.ogg` - https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx - licence CC0
- source: "100 CC0 SFX #2" by rubberduck, file `sfx_100_v2/sfx100v2_glass_02.ogg` - https://opengameart.org/content/100-cc0-sfx-2 - licence CC0
- source: "75 CC0 breaking / falling / hit sfx" by rubberduck, file `sfx_breaking_and_falling/bfh1_glass_breaking_06.ogg` - https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx - licence CC0
- source: "75 CC0 breaking / falling / hit sfx" by rubberduck, file `sfx_breaking_and_falling/bfh1_glass_falling_01.ogg` - https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx - licence CC0
- source: "100 CC0 SFX #2" by rubberduck, file `sfx_100_v2/sfx100v2_glass_03.ogg` - https://opengameart.org/content/100-cc0-sfx-2 - licence CC0

### so_bolt_clang_0..2.wav
- processing: synthesized steel bolt bounces (free-bar modes 1 : 2.756 : 5.404 : 8.933 from 720-980 Hz, geometric bounce timing, concrete thunk per bounce, final rattle) + rubberduck metal falling (LP 7 kHz); variant 2 adds a Thimras metal step (steel grate)
- source: "75 CC0 breaking / falling / hit sfx" by rubberduck, file `sfx_breaking_and_falling/bfh1_metal_falling_02.ogg` - https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx - licence CC0
- source: "75 CC0 breaking / falling / hit sfx" by rubberduck, file `sfx_breaking_and_falling/bfh1_metal_falling_04.ogg` - https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx - licence CC0
- source: "Metal footsteps on concrete" by Thimras, file `metal_steps_48k24b/metal_steps_05.wav` - https://opengameart.org/content/metal-footsteps-on-concrete - licence CC0

### so_drip_0..5.wav
- processing: synthesized drop: impact tick + Minnaert bubble (r 1.6-4 mm, rising chirp), some with a second droplet, through a synthesized large-concrete-room IR (RT60 2.4 s), tail faded at 0.6 s
- source: fully synthesized (tools/outbreak/audio_outbreak.py)

### so_feed_loop.wav
- processing: 4 s seamless loop: 7 irregular chew/squelch events (bubbles, wet crackle, low tearing thud), rubberduck 'footstep_wet' squelches (LP 3 kHz), tearing friction, a swallow, two muffled grunts, all placed circularly; muffled nasal fry breathing track equal-power crossfaded tail-into-head
- source: "100 CC0 SFX #2" by rubberduck, file `sfx_100_v2/sfx100v2_footstep_wet_01.ogg` - https://opengameart.org/content/100-cc0-sfx-2 - licence CC0
- source: "100 CC0 SFX #2" by rubberduck, file `sfx_100_v2/sfx100v2_footstep_wet_03.ogg` - https://opengameart.org/content/100-cc0-sfx-2 - licence CC0
- source: "100 CC0 SFX #2" by rubberduck, file `sfx_100_v2/sfx100v2_footstep_wet_02.ogg` - https://opengameart.org/content/100-cc0-sfx-2 - licence CC0

### so_grab_struggle_loop.wav
- processing: 3 s seamless loop: Kenney cloth 1-4 rustles, two strained player grunts, three infected snarls (formant synth), Fantozzi stone scuffs and a cloth rub bed, all placed circularly
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth1.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth2.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth3.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth4.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "Fantozzi's Footsteps (Grass/Sand & Stone)" by Fantozzi (Submitted by qubodup), file `Fantozzi-footsteps/Fantozzi-footsteps/flac/Fantozzi-StoneL2.flac` - https://opengameart.org/content/fantozzis-footsteps-grasssand-stone - licence CC0

### so_flashlight_on.wav
- processing: '10 Clicks and Switches' click.3 + synthesized plastic switch modes (2.3/4.1/6.7 kHz), press + latch
- source: "10 Clicks and Switches" by StarNinjas, file `10_clicks_and_switches/10 Clicks and Switches/click.3.ogg` - https://opengameart.org/content/10-clicks-and-switches - licence CC0

### so_flashlight_off.wav
- processing: '10 Clicks and Switches' click.4 + synthesized plastic switch modes, single click
- source: "10 Clicks and Switches" by StarNinjas, file `10_clicks_and_switches/10 Clicks and Switches/click.4.ogg` - https://opengameart.org/content/10-clicks-and-switches - licence CC0

### so_supp_thread.wav
- processing: synthesized threading: 4 turns of thread ticks (Poisson, slowing) through steel-tube modes (2.65/4.9/7.4/9.8 kHz) + scrape noise, Kenney leather re-grips, low-level bart workshop ratchet (HP 1.5 kHz)
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/handleSmallLeather.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "68 Workshop Sounds" by bart, file `workshop/workshop/workshop - ratchet1.wav` - https://opengameart.org/content/68-workshop-sounds - licence CC0

### so_supp_seat.wav
- processing: synthesized metal seat click (1.9/3.4/5.6/8.1 kHz modes + 650 Hz body) + Kenney metalClick
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/metalClick.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0

### so_pickup_ammo.wav
- processing: Kenney handleSmallLeather (pouch), BMacZero clink2, Kenney handleCoins2 (HP 800 Hz), synthesized cartridge ticks
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/handleSmallLeather.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "Metal Impact Sounds" by BMacZero, file `clink2.wav` - https://opengameart.org/content/metal-impact-sounds - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/handleCoins2.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0

### so_pickup_item.wav
- processing: Kenney handleSmallLeather + beltHandle1 + cloth3, bart workshop clink1, small synthesized thump
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/handleSmallLeather.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/beltHandle1.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth3.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "68 Workshop Sounds" by bart, file `workshop/workshop/workshop - clink1.wav` - https://opengameart.org/content/68-workshop-sounds - licence CC0

### so_heal.wav
- processing: rubberduck paper_01 + synthesized packet tear crackle, three bandage wraps (synth friction + Kenney cloth), tape rip crackle, Kenney leather, soft pat
- source: "100 CC0 SFX" by rubberduck, file `100-CC0-SFX_0/paper_01.ogg` - https://opengameart.org/content/100-cc0-sfx - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth2.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth3.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/cloth1.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/handleSmallLeather.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0

### so_listen_in.wav
- processing: synthesized low pressure swell: low-passed noise (160 Hz) + 46 Hz tone, rising
- source: fully synthesized (tools/outbreak/audio_outbreak.py)

### so_listen_out.wav
- processing: synthesized low pressure release: low-passed noise (160 Hz) + 46 Hz tone, falling
- source: fully synthesized (tools/outbreak/audio_outbreak.py)

### so_title_hit.wav
- processing: synthesized sub impact (62 -> 33 Hz) + bart clang #10 slowed 0.55x + rubberduck metal_slam_01 slowed 0.7x + 26 inharmonic steel modes 70-3400 Hz (decays 1.2-4 s), synthesized hall IR (RT60 3.2 s), LP 6 kHz
- source: "Metal clang sounds" by bart, file `clangs/clang - Marker #10.wav` - https://opengameart.org/content/metal-clang-sounds - licence CC0
- source: "100 CC0 metal and wood SFX" by rubberduck, file `100-CC0-wood-metal-SFX/metal_slam_01.ogg` - https://opengameart.org/content/100-cc0-metal-and-wood-sfx - licence CC0

### so_amb_dead_facility.wav
- processing: 28 s stereo loop: coherent 31/46.5/62/93 Hz structural drone + sub noise (identical L/R), faint decorrelated air, clustered thermal metal ticks, two far creaks (Kenney creak1/2 slowed 0.45-0.5x) and a far structural knock (bart clang #3 slowed 0.6x, LP 700 Hz) through a synthesized stereo IR (RT60 2.8 s, coherent below 250 Hz); floor 9 dB under the long-term level, every layer circular
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/creak2.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "50 RPG sound effects" by Kenney, file `RPGsounds_Kenney/OGG/creak1.ogg` - https://opengameart.org/content/50-rpg-sound-effects - licence CC0
- source: "Metal clang sounds" by bart, file `clangs/clang - Marker #3.wav` - https://opengameart.org/content/metal-clang-sounds - licence CC0

### so_amb_pump_dark.wav
- processing: 26 s stereo loop: rubberduck loop_water_02 channel trickle (segments chained with equal-power crossfades, then tail-into-head), three drip sources at fixed positions with irregular periods (Minnaert drops), hollow tank resonance (38/114/190 Hz band noise, coherent), two distant tank knocks; synthesized pump-hall IR (RT60 3.2 s)
- source: "100 CC0 SFX #2" by rubberduck, file `sfx_100_v2/sfx100v2_loop_water_02.ogg` - https://opengameart.org/content/100-cc0-sfx-2 - licence CC0

### so_amb_distant_infected.wav
- processing: 30 s stereo loop: mostly silence over a very low coherent drone (12 dB under the long-term level); two distant groans and one moan (formant synth, LP 1.6 kHz) and a far five-hit door battering (synth door strikes, LP 700 Hz), all 85-90 % wet in a synthesized IR (RT60 3.6 s)
- source: fully synthesized (tools/outbreak/audio_outbreak.py)

