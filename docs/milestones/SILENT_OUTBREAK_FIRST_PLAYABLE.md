# SILENT OUTBREAK: first playable (concept Phases 1 and 2, with first-pass presentation)

| | |
|---|---|
| Date | 2026-12-16 to 2026-12-17 |
| Branch | `silent-outbreak-first-playable`, from `m43-quality-pass` at `e395836` (merge of PR #13, M6.0) |
| Version | 0.5.5, unchanged (no tag, no release; a number is the owner's choice) |
| Concept | [`docs/concepts/SILENT_OUTBREAK.md`](../concepts/SILENT_OUTBREAK.md), unchanged |
| Machine | Intel Arc B580 (driver 32.0.101.9175, Vulkan 1.4.359), Windows 11 Pro, Godot 4.7.2 official |
| Owner direction | Develop SILENT OUTBREAK through Phases 1 and 2 with enough presentation to judge it as a game; keep DEADBAND fully working and selectable; do not start NIGHT SHIFT |

## 1. Summary

SILENT OUTBREAK is selectable in the main menu next to Operation DEADBAND and
plays the **Six-Room Slice** of the concept (§18) from awakening in the sealed
security office to boarding Freight Lift 2:

1. **Awakening** (Security Office 9-B): sealed by the lockdown, something
   batters D2. It calms if the player is quiet and starts again if not.
2. **First contact** (Pump Station 2): an infected feeds near the door, back
   turned; a wanderer drifts between the pumps and the stair.
3. **The last stand** (the north gallery): a barricade, a carpet of brass, a
   wrecked carbine, the response-team member against the wall, bodies, two of
   them only sleeping. A note: "don't shoot. Listen."
4. **Silent advantage**: the kit bag (suppressor and rounds), fitted with a
   held action; the proving ground in Service Tunnel S-2.
5. **The facility in miniature** (Service Corridor C): the lift key on the
   duty technician, past the batterer, a wanderer, an idle one and a sleeper;
   through the tunnel or the long way through the crawlway and the dock.
6. **Extraction**: calling the lift is the loudest thing anyone does tonight.
   Every infected in reach comes; the Turbine Hall's sleepers wake and crowd
   the jammed shutter; the crawlway is a refuge; then board.

It can be completed without a shot (`--so_route`), and a scripted
play-through with real movement completes it with one suppressed shot and
two takedowns (`--so_tour`).

## 2. Shared foundations (concept §14, PR-1 to PR-6)

All land as seams with DEADBAND's behaviour as the default; DEADBAND's
definition sets none of the new fields. Details: `docs/ARCHITECTURE.md`,
"Game modes".

| Prerequisite | Delivered as |
|---|---|
| PR-1 headless CI gate | Exists since M6.0. The three SILENT OUTBREAK tests were added to the `logic` set CI runs |
| PR-2 generic run state | `Game.mode` from `MissionDef.mode`; mission-owned stages were already data |
| PR-3 kit as data, one-weapon kits | `MissionDef.kit`: weapons, start rounds, per-weapon overrides (the duty pistol's muzzle slot and carry limit), loadout, health segment, the mode's tools and HUD. Weapon switching, the restart and the HUD no longer assume two weapons |
| PR-4 roster archetypes, unit contract | `MissionSpawn.unit` and `variant`; `MissionRunner` spawns, counts, saves and restores any unit through a small contract; Teslabots unchanged |
| PR-5 dressing overlay | `MissionDef.overlay`, adopted by the level before `build()` (markers, spawn points, stations, room beds); DEADBAND content in the rooms is hidden or retexted by the mission script |
| PR-6 difficulty per mode, operation card | `Difficulty.table()` and `OUTBREAK_LEVELS` (CAUTIOUS, QUIET, DEAD SILENT); operation tabs and card text from `MissionDef`; `has_briefing` / `title_card` |
| Phase 1 extras | tier and kind on every noise (`Game.sound`, `emit_noise(..., kind, tier)`, `emit_sound`); the portal graph derived from the doors and room volumes (`OutbreakAcoustics`) |

## 3. Systems (concept Phase 2, with presentation)

| System | Where | Notes |
|---|---|---|
| Acoustics through rooms and doorways | `scripts/outbreak/acoustics.gd` | Dijkstra over 13 rooms and 17 portals per sound. Loss per open, closed, locked door, duct, wall; distance loss; the loudest path wins. Perceived position: where the sound entered the listener's room, with scatter growing with the loss. Room noise floors (pump, dock). A fading memory of noise per room |
| Movement, gunshot, impact noise | `player.gd`, `weapon.gd` | Crouched step 0.5, walk 1.9, sprint 2.9 (metal +0.4, the duct +0.6), landing, reload 1.9, shot 4.0, suppressed 2.1, a round on metal 2.7 where it lands, on concrete 1.7 |
| Hearing, imperfect knowledge | `scripts/outbreak/infected.gd` | Thresholds by state (sleeping 1.75, feeding 1.15, idle 0.5, searching 0.3, pursuing 1.4), agitation and individual sensitivity, ear defenders |
| Investigation, pursuit, searching | same | Orient (head snaps), investigate the perceived place, search around it, return to rest where it is (no walk home) |
| Dormant infected, uncertain bodies | same, `outbreak_corpse.gd` | Sleepers and corpses share bodies and poses; only a Sleeper breathes and twitches. Woken by tier 3 near, touch, the moan chain, the lift. Knife-check settles it |
| Audible local alert (moan chain) | same | Pursuit or stirred-up orientation: a ~1 s inhale (the tell), then a moan (tier 2.25 to 2.9) heard through the building; others come to the one that moaned. Closed doors stop it. Killing during the inhale ends it |
| Knife, takedowns | `scripts/outbreak/outbreak_kit.gd` | From behind and unaware, or a body on the floor: a 1.25 s takedown at tier 1. Frontal strikes stagger; a staggered one is finished |
| Defensive close range | same, `infected.gd` | Telegraphed lunge (0.5 s), grab: knife or shove breaks it; a bite per 1.35 s if not; a second infected bites a held player; a limited number may attack at once (difficulty) |
| Pistol and suppressor | `weapon.gd`, `weapon_defs.gd` | The duty pistol gets a muzzle slot in this mode only; a built pistol can; suppressed audio layer; no damage penalty (D-08) |
| Scarcity | mission data | 6 rounds at the start, 6 in the kit bag (difficulty +3 / -2); 14 infected. Bullets < Infected |
| Flashlight, LISTEN | `outbreak_kit.gd`, `outbreak_hud.gd` | A shoulder light with a spring lag, shadows and a beam pattern; it makes the player visible and is seen before the player. LISTEN: stand still, hold; the ambience ducks, obstructed voices come forward, captions at the edge |
| Distractions | `thrown_bottle.gd`, the steam valve | Bottles (tier 3 where they smash); a suppressed round on metal; the steam purge (noise and blindness in the pump hall) |
| Environmental interaction | doors, notes, terminals | Doors as valves (close one and the world goes quieter); terminals retexted for the night; notes |
| Checkpoints | mission data, `silent_outbreak_mission.gd` | The office, the last stand, the lift key; pickups, kit state, the dead and the living restored (`--so_checkpoint`) |
| Objectives, lift extraction | same | Six stages; a 50 s lift with motor, alarm, red light and facility-wide noise every 6 s |
| Perception parity | `acoustics.gd` `obstruction()` | The infected's voices reach the player through the same graph (quieter and muffled through doors) |
| Developer view | `outbreak_hud.gd`, F9 | Every infected's state, agitation and awareness; the last sound's reach per room |

## 4. Presentation

* **Darkness and emergency light.** No room has power; nine amber beacons
  mark where the eye should go; the security office's monitors and the red
  lock lamp; the lift's red alarm and white work light in the finale. Fog to
  35 %, ambient light to 25 %, saturation 0.82, contrast 1.08 against
  DEADBAND's look. Reflection probes re-captured in the dark.
* **The infected.** A procedural, skinned humanoid in the facility's workwear
  with grey, mottled skin, grime and dried stains, retroreflective tape that
  flares in the flashlight; procedural animation for every state (idle sway,
  shamble, lurching pursuit, the head snap, feeding, lying and sitting
  Sleepers and their rising, battering, lunge, grab, stagger, collapse,
  takedown). Fourteen individuals, each varied by seed.
* **Sound.** 101 new sounds (`docs/SOURCES_AUDIO_OUTBREAK.md`): a vocal
  grammar per state (breath, groan, orient catch, inhale tell, moan,
  pursuit, attack, death, waking), feeding, battering, knife, suppressor,
  bottles, player breath, and three sparse ambience beds with real silence.
  Infected voices play dry and obstructed through the graph.
* **Interface.** A minimal dot; a noise ring when the player is audible;
  ammunition only with the pistol in hand; health as four segments on change;
  the objective on change and while listening; captions while listening; a
  debrief ("You were heard 3 times: 2 by footsteps, 1 by gunfire").
* **Title card** instead of a briefing; a mode accent (bone white, ember red)
  on the operation card.

## 5. Decisions (prototype level, reversible)

| Concept decision | Taken here |
|---|---|
| D-04 player | Night-shift security officer |
| D-06 rooms | Office start, suppressor on the pump station's gallery |
| D-07 counts | 6 + 6 rounds (difficulty-adjusted), 14 infected |
| D-08 suppressor penalty | None; the impact noise is the honest cost |
| D-10 doors | Idle infected do not open doors; investigating and pursuing ones push them; stirred-up ones batter locked doors; locked doors hold |
| D-11 battery | None |
| D-12 health | Segments of 25; bandages restore 50 |
| D-13 HUD | Noise ring on; objective on change and while listening; minimal dot |
| D-15 finale | The census only: the Turbine Hall's three Sleepers are pre-placed, no spawned waves |
| D-24 keys | Shared keys with mode labels (no new actions in the bindings screen) |
| D-27 Light or Blade | Not built: the light is shoulder-mounted; knife and pistol switch on 1 / 2 |

Improvements on the concept's design: the batterer's rhythm follows its
agitation (the player hears it calm down); sight uses the beacon pools as
lit places, so standing under a beacon is a risk; the steam purge blinds the
infected as well as the robots; the noise ring ignores struggle noise so
takedowns do not read as mistakes.

## 6. Validation

### 6.1 DEADBAND protection

* Clean baseline (`e395836`, separate worktree) on the Arc B580,
  `validate.ps1 -Set regression`: **47 of 50 as expected**. The three not as
  expected are `golden-1`, `golden-2`, `golden-late-start`: the same five poses
  (dock, corridor, office, pump floor, tunnel) differ from the Intel
  reference set recorded **before** the owner-approved door-frame correction
  (`7a376c3`); `docs/WINDOWS_ARM64.md` already lists re-recording them as an
  outstanding Intel task. Not re-recorded here (a reference change is the
  owner's call). `golden-lineage` passes on this machine (14 checks).
* This branch: see 6.3.

### 6.2 SILENT OUTBREAK tests (headless, GPU-independent)

| Run | Checks | What it proves |
|---|---|---|
| `outbreak-acoustics` (`--so_acoustics`) | 22 | Appendix B graph; a shot through open doors reaches the corridor, not the Turbine Hall behind closed D3; a listener behind a closed door hears the door, not the source; the moan stops at a closed door; tier 4 shot, tier 2 suppressed, tier 2.7 metal impact at the impact point; a takedown is tier 1; live: a shot stirs the feeder and not the distant Sleepers; a bottle draws the feeder to where it smashed |
| `outbreak-route` (`--so_route`) | 12 | The objective chain to the lift with zero shots |
| `outbreak-checkpoint` (`--so_checkpoint`) | 9 | The last-stand checkpoint: stage, kit, rounds, pickups, the dead stay dead |
| `--so_tour` (not in a set: it is a scripted play-through) | 2 | Real movement through all six rooms, two takedowns, one suppressed shot, the lift, the crawlway, boarding |

### 6.3 Results on this branch

* `validate.ps1 -Set regression` on the Arc B580 (editor, commit `f48ba02`
  plus the regenerated asset notice): **50 of 53 as expected**. The three
  not as expected are the same three golden runs as on the clean baseline,
  with **identical** differences on the same five poses (mean and worst tile
  equal to the third decimal): DEADBAND renders exactly as before. Every
  DEADBAND logic run passes: fingerprint (twice), lineage, component state,
  the checkpoint-state dumps, navigation, the scripted M4 mission,
  checkpoints, doors, crawlway, mission definition and fixture, game root,
  checkpoint fidelity, telemetry; the machine runs (mouse, slow frames,
  briefing flow) pass. The three SILENT OUTBREAK runs pass.
* Exported builds from the clean commit `5f04a7f` (built with Windows
  PowerShell 5.1: the Store edition of PowerShell 7 runs in an app container
  whose AppData does not hold the export templates):
  * Release: `dist/BREACH_0.5.5_SILENT_OUTBREAK_dev/Breach.exe`, SHA-256
    `7666e83c20b1a5af01488f3c15266e26b65b2df1dc7853eb4486919d348771fd`,
    BUILD OK, tree clean, all build checks passed; started graphically
    without errors.
  * Validation: `dist_validation/Breach_validation.exe`; `--so_tour`
    completes the mission with the export; `--so_perf` below.

### 6.4 Performance (Arc B580, 1920x1080, `--so_perf`, flashlight on, infected live)

Exported validation build (what a player sees): average fps (average ms,
99th percentile ms).

| View | High | Ultra |
|---|---|---|
| Office | 214 (4.7, 5.9) | 152 (6.6, 7.8) |
| Pump station | 218 (4.6, 6.2) | 156 (6.4, 7.5) |
| Gallery | 193 (5.2, 7.0) | 143 (7.0, 8.3) |
| Tunnel | 220 (4.6, 7.8) | 159 (6.3, 7.7) |
| Corridor | 218 (4.6, 6.1) | 149 (6.7, 8.1) |
| Dock | 190 (5.3, 6.6) | 139 (7.2, 8.5) |
| Lift finale, 14 infected awake | 196 (5.1, 6.9) | 145 (6.9, 8.9) |

From the editor the same probe gave 137 to 187 fps (High) and 113 to 149
(Ultra). For comparison, DEADBAND's fixed-view probe (`--m4perf`, Ultra,
editor, units frozen): 145 to 158 fps. A first run that measured 1.5 s after
each teleport showed 40 fps in the corridor at Ultra: global illumination
rebuilding after the jump, not the scene; measured 4 s after the jump it is
139 to 149 fps.

## 7. Known limitations

* **Animation and faces.** Procedural animation reads well at a distance and
  in the dark; close up and lit the bodies are simple (no facial detail, no
  cloth simulation). The concept rates authored clips (D-18) as the largest
  single factor for Phase 5.
* **No retargeted clip library**: no external assets could be downloaded in
  this session (automated downloads were refused); everything is generated.
* **Balance is first-pass.** Thresholds, distances and counts are set by
  reasoning and tests, not by telemetry or owner sessions.
* **Doors.** Infected push doors the way the robots do; a door can stay
  open behind them. They do not close doors.
* **Navigation.** The infected use the level's navigation mesh; they cannot
  enter the crawlway (by design) and may stand at its mouth.
* **Golden references** for the Intel set still predate the door-frame
  correction (above).
* **Telemetry** records SILENT OUTBREAK attempts with the existing fields only;
  noise events are in the debrief, not in the telemetry file.

## 8. Next

Recommended: concept Phase 3 polish on this slice after owner sessions
(tune from play: hearing thresholds, the batterer, the finale's length,
how often the moan chain fires), then the Listener (Phase 4) and authored
animation (Phase 5, D-18). NIGHT SHIFT (Phase 6) is not started.
