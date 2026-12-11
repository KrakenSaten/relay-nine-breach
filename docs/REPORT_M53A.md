# M5.3A report: the PC experience

Branch `m53a-pc-experience`, from the 0.5.2 baseline (`v0.5.2`, `df605ee`).
Version 0.5.3, in development. Nothing here is a release.

M5.3A is the first player-facing milestone since 0.4.5: a front end, a
settings screen a PC player expects, and the interface defects that sat next
to them. Gameplay, the facility, the artwork, the sound and Operation
DEADBAND are unchanged.

Pictures: `captures/m53a/` (fourteen, taken from the running game by
`tools/dev/ui_shots.gd`).

## 1. What a player gets

**Main menu** (`scenes/main_menu.tscn`). The game now starts here, not in the
loading screen. Behind the interface the relay core chamber of Substation 9-B
runs live: the room's own scene, its work lights turned down, the core lit
from below, dust in the air, a discharge every few seconds. Entries: DEPLOY,
SETTINGS, CREDITS, EXIT. Mouse, arrow keys or W/S, Enter, Esc.

**Mission launch.** DEPLOY opens the operations panel: Operation DEADBAND with
its situation and primary objective, BEGIN BRIEFING. The game then loads the
mission behind the loading screen and opens the briefing as before. The pause
menu, the end screens and the briefing can return to the main menu.

**Settings**, the same screen from the main menu and from pause, over a
blurred view of what is behind it, so a graphics change is seen as it is
made. Four tabs, a description of the selected option beside the list, reset
per tab.

| Tab | Options |
|---|---|
| Display | window mode (windowed, borderless, fullscreen), resolution, V-Sync, frame-rate limit (30 to 240 or unlimited), field of view, frame-rate counter |
| Graphics | quality preset, render scale with the rendered and output resolution shown, and six individual options: shadows, ambient occlusion, global illumination, reflections, volumetric fog, anti-aliasing |
| Audio | master, effects, ambience, interface |
| Controls | mouse sensitivity, aiming sensitivity, invert vertical look; 23 actions with two bindings each, keys and mouse buttons |

F11 or Alt+Enter toggles windowed and borderless anywhere.

**Key bindings.** Click a slot (or press Enter) and press the key or mouse
button. A key already in use moves to the new action and the screen says
which action lost it; an action left without a key shows UNBOUND in red.
Right-click clears a slot. Esc always pauses and cannot be given away. The
HUD, the interaction prompts and the briefing's control line show the keys as
bound.

**Saving.** Every change is applied at once and written to
`user://settings.cfg` within half a second, and again when a screen closes or
the game quits. There is no "apply" and no way to leave that loses a change.

**Pause, loadout, end screens, loading screen** restyled to match: the
briefing's type and palette, a list on the left over the blurred game.
Restart mission, main menu and quit ask first, because they end the run.

**Credits** in the main menu: who made what, and every licence notice the
build must carry.

## 2. Defects corrected

| Defect | Source | Fix |
|---|---|---|
| Leaving settings with Esc lost the changes | audit 9 | settings are saved by `Settings` on every change, not by a button |
| Fire-mode and attachment line was placed left of the screen | audit 11 | the label is positioned by its offsets from the corner |
| The click that skips the title card fired the weapon | audit 12 | a press that is already down when play starts or resumes is not a shot |
| Mission time ran while the game was paused | audit, low | the mission clock stops with the tree |
| F3 changed the counter but did not save it | found here | goes through `Settings` |
| Settings offered no fullscreen, no frame limit; V-Sync and render scale only | audit, table 8 | section 1 |
| Validation runs read the player's settings file (field of view, quality, sensitivity) | found here | a validation run uses the defaults and reads and writes nothing |
| First opening of the pause menu hitched while its backdrop shader compiled | found here | drawn once behind the loading screen |

Found by the check in section 4 and fixed before it shipped: with Interact
bound to V, a door prompt showed the breach key twice.

## 3. How it is built

* `scripts/core/settings.gd`: all values, their defaults, loading, saving,
  applying. Graphics presets are now four rows of a table over six options;
  with a preset selected the renderer is set exactly as before (same values,
  same order), which is what the capture comparison in section 4 checks.
* `scripts/core/sfx.gd`: bus layout `Master <- Effects <- (Weapons, room
  reverbs)`, `Ambience`, `Interface`. At 100 % the mix is unchanged. A
  level's room beds stay on the bus the level gives them (the level
  fingerprint records it) and take the ambience volume as a gain.
* `scripts/ui/ui_kit.gd` (`UIKit`): palette, type, buttons, list entries, the
  blur backdrop. `settings_screen.gd`, `credits_screen.gd`, `main_menu.gd`,
  `menus.gd` are built from it. The briefing is untouched apart from its
  control line and its MAIN MENU button.
* `MainMenu` hands the chosen mission to `GameRoot` through
  `Game.selected_mission`. A validation run and `--skip-menu` go straight to
  the game scene.
* Threaded level loading stays off.

## 4. What was checked

No full regression suite was run, by instruction. What was run, all from the
editor on the reference machine, on the code of this branch:

| Check | Result |
|---|---|
| `tools/validate.ps1 -Set quick` (stability, mouse, licences, harness self-tests) | 7 of 7 as expected |
| `-Set regression -Only gameroot` (start, restarts, no facility names in the root) | PASS, 12 |
| `-Only briefing-flow` (briefing, loadout, deploy, pause, review, checkpoint and mission restart, driven with real input events) | PASS, 28. One condition was added: the restart now asks for confirmation, and the test answers it |
| `-Only fingerprint-1` (the level, including its prompts and audio buses) | PASS, 21: unchanged |
| `-Only checkpoint-ammo` | PASS, 4 |
| `-Only m4mission` (Operation DEADBAND, scripted) | PASS, 18 |
| `-Only golden-1` (fixed-pose captures at the High preset against the stored references) | PASS, 18: the preset renders as before |
| One-off settings check (not in the repository): every value changed, saved by the timer alone, defaults restored in memory, file read back; conflict and reserved-key rules; input map; key labels; prompt rewriting; bus routing and volumes; windowed 1600 × 900, borderless, exclusive fullscreen and back | 19 of 19 after the prompt fix; the first run failed that one |
| `tools/dev/ui_shots.gd`: main menu, every screen, launch, briefing, deploy, HUD, pause, settings in game, loadout, end screens, back to the main menu | ran to the end without a script error; the pictures are its output |

## 5. Limitations

* **Resolution applies to the window.** In borderless and fullscreen the game
  puts out the display's own resolution; render scale lowers the 3D
  resolution. Exclusive-fullscreen display modes are not offered.
* **One display.** No monitor selection. Tested on one machine and one
  display, windowed at 1920 × 1080 and 1600 × 900 and at its native
  fullscreen; ultrawide and 4K layouts were not looked at.
* **Fonts are still Windows system fonts** (Bahnschrift, Cascadia Mono), as in
  the briefing. Bundling them is plan item 4.1.
* **Keyboard and mouse only.** No gamepad. Esc, F3 and F11 are fixed; menu
  navigation and the briefing's Enter/Space are not rebindable.
* **The loading screen does not animate** (the level loads on the main
  thread).
* **One operation** in the menu, with the briefing's own text. A mission
  list needs briefing data per mission (`docs/ROADMAP_M6.md`).
* **AI timers still run on the wall clock** during pause; only the mission
  time was corrected.
* **No full regression pass** on this branch (section 4).

## 6. Evidence that was missing

`captures/m52_stage3/` and `captures/m52_stage4/`, which the stage 3 and
stage 4 reports cite, were never in the repository: `.gitignore` lists the
evidence folders that are kept and these two were not on it. Both were still
on the development machine and are added by this branch, unchanged (161 and
147 files).
