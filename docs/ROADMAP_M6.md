# M6 roadmap: content expansion

Direction only. Scope, order and sizes are proposals for the owner to cut.

> **Since the 2026-12-14 audit** the owner sequences M6 as M6.0 Engineering
> Foundation, M6.1 Gameplay & Immersion, M6.2 Visual Excellence and M6.3
> DEADBAND Demo. M6.0 is recorded in
> [milestones/M6.0_ENGINEERING_FOUNDATION.md](milestones/M6.0_ENGINEERING_FOUNDATION.md);
> the audit's backlog ([PRIORITIZED_BACKLOG.md](audits/2026-12-14/PRIORITIZED_BACKLOG.md))
> refines the tracks below. The tracks are kept as written.

After M5 the game has one mission, one enemy, two guns and a foundation that
can finally take more. M6 spends that foundation on four things, in this
order of value: how the game looks, how it sounds and feels to be inside,
more missions, and more variety inside a mission.

What must survive every item: the Teslabot damage model, telegraphed arc
attacks, the noise-and-power stealth model, the looping facility layout, the
DEADBAND briefing, and the premise that the facility itself is the enemy
(`docs/AUDIT_0.4.5.md`, section 7).

## What M5.2 makes possible

| Before | Now |
|---|---|
| A level was 2,600 lines of coordinates | Rooms are scenes; a prop, a light or a sign is moved in the editor |
| An interactable was built in code | 17 component scenes with exported properties |
| The mission was one script tied to one facility | `MissionDef` + `MissionRunner`; a second mission needs a level scene, a definition and, if it has set pieces, one script (`docs/MISSIONS.md`) |
| Startup was written for Substation 9-B | `GameRoot` loads the level and mission a definition names |

What it does not give yet: a mission-select screen, save games, more than one
enemy class, a baked navigation mesh, occlusion culling. Those are listed
below where they are needed.

## Track A: graphical quality

The audit's list of what looks inexpensive (section 6) is the work list.

| # | Item | Notes |
|---|---|---|
| A1 | Screens and consoles | Every screen is a blank cyan rectangle. Animated shader screens with content per station: status, waveform, countdown, lockdown state. Small, visible everywhere |
| A2 | Hero machinery | The turbine is a banded cylinder; the switchgear is one cabinet repeated. Three or four modelled hero pieces (turbine, transformer, relay array, breaker cabinet variants) through the existing GLB pipeline |
| A3 | Wall and floor break-up | Large flat-shaded boxes under uniform haze. Trim sheets, decals, cable runs, floor markings; fog density per room instead of one global value |
| A4 | Lighting pass per room | Now possible in the editor. One key idea per room; fewer, better shadowed lights. Each room is one pull request with re-recorded references |
| A5 | Occluders and a light budget | About 97 lights, 29 with shadows, 5,900 draw calls in the High benchmark and no occlusion culling. Room-shell occluders (planned as stage 5 work) before more geometry goes in |
| A6 | Oriented colliders for rotated props | Audit defect 13; needed before dense dressing |
| A7 | Teslabot variants | One colourway today. Paint and wear variants per unit role, readable at distance |
| A8 | Effects | Arc and overload effects are strong; add heat haze, sparks with lit decals, steam volumes that read as volume |

Order: A5 and A6 first (they are what keeps the rest affordable), then A1
(cheapest visible gain), A4 room by room, A2, A3, A7, A8.

Acceptance for the track: a fixed tour of captures before and after;
frame time on the reference machine not worse than before at High.

## Track B: atmosphere

| # | Item | Notes |
|---|---|---|
| B1 | Relay Nine speaks | The antagonist has no voice. Short synthetic lines at the mission's turns (lockdown released, upload detected, override rejected, core exposed, blackout). The runner already has the hook: every one of those is a trigger |
| B2 | Relay Nine acts | "The facility is the enemy" is mostly set dressing. Reactive events driven by the same triggers and by noise: doors that seal behind the player, lights cut in the room the player was last heard in, units rerouted. As data: a new wave order and a small set of `MissionScript` helpers |
| B3 | Music | None today. Layered stems switched by game state (infiltrate, alert, hold, extract); two minutes of material is enough for one mission |
| B4 | Sound occlusion and robot vocalisation | Gunfire and footsteps through walls are unfiltered; robots have one chirp |
| B5 | Human traces | Five text terminals are the only sign of people. Environmental storytelling per room: abandoned work, barricades, the last shift's notes; terminals with a read state that feeds the briefing |

Order: B1 and B3 together (they change the feel of every existing minute),
then B2, B5, B4.

## Track C: additional missions

A second mission is the proof of the M5.2 work and should be scoped to prove
it, not to be the best mission.

| # | Item | Notes |
|---|---|---|
| C1 | Mission 2 in the same facility | Different entry, different objectives, different roster, night shift lighting. Needs only a new `MissionDef`, a script, some markers and spawn points. Target: under one week. Finds the gaps in the runner before a new level multiplies them |
| C2 | Mission select and results | A menu that lists `MissionDef` resources; results per mission. Needs the briefing to read its texts and map annotations from the definition (today they are written for DEADBAND) |
| C3 | Mission 3 in a new level | A smaller, vertical site (a pumping station or a relay tower) built in the editor from the component library. Target: under three weeks. Proves rooms, components, markers and the bake-free pipeline |
| C4 | Disk checkpoints | `Game.checkpoint` lives in memory. Components already save and load their state; write it to disk with a version field |
| C5 | Briefing as data | Per-mission briefing pages, map routes and markers in the definition |

Order: C1, C5, C2, C4, C3.

Dependencies: C2 needs C5. C3 wants A5 and A6. A baked navigation mesh
(stage 5) shortens load times once there are several levels.

## Track D: gameplay variety

| # | Item | Notes |
|---|---|---|
| D1 | Enemy base class with data-driven stats | One class with constants; the director reads its private fields. Split a base unit from the Teslabot, stats as a resource. Prerequisite for D2 |
| D2 | Two archetypes | A slow shielded unit that must be flanked or overloaded from behind, and a fast light unit that hunts by sound. Both reuse the functional-damage idea |
| D3 | Difficulty levels | Perception ranges, attack tokens, damage, checkpoint generosity, as one resource per level |
| D4 | Encounter variation | Alternative rosters and patrol sets chosen at mission start from the definition; a seed shown on the results screen |
| D5 | A throwable and a melee option | A noise-maker or EMP charge fits the stealth model better than a grenade; a melee strike for the optic |
| D6 | Optional objectives with consequences | Cutting a room's power, purging steam, reading a terminal change later stages (fewer units, an open route) |

Order: D1, D3, D4 (cheap and multiply everything else), D2, D5, D6.

## A possible cut for the first M6 milestone

If M6 has to be one milestone before it is four tracks:

* A5, A6, A1, and A4 for two rooms;
* B1 and B3;
* C1 and C5;
* D1, D3 and D4.

That is: the facility looks and sounds like one place with a mind, there are
two missions in it, and each plays differently on a second run.

## Risks

| Risk | Effect | Mitigation |
|---|---|---|
| Art volume outruns the performance budget | Frame time regresses | A5 first; a benchmark gate on every art pull request |
| Reference churn | Every visual change re-records captures | Expected: the lineage runs are retired at the first intended edit (`validation/README.md`); scene-level references are re-recorded per pull request |
| Second mission exposes runner gaps | Rework | C1 before C3 |
| Audio and voice licensing | Shipping blockers | Per-file licence evidence in the repository from the first asset (`docs/LICENSING.md`) |
| One machine, one driver | False confidence | A second GPU vendor in the loop before C3 ships |
