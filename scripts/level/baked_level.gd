class_name BakedLevel
extends Level
## A facility loaded from scenes: scenes/levels/<name>/<name>.tscn, its room
## scenes, and the component scenes in scenes/components/. The scenes are the
## source of the level; edit them in the Godot editor.
##
## build() does not create anything that is part of the level. It reads what
## the scenes hold and fills the fields of Level, so the mission and the squad
## AI need to know nothing about how the scenes are arranged:
##
##   rooms            RoomVolume nodes, registered in their stored order
##   markers          LevelMarker nodes: named places ("player_start", ...)
##   spawn points     SpawnPoint nodes with an id: where a mission's units stand
##   cover            CoverSource nodes, in scene order
##   garrison posts   SpawnPoint nodes, in scene order
##   ambience         AudioBed nodes; the players are created at run time
##   lamps            LightFixture nodes: their switched parts are registered
##                    with the fixture's room
##   references       a node carrying the meta LEVEL_REFS ("level/doors/D1",
##                    "ex/breakers/0", ...) is what the mission knows under
##                    that name. A tag may start with a running number and a
##                    bar ("000012|level/doors/D1"); numbered tags are applied
##                    first, in number order, then the others in scene order.
##   switched extras  a node carrying the meta ROOM_LIT goes dark with that
##                    room (glowing screens and the like, outside any fixture)
##   reverb zones     an Area3D carrying the meta REVERB_BUS gets that bus

const LEVEL_REFS := "level_refs"
const ROOM_LIT := "room_lit"
## A node carrying this meta, Vector2(base yaw, +/- range) in degrees, gets a
## random yaw per launch in normal play, as the procedural build gives it.
const COSMETIC_YAW := "cosmetic_yaw"
## Meta on a reverb zone (an Area3D): the name of its reverb bus. The buses
## are created when the game starts (Sfx), so the editor does not know them
## and cannot keep `reverb_bus_name` across a save; build() applies this.
const REVERB_BUS := "reverb_bus"
## Meta on a saved material: the key under which MatLib caches that material.
const MATLIB_KEY := "matlib_key"

## The level's materials that MatLib also hands out at run time (door lamps,
## beacon housings, ...). build() gives MatLib these objects, so code that asks
## MatLib for one gets the object the level already uses instead of a second,
## identical material.
@export var matlib_materials: Array[Material] = []


## Before any node of the level is ready: components ask MatLib for materials
## in their _ready (a door's lock lamp, a cache's status lamp).
func _enter_tree() -> void:
	for m in matlib_materials:
		if m and m.has_meta(MATLIB_KEY) and not MatLib._cache.has(m.get_meta(MATLIB_KEY)):
			MatLib._cache[m.get_meta(MATLIB_KEY)] = m


func build() -> void:
	if Game.autotest:
		rng.seed = REFERENCE_SEED
	else:
		rng.randomize()
	nav = get_node("NavRegion")
	dyn = get_node("Dynamic")
	if nav_source_group != "":
		nav.add_to_group(nav_source_group)   # run-time nav blockers are added under it
	# Rooms, in their stored order.
	var volumes: Array = []
	for c in get_children():
		if c is RoomVolume:
			volumes.append(c)
	volumes.sort_custom(func(a, b): return a.order < b.order)
	Game.rooms.clear()
	for v in volumes:
		Game.add_room(v.room_name, v.bounds)
	# Everything else the scenes hold, in one pass in scene order.
	expansion = ExpansionState.new(self)
	cover_props.clear()
	spawns.clear()
	markers.clear()
	marker_data.clear()
	spawn_points.clear()
	stations.clear()
	areas.clear()
	bed_table.clear()
	var refs: Array = []
	var lit: Array = []
	var fixtures: Array = []
	var k := 0
	for n in find_children("*", "", true, false):
		for tag in n.get_meta(LEVEL_REFS, []):
			refs.append(_tag(String(tag), k, n))
			k += 1
		for tag in n.get_meta(ROOM_LIT, []):
			lit.append(_tag(String(tag), k, n))
			k += 1
		if n is Area3D and n.has_meta(REVERB_BUS):
			(n as Area3D).reverb_bus_name = n.get_meta(REVERB_BUS)
			Sfx.open_zone(n)
		if n is LightFixture:
			fixtures.append(n)
		elif n is CoverSource:
			cover_props.append(n.aabb())
		elif n is SpawnPoint:
			if n.id != "":
				spawn_points[n.id] = n.point()
			else:
				spawns.append(n.spec())
		elif n is LevelMarker:
			markers[n.id] = n.global_transform
			if not n.data.is_empty():
				marker_data[n.id] = n.data
		elif n is AudioBed:
			bed_table[n.room] = ["", n.stream, n.global_position, n.volume_db, n]
		if n.has_meta(COSMETIC_YAW) and not Game.autotest:
			var cy: Vector2 = n.get_meta(COSMETIC_YAW)
			var n3: Node3D = n
			n3.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(cy.x + rng.randf_range(-cy.y, cy.y))).scaled(n3.scale), n3.position)
	refs.sort_custom(func(a, b): return a[0] < b[0])
	lit.sort_custom(func(a, b): return a[0] < b[0])
	for r in refs:
		_assign(r[1], r[2])
	for r in lit:
		_register_light(r[1], r[2])
	for f in fixtures:
		for part in f.switched_parts():
			_register_light(f.room, part)
	# Named places.
	if markers.has("player_start"):
		player_start = markers["player_start"]
	if markers.has("extraction"):
		extraction_pos = markers["extraction"].origin
	if markers.has("core_center"):
		expansion.core_center = markers["core_center"].origin
	var alarms: Array = []
	while markers.has("alarm/%d" % alarms.size()):
		alarms.append(markers["alarm/%d" % alarms.size()].origin)
	if not alarms.is_empty():
		expansion.alarm_points = alarms
	if expansion.steam_valve:
		expansion.steam_valve.done.connect(expansion._on_steam)
	_spawn_beds()


## A tag as a sortable entry [key, value, node]. "<number>|<value>" sorts by
## its number; a plain "<value>" (added by hand) sorts after all numbered
## tags, in scene order.
func _tag(tag: String, scene_index: int, n: Node) -> Array:
	if tag.contains("|"):
		return [tag.get_slice("|", 0), tag.get_slice("|", 1), n]
	return ["~%08d" % scene_index, tag, n]


## "level/console", "level/doors/D1", "ex/breakers/0", "ex/emergency_lights/2/1";
## "station/<id>" and "area/<id>" name a node freely (Level.station, Level.area).
func _assign(ref: String, n: Node) -> void:
	var parts := ref.split("/")
	if parts[0] == "station":
		stations[ref.substr(8)] = n
		return
	if parts[0] == "area":
		areas[ref.substr(5)] = n
		return
	var target: Object = self if parts[0] == "level" else expansion
	if parts.size() == 2:
		target.set(parts[1], n)
		return
	var container = target.get(parts[1])
	if container is Dictionary:
		container[parts[2]] = n
		return
	var arr: Array = container
	var i := int(parts[2])
	while arr.size() <= i:
		arr.append(null)
	if parts.size() == 3:
		arr[i] = n
		return
	if arr[i] == null:
		arr[i] = []
	var inner: Array = arr[i]
	var j := int(parts[3])
	while inner.size() <= j:
		inner.append(null)
	inner[j] = n


func placed_nodes(include_dynamic := true) -> Array:
	var out: Array = []
	for room in get_children():
		if room is RoomVolume:
			for group in room.get_children():
				if include_dynamic or group.name != "Dynamic":
					out.append_array(group.get_children())
	out.append_array(nav.get_children())
	if include_dynamic:
		out.append_array(dyn.get_children())
	for c in get_children():
		if not (c is RoomVolume) and c != nav and c != dyn:
			out.append(c)
	return out
