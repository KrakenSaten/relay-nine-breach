extends RefCounted
## Legacy tool: writes the facility that the old builders make in code out as
## Godot scenes. It produced the scenes the game now ships; those scenes are
## the source of the level and are edited in the editor. Running this again
## OVERWRITES them with what the builders make and discards every edit. It is
## kept so the conversion can be inspected and repeated, not for daily use.
##
##   godot --path . -- --bake-level        (not --headless; see bake())
##
## Output:
##
##   scenes/levels/<level>/<level>.tscn    BakedLevel root: NavRegion, Dynamic,
##                                         one instance of each room scene, and
##                                         Markers / Cover / Spawns / Ambience
##   scenes/levels/<level>/rooms/*.tscn    RoomVolume root with Static / Dynamic / Fixtures
##   scenes/levels/<level>/materials/      every material the level uses, once
##   scenes/components/*.tscn              one scene per kind of interactable
##                                         and lamp; rooms hold instances
##   tools/legacy_level/bake_report.json   what was written, and anything suspicious
##
## The tool moves the nodes the builders made; it does not recreate them. An
## interactable or a lamp becomes an instance of its component scene, and every
## property in which it differs from that scene is stored on the instance. So
## what the scenes hold is what the builders produced, and the level
## fingerprint (validation/) can prove it.
##
## Rules it enforces:
##  * a mesh from an imported model is referenced, never copied into a scene;
##  * a material is saved once and shared by every scene that uses it;
##  * identical primitive meshes and collision shapes share one resource
##    within a scene;
##  * a node reference stored by a script must stay inside one room scene;
##  * no packed array (PackedStringArray, PackedVector3Array, ...) is stored
##    on a node: Godot 4.7.2 drops such script properties when an export
##    converts a text scene to binary.

const NAV_GROUP := "level_nav_source"
const BUCKETS := ["Static", "Dynamic", "Fixtures"]
const COMPONENT_DIR := "res://scenes/components"
const REPORT := "res://tools/legacy_level/bake_report.json"
const FIXTURE_HINT := "fixture"
const COMPONENT_HINT := "component"
## Scripts whose nodes become component instances, and the scene name used
## when the builder gives no hint.
const COMPONENT_SCRIPTS := {
	"res://scripts/level/door.gd": "door",
	"res://scripts/level/terminal.gd": "terminal",
	"res://scripts/level/breaker.gd": "room_breaker",
	"res://scripts/level/relay_console.gd": "relay_console",
	"res://scripts/level/armory.gd": "armory_case",
	"res://scripts/level/objects/hold_station.gd": "hold_station",
	"res://scripts/level/objects/breaker_lever.gd": "main_breaker",
	"res://scripts/level/objects/capacitor_stack.gd": "capacitor_stack",
	"res://scripts/level/objects/blast_door.gd": "blast_door",
	"res://scripts/level/objects/steam_valve.gd": "steam_valve",
	"res://scripts/level/objects/ammo_cache.gd": "ammo_cache",
	"res://scripts/level/components/light_fixture.gd": "light",
}
## Metas that say what a node is in this level; never part of a component scene's root.
const LEVEL_METAS := [BakedLevel.LEVEL_REFS, BakedLevel.ROOM_LIT, BakedLevel.COSMETIC_YAW]

var out_dir := ""
var mat_dir := ""
var report := {}
var problems: PackedStringArray = []
var notes: PackedStringArray = []
var _mat_files := {}       # material instance id -> file path
var _shared_with_matlib: Array[Material] = []
var _mat_names := {}       # file base name -> true
var _shader_files := {}
var _matlib_keys := {}     # material instance id -> MatLib cache key
var _counts := {"materials": 0, "shaders": 0, "primitive_meshes_before": 0, "primitive_meshes_after": 0, "shapes_before": 0, "shapes_after": 0, "generated_meshes": 0, "model_mesh_references": 0}
var _components := {}      # kind and shape -> {name, path, scene, instances, with_child_overrides, overridden}
var _component_names := {}
var _remap := {}           # instance id of a replaced node -> the node that took its place
var _instance_roots := {}  # instance id of a component instance root -> true
var _replaced: Array = []  # the nodes the builders made that an instance replaced; freed at the end


func bake(level: Level, scene_path: String) -> int:
	out_dir = scene_path.get_base_dir()
	mat_dir = out_dir.path_join("materials")
	for d in [out_dir, out_dir.path_join("rooms"), mat_dir, COMPONENT_DIR]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))
	for f in DirAccess.get_files_at(mat_dir):
		if not f.ends_with(".uid"):      # keep the identifiers Godot assigned to the shader files
			DirAccess.remove_absolute(ProjectSettings.globalize_path(mat_dir.path_join(f)))
	for d in [out_dir.path_join("rooms"), COMPONENT_DIR]:
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".tscn"):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(d.path_join(f)))
	if DisplayServer.get_name() == "headless":
		problems.append("the bake was started with --headless: data that only the renderer holds (MultiMesh instance transforms) cannot be read back and would be saved empty. Run it with a window")
	for n in [level, level.nav, level.dyn]:
		if not (n as Node3D).global_transform.is_equal_approx(Transform3D.IDENTITY):
			problems.append("%s is not at the origin; the baker moves nodes between identity parents only" % n.name)
	for key in MatLib._cache:
		if MatLib._cache[key] is Material:
			_matlib_keys[MatLib._cache[key].get_instance_id()] = String(key)

	# 1. Run-time-only nodes (room ambience) are not part of the saved level.
	for n in level.find_children("*", "", true, false):
		if is_instance_valid(n) and n.has_meta(Level.RUNTIME_ONLY):
			n.get_parent().remove_child(n)
			n.free()

	# 2. Lamps: the light and the fixture parts the builder made for it become one object.
	var in_fixture := _group_fixtures(level)

	# 3. Tag what other systems reach through fields, so BakedLevel can refill them.
	_tag_refs(level, "level", ["nav", "dyn", "props_root", "_kit_root", "expansion", "_beds", "rng"])
	_tag_refs(level.expansion, "ex", ["level", "b", "kit", "env"])
	for room in Game.rooms:
		for l in Game.rooms[room].lights:
			if is_instance_valid(l) and not in_fixture.has(l.get_instance_id()):
				_add_meta(l, BakedLevel.ROOM_LIT, room)

	# 4. Which room does each placed object belong to?
	var room_names: Array = Game.rooms.keys()
	var rooms := {}
	for r in room_names:
		rooms[r] = {"Static": [], "Dynamic": [], "Fixtures": []}
	var item_room := {}      # item instance id -> room
	var item_bucket := {}
	for pair in [[level.nav, "Static"], [level.dyn, "Dynamic"], [level, "Fixtures"]]:
		for c in pair[0].get_children():
			if c == level.nav or c == level.dyn:
				continue
			var r := _room_for(c)
			rooms[r][pair[1]].append(c)
			item_room[c.get_instance_id()] = r
			item_bucket[c.get_instance_id()] = pair[1]

	# 5. A stored node reference must not leave its room scene.
	var item_of := {}        # node instance id -> item
	for r in room_names:
		for bk in BUCKETS:
			for item in rooms[r][bk]:
				item_of[item.get_instance_id()] = item
				for n in item.find_children("*", "", true, false):
					item_of[n.get_instance_id()] = item
	var moved := 0
	for id in item_of.keys():
		var n: Node = instance_from_id(id)
		if n.get_script() == null:
			continue
		for target in _stored_node_refs(n):
			var ti: Node = item_of.get(target.get_instance_id())
			var ni: Node = item_of[id]
			if ti == null:
				problems.append("%s stores a reference to %s, which is not part of the level" % [n.name, target.name])
			elif item_room[ti.get_instance_id()] != item_room[ni.get_instance_id()]:
				var from: String = item_room[ti.get_instance_id()]
				var to: String = item_room[ni.get_instance_id()]
				var bk: String = item_bucket[ti.get_instance_id()]
				rooms[from][bk].erase(ti)
				rooms[to][bk].append(ti)
				item_room[ti.get_instance_id()] = to
				moved += 1
				notes.append("%s moved from room '%s' to '%s': %s in that room holds a reference to it" % [ti.name, from, to, n.name])

	# 6. Room trees (not saved yet).
	var roots := {}
	for i in room_names.size():
		var r: String = room_names[i]
		var root := RoomVolume.new()
		root.name = r
		root.room_name = r
		root.bounds = Game.rooms[r].aabb
		root.order = i
		for bk in BUCKETS:
			var cont := Node3D.new()
			cont.name = bk
			root.add_child(cont)
			if bk == "Static":
				cont.add_to_group(NAV_GROUP, true)
			for item in rooms[r][bk]:
				item.get_parent().remove_child(item)
				cont.add_child(item)
			_rename_children(cont)
		for n in root.find_children("*", "", true, false):
			n.scene_file_path = ""      # an instanced model becomes plain nodes (its meshes stay external)
			if n is Area3D and (n as Area3D).reverb_bus_enabled:
				# The reverb buses are created when the game starts; the editor does
				# not know them and would save the property back as empty.
				n.set_meta(BakedLevel.REVERB_BUS, String((n as Area3D).reverb_bus_name))
			_check_packed(n)
		roots[r] = root

	# 7. Interactables and lamps become instances of component scenes.
	for r in room_names:
		for bk in BUCKETS:
			for item in roots[r].get_node(bk).get_children():
				if _component_kind(item) != "":
					_to_component(item)
	for r in room_names:
		_after_replacement(roots[r])
	for old in _replaced:
		old.free()
	_replaced.clear()

	# 8. Save the rooms.
	var room_report := {}
	for r in room_names:
		var root: RoomVolume = roots[r]
		var prims := {}
		var shapes := {}
		var n_nodes := 0
		var n_instances := 0
		for n in root.find_children("*", "", true, false):
			n_nodes += 1
			if _inside_instance(n, root):
				continue             # belongs to its component scene; only its differences are stored here
			n.owner = root
			if _instance_roots.has(n.get_instance_id()):
				n_instances += 1
				continue
			_fix_resources(n, prims, shapes)
		var path := out_dir.path_join("rooms").path_join(r + ".tscn")
		var ps := PackedScene.new()
		var err := ps.pack(root)
		if err == OK:
			err = ResourceSaver.save(ps, path)
		if err != OK:
			problems.append("could not save %s (error %d)" % [path, err])
		room_report[r] = {"nodes": n_nodes, "component_instances": n_instances, "static": rooms[r]["Static"].size(), "dynamic": rooms[r]["Dynamic"].size(), "fixtures": rooms[r]["Fixtures"].size(), "primitive_meshes": prims.size(), "shapes": shapes.size()}
	for r in room_names:
		roots[r].free()

	# 9. Level scene.
	var lv := BakedLevel.new()
	lv.name = "Level"
	lv.nav_source_group = NAV_GROUP
	lv.matlib_materials = _shared_with_matlib
	var region := NavigationRegion3D.new()
	region.name = "NavRegion"
	lv.add_child(region)
	region.owner = lv
	var dynamic := Node3D.new()
	dynamic.name = "Dynamic"
	lv.add_child(dynamic)
	dynamic.owner = lv
	for r in room_names:
		var rs: PackedScene = ResourceLoader.load(out_dir.path_join("rooms").path_join(r + ".tscn"), "", ResourceLoader.CACHE_MODE_REPLACE)
		if rs == null:
			problems.append("room scene %s did not load back" % r)
			continue
		var inst := rs.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		lv.add_child(inst)
		inst.owner = lv
	_level_data_nodes(lv, level)
	var lps := PackedScene.new()
	var lerr := lps.pack(lv)
	if lerr == OK:
		lerr = ResourceSaver.save(lps, scene_path)
	if lerr != OK:
		problems.append("could not save %s (error %d)" % [scene_path, lerr])
	lv.free()

	# 10. What ended up in the files.
	var embedded := 0
	var bytes := 0
	var scene_files: Array = [scene_path]
	for r in room_names:
		scene_files.append(out_dir.path_join("rooms").path_join(r + ".tscn"))
	var comp_report := {}
	for key in _components:
		var c: Dictionary = _components[key]
		scene_files.append(c.path)
		var props: Array = c.overridden.keys()
		props.sort()
		comp_report[c.name] = {"scene": c.path, "instances": c.instances, "instances_with_differences_inside": c.with_child_overrides, "properties_that_differ_inside": props}
	for f in scene_files:
		var text := FileAccess.get_file_as_string(f)
		bytes += text.length()
		embedded += text.count("[sub_resource type=\"ArrayMesh\"")
		for line in text.split("\n"):
			if line.contains(" = Packed") and not _resource_line_ok(line):
				problems.append("%s stores a packed array on a node: %s" % [f.get_file(), line.left(80)])
	if embedded != _counts.generated_meshes:
		problems.append("%d ArrayMesh resources are embedded in the scenes but only %d generated meshes were expected: a model mesh has been copied into a scene (run tools/glb_external_resources.gd and re-import)" % [embedded, _counts.generated_meshes])
	report = {
		"level": scene_path, "seed": Level.REFERENCE_SEED, "rooms": room_report, "components": comp_report,
		"scene_bytes": bytes, "embedded_array_meshes": embedded, "references_moved_between_rooms": moved,
		"counts": _counts, "notes": notes, "problems": problems,
	}
	var rf := FileAccess.open(REPORT, FileAccess.WRITE)
	rf.store_string(JSON.stringify(report, "  ") + "\n")
	rf.close()
	var n_inst := 0
	for key in _components:
		n_inst += _components[key].instances
	print("LEVEL BAKE: %d rooms, %d component scenes with %d instances, %d bytes of scene text, %d materials, %d model-mesh references, %d generated meshes, primitive meshes %d -> %d, shapes %d -> %d" % [room_names.size(), _components.size(), n_inst, bytes, _counts.materials, _counts.model_mesh_references, _counts.generated_meshes, _counts.primitive_meshes_before, _counts.primitive_meshes_after, _counts.shapes_before, _counts.shapes_after])
	for p in problems:
		printerr("LEVEL BAKE PROBLEM: " + p)
	print("LEVEL BAKE: %s" % ("FAILED" if not problems.is_empty() else "ok -> " + scene_path))
	return 1 if not problems.is_empty() else 0


## Lines of a scene file that may hold a packed array: resource data (mesh
## buffers, gradients, curves, shapes), never a node's script property or meta.
func _resource_line_ok(line: String) -> bool:
	for ok in ["buffer = ", "offsets = ", "colors = ", "_data = ", "points = ", "polygons = ", "vertices = ", "data = "]:
		if line.begins_with(ok):
			return true
	return false


# ------------------------------------------------------------------ lamps
## Wrap each group of nodes the builder marked as one lamp in a LightFixture
## placed at the light. Returns the ids of all nodes now inside a fixture.
func _group_fixtures(level: Level) -> Dictionary:
	var groups := {}       # "<kind>|<n>" -> [nodes], in build order
	var order: Array = []
	for parent in [level, level.nav]:
		for c in parent.get_children():
			if c.has_meta(FIXTURE_HINT):
				var key: String = c.get_meta(FIXTURE_HINT)
				if not groups.has(key):
					groups[key] = []
					order.append(key)
				groups[key].append(c)
	order.sort_custom(func(a, b): return int(a.get_slice("|", 1)) < int(b.get_slice("|", 1)))
	var room_of := {}
	for room in Game.rooms:
		for l in Game.rooms[room].lights:
			if is_instance_valid(l):
				room_of[l.get_instance_id()] = room
	var inside := {}
	for key in order:
		var nodes: Array = groups[key]
		var light: Light3D = null
		for n in nodes:
			if n is Light3D:
				light = n
		if light == null:
			problems.append("lamp group %s has no light" % key)
			continue
		var kind: String = String(key).get_slice("|", 0)
		var fx := LightFixture.new()
		level.add_child(fx)
		fx.position = light.global_position
		var used := {}
		for n in nodes:
			n.remove_meta(FIXTURE_HINT)
			n.reparent(fx, true)
			# The same name for the same part in every lamp of a kind (the
			# builder's names depend on what else it had made by then).
			var base: String = n.get_class() if n is Light3D else ("Bracket" if n is MeshInstance3D else "Housing")
			var cand := base
			var k := 2
			while used.has(cand):
				cand = "%s_%d" % [base, k]
				k += 1
			used[cand] = true
			n.name = cand
		var room := ""
		for n in fx.find_children("*", "", true, false):
			inside[n.get_instance_id()] = true
			if room_of.has(n.get_instance_id()):
				if room != "" and room != room_of[n.get_instance_id()]:
					problems.append("lamp %s has parts switched by two rooms" % key)
				room = room_of[n.get_instance_id()]
				n.add_to_group(LightFixture.SWITCHED, true)
		fx.room = room
		if room == "":
			kind += "_unswitched"     # no part follows a room's power: a different scene (groups are part of it)
		fx.name = kind.to_pascal_case()
		fx.set_meta(COMPONENT_HINT, kind)
	return inside


# ------------------------------------------------------------------ components
func _component_kind(n: Node) -> String:
	var sc: Script = n.get_script()
	if sc == null or not COMPONENT_SCRIPTS.has(sc.resource_path):
		return ""
	return String(n.get_meta(COMPONENT_HINT, COMPONENT_SCRIPTS[sc.resource_path]))


## What a subtree is made of: every node's place, class, script and groups.
## Two objects with the same answer can be instances of one scene.
func _shape_of(root: Node) -> String:
	var parts := PackedStringArray()
	for n in root.find_children("*", "", true, false):
		var sc: Script = n.get_script()
		parts.append("%s:%s:%s:%s" % [root.get_path_to(n), n.get_class(), sc.resource_path if sc else "", ",".join(PackedStringArray(_persistent_groups(n)))])
	return "|".join(parts)


func _subtree(root: Node) -> Array:
	var out: Array = [root]
	out.append_array(root.find_children("*", "", true, false))
	return out


## Stored property values of every node of a subtree: {relative path: {props, groups, id}}.
func _snapshot(root: Node) -> Dictionary:
	var snap := {}
	for n in _subtree(root):
		var props := {}
		for p in n.get_property_list():
			if not (p.usage & PROPERTY_USAGE_STORAGE) or p.name in ["script", "owner", "scene_file_path", "name", "unique_name_in_owner", "editor_description"]:
				continue
			props[p.name] = n.get(p.name)
		snap[String(root.get_path_to(n))] = {"props": props, "groups": _persistent_groups(n), "id": n.get_instance_id()}
	return snap


func _persistent_groups(n: Node) -> Array:
	var out: Array = []
	for g in n.get_groups():
		if not String(g).begins_with("_"):
			out.append(String(g))
	out.sort()
	return out


## Replace `item` (built in code) by an instance of its component scene. The
## first object of a kind and shape defines the scene.
func _to_component(item: Node3D) -> void:
	var kind := _component_kind(item)
	item.remove_meta(COMPONENT_HINT)
	var snap := _snapshot(item)
	var ids := {}          # instance id inside the item -> relative path
	for path in snap:
		ids[snap[path].id] = path
	for path in snap:      # materials the item uses need files before anything is saved
		for pn in snap[path].props:
			_externalize(snap[path].props[pn], item)
	var key := kind + "#" + _shape_of(item)
	var parent := item.get_parent()
	var index := item.get_index()
	var item_name := String(item.name)
	parent.remove_child(item)
	_replaced.append(item)
	if not _components.has(key):
		_components[key] = _make_component(kind, item, ids)
	var comp: Dictionary = _components[key]
	var inst: Node3D = comp.scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	inst.name = item_name
	parent.add_child(inst)
	parent.move_child(inst, index)
	_instance_roots[inst.get_instance_id()] = true
	comp.instances += 1
	# The object itself first; then let it show what its properties say; then
	# whatever still differs inside is stored on the instance.
	_apply(snap["."], inst, inst, ids)
	if inst.has_method("refresh"):
		inst.refresh()
	var changed := false
	for path in snap:
		_remap[snap[path].id] = inst.get_node(path)
		if path == ".":
			continue
		for pn in _apply(snap[path], inst.get_node(path), inst, ids):
			comp.overridden["%s:%s" % [path, pn]] = true
			changed = true
	if changed:
		comp.with_child_overrides += 1
		inst.set_meta("_bake_editable", true)


## Save the component scene for this kind and shape from its first object.
func _make_component(kind: String, item: Node3D, ids: Dictionary) -> Dictionary:
	var name := kind
	var k := 2
	while _component_names.has(name):
		name = "%s_%d" % [kind, k]
		k += 1
	_component_names[name] = true
	if name != kind:
		notes.append("component '%s': a second shape of '%s' (the two cannot share one scene)" % [name, kind])
	# A component scene describes the kind, not this object: at the origin,
	# script properties at their defaults, nothing that names a place in the level.
	item.transform = Transform3D.IDENTITY
	item.name = name.to_pascal_case()
	for m in LEVEL_METAS:
		if item.has_meta(m):
			item.remove_meta(m)
	var blank: Node = (item.get_script() as Script).new()
	for p in item.get_property_list():
		if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or not (p.usage & PROPERTY_USAGE_STORAGE):
			continue
		var v = item.get(p.name)
		if v is Node:
			if not ids.has(v.get_instance_id()):
				item.set(p.name, null)        # a node outside the object: set on the instance
		elif not (v is Array and _has_node(v)):
			item.set(p.name, blank.get(p.name))
	blank.free()
	if item.has_method("refresh"):
		item.refresh()
	var prims := {}
	var shapes := {}
	for n in item.find_children("*", "", true, false):
		n.owner = item
	for n in _subtree(item):
		_fix_resources(n, prims, shapes)
	var path := COMPONENT_DIR.path_join(name + ".tscn")
	var ps := PackedScene.new()
	var err := ps.pack(item)
	if err == OK:
		err = ResourceSaver.save(ps, path)
	if err != OK:
		problems.append("could not save component %s (error %d)" % [path, err])
	var scene: PackedScene = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
	return {"name": name, "path": path, "scene": scene, "instances": 0, "with_child_overrides": 0, "overridden": {}}


func _has_node(a: Array) -> bool:
	for e in a:
		if e is Node:
			return true
	return false


## Give `target` the stored values of the original node where they differ.
## Returns the names of the properties that had to be set.
func _apply(entry: Dictionary, target: Node, inst: Node, ids: Dictionary) -> Array:
	var set_names: Array = []
	var props: Dictionary = entry.props
	for pn in props:
		var want = _translate(props[pn], inst, ids)
		if _same(want, target.get(pn)):
			continue
		target.set(pn, want)
		set_names.append(pn)
	var have_groups := _persistent_groups(target)
	if have_groups != entry.groups:
		problems.append("%s/%s: groups %s differ from the component scene's %s" % [inst.name, inst.get_path_to(target), entry.groups, have_groups])
	return set_names


## A stored value with references into the original object turned into
## references into the instance.
func _translate(v, inst: Node, ids: Dictionary):
	if v is Node:
		return inst.get_node(ids[v.get_instance_id()]) if ids.has(v.get_instance_id()) else v
	if v is Array and _has_node(v):
		var out = v.duplicate()
		for i in out.size():
			if out[i] is Node and ids.has(out[i].get_instance_id()):
				out[i] = inst.get_node(ids[out[i].get_instance_id()])
		return out
	return v


## Equal as far as a saved scene is concerned: the same value, the same file,
## or a generated resource (primitive mesh, shape) with the same contents.
func _same(a, b) -> bool:
	if typeof(a) != typeof(b):
		return false
	if a is Resource and b is Resource:
		if a == b:
			return true
		if a.get_class() != b.get_class():
			return false
		if a is Material or (a is Mesh and not (a is PrimitiveMesh)):
			return false           # file-backed: only the same object is the same
		return _resource_key(a) == _resource_key(b)
	return a == b


func _externalize(v, user: Node) -> void:
	if v is Material:
		_external_material(v, user)
	elif v is PrimitiveMesh and v.material:
		_external_material(v.material, user)


func _inside_instance(n: Node, root: Node) -> bool:
	var p := n.get_parent()
	while p != null and p != root:
		if _instance_roots.has(p.get_instance_id()):
			return true
		p = p.get_parent()
	return false


## After every replacement: references other nodes hold to a replaced node
## follow it, and instances whose insides differ from their scene are marked
## so the room scene stores the difference.
func _after_replacement(root: Node) -> void:
	for n in root.find_children("*", "", true, false):
		if n.has_meta("_bake_editable"):
			n.remove_meta("_bake_editable")
			n.owner = root
			root.set_editable_instance(n, true)
		if n.get_script() == null:
			continue
		for p in n.get_property_list():
			if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or not (p.usage & PROPERTY_USAGE_STORAGE):
				continue
			var v = n.get(p.name)
			if v is Node and _remap.has(v.get_instance_id()):
				n.set(p.name, _remap[v.get_instance_id()])
			elif v is Array and _has_node(v):
				for i in v.size():
					if v[i] is Node and _remap.has(v[i].get_instance_id()):
						v[i] = _remap[v[i].get_instance_id()]


# ------------------------------------------------------------------ level data as nodes
func _level_data_nodes(lv: Node3D, level: Level) -> void:
	var markers := _container(lv, "Markers")
	var places := [["player_start", level.player_start], ["extraction", Transform3D(Basis(), level.extraction_pos)], ["core_center", Transform3D(Basis(), level.expansion.core_center)]]
	for i in level.expansion.alarm_points.size():
		places.append(["alarm/%d" % i, Transform3D(Basis(), level.expansion.alarm_points[i])])
	for p in places:
		var m := LevelMarker.new()
		m.id = p[0]
		m.name = String(p[0]).replace("/", "_").to_pascal_case()
		_adopt(markers, m, lv)
		m.transform = p[1]
	var cover := _container(lv, "Cover")
	for i in level.cover_props.size():
		var a: AABB = level.cover_props[i]
		var room := Game.room_at(a.get_center())
		var c := CoverSource.new()
		c.name = "Cover_%03d_%s" % [i, room if room != "" else "outside"]
		_adopt(cover, c, lv)
		c.position = a.position
		c.size = a.size
	var spawns := _container(lv, "Spawns")
	for i in level.spawns.size():
		var s: Dictionary = level.spawns[i]
		var sp := SpawnPoint.new()
		sp.name = "Post_%02d_%s" % [i, s.group]
		sp.group = s.group
		sp.patrol.assign(s.patrol)
		_adopt(spawns, sp, lv)
		sp.position = s.pos
	var ambience := _container(lv, "Ambience")
	for room in level.bed_table:
		var cfg: Array = level.bed_table[room]
		if cfg[1] == "":
			continue
		var bed := AudioBed.new()
		bed.name = "Bed_" + room
		bed.room = room
		bed.stream = cfg[1]
		bed.volume_db = cfg[3]
		_adopt(ambience, bed, lv)
		bed.position = cfg[2]
	for n in lv.find_children("*", "", true, false):
		if n.owner == lv:
			_check_packed(n)


func _container(lv: Node3D, name: String) -> Node3D:
	var c := Node3D.new()
	c.name = name
	lv.add_child(c)
	c.owner = lv
	return c


func _adopt(parent: Node, n: Node, owner: Node) -> void:
	parent.add_child(n)
	n.owner = owner


## No packed array may be stored on a node (see the header).
func _check_packed(n: Node) -> void:
	for p in n.get_property_list():
		if not (p.usage & PROPERTY_USAGE_STORAGE):
			continue
		var is_meta := String(p.name).begins_with("metadata/")
		if not is_meta and not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var t: int = typeof(n.get(p.name)) if is_meta else p.type
		if t >= TYPE_PACKED_BYTE_ARRAY and t <= TYPE_PACKED_VECTOR4_ARRAY:
			problems.append("%s (%s) stores the packed array '%s'; use a typed Array instead" % [n.name, n.get_script().resource_path.get_file() if n.get_script() else n.get_class(), p.name])


# ------------------------------------------------------------------ references
## Each tag carries a running number, "<n>|<value>", so that BakedLevel can
## register things in the order the builders did: dictionaries and light lists
## are iterated by game code, and their order must not depend on the scene tree.
var _seq := 0


func _add_meta(n: Node, key: String, value: String) -> void:
	var cur: Array = Array(n.get_meta(key, []))
	for existing in cur:
		if String(existing).get_slice("|", 1) == value:
			return
	cur.append("%06d|%s" % [_seq, value])
	_seq += 1
	n.set_meta(key, cur)


func _tag_refs(obj: Object, prefix: String, skip: Array) -> void:
	for p in obj.get_property_list():
		if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or p.name in skip:
			continue
		var v = obj.get(p.name)
		var path: String = prefix + "/" + p.name
		if v is Node:
			_add_meta(v, BakedLevel.LEVEL_REFS, path)
		elif v is Dictionary:
			for k in v:
				if v[k] is Node:
					_add_meta(v[k], BakedLevel.LEVEL_REFS, "%s/%s" % [path, k])
		elif v is Array:
			for i in v.size():
				if v[i] is Node:
					_add_meta(v[i], BakedLevel.LEVEL_REFS, "%s/%d" % [path, i])
				elif v[i] is Array:
					for j in v[i].size():
						if v[i][j] is Node:
							_add_meta(v[i][j], BakedLevel.LEVEL_REFS, "%s/%d/%d" % [path, i, j])


## Nodes a scripted node keeps in stored (exported) script variables.
func _stored_node_refs(n: Node) -> Array:
	var out: Array = []
	for p in n.get_property_list():
		if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or not (p.usage & PROPERTY_USAGE_STORAGE):
			continue
		var v = n.get(p.name)
		if v is Node:
			out.append(v)
		elif v is Array:
			for e in v:
				if e is Node:
					out.append(e)
	return out


# ------------------------------------------------------------------ rooms
func _subtree_center(n: Node) -> Variant:
	var box := AABB()
	var first := true
	var nodes: Array = n.find_children("*", "", true, false)
	nodes.append(n)
	for c in nodes:
		var a = null
		if c is MeshInstance3D and c.mesh:
			a = c.global_transform * c.mesh.get_aabb()
		elif c is MultiMeshInstance3D and c.multimesh:
			a = c.global_transform * c.multimesh.get_aabb()
		elif c is CollisionShape3D and c.shape is BoxShape3D:
			a = c.global_transform * AABB(-c.shape.size * 0.5, c.shape.size)
		if a != null:
			box = a if first else box.merge(a)
			first = false
	if first:
		return (n as Node3D).global_position if n is Node3D else null
	return box.get_center()


func _room_for(n: Node) -> String:
	var c = _subtree_center(n)
	if c == null:
		notes.append("%s has no position; placed in the first room" % n.name)
		return Game.rooms.keys()[0]
	var r := Game.room_at(c)
	if r != "":
		return r
	var best := ""
	var best_d := INF
	for name in Game.rooms:
		var a: AABB = Game.rooms[name].aabb
		var q := Vector3(clampf(c.x, a.position.x, a.end.x), clampf(c.y, a.position.y, a.end.y), clampf(c.z, a.position.z, a.end.z))
		var d: float = q.distance_to(c)
		if d < best_d:
			best_d = d
			best = name
	return best


## Auto-generated node names ("@MeshInstance3D@4711") differ from run to run
## and say nothing. Give those nodes stable names that tell a person in the
## editor what they are looking at; nodes the builders named are left alone.
## Names are for people only: no code and no check reads them.
func _rename_children(parent: Node, top := true) -> void:
	var used := {}
	for c in parent.get_children():
		if not String(c.name).contains("@"):
			used[String(c.name)] = true
	var prev_name := ""
	var prev_center = null
	for c in parent.get_children():
		var nm := String(c.name)
		if nm.contains("@"):
			var base := _describe_node(c) if top else ""
			if top and c is StaticBody3D and c.get_script() == null and prev_center != null and (c as Node3D).position.distance_to(prev_center) < 0.02:
				base = prev_name + "_Collider"       # the collision body the builder made for the object before it
			if base == "":
				base = nm.trim_prefix("@")
				var at := base.rfind("@")
				if at >= 0:
					base = base.left(at)
				if base == "":
					base = c.get_class()
			var cand := base
			var k := 2
			while used.has(cand):
				cand = "%s_%d" % [base, k]
				k += 1
			used[cand] = true
			c.name = cand
		if top and not (c is StaticBody3D and c.get_script() == null):
			prev_name = String(c.name)
			prev_center = _mesh_center(c, Transform3D.IDENTITY)
		_rename_children(c, false)


## Centre of the meshes of an object that is not in the scene tree (so has no
## global transform), in its container's space. null without a mesh.
func _mesh_center(n: Node, parent_xf: Transform3D) -> Variant:
	var boxes: Array = []
	_mesh_boxes(n, parent_xf, boxes)
	if boxes.is_empty():
		return null
	var box: AABB = boxes[0]
	for b in boxes:
		box = box.merge(b)
	return box.get_center()


func _mesh_boxes(n: Node, parent_xf: Transform3D, out: Array) -> void:
	var xf := parent_xf * (n as Node3D).transform if n is Node3D else parent_xf
	if n is MeshInstance3D and n.mesh:
		out.append(xf * (n as MeshInstance3D).mesh.get_aabb())
	for c in n.get_children():
		_mesh_boxes(c, xf, out)


## A name for a top-level object from what it is made of. "" = no better name.
func _describe_node(n: Node) -> String:
	var kind := _component_kind(n)
	if kind != "":
		return kind.to_pascal_case()
	if n is Label3D:
		return "Sign_" + _word(String((n as Label3D).text).replace("\n", " "), 28)
	if n is Decal:
		var tex: Texture2D = (n as Decal).texture_albedo
		return "Decal_" + (tex.resource_path.get_file().get_basename() if tex and tex.resource_path != "" else "plain")
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		var shape := "Mesh"
		if mi.mesh is BoxMesh:
			shape = "Box"
		elif mi.mesh is CylinderMesh:
			shape = "Cylinder"
		elif mi.mesh is PrimitiveMesh:
			shape = mi.mesh.get_class().trim_suffix("Mesh")
		var mat: Material = mi.material_override if mi.material_override else (mi.mesh.surface_get_material(0) if mi.mesh and mi.mesh.get_surface_count() > 0 else null)
		var mname := String(_matlib_keys.get(mat.get_instance_id(), "")) if mat else ""
		if mname == "" and mat and mat.resource_path != "" and not mat.resource_path.contains("::"):
			mname = mat.resource_path.get_file().get_basename()
		return shape + ("_" + _word(mname, 24) if mname != "" else "")
	if n is StaticBody3D and n.get_script() == null:
		return "Collider"
	if n.get_class() == "Node3D" and n.get_script() == null and n.get_child_count() > 0:
		# A model the builder placed: named after what its parts have in common
		# ("server_rack_body", "server_rack_leds_green" -> "server_rack").
		var names: Array = []
		for c in n.get_children():
			if not String(c.name).contains("@"):
				names.append(String(c.name))
		if names.is_empty():
			return ""
		var common: String = names[0]
		for s in names:
			while common != "" and not String(s).begins_with(common):
				common = common.left(common.length() - 1)
		if names.size() == 1:
			for suffix in ["_body", "_scr", "_lens"]:
				common = common.trim_suffix(suffix)
		else:
			for s in names:      # stop at a whole word: "emergency_l" -> "emergency"
				if String(s).length() > common.length() and String(s)[common.length()] != "_" and not common.ends_with("_"):
					common = common.left(maxi(0, common.rfind("_")))
					break
		common = common.rstrip("_")
		return common if common.length() >= 3 else String(names[0])
	return ""


## A string as part of a node name: letters, digits and underscores, shortened.
func _word(s: String, limit: int) -> String:
	var out := ""
	for ch in s.strip_edges():
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9"):
			out += ch
		elif not out.ends_with("_"):
			out += "_"
		if out.length() >= limit:
			break
	return out.rstrip("_")


# ------------------------------------------------------------------ resources
func _fix_resources(n: Node, prims: Dictionary, shapes: Dictionary) -> void:
	for p in n.get_property_list():
		if not (p.usage & PROPERTY_USAGE_STORAGE):
			continue
		var v = n.get(p.name)
		if v is Material:
			_external_material(v, n)
		elif v is PrimitiveMesh:
			_counts.primitive_meshes_before += 1
			if v.material:
				_external_material(v.material, n)
			var key := _resource_key(v)
			if not prims.has(key):
				prims[key] = v
				_counts.primitive_meshes_after += 1
			elif prims[key] != v:
				n.set(p.name, prims[key])
		elif v is Mesh:
			_mesh(v, n)
		elif v is MultiMesh:
			if v.mesh:
				_mesh(v.mesh, n)
		elif v is Shape3D:
			_counts.shapes_before += 1
			var skey := _resource_key(v)
			if not shapes.has(skey):
				shapes[skey] = v
				_counts.shapes_after += 1
			elif shapes[skey] != v:
				n.set(p.name, shapes[skey])


func _mesh(m: Mesh, n: Node) -> void:
	var path := m.resource_path
	if path != "" and not path.contains("::"):
		_counts.model_mesh_references += 1
		return
	if path.contains("::"):
		problems.append("%s uses a mesh that lives inside another file (%s) and would be copied into the scene" % [n.name, path])
		return
	_counts.generated_meshes += 1     # geometry made in code (no source file): saved in the scene
	for i in m.get_surface_count():
		var sm := m.surface_get_material(i)
		if sm:
			_external_material(sm, n)


## Identity of a generated resource (primitive mesh, shape, ...): its class and
## stored property values. A resource it uses counts by its file, or, when it
## has none of its own, by its contents in turn.
func _resource_key(r: Resource, depth := 0) -> String:
	var parts := PackedStringArray([r.get_class()])
	for p in r.get_property_list():
		if not (p.usage & PROPERTY_USAGE_STORAGE) or p.name in ["resource_local_to_scene", "resource_name", "resource_path", "resource_scene_unique_id", "script"]:
			continue
		var v = r.get(p.name)
		var text := ""
		if v is Resource and (v.resource_path == "" or v.resource_path.contains("::")) and depth < 4 and not (v is Mesh and not (v is PrimitiveMesh)):
			text = "{" + _resource_key(v, depth + 1) + "}"
		elif v is Resource and v.resource_path != "" and not v.resource_path.contains("::"):
			text = v.resource_path
		elif v is Object:
			text = str(v.get_instance_id())
		else:
			text = var_to_str(v)
		parts.append("%s=%s" % [p.name, text])
	return "|".join(parts)


func _external_material(m: Material, user: Node) -> void:
	var id := m.get_instance_id()
	if _mat_files.has(id):
		return
	var path := m.resource_path
	if path != "" and not path.contains("::"):
		_mat_files[id] = path
		return
	if path.contains("::"):
		problems.append("%s references a material that lives inside another file (%s) and would be copied into the scene" % [user.name, path])
		return
	if m is ShaderMaterial and m.shader and m.shader.resource_path == "":
		var sid: int = m.shader.get_instance_id()
		if not _shader_files.has(sid):
			var sname := _unique_name("shader_" + m.shader.code.md5_text().left(8))
			var spath := mat_dir.path_join(sname + ".gdshader")
			if ResourceSaver.save(m.shader, spath) != OK:
				problems.append("could not save shader " + spath)
			m.shader.take_over_path(spath)
			_shader_files[sid] = spath
			_counts.shaders += 1
	var base: String = _matlib_keys.get(id, "")
	if base != "":
		m.set_meta(BakedLevel.MATLIB_KEY, base)
		_shared_with_matlib.append(m)
	if base == "":
		base = "material_" + m.get_class().to_lower()
	base = base.to_lower().validate_filename().replace(" ", "_").replace(".", "_").trim_prefix("_")
	var name := _unique_name(base)
	var file := mat_dir.path_join(name + ".tres")
	# Which shader parameters the material leaves unset must be read before
	# saving: saving reads every parameter, which fills in the defaults.
	var unset := {}
	if m is ShaderMaterial and m.shader:
		for u in m.shader.get_shader_uniform_list():
			if m.get_shader_parameter(u.name) == null:
				unset["shader_parameter/%s = " % u.name] = true
	if ResourceSaver.save(m, file) != OK:
		problems.append("could not save material " + file)
	if not unset.is_empty():
		_strip_shader_params(unset, file)
		for u in m.shader.get_shader_uniform_list():
			if unset.has("shader_parameter/%s = " % u.name):
				m.set_shader_parameter(u.name, null)
	m.take_over_path(file)
	_mat_files[id] = file
	_counts.materials += 1


## The saver writes every shader parameter, including those the material never
## set (it reads back the shader's default for them). A material loaded from
## that file would then carry explicit values where the original had none:
## the same picture today, but no longer the same material, and it would stop
## following the shader if a default changed. Remove the lines for parameters
## the original leaves unset.
func _strip_shader_params(unset: Dictionary, file: String) -> void:
	var kept := PackedStringArray()
	for line in FileAccess.get_file_as_string(file).split(char(10)):
		var drop := false
		for prefix in unset:
			if line.begins_with(prefix):
				drop = true
		if not drop:
			kept.append(line)
	var f := FileAccess.open(file, FileAccess.WRITE)
	f.store_string(char(10).join(kept))
	f.close()


func _unique_name(base: String) -> String:
	var cand := base
	var k := 2
	while _mat_names.has(cand):
		cand = "%s_%d" % [base, k]
		k += 1
	_mat_names[cand] = true
	return cand
