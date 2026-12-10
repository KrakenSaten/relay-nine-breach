class_name BakedLevel
extends Level
## A facility loaded from scenes (scenes/levels/<name>/<name>.tscn and its room
## scenes) instead of being built in code. The scenes are written by
## tools/level_baker.gd from the procedural level.
##
## build() does not create anything that is part of the level. It reads what
## the scenes hold and fills the fields of Level, so the mission, the squad AI
## and the tests see the same surface as with the procedural LevelBuilder:
##
##   rooms            RoomVolume nodes, registered in their stored order
##   references       nodes carrying the meta LEVEL_REFS ("level/doors/D1",
##                    "level/_nav_blocks/blast", "ex/breakers/0", ...) are
##                    assigned to the named field, in their recorded order
##   room lights      nodes carrying the meta ROOM_LIT are registered with
##                    that room's light switch
##   ambience         created at run time from bed_table, as in every mode

const LEVEL_REFS := "level_refs"
const ROOM_LIT := "room_lit"
## A node carrying this meta, Vector2(base yaw, +/- range) in degrees, gets a
## random yaw per launch in normal play, as the procedural build gives it.
const COSMETIC_YAW := "cosmetic_yaw"
## Meta on a saved material: the key under which MatLib caches that material.
const MATLIB_KEY := "matlib_key"

## The level's materials that MatLib also hands out at run time (door lamps,
## beacon housings, ...). build() gives MatLib these objects, so code that asks
## MatLib for one gets the object the level already uses instead of a second,
## identical material.
@export var matlib_materials: Array[Material] = []


func build() -> void:
	if Game.autotest:
		rng.seed = REFERENCE_SEED
	else:
		rng.randomize()
	for m in matlib_materials:
		if m and m.has_meta(MATLIB_KEY) and not MatLib._cache.has(m.get_meta(MATLIB_KEY)):
			MatLib._cache[m.get_meta(MATLIB_KEY)] = m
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
	# References and room lights.
	expansion = ExpansionState.new(self)
	# Tags are "<n>|<value>": registered in the order the builders did it, not
	# in scene order (game code iterates these dictionaries and lists).
	var refs: Array = []
	var lit: Array = []
	for n in find_children("*", "", true, false):
		for tag in n.get_meta(LEVEL_REFS, PackedStringArray()):
			refs.append([String(tag), n])
		for tag in n.get_meta(ROOM_LIT, PackedStringArray()):
			lit.append([String(tag), n])
	refs.sort_custom(func(a, b): return a[0] < b[0])
	lit.sort_custom(func(a, b): return a[0] < b[0])
	for r in refs:
		_assign(r[0].get_slice("|", 1), r[1])
	for r in lit:
		_register_light(r[0].get_slice("|", 1), r[1])
	for n in find_children("*", "", true, false):
		if n.has_meta(COSMETIC_YAW) and not Game.autotest:
			var cy: Vector2 = n.get_meta(COSMETIC_YAW)
			var n3: Node3D = n
			n3.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(cy.x + rng.randf_range(-cy.y, cy.y))).scaled(n3.scale), n3.position)
	if expansion.steam_valve:
		expansion.steam_valve.done.connect(expansion._on_steam)
	_spawn_beds()


## "level/console", "level/doors/D1", "ex/breakers/0", "ex/emergency_lights/2/1"
func _assign(ref: String, n: Node) -> void:
	var parts := ref.split("/")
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
