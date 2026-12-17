# Relay Nine: BREACH

Singleplayer close-quarters tactical FPS set in the Relay Nine universe, built in
Godot 4.7.2 (Forward+). Development baseline: 0.5.2, tag `v0.5.2` (M4 mission; M5 foundation:
stability, the facility as Godot scenes, the mission as data, a generic game root).
0.5.3 added the main menu, settings and key bindings (M5.3A); 0.5.4, tag `v0.5.4`, movement,
camera, viewmodel and combat feedback (M5.3B). 0.5.5 (not tagged) added robot
temperaments, readable attacks and difficulty levels (M5.3C) and a native Windows ARM64
package; M6.0 (engineering foundation: CI, release integrity, checkpoint fidelity,
optional local telemetry) keeps that version.

## Requirements

* Windows x64, or Windows 11 on ARM (the x64 editor runs under emulation there)
* Godot 4.7.2-stable, standard build (not .NET), the x64 editor
* Git LFS (`git lfs install`) for the capture videos
* Python 3.12+: required for a Release build (`tools/build_release.ps1` runs the
  release-metadata, texture-policy, asset-notice and export-audit checks with it),
  and for the asset generators in `tools/`

## Setup

```powershell
git clone https://github.com/KrakenSaten/relay-nine-breach.git Breach
cd Breach
git lfs pull
```

Install Godot 4.7.2 in one of the places `Play_BREACH.cmd` searches. It takes the
first copy that reports version 4.7.2, in this order:

1. **Portable**: `Godot_v4.7.2-stable_win64.exe` in a `tools\godot\` folder next
   to the project folder:

   ```
   <parent>\Breach\                                   this repository
   <parent>\tools\godot\Godot_v4.7.2-stable_win64.exe
   ```

2. **PATH**: `Godot_v4.7.2-stable_win64.exe`, its `_console` variant, or `godot.exe`.
3. **winget**: `winget install GodotEngine.GodotEngine --version 4.7.2`. This needs
   no copying. winget installs Godot under
   `%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_*` and adds
   that folder to PATH (open a new terminal afterwards).

Check which Godot the launcher will use:

```powershell
.\Play_BREACH.cmd --find-godot
```

If no Godot 4.7.2 is found, it lists where it looked and any other Godot
versions it saw, and exits with code 1.

The first run imports all assets into `.godot/` (a few minutes). You can do it up front:

```powershell
$godot = .\Play_BREACH.cmd --find-godot
& $godot --headless --path . --import | Out-Host
```

## Run

```powershell
.\Play_BREACH.cmd
```

The game starts at the main menu (`scenes/main_menu.tscn`); DEPLOY opens the
operations panel, where the difficulty (RECRUIT, OPERATOR, VETERAN) is chosen
and the mission started. Force a graphics preset with `.\Play_BREACH.cmd --quality=0` (Low)
through `3` (Ultra), or set it in Settings. `--skip-menu` goes straight to the
mission. To edit, open `project.godot` in the Godot 4.7.2 editor.

Settings are kept in `user://settings.cfg`
(`%APPDATA%\Godot\app_userdata\Relay Nine- BREACH\`); delete the file to return
to the defaults.

## The level

Substation 9-B is a set of Godot scenes: `scenes/levels/substation_9b/`
(the level and its 13 rooms) and `scenes/components/` (doors, terminals,
panels, lamps and the other reusable objects). Open
`scenes/levels/substation_9b/substation_9b.tscn` in the Godot editor to see
and edit the facility. How to work with it: [docs/LEVEL_EDITING.md](docs/LEVEL_EDITING.md).

The code that originally built the level lives on under `tools/legacy_level/`
as a reference. It is not part of an export. From the editor,
`--level=procedural` builds the level with it, for comparison with the scenes.

Meshes and materials of the level's model files live in
`assets/models/meshes/` and `assets/models/materials/`. The importer writes
them (set up by `tools/glb_external_resources.gd`); they are part of the
project and are stored in Git.

## Build (Windows export)

Install the official Godot 4.7.2 export templates, then:

```powershell
powershell -ExecutionPolicy Bypass -File tools\build_release.ps1
```

This exports `dist/BREACH_<version>/Breach.exe` and writes the licence notices
that must accompany it into the same folder; it fails if any is missing. Use
this script, not the bare Godot export command, for anything that leaves your
machine. Builds in `dist/` are not stored in Git. See [docs/RELEASE.md](docs/RELEASE.md)
and [docs/LICENSING.md](docs/LICENSING.md).

`-Arch arm64` builds the separate native Windows on ARM package,
`dist/BREACH_<version>_arm64/`. See [docs/WINDOWS_ARM64.md](docs/WINDOWS_ARM64.md).

## Validate

```powershell
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set full
```

Runs the targeted checks (animation stability, forced slow frames, mouse look,
licence notices, the scripted M4 mission, and self-tests of the harness) and
exits non-zero unless every run ends as expected. Each run reports PASS, FAIL
(application), INVALID (machine too slow to judge) or INCOMPLETE; only PASS
counts. Add `-Exe <path>` to check an exported validation build.

`-Set regression` (about 20 minutes) adds the level safety net: the level
fingerprint and fixed-pose captures compared with `validation/baseline/`, runs
with a deliberate change that must be caught, the mission definition and a
test mission, the game root (restarts, the briefing flow), and the navigation,
checkpoint, door and crawlway tests. See [validation/README.md](validation/README.md).

```powershell
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set logic -Headless
```

runs the GPU-independent part of the regression set (game logic, level and
checkpoint state, navigation, the scripted mission) without a window or a GPU;
CI runs it on every pull request and every push to the default branch. Runs
that need a GPU (fixed-pose captures, frame-time and input runs) are reported
SKIPPED, never passed; a headless run is not GPU validation.

`tools\acceptance_pass.ps1 -WorkDir <new folder>` runs a whole acceptance pass
of the pushed branch from a fresh clone: import, validation export, and the
regression set on the export, from the editor and on the legacy level.

## Controls

| Action | Key |
| --- | --- |
| Move / sprint / crouch / jump | WASD / Shift / Ctrl or C / Space |
| Climb onto an obstacle (up to 1.35 m) | Space while moving into it |
| Lean | Q / E |
| Aim / fire / reload / fire mode | RMB / LMB / R / B |
| Rifle / pistol | 1 / 2 / mouse wheel |
| Interact (hold at console) | F |
| Breach (kick) door | V |
| Deploy / pick up shield | G / F |
| Night vision (battery) | N |
| Loadout / pause / FPS counter | T / Esc / F3 |
| Fullscreen | F11 or Alt+Enter |

These are the defaults. Every action except Esc, F3 and F11 can be rebound in
Settings, Controls, with a second key or mouse button per action.

### SILENT OUTBREAK

The same keys, with this mode's meanings (Operations: SILENT OUTBREAK):

| Action | Key |
| --- | --- |
| Knife / pistol | 1 / 2 / mouse wheel |
| Knife strike (knife in hand) | LMB |
| Take down from behind, check a body, break a grab with the knife | F |
| Shove (kick a door when nothing is in front) | V |
| Flashlight | N |
| Throw a bottle | G |
| LISTEN (stand still) | hold T |
| Fit the suppressor / bandage | hold B |
| Developer view of the infected (development builds) | F9 |

## Docs

* [docs/milestones/M6.0_ENGINEERING_FOUNDATION.md](docs/milestones/M6.0_ENGINEERING_FOUNDATION.md): M6.0, CI, release integrity, checkpoint fidelity, telemetry; the audit remediation matrix
* [docs/audits/2026-12-14/](docs/audits/2026-12-14/EXECUTIVE_SUMMARY.md): independent audit of 0.5.5 (historical record of commit `a52121a`)
* [docs/OWNER_DECISIONS.md](docs/OWNER_DECISIONS.md): open owner decisions (licence, rights holder, names, signing) and what they block
* [docs/TELEMETRY.md](docs/TELEMETRY.md): the optional, local-only gameplay telemetry and its privacy rules
* [docs/REPORT_M53C.md](docs/REPORT_M53C.md): M5.3C, robot AI and the combat experience
* [docs/REPORT_M53B.md](docs/REPORT_M53B.md): M5.3B, gameplay and immersion
* [docs/REPORT_M53A.md](docs/REPORT_M53A.md): M5.3A, main menu and PC settings
* [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md): open defects, debt and validation gaps at the 0.5.2 baseline

* [docs/AUDIT_0.4.5.md](docs/AUDIT_0.4.5.md): independent audit of 0.4.5
* [docs/REPORT_M51.md](docs/REPORT_M51.md): M5.1 foundation and stability; [docs/PLAN_M52.md](docs/PLAN_M52.md): scene and mission-data migration plan
* [docs/REPORT_M52_STAGE0.md](docs/REPORT_M52_STAGE0.md): M5.2 stage 0, the level fingerprint and reference captures
* [docs/REPORT_M52_STAGE1.md](docs/REPORT_M52_STAGE1.md): M5.2 stage 1, the facility as Godot scenes
* [docs/REPORT_M52_STAGE2.md](docs/REPORT_M52_STAGE2.md): M5.2 stage 2, the scenes as the source of the level; component scenes
* [docs/REPORT_M52_STAGE3.md](docs/REPORT_M52_STAGE3.md): M5.2 stage 3, the mission as data
* [docs/REPORT_M52_STAGE4.md](docs/REPORT_M52_STAGE4.md): M5.2 stage 4, the game root: generic level and mission loading
* [docs/PLAN_M53.md](docs/PLAN_M53.md): proposed next milestone, player experience; [docs/ROADMAP_M6.md](docs/ROADMAP_M6.md): content expansion roadmap
* [docs/LEVEL_EDITING.md](docs/LEVEL_EDITING.md): how to edit the level in the Godot editor
* [docs/MISSIONS.md](docs/MISSIONS.md): how a mission is written as data (definition, triggers, script)
* [docs/DEV_JOURNAL.md](docs/DEV_JOURNAL.md): state of the work in progress and where to continue
* [docs/RELEASE.md](docs/RELEASE.md), [docs/LICENSING.md](docs/LICENSING.md): build process, licence obligations, open decisions
* [docs/WINDOWS_ARM64.md](docs/WINDOWS_ARM64.md): the native Windows on ARM package, how to build it, and what was verified
* [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): how the game is put together: layers, start-up, the level contract, missions, validation
* [docs/REPORT_M4.md](docs/REPORT_M4.md), [docs/REVIEW_M43.md](docs/REVIEW_M43.md), [docs/REVIEW_M44_AMBIENCE.md](docs/REVIEW_M44_AMBIENCE.md), [docs/REVIEW_M45_BRIEFING.md](docs/REVIEW_M45_BRIEFING.md): M4 mission and 0.4.x passes
* [docs/REPORT_M3.md](docs/REPORT_M3.md): M3 animation, environment, effects, performance, v0.3.0
* [docs/REPORT_M2.md](docs/REPORT_M2.md): M2 visual overhaul, AI refinement, performance, regression results
* [docs/REPORT.md](docs/REPORT.md): M1 report
* [ASSETS.md](ASSETS.md) and `docs/SOURCES_*.md`: asset sources and licences
* `captures/`: screenshots and a gameplay clip from the running build
