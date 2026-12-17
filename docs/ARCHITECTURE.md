# BREACH: technical architecture

How the game is put together after the M5 foundation work (M5.1 stability,
M5.2 stages 0 to 4). The first half of this document was rewritten at the end
of M5.2 and describes the structure as it is. The second half, "Gameplay
systems", is carried over from the first vertical slice; its descriptions
still hold, but its numbers were not re-verified in M5.

Engine: Godot 4.7.2, Forward+ (Vulkan). Reference machine: Intel Arc B580,
Ryzen 7 9700X, 32 GB, Windows 11.

## The shape of it

```
MainMenu (scenes/main_menu.tscn)   the start scene: title, mission launch,
 │                                 settings, credits; a room scene behind it
 └─ changes scene to ─┐
                      ▼
GameRoot (scenes/game.tscn)
 ├─ WorldEnvironment            the look: tonemap, glow, fog, exposure
 ├─ Loading                     the loading screen; freed when ready
 ├─ Level                       a scene: rooms, components, markers
 ├─ Mission (MissionRunner)     plays a MissionDef in that level
 │   └─ Logic (MissionScript)   the mission's own set pieces
 ├─ Director                    squad coordination
 ├─ Player
 ├─ HUD, Menus
 └─ units, effect pools         created at run time
```

Services (autoloads, in this order): `Settings`, `MatLib`, `Sfx`, `Fx`,
`Game`. They hold no level and no mission.

## Layers

| Layer | Owns | May depend on | Must not know about |
|---|---|---|---|
| Services | settings, materials, sound, effects, game state and events | nothing above | levels, missions |
| Components (`scenes/components/`, `scripts/level/`) | one interactable's behaviour, signals and checkpoint state | services | the mission, other components |
| Level (`Level`, `BakedLevel`) | rooms, geometry, navigation, markers, spawn points, component instances | components, services | the mission |
| Mission (`scripts/mission/` + a definition and script beside the level) | stages, objectives, roster, waves, checkpoints | the Level contract, components' signals | coordinates, node paths inside rooms |
| Director, Teslabot (`scripts/ai/`) | squad behaviour | the Level contract (cover, doors, navigation) | the mission |
| GameRoot (`scripts/game_root.gd`) | loading a level and a mission; player, HUD, menus | everything above | any facility |

Two rules follow and are checked:

1. `scripts/mission/`, `scripts/core/` and `scripts/game_root.gd` contain no
   facility position, and `game_root.gd` names no room, door or station
   (`--rv_gameroot` reads the source).
2. Code outside `scripts/level/` reaches the level through the contract
   below, not through how its nodes are arranged.

Known exceptions, all in the interface: the briefing and tactical map
(`scripts/ui/briefing.gd`, `briefing_intel.gd`) and one HUD lookup are still
written for Substation 9-B and its mission.

## Project layout

```
project.godot                 autoloads, 120 Hz physics, layers, main scene
scenes/
  main_menu.tscn              MainMenu: the start scene
  game.tscn                   GameRoot: environment, loading screen
  levels/substation_9b/
    substation_9b.tscn        the level: 13 room instances, markers, cover,
                              spawn points, ambience
    rooms/<room>.tscn         one scene per room
    materials/                materials the scenes share
    substation_9b_mission.tres   the mission (MissionDef)
    substation_9b_mission.gd     its set pieces (MissionScript)
  components/                 17 scenes: doors, panels, breakers, console,
                              caches, capacitor stack, blast door, lamps
  test/mission_fixture/       a one-room level, a two-stage mission and a
                              checkpoint-fidelity variant; validation builds only
scripts/
  game_root.gd                GameRoot
  core/                       settings, matlib, sfx, game, legal, spring_math,
                              telemetry (opt-in, local only: docs/TELEMETRY.md)
  fx/fx.gd                    pooled effects
  level/                      level.gd (contract), baked_level.gd,
                              room_volume.gd, components/, objects/, door.gd …
  mission/                    mission_def, _stage, _trigger, _spawn, _wave,
                              _checkpoint, mission_runner, mission_script
  ai/                         teslabot, director, bot_anim
  player/                     player, weapon, weapon_defs
  ui/                         ui_kit (shared look), main_menu,
                              settings_screen, credits_screen, menus (pause,
                              loadout, end), hud, briefing, loading_screen
  test/                       the validation harness; validation builds only
tools/
  validate.ps1                runs a validation set and judges it
  build_release.ps1           exports, with build identity and licence notices
  export_audit/               what the export carries and whether it is reachable
  release/                    release metadata and repository checks, the
                              committed Godot hashes, the player README
  tests/                      unit tests of the release and audit tools
  dev/ui_shots.gd             pictures every menu screen (developer tool)
  legacy_level/               the code that built the facility before M5.2,
                              and the tool that wrote the scenes from it;
                              never exported
validation/                   reference fingerprints, captures and dumps
docs/                         reports per milestone; LEVEL_EDITING, MISSIONS,
                              DEV_JOURNAL, TELEMETRY, OWNER_DECISIONS;
                              audits/ and milestones/
.github/workflows/            CI: repository checks, headless logic tests,
                              x64 and ARM64 packages (docs/RELEASE.md)
```

## Start-up and restart

The project starts in `main_menu.tscn`. `MainMenu` shows one room scene
behind the interface (its `backdrop_scene`, with its own environment), offers
the missions in its `missions` list, and on launch stores the chosen
definition's path in `Game.selected_mission` and changes to `game.tscn`. A
validation run (`--autotest`, `--bench`) and `--skip-menu` change to
`game.tscn` at once, so the game scene is what every test starts in.

`GameRoot._ready`:

1. reads the mission definition chosen in the main menu
   (`Game.selected_mission`), else the one named by the scene
   (`mission_path`), or by `--mission=` in a validation run;
2. shows the loading screen and loads the definition's level scene (on the
   main thread; a loader-thread path with live progress exists behind
   `threaded_loading` and is off, see `docs/REPORT_M52_STAGE4.md`, 2a);
3. instantiates it, lets it adopt its nodes
   (`Level.build`), creates the mission runner (which applies a pending
   checkpoint's world state), the level's effects, navigation, the director,
   the player, HUD and menus, then the units;
4. warms the shaders up for two frames behind the loading screen;
5. opens the briefing, or resumes from the checkpoint.

If the definition or the scene is missing or of the wrong kind, the loading
screen says so; a validation run ends with exit code 3.

"Main menu" (pause, end screens, briefing) clears the checkpoint and changes
back to `main_menu.tscn`.

"Restart" and "restart from checkpoint" reload `game.tscn`. `Game.checkpoint`
survives the reload; nothing else of the run does: the root clears the
service's references to the player and director on entry and frees the
level's ambience loop on exit.

## The Level contract

`scripts/level/level.gd`, on the level root. What the rest of the game uses:

| | |
|---|---|
| `door(id)`, `doors` | hinged doors by id |
| `station(id)` | a mission object: `console`, `lockdown_panel`, `breakers/0` …, or any node tagged `station/<id>` |
| `area(id)` | a volume the mission watches |
| `marker(id)`, `has_marker`, `marker_info`, `marker_series` | named places and what they carry |
| `spawn_point(id)` | where a unit of a roster stands: position, facing, patrol |
| `player_start`, `extraction_pos` | the two places every level has |
| `nav`, `bake_nav()`, `nav_block_door(id)`, `nav_unblock…`, `rebake()` | navigation, baked at load from the static colliders |
| `build_cover_points()`, `cover_sources()` | cover for the squad AI |
| `bounds()`, `room_names()` | extents |
| `ambience_loop`, `ambience_db` | the level's overall ambience |
| `components()`, `save_components()`, `load_components()` | checkpoint state of every object that has `save_state()`/`load_state()` |

`BakedLevel` fills all of it from what the scenes hold: `RoomVolume`,
`LevelMarker`, `SpawnPoint`, `CoverSource`, `AudioBed`, `LightFixture`
nodes, and nodes tagged with `level_refs`. `docs/LEVEL_EDITING.md` is the
guide to editing a level; `scenes/components/README.md` lists the components.

Substation 9-B has 13 rooms and 12 doors (`D1` … `D11`, `D9b`).

## Missions

A mission is a `MissionDef` resource, an optional `MissionScript`, and the
`MissionRunner` that plays any definition. A mission moves by triggers:
stages complete on them, waves and checkpoints follow them. The level owns
every coordinate; a mission names places. `docs/MISSIONS.md` is the guide.

## Checkpoints

`MissionRunner.save_checkpoint` stores, in `Game.checkpoint`: the stage, the
mission's variables, which goals of the stage have fired, the stage clock and
the timer and unit-count triggers of the stage that have fired (M6.0), the
respawn transform, the player's loadout, ammunition, health, shields and
night-vision battery, the living units, the statistics, and
`Level.save_components()` (each object's own state; a door keeps its lock and,
since M6.0, where its leaf stood). On a restart the level's objects restore
themselves, the mission script puts back what belongs to no single object, and
the runner respawns the units and the player.

Deliberate recovery rules, kept: health comes back at no less than the
difficulty's `health_floor`, ammunition at no less than the mission's
`restore_min_ammo` times the difficulty's `ammo_floor`; units within 12 m of
the respawn point go back to their posts and get a moment of grace; the
operator starts with the carbine drawn. Not restored (limitations, not
defects): a unit's damage (a restored unit is whole), waves or scripted
events still queued at the save, an area hold in progress, steam in the
air. `--rv_cpfidelity` tests two restores in a row from one checkpoint.
`MissionRunner.validate()` runs when a mission loads and reports a definition
that does not fit its level (an error in development builds, a warning in
release builds). Checkpoints live in memory only.

## Validation

`scripts/test/` is a harness inside the game (`--autotest` plus a mode
flag); `tools/validate.ps1` runs sets of modes and judges each run on its
exit code **and** its verdict:

| Exit | Verdict | Meaning |
|---|---|---|
| 0 | PASS, NO_CHECKS | every condition held; or a capture-only mode |
| 1 | FAIL | a condition of the game failed |
| 2 | INVALID | the machine could not run the test fairly |
| 3 | INCOMPLETE | no verdict was reached |
| 4 | SKIPPED | the mode needs a rendering device the process does not have |

Each run is in one category: **logic** (GPU-independent; runs headless with
the dummy renderer), **rendering** (judged on rendered pictures) or
**machine** (frame times, the window, a real pointer). `-Set logic -Headless`
is the GPU-independent suite CI runs; under `--headless` a capture is never
waited for (`RenderingServer.frame_post_draw` is not emitted there): the
logic test goes on and `result.json` lists the capture as not taken. With a
renderer, a capture that does not arrive within 10 s is a failed check. The
one headless-specific measurement rule: the dummy renderer reports no
MultiMesh bounds, so the fingerprint rebuilds them from the instance buffer
there, and only there (`Fingerprint.multimesh_aabb`).

The regression set compares the loaded level with stored references: a
**fingerprint** (every collider, mesh, light, door, room, probe, marker,
the mission's roster; rounded to 1 mm), **18 fixed captures**, the **state
of every scripted node**, and **dumps of what each checkpoint restores**.
It also plays the mission by script, tests navigation, checkpoints, doors
and the crawlway, runs deliberate changes that must be caught, and checks
the mission definition, the test mission and the GameRoot.
`validation/README.md` describes the references, including why captures are
kept per graphics driver and when references may be recorded again.

An exported build is validated only if its `BUILD_INFO.json` ties it to the
commit being validated.

## Game modes (SILENT OUTBREAK)

Two operations share the platform: **Operation DEADBAND** (tactical
infiltration against the Teslabots) and **SILENT OUTBREAK** (stealth survival
horror against the infected; concept: `docs/concepts/SILENT_OUTBREAK.md`).
A mission says which rules it plays by (`MissionDef.mode`); everything the
second mode needed was added at named seams, and DEADBAND's definition sets
none of the new fields, so it runs as before.

| Seam | Where | What it does |
|---|---|---|
| Mode | `MissionDef.mode`, `Game.mode` | `"deadband"` (default) or `"outbreak"`; set by GameRoot before the level, player and HUD exist |
| Tiered sound | `Game.sound`, `Game.emit_noise(pos, radius, source, kind, tier)`, `Game.emit_sound(...)` | every noise also carries a loudness tier (0 silent .. 4 alarming) and a kind. The Teslabots still hear only `Game.noise` (radius); impacts and the infected's voices are `sound`-only |
| Operation card | `MissionDef.card_*`, `begin_label`, `has_briefing`, `title_card` | the main menu shows one tab per operation; a mission without a briefing starts behind its title card (`scripts/ui/title_card.gd`) |
| Player kit | `MissionDef.kit`, `Player.kit`, `Weapon.setup(id, player, loadout, overrides)` | which weapons (one is enough), their starting rounds, per-weapon definition overrides (the duty pistol's muzzle slot), a health segment, the mode's tools and HUD (script paths) |
| Mode tools | `Player.tools`, `weapon_blocked`, `move_locked` | a child of the player that sees input first and keeps its part of a checkpoint; holds the hands when the weapon is put away |
| Unit archetypes | `MissionSpawn.unit`, `variant`; `MissionRunner._spawn_unit`, `unit_dead` | a roster entry names its unit's script; the runner talks to such a unit through a small contract (see `MissionRunner._spawn_unit`). Teslabots are spawned exactly as before |
| Mission overlay | `MissionDef.overlay` | a scene added to the level before `build()`: its markers, spawn points, stations and room beds are adopted as the level's own. DEADBAND has none |
| Difficulty per mode | `Difficulty.table()`, `OUTBREAK_LEVELS`, `Settings.outbreak_difficulty` | `Difficulty.cur()` answers for the mode in play; DEADBAND's table is unchanged |
| HUD profile | `hud.gd` (`Game.mode` branches), the kit's own HUD | SILENT OUTBREAK hides the operator's gauges and draws its own sparse interface |
| End screen | `MissionDef.end_texts`, `Menus._end_outbreak` | a debrief from the run's noise statistics |

SILENT OUTBREAK's own code is in `scripts/outbreak/` (acoustics, the
infected, their body, the kit, pickups, bodies, HUD) and
`scenes/levels/silent_outbreak/` (the mission, its script, its overlay).
`OutbreakAcoustics` derives the room graph from the level's doors and room
volumes at load (plus a short list of passages without a door) and
propagates each sound through it; the infected learn where a sound entered
their room, never where the player is.

## Legacy

`tools/legacy_level/` holds the three builders that created Substation 9-B
in code, the tool that converted their result to scenes, and the table of
places the mission uses. `--level=procedural` loads the level built in code,
from the editor only, so it can be compared with the scenes. None of it is
exported. It stays until two further milestones have passed on the scenes
(`docs/PLAN_M52.md`, stage 5).

---

# Gameplay systems

Carried over from the vertical-slice document. Structure and intent are as
described; numbers may have drifted.

## Frame flow

* **Physics (120 Hz):** player movement and weapon logic, robot perception
  (every 0.15 s, staggered), robot decisions (every 0.35 s), steering and
  procedural animation, doors.
* **Process:** HUD, effect timers, light flicker, mission events.
* Hit detection is hitscan via `PhysicsDirectSpaceState3D.intersect_ray`.

## Collision layers

| Layer | Use |
| --- | --- |
| 1 world | walls, props, doors, shields, breakers (rays and navmesh source) |
| 2 player | player capsule (robot arcs test it) |
| 3 enemy | robot capsules (movement only) |
| 4 hitbox | robot damage zones (`Area3D`, follow animated bones) |
| 12 nav block | navigation-only blockers at sealed doors; nothing else sees them |

## Player and weapons

* Movement uses acceleration toward a wish velocity (fast, but not
  instant), with sprint, a crouch toggle (capsule resized, ceiling check),
  jump and landing dip. Lean (Q/E) rolls a pivot at chest height and is
  ray-limited so the camera cannot pass through walls.
* The camera FOV is horizontal (`KEEP_WIDTH`), default 90°. ADS narrows the
  FOV per optic and scales sensitivity to match.
* **Recoil:** each shot adds real aim pitch and a yaw impulse. Recovery
  returns only recoil the player has not already pulled down against. A
  viewmodel kick spring and rotational kick are layered on top. Spread
  combines hip/ADS base, movement, airborne and sustained fire.
* **ADS alignment:** each optic carries an `eye` empty. The weapon is placed
  at `-eye_local`, so the reticle lies exactly on the camera axis (verified
  numerically: error < 0.5 mm).
* **Attachments** (`weapon_defs.gd`) are data. Each one multiplies or
  overrides stats: damage, recoil V/H, ADS time, ADS zoom/sensitivity,
  magazine size, reload time, movement speed, noise radius (used by robot
  hearing) and muzzle flash. The loadout screen and the in-world armory apply
  them live.
* Reload is choreographed: the magazine node detaches, drops and returns.
  Ammo loads at magazine insertion, a tactical reload keeps one in the
  chamber, an empty reload adds a bolt pull, and sprinting early cancels it.

## Teslabot AI

Each `Teslabot` is a `CharacterBody3D` with a `NavigationAgent3D` and a
procedurally animated hierarchy imported from Blender (pelvis, torso, head,
shoulders, elbows, hips, knees, ankles, core, muzzle).

* **Perception:** a 116° vision cone plus a 2.2 m proximity sense, with
  ray line-of-sight to the player's head and chest. Sight range is 26 m in lit
  rooms and 9 m in dark rooms, ×0.35 if the optic is destroyed. Awareness
  builds with distance, stance and peripheral angle, and builds faster once
  the squad is alert. **Hearing** uses `Game.noise`: gunshots (42 m, or
  10.5 m suppressed), breaches (28 m), sprint steps (12 m), walking steps
  (5 m), crouching (1.5 m), doors and arcs.
* **States:** PATROL → SUSPICIOUS → INVESTIGATE → COMBAT → SEARCH, plus
  STAGGER and DEAD.
* **Director:** shares the last-known position, alerts squadmates within
  22 m (with an audible chirp) and assigns roles (one *flanker*, then a mix
  of *cover* and *assault*). It also hands out **attack tokens**: at most
  two robots can charge or fire at once, so fights stay lethal but readable.
* **Cover:** the level generates cover points around cover props, with a
  peek position past each edge. The director picks points that face the
  threat and actually block line of sight at body height. Robots crouch
  while hiding (hitboxes follow the bones), step out to peek and shoot, then
  return.
* **Attack:** a 0.6 s telegraphed charge (emitter glow, light, crackle,
  charge sound). During the charge, the aim tracks the target with lag, so
  strafing dodges shots. The hitscan arc's error grows with distance, target
  speed, arm damage and blindness. Arcs are blocked by world geometry,
  shields and other robots.
* **Doors:** robots open closed doors along their path. Locked doors stop them.

## Damage model (readable and functional)

| Zone | Multiplier | Consequence |
| --- | --- | --- |
| Head optic | 2.0× | At 70 zone HP it is **blinded**: optic goes dark and sparks, sight ×0.35, aim error up |
| Rear capacitor (core) | 2.7× | Staggers. A kill here **overloads**: area burst damages nearby robots (and the player within 3.5 m) |
| Torso | 1.0× | — |
| Emitter arm | 0.7× | At 85 zone HP: 35% slower charge, worse accuracy |
| Legs | 0.65× | At 90 zone HP: limp, about 45% slower |

Below 50% HP robots spark and smoke from damaged zones, and the eye flickers
when blinded. Heavy hit bursts or door breaches stagger them and cancel charges.

## Rendering and scalability

`Settings.apply()` maps the presets to concrete features:

| | Low | Medium | High | Ultra |
| --- | --- | --- | --- | --- |
| GI | — | — | SDFGI 16 rays | SDFGI 32 rays + SSIL |
| SSR / SSAO | — / — | — / on | on / on | on (48 steps) / high |
| Fog | depth fog | volumetric | volumetric, filtered | volumetric 64³ |
| AA / scale | FXAA, 77% FSR2 | FXAA | TAA | TAA |
| Shadow atlas | 2048 hard | 4096 | 4096 soft | 8192 soft |

A preset is a row of `Settings.PRESET_DETAIL` over six options (shadows,
ambient occlusion, global illumination, reflections, fog, anti-aliasing);
the player may set each option alone, which makes the preset "Custom". With a
preset selected the renderer receives exactly the values of the table above.

Lights use distance fade. 29 of the level's 97 lights cast shadows (counted
from the level fingerprint reference in M6.0; this line used to say "about a
dozen", audit BR-24).

## Difficulty and temperament

Two tables, both plain data:

* `Difficulty` (`scripts/core/difficulty.gd`): the three levels. A level is a
  dictionary of behaviour and forgiveness values (charge time, how long the
  aim follows, error, shooters at once, senses, reload rush, health and
  ammunition floors, cache stock). `Difficulty.cur()` is the level in play:
  `Settings.difficulty`, or OPERATOR in a validation run. Units read it when
  they are made; the director, the player and the caches read it as needed.
  Nothing in it changes a unit's health.
* `BotProfile` (`scripts/ai/bot_profile.gd`): the temperaments. A unit's is
  picked from its roster id (`BotProfile.pick`), so a mission has a fixed
  cast. `Teslabot.set_persona` applies it: multipliers on speed, charge,
  error and suppression, a preferred distance and squad job, and the colour
  and pitch it is recognised by.

The squad jobs (assault, flanker, cover, overwatch, pusher) are still the
director's; a temperament only decides when the director leaves a choice. A
job is changed through `Teslabot.set_role`, which gives a cover point back.

## Ticks and frames

The simulation runs on physics ticks, 120 a second: the player's body, the
units, weapons, doors. Two things follow from that and are handled in one
place each:

* **What the player sees is drawn between ticks.** `Player._physics_process`
  works on the true position and leaves the view rig where the tick put it;
  `Player._process` then places the rig between the last two ticks for the
  frame being drawn and moves everything that is only seen (pitch, the part
  of the recoil not yet shown, bob, roll, field of view, the weapon and hands
  between their last two poses). The next tick starts by putting the rig
  back, so shots, sight lines and interaction never use a drawn position.
  A move from outside (spawn, checkpoint, a test) is detected and not
  blended.
* **Time in the world is `Game.now()`**: seconds that advance with the ticks
  and stand still in a pause. The mission clock, the squad director, door
  rate limits and steam use it. Wall-clock time is for the interface only.

## Settings

`Settings` (`scripts/core/settings.gd`) holds every preference, applies it and
saves it:

* **Display**: window mode (windowed, borderless, exclusive fullscreen),
  window resolution, V-Sync, frame-rate limit, field of view, FPS counter.
* **Graphics**: preset, the six options, render scale (50 to 100 %, FSR 2
  below 100 %).
* **Audio**: master, effects, ambience, interface. `Sfx` builds the buses:
  `Master <- Effects <- (Weapons, the room reverbs)`, `Ambience`,
  `Interface`. The room beds of a level stay on the bus the level gives them
  and take the ambience volume as a gain (`Level._process`).
* **Data** (M6.0): the opt-in for local gameplay telemetry
  (`telemetry_enabled`, `[privacy] local_telemetry`; off by default), with
  export and deletion. `Game.telemetry` (`scripts/core/telemetry.gd`) records
  one entry per mission attempt from hooks in `MissionRunner`; it writes
  nothing unless the player turned it on, never sends anything, and cannot
  stop the game. `docs/TELEMETRY.md`.
* **Controls**: sensitivity, aiming multiplier, invert look, and the
  bindings: `ACTIONS` lists the rebindable actions, `DEFAULT_BINDS` their
  defaults; a binding is a physical key code or minus a mouse button, two per
  action. `Settings.key(action)` is the label of the first; the HUD rewrites
  prompts written with the default keys (`[F]`, `[V]`, `[HOLD F]`).

A change goes through `Settings.touch()` (apply and save) or `mark()` (save
only); the file `user://settings.cfg` is written within half a second and
when a screen closes or the game quits. A validation run is "sandboxed": it
reads and writes no file, moves no window and runs on the defaults.

The interface is built in code from `UIKit` (palette, type, buttons, list
entries, blur backdrop). `SettingsScreen` is one control used by the main
menu and by the pause menu.
