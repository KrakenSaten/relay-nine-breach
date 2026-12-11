# M5.3B report: gameplay and immersion

Branch `m53b-gameplay-immersion`, from 0.5.3 (`471e6c3`, the merge of M5.3A).
Version 0.5.4, in development. Nothing here is a release.

M5.3B is about how the game feels in the hands: how the operator moves, what
the camera and the weapon do while they move, and what the game tells the
player during a fight. The mission, the facility, the units' behaviour, the
menus and the settings of M5.3A are unchanged. Physics stays at 120 Hz and
threaded loading stays off.

Pictures: `captures/m53b/`. Numbers: `captures/m53b/play_check.txt`, written
by `tools/dev/play_check.gd` (section 5).

## 1. Movement

| | Before | Now |
|---|---|---|
| Acceleration | one rate for everything (55 m/s²) | by case: starting 46, stopping 58, turning against the motion 78, the last stretch up to sprint 30 |
| Jump | fires on every tick the key is down, only on the ground | pressed up to 0.13 s before landing or 0.1 s after leaving an edge still counts; one jump per press |
| Fall | 12 m/s² up and down, 0.68 s in the air | 15 up, 20 down: the same height (0.70 m), 0.57 s in the air |
| Sprint | dropped the moment the feet left the ground | kept through a hop or a step |
| Ledges up to 0.40 m | stopped the operator | walked up, the view following in a moment |
| Obstacles up to 1.35 m | not climbable | Jump while pushing into one climbs onto it |
| Stance and lean | linear | eased in and out |

**Step-up.** When the way is blocked by something no higher than 0.40 m with
room to stand on it, the body is raised, advanced and set down in the same
tick. The camera does not jump: it catches up over about a tenth of a
second.

**Mantle.** Jump, while moving forward into an obstacle whose top is between
0.55 and 1.35 m above the feet (0.30 m when already in the air), climbs onto
it: up first, then over the edge, 0.4 to 0.6 seconds by height. It needs a
roughly level top, room to stand or crouch there (the operator ends crouched
if only that fits) and headroom on the way. Doors, moving bodies and any
collider carrying the meta `no_mantle` are not climbed. The weapon is lowered
and cannot fire during the climb; a reload in its first phase is cancelled.
Anything lower is stepped or jumped as before.

## 2. Camera

The body still moves on physics ticks, 120 a second. Until now the view was
drawn where the last tick left it, so at any frame rate that is not a
multiple of 120 the world moved in uneven steps: at 104 frames a second most
frames show one tick of travel and some show two.

The view is now placed between the last two ticks every frame
(`Player._process`). Pitch, recoil, field of view, the stride and the weapon
in the hands also move every frame instead of every tick. Shots, sight lines
and interaction still use the true position of the tick.

Measured with the frame rate uncapped, walking at 4.2 m/s, camera travel per
frame divided by the frame's time:

| | Frames | Deviation of the camera's speed |
|---|---|---|
| Drawn at the last tick (before) | 104 a second | 1.05 m/s, 26 % of the speed; worst frame 3.2 m/s off |
| Placed between ticks (now) | 104 a second | 0.00 m/s |

Also:

* **Pitch limit.** Recoil, the flinch of a hit and recovery could carry the
  view past vertical; all three are now held to the same 88° as the mouse.
* **Recoil.** The aim rises at once, as before; the view follows within a few
  frames instead of jumping in one.
* **Landing** is a short damped dip instead of a linear ramp, scaled by the
  fall.
* **Stride and strafe.** A small bob with each step and a lean of under a
  degree into strafes, both fading through the sights. Settings, Display,
  "Camera motion" turns them off.

## 3. Weapon in the hands

* **Recoil you can see**: the muzzle climbs with a burst and settles between
  shots, and the weapon is shoved sideways and down, on springs; both are
  much smaller through the sights. Gameplay recoil and spread are unchanged.
* **Inertia**: the weapon trails the body when it starts, stops or turns
  against its motion.
* **Sights**: on the way up the weapon rolls in toward the eye and dips
  slightly, instead of sliding along a straight line.
* **Stance**: it drops and tips as the knees bend and comes back as they
  settle; landing tips the muzzle.
* **Light**: a weak neutral light that reaches only the viewmodel, from
  behind the shoulder. Under sodium or emergency-red lighting the weapon
  keeps its own colour and its edges (`viewmodel_emergency.jpg`).
* **Between ticks**: the weapon and hands are drawn between their last two
  poses, like the camera.

## 4. Feedback and corrections

| Item | Source | What changed |
|---|---|---|
| Crosshair showed 56 % of the spread | audit | the gap is the cone the next shot falls in: the field of view is horizontal, and the scale was half the height instead of half the width. It now also widens with sustained fire, as the shots do |
| Damage direction | scope | a wedge with an arrow head on a ring around the centre, sized by the hit, lasting 2.2 s; it stays on the attacker while the player turns toward it; repeated hits from one place refresh one marker |
| Empty magazine | scope | "[R] RELOAD" (the key as bound), "LOW AMMUNITION", "NO AMMUNITION" under the crosshair |
| Objective off screen | plan 4.4 | an arrow on the marker pointing the way to turn |
| Loadout doubled attachments | audit 8, confirmed | an attachment was deleted at the end of the frame but replaced at once by one of the same name; the engine renamed the new one, and the next change no longer found it by name. Attachments now leave the weapon immediately and are tracked by reference |
| A restart from a checkpoint gave full health and a spent shield back, and relit rooms | audit, plan 2.4 | the checkpoint keeps health (never below 40 on return), shields (one standing in the level counts as carried), the goggles' battery, and the rooms whose breaker panel was destroyed, with the panel |
| Units' timers ran during pause | audit, plan 2.5 | `Game.now()`: simulated seconds that advance with the physics ticks and stand still in a pause. The squad director, door rate limits, steam, the mission clock and the gunfire tail use it |

Doors still return closed after a restart; that is the documented behaviour
of the door component and was left alone.

## 5. What was checked

No full regression or acceptance suite, by instruction.

**`tools/dev/play_check.gd`** (developer tool; `-- --play_check=<folder>`)
starts the mission from the main menu and drives the real player with
scripted input on a rig of three boxes it puts on the dock floor. 20
conditions, all met on the final run:

* the rifle's mesh count is constant over ten re-applications of a loadout
  and fifteen swaps; one optic on the rail;
* 60 recoil kicks from 80° leave the pitch at 87.9°;
* the crosshair gap equals the spread cone on screen (23.8 px at 2.6° and
  90°; it was 18.3 px);
* the camera measurement of section 2;
* a 0.30 m step is walked up without a jump; a 0.70 m obstacle is not
  stepped; Jump climbs it; a wall 2.2 m above the feet is not climbed;
* two seconds of pause move neither the simulated clock nor the mission
  time, and both run again afterwards;
* after a restart from a checkpoint: health 62 returns as 62, a spent shield
  stays spent, the battery returns, the room whose breaker was cut is dark
  and its panel dead; health 9 returns as 40.

The first run of this check failed on the step-up (a body resting against a
ledge had no speed left to probe with) and that was fixed.

**Existing runs** of `tools/validate.ps1`, single, from the editor, on the
final code:

| Run | Result |
|---|---|
| `-Set quick` (stability, mouse, licences, harness self-tests) | 7 of 7 as expected |
| `gameroot`, `briefing-flow`, `m4mission`, `mission-fixture` | PASS (12, 28, 18, 16) |
| `checkpoint`, `checkpoint-ammo`, `checkpoint-extraction` | PASS (9, 4, 4) |
| `checkpoint-state-objectives`, `-relay_core`, `-extraction` | PASS (13 each) |
| `component-state`, `fingerprint-1`, `golden-1` | PASS (1, 21, 18) |
| `crawlway`, `doors`, `slowframes` | PASS (4, 1, 6); run before the last three fixes below, not repeated after them |

Three of these failed on the way and were corrected in the code, not in a
reference:

* `mouse`: the pitch limit was written as 1.5359 rad, a hair above 88°.
* `fingerprint-1` and the three `checkpoint-state` runs: a node group added
  to the breaker panels appeared in the fingerprint; the group was removed.
  At the extraction checkpoint the first version also marked every panel
  dead, because the mission's blackout darkens every room; the checkpoint
  now records the panels that were destroyed, not the rooms that are dark.
* `component-state` and `checkpoint-state`: **two differences came from
  M5.3A, which was merged without these runs.** A helper variable on the
  level appeared in the state dump, and the alarm and lift-motor loops had
  moved to the Effects bus. Both are corrected here: the variable is gone,
  and those loops are back on the bus the references record and take the
  effects volume as a gain (`Sfx.level_loop`).

## 6. Limitations and things to judge by hand

* **Feel is not measurable.** The acceleration values, the bob, the recoil
  springs and the climb timing were set by reasoning and by looking at
  pictures, not by playing. They are the first thing to judge in the build,
  and they are constants at the top of `player.gd` and `weapon.gd`.
* **Mantling opens the level.** Crates, barriers and equipment up to 1.35 m
  can now be stood on. Walls and doors are full height and rooms have
  ceilings, so no route past a sealed door was found by reading the level,
  but this was not explored by play. A collider can be excluded with the
  meta `no_mantle`.
* **Units do not interpolate.** Only the player's view is drawn between
  ticks; the Teslabots still move at 120 steps a second, which is even at
  120 frames a second and slightly uneven at other rates.
* **Doors** return closed after a restart (unchanged).
* **Timers inside the units** that count down with the tick were already
  pause-safe; the ones corrected here are those that compared wall-clock
  times.
* **No recordings.** The before-and-after evidence is pictures and numbers.
