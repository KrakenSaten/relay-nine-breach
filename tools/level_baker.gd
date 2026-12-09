extends RefCounted
## Level baker: writes the procedurally built facility out as Godot scenes.
##
##   godot --path . -- --bake-level        (not --headless; see bake())
##
## main.gd builds the reference level (LevelBuilder with the fixed seed, before
## the mission adds anything), hands it to bake(), and quits. Output, next to
## the level scene path given by main.gd:
##
##   <level>.tscn           BakedLevel root: NavRegion, Dynamic, one instance
##                          of each room scene, and the level's data fields
##   rooms/<room>.tscn      RoomVolume root with Static / Dynamic / Fixtures
##   materials/*.tres       every material the level uses, once
##   bake_report.json       what was written, and anything suspicious
##
## The tool moves the nodes the builders made; it does not recreate them. So
## what the scenes hold is what the builders produced, and the level
## fingerprint (validation/) can prove it.
##
## Rules it enforces:
##  * a mesh from an imported model is referenced, never copied into a scene
##    (run tools/glb_external_resources.gd first; the bake fails otherwise);
##  * a material is saved once and shared by every room that uses it;
##  * identical primitive meshes and collision shapes share one resource
##    within a room scene;
##  * a node reference stored by a script must stay inside one room scene.

const NAV_GROUP := "level_nav_source"
const BUCKETS := ["Static", "Dynamic", "Fixtures"]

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


func bake(level: LevelBuilder, scene_path: String) -> int:
	out_dir = scene_path.get_base_dir()
	mat_dir = out_dir.path_join("materials")
	for d in [out_dir, out_dir.path_join("rooms"), mat_dir]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))
	for f in DirAccess.get_files_at(mat_dir):
		if not f.ends_with(".uid"):      # keep the identifiers Godot assigned to the shader files
			DirAccess.remove_absolute(ProjectSettings.globalize_path(mat_dir.path_join(f)))
	for f in DirAccess.get_files_at(out_dir.path_join("rooms")):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(out_dir.path_join("rooms").path_join(f)))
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

	# 2. Tag what other systems reach through fields, so BakedLevel can refill them.
	_tag_refs(level, "level", ["nav", "dyn", "props_root", "_kit_root", "expansion", "_beds", "rng"])
	_tag_refs(level.expansion, "ex", ["level", "b", "kit", "env"])
	for room in Game.rooms:
		for l in Game.rooms[room].lights:
			if is_instance_valid(l):
				_add_meta(l, BakedLevel.ROOM_LIT, room)

	# 3. Which room does each placed object belong to?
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

	# 4. A stored node reference must not leave its room scene.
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

	# 5. Room scenes.
	var room_report := {}
	for i in room_names.size():
		var r: String = room_names[i]
		var root := RoomVolume.new()
		root.name = r
		root.room_name = r
		root.bounds = Game.rooms[r].aabb
		root.order = i
		var prims := {}
		var shapes := {}
		var n_nodes := 0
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
			n.owner = root
			n.scene_file_path = ""      # an instanced model becomes plain nodes (its meshes stay external)
			_fix_resources(n, prims, shapes)
			n_nodes += 1
		var path := out_dir.path_join("rooms").path_join(r + ".tscn")
		var ps := PackedScene.new()
		var err := ps.pack(root)
		if err == OK:
			err = ResourceSaver.save(ps, path)
		if err != OK:
			problems.append("could not save %s (error %d)" % [path, err])
		room_report[r] = {"nodes": n_nodes, "static": rooms[r]["Static"].size(), "dynamic": rooms[r]["Dynamic"].size(), "fixtures": rooms[r]["Fixtures"].size(), "primitive_meshes": prims.size(), "shapes": shapes.size()}
		root.free()

	# 6. Level scene.
	var lv := BakedLevel.new()
	lv.name = "Level"
	lv.cover_props = level.cover_props.duplicate(true)
	lv.spawns = level.spawns.duplicate(true)
	lv.player_start = level.player_start
	lv.extraction_pos = level.extraction_pos
	lv.bed_table = level.bed_table.duplicate(true)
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
	var lps := PackedScene.new()
	var lerr := lps.pack(lv)
	if lerr == OK:
		lerr = ResourceSaver.save(lps, scene_path)
	if lerr != OK:
		problems.append("could not save %s (error %d)" % [scene_path, lerr])
	lv.free()

	# 7. What ended up in the files.
	var embedded := 0
	var bytes := 0
	var scene_files: Array = [scene_path]
	for r in room_names:
		scene_files.append(out_dir.path_join("rooms").path_join(r + ".tscn"))
	for f in scene_files:
		var text := FileAccess.get_file_as_string(f)
		bytes += text.length()
		embedded += text.count("[sub_resource type=\"ArrayMesh\"")
	if embedded != _counts.generated_meshes:
		problems.append("%d ArrayMesh resources are embedded in the scenes but only %d generated meshes were expected: a model mesh has been copied into a scene (run tools/glb_external_resources.gd and re-import)" % [embedded, _counts.generated_meshes])
	report = {
		"level": scene_path, "seed": Level.REFERENCE_SEED, "rooms": room_report,
		"scene_bytes": bytes, "embedded_array_meshes": embedded, "references_moved_between_rooms": moved,
		"counts": _counts, "notes": notes, "problems": problems,
	}
	var rf := FileAccess.open(out_dir.path_join("bake_report.json"), FileAccess.WRITE)
	rf.store_string(JSON.stringify(report, "  ") + "\n")
	rf.close()
	print("LEVEL BAKE: %d rooms, %d bytes of scene text, %d materials, %d model-mesh references, %d generated meshes, primitive meshes %d -> %d, shapes %d -> %d" % [room_names.size(), bytes, _counts.materials, _counts.model_mesh_references, _counts.generated_meshes, _counts.primitive_meshes_before, _counts.primitive_meshes_after, _counts.shapes_before, _counts.shapes_after])
	for p in problems:
		printerr("LEVEL BAKE PROBLEM: " + p)
	print("LEVEL BAKE: %s" % ("FAILED" if not problems.is_empty() else "ok -> " + scene_path))
	return 1 if not problems.is_empty() else 0


# ------------------------------------------------------------------ references
## Each tag carries a running number, "<n>|<value>", so that BakedLevel can
## register things in the order the builders did: dictionaries and light lists
## are iterated by game code, and their order must not depend on the scene tree.
var _seq := 0


func _add_meta(n: Node, key: String, value: String) -> void:
	var cur: PackedStringArray = n.get_meta(key, PackedStringArray())
	for existing in cur:
		if existing.get_slice("|", 1) == value:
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


## Auto-generated node names ("@MeshInstance3D@4711") differ from run to run.
## Give those nodes stable, readable names; named nodes are left alone.
func _rename_children(parent: Node) -> void:
	var used := {}
	for c in parent.get_children():
		if not String(c.name).contains("@"):
			used[String(c.name)] = true
	for c in parent.get_children():
		var nm := String(c.name)
		if nm.contains("@"):
			var base := nm.trim_prefix("@")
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
		_rename_children(c)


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
	_counts.generated_meshes += 1     # geometry made in code (no source file): saved in the room scene
	for i in m.get_surface_count():
		var sm := m.surface_get_material(i)
		if sm:
			_external_material(sm, n)


## Identity of a primitive mesh or shape: its class and stored property values.
func _resource_key(r: Resource) -> String:
	var parts := PackedStringArray([r.get_class()])
	for p in r.get_property_list():
		if not (p.usage & PROPERTY_USAGE_STORAGE) or p.name in ["resource_local_to_scene", "resource_name", "resource_path", "resource_scene_unique_id", "script"]:
			continue
		var v = r.get(p.name)
		parts.append("%s=%s" % [p.name, str(v.get_instance_id()) if v is Object else var_to_str(v)])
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
