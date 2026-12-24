# SILENT OUTBREAK: a stealth survival-horror game mode for RELAY NINE: BREACH

> ## STATUS 2026-12-23: FIRST PLAYABLE VERSION WRITTEN, NOT YET PLAYED
>
> The owner asked for this mode to be continued. A first mission, NIGHT SHIFT,
> now exists in code (`scenes/levels/substation_9b/night_shift_*`,
> `scripts/outbreak/`). It has been checked statically only: **nobody has run
> it, and every number in it is a first guess to be tuned in play.**
>
> The owner's rules, as built: no robots; a knife and a pistol from the start;
> a suppressor hidden in the facility; until it is found the knife is the only
> silent kill; an unsuppressed shot brings all infected in that room **and the
> rooms next to it** at the player.
>
> Where it departs from the study below:
>
> | Study | Built |
> |---|---|
> | Part of the facility | The whole map of DEADBAND except the relay core |
> | Suppressor in the adjacent room | One of three places, drawn for each run; the log in the office tells which |
> | The infected never learn where the player is | A loud noise gives the position away for 14 s (the owner's rule) |
> | Lures | Empty bottles (2026-12-24): carried, at most three, aimed and thrown with the deploy key. The infected go to where one breaks, not to the player |
> | PA system, masking by machinery, several archetypes | Not built |
> | Flashlight with a battery | Flashlight without one; it makes the player visible from further off |
>
> **2026-12-23, second mission: SURFACE (not yet played either).** The
> owner asked for an upper floor from three concept pictures. Freight Lift 2 now
> leads to a level of its own, `scenes/levels/surface_station/`: arrival hall, a
> short link, the radio room, the glazed observation gallery over the frozen sea,
> the roof with the dish, the mess and the bunk room, and the yard. Power, signal,
> the frozen dish on the roof, the yard key, then the snowcat, which needs 45 s to
> warm up. 24 infected; rooms behind a locked door take no part until it opens
> (`Horde.sealed`). DEADBAND and its level are unchanged. The end screen of NIGHT SHIFT
> offers to continue there with the ammunition, the suppressor and the health the
> player has left. In the gallery and out of doors the wind covers part of a quiet noise.
>
> **2026-12-23, the story (owner).** The player is Harald, a Norwegian research coordinator and former soldier who
> always carries a pistol in the field and sometimes a rifle or a shotgun. Relay station 9, with more than thirty
> researchers on satellite coverage, has not answered for three days, yet the relay forwards as it should and
> satellite pictures show power and a normal winter. Harald is sent to find out why they do not answer.
> Proposed by Claude, not yet confirmed: they do not answer because every call woke the infected, so the last who
> were well took the phones off and pulled the breaker; and somebody opened the main breakers by hand after Harald
> came down, which is left unexplained. The opening is `MissionDef.prologue`.
>
> The rest of this document is the original study of 2026-12-14, unchanged.

> ## ORIGINAL NOTE: CONCEPT ONLY - IMPLEMENTATION NOT AUTHORIZED
>
> SILENT OUTBREAK is a **deferred future concept**. This document is a creative, game-design and technical-feasibility study. It authorizes no implementation, sets no date and assigns no milestone number. Nothing in it is approved until the repository owner approves it. Everything marked **[PROPOSED]** is a recommendation, not part of the owner's concept, until the owner accepts it.

***Stay quiet. Stay alive. Escape.***

| | |
|---|---|
| Status | Concept for owner review. Not scheduled. |
| Date | 2026-12-14 |
| Baseline | Default branch `m43-quality-pass` at merge `8a3a6ec` (PR #11, the independent audit), version 0.5.5, Godot 4.7.2, Forward+ |
| Inputs | The independent audit (`docs/audits/2026-12-14/`), `docs/ARCHITECTURE.md`, `docs/MISSIONS.md`, `docs/ROADMAP_M6.md`, the milestone reports, and the source code at the baseline |
| Method | Source inspection and existing documentation only. No game, editor, build, test or GPU workload was run for this document. Technical statements describe the baseline commit; later commits may change them. |
| Prepared by | AI-assisted concept development (Claude Code), commissioned by the repository owner |

---

> **The arms locker (surface level).** A pump shotgun, shells, 9 mm rounds and a first-aid case stand behind thick
> glass in the arrival hall, in sight from the start. The keypad is worked key by key; the code changes each run and
> hangs on the refrigerator in the mess, which opens late in the level, so the locker is for the way out. Three wrong
> codes set off a buzzer. The shotgun ends a rush at arm's length and is louder than the pistol.

> **The heavy locker (basement, both modes).** An RN-60 machine gun stands in the dock, in sight from the start. The
> code hangs by breaker A in the switchgear hall, so in Night Shift the gun is for the way out. It is the loudest
> weapon in the game and slows the player down. It follows the player up to the surface level.

## How to read this document

| Label | Meaning |
|---|---|
| **[OWNER]** | The owner's original concept. Preserved; refined only in wording. |
| **[PROPOSED]** | A recommended extension. Not approved. |
| **[OPTIONAL]** | A future idea worth keeping. Not recommended for the first versions. |
| **[DEFERRED]** | Valuable, but sequenced after the first complete mission. |
| **[REJECTED]** | Considered and recommended against, with the reason. |
| **[DECISION]** | An open owner decision. All are collected in §17. |
| **[REF]** | An existing BREACH value, quoted as a calibration reference. It is not a proposed balance value. |

**Design content without a label is [PROPOSED].** Only what is explicitly marked [OWNER] (and listed in §2.1) is the owner's concept; everything else is a recommendation.

**No final balancing values are proposed.** Where a quantity matters, the design intent is stated in words (for example, "reaches the adjacent room through an open doorway"). Durations such as "6–10 minutes" are pacing targets that telemetry must confirm, not tuning values.

Source references (`file:line`) are at commit `8a3a6ec`.

## Contents

1. [Executive concept summary](#1-executive-concept-summary)
2. [Creative vision](#2-creative-vision)
3. [Design pillars](#3-design-pillars)
4. [Core gameplay loop](#4-core-gameplay-loop)
5. [Opening player experience](#5-opening-player-experience)
6. [Noise and stealth mechanics](#6-noise-and-stealth-mechanics)
7. [Enemy archetypes](#7-enemy-archetypes)
8. [Equipment and progression](#8-equipment-and-progression)
9. [Mission structure](#9-mission-structure)
10. [Audiovisual direction](#10-audiovisual-direction)
11. [Difficulty and replayability](#11-difficulty-and-replayability)
12. [Integration with BREACH](#12-integration-with-breach)
13. [Technical feasibility](#13-technical-feasibility)
14. [Architectural prerequisites](#14-architectural-prerequisites)
15. [Proposed implementation roadmap](#15-proposed-implementation-roadmap)
16. [Original creative contributions](#16-original-creative-contributions)
17. [Open design decisions](#17-open-design-decisions)
18. [Recommended minimum viable game mode](#18-recommended-minimum-viable-game-mode)

Appendices: [A. Source references](#appendix-a-source-references) · [B. Room graph of Substation 9-B](#appendix-b-room-graph-of-substation-9-b) · [C. Glossary](#appendix-c-glossary)

---

## 1. Executive concept summary

### The pitch

**[OWNER]** The player wakes in an isolated room of an industrial facility that is overrun by the infected instead of robots. They carry a knife, an unsuppressed pistol and a few rounds. A shot keeps you alive and tells everyone nearby where you are. In the adjacent room lies a suppressor: the moment the pistol stops being a panic button and becomes an instrument.

**[PROPOSED]** From there the player crosses Substation 9-B, the facility DEADBAND players already know, now dark and listening, to reach Freight Lift 2. Calling the lift is the loudest thing anyone does all night.

### The thesis [PROPOSED]

> **DEADBAND: machines that see. SILENT OUTBREAK: bodies that hear.**

In DEADBAND, light is the stealth currency: cutting power blinds the robots. In SILENT OUTBREAK, sound is the currency. Both modes are about one person working a failing industrial facility's systems (power, doors, machinery) to survive what lives in it.

The M6 roadmap states DEADBAND's premise as "the facility itself is the enemy". SILENT OUTBREAK's premise is that **the facility is an instrument**:

* doors are valves for sound;
* running machinery masks noise;
* the public-address system is a lure;
* the lift is a siren.

The player learns to play the building.

### What makes it distinct

1. **Sound travels through the building, not through the air.** Walls and doors shape what is heard, and the infected learn *where a sound came from*, never where the player is (§6.3).
2. **There is no telepathy.** The infected alert one another audibly, one hop at a time, and the player can hear the alarm spread, and stop it (§6.8).
3. **Noise has lasting consequences.** Machinery masks it, the facility's own PA system creates it, and the infected drift toward places where it was made (§6.4, §6.9, §9.3).
4. **The finale is loud on purpose.** The quiet hours are an investment that pays off when the player must make the one noise they cannot avoid (§9.4).

### Recommended first step

A **gray-box prototype** on six rooms of Substation 9-B (§15, Phase 2):

* Security Office → Pump Station 2 → Service Tunnel → Service Corridor → Loading Dock, or from Pump Station 2 through the Crawlway straight to the Loading Dock;
* one infected archetype with a dormant ("Sleeper") state;
* the knife, the pistol and the suppressor;
* a loud lift finale.

If the loop is not tense with stand-in bodies and placeholder sound, art will not rescue it. The **minimum viable mode** (§18) is the same six rooms with first-pass presentation.

### Prerequisites in one line

Six prerequisites (§14.2), all narrow:

* a headless CI regression net (audit P0-1);
* a generic run state, and a data-defined player kit with ammunition by type (slices of BR-03, with the matching BR-43 ammunition-restore fix);
* roster archetypes behind a small unit contract (a minimal slice of BR-09);
* a mission dressing overlay (new);
* a difficulty table per mode and an operation card read from data (adjacent to BR-03).

Phase 1 of the roadmap also adds two things only this mode uses: a tier and kind on noise events, and a portal graph derived from the level.

**Not** needed first: persistent saves (BR-08), the full Teslabot component split (BR-09), briefing-as-data, or a new level (§14).

### Independent assessment, in short

**High potential, conditional on two risks:** humanoid animation quality and perception readability.

SILENT OUTBREAK uses BREACH's strongest systems (perception, the noise bus, the power and light coherence, missions as data) and avoids several of its weakest areas (rifle-combat tuning, a second level, haze-carried presentation). It can also be the practical validation of the generalized architecture that the audit already asks for in P2: a second mission and a second enemy type that reuse the platform without editing it.

**Recommended sequencing:** after the audit's P0 gate. Whether it runs alongside or after the DEADBAND Demo Slice is an owner decision ([DECISION] D-01).

### Concept register

| Element | Status |
|---|---|
| Isolated start; knife; unsuppressed pistol; limited ammunition | **[OWNER]** |
| Shots attract many nearby infected, not all | **[OWNER]** |
| Quiet play and the knife are encouraged | **[OWNER]** |
| Suppressor and ammunition in the adjacent room; a milestone that changes options | **[OWNER]** |
| Pistol as both security and danger | **[OWNER]** |
| Five phases: Awakening, First Contact, Silent Advantage, The Facility, Extraction | **[OWNER]**, refined in §9.2 |
| Wanderer, Sleeper, Runner, Listener | **[OWNER]**, challenged and refined in §7 |
| Noise tiers, propagation through doors, imperfect position | **[PROPOSED]** core |
| Moan chain; impact noise; LISTEN; The Last Stand | **[PROPOSED]** core |
| Masking ("The Hum"); The Announcement (PA); drift; workwear senses | **[PROPOSED]** first complete mission |
| Runner as a sight hunter; barricades; survival runs; alternative exits | **[DEFERRED]** |
| Light or Blade; crossover with the robots; noise-map debrief | **[OPTIONAL]** |
| Crafting, hunger, durability, bite timers, tanks, rifles | **[REJECTED]** (§16.5) |

---

## 2. Creative vision

### 2.1 The owner's concept [OWNER]

In summary, preserved without change:

* The player starts in an isolated room inside an industrial facility occupied by zombies instead of robots.
* Initial equipment: a knife, an unsuppressed pistol and limited ammunition.
* Firing the pistol attracts many nearby zombies, but not every zombie in the facility.
* The player is encouraged to stay quiet, sneak and use the knife.
* Carefully reaching an adjacent room, the player finds a pistol suppressor and more ammunition. Finding it is a meaningful milestone that fundamentally changes the player's options.
* The pistol is at first both security and danger.
* The experience emphasises silence, stealth, survival, resource scarcity, uncertainty, environmental awareness, psychological tension and meaningful decisions.

The owner's brief also sets these directions, which the document treats as [OWNER] input:

* **A suggested loop:** Observe → Plan → Sneak → Explore → Acquire resources → Survive → Escape.
* **A suggested structure** of five phases: Awakening, First Contact, Silent Advantage, The Facility, Extraction.
* **Four initial enemy ideas:** Wanderer, Sleeper, Runner and Listener. Enemy types must not differ only in speed and health.
* **A question:** should the final extraction require machinery that makes unavoidable noise?
* **A carefully designed introductory sequence** must be preserved, whatever else varies.
* **No unnecessary crafting, hunger, thirst or complicated inventory management.**
* **No drift into a conventional action shooter** as the player acquires equipment.
* **Difficulty** should mainly affect enemy behaviour, density, resources, tension and recovery, not enemy health.
* **A question:** should the mode eventually support both a handcrafted story scenario and a randomized survival scenario?

Everything below builds on these points and replaces none of them.

### 2.2 The fantasy [PROPOSED]

> You are not a soldier. You are the night-shift security officer of Substation 9-B, and you are the only quiet thing left in a building full of people who stopped being people.

Vulnerability is structural. You can remove them one at a time; you can never remove them all (§8.1, "Bullets < Infected"). Your strength is knowledge: of sound, of the building, and of them.

### 2.3 How it differs from DEADBAND

| | OPERATION DEADBAND | SILENT OUTBREAK |
|---|---|---|
| Player | Armed operator on an infiltration | Security officer surviving a night |
| Enemy | Autonomous machines: armoured, coordinated, ranged | Infected people: fragile alone, dangerous in numbers, melee |
| Enemy's main sense | Sight, scaled by light | Hearing, shaped by the building |
| Coordination | A director: shared knowledge, roles, attack tokens | None: alarm spreads audibly, one infected to the next |
| Player power | A match for any single unit; tactics win fights | Less than the facility; avoidance wins the night |
| Weapons | Carbine and pistol, 11 attachments | Knife and pistol; one attachment that matters |
| Light | Darkness hides you | Darkness hides them; your light reveals you |
| Pace | Assaults in bursts | Long quiet, short violence |
| Typical failure | Death in a firefight | A crowd you created |
| Information | Briefing, tactical map, objective marker | No briefing; found plans; your ears |
| Climax | Hold the dock | Make the noise you spent the night avoiding |

### 2.4 Player character [PROPOSED] [DECISION D-04]

**The night-shift security officer of Substation 9-B.** This one choice explains:

* the pistol (a duty sidearm) and the knife (a utility or rescue knife);
* the start: the security office is sealed under lockdown, and Substation 9-B already has a lockdown panel in that office;
* the vulnerability: not a soldier, no armour, no rifle;
* familiarity with the building, which justifies signage, keycards and a plan on the wall.

Unnamed and unvoiced, like DEADBAND's operator. That costs no voice production.

### 2.5 Fiction and tone [PROPOSED] [DECISION D-02, D-03, D-05]

* **A standalone incident at Substation 9-B.** It is not DEADBAND canon and does not constrain DEADBAND's story (D-02).
* **The cause stays unexplained in play.** Uncertainty is a pillar; explanation kills dread. Environmental hints may point toward the relay (the "sync fault" already in DEADBAND's terminals, the PA system), which leaves room for a later link to RELAY NINE without committing to one now (D-03).
* **The infected's player-facing name** (D-05). Proposal: the facility's own systems call them **"NON-RESPONSIVE PERSONNEL"**. The PA and terminals speak in calm incident language, consistent with BREACH's grid-incident interface style. Survivors' notes use their own words. The UI should not depend on the word "zombie".
* **Tone:** grounded, industrial, restrained. Dread over disgust. No scripted jump scares (§10.8). Gore as evidence, not spectacle (D-17).

### 2.6 What makes it frightening

In the order the design relies on them:

1. **Self-inflicted consequence.** The crowd at the door is there because of what you did.
2. **Uncertain bodies.** Which of the dead are only sleeping?
3. **Sounds without sources.** A door battered somewhere. A groan, answered by another further away.
4. **The exposure of the act.** A takedown takes time, and while your hands are busy you cannot do anything else.
5. **Scarcity.** The round you did not fire is the one you will need.
6. **The familiar made wrong.** DEADBAND players know this facility. Now it is dark, and the routes they know are full.
7. **The inevitable noise.** The night ends with you having to be loud.

### 2.7 What could make it boring or frustrating, and the design answer

| Risk | Design answer |
|---|---|
| Slow, tedious movement | Quiet movement is slower but not glacial. Noise, not a stamina bar, limits speed. Distances between decisions are short. |
| Waiting for patrols | Infected drift instead of walking fixed loops. Distractions let the player *make* an opening instead of waiting for one. |
| Trial-and-error deaths from unseen enemies | Every threat is audible before it is dangerous. A grab is survivable. Safe rooms are checkpoints. |
| Opaque detection ("why did it hear me?") | Discrete noise tiers; perception parity (§6.1); optional noise feedback; detection causes in the debrief. |
| Ammunition starvation and soft-locks | No objective requires a kill or a shot (§9.7). |
| Darkness that hides everything | Readable silhouettes, hi-vis reflectors, pools of emergency light, the flashlight. |
| Repetitive vocal loops | A vocal grammar per state, enough variants, and silence between sounds. |
| Drift into an action shooter as gear accumulates | Equipment adds verbs, not damage. Ammunition stays below the population. No rifle. |
| Fatigue from constant tension | Release every few minutes: safe rooms, the suppressor moment, the crawlway, the midpoint. |
| Long walks back after death | Safe-room checkpoints and a short mission. |

---

## 3. Design pillars

**[PROPOSED].** Six pillars. Each has a test question to apply to any future feature.

| # | Pillar | What it means | What it rules out | Test question |
|---|---|---|---|---|
| 1 | **Silence is a resource** | Every action spends some quiet; the player decides when to spend it. | Free actions with no acoustic cost; noise that does not matter. | *What does this cost in noise, and is that cost a choice?* |
| 2 | **The facility is an instrument** | Doors, power, machinery and the PA shape sound. Mastery is playing the building. | Stealth that ignores the environment; flat arenas. | *Does this use or change the building?* |
| 3 | **A mistake is a problem, not a sentence** | An error escalates locally and readably; recovery is always possible. | Facility-wide alarms from one act; instant deaths from unseen enemies; fail timers. | *After the worst single mistake here, what can the player still do?* |
| 4 | **Equipment adds choices, not power** | Every find opens a verb or a trade-off. | Damage upgrades, rifles, enough ammunition to clear the facility. | *What new decision does this create?* |
| 5 | **Fear from uncertainty, not shock** | Dread comes from what is half-heard and half-seen. | Scripted jump scares; unearned surprises. | *Can the player explain afterwards what caused this scare?* |
| 6 | **Readable horror** | Every threat telegraphs through sound and silhouette. Rules are consistent and learnable. | Hidden dice rolls; enemies that break their own rules. | *Could the player have known?* |

Pillars 3 and 6 carry BREACH's existing design ethic into the new mode. The audit singles out DEADBAND's telegraphed, committed charges and its "mercy" rule as mature fair-play design (audit §4.1).

---

## 4. Core gameplay loop

### 4.1 Three nested loops

The owner's suggested loop, *Observe → Plan → Sneak → Explore → Acquire resources → Survive → Escape*, is the arc of a whole run. **[PROPOSED]** Two shorter loops sit inside it:

```
STEP       (seconds)    LISTEN ──► MOVE ──► FREEZE ──► LISTEN …

ENCOUNTER  (1–3 min)    OBSERVE ──► PLAN ──► ACT ──► CONSEQUENCE ──► RECOVER
                                              │
                          avoid · distract · takedown · shoot · retreat

RUN        (20–30 min)  EXPLORE ──► ACQUIRE ──► UNLOCK ──► PREPARE ──► MAKE NOISE ──► ESCAPE
```

* **The step loop is the texture:** the player's own feet, and the silence between steps.
* **The encounter loop is where decisions live.**
* **The run loop is the owner's journey,** with two additions: UNLOCK (objectives open the facility) and PREPARE → MAKE NOISE (the finale is earned by preparation).

### 4.2 Player verbs

Noise tiers are defined in §6.2.

| Verb | Purpose | Noise tier | In BREACH today |
|---|---|---|---|
| Crouch-walk | Move near the infected | 0–1 | Yes (crouched step 1.5 m [REF]) |
| Walk | Default movement | 2 | Yes (5 m [REF]) |
| Sprint | Escape and reposition | 3 | Yes (12 m [REF]) |
| Lean, mantle | Look around corners; alternative routes | 0 / 2 | Yes |
| **LISTEN** | Hear more, make nothing | 0 | New [PROPOSED] |
| Open or close a door | Route; contain sound | 1–2 | Yes (7 m [REF]) |
| Kick a door | Fast forced entry | 4 | Yes (breach 28 m [REF]) |
| Knife takedown | Silent kill of an unaware, feeding or dormant infected | 1 | New |
| Shove | Make space; stagger | 2 | New behaviour on the existing kick input |
| Knife (frontal) | Finish a staggered infected | 2 | New |
| Shoot | Kill or stagger at range | 4 unsuppressed; 2 suppressed, plus the impact | Yes (pistol) |
| Throw | Make a noise at a chosen point | 3, where it lands | New |
| Flashlight | See, and be seen | visual only | New (DEADBAND has night vision) |
| Heal | Recover a wound | 2 | New |
| Use machinery | Power, steam, alarms, PA | 2–4 | Partly (breakers, steam valve, lift panel) |
| Stand still in darkness | Avoid being seen | 0 | Follows from motion-based sight (§6.5) |

### 4.3 The pistol: security and danger [OWNER], expanded [PROPOSED]

**Before the suppressor,** the pistol should be:

* **genuinely able to solve the immediate problem:** a well-placed shot kills; at point-blank range it ends a grab;
* **genuinely expensive afterwards:** the shot is Tier 4, every awake infected in reach starts converging over the following tens of seconds, and the area stays agitated for minutes.

The player is never forbidden from shooting; they are made to own the consequence. That is what makes the pistol both security and danger: **it always works now, and it always costs later.**

**After the suppressor,** the report is Tier 2 at the shooter, but the bullet makes its own noise where it lands, especially on metal (§16, idea 4). The pistol becomes a precision instrument. It removes one key threat, shoots out a breaker quietly, or throws a sound across a room. It is not a crowd weapon.

### 4.4 Mistake → problem → recovery

```
MISTAKE (a loud act)
 └► heard by infected in reach (bounded by distance, doors, walls and masking)
     └► they ORIENT, then INVESTIGATE where the sound *entered their room*
         └► some vocalise; the moan chain spreads one hop at a time; closed doors stop it
             └► a local crowd forms around the noise, over time
                 └► RECOVERY: break contact (darkness and stillness), close a door,
                    take the crawlway, distract them elsewhere, fall back to a safe room,
                    or wait for the agitation to fade
```

**[PROPOSED] Rules that keep a mistake recoverable:**

1. **Bounded reach.** The loudest thing the player can do reaches a bounded set of rooms. Only scripted facility-wide events, such as the lift, reach everyone.
2. **Arrival over time.** The infected walk. Closed doors must be pushed or battered open. The player gets a reaction window that grows with distance.
3. **A finite census.** The population is placed, not spawned, so every kill reduces danger permanently (exceptions for the finale: D-15).
4. **Imperfect knowledge.** The infected go to where the sound came from, not to where the player is now.
5. **Calm-down.** Agitation decays; the facility settles if the player is quiet.
6. **An attack limit.** Only a few infected can be in an attack at once; the rest crowd. This is the counterpart of DEADBAND's attack tokens and mercy rule (`director.gd:215-243`).
7. **Survivable contact.** A grab is a struggle, not an execution (§7.9).

### 4.5 Central and optional mechanics

| Central: the mode fails without these | Optional: valuable but removable |
|---|---|
| Noise tiers and propagation through doors | LISTEN (strongly recommended) |
| Infected hearing with an imperfect position | Masking by machinery ("The Hum") |
| Knife takedown | The Announcement (PA) |
| The pistol-to-suppressor transformation, with impact noise | Noise memory and drift |
| Scarcity ("Bullets < Infected") | Throwables (recommended for the first mission) |
| Uncertain bodies (the Sleeper state) | The Listener (recommended for the first mission) |
| Doors as acoustic valves and barriers | Keycards, evacuation plan, crowbar |
| A loud extraction | Seeded runs, challenges |
| Safe rooms as checkpoints | Light or Blade |

---

## 5. Opening player experience

### 5.1 Where it happens [PROPOSED] [DECISION D-06]

Substation 9-B's rooms and doors form this graph. It is derived from the door positions and room bounds in the room scenes; see Appendix B.

```mermaid
graph LR
  office["Security Office 9-B"]
  corridor["Service Corridor C"]
  pump["Pump Station 2"]
  tunnel["Service Tunnel S-2"]
  crawl["Crawlway (no units)"]
  dock["Loading Dock / Freight Lift 2"]
  hall["Turbine Hall"]
  servers["Data Centre"]
  control["Relay Control"]
  switchgear["Switchgear Hall"]
  ante["Antechamber"]
  core["Relay Nine Core"]
  office ---|D2| corridor
  office ---|D8| pump
  pump ---|D9b| tunnel
  tunnel ---|D9| corridor
  pump ---|duct| crawl
  crawl ---|duct| dock
  corridor ---|D1| dock
  corridor ---|D3| hall
  corridor ---|D7| servers
  hall ---|shutter, no units| dock
  hall ---|D4| servers
  hall ---|D6| control
  hall ---|D10| switchgear
  servers ---|D5| control
  control ---|D11| switchgear
  servers ---|B-9 blast door| ante
  ante --- core
```

**Recommendation: start in the Security Office 9-B and place the suppressor in the adjacent Pump Station 2.**

* The office is already DEADBAND's sealed room. Its lockdown panel exists, and a door can be locked with the reason "LOCKDOWN" (`door.gd`, `set_locked`). It fits the security-officer premise.
* It has exactly two exits: D2 to Service Corridor C (the hub) and D8 to Pump Station 2. One sealed and one usable gives a controlled first choice.
* Pump Station 2 makes a strong second room. It is dark and has two levels (the floor and a north gallery), three pump housings for cover, a water channel and the steam purge valve. It offers both a quiet way on (the crawlway to the dock, which units cannot path through: an existing, tested rule) and a normal one (D9b → Service Tunnel S-2 → the corridor).
* It is adjacent to the starting room, as the owner's concept requires.

**Alternatives considered:**

| Start | Why not |
|---|---|
| Service Tunnel S-2 | Too small to read as a room; no story reason to wake there |
| Data Centre | Three doors plus the blast door: too open for a controlled opening |
| Antechamber | Next to the core: spends the facility's most dramatic space in minute one |

### 5.2 Beat by beat

The phases and the adjacent-room suppressor are the owner's. How each beat is staged (rooms, the battering door, the terminal, the prompts, the fitting action) is proposed.

#### Beat 1, AWAKENING ([OWNER] phase; staging [PROPOSED]): Security Office 9-B

* The game opens in emergency light. D2, the door to the corridor, is locked under lockdown, its lamp red. Something on the other side batters it slowly and rhythmically.
* **Kit:** the knife, the pistol with limited rounds (counts: D-07) and a shoulder flashlight.
* **The battering is systemic, not scripted.** An agitated infected in the corridor batters a locked door and cannot get in.
  * If the player stays quiet, the battering slows and stops as it calms down.
  * If the player is loud, it intensifies, and others join.
  * **Lessons:** they hear; quiet calms them; locked doors hold. There is no tutorial text.
* **The desk terminal** (an existing component, with new text): the officer's last log entries, hinting that the response team went in through the pump station.
* **Optional discovery:** the evacuation plan on the wall, which unlocks a map view (§8.2, D-14).
* **D8, the door to the pump station, is closed and unlocked.** The first prompt is to LISTEN at the door: dripping water, a wet rhythmic sound close by (feeding), distant groans.

#### Beat 2, FIRST CONTACT ([OWNER] phase; staging [PROPOSED]): Pump Station 2, lower floor

* One infected kneels, feeding, near the door, its back turned, in a beacon's light. Feeding infected hear less.
* **Every answer is valid:**
  * a takedown (a context prompt the first time only);
  * sneaking past behind the pump housings;
  * throwing something to move it, if the player has found something;
  * shooting it.
* **If the player shoots,** it dies. The shot carries through D9b and the tunnel toward the corridor, and the door-batterer and its neighbours start coming. They arrive over tens of seconds, not instantly. The player can retreat to the office, close D8, wait for the station to settle, and continue, now with agitated infected in the station.
* **The pistol worked, and it cost something.** The lesson is learned through consequence, and the player is still alive.

#### Beat 3, THE LAST STAND [PROPOSED]: the north gallery

* Up the stair is the last stand of a response-team member:
  * a barricade of crates;
  * a carpet of spent brass;
  * a wrecked carbine, bent and empty. This also explains why the player gets no rifle.
  * Around it lie many bodies, on the stair and on the gallery.
* **Some of the bodies are Sleepers** (§7.4). The close-range cues, when the player is quiet, are breathing and a twitch in the flashlight beam. The player chooses a way through:
  * step carefully between the bodies;
  * knife-check the suspicious ones;
  * or climb across the pump housings (mantle) and avoid the stair.
* **The scene says it without words:** he was better armed than you, he was loud, and they kept coming. At most one line of text (a note). The room tells the opening's lesson.

#### Beat 4, SILENT ADVANTAGE ([OWNER] phase; staging [PROPOSED])

* His kit bag holds a pistol suppressor and ammunition.
* **Fitting it is a deliberate hold action** of a couple of seconds. The player chooses when to fit it; it can never be done while being pursued. It is the only item with a dedicated presentation moment (§5.3).
* **The proving ground [PROPOSED].** Straight afterwards comes a situation where the suppressor is elegant:
  * **In the first complete mission:** a Listener stands at the far end of Service Tunnel S-2, between the player and the corridor (§7.5). Remove it with a suppressed headshot, sneak past it, or lure it.
  * **In the minimum viable mode** (no Listener): a lone infected under a beacon, at range, in the tunnel.
* Then the facility opens.

**Time budget:** Beats 1–4 should take a careful first-time player about 6–10 minutes (a target to measure).

### 5.3 The suppressor moment

* **Problem before solution.** By now the player has felt the fear of shooting (the battering, the last stand).
* **Diegetic.** It is found on a body, with a story.
* **Tactile.** A fitting action with its own foley (thread, seat), and the can stays visible on the pistol from then on.
* **Audible.** The first suppressed shot is a revelation: a dull cough and the clatter of the slide instead of a crack that fills the room. Suppressed-pistol recordings already exist in the repository (`assets/audio/pistol_shot_suppressed_0..2.wav`, with documented sources), although no pistol suppressor is wired up today (§13.4).
* **Honest.** It is quiet, not silent. The impact still rings where the round lands, especially on metal.
* **Not a reward screen.** At most a one-line mono kicker in the HUD's existing style ("SUPPRESSOR FITTED").

### 5.4 Teaching without tutorials

| Lesson | Taught by |
|---|---|
| They hear | The battering on D2 responds to the player's noise |
| Quiet calms them | The battering stops |
| Locked doors hold | D2 |
| Listen before opening | The LISTEN prompt at D8 |
| Feeding means distracted; from behind means takedown | The first infected |
| Shooting brings more | The consequence, if the player shoots; and the last stand, if not |
| Bodies may be sleeping | The gallery |
| The suppressor changes everything | The proving ground |

Context prompts appear once, the first time they are relevant, and can be switched off.

---

## 6. Noise and stealth mechanics

### 6.1 Principles [PROPOSED]

1. **Sound is information, for both sides.**
2. **The building shapes sound.** Walls and doors matter.
3. **No perfect knowledge.** The infected learn where a sound came from, never where the player is.
4. **Perception parity.** The same model decides what the infected hear *and* how the player hears them. If you can hear them clearly through a door, they can hear you through it too.
5. **Predictable rules, unpredictable situations.**

### 6.2 Noise tiers [PROPOSED]

Five tiers of **emitted loudness**, not radii.

| Tier | Name | Examples | Intended reach, before masking | BREACH today [REF] |
|---|---|---|---|---|
| 0 | Silent | Standing still; LISTEN; slow crouch on concrete | None | Crouched step 1.5 m |
| 1 | Soft | Crouch-walking; a clean takedown; picking something up; opening a door slowly | A few metres, same room | Crate rummage 5 m |
| 2 | Audible | Walking; reloading; a suppressed report; a door at normal speed; a body falling; healing; a shove | The room, and faintly an adjacent room through an open doorway | Walk 5 m; door 7 m; reload 8 m; a suppressed pistol would be 8 m (32 × 0.25) |
| 3 | Loud | Sprinting; landing from a height; a round striking metal; a throwable landing; a grab struggle; an infected battering a door; switching a room's breaker panel; the steam purge; an infected's moan | The room, and adjacent rooms through open doorways; muffled through closed doors | Sprint 12 m; landing 9 m; room breaker panel 6 m switched, 14 m shot; steam 14 m |
| 4 | Alarming | An unsuppressed shot; kicking a door; a Listener's scream; an alarm; a PA announcement; closing a main breaker; the lift | Several rooms, reduced but not stopped by closed doors | Pistol 32 m; breach 28 m; main breaker 24 m; lift 40 m |

**Surfaces modify the tier.** Metal grating and stairs are louder; the existing footstep code already chooses metal or concrete from the collider's `surface` metadata (`player.gd:781-804`). The crawlway's sheet-metal duct is louder still; its footsteps already are. Water is loud.

**A kind travels with the tier:** footstep, gunshot, impact, door, machinery, infected voice, alarm or PA. Archetypes react to kinds differently. For example, the Listener screams at sharp sounds, and the infected treat another infected's moan as "follow", not "hunt" (§6.8).

### 6.3 Propagation through the facility

**BREACH today [REF].**

* Hearing is a sphere. A unit hears a noise if its straight-line distance is under the noise radius, scaled by difficulty.
* Walls and doors do not matter, and the unit learns the exact position (`teslabot.gd:445-469`).
* Noises with a radius above 20 m send it straight to INVESTIGATE at that exact point. In combat, any player noise updates its last known position exactly.
* When a unit first enters combat (it sees the player or is shot; noise alone leads only to suspicion or investigation), the squad director alerts every unit within 22 m in a straight line, instantly, with that position (`director.gd:16`, `:105-111`; `teslabot.gd:484-490`).

That suits DEADBAND's assault pacing, and DEADBAND should keep it (§12.4).

**SILENT OUTBREAK [PROPOSED]:**

* **The level is a graph** of rooms connected by portals:
  * doorways, carrying their door's state (open, closed, locked or sealed, broken);
  * open passages (the shutter, the crawlway's mouths);
  * and walls.
* **A noise loses loudness** with distance inside a room and at every portal it crosses:
  * little through an open doorway;
  * a lot through a closed door;
  * more through a locked or sealed door;
  * the most through a bare wall: only Tier 4 is heard through walls, and faintly.
* **The loudest path wins.** Each infected compares the loudness it perceives with its threshold, which depends on its state, its individual sensitivity and the noise floor of its room (§6.4).
* **The perceived position is where the sound entered the listener's room.** That is the doorway it came through, or the wall facing the source for a sound heard through a wall. A scatter is added that grows with the loss. An infected in the same room with a line of sight gets the true position.
* **The infected go to that point, then search outward** along the path the sound took. Closing a door behind you after a mistake genuinely changes what they know.
* **It is cheap.** Substation 9-B has 13 rooms and about 15 portals. One propagation from the source room per noise event costs next to nothing.
* **It needs no new level authoring.** Portals can be derived at load from the existing doors and room bounds; the Director already works out each door's two rooms this way for its room-entry plans (`director.gd:399-409`). Appendix B shows that the derivation is unambiguous for Substation 9-B. Passages without a door need a short override list.

Example: an unsuppressed shot in Pump Station 2.

```mermaid
graph LR
  shot(("SHOT<br/>Pump Station 2")) -->|"D8 closed: heavy loss"| office["Office: faint, turns toward D8"]
  shot -->|"D9b open: small loss"| tunnel["Tunnel: clear, goes to D9b"]
  tunnel -->|"D9 open: small loss"| corridor["Corridor: heard, goes to D9, then searches"]
  shot -->|"crawl duct: small loss"| dock["Dock: heard, goes to the duct mouth"]
  corridor -->|"D3 closed: heavy loss"| hall["Turbine Hall: below threshold, nothing"]
```

### 6.4 Masking: the noise floor [PROPOSED]

This is §16 idea 2, "The Hum".

* **Every room has an ambient noise floor.** It is low in dead rooms and high where machinery runs (pumps, turbines, transformers, ventilation).
* A sound is heard only above the floor of the listener's room, and a sound made in a loud room starts partly masked.
* **Power changes a room's floor:**
  * restoring it starts machinery, which raises the floor: you can move faster, but you hear less;
  * cutting it brings silence: everything carries.
* **The player's ears follow the same rule** (perception parity). In a humming turbine hall, the player hears less too.
* **It reuses** the per-room ambience beds, which are already muffled through walls (`level.gd:263`), and the existing breakers and power state.

### 6.5 Infected senses [PROPOSED]

* **Hearing** is the primary sense (§6.3).
* **Sight** is short and motion-based.
  * They see movement better than shapes. A still player in darkness is nearly invisible beyond close range; a moving player in light is seen at medium range.
  * The flashlight makes the player visible, and the beam is noticed before the player is.
  * This reuses the shape of the existing vision model (a cone, range by light, a crouch factor, awareness that builds up over time; `teslabot.gd:398-442`), with different parameters and a movement term.
* **Touch.** Brushing against an infected always alerts it, and always wakes a Sleeper.
* **No smell.** **[REJECTED]** It cannot be read or controlled by the player.

### 6.6 Behaviour states and escalation [PROPOSED]

```mermaid
stateDiagram-v2
    direction LR
    [*] --> Dormant
    [*] --> Idle
    Dormant --> Orient: disturbed
    Idle --> Orient: hears or glimpses something
    Orient --> Idle: nothing more
    Orient --> Investigate: the stimulus holds
    Investigate --> Search: arrives and finds nothing
    Investigate --> Pursue: sees the player
    Search --> Pursue: sees the player
    Search --> Idle: loses interest and stays
    Pursue --> Attack: within reach
    Attack --> Pursue: shaken off
    Pursue --> Search: loses contact
```

* **Agitation.** Each infected carries an agitation level that stimuli raise and quiet lowers. Agitated infected react to quieter sounds, move faster when investigating, search longer and vocalise more.
* **State modulates hearing:**
  * **Dormant:** very hard to rouse;
  * **Feeding:** hears less and ignores soft sounds;
  * **Idle:** baseline;
  * **Agitated:** hears more;
  * **Pursuing:** tunnel vision; it ignores other noises and follows its target.
* **Loss of interest.** After a search, an infected goes back to idle *where it is*. It does not walk home (§6.9).
* **Doors.** The infected push closed, unlocked doors open when investigating or pursuing. When agitated they batter doors they cannot get through, which is Tier 3: the player hears it, and it takes time. Locked and sealed doors hold. Whether idle infected can open doors quietly is an owner decision (D-10).
* **Competing sounds.** The loudest recent sound wins. A continuous source (a radio, a machine the player started) holds attention until it stops or is destroyed.
* **Individual sensitivity.** Each infected has its own sensitivity within its archetype's band, and some of it is visible (workwear, §7.7).

### 6.7 Reading their state

Every state change has a cue, as DEADBAND's robots already have:

* a servo query on suspicion and a hydraulic sigh when they give up (`teslabot.gd:525-542`);
* for the infected:
  * **orienting:** the head snaps round and the body stops;
  * **about to alert others:** an audible inhale;
  * **investigating:** a purposeful walk toward a doorway;
  * **about to lunge:** the arms rise.

### 6.8 The moan chain [PROPOSED]

This is §16 idea 3. **No director, no telepathy.**

* When an infected starts pursuing, or orients while agitated, it vocalises: a Tier 3 noise of kind "infected voice".
* Other infected that hear it orient toward **the one that moaned**, not toward the player.
* Each hop carries less information and less agitation. Closed doors stop it, and it dies out.
* **The readable tell.** A short, consistent inhale comes before the moan. It is the SILENT OUTBREAK counterpart of DEADBAND's telegraphed, committed charge. Kill the infected during the inhale (knife or suppressed headshot) and the chain never starts.
* **The player hears the chain spread:** a groan, an answer further away, another beyond a door. It is audio storytelling of the player's own mistake.
* For this mode only, it replaces the director's 22 m instant alert with its perfect position.

### 6.9 Facility agitation and drift [PROPOSED]

This is §16 idea 5.

* **The facility remembers noise.** Each room keeps a fading record of the noise made in it.
* **Idle infected drift.** Their wandering is biased toward rooms with recent noise, and after investigating they stay. A loud corridor at minute 5 is a crowded corridor at minute 15.
* **The soundscape carries the facility's overall agitation:** more distant groans and movement when the building is stirred up. The player hears how much trouble they are in without any HUD element.
* **Silence becomes a resource for the whole run,** not only for one encounter.

### 6.10 Feedback and readability for the player [PROPOSED]

* **LISTEN** (§16 idea 7). Hold it while standing still:
  * the player's own foley stops;
  * the ambience ducks;
  * distant and obstructed sounds come forward.

  It makes no noise and gives no visual information, apart from captions if they are on. It is a stance, not a scanner.
* **Your noise deafens you.** The player's own footsteps, breathing and gear mask distant sounds in the mix. Moving fast makes you deaf as well as loud.
* **Noise feedback.** A small ring near the crosshair pulses when the player makes Tier 2 noise or more, sized by tier, in the existing UI style. The setting is Full, Minimal or Off (default: D-13). The audit notes that there is no optional noise meter today (audit §8); this is a lighter version.
* **Captions.** Directional captions for the infected's vocal states, battering, screams and alarms. The mode is audio-critical, and there are no captions today (audit BR-17).
* **The debrief.** "You were heard 7 times: 3 by gunfire, 2 by footsteps on metal, …". Telemetry turned into teaching.
* **A developer view.** A debug overlay of propagation, thresholds and states. No AI debug overlay exists in the shipped code today (audit §7).

### 6.11 What changes, and for whom

| System | DEADBAND today | SILENT OUTBREAK | Change to DEADBAND |
|---|---|---|---|
| Noise bus `Game.noise(pos, radius, source)` (`game.gd:6`, `:92`) | Used | Used, with an optional tier and kind | None (backward compatible) |
| Robot hearing | Spherical, exact position | Not used | None |
| Infected hearing | — | Propagation through the room graph | New code, this mode only |
| Squad alert | Director, 22 m, instant | Moan chain | None |
| Player-side audio | Room beds muffled through walls; one-shots unfiltered | Obstruction through the same graph | Optional shared improvement (D-23) |
| Bullet impacts | Make no AI noise (`Fx.impact`) | Tier 2–3 by surface | Optional for DEADBAND (D-23) |

---

## 7. Enemy archetypes

### 7.1 Challenging the initial roster

The owner's four candidates are WANDERER, SLEEPER, RUNNER and LISTENER.

* **The Wanderer is the right baseline.**
* **The Sleeper works better as a state than as an archetype.** Any infected can lie dormant.
  * That puts the question "which body is sleeping?" everywhere.
  * It reuses an existing mechanism: BREACH already has dormant units that wake (`teslabot.gd:225-268`). Only the wake triggers are new: today a dormant unit ignores noise (`teslabot.gd:446`) and wakes only by script or damage.
  * It is the cheapest performance case, since a dormant unit does almost nothing.
* **The Runner, as "a faster infected", differs mostly in speed**, which the owner's own brief warns against. It earns a place if it hunts **by sight**, as the inverse of the Listener: then light and darkness matter in this mode too. **[DEFERRED]**
* **The Listener, as "limited vision, strong hearing", risks being only a more sensitive Wanderer.** It earns a place if it changes the problem. **Proposal:** it does not attack; it screams. **A living alarm.**

### 7.2 Three layers: archetype, state, variant [PROPOSED]

| Layer | What varies | Examples | Cost |
|---|---|---|---|
| Archetype | Behaviour | Wanderer, Listener, later the Runner | High: animation, sound, AI |
| State | Situation | Dormant (the Sleeper), feeding, idle, agitated, pursuing | Low: shared |
| Variant | Parameters made visible | Workwear: ear defenders, welding visor, hi-vis vest | Low: a costume and a few numbers |

### 7.3 WANDERER [OWNER], refined

* **Behaviour.** It drifts between points of interest in and near its room: stands, sways, slumps against walls, feeds. It reacts to sound by orienting, then investigating. It pursues on sight, and lunges and grabs within reach.
* **Personality.** Aimless until it is not. Long stillness, then sudden purpose.
* **Movement.** A slow shamble when idle or investigating; a faster, lurching walk when pursuing. Slower than the player's sprint: dangerous in crowds and dead ends, not in a foot race.
* **Silhouette.** The facility's workforce: coveralls, hi-vis vests, hard hats, lab coats in the Data Centre. Shoulders forward, head low and slightly turned. Readable at distance by the retroreflective tape that catches the flashlight (§10.3).
* **Animation:**
  * idle sway (2–3 variants), shamble (2), pursuit walk, turn in place;
  * orienting (a head and torso additive layer), feeding loop and rising from it;
  * battering a door, lunge and grab, grab struggle (synchronised with the player), shove stagger;
  * hit reactions, deaths (2–3), takedown death (synchronised), crawl after leg damage.
* **Sound:** breathing (very quiet), sparse groans, the inhale (the tell), the moan (the alert), a pursuit voice, battering, feeding, death; footsteps by surface.
* **Cues:** a head snap and a stop when orienting; the inhale before alerting others; arms rising before a lunge.

### 7.4 SLEEPER [OWNER], refined as a state

* **Any Wanderer (later any archetype) placed dormant:** lying among the dead, slumped in a chair, sitting against a wall.
* **It wakes on:**
  * Tier 3 or louder nearby, or Tier 2 very close;
  * touch, or being stepped over carelessly;
  * the moan chain;
  * scripted facility events (The Announcement, §9.3).

  Waking is slow, a readable rising over a couple of seconds, which gives the player a chance to act.
* **Uncertain bodies.** Most bodies are only bodies. The cues for a Sleeper, at close range and only if the player is quiet, are breathing and a twitch in the light. A **knife-check** settles it: stabbing a suspect body kills a Sleeper silently and does nothing to a corpse. It costs time.
* **Why it matters.** Every body becomes a decision, and ordinary dressing becomes gameplay.
* **Cost.** The cheapest unit in the game: no thinking and no animation while dormant.

### 7.5 LISTENER [OWNER], refined as the living alarm

* **A stationary sentinel.** Limited sight, acute hearing. It stands at junctions and in large rooms, head cocked, very still.
* **It does not hunt.** When it hears a sharp sound or notices the player, it **screams**: Tier 4, of kind "infected voice", with a long and readable wind-up. Everyone in reach comes **to the Listener**, not to the player.
* **The player's answers:**
  * avoid it: move when its head turns away, and stay under its threshold;
  * remove it before it screams: a suppressed headshot (the suppressor's proving ground, §5.2) or a takedown from behind, which is harder because it hears the approach;
  * **exploit it:** make a noise near it from far away and let its scream pull a crowd off the player's route. A living decoy.
* **Silhouette.** No hard hat and no ear defenders; head tilted, one shoulder raised, completely still. Readable as "not like the others".
* **Sound.** Almost none at idle. **The silence around it is its signature:** a room with a Listener in it is too quiet. Then the scream.
* **Animation.** Idle micro-motion, head turns, scream wind-up and scream, deaths, takedown death. Cheap, because it stands still.
* **Recommended for the first complete mission,** not for the prototype.

### 7.6 RUNNER [OWNER], refined as a sight hunter [DEFERRED]

* **More than fast:** sharp vision, drawn by light and movement, poor hearing. It hunts in lit rooms and follows flashlight beams. Fast and committed once it sees you, but darkness loses it.
* **It makes the flashlight a real decision,** and it brings DEADBAND's light-and-darkness logic into this mode from the other side.
* **Deferred** because a fast melee chaser raises the bar on several fronts at once:
  * fair telegraphing;
  * animation quality (run cycles, vaults);
  * level geometry (sightlines).

  It also pulls the mode toward action play. Introduce it once the Wanderer and the Listener are proven.

### 7.7 Readable senses: workwear variants [PROPOSED]

This is §16 idea 8.

| Visible trait | Effect | Reads as |
|---|---|---|
| Ear defenders | Hears less | "I can be a little louder near this one" |
| Welding visor, down | Sees almost nothing | "Sound only" |
| Hi-vis vest | Its reflective tape catches the flashlight | Easier to spot; no change in behaviour |
| Lab coat | None | Location storytelling (the Data Centre) |

Variety without new behaviour: readable at a glance, and cheap. Hard hats are silhouette only; making one absorb a headshot would be health by another name.

### 7.8 How the archetypes interact

* A Listener's scream pulls Wanderers and wakes Sleepers in reach.
* A Wanderer's moan can wake a Sleeper close by.
* Feeding Wanderers ignore other infected's moans unless they are already agitated.
* Runners (deferred) answer screams at speed and sweep lit rooms.
* **A Listener near a room of Sleepers is both a trap and an opportunity.**

### 7.9 Fighting the infected [PROPOSED]

**Functional damage, organic edition.** This echoes the Teslabot's functional damage zones, which the audit names as a strength (audit §4.2).

| Zone | Effect |
|---|---|
| Head | Kill (exact rules: D-07) |
| Torso | Stagger; several hits to kill |
| Legs | Falls and crawls: slower and lower, still dangerous |
| Arms | A weaker grab (a shorter hold) |

* No difficulty level changes the infected's health.
* A takedown kills. A shove staggers.
* **The grab:**
  * The lunge has a tell. If it connects, a struggle begins.
  * The player has one clear input (the knife) with a readable window. The alternatives are a shove, or a point-blank shot (Tier 4).
  * The struggle makes Tier 3 noise for as long as it lasts.
  * Breaking free leaves the infected staggered.
  * The real danger is a second infected joining a grab.
* **No button-mashing.** The struggle input should offer hold or tap (accessibility).

### 7.10 Rejected archetypes [REJECTED]

| Archetype | Reason |
|---|---|
| Brute or tank (high health) | A bullet sponge; pushes the mode toward action shooting; contradicts "never health" |
| Exploder or spitter | Genre cliché; action-oriented; ranged damage undermines stealth reading |
| Dedicated crawler | Already covered: leg damage makes any infected crawl |
| Armed infected | Breaks the fantasy |
| Infected animals | New rigs and animation for little stealth value |

### 7.11 The smallest effective roster

* **For the prototype and the minimum viable mode: the Wanderer plus the Sleeper state.** An aimless listener and an uncertain body are enough to prove the noise loop.
* **Are the Wanderer and the Sleeper alone enough for the first complete mission?** Probably not. Over 20–30 minutes the encounter vocabulary repeats once the opening is over. **Recommendation:** add the Listener for the first complete mission. It is cheap (it stands still), it behaves differently (it calls rather than hunts), and it gives the suppressor a purpose. Workwear variants add readable variety at little cost. The Runner comes later.

---

## 8. Equipment and progression

### 8.1 Principles [PROPOSED]

* **Verbs, not stats.**
* **Bullets < Infected.** In every run, the total ammunition available is fewer than the infected population. The player cannot clear the facility.
* **Problem before solution.** Every find answers a problem the player has already felt.
* **No soft-locks.** Every objective can be completed with the knife and stealth alone.
* **A small, fixed inventory.** No grid, no weight, no crafting, no durability. Counts only.

### 8.2 Equipment

| Item | Status | The new choice it creates | Trade-off | Reuse |
|---|---|---|---|---|
| **Knife** | [OWNER], at the start | Silent removal of an unaware, feeding or dormant infected; checking bodies; breaking a grab | Must be close; takes time; exposed during the act | New (BREACH has no melee) |
| **P-12 pistol** | [OWNER], at the start | Solve the immediate problem at range | Tier 4 until the suppressor; scarce rounds | Existing weapon |
| **Suppressor** | [OWNER], in the adjacent room | Precise removal; shooting out breakers quietly; ricochet decoys | Quiet, not silent; impacts ring. Handling penalty: D-08 (DEADBAND's rifle suppressor costs 8 % damage [REF]) | Needs a pistol muzzle slot; the audio exists |
| **Ammunition** | [OWNER] | Each round is a decision | Never enough | Existing reserve logic, kept by ammunition type (as BR-03 recommends) |
| **Flashlight** | [PROPOSED], at the start | See in darkness; spot reflectors; check bodies | Makes you visible. Recommendation: no battery (D-11) | New (DEADBAND's night vision stays DEADBAND's) |
| **Medical supplies** | [PROPOSED], found | Recover a wound | Takes time; Tier 2 | New |
| **Access cards** | [PROPOSED], 1–2 per mission | Open shortcuts and sealed wings | Getting one means going somewhere dangerous | Door locks and lock reasons exist |
| **Throwables** (bolts, bottles) | [PROPOSED], found; only a few carried | Make a noise where you want it | Finite; a bad throw lands in the wrong place | New |
| **Environmental distractions** | [PROPOSED] | Alarms, radios, machinery, steam, breakers, the PA | Often single-use; Tier 3–4; can backfire | Partly existing (breakers, the steam valve) |
| **Evacuation plan** | [OPTIONAL] | A map of the building | Shows no infected | The briefing's map renderer already draws the plan from the level (`briefing_intel.gd`) |
| **Crowbar** | [OPTIONAL] | Quiet forced entry through jammed doors and vent covers | Slow | New |
| **Door wedge** | [DEFERRED] | Hold a door shut for a while | Needs door state in checkpoints (audit BR-43) | New |

### 8.3 Progression across a run

```
START        knife · pistol (loud) · a few rounds · flashlight
OPENING      + suppressor · + rounds                    → the pistol becomes an instrument
FACILITY     + throwables · + medical supplies · + card → more ways to move a crowd
MIDPOINT     + power (masking) · + the PA (a lure)      → the building becomes a tool
EXTRACTION   everything you kept                        → spend it to make the noise survivable
```

Power never rises sharply; options widen.

### 8.4 Health [PROPOSED] [DECISION D-12]

**Wounds in segments.**

* Damage removes health.
* Natural recovery refills only the current segment.
* Medical supplies restore whole segments.

This keeps medical supplies meaningful without starving the player.

**Alternatives:** DEADBAND's full regeneration (too forgiving here) or medical supplies only (punishing).

### 8.5 What the player never gets [REJECTED for the core mission]

A rifle (the wrecked carbine in the last stand is a statement), a shotgun, explosives, armour, damage upgrades, or unlimited anything. Challenge modes may bend these rules.

---

## 9. Mission structure

### 9.1 Can Substation 9-B carry it?

**Yes,** for the prototype, the minimum viable mode and the first complete mission.

**Strengths:**

* **Loops.** 13 rooms, 12 doors and several routes give every mistake an escape route. The audit calls it "a looped 13-room facility".
* **Routes the infected cannot follow:** the crawlway (dock to pump station) and the jammed, crouch-only shutter (dock to Turbine Hall). Units cannot path through either; DEADBAND tests the crawlway rule.
* **Power by room:** breakers, emergency lighting and blackout give light and, with masking, sound.
* **Loud machinery already built:**
  * the freight lift, with its call panel, motor loop and arrival sounds;
  * the steam purge valve;
  * alarms.
* **Two-level spaces** for vertical stealth: the north gallery of the pump station and the east gallery of the switchgear hall.
* **Familiarity.** DEADBAND players know the building; this mode makes it wrong.

**Weaknesses, and the answers:**

| Weakness | Answer |
|---|---|
| Built for close-quarters battle: wide halls, long sightlines, few hiding places | Darkness; dressing (debris, barricades, parked equipment, closed shutters); motion-based infected sight |
| DEADBAND content in the rooms: the relay console, capacitor stacks, the armory, ammunition caches stocked for a rifle, terminals that warn about "the Tesla units" | A per-mission dressing overlay that hides, disables or rewrites it (§14, PR-5) |
| A look carried by haze and fog (audit executive summary, §8) | This mode wants clean darkness: less fog, more contrast |
| One exit (the lift) | Several routes *to* the exit rather than several exits. True alternative exits need new geometry ([DEFERRED], D-16) |

**Verdict:** reuse Substation 9-B. A dedicated level comes later, after the mode has proved itself.

### 9.2 The owner's five phases, refined

| Owner phase | Refined beats | Purpose | Introduces | First-time target |
|---|---|---|---|---|
| 1 AWAKENING | Awakening (the office) | Safety, dread, the rules of sound | LISTEN, doors, the flashlight | 2–3 min |
| 2 FIRST CONTACT | First Contact (pump floor) → **The Last Stand** [PROPOSED] (gallery) | The cost of noise; bodies may sleep | Takedown; Sleepers | 3–5 min |
| 3 SILENT ADVANTAGE | Silent Advantage → **Proving Ground** [PROPOSED] | The pistol becomes an instrument | Suppressor; impact noise; the Listener (first mission) | 1–2 min |
| 4 THE FACILITY | The Facility (objectives in any order) → **The Announcement** [PROPOSED] (midpoint) | Freedom, scarcity, a facility that changes | Throwables, the card, power, masking, the PA | 10–15 min |
| 5 EXTRACTION | **Prepare → Make Noise → Escape** | Spend what you saved | The lift; the crowd | 3–5 min |

**How this improves on the five phases:**

* **Phase 4 needs internal structure** or the middle sags. Hence an objective web plus a midpoint turn.
* **Phase 2 must teach consequence without forcing it.** The Last Stand tells it; the player need not live it.
* **Phase 5 must not become DEADBAND's hold-out.** Hence preparation, places to hide, and a finite crowd.

### 9.3 The first complete mission, "NIGHT SHIFT" (working title) [PROPOSED] [DECISION D-25]

**An objective web, in any order, after the opening:**

* **A. Power for Freight Lift 2.** Close main breakers A and B in the Switchgear Hall. These are existing stations, and DEADBAND's "restore main power" objective.
* **B. The lift override card,** in Relay Control (reached through the Data Centre or the Turbine Hall).
* **Optional:**
  * the PA override in Relay Control, which enables the finale lure;
  * the security card, for shortcuts (for example, unsealing D2 so the office becomes a safe room again);
  * caches of medical supplies and ammunition behind risk;
  * terminals.

**The Announcement (the midpoint)** is triggered when main power returns, that is, when the second of main breakers A and B closes (as in DEADBAND, `substation_9b_mission.gd:166-177`):

* lights come back in some rooms;
* machinery starts, so masking appears;
* the PA wakes and broadcasts an automated evacuation message on a schedule. Each broadcast is Tier 4 at the speakers; the infected drift toward them, and Sleepers near speakers wake.

The facility rearranges itself. Structurally this is the counterpart of DEADBAND's emergency-lighting twist, which the audit praises as good pacing craft (audit §7).

**The extraction (Make Noise).** Calling the lift creates the loudest events of the night: the motor, the alarm, and the PA's own lift announcement. The infected converge on the dock through D1 from the corridor and the rooms beyond it, drawn from wherever the drift has gathered them. The Turbine Hall's infected crowd the jammed shutter, which they cannot pass: a wall of noise and arms, and a reason not to wait near it.

**Preparation pays:**

* a PA lure somewhere else just before calling;
* doors closed on the approaches;
* a Listener left alive in the Turbine Hall as a decoy;
* the crawlway as a hiding place until the lift doors open.

Board, and the night ends.

### 9.4 Should the extraction require unavoidable noise?

This answers the owner's question. **Recommendation [PROPOSED]: yes.**

**Why:**

* **Contrast.** The whole night is about quiet; the end inverts it. This becomes the most memorable beat of the mode.
* **It makes stealth an investment.** Whatever the player did not wake, removed, or led away earlier does not come to the dock.
* **It uses every system at once:** propagation, doors, drift, the PA, distractions.
* **It is true to the place.** Freight lifts are loud. DEADBAND's own lift call already emits a 40 m noise at the extraction point (`substation_9b_mission.gd:369`).

**How it avoids becoming a DEADBAND-style hold-out:**

* **The crowd is the population the player left,** not a spawned wave (exceptions: D-15).
* **Hiding is valid:** the crawlway, or a room near the dock with a door that holds.
* **The lift doors opening is the last loud event;** boarding is a sprint.
* **There is no required kill count.**

### 9.5 Safe rooms and checkpoints [PROPOSED]

* **Safe rooms** are rooms whose doors the player can secure: the security office, and one room mid-mission (for example Relay Control, once the card is found; D-21). Entering and securing one is a checkpoint. It is safe only while its doors hold.
* **The crawlway** is a passage the infected cannot enter: a refuge, not a checkpoint.
* **In-memory checkpoints** (as in DEADBAND) are enough for a mission of 20–30 minutes.

### 9.6 Recommended initial length

| Scope | First time | Practised player |
|---|---|---|
| Minimum viable mode (six rooms) | 10–15 min | 6–8 min |
| First complete mission | 20–30 min | 10–15 min |

**Reasoning:**

1. **The same footprint as DEADBAND,** estimated at 15–25 minutes but never measured (audit BR-07). Stealth movement and listening slow progress.
2. **Horror tension tires players.** The structure offers release every 5–8 minutes or so: the office, the suppressor, the crawlway, a safe room, the midpoint.
3. **Replayability** (seeds, challenges) favours shorter runs.
4. **One level and a small roster** can sustain about this much before they repeat.
5. **In-memory checkpoints stay acceptable** at this length, so there is no dependence on BR-08.

All of these are targets to be measured by telemetry before tuning.

### 9.7 Objective design rules [PROPOSED]

* No required kills and no required shots.
* Every objective can be reached by at least two routes.
* No timers in normal play, except the PA schedule (predictable) and the lift (the finale).
* Objectives fail only through death.
* Optional objectives have consequences. For example, using the PA override draws crowds the player may have to pass later.

---

## 10. Audiovisual direction

### 10.1 Principles

Atmosphere, tension and readability come before expensive effects. Darkness is the budget-friendly premium: the less the player sees, the more each visible thing must be good, and the fewer of them there have to be.

### 10.2 Lighting

* **Darkness with pools of light.** Few lit areas, mostly emergency beacons. Contrast instead of haze. The audit finds that DEADBAND's presentation is "carried by haze and tonemapping" (audit executive summary; "fog and tonemapping" in §8), and that haze reduces enemy legibility at 10–15 m (audit §7).
* **The flashlight is the hero light.** A single shadowed spot light, narrow and warm white. Its beam picks out hi-vis reflectors and wet surfaces.
* **Lighting states:**

  | Moment | Light |
  |---|---|
  | Opening | Emergency only |
  | After power returns | Some rooms lit; machinery lights |
  | Finale | Red alarm light (with the reduced-flashing option) |
* **Colour script:**

  | Moment | Colour |
  |---|---|
  | Opening | Cold blue-grey with amber beacons |
  | The facility | Sodium-orange pools in black |
  | Midpoint | A flicker of white fluorescent returning |
  | Extraction | Alarm red and the lift's white work light |
* **Reuse:** per-room lighting state and breakers (`game.gd:117`), emergency beacons, blackout, and the reflection-probe refresh (in DEADBAND's mission script).
* **Note.** Audit BR-22 (probes not refreshed after a per-room power cut) matters more in a dark mode. Metal reflecting lamps in a dark room reads as wrong.

### 10.3 Infected visual design

* **People, not monsters.** The facility's own workforce. Restraint: grey skin, stains, torn workwear; no exaggerated mutation.
* **Silhouette first:** stoop, head angle, asymmetry, readable against emergency light.
* **Hi-vis reflectors as a readability tool.** Retroreflective tape lights up in the flashlight beam at distance. It is grounded and industrial, and it makes the player's light double-edged: it reveals them, and it reveals you.
* **Archetype silhouettes:**

  | Archetype | Silhouette |
  |---|---|
  | Wanderer | Stooped; moving |
  | Listener | Upright, head tilted, bare-headed, still |
  | Runner (later) | Lean, pitched forward |
* **Gore as evidence:** drag marks, stains, the aftermath. Not spectacle (D-17).

### 10.4 Animation direction

* **Weight and stillness.** Long holds, then motion. Stillness is more frightening than motion.
* **Sudden orientation:** the head snap.
* **Avoid the cliché** of outstretched arms.
* **Desynchronise crowds** with offsets in speed and pose, so groups never move in step.
* **Procedural layers only where they help:** head look-at, hit reactions. Authored clips for the body.

### 10.5 Sound design

* **The soundscape is the score:** facility drones, drips, ticking metal, distant machinery once power returns, and the infected.
* **A vocal grammar.** Each state has a distinct sound family, consistent across individuals, so the player learns to read state by ear:
  * idle breath;
  * the catch when orienting;
  * the inhale tell, then the moan;
  * pursuit;
  * battering;
  * feeding;
  * the Listener's scream.
* **Silence as an event.** When everything nearby goes quiet, something is listening.
* **Player foley:** footsteps by surface; cloth; breath that rises with exertion and injury, and masks the player's own hearing.
* **The suppressor's sound** (§5.3).
* **Music [PROPOSED] [DECISION D-19]: deliberate absence.**
  * At most, a very low drone that follows the facility's agitation [OPTIONAL].
  * No stingers on detection.
  * The finale's music is the lift: the motor, the alarm and the PA. A diegetic crescendo.
* **Technical needs:**
  * a dry signal for positional cues inside reverb rooms (audit BR-04);
  * obstruction filtering through doors (perception parity);
  * reserved voices for tells (audit BR-34).

### 10.6 HUD [PROPOSED]

| Element | Shown | Notes |
|---|---|---|
| Crosshair | A minimal dot; D-13 | |
| Health | No bar. A vignette and breathing; a segment indicator only on damage or healing | |
| Ammunition | While the weapon is raised or reloading | Magazine and reserve |
| Item counts | When they change | Medical supplies, throwables |
| Noise feedback | Depends on the setting | §6.10 |
| Objective | No marker by default; text on demand (hold a key); D-13 | DEADBAND's world marker is off |
| Interaction prompt | Existing, with hold progress | |
| Captions | If enabled | |
| Messages | Rare one-line mono kickers | Needs the message queue from audit BR-19 |

No minimap. A plan view, if the evacuation plan was found.

### 10.7 Environmental storytelling

* The last stand.
* Barricades that failed; drag marks leading into the crawlway; a canteen with half-eaten meals.
* Locked doors with notes; terminals with brief final logs; the PA panel with a test-announcement schedule pinned to it.
* **Reuse:** terminal components with text supplied by the mission.
* **One sentence per artefact.** Whether to have audio logs is D-19.

### 10.8 Fear without jump scares: rules [PROPOSED]

1. No scripted jump scares.
2. Every surprise has a systemic cause the player can reconstruct ("a Sleeper woke because I stepped over it").
3. Telegraph first, then threaten: the inhale before the moan, the rising before the lunge.
4. Use silence and distance more than proximity.
5. Never take control away for more than a moment. The grab is player-driven.

### 10.9 Premium on a budget

A few excellent things:

* one infected body with strong variants;
* ten animations done well rather than thirty done poorly;
* a sound palette with a clear state grammar;
* three lighting states that look deliberate.

Darkness reduces the visible surface that needs art.

---

## 11. Difficulty and replayability

### 11.1 Philosophy

As in DEADBAND, difficulty changes behaviour and forgiveness, never health (`difficulty.gd`, "it never changes how much damage a unit takes"). This mode adds two more levers: **density** and **resources**.

### 11.2 Profiles [PROPOSED]

The names are placeholders (D-20).

| Lever | CAUTIOUS | QUIET (as designed) | DEAD SILENT |
|---|---|---|---|
| Hearing sensitivity | Lower | Baseline | Higher |
| Uncertainty of the perceived position | Larger | Baseline | Smaller |
| Agitation decay | Faster | Baseline | Slower |
| Reach of the moan chain | Shorter | Baseline | Longer |
| Population and share of Sleepers | Fewer | Baseline | More |
| Ammunition and medical supplies | More | Baseline | Less ("Bullets < Infected" at every level) |
| Window to break a grab | Generous | Baseline | Tight |
| Infected attacking at once | Fewer | Baseline | More |
| Safe rooms | More | Baseline | Fewer |
| Default noise feedback | Full | Minimal | Off |
| Infected health | Unchanged | Unchanged | Unchanged |

### 11.3 A handcrafted opening and a seeded facility

* **The opening (Beats 1–4) is fixed,** as the owner asks: teaching needs a reliable stage.
* **From the facility onward, a seed chooses** among authored variants. Authored variants keep every situation designed; the seed only chooses which designs meet.

### 11.4 What a seed varies [PROPOSED]

* **Population:** which spawn sets are used, who is dormant, the archetype mix, the workwear.
* **Pickups:** ammunition, medical supplies, throwables and the card, among authored candidate spots.
* **Doors:** which are jammed, sealed or open at the start.
* **Power:** which breaker is damaged, which changes the route to restore power.
* **The PA schedule:** its offset.

**Not varied:** the opening, which objectives exist, the exit.

**Presentation:**

* the seed is shown in the debrief;
* a seed can be entered on the operation card [OPTIONAL];
* a "daily" seed can be derived from the date offline [OPTIONAL]. The game has no network code (audit §11), and this needs none.

### 11.5 Optional objectives and challenges

* **Optional objectives:** read every terminal; find the evacuation plan; take the PA override; leave with rounds to spare.
* **Challenges [OPTIONAL]:**

  | Challenge | Rule |
  |---|---|
  | SILENT RUN | No unsuppressed shot |
  | GHOST | Never pursued |
  | PACIFIST | No kills |
  | BLADE ONLY | No shots at all |
  | ONE MAGAZINE | No ammunition pickups |
  | BLACKOUT | Power cannot be restored; a dark run with another objective |

### 11.6 Local statistics and the debrief

* **Recorded per run:**
  * time per phase;
  * noise emitted by tier; times heard, and by what;
  * pursuits, grabs, takedowns;
  * shots (suppressed and unsuppressed), rounds left;
  * medical supplies used;
  * deaths with their cause;
  * the seed.
* **Best results** are kept per seed and per profile.
* **Storage:** locally (`user://`), extending the local telemetry the audit already plans (P0-7).
* **The debrief tells the story of the run:** "The pump station never woke up."

### 11.7 A story scenario and a survival scenario

**Recommendation: eventually both, on the same systems.**

* **NIGHT SHIFT** (the story scenario) comes first: a handcrafted opening, the objective web and a seeded middle.
* **OUTBREAK RUNS** (the survival scenario) [DEFERRED]:
  * a random start among the safe rooms;
  * objectives drawn from a pool;
  * facility agitation that rises over time;
  * a score.

  It is cheap once seeds and the population system exist.

---

## 12. Integration with BREACH

### 12.1 One identity, two modes

**RELAY NINE is one person, a failing industrial facility, and the systems that run it:** power, light, doors, machines and sound.

* DEADBAND turns light against machines that see.
* SILENT OUTBREAK turns sound against bodies that hear.

**What the two modes share:**

* the same building;
* the same interface language;
* the same respect for readable threats and committed telegraphs;
* the same rule that difficulty changes behaviour, not health.

That is what keeps the project from feeling like a collection of unrelated games.

### 12.2 The operation selector [PROPOSED]

**Today** the main menu holds a list of missions but shows only the first, in full, with DEADBAND's text (`main_menu.gd:17`, `:343`).

**Concept:**

```
OPERATIONS
┌──────────────────────────────────────┐  ┌──────────────────────────────────────┐
│ OPERATION DEADBAND                   │  │ SILENT OUTBREAK                      │
│ Tactical infiltration against        │  │ Stealth-oriented survival horror     │
│ autonomous machines.                 │  │ against infected enemies.            │
│                                      │  │                                      │
│ SUBSTATION 9-B · ARMED INFILTRATION  │  │ SUBSTATION 9-B · NIGHT · ALONE       │
│ [RECRUIT] [OPERATOR] [VETERAN]       │  │ [CAUTIOUS] [QUIET] [DEAD SILENT]     │
│ BEGIN BRIEFING                       │  │ BEGIN                                │
└──────────────────────────────────────┘  └──────────────────────────────────────┘
```

* **Each operation has its own:**
  * difficulty set;
  * card text, read from data;
  * start flow: DEADBAND opens its briefing; SILENT OUTBREAK goes straight in behind a title card, because the player knows nothing.
* **Shared:** settings, key bindings, credits.
* **A mode accent in the existing UI kit:** DEADBAND keeps amber and cyan; SILENT OUTBREAK uses bone white and emergency red.

### 12.3 Shared platform, mode-owned rules

| Shared platform | Owned by each mode |
|---|---|
| Engine, settings, bindings | Player kit |
| Player movement and camera | Enemies and their perception |
| Weapon handling and attachment logic | Difficulty table |
| The level, its components and the Level contract | HUD profile |
| Mission runner, triggers, checkpoints | Mission definitions and scripts |
| Audio buses, effects, UI kit | Dressing overlay |
| Validation harness, telemetry | Debrief |

**Mode-aware key labels [PROPOSED] (D-24).** The same physical keys can carry mode-specific meanings. DEADBAND's night-vision key becomes the flashlight, the shield key becomes throw, and the kick becomes the shove. The binding screen stays manageable.

### 12.4 Protecting DEADBAND [PROPOSED]

* **Nothing in the Teslabot's perception, the director or DEADBAND's difficulty values changes** for this mode's sake.
* **Every shared generalization lands first as a refactor with no change in behaviour.** It is accepted only if DEADBAND's level fingerprint, component state and checkpoint dumps stay identical. That is the audit's own P2 acceptance criterion.
* **This mode's code lives in its own folders.** DEADBAND content stays untouched, and the shared seams are few and named (§13.4).
* **The audit's P0-1 CI gate comes first.**

### 12.5 What SILENT OUTBREAK gives back

| Item in `docs/ROADMAP_M6.md` or the audit | Delivered by |
|---|---|
| B1, "Relay Nine speaks" | The PA and announcement system |
| B2, "Relay Nine acts" (doors that seal, lights cut where the player was last heard) | The room graph and noise memory |
| B4, "sound occlusion and robot vocalisation" | Obstruction through portals; the vocal state grammar |
| D1, "enemy base class" | A unit contract proven by a second archetype |
| D2, "a fast light unit that hunts by sound" | The infected hearing model |
| D4, "encounter variation … a seed" | Seeded placement |
| D5, "a noise-maker … a melee strike" | Throwables; the knife |
| Audit P2: "the second enemy reuses the perception, brain and damage components"; "mission 2 … with no edits to autoloads or generic UI" | This mode is that test (§13.11) |

---

## 13. Technical feasibility

### 13.1 Method and limits

Source inspection at `8a3a6ec` and the project's documents. Nothing was run. Performance statements are structural, not measured. The audit's performance envelope is itself unverified beyond two high-end GPUs (audit BR-06).

### 13.2 What SILENT OUTBREAK plugs into

* **Services:** `Settings`, `MatLib`, `Sfx`, `Fx`, `Game`. `Game` carries the noise bus, room lighting state, the simulation clock and checkpoints.
* **Components:** doors, breakers, the steam valve, hold stations (lift panel, lockdown panel), terminals, caches. Each saves and restores its own state.
* **Level:** the `Level` contract (`door()`, `station()`, `marker()`, `spawn_point()`, navigation, `save_components()`), filled from scenes by `BakedLevel`.
* **Mission:** `MissionDef` (stages, triggers, roster, waves, checkpoints), an optional `MissionScript`, and `MissionRunner`. A second mission on a one-room test level already runs through it (audit, `mission-fixture`, 16 checks PASS).
* **AI:** `Teslabot`, 1,663 lines (perception, decisions, combat, steering, doors, damage, animation), and `Director` (squad tactics).

### 13.3 Reusable unchanged

| System | Use in this mode |
|---|---|
| Player movement: acceleration, crouch, lean, mantle, step-up, interpolated view | As is |
| Mouse look, sensitivity, invert, FOV, settings screen | As is |
| Pistol handling: recoil, spread, reload choreography, ADS | As is |
| Shot audio layering with suppressed variants; room tails; early reflections | As is (the pistol's suppressed set exists) |
| The noise bus as transport (`Game.noise`, `emit_noise`) | As is; listeners are new |
| Doors: open, close, lock, kick, `bot_open`, lock lamp | As is; the infected's battering is new behaviour on top |
| Power: breakers, `set_room_lit`, `is_lit`, emergency beacons | As is |
| Steam purge valve, lift call panel, hold stations, area triggers | As is |
| Terminals | As is, with text supplied by the mission |
| Level contract: markers, spawn points with patrols, stations, areas, navigation | As is |
| `MissionDef`, triggers, waves, checkpoints, flags, the `MissionScript` hooks | As is |
| In-memory checkpoints and restart | As is |
| Audio buses, room beds, reverb zones, effect pools | As is (fixes in §14) |
| UI kit, menus, credits | As is |
| Validation harness: verdicts, fingerprints, headless modes | As is; new tests use markers |
| Patterns: staggered sensing ticks, AI level of detail by distance (`teslabot.gd:883-889`), dormant and wake | Re-used as patterns in new code |
| Navigation baked at load; crawlway excluded from unit paths | As is |

### 13.4 Targeted generalization

Each seam exists because SILENT OUTBREAK needs it. Seams that change shared code (run state, player kit, roster units, difficulty, operation card, HUD, mission helpers, audio) serve both modes from the day they land. Seams that only this mode uses (noise tier and kind, level portals, the pistol muzzle slot, the coordinator, the dressing overlay) are additive: DEADBAND keeps its behaviour and simply does not use them.

| Seam | Today | Needed | Audit | Size |
|---|---|---|---|---|
| **Run state** | `Game.State` is DEADBAND's states (`game.gd:12`). Components and the HUD key off it (`hud.gd:241`, `:420`; `relay_console.gd:45,53`). | A generic active state plus mission-owned stage ids | BR-03 | S–M |
| **Player kit** | Rifle and pistol built by name (`player.gd:184`); switching is `1 - current` (`:296`); the loadout applies only to `weapons[0]` (`:257`); caches and restored ammunition go by index (`ammo_cache.gd:44-77`, `mission_runner.gd:470-479`) | A kit from data: which weapons (the pistol alone), allowed attachments, starting ammunition, which tools (knife and flashlight, or shield and night vision); ammunition kept by type (BR-03's wording; with a pistol-only kit this is one ammunition type) | BR-03, BR-43 | M |
| **Pistol suppressor** | The pistol has no attachment slots (`weapon_defs.gd:57`), though its model has a `sock_muzzle` and the suppressed recordings exist | A muzzle slot; a pistol-sized suppressor model; fitting it in the world instead of only from the loadout screen | — | S |
| **Roster unit type** | `MissionRunner.spawn()` builds a `Teslabot` (`mission_runner.gd:154`); `hunt`, `dispatch` and `alive` test `Teslabot.S` | An archetype on `MissionSpawn`; the runner talks to a small unit contract: spawn, wake, investigate, is-dead, save | BR-09 (minimal) | S–M |
| **Coordinator** | The runner and units need a `Director` (`snap`, `register`, `space`) | The infected need no squad tactics; the runner needs only snapping and registration | BR-09 | S |
| **Mission dressing** | The level's rooms contain DEADBAND objects and text | A per-mission overlay scene, plus station overrides (hide, disable, retext) | New | S–M |
| **Difficulty** | One global table with DEADBAND keys (`difficulty.gd`) | One table per mode | BR-03 (adjacent) | S |
| **Operation selector** | One mission shown, with DEADBAND's text (`main_menu.gd:343`) | A card per `MissionDef`, from data | BR-03 (only the card part of briefing-as-data) | S |
| **HUD** | DEADBAND elements, keyed off `Game.State` | A HUD profile per mode | BR-03 | S–M |
| **Noise event** | `noise(pos, radius, source)` | An optional tier and kind, backward compatible | — | S |
| **Level portals** | Rooms are bounds; `Door` nodes do not hold their rooms, though `Director.setup_doors()` derives them for room-entry plans (`director.gd:399-409`) | Lift that derivation onto the Level contract as a portal graph, plus an override list for passages | BR-03 (level-owned acoustics) | S–M |
| **Mission helpers** | Emergency lighting, alarm, blackout and probe refresh live in DEADBAND's mission script and `ExpansionState` | Shared helpers both missions call | `ROADMAP_M6` B2 | S |
| **Bindings** | One action list (`Settings.ACTIONS`) | Mode-specific actions | — | S |
| **Audio** | Cues are wet-only in reverb zones; no obstruction; round-robin voice stealing | A dry path, obstruction via the portal graph, voice priority | BR-04, BR-34 | S–M |

### 13.5 New systems

| System | Purpose | Size | Notes |
|---|---|---|---|
| Infected unit | Perception, states, locomotion, door battering, grab, damage zones, dormancy, voice | L | A new class, separate from the Teslabot. It follows the same patterns and the same hit contract: hitboxes are `Area3D` with `meta("bot")` and a `take_damage(...)` method, which the weapon already calls (`weapon.gd:435-440`). |
| Sound propagation | Room graph, portal losses, perceived position | M | Event-driven, cheap |
| Masking floor | Per-room noise floor from power and machinery | S | Data on the level |
| Moan chain | Alarm spread between infected | S | Built on propagation |
| Agitation and drift | The facility's memory of noise | S–M | Per room and per unit |
| Melee | Takedown, shove and stab, grab struggle | M–L | Paired animations with the first-person camera |
| Flashlight | Light, and a visual stimulus for the infected | S | One shadowed spot light |
| Pickups and counted inventory | Ammunition, medical supplies, throwables, cards | S–M | No grid |
| Throwables | Arc, landing, impact noise | M | |
| Healing | A timed action | S | |
| PA system | Speakers as level markers; scheduled and triggered announcements | M | Voice assets; licensing (`docs/LICENSING.md`) |
| Seeded placement | Variants per spawn set and pickup slot | M | |
| HUD elements and captions | Noise feedback, counts, captions | M | |
| Debrief and local statistics | | S–M | Extends P0-7 |
| Debug overlay | Propagation and states, for development | S | |

### 13.6 Asset requirements

| Area | Need | Minimum viable mode | First complete mission |
|---|---|---|---|
| Infected | One rigged humanoid base mesh; workwear variants (coveralls, hi-vis vest, hard hat, ear defenders, welding visor, lab coat); material variants; levels of detail | Base body and 2–3 variants | All the variants listed, plus the Listener's look |
| Player | Knife model; pistol suppressor model; flashlight; viewmodel motions for takedown, stab, shove, struggle, fitting, healing, throwing | Knife, suppressor, takedown, shove, struggle | Everything listed |
| Audio | Infected voice set by state; footsteps by surface; body foley; knife foley; flashlight click; suppressor fitting; PA announcements (synthetic voice); beds for a dead facility | Wanderer and Sleeper sets; knife; fitting | Listener set; PA; masking beds |
| Environment (overlay) | Corpses; blood and drag decals; barricades; debris; evacuation-plan boards; card readers; ammunition boxes; medical kits; speakers | The six rooms | The whole facility |
| UI | Operation card; title card; debrief | Card and title | Debrief |

**Provenance:** every new asset needs a per-file source record, as the project already keeps for all 198 WAV files (audit §4.8, §11).

### 13.7 Animation requirements

* **Today all animation is procedural:** the robots (`bot_anim.gd`: IK gait, springs), the first-person arms (`fp_arms_skinned.gd`) and the reloads (code-choreographed in `weapon.gd`). The robot animation is robot-specific and not reusable for organic motion, apart from the spring utilities (`spring_math.gd`). There is no authored-clip path for any character (audit BR-09).
* **Needed:**
  * a Godot `AnimationTree` with a humanoid skeleton and retargeting, so one clip library serves every body variant;
  * procedural additive layers (head look-at, hit reactions);
  * paired animations (takedown, grab), synchronised with the first-person camera;
  * a decision on root motion or in-place clips (technical).
* **Clip priority:**

  | Priority | Clips |
  |---|---|
  | Minimum viable mode | Idle sway ×2, shamble, pursuit walk, turn, orienting additive, feed loop and rise, dormant poses and rising, door batter, lunge and grab, struggle (paired), shove stagger, deaths ×2, takedown death (paired) |
  | First complete mission | Listener idle, head turns, scream; crawl; more idle variety; more deaths |
  | Later | Runner set; vaults; hiding-related motions |
* **Sourcing** (D-18): commissioned, a licensed library, or motion capture. Any AI-generated asset falls under the open authorship and disclosure decision in audit BR-02.
* **Animation level of detail:** lower update rates by distance and visibility, following the existing `_anim_lod` pattern (`teslabot.gd:978`). Dormant units evaluate nothing.

### 13.8 Performance considerations

* **Skinned characters are probably cheaper per unit** than the Teslabot, which is about 87 separately animated mesh parts (audit BR-06). This is a hypothesis to measure.
* **`AnimationTree` cost per awake unit;** dormant units cost almost nothing; distant units are thinned.
* **Population:** plan for roughly DEADBAND's number of simultaneously awake units (17 present at the start, 15 awake and 2 dormant [REF]), with more dormant. The final figure follows measurement (D-07).
* **Bursts of path queries.** One shot can send many infected investigating at once, so stagger the queries.
* **Propagation:** negligible with 13 rooms.
* **The flashlight** is one moving shadowed spot light. This mode's darker rooms switch off many static lights, so the net cost is likely neutral or better. Measure it.
* **Voices.** Many vocalising infected need voice priority (audit BR-34).

### 13.9 Architectural dependencies

```mermaid
graph TD
  CI["Audit P0-1: headless CI gate"] --> F["Shared foundations: run state, kit, unit contract, overlay"]
  F --> G["Gray-box prototype"]
  G --> M["Minimum viable mode"]
  T["Audit P0-7: local telemetry"] --> M
  AUD["Audit P1-3: audio clarity (BR-04, BR-34)"] --> M
  M --> B["Behaviour depth"]
  M --> A["Animation and infected production"]
  B --> FM["First complete mission"]
  A --> FM
  FM --> AV["Audiovisual pass"]
  FM --> R["Replayability"]
  AV --> P["Professional polish"]
  R --> P
```

### 13.10 Major technical risks

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| **Humanoid animation quality.** Cheap-looking or uncanny motion kills horror. | High | High | Prove the loop with stand-ins first; a small set of excellent clips; retargeting; darkness and silhouette; animation sourcing settled early (D-18) |
| **Perception readability.** Opaque hearing feels unfair. | Medium | High | Discrete tiers, perception parity, feedback setting, captions, detection causes in telemetry and the debrief, a debug overlay |
| **Audio engine limits.** Wet-only cues (BR-04), no obstruction, voice stealing (BR-34). Listening is the core loop. | High (confirmed mechanism) | High | Fix BR-04 and add obstruction before the minimum viable mode |
| **Regression in DEADBAND** from shared changes to the player, kit, run state and runner | Medium | High | P0-1 CI gate; identical fingerprint and checkpoint dumps; changes land as no-behaviour refactors first |
| **Scope creep.** Survival horror invites systems. | High | Medium | Pillars; the rejected list (§16.5) |
| **Many skinned agents** on hardware the project has not tested (BR-06) | Medium | Medium | Population budget, dormancy, animation level of detail, measurement on more than one vendor |
| **A level built for robots and close-quarters battle** | Medium | Medium | Overlay dressing, darkness; a dedicated level later |
| **Pacing and fatigue,** unmeasured | Medium | Medium | Telemetry; release beats; short mission |
| **The gray-box cannot prove fear** | High | Medium | Judge the prototype on tension and choices, not fear; one room with stand-in sound and light as an atmosphere test |
| **Naming and provenance** ("SILENT OUTBREAK", infected designs, AI-assisted assets) | Low–Medium | Medium | Trademark search and provenance records, as BR-02 already requires (D-25) |

### 13.11 SILENT OUTBREAK as validation of the generalized architecture

If the prototype runs through the generalized run state, the data kit, roster archetypes and the unit contract, with DEADBAND unchanged, it proves BR-03 and the core of BR-09 more convincingly than a second DEADBAND mission or a drone would. The infected differ from the Teslabot as much as an enemy can: melee instead of ranged, sound-driven instead of sight-driven, no squad. If the contract holds for both, it is general.

**Recommendation:** treat this mode's gray-box as the audit's P2 proof (D-01).

---

## 14. Architectural prerequisites

### 14.1 The audit's findings, measured against this mode

| Finding | Prototype | First complete mission | Notes |
|---|---|---|---|
| **BR-01 / BR-42 (P0-1).** CI and headless logic tests | **Required** | Required | Protects DEADBAND while shared code changes. Small. |
| **BR-03:** generic run state | **Required (subset)** | Required | Small |
| **BR-03:** kit by data; ammunition by type | **Required (subset):** a pistol-only kit, one-weapon switching, ammunition by type | Required | **Not** the full inventory and slot system |
| **BR-03:** briefing as data | Not required: this mode has no tactical briefing, by design | Only the operation card's text | |
| **BR-03:** level-owned acoustics table | Useful: the natural home for per-room floor and reverb class | Required | Aligns with masking |
| **BR-03:** marker-based tests | Required for **new** tests | Required | Existing tests can stay as they are |
| **BR-08:** persistent saves | **Not required** | Not required (20–30 minutes, in-memory checkpoints) | Needed for a longer story or a campaign; local statistics use the telemetry path |
| **BR-09:** Teslabot component split | **Not required.** Needed: roster archetypes and a minimal unit contract | Partly: an authored animation path is needed for the infected | Do not refactor the Teslabot first; extract shared pieces only when the second unit proves them |
| **BR-04 / BR-34:** audio clarity, voice priority | Recommended | **Required** | Listening is the core loop |
| **BR-07 (P0-7):** telemetry | Useful | **Required before tuning** | Add noise and detection events |
| **BR-43:** checkpoint gaps (doors, timers) | Not required | Partly: if barricades or the PA schedule must survive a restart | |
| **BR-10:** loading | Not required | Not required | Same level |
| **BR-06:** performance envelope | Not required | Required: a budget for the infected | |
| **BR-05 / BR-20 / BR-22:** lighting | Not required | Recommended: dark rooms, flashlight shadows, stale probes | |
| **BR-17:** accessibility, captions | Not required | Strongly recommended | Audio-critical mode |
| **BR-16:** controller | Not required | Not required | Its slower pace suits a controller later |
| **BR-02:** licence, AI disclosure | Not required internally | Before any public build of this mode | Plus provenance for new assets |

### 14.2 The minimal prerequisite set [PROPOSED]

| # | Prerequisite | From | Accepted when |
|---|---|---|---|
| **PR-1** | Headless CI regression gate on the default branch | Audit P0-1 (BR-01, BR-42) | The logic subset runs green on every push |
| **PR-2** | Generic run state; mission-owned stages | BR-03 subset | DEADBAND's fingerprint, component state and checkpoint dumps are identical; `mission-fixture` passes |
| **PR-3** | Player kit as data; ammunition by type; one-weapon kits | BR-03 subset, BR-43 subset | DEADBAND unchanged; a test kit with only a pistol plays headless |
| **PR-4** | Roster archetypes; a minimal unit contract in the runner | BR-09, minimal | A stand-in non-Teslabot unit spawns, investigates, dies and restores from a checkpoint in a headless test mission |
| **PR-5** | Mission dressing overlay; station overrides | New | DEADBAND loads with no overlay and an identical fingerprint; a test mission hides a station and retexts a terminal |
| **PR-6** | Difficulty per mode; operation card from data | BR-03 (adjacent) | Both operations appear; DEADBAND's difficulty values are unchanged |

### 14.3 Not required first

* **Persistent saves (BR-08).** The mission is short.
* **The full Teslabot component split (BR-09).** Splitting the robot before the second unit exists means guessing at the abstraction. Let the infected show which pieces are actually shared, and only then extract them.
* **Briefing as data, beyond the operation card.** This mode deliberately has no briefing.
* **A new level, an offline navigation bake, threaded loading (BR-10).**
* **The DEADBAND Demo Slice (P1).** Recommended for DEADBAND, but not a technical prerequisite of this mode (sequencing: D-01).

### 14.4 Guardrails against speculative abstraction [PROPOSED]

* No generic "game mode framework", no entity-component system, no plugin architecture.
* A generalization of shared code is made only when two concrete users exist on that day. Anything only this mode needs is added beside the existing code, not abstracted.
* Prefer data on existing resources (`MissionDef`, `MissionSpawn`) over new class hierarchies.
* This mode's code lives in its own folders. DEADBAND's code paths change only at the named seams in §13.4.
* Every seam lands as a refactor with no change in behaviour before any feature uses it.

---

## 15. Proposed implementation roadmap

No dates and no milestone numbers. Complexity is relative (S < M < L < XL). The phases run in order except where noted.

| Phase | Name | Complexity | Risk | Player benefit |
|---|---|---|---|---|
| 1 | Shared foundations | M | Low–Medium | Indirect |
| 2 | Gray-box prototype | M–L | Medium | Internal: proves the loop |
| 3 | Minimum viable mode | L | Medium–High | The concept, demonstrable |
| 4 | Enemy behaviour depth | M | Medium | Variety and emergence |
| 5 | Animation and infected production | L–XL | High | Believability |
| 6 | First complete mission | L | Medium | The full experience |
| 7 | Audiovisual presentation | M–L | Medium | Premium feel |
| 8 | Replayability | M | Low–Medium | Longevity |
| 9 | Professional polish | M–L | Low–Medium | Reach and trust |

Phases 4 and 5 can run in parallel.

### Phase 1: Shared foundations

* **Objective:** make room for a second mode without changing the first.
* **Scope:** PR-1 to PR-6 (§14.2), plus the optional tier and kind on noise events and the derivation of the portal graph.
* **Dependencies:** the audit's P0 gate, at least P0-1, which is part of this phase (sequencing: D-01).
* **Complexity:** M. **Technical risk:** Low–Medium (shared code). **Player benefit:** indirect; DEADBAND's structure also improves (BR-03).
* **Acceptance:**
  1. DEADBAND's level fingerprint, component-state dump and the three checkpoint dumps are identical to the references.
  2. The `mission-definition` and `mission-fixture` runs pass.
  3. A headless test mission plays to completion with a pistol-only kit, a stand-in non-Teslabot unit and an overlay.
  4. The portal graph derived for Substation 9-B matches Appendix B.
  5. The CI gate is green.

### Phase 2: Gray-box prototype ("Can silence carry a game?")

* **Objective:** prove that the noise loop is tense and full of choices, with no art.
* **Scope:**
  * the six rooms of §18;
  * a stand-in infected (capsule or mannequin) with the states of §6.6, the Sleeper state, propagation with uncertainty, agitation, the basic moan chain and impact noise;
  * the takedown, shove and grab struggle; the attack limit (§4.4);
  * pistol and suppressor; flashlight; LISTEN; ammunition pickups; one throwable type; the lift key pickup;
  * the office as safe room; the lift finale;
  * a quick test of Light or Blade with placeholder arms (D-27);
  * a developer debug overlay; placeholder sound.
* **Dependencies:** Phase 1.
* **Complexity:** M–L. **Technical risk:** Medium (perception tuning). **Player benefit:** internal; decides whether the mode is worth more.
* **Acceptance:**
  1. Headless tests:
     * an unsuppressed shot in the pump station alerts listeners in the station and in rooms reached through open doorways, but not those behind two closed doors;
     * an infected behind a closed door investigates the door, not the source;
     * the moan chain stops at a closed door;
     * a takedown from behind emits only Tier 1;
     * fitting the suppressor lowers the shot's tier;
     * an impact on metal emits at the impact point.
  2. A scripted route completes the slice without firing a shot, and another with the knife only (no soft-lock).
  3. In owner sessions, every detection can be explained from the debug overlay or the logged cause.
  4. The owner's judgement: the decision to shoot feels weighty, and recovering from one loud mistake is possible and interesting. Record this as a go / no-go for Phase 3.

### Phase 3: Minimum viable mode

* **Objective:** demonstrate the concept convincingly, as defined in §18.
* **Scope:**
  * Phase 2 plus a first presentation pass: one infected body with 2–3 workwear variants; the minimum viable clip set through the authored animation path (§13.7); the Wanderer and Sleeper voice sets;
  * a lighting pass on the six rooms (darkness, beacons, flashlight);
  * the audio clarity prerequisites (dry cues, obstruction, voice priority);
  * minimal HUD and noise feedback; basic captions;
  * the operation card; telemetry events; a basic debrief.
* **Dependencies:** Phase 2 go; audit P0-7 (telemetry) and P1-3 (audio clarity).
* **Complexity:** L. **Technical risk:** Medium–High (animation, audio). **Player benefit:** high; a playable proof.
* **Acceptance:** §18.5.

### Phase 4: Enemy behaviour depth

* **Objective:** variety and emergence beyond a single archetype.
* **Scope:**
  * the Listener (§7.5); feeding and idle variety; drift (§6.9); masking (§6.4);
  * full distraction support (radios, alarms, machinery);
  * workwear sensitivity (§7.7);
  * tuning of the moan chain and the attack limit.
* **Dependencies:** Phase 3. Can run alongside Phase 5.
* **Complexity:** M. **Technical risk:** Medium. **Player benefit:** encounters stop repeating.
* **Acceptance:**
  1. Headless tests for the Listener's scream reach, wake rules and the floor-based masking thresholds.
  2. Telemetry shows the Listener's three outcomes (avoided, removed, used) all occurring across owner sessions.
  3. No DEADBAND change.

### Phase 5: Animation and infected production

* **Objective:** infected that are believable up close and in the dark.
* **Scope:**
  * the full first-mission clip set (§13.7) and the Listener's animation;
  * every workwear variant; levels of detail;
  * animation level-of-detail rules; paired-animation polish;
  * the asset provenance records.
* **Dependencies:** Phase 3 (pipeline); the sourcing decision (D-18).
* **Complexity:** L–XL. **Technical risk:** High. **Player benefit:** the largest single factor in whether the horror works.
* **Acceptance:**
  1. An owner review of a fixed tour of the six rooms on a GPU machine.
  2. A frame-time budget with the full population placed, on the reference machine and on one other GPU vendor.
  3. Provenance recorded for every new asset.

### Phase 6: First complete mission ("NIGHT SHIFT")

* **Objective:** the full 20–30 minute experience (§9.3).
* **Scope:**
  * the whole facility with the dressing overlay;
  * the objective web; power and masking; The Announcement and the PA; the card and safe rooms;
  * the full extraction;
  * three difficulty profiles (§11.2); one or two optional objectives.
* **Dependencies:** Phases 4 and 5.
* **Complexity:** L. **Technical risk:** Medium. **Player benefit:** the mode as intended.
* **Acceptance:**
  1. Playable from the menu to the lift on all three profiles.
  2. Completable without a shot.
  3. Telemetry from at least six owner sessions (two per profile) shows first-time durations, deaths per phase and restarts per safe room within targets set beforehand (the audit's method for DEADBAND, P1).
  4. Marker-based tests cover the objective chain.
  5. DEADBAND unchanged.

### Phase 7: Audiovisual presentation

* **Objective:** premium and deliberate.
* **Scope:**
  * a lighting pass per room with the colour script (§10.2);
  * the full vocal grammar and mix; the PA voice; the finale soundscape;
  * environmental storytelling across the facility;
  * the title card; the debrief presentation.
* **Dependencies:** Phase 6.
* **Complexity:** M–L. **Technical risk:** Medium (GPU review needed). **Player benefit:** atmosphere.
* **Acceptance:**
  1. An owner review of a fixed tour.
  2. A/B listening of positional cues in the reverb rooms.
  3. A visual check of light leaks and probe staleness in dark rooms.
  4. No regression in frame time against Phase 6.

### Phase 8: Replayability

* **Objective:** reasons to play again.
* **Scope:** seeded placement (§11.4); challenges (§11.5); local statistics and best results; a daily seed (D-22); seed entry [OPTIONAL]; the survival scenario as an exploration (DEFERRED by default).
* **Dependencies:** Phase 6.
* **Complexity:** M. **Technical risk:** Low–Medium. **Player benefit:** longevity.
* **Acceptance:**
  1. The same seed gives the same placement (a headless test).
  2. Every authored variant passes a navigation and no-soft-lock test.
  3. The debrief shows the seed and statistics.

### Phase 9: Professional polish

* **Objective:** ready for a public build of the mode.
* **Scope:**
  * accessibility: captions, hold or tap options, reduced flashing, feedback settings;
  * tuning from telemetry; a performance matrix;
  * texts ready for localisation;
  * licence and provenance (BR-02); controller support if decided (D-26); persistence if the story grows (BR-08).
* **Dependencies:** Phases 7 and 8; the audit's P3 items.
* **Complexity:** M–L. **Technical risk:** Low–Medium. **Player benefit:** reach and trust.
* **Acceptance:** the audit's P3 criteria applied to this mode; a full play-through with captions and no audio cue missed.

### The smallest convincing implementation

**Phases 1–3**, which is §18. The gray-box (Phase 2) is the cheapest decisive test. If it is not tense, stop or rethink before spending on animation.

---

## 16. Original creative contributions

### 16.1 Evaluation

Scale: 1 (low) to 5 (high) for player value, identity, replayability and feasibility. Development complexity is S, M or L; lower is cheaper.

| # | Idea | Player value | Identity | Complexity | Replayability | Feasibility | Recommendation |
|---|---|---|---|---|---|---|---|
| 1 | **Doors are valves:** propagation through the building, with perception parity | 5 | 4 | M | 4 | 5 | **Core**: prototype |
| 2 | **The Hum:** masking by machinery | 4 | 5 | S–M | 4 | 4 | First mission |
| 3 | **The moan chain:** audible alarm spread with an inhale tell | 5 | 4 | S | 4 | 5 | **Core**: prototype |
| 4 | **Quiet, not silent:** impact noise and ricochet decoys | 4 | 4 | S | 3 | 5 | **Core**: prototype |
| 5 | **The facility remembers:** agitation and drift | 4 | 4 | S–M | 5 | 4 | Minimum viable mode or first mission |
| 6 | **The Announcement:** the PA as a periodic event and a late lure | 4 | 5 | M | 4 | 4 | First mission |
| 7 | **LISTEN:** active listening stance | 4 | 3 | S | 2 | 5 | Prototype |
| 8 | **Readable senses:** workwear tells | 3 | 4 | S (art-bound) | 3 | 4 | First mission |
| 9 | **The Last Stand:** the opening lesson and uncertain bodies | 4 | 3 | S | 2 | 5 | Prototype |
| 10 | **Light or Blade:** the off-hand choice | 3 | 3 | M | 2 | 3 | [OPTIONAL], test in the gray-box |
| 11 | **When the grid returns, so do the machines** | 4 | 5 | L | 3 | 2 | [OPTIONAL], future |

### 16.2 The ideas

**1. Doors are valves** (§6.3). Sound travels the room graph. Each door's state decides how much passes, and the infected learn the doorway, not the player's position. Perception parity makes it fair: the same graph filters what the player hears.

* **Why it matters:** "close the door before you shoot" becomes a real tactic, and every door is a decision.
* **Cost:** a portal graph derived from the existing doors, plus one propagation per noise event.

**2. The Hum** (§6.4). Running machinery raises a room's noise floor and masks quieter sounds, for the infected and for the player.

* **Why it matters:** power becomes a *sound* resource as well as a light resource. That extends BREACH's power, light and sound coherence, which the audit calls a genuinely coherent stealth layer. Restoring power is a trade: move more freely, hear less.
* **Cost:** per-room floor data, read from the power state.

**3. The moan chain** (§6.8). Alarm spreads by audible vocalisation, one hop at a time, toward the one that moaned, not toward the player. An inhale tell lets a skilled player stop it.

* **Why it matters:** it replaces telepathic coordination with something diegetic, readable and interruptible. A mistake grows a local crowd rather than a global alarm. The player *hears* the consequence of their mistake spreading.
* **Cost:** small; it runs on the propagation system.

**4. Quiet, not silent** (§4.3). Suppressed shots are Tier 2 at the shooter, but the round makes its own noise where it strikes. Metal rings, concrete thuds.

* **A miss is a noise somewhere else:** sometimes a mistake, sometimes a tool. A **ricochet decoy** spends a scarce round to place a sound across the room.
* **It answers suppressor power creep** without durability bookkeeping.
* **Cost:** small. Impacts already know their surface (`weapon.gd:443-445`, `Fx.impact`).

**5. The facility remembers** (§6.9). Rooms keep a fading record of noise; idle infected drift toward it and stay.

* **Why it matters:** consequences outlive encounters. The route home is not the route in. Runs diverge naturally, which matters for replayability.
* **Cost:** a per-room value and a bias on idle wandering.

**6. The Announcement** (§9.3). When main power returns, the facility's PA system wakes and broadcasts automated evacuation messages on a schedule. Each one is a facility-wide noise that rearranges the infected. Later, the player can take over the PA as the night's biggest lure.

* **Why it matters:**
  * it is the strongest identity link: RELAY NINE as the voice of the facility, calm and indifferent;
  * it gives the mission a midpoint turn;
  * it turns a periodic threat into a planned tool by the finale.
* **Synergy:** the same audio system serves `ROADMAP_M6` B1 ("Relay Nine speaks").
* **Cost:** speakers as level markers, a scheduler and voice assets.

**7. LISTEN** (§6.10). A held stance: the player's own noise stops, the mix ducks, and distant and obstructed sounds come forward.

* **Why it matters:** silence becomes an active verb, and *Observe* in the owner's loop gets a button. No visual information, so it is not a wallhack.
* **Cost:** bus ducking and filtering.

**8. Readable senses** (§7.7). Workwear shows sensitivity: ear defenders hear less, a lowered welding visor sees almost nothing, hi-vis tape lights up in the beam.

* **Why it matters:** individual variation that the player can read at a glance, at almost no behavioural cost.
* **Cost:** costume variants and a few parameters.

**9. The Last Stand** (§5.2). The suppressor lies on a response-team member who was loud and lost: brass, a wrecked carbine, and bodies, some of them sleeping.

* **Why it matters:** it teaches the mode's central lesson without text, makes the suppressor's discovery dramatic, and introduces uncertain bodies at the moment the player most wants to hurry.
* **Cost:** dressing and placement.

**10. Light or Blade** [OPTIONAL]. The off hand holds either the flashlight (under the pistol) or the knife. Switching is quick, but never instant. Approach in the dark with the blade ready, or see with the light and need a moment to switch.

* **Why it matters:** a tactile micro-decision.
* **Risk:** viewmodel work, and the knife-or-light switch may feel fiddly.
* **Recommendation:** try it in the gray-box with placeholder arms before deciding (D-27).

**11. When the grid returns, so do the machines** [OPTIONAL]. A crossover. In SILENT OUTBREAK, DEADBAND's decommissioned robots stand in the Turbine Hall's charge bays (dormant units already exist). Restoring power wakes them, and they treat anything moving as a threat, including the infected.

* **Why it matters:** a third faction and emergent chaos that ties both modes together.
* **Cost:** high. The Teslabot targets only the player today, and both AIs would have to see each other.
* **Recommendation:** keep it for the future.

### 16.3 The strongest creative direction

**"The Sound Map."**

* **Ideas 1, 3 and 4 form the core:** sound shaped by the building, alarm spread by voice, and a suppressor that is quiet but honest.
* **Ideas 2 and 6 form the RELAY NINE identity layer:** the facility's power and voice reshape the soundscape.
* **Idea 5** carries consequence across the run.
* **Idea 7** gives the player an instrument to read it all.

Together they make SILENT OUTBREAK about **reading and playing a building's acoustics**, rather than about the infected as such. That is what distinguishes it from a generic zombie stealth game. It also makes the mode the natural partner of DEADBAND's light-and-power stealth.

### 16.4 Further optional ideas [OPTIONAL]

* **Noise-map debrief.** The run's noise history drawn over the facility plan, reusing the briefing's map renderer.
* **Outbreak runs** (§11.7) and challenge mutators (§11.5).
* **Radios and telephones** as switchable distractions.
* **Wading in the pump station's water channel:** a loud but hidden route.
* **Flashlight sensitivity:** a beam held on a dormant face rouses it.
* **A second SILENT OUTBREAK scenario** in a new, smaller and vertical level (the pumping station or relay tower that `ROADMAP_M6` C3 already proposes).

### 16.5 Rejected and deferred ideas

| Idea | Status | Reason |
|---|---|---|
| Crafting | [REJECTED] | The owner's rule; inventory work instead of decisions |
| Hunger, thirst | [REJECTED] | The owner's rule; maintenance, not tension |
| Stamina meter | [REJECTED] | Noise already limits speed |
| Grid or weight inventory | [REJECTED] | The owner's rule; counts are enough |
| Knife or suppressor durability | [REJECTED] | Bookkeeping; impact noise does the anti-power-creep job better |
| Infection timer after a bite | [REJECTED] | A fail timer contradicts "a mistake is a problem, not a sentence" |
| Brute, tank, exploder, spitter, armed infected | [REJECTED] | See §7.10 |
| Rifles or shotguns in the core mission | [REJECTED] | Drift toward an action shooter |
| Scripted jump scares | [REJECTED] | Pillar 5 |
| Perfect-knowledge hordes; telepathic alerts | [REJECTED] | Pillar 3; replaced by the moan chain |
| Detection by smell | [REJECTED] | Unreadable |
| Dragging or hiding bodies | [REJECTED] | Unnecessary: the infected do not investigate corpses. A deliberate simplification. |
| Escort or rescue objectives | [REJECTED] | AI companions break stealth readability |
| Procedurally generated levels | [REJECTED] | Seeded authored variants give replayability at a fraction of the cost |
| Multiplayer | [REJECTED] | Out of scope for the platform |
| A large on-screen noise meter | [REJECTED] | Replaced by a small, optional pulse |
| Runner (sight hunter) | [DEFERRED] | §7.6 |
| Barricades and door wedges | [DEFERRED] | Needs door state in checkpoints (BR-43) |
| Alternative exits | [DEFERRED] | Needs new geometry (D-16) |
| Survival scenario | [DEFERRED] | After seeds and the population system |
| Persistent saves, campaign | [DEFERRED] | BR-08; not needed at this length |
| Hiding spots (lockers) | [DEFERRED] | New content type; darkness and stillness first |
| A dedicated level | [DEFERRED] | After the mode proves itself on Substation 9-B |
| Controller support | [DEFERRED] | Audit BR-16 (D-26) |

---

## 17. Open design decisions

| # | Decision | Options | Recommendation | Needed by |
|---|---|---|---|---|
| D-01 | Sequencing against the audit's roadmap | (a) after the Demo Slice; (b) gray-box alongside the Demo Slice, after P0; (c) treat this mode as the audit's P2 second-mission and second-enemy proof | After P0; (b) or (c) | Before Phase 1 |
| D-02 | Relation to DEADBAND's story | Same night / alternate incident / unrelated | Alternate incident, no canon dependency | Phase 3 |
| D-03 | Cause of the outbreak | Shown / hinted / never addressed | Hinted at most; never explained in play | Phase 6 |
| D-04 | Player character | Security officer / response operator / technician | Night-shift security officer | Phase 2 |
| D-05 | Player-facing name for the infected | "Infected" / "NON-RESPONSIVE PERSONNEL" in system voice / other | System voice uses "NON-RESPONSIVE PERSONNEL" | Phase 3 |
| D-06 | Starting room and suppressor room | Office → pump station / alternatives (§5.1) | Office → Pump Station 2 | Phase 2 |
| D-07 | Starting rounds, totals, population, head-shot rules | Set by telemetry | Keep "Bullets < Infected" as a hard rule; tune the rest | Phases 3 and 6 |
| D-08 | Handling penalty for the pistol suppressor | None / small, like the rifle's / none but impact noise | No damage penalty; impact noise is the honest cost | Phase 2 |
| D-09 | Roster of the first mission | Wanderer + Sleeper / + Listener / + Runner | Wanderer + Sleeper + Listener | Phase 4 |
| D-10 | Doors and the infected | Can idle infected open doors quietly? Can anything break a locked door? | Idle: no. Pursuing: push. Agitated: batter. Locked: holds | Phase 2 |
| D-11 | Flashlight battery | None / slow drain / difficulty-dependent | None | Phase 2 |
| D-12 | Health model | Segments / full regeneration / medical supplies only | Segments | Phase 3 |
| D-13 | HUD defaults: noise feedback, objective text, crosshair | §10.6 | Feedback Minimal on QUIET; objective on demand; a minimal dot | Phase 3 |
| D-14 | Map | None / found evacuation plan / always | Found plan; optional | Phase 6 |
| D-15 | Finale population | Finite census only / pre-placed dormant groups / spawned waves | Census plus pre-placed groups (for example, a dormant group that the lift wakes); no spawned waves | Phase 3 |
| D-16 | Alternative exits | Routes to the lift only / new geometry for a second exit | Routes only, until a dedicated level | Phase 6 |
| D-17 | Gore and target age rating | | Restrained, evidential | Phase 5 |
| D-18 | Sourcing animation and characters; policy on AI-generated assets and disclosure | Commission / licensed library / motion capture / AI-assisted | Decide before Phase 3; follows BR-02 | Phase 3 |
| D-19 | Music; audio logs | Absence / agitation drone / score; audio logs yes or no | Absence plus an optional drone; no audio logs | Phase 7 |
| D-20 | Difficulty names and count | CAUTIOUS · QUIET · DEAD SILENT, or others | Three levels; names open | Phase 6 |
| D-21 | Save model and safe rooms | In-memory checkpoints / persistent | In memory; which rooms are safe rooms is a level decision | Phase 6 |
| D-22 | Scope of seeded runs | None / seeded middle / daily seed / seed entry | Seeded middle, then a daily seed | Phase 8 |
| D-23 | Does DEADBAND adopt the shared improvements? | Propagation hearing, impact noise, audio obstruction | Obstruction yes (audit §8); the rest only after a DEADBAND playtest | Phase 3 |
| D-24 | Mode-aware key bindings | Shared physical keys with mode meanings / separate actions | Shared keys, mode labels | Phase 3 |
| D-25 | Names: "SILENT OUTBREAK", "NIGHT SHIFT" | Trademark search, as BR-02 already advises for the project | Search before any public build | Phase 9 |
| D-26 | Controller support for this mode | | Defer with audit BR-16 | Phase 9 |
| D-27 | Light or Blade | Prototype / reject | Prototype in the gray-box | Phase 2 |

---

## 18. Recommended minimum viable game mode

### 18.1 Definition

**The Six-Room Slice** (a working name): the smallest build that convincingly demonstrates SILENT OUTBREAK. It is Phases 1–3 of the roadmap, with the whole player journey (Awakening to Extraction) compressed into six rooms of Substation 9-B.

### 18.2 Space

* **Rooms in play:** Security Office 9-B, Pump Station 2 (floor and gallery), Service Tunnel S-2, Service Corridor C, the Crawlway, and the Loading Dock with Freight Lift 2.
* **Sealed:** D3 (to the Turbine Hall) and D7 (to the Data Centre); the jammed shutter between the Turbine Hall and the dock stays as it is (crouch-only; units cannot path through it), but the overlay blocks it for the player too, so that the slice stays six rooms. The rest of the facility is **audible but unreachable**: groans and battering behind locked doors. That is atmosphere at no cost, and a promise of the full mission.

### 18.3 Flow

1. **Awakening** in the office: the battering on D2, LISTEN at D8.
2. **First Contact** in the pump station: the feeding infected.
3. **The Last Stand** on the gallery: uncertain bodies.
4. **Silent Advantage:** fit the suppressor; the proving ground in the tunnel.
5. **The facility, in miniature:** recover the lift key (a single objective pickup, not a keycard system) from Service Corridor C, where the door-batterer and its group are. Reach it through the tunnel, or the long way, through the crawlway and the dock.
6. **Extraction:** call Freight Lift 2. The noise brings the corridor's infected through D1 and draws the Turbine Hall's pre-placed group to the jammed shutter, where they crowd and claw but cannot pass. Hide in the crawlway, or hold your nerve, and board.

### 18.4 Contents

| In | Out |
|---|---|
| Wanderer; the Sleeper state; 2–3 workwear looks | Listener, Runner |
| Noise tiers, propagation, uncertainty, agitation, the basic moan chain, impact noise | Masking, drift, the PA |
| Knife takedown, shove, grab struggle; the attack limit (§4.4) | Light or Blade (gray-box only) |
| Pistol, suppressor, ammunition pickups, one throwable type; the lift key (one objective pickup) | Keycards, crowbar, evacuation plan |
| Flashlight; LISTEN; noise feedback; basic captions | Seeds, challenges |
| The office as safe room; checkpoint at the suppressor | Several difficulty profiles (one profile, QUIET) |
| The lift finale | Persistent saves |
| First-pass lighting and audio; the minimum viable clip set | Final art |
| Operation card; telemetry events; a basic debrief | Survival scenario |

### 18.5 Acceptance criteria

1. Playable from the main menu's operation card to boarding the lift.
2. First-time owner runs land in about 10–15 minutes, measured by telemetry.
3. It can be completed with **zero shots fired**, and with the **knife only** (scripted, marker-based routes).
4. The headless tests of Phase 2 pass, plus a test that the lift call converges the infected on the dock through the expected portals.
5. In at least six owner sessions:
   * every death and every detection has a logged, explainable cause;
   * in a share of the sessions the owner sets beforehand, at least one loud mistake was made **and survived** ("a mistake is a problem, not a sentence", measured).
6. **DEADBAND is unchanged:** identical fingerprint, component state and checkpoint dumps; CI green.
7. On the reference machine at High, frame time with every infected of the slice placed is no worse than in DEADBAND's busiest scene (measured, with a second GPU vendor if available).

### 18.6 What it proves, and what it does not

**It proves:**

* the core loop;
* the weight of the pistol and the suppressor milestone;
* sound through doors, and imperfect knowledge;
* the contrast of a loud finale;
* the architecture seams, with DEADBAND unharmed.

**It does not prove:**

* long-form pacing over 20–30 minutes;
* variety between archetypes;
* final art quality;
* replayability.

Those are the job of Phases 4–8.

### 18.7 Why this is the right first build

* It uses only existing geometry (plus overlay dressing, such as the shutter blocker) and existing loud machinery.
* It needs only the narrowest prerequisites.
* It is small enough to abandon cheaply if the loop does not work.
* It is large enough to contain every beat the owner described: isolation, the knife, the dangerous pistol, the adjacent-room suppressor, the facility, the escape.

---

## Appendix A: Source references

At commit `8a3a6ec`.

| Topic | Reference |
|---|---|
| Noise signal and emitter | `scripts/core/game.gd:6`, `:92` |
| Mission-specific run state | `scripts/core/game.gd:12` |
| Room lighting state | `scripts/core/game.gd:112-123` |
| Robot vision | `scripts/ai/teslabot.gd:398-442` |
| Robot hearing (spherical, exact position) | `scripts/ai/teslabot.gd:445-469` |
| State-change cues (servo, hydraulic) | `scripts/ai/teslabot.gd:525-542` |
| Dormant units and waking | `scripts/ai/teslabot.gd:225-268` |
| AI level of detail; animation level of detail | `scripts/ai/teslabot.gd:883-889`, `:978` |
| Squad alert radius and alert | `scripts/ai/director.gd:16`, `:105-111` |
| Player kit built by name; switching; loadout on the first weapon | `scripts/player/player.gd:184`, `:296`, `:255-257` |
| Footstep noise by stance and surface | `scripts/player/player.gd:781-804` |
| Kick (door breach) | `scripts/player/player.gd:854-870`, `scripts/level/door.gd:163-175` |
| Night-vision battery | `scripts/player/player.gd:59-60` |
| Weapon data; pistol without slots; suppressor modifiers | `scripts/player/weapon_defs.gd:24`, `:52`, `:57`, `:77` |
| Shot noise; reload noise | `scripts/player/weapon.gd:451`, `:348` |
| Hit contract (`meta("bot")`, `take_damage`); impacts | `scripts/player/weapon.gd:435-445` |
| Door noise; door checkpoint state (lock only) | `scripts/level/door.gd:143`, `:175`, `:41-46` |
| Breaker noise | `scripts/level/breaker.gd:59` |
| Steam purge noise | `scripts/level/expansion_state.gd:87` |
| Ammunition cache by weapon index; rummage noise | `scripts/level/objects/ammo_cache.gd:44-77`, `:88` |
| Room beds muffled through walls | `scripts/level/level.gd:263-282` |
| Runner spawns a Teslabot; ammunition restored by index | `scripts/mission/mission_runner.gd:154`, `:470-479` |
| Lift call noise | `scenes/levels/substation_9b/substation_9b_mission.gd:369` |
| Operations panel shows one mission | `scripts/ui/main_menu.gd:17`, `:343` |
| Difficulty table (behaviour, never health) | `scripts/core/difficulty.gd` |
| Suppressed pistol recordings | `assets/audio/pistol_shot_suppressed_0..2.wav`; sources in `docs/SOURCES_AUDIO.md` |

## Appendix B: Room graph of Substation 9-B

Derived from the room bounds (`RoomVolume.bounds`) and the door transforms in `scenes/levels/substation_9b/rooms/*.tscn`. Sampling either side of each door's centre finds exactly two different rooms (the method `Director.setup_doors()` already uses), so the derivation is unambiguous. Room bounds overlap slightly at some shared walls (for example Relay Control and the Switchgear Hall near D11), so an exact on-the-boundary test would not work.

| Door | Position (x, z) | Connects |
|---|---|---|
| D1 | (6.79, 0) | Service Corridor C ↔ Loading Dock |
| D2 | (6, −9.21) | Service Corridor C ↔ Security Office 9-B |
| D3 | (9, −11.71) | Service Corridor C ↔ Turbine Hall |
| D4 | (13.29, −26) | Data Centre ↔ Turbine Hall |
| D5 | (21, −32.71) | Data Centre ↔ Relay Control |
| D6 | (27.29, −26) | Relay Control ↔ Turbine Hall |
| D7 | (9, −29.71) | Data Centre ↔ Service Corridor C |
| D8 | (−6, −7.71) | Security Office 9-B ↔ Pump Station 2 |
| D9 | (6, −29.21) | Service Corridor C ↔ Service Tunnel S-2 |
| D9b | (−6, −29.21) | Service Tunnel S-2 ↔ Pump Station 2 |
| D10 | (32, −18.71) | Turbine Hall ↔ Switchgear Hall |
| D11 | (33, −28.71) | Relay Control ↔ Switchgear Hall |

**Passages without a hinged door** (these need the override list):

| Passage | Connects |
|---|---|
| The shutter (room `passage`) | Turbine Hall ↔ Loading Dock (jammed half-open, crouch-only; units cannot path through it) |
| The crawlway | Loading Dock ↔ Pump Station 2 (units cannot path through it) |
| Blast door B-9 | Data Centre ↔ Antechamber (a mission object, not a `Door`) |
| Open boundary | Antechamber ↔ Relay Nine Core |

## Appendix C: Glossary

| Term | Meaning |
|---|---|
| Agitation | An infected's (and the facility's) level of arousal; raised by stimuli, falls with quiet |
| Census | The finite, placed population of a run |
| Drift | Idle infected moving toward, and staying near, places where noise was made |
| Floor | A room's ambient noise level, which masks quieter sounds |
| LISTEN | The player's listening stance |
| Moan chain | Alarm spreading from infected to infected by audible vocalisation |
| Perception parity | The same propagation model decides what the infected hear and how the player hears them |
| Portal | A doorway or passage between two rooms, carrying its door's state |
| Proving ground | A situation placed straight after a new tool, where that tool is elegant |
| Sleeper | Any infected in the dormant state |
| Tier | One of five levels of emitted loudness (§6.2) |

## Look (second pass, not yet seen in the running game)

| Part | How | Where |
|---|---|---|
| The infected | One skinned body on 14 bones, sculpted in code and baked to 2K maps; two faces, a jaw that moves, vest / helmet / hair, clothes and skin drawn from the spawn id | `tools/outbreak/sculpt.py`, `build_infected.py`, `infected.gdshader` |
| Wounds | The last three hits show on the body, in and out, and stay on the skin | `infected.gd` `_mark()`, `infected.gdshader` |
| Eyes | Throw the flashlight back | `infected_eye.gdshader` |
| Blood | Spray on the wall behind a hit, drops on the floor, a pool that spreads under the dead; at most 48 fresh decals. Old blood at the infected's posts, the same in every run | `gore.gd`, `tools/outbreak/build_decals.py` |
| Picture | Colder and darker without mains power, denser air, vignette and grain; some lamps flicker when the power is back. Only in this mission's own Environment copy | `night_shift_mission.gd`, `night_grade.gdshader` |
