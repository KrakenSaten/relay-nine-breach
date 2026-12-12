# M5.3 plan: player experience

Written as a design before any of it was built. **Status, 11 December
2026:** M5.3A (`docs/REPORT_M53A.md`) implemented the items below on one
branch, by the owner's instruction, together with a main menu, which this
plan had put off to M6.

| Item | State after M5.3A |
|---|---|
| 1.1 display settings | done (resolution for the window; fullscreen is native) |
| 1.2 settings always saved | done |
| 1.3 key rebinding | done (keyboard and mouse; prompts follow) |
| 1.4 audio groups | done |
| 1.5 mouse | done |
| 2.1 title-card click fires | done |
| 2.2 fire-mode label off screen | done |
| 2.3 ambience stacking | done in M5.2 stage 4 |
| 2.5 pause stops the clock | mission time only in M5.3A; see below |
| main menu ("Not in M5.3" below) | done, on the owner's instruction |
| 2.4 checkpoint restore | M5.3B: health, shields, battery, dark rooms. Doors still return closed |
| 2.5 pause stops the clock | M5.3B: done, units' timers included |
| 2.8 attachment duplication | M5.3B: confirmed and fixed |
| 3.1 camera off the physics tick | M5.3B: the view and the viewmodel are drawn between ticks; physics stays at 120 Hz; units are not interpolated |
| 3.2 step-up and mantle | M5.3B: done |
| 3.3 crosshair shows true spread | M5.3B: done |
| 3.4 pitch clamp | M5.3B: done |
| 3.7 viewmodel lighting | M5.3B: a neutral light on the viewmodel layer |
| 4.4 objective marker arrow | M5.3B: done (the distance was already shown) |
| 4.5 damage direction indicator | M5.3B: done |
| 2.6 flankers abandon the fight | M5.3C: done |
| 2.7 stale room-entry state | M5.3C: done |
| 2.9 corpses simulate forever | M5.3C: done; dormant units thinned too |
| difficulty levels, unit temperaments (not in this plan) | M5.3C, on the owner's instruction |
| everything else | open |

The `--rv_settings` check named in 1.1 was not written: the owner asked for
no new regression infrastructure. The settings were checked once by hand
with a script that is not in the repository.

M5.1 made the game stable and the tests honest. M5.2 moved the facility into
scenes and the mission into data. M5.3 is the first milestone since 0.4.5
whose purpose is what the player feels: the PC basics the game still lacks,
the defects a player meets in the first ten minutes, and the handful of
rough edges that make a good system read as a cheap one.

Sources: the 0.4.5 audit (`docs/AUDIT_0.4.5.md`, sections 3, 4 and 6), the
open items of the M5.1 and M5.2 reports, and the one manual play session
logged during M5.2 stage 2. Items marked **[audit n]** are that audit's
defect numbers; none of them has been fixed since unless stated.

## Rules for the milestone

* One behaviour change per pull request, each with a before/after capture or
  a check that fails without it.
* The M5.2 regression set stays green. Anything that changes what a
  reference records (a moved prop, a new light) re-records the scene-level
  references in the same pull request and says so.
* No new content: no missions, enemies, weapons or rooms. That is M6.
* Every item below is small enough to ship alone. The priorities are an
  order, not a bundle.

## Priority 1: what every PC player expects

| # | Item | Why | Size | Done when |
|---|---|---|---|---|
| 1.1 | Display settings: fullscreen / borderless / windowed, resolution or render scale, V-Sync, frame cap | The game is windowed only; V-Sync is off and there is no cap **[audit, table 8 item 3]** | M | Each option applies without restart, persists, and `--rv_settings` round-trips every value |
| 1.2 | Settings always saved | Leaving the settings screen with Esc loses the changes **[audit 9]** | S | Any way out of the screen persists; a check reads the file back |
| 1.3 | Key rebinding | Fixed bindings | M | Every action rebinds, conflicts are shown, defaults restore, prompts in the HUD and on stations show the bound key |
| 1.4 | Audio buses in the menu: master, effects, ambience, interface | One volume today | S | Four sliders, persisted; ambience bus covers the room beds |
| 1.5 | Mouse: sensitivity as a number, separate aim-down-sights multiplier, invert Y | Sensitivity is a bare slider | S | Values persist; `--rv_mouse` extended to the multiplier |

## Priority 2: defects a player meets

| # | Item | Why | Size | Done when |
|---|---|---|---|---|
| 2.1 | Skipping the title card must not fire the weapon | A click that skips the card is also a shot: a 42 m noise event at mission start **[audit 12]** | S | Check: click-skip leaves the shot counter at 0 |
| 2.2 | Fire-mode and attachment label on screen | It is positioned off-screen **[audit 11]** | S | Visible in the HUD capture at 1080p and 1440p |
| 2.3 | Ambience must not stack on restart | A new loop starts on every scene load **[audit 10]**; verify against stage 4's loader first | S | Check: one ambience player after three restarts |
| 2.4 | Checkpoint restore: spent shield, health, doors and dark rooms | A restart returns a spent shield and full health and resets doors and room power **[audit, low]**. Stage 2 kept this on purpose; components now have `save_state`/`load_state`, so widening is a small change | M | The checkpoint dumps gain the new fields; the 0.5.1 lineage comparison is retired for them in the same pull request |
| 2.5 | Pause must stop the clock | Wall-clock time inflates mission time and expires AI timers during pause **[audit, low]** | S | Check: 10 s paused changes neither mission time nor a pending AI timer |
| 2.6 | Flankers abandon the fight | A flanking unit drops to search after 4 s without its own sighting, and flank routes avoid sight lines **[audit 6]** | M | `--m4ai` extended: a flanker reaches its flank point and re-engages |
| 2.7 | Stale room-entry state | Units face the wrong way for up to 9 s after a state change **[audit 7]** | S | Check on the entry state after an interrupted stack-up |
| 2.8 | Attachment duplication on loadout change | Same-named nodes freed and added in one frame; needs a 30-second manual check first **[audit 8]** | S | Node count of the weapon is constant over ten loadout changes |
| 2.9 | Corpses simulate forever | Dead units keep moving and sliding at 120 Hz **[audit 15]** | S | A corpse sleeps after it settles; profiler capture before/after |
| 2.10 | Kill counter credits the player for kills that were not theirs | **[audit, low]** | S | Scripted core-overload kills are not counted |
| 2.11 | The core can be finished before any other objective | No stage guard on the capacitors; reachable only by teleport today **[audit, low]**. The runner already ignores a goal outside its stage; the stacks themselves should not take damage before the blast door opens | S | Check with a teleport |

## Priority 3: feel

These need hands on the mouse. Each starts with a short recorded baseline and
ends with the owner playing it.

| # | Item | Why | Size |
|---|---|---|---|
| 3.1 | Physics at 60 Hz with interpolation, or camera and viewmodel off the physics tick | 120 Hz physics with no interpolation: motion judders above 120 FPS **[audit, section 5]**. The largest feel item and the riskiest; AI cadence and recoil need retuning after it | L |
| 3.2 | Step-up and a small mantle | Ankle-high edges stop the player | M |
| 3.3 | Crosshair shows true spread | It shows about 56 % of it **[audit, low]** | S |
| 3.4 | Camera pitch clamp under recoil | Pitch can pass vertical **[audit, low]** | S |
| 3.5 | Stakes in the holds | Upload and lift cannot fail; health regenerates fully **[audit, sections 3 and 6]**. Smallest honest version: the upload pauses and regresses while a unit is at the console | M |
| 3.6 | Loadout only at the armory case | T opens it anywhere, which makes attachment choice free **[audit, section 6]** | S |
| 3.7 | Viewmodel lighting | The rifle turns brown or red with room light **[audit, section 6]** | S |

## Priority 4: readable interface

| # | Item | Size |
|---|---|---|
| 4.1 | Bundle the interface fonts; stop relying on Windows system fonts **[audit, section 5]** | S |
| 4.2 | Interface scale option; minimum text size 14 px at 1080p (10–11 px today) | M |
| 4.3 | Subtitles for every `Game.say` line with a background plate; message log in the pause menu | S |
| 4.4 | Objective marker: distance and an edge-of-screen arrow | S |
| 4.5 | Damage direction indicator | S |
| 4.6 | Component scripts as `@tool` where it shows authored state (terminal titles, door lamps) — a designer's experience item left open by stage 2 | S |

## Not in M5.3

New enemies, weapons, missions or rooms; music and voice; art passes; a main
menu and save games (M6 and later); gamepad support (decide after 1.3 shows
how the input layer looks).

## Order of work

1. 1.2, 2.1, 2.2, 2.3, 2.10 — an afternoon each, no dependencies.
2. 1.1, 1.4, 1.5 — the settings screen in one pass, three pull requests.
3. 2.4 — while the component state work of stage 2 is fresh.
4. 1.3 — touches every prompt.
5. 2.5 – 2.9, 2.11 — AI and simulation correctness.
6. Priority 4.
7. 3.1 last and alone, with a full regression pass and a manual session
   before and after.

## Risks

| Risk | Mitigation |
|---|---|
| 3.1 changes AI timing and every recorded behaviour test | Its own pull request, last; keep 120 Hz selectable until accepted |
| 2.4 ends part of the 0.5.1 checkpoint lineage | Planned: retire those comparisons in the same pull request, as `validation/README.md` prescribes |
| Feel items judged without playing | Priority 3 is not accepted on automated evidence alone |
| Settings work on one machine | Test 1080p, 1440p and 4K windows, and one integrated GPU if available |
