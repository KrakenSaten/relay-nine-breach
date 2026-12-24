# Editing the level

Substation 9-B is a set of Godot scenes. Open
`scenes/levels/substation_9b/substation_9b.tscn` in the Godot 4.7.2 editor to
see the whole facility; open a room scene to work on one room. Nothing in
`scripts/` has to change to move, add, remove or re-label things.

The code that originally built the level is kept under `tools/legacy_level/`
for comparison only. It is not what the game loads and it is not in an
export. Do not run its bake tool unless you mean to throw the scenes away
(see the end of this page).

## How the scenes are laid out

```
scenes/levels/substation_9b/substation_9b.tscn      the level
  NavRegion        navigation; the mesh is baked when the level loads
  Dynamic          empty; objects created during play are added here
  dock … core      13 room scenes (scenes/levels/substation_9b/rooms/)
    Static         walls, floors, props with collision: what units walk around
    Dynamic        doors, terminals, panels, breakers
    Fixtures       lamps, signs, decals, non-colliding dressing
  Markers          named places (LevelMarker)
  Cover            obstacles the squad AI takes cover behind (CoverSource)
  Spawns           garrison posts and patrol routes (SpawnPoint)
  Ambience         room ambience loops (AudioBed)
scenes/components/                                  reusable objects; rooms hold instances
scenes/levels/substation_9b/materials/              the level's materials, one file each
```

Everything under a room's `Static` node is navigation source. Move a crate
there and units path around its new position at the next load.

## Components

Every interactable and every lamp with a fixture is an instance of a scene in
`scenes/components/` (the list is in `scenes/components/README.md`). To add
one, instance its scene into the room (`Dynamic` for interactables, `Fixtures`
for lamps) and set its properties in the inspector.

* What the object shows follows its properties when the game starts: a
  terminal's screen shows its `title`, a room breaker's plate shows its
  `room`, a door's lamp shows `locked`, an ammunition cache shows its stock.
  These scripts are not `@tool` scripts, so the 3D view in the editor keeps
  showing the component's default text until the game runs.
* Some instances differ from their component scene inside (a lamp's colour and
  range, the bracket of a wall lamp). Those instances have *Editable Children*
  switched on in the room scene, and the differences are stored there. To
  change such a value on another instance, right-click it, enable *Editable
  Children*, and edit the child.
* A lamp (`LightFixture`) has a `room` property: the room whose breaker
  switches it. The parts that go dark with the room are in the group
  `room_switched` inside the component scene. To re-aim a lamp, rotate or move
  the fixture; to change the light, edit the light node inside it.

## What the mission knows by name

The mission refers to objects by name (doors `D1` … `D11` and `D9b`, the
console, the lockdown panel, the breakers, the capacitor stacks, the caches,
and some lights); `docs/MISSIONS.md` describes the mission side. A node is
known under a name through its metadata
`level_refs`, an array of strings such as `level/doors/D3` or `ex/breakers/0`.
The existing tags start with a running number and a bar
(`000012|level/doors/D3`); the number keeps the order in which the old code
registered things. A tag you add by hand needs no number and is applied after
the numbered ones, in scene order.

Objects the mission does not know by name need no tag: a new terminal, room
breaker, lamp, prop, cover source or ambience bed works as soon as it is in
the scene. A new door is the exception: it needs a tag `level/doors/<id>` to
be in the level's door list, which is what the units' door handling, the
swing fitting at load and the briefing map read.

A new level names its mission objects freely: a tag `station/<id>` makes a
node `Level.station("<id>")`, and `area/<id>` makes an `Area3D`
`Level.area("<id>")`. Substation 9-B's objects keep their original tags.

## Markers, cover, garrison posts, ambience

| Node | Script | What to edit |
|---|---|---|
| `Markers/*` | `LevelMarker` | A named place; `id` is what the mission asks for. Position, and rotation where a facing is used (`player_start`, `respawn/*`, the wall beacons `beacon/*`). `data` holds what else belongs to the place (`mount`, `omni` on a beacon). A series is numbered without gaps: `alarm/0`, `alarm/1` … |
| `Cover/*` | `CoverSource` | An axis-aligned box: the node's position is its low corner, `size` its extent. Drawn in the editor only. Cover points are generated around it at load. A cover box does not follow the prop it was made for: move both. |
| `Spawns/Spawn_*` | `SpawnPoint` | Where a unit of the mission's roster stands: position, `facing`, `patrol` corners. `id` is the name the roster uses. Move the node and the unit starts there. |
| `Spawns/Post_*` | `SpawnPoint` | The ten posts of the original garrison list (no `id`). Nothing spawns from them; they remain because the comparison with the stage 0 references counts them. |
| `Ambience/*` | `AudioBed` | Position, `room`, `stream` (a file name in `assets/audio/` without `.wav`) and `volume_db`. `detail` and `detail_db`: a second loop of another length over the first. `powered`: quieter when the room's breaker is off. `life` and `life_gap`: small noises now and then (names from `RoomLife.KINDS`, separated by commas); they have no effect on enemies. |
| `<room>/Fixtures/Reverb_<room>` | `Area3D` | The room's reverb zone. Its bus is in the node's metadata `reverb_bus` (`Rev_Small`, `Rev_Hall`, `Rev_Dock`, `Rev_Servers`), not in the *Reverb Bus > Name* property: those buses are created when the game starts, the editor does not know them, and it empties the property on every save. |

The order of the children of `Cover` and `Spawns` is the order the game uses.

Three things the game itself reads from a level (`GameRoot`), so that it
needs to know no facility:

| What | Where | Meaning |
|---|---|---|
| `ambience_loop`, `ambience_db` | properties of the level root | a looping sound heard everywhere, and its volume |
| marker `fx/debris_field` | `Markers/FxDebrisField` | the volume in which debris particles land on floors and props: the marker is its centre, `data.size` its extent. Without it, the bounds of all rooms are used |
| markers `dust/0`, `dust/1` … | `Markers/Dust*` | dust in the air of a large room: the marker is the centre, `data.size` the volume, `data.amount` the particle count |

## What the operator can walk up and climb

Since M5.3B the player walks up ledges of at most 0.40 m without a jump and
climbs, with Jump, onto obstacles whose top is 0.55 to 1.35 m above the feet
when the top is roughly level and there is room to stand or crouch on it.
Doors and moving bodies are never climbed. To keep the player off a prop,
give its collision body the meta `no_mantle` (any value). A kerb, pallet or
door sill meant to stop the player has to be higher than 0.40 m.

## Rules the checks enforce

* **No packed arrays on nodes.** Do not give a node's script a stored
  `PackedStringArray`, `PackedVector3Array` or similar, and do not store one in
  node metadata. Godot 4.7.2 drops packed-array script properties of nodes
  when an export converts a text scene to binary: the editor shows the value,
  the exported game has lost it. Use `Array[String]`, `Array[Vector3]`, …
  `tools/validate.ps1 -Set regression` checks this (`scene-lint`).
* **A stored reference to another node stays inside one room scene.**
* **Model meshes are referenced, not copied.** Use the mesh files under
  `assets/models/meshes/`.

## After an edit

An edit to the level is a change the regression set is built to notice:

```powershell
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression
```

The fingerprint, component-state and golden-capture runs will report exactly
what changed. If that is the change you meant, and only that, record new
references for the scene-based level and commit them with the edit:

```powershell
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set regression -RecordBaseline
```

Expect the captures of the three large halls to move a little after any
change to a light, also one in another room: which lights get the large
shadow-map slots depends on the whole set of lights
(`docs/REPORT_M52_STAGE2.md`, section 5).

This writes `validation/baseline/substation_9b/scene_level/`. The stage 0
references next to it are frozen and are never written; after an intended
edit the lineage runs against them (`fingerprint-lineage`, `golden-lineage`,
`cross-*`) will fail by design, because the scenes no longer match what the
old code builds. `validation/README.md` says how to retire them.

## The legacy builder and bake tool

`--level=procedural` (editor only) builds the level in code as it was built
before the conversion. `-- --bake-level` runs that code and **overwrites the
scenes and component scenes with its result, discarding every edit made in
the editor.** It exists so the conversion can be inspected and repeated, not
as a way of working.

## The surface station

`scenes/levels/surface_station/` is a second level, made the same way (nine
rooms, two of them out of doors: `roof` and `yard`) with one scene more: `exterior.tscn`, everything seen through the windows.
None of it has collision; the player gets as far as the parapet and the fence.

* `tools/surface/build_level.py` wrote the first version of the scenes. **The
  scenes are the source now: running it again replaces them.**
* `tools/surface/build_exterior.py` (Blender) makes
  `assets/models/surface_exterior.glb`: cliff, mountains, antenna hill, deck,
  icicles, drift. It is modelled in level space and stands at the origin. It also
  makes `surface_grounds.glb`: what stands on the roof and in the yard. Each of the
  two rooms holds the whole file and hides the parts that belong to the other.
* `tools/surface/build_furniture.py` makes the furniture (`surface_mess.glb`,
  `surface_bunk.glb`, `surface_gear.glb`): one file per room, one mesh per material,
  placed in level space. Its colliders are boxes in the room scenes.
* `tools/surface/build_textures.py` makes the snow, rock, frost and track textures.
  Snow, cliff and mountains share one shader (`shaders/snow_ground.gdshader`).
* The sky is a sphere with a shader (`shaders/aurora_sky.gdshader`), not a `Sky`
  resource: a moving sky would make the engine rebuild its light maps every frame.
  It needs a camera that sees 4 km; the mission sets that.
* Nodes tagged `station/<id>` keep their state in checkpoints like the named
  objects of Substation 9-B.
* The regression set (fingerprint, golden pictures) covers Substation 9-B only.

### The arms locker

`station/locker` in the arrival hall (`scripts/outbreak/arms_locker.gd`; model `tools/outbreak/build_locker.py`). The
code is drawn for each run and hangs at the marker `code_note` in the mess (`scripts/outbreak/code_note.gd`). `shells`,
`rounds` and `heals` on the node set what it holds; the difficulty scales the ammunition. The steel round it is a set
of `Locker` bodies in the room's scene: move them with it. The weapons come from `tools/outbreak/build_weapons.py`,
the sounds and the cracked glass from `tools/outbreak/synth_weapons.py`.

The basement has one too, in both modes: `kind` heavy, on the south wall of the dock (`rooms/dock.tscn`), with the
RN-60 machine gun, belts, rounds and first aid. Its code hangs beside breaker A in the switchgear hall (marker
`code_note` in `substation_9b.tscn`). Both lockers are run by `scripts/outbreak/locker_kit.gd`.

## The dressing of Substation 9-B

`scenes/levels/substation_9b/dressing.tscn` holds what lies on the walls, under the ceilings and along the floors:
panel joints, dirt, purlins, sprinkler pipe, cable, conduits, cabinets, floor lines, and some wall lamps. It has no
colliders and is no navigation source. **It is generated:** after moving a wall, a door or anything by a wall, run
`blender -b --factory-startup -P tools/substation/build_dressing.py` and import again; changes made by hand in the
scene are lost then. `ROOMS` in that script sets the amount per room. `tools/substation/build_textures.py` makes the
dirt and paint textures. The large patches of damp are the detail layer of the wall, floor and ceiling materials,
which the surface level shares. To see the level without the dressing, hide the node `Dressing`.

The locker, the dressing and the lamps change the level fingerprint and the golden pictures: record the regression
baseline again after looking at the level (`tools\validate.ps1 -Set regression -RecordBaseline`; this starts the game).
