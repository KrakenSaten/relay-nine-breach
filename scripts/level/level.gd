class_name Level
extends Node3D
## A loaded facility: the one surface the mission, the squad AI, the player and
## the tests use, whichever way the level came to exist.
##
##   BakedLevel     the facility as Godot scenes (scenes/levels/, baked_level.gd).
##                  This is the level the game ships and the one to edit.
##   LevelBuilder   the code that originally built Substation 9-B, kept under
##                  tools/legacy_level/ for comparison. Not part of an export.
##
## This class holds what both share: the references and data other systems
## read, navigation (bake, door blockers, rebake), cover-point generation,
## room ambience, component state for checkpoints, and the small geometry
## helper the mission still uses for its emergency beacons. It contains no
## facility-specific values.
##
## Contract for code outside scripts/level/: use the accessors at the bottom
## (door, station, marker, ...) or the fields declared here. Nothing outside
## may depend on how the nodes below this one are arranged.

## Nodes carrying this meta are created at run time and are never baked.
const RUNTIME_ONLY := "runtime_only"

var nav: NavigationRegion3D
var dyn: Node3D
var doors := {}
## Filled at load: by BakedLevel from the CoverSource, SpawnPoint, AudioBed
## and LevelMarker nodes of the scenes, by the legacy builder in code.
var cover_props: Array = []   # AABBs for cover generation
var spawns: Array = []        # {pos, patrol, group}
var markers := {}             # id -> Transform3D (see marker())
var marker_data := {}         # id -> Dictionary: what a marker carries besides its place
var spawn_points := {}        # id -> {pos, face, patrol} (see spawn_point())
var stations := {}            # id -> Node: mission objects by a free name (see station())
var areas := {}               # id -> Area3D (see area())
var console: Node3D
var player_start := Transform3D(Basis(), Vector3(8, 0.05, 11))
var extraction_pos := Vector3(3.0, 0, 11.8)
var extraction_area: Area3D
var beacon: OmniLight3D
var room_lights := {}
var expansion: ExpansionState
var _nav_blocks := {}
## Randomness used while building (cosmetic prop variation only). A validation
## run fixes the seed so the level it measures is the same level every time;
## normal play keeps a fresh seed per launch, as before.
const REFERENCE_SEED := 9
var rng := RandomNumberGenerator.new()

## Nav-only blockers live on this physics layer: the navmesh bake sees them,
## the player, the robots and every gameplay ray ignore them.
const NAV_BLOCK_LAYER := 1 << 11
## Room ambience table (see _spawn_beds).
var bed_table := {}
## Baked levels collect navigation geometry by group, because their static
## geometry is spread over room scenes; the procedural level keeps the
## original "children of the region" rule. Empty = children of `nav`.
@export var nav_source_group := ""
## The level's overall ambience: a looping sound heard everywhere (a file name
## in assets/audio/ without ".wav"), and its volume. Empty: none.
@export var ambience_loop := ""
@export var ambience_db := -10.0

const BED_PANNING := 0.35
const BED_CUTOFF := 9000.0
const BED_OUTSIDE_DB := -6.0        # a bed heard from another room
const BED_OUTSIDE_CUTOFF := 500.0   # ... through a wall: the machinery thump, not the air
const BED_XFADE := 0.6
const BED_UNPOWERED_DB := -13.0     # a bed of machines whose breaker is off
const HUSH_DB := -22.0             # every bed, once the whole place has gone quiet
const HUSH_TIME := 5.0
## The machines of the whole level have stopped: every room falls silent (a mission's
## script sets it).
var hushed := false
var _hush := 0.0
var _beds: Array = []               # [AudioStreamPlayer3D, room, base volume_db, outside 0..1 (-1 = unset), powered, off 0..1]


## Create (LevelBuilder) or adopt (BakedLevel) the facility. Called once,
## after the node is in the tree.
func build() -> void:
	pass


# ------------------------------------------------------------------ navigation
func bake_nav() -> void:
	var nm := NavigationMesh.new()
	nm.agent_radius = 0.4
	nm.agent_height = 2.0
	nm.agent_max_climb = 0.2
	nm.agent_max_slope = 40.0
	nm.cell_size = 0.2
	nm.cell_height = 0.2
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1 | NAV_BLOCK_LAYER
	if nav_source_group != "":
		nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
		nm.geometry_source_group_name = nav_source_group
	nm.region_min_size = 4.0
	NavigationServer3D.map_set_cell_size(get_world_3d().navigation_map, 0.2)
	NavigationServer3D.map_set_cell_height(get_world_3d().navigation_map, 0.2)
	nav.navigation_mesh = nm
	nav.bake_navigation_mesh(false)


## Block (or unblock) a doorway for navigation only; call rebake() after.
func nav_block(id: String, center: Vector3, size: Vector3) -> void:
	if _nav_blocks.has(id):
		return
	var sb := StaticBody3D.new()
	sb.name = "NavBlock_" + id
	sb.collision_layer = NAV_BLOCK_LAYER
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	nav.add_child(sb)
	sb.global_position = center
	_nav_blocks[id] = sb


func nav_unblock(id: String) -> void:
	if _nav_blocks.has(id):
		_nav_blocks[id].free()
		_nav_blocks.erase(id)


## Block a door's opening (hinge-based door node) for navigation.
func nav_block_door(id: String) -> void:
	var d: Door = doors[id]
	var center: Vector3 = d.global_position + d.global_transform.basis.x * (d.width * 0.5)
	var along_x := absf(d.global_transform.basis.x.x) > 0.5
	nav_block("door_" + id, center + Vector3(0, 1.1, 0), Vector3(1.7, 2.2, 0.5) if along_x else Vector3(0.5, 2.2, 1.7))


func nav_unblock_door(id: String) -> void:
	nav_unblock("door_" + id)


## Re-bake the navmesh in the background; the old mesh stays live until done.
func rebake() -> void:
	if nav.is_baking():
		nav.bake_finished.connect(rebake, CONNECT_ONE_SHOT)
		return
	nav.bake_navigation_mesh(true)


# ------------------------------------------------------------------ shared helpers
# ------------------------------------------------------------------ helpers
func box(a: Vector3, b: Vector3, mat: Material, surface := "concrete", collide := true, parent: Node3D = null, shadows := true) -> MeshInstance3D:
	var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
	var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
	var size := hi - lo
	var center := (lo + hi) / 2.0
	var p := parent if parent else nav
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = center
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.set_meta("surface", surface)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.add_child(cs)
		sb.position = center
		p.add_child(sb)
	return mi


func _world_aabb(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var a: AABB = mi.global_transform * mi.get_aabb()
		if first:
			out = a
			first = false
		else:
			out = out.merge(a)
	return out


func _register_light(room: String, n: Node) -> void:
	if room == "" or n == null:
		return
	if Game.rooms.has(room):
		Game.rooms[room].lights.append(n)


## Cover points: around each cover AABB, one per face side, offset outward.
func build_cover_points() -> Array:
	var pts := []
	for aabb in cover_props:
		var c: Vector3 = aabb.get_center()
		var hx: float = aabb.size.x / 2.0
		var hz: float = aabb.size.z / 2.0
		var faces := [[Vector3(1, 0, 0), hx, hz], [Vector3(-1, 0, 0), hx, hz], [Vector3(0, 0, 1), hz, hx], [Vector3(0, 0, -1), hz, hx]]
		for f in faces:
			var n: Vector3 = f[0]
			var t := Vector3(-n.z, 0, n.x)
			var along: float = f[2]
			var steps := maxi(1, int(along * 2.0 / 1.6))
			for i in steps:
				var off := (float(i) + 0.5) / steps * 2.0 - 1.0
				var pos: Vector3 = c + n * (f[1] + 0.75) + t * off * along * 0.8
				pos.y = 0
				var side := 1.0 if off >= 0.0 else -1.0
				var peek: Vector3 = c + n * (f[1] + 0.6) + t * side * (along + 0.9)
				peek.y = 0
				var peek2: Vector3 = c + n * (f[1] + 0.6) - t * side * (along + 0.9)
				peek2.y = 0
				var sp := NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, pos)
				var spk := NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, peek)
				if sp.distance_to(pos) > 0.6 or spk.distance_to(peek) > 0.8:
					continue
				var spk2 := NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, peek2)
				var e := {"pos": sp, "normal": n, "peek": spk, "owner": null}
				if spk2.distance_to(peek2) < 0.8:
					e["peek2"] = spk2
				pts.append(e)
	return pts


# ------------------------------------------------------------------ ambience
## Looping room ambience. Created at run time in every mode: each bed plays a
## private copy of its stream (for the loop points), which must not be saved
## into a scene. `bed_table` is room -> [reverb bus, stream, position, volume dB, AudioBed or nothing].
func _spawn_beds() -> void:
	var life := {}
	for room in bed_table:
		if not Game.rooms.has(room):
			continue
		var cfg: Array = bed_table[room]
		var bed: AudioBed = cfg[4] if cfg.size() > 4 else null
		var powered := bed != null and bed.powered
		_spawn_bed(room, cfg[1], cfg[2], float(cfg[3]), powered)
		if bed:
			_spawn_bed(room, bed.detail, cfg[2], bed.detail_db, powered)
			if bed.life != "":
				life[room] = [bed.life.split(",", false), bed.life_gap]
	# Measured runs stay as they are; small noises at random moments are for players.
	if not life.is_empty() and not Game.autotest:
		var l := RoomLife.new()
		l.set_meta(RUNTIME_ONLY, true)
		add_child(l)
		l.setup(life)


func _spawn_bed(room: String, sound: String, at: Vector3, db: float, powered: bool) -> void:
	if sound == "" or not ResourceLoader.exists("res://assets/audio/%s.wav" % sound):
		return
	var aabb: AABB = Game.rooms[room].aabb
	var holder := Node3D.new()
	holder.set_meta(RUNTIME_ONLY, true)
	add_child(holder)
	holder.global_position = at
	# The beds stay on the bus they have always had; the ambience volume
	# reaches them as a gain (see _process).
	var p := Sfx.loop_3d(sound, holder, db, 14.0, "Master")
	if p == null:
		return
	p.max_distance = maxf(aabb.size.x, aabb.size.z) * 0.9
	p.attenuation_filter_cutoff_hz = BED_CUTOFF
	# The beds carry their own room acoustics, so they skip the reverb zones.
	p.area_mask = 0
	# A room bed surrounds the listener; it must not swing from ear to ear.
	p.panning_strength = BED_PANNING
	if sound == ambience_loop:   # same loop as the global 2D bed: run half a loop apart
		p.play(p.stream.get_length() * 0.5)
	_beds.append([p, room, db, -1.0, powered, 0.0])


## Room beds of other rooms are heard through the walls: quieter and muffled. Gunfire
## pushes all of them down for a moment.
func _process(delta: float) -> void:
	if _beds.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var here := Game.room_at(cam.global_position)
	_hush = move_toward(_hush, 1.0 if hushed else 0.0, delta / HUSH_TIME)
	var gain := Settings.ambience_db() + Sfx.duck_db() + HUSH_DB * _hush
	for b in _beds:
		var tgt := 0.0 if b[1] == here else 1.0
		var k: float = tgt if b[3] < 0.0 else move_toward(b[3], tgt, delta / BED_XFADE)
		if b[4]:
			var off := 0.0 if Game.rooms.get(b[1], {}).get("lit", true) else 1.0
			b[5] = off if b[3] < 0.0 else move_toward(b[5], off, delta / 1.6)      # machines run down
		var p: AudioStreamPlayer3D = b[0]
		var db: float = b[2] + BED_OUTSIDE_DB * k + BED_UNPOWERED_DB * float(b[5]) + gain
		if k == b[3] and is_equal_approx(p.volume_db, db):
			continue
		b[3] = k
		p.volume_db = db
		p.attenuation_filter_cutoff_hz = BED_CUTOFF * pow(BED_OUTSIDE_CUTOFF / BED_CUTOFF, k)


# ------------------------------------------------------------------ contract
func door(id: String) -> Door:
	return doors.get(id)


func door_ids() -> Array:
	return doors.keys()


## A mission object by name: "console", "lockdown_panel", "lift_panel",
## "steam_valve", "blast_door", or an indexed one such as "breakers/0",
## "capacitors/2", "caches/1".
func station(id: String) -> Node:
	if stations.has(id):
		return stations[id]
	if id == "console":
		return console
	if expansion == null:
		return null
	var parts := id.split("/")
	var v = expansion.get(parts[0])
	if parts.size() > 1 and v is Array:
		var i := int(parts[1])
		return v[i] if i >= 0 and i < v.size() else null
	return v as Node


## Where a unit of a mission's roster stands: {pos, face, patrol}. `face` is
## Vector3.ZERO when the post has no facing of its own; `patrol` is the route
## in level space, empty for a unit that stands. Empty when there is none.
func spawn_point(id: String) -> Dictionary:
	return spawn_points.get(id, {})


## A named volume the mission watches: "extraction".
func area(id: String) -> Area3D:
	if areas.has(id):
		return areas[id]
	return extraction_area if id == "extraction" else null


func has_marker(id: String) -> bool:
	return markers.has(id)


## Ids of the markers "<prefix>/0", "<prefix>/1", ... in order.
func marker_series(prefix: String) -> Array:
	var out: Array = []
	while markers.has("%s/%d" % [prefix, out.size()]):
		out.append("%s/%d" % [prefix, out.size()])
	return out


## What a marker carries besides its place (LevelMarker.data).
func marker_info(id: String) -> Dictionary:
	return marker_data.get(id, {})


## A named place: "player_start", "extraction", "core_center", "alarm/<n>",
## and whatever else the level's LevelMarker nodes declare.
func marker(id: String) -> Transform3D:
	if markers.has(id):
		return markers[id]
	match id:
		"player_start":
			return player_start
		"extraction":
			return Transform3D(Basis(), extraction_pos)
		"core_center":
			return Transform3D(Basis(), expansion.core_center)
	if id.begins_with("alarm/"):
		return Transform3D(Basis(), expansion.alarm_points[int(id.get_slice("/", 1))])
	push_error("Level.marker: unknown marker '%s'" % id)
	return Transform3D.IDENTITY


func cover_sources() -> Array:
	return cover_props


## Every object placed in the level, one entry per object (a wall box, a prop
## with its parts, a door, a light), whatever containers the level keeps them in.
func placed_nodes(include_dynamic := true) -> Array:
	var out: Array = []
	for parent in ([self, nav, dyn] if include_dynamic else [self, nav]):
		for c in parent.get_children():
			if c != nav and c != dyn:
				out.append(c)
	return out


func room_names() -> Array:
	return Game.rooms.keys()


## Bounds of every room together.
func bounds() -> AABB:
	var out := AABB()
	var first := true
	for name in Game.rooms:
		out = Game.rooms[name].aabb if first else out.merge(Game.rooms[name].aabb)
		first = false
	return out


# ------------------------------------------------------------------ component state
## Every object of the level that keeps state across a checkpoint, by id:
## "door/D3", "console", "lockdown_panel", "breakers/0", "capacitors/2",
## "caches/1", "blast_door" ... An object takes part by having save_state()
## and load_state(); what each one saves is its own business.
func components() -> Dictionary:
	var out := {}
	for id in doors:
		_add_component(out, "door/" + id, doors[id])
	_add_component(out, "console", console)
	for id in stations:
		_add_component(out, "station/" + id, stations[id])
	if expansion:
		for p in expansion.get_property_list():
			if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
				continue
			var v = expansion.get(p.name)
			if v is Node:
				_add_component(out, p.name, v)
			elif v is Array:
				for i in v.size():
					if v[i] is Node:
						_add_component(out, "%s/%d" % [p.name, i], v[i])
	return out


func _add_component(out: Dictionary, id: String, n: Node) -> void:
	if n and n.has_method("save_state") and n.has_method("load_state"):
		out[id] = n


## State of every component, for a checkpoint: id -> what save_state() gave.
func save_components() -> Dictionary:
	var out := {}
	var all := components()
	for id in all:
		var s: Dictionary = all[id].save_state()
		if not s.is_empty():
			out[id] = s
	return out


## Put components back into a saved state. Ids the level no longer has are
## skipped; components the save does not mention keep their loaded state.
func load_components(states: Dictionary) -> void:
	var all := components()
	for id in states:
		if all.has(id):
			all[id].load_state(states[id])
