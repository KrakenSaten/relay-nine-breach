# M5.3C report: robot AI and the combat experience

Branch `m53c-robot-ai`, from 0.5.4 (`v0.5.4`, `fdd10b5`, the merge of M5.3B).
Version 0.5.5, in development. Nothing here is a release.

M5.3C is about the Teslabots: who they are, how a player reads them, how they
fight together, and how hard the fight is. The model, the facility, the
mission and the menus, settings, movement and camera of M5.3A and M5.3B are
unchanged. Physics stays at 120 Hz and threaded loading stays off.

Pictures and numbers: `captures/m53c/`.

## 1. Difficulty

Three levels, chosen in the main menu's operations panel before a mission and
kept as a setting. The pause menu and the end screens show the level in play.
A level changes how the units behave and how forgiving the mission is. **It
does not change how much damage a unit takes.**

| | RECRUIT | OPERATOR | VETERAN |
|---|---|---|---|
| Charge before a shot | 0.62 s | 0.48 s | 0.40 s |
| Aim stops following for the last | 30 % | 18 % | 10 % of the charge |
| Aim error | ×1.4 | ×1.0 | ×0.72 |
| Time between a unit's shots | ×1.35 | ×1.0 | ×0.85 |
| Units charging at once | 2 | 3 | 3 |
| Least time between two charges | 0.50 s | 0.32 s | 0.24 s |
| How fast they notice | ×0.7 | ×1.0 | ×1.35 |
| How far they hear | ×0.85 | ×1.0 | ×1.2 |
| Rush a reloading operator for | never | 2.6 s | 3.4 s |
| Keep fighting an unseen target, search | shorter | as designed | half as long again |
| A free unit flanks when a squadmate is pinned | no | yes | yes |
| Overcharge rush (section 2) | no | yes | yes |
| One shooter fewer while the operator is below 35 health | yes | yes | no |
| Arc damage | 24 | 30 | 34 |
| Health returns after | 4.5 s | 6 s | 8 s without damage |
| Least health after a restart from a checkpoint | 60 | 40 | 30 |
| Least ammunition after a restart | ×1.35 | ×1.0 | ×0.8 |
| Stock of the ammunition caches | ×1.25 | ×1.0 | ×0.8 |

OPERATOR keeps every number the game had, and adds the committed charge, the
relief when badly hurt and the overcharge rush. A validation run always plays
OPERATOR.

## 2. Temperaments

Every unit is the same machine. What differs is its temperament, and a unit
shows it: its optics, its status lamps and the cone of its eye light carry
its colour, and its voice (alert, hum, servos, death) its pitch. A unit's
temperament follows from its id in the mission roster, so Operation DEADBAND
has the same cast every time: 15 line units, 7 aggressors, 4 skirmishers and
2 marksmen.

| | Colour | How it fights |
|---|---|---|
| **Line unit** | red | the behaviour the others are measured against |
| **Aggressor** | orange | closes to 5 m, shoots often and poorly, takes little notice of fire, pushes hardest on a reload, never the one left on overwatch. Nearly destroyed, some make an **overcharge rush** |
| **Marksman** | pale blue | holds back at 15 m, takes the squad's overwatch when it can see the place, charges slowly and hits, notices sooner, gets behind cover at the first fire and falls back at 60 % health |
| **Skirmisher** | yellow-green | fastest on its feet, takes the flank when the squad leaves it the choice, moves after every shot |

Posted units (they hold a point) are marksmen or line units; the units a wave
sends hunting lean toward aggressors and skirmishers.

**Overcharge rush.** An aggressor below 28 % health (about two in three of
them, decided by its id) stops shooting, overcharges its capacitor and runs
at the operator. It is announced: the capacitor whine, the alert in its
voice, a core that pulses faster and faster, sparks. It can be stopped: by
destroying it, by taking a leg (the capacitor then goes before it arrives),
or by staying out of reach for five seconds. If it arrives within 2.4 m it
is the same overload as a destroyed core. Not on RECRUIT.

## 3. Reading them

* **The charge commits.** For the last part of every charge the aim stops
  following: the charge light turns white and brightens, and the capacitor
  clicks. Moving on that cue is a dodge; moving earlier is followed. The
  pitch of the charge sound says how long this unit takes.
* **Optics say the state.** Its own colour on its round; a slow amber pulse
  while something has its attention; hard red in a fight; a quick flicker
  while it searches. Before, only the brightness changed.
* **Changes of state are heard**: a servo query on suspicion, a deeper one
  when it sets off to look, a hydraulic sigh when it loses the target and
  another when it goes back to its round. Contact snaps the head and the gun
  arm up.
* **Hits.** A knock in the unit's voice for a hit that hurts, sharper on the
  weak points. A destroyed gun arm loses the charge it was building and
  smokes; a destroyed leg makes the unit stumble, and a unit that can no
  longer run stops flanking and pushing and takes cover.
* **Destruction.** The optics stutter and fade over a second instead of
  cutting out; the wreck smokes when it has settled; an overload throws a
  shock ring.
* **Posted units look around.** Now and then one looks away from its arc
  for a few seconds. **Patrols** sometimes turn back the way they came or
  linger at a point.

## 4. Corrections

| Defect | Source | Correction |
|---|---|---|
| Flankers abandoned the fight after four seconds without seeing the target themselves, usually half way round | audit 6 | a flanker keeps its job while the squad has contact, and comes in on the target when it reaches the flank still blind |
| A stale room-entry plan left a unit facing its doorway for up to nine seconds | audit 7 | the plan is dropped when the state that made it ends |
| Cover points stayed taken when a unit's job was changed from outside (pinned, squad plan, a squadmate destroyed) | audit, "cover leaks" | one way to change job (`set_role`), which gives the cover point back |
| Wrecks moved and collided for ever, 120 times a second | audit 15 | a wreck is moved until it lies still and stops simulating altogether after its last sparks (21 s) |
| Units powered down in their bays ran a collision sweep and an animation update every tick | scope | looked at eight times a second until they start to wake |

## 5. Pacing and fairness

* The squad may have one shooter fewer while the operator is below 35 health
  (not on VETERAN): a fight that is going wrong slows down instead of ending
  in one volley.
* Checkpoints: the health floor, the least ammunition and the regeneration
  delay follow the difficulty (section 1). The existing grace after a
  restart (units near the respawn point are moved away and take a moment to
  sense) is unchanged.
* Ammunition caches hold more on RECRUIT and less on VETERAN.

## 6. What was checked

No full regression or acceptance suite, by instruction.

**`tools/dev/bot_check.gd`** (developer tool; `-- --bot_check=<folder>`)
starts the mission from the main menu and puts units in front of the
operator. 15 conditions, all met on the final run: the levels differ in
behaviour and not in health; the relief when hurt; every temperament is in
the roster and follows from the id; four colours; the flanker correction
both ways; the entry plan is dropped; cover is given back; the aim follows a
strafing target early in the charge (0.30 m) and not at all once committed;
an aggressor at 20 % health runs 9 m and overloads 2.1 m from the operator;
a wreck stops simulating after 21 s.

**Existing runs** of `tools/validate.ps1`, single, from the editor: see
section 7.

## 7. Results of the existing runs

All on the code of this branch, none failed:

| Run | Result |
|---|---|
| `-Set quick` (stability, mouse, licences, harness self-tests) | 7 of 7 as expected |
| `slowframes` (forced slow-frame combat) | PASS, 6 |
| `m4mission`, `mission-fixture` | PASS (18, 16) |
| `gameroot`, `briefing-flow` | PASS (12, 28) |
| `checkpoint`, `checkpoint-ammo`, `checkpoint-extraction` | PASS (9, 4, 4) |
| `checkpoint-state-objectives`, `-relay_core`, `-extraction` | PASS (13 each) |
| `component-state`, `fingerprint-1`, `golden-1` | PASS (1, 21, 18) |
| `navigation`, `doors`, `crawlway` | PASS (15, 1, 4) |

No reference was changed. These runs play OPERATOR, so they do not exercise
RECRUIT or VETERAN.

## 8. Limitations and things to judge by hand

* **Balance is untested by play.** Every number in sections 1 and 2 was set
  by reasoning from the existing values. Whether RECRUIT is easy enough,
  VETERAN fair, and the overcharge rush fun are for the play session. The
  tables are `scripts/core/difficulty.gd` and `scripts/ai/bot_profile.gd`.
* **One model, one weapon.** The temperaments are behaviour, colour and
  voice. There is no new unit type, attack or animation set.
* **Animation.** The reactions added are impulses on the existing procedural
  rig (head, torso, gun arm). The gait itself is unchanged.
* **Difficulty is chosen before the mission** and read when a unit is made
  and when things happen; changing the setting file during a mission has a
  mixed effect.
* **The same cast every time.** Temperaments follow the roster id; they are
  not reshuffled between runs.
* **Timers inside a mission stage** are still not stored in a checkpoint
  (`docs/KNOWN_ISSUES.md`, D6).
