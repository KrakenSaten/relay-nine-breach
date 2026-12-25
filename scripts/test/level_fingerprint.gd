extends RefCounted
## Level fingerprint (M5.2 stage 0): a canonical text description of the loaded
## facility, used to prove that a structural change left the level unchanged.
##
## What is recorded is content, never structure: no node names, node paths or
## resource file names, because the scene conversion will change all of those.
## Every entry is one line, "<key>\t<numbers>": the key holds everything that
## is not a measurement (types, flags, signatures), the numbers are rounded to
## 0.001 (1 mm for positions). Lines are sorted inside each section, so two
## fingerprints of the same level are the same text and `git diff` shows
## exactly what moved.
##
## Sections: environment, rooms, colliders, meshes, multimeshes, materials,
## lights, probes, doors, interactables, labels, decals, audio, reverb,
## particles, markers, mission_spawns, cover, navigation, census.

const FORMAT := 2
const STEP := 0.001

var main: Node
var player: Node
var sections := {}          # name -> Array[String]
var _materials := {}        # short hash -> full signature
var _flicker_base := {}     # Light3D -> authored energy (flicker lights)
var _census := {}           # "scope|class" -> node count


static func capture(main_node: Node) -> RefCounted:
	var fp = new()
	fp.main = main_node
	fp.player = main_node.player
	fp._collect()
	return fp


# ------------------------------------------------------------------ formatting
static func num(v: float) -> String:
	var s := snappedf(v, STEP)
	if absf(s) < STEP * 0.5:
		s = 0.0
	return "%.3f" % s


static func nums(values: Array) -> String:
	var out := PackedStringArray()
	for v in values:
		out.append(num(float(v)))
	return ",".join(out)


static func v3(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func aabb6(a: AABB) -> Array:
	a = a.abs()
	return [a.position.x, a.position.y, a.position.z, a.end.x, a.end.y, a.end.z]


## Rotation as a quaternion with a fixed sign, so equal rotations print equally.
static func quat4(b: Basis) -> Array:
	var q := b.orthonormalized().get_rotation_quaternion()
	var lead := q.w
	if absf(lead) < 0.0005:
		lead = q.x if absf(q.x) >= 0.0005 else (q.y if absf(q.y) >= 0.0005 else q.z)
	if lead < 0.0:
		q = -q
	return [q.x, q.y, q.z, q.w]


static func world_aabb(xf: Transform3D, local: AABB) -> AABB:
	return xf * local


## The local bounds of a MultiMesh, as the renderer reports them.
##
## Narrow exception for headless runs (M6.0, audit BR-42): the dummy renderer
## of `--headless` keeps a MultiMesh's instance buffer but implements neither
## get_aabb() (it returns an empty box) nor get_instance_transform() (identity),
## so the line came out as a point at the node's origin and every headless
## fingerprint differed from the references in exactly this one line. There,
## and only there, the bounds are rebuilt from the instance buffer the way the
## renderers build them: the union of the mesh's box under every instance
## transform (a custom AABB, if set, wins, as it does in the renderers). This
## reproduces the recorded reference to the millimetre. With a real renderer
## the reported value is used unchanged; nothing else in the fingerprint is
## treated differently in a headless run.
static func multimesh_aabb(mm: MultiMesh) -> AABB:
	if DisplayServer.get_name() != "headless":
		return mm.get_aabb()
	if mm.custom_aabb.size != Vector3.ZERO:
		return mm.custom_aabb
	if mm.mesh == null or mm.instance_count <= 0 or mm.transform_format != MultiMesh.TRANSFORM_3D:
		return mm.get_aabb()
	var buf := mm.buffer
	var stride := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
	if buf.size() < mm.instance_count * stride:
		return mm.get_aabb()   # no instance data to rebuild from: report what the renderer says
	var local := mm.mesh.get_aabb()
	var box := AABB()
	for i in mm.instance_count:
		# A 3D instance is stored as the rows of its 3x4 matrix.
		var o := i * stride
		var t := Transform3D(Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]), Vector3(buf[o + 2], buf[o + 6], buf[o + 10])), Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))
		box = (t * local) if i == 0 else box.merge(t * local)
	return box


func _add(section: String, key: String, values: Array = []) -> void:
	if not sections.has(section):
		sections[section] = []
	sections[section].append(key + "\t" + nums(values))


# ------------------------------------------------------------------ signatures
static func _tex_sig(t: Texture2D) -> String:
	if t == null:
		return "-"
	var p := t.resource_path
	if p != "" and not ("::" in p):
		return p.trim_prefix("res://")
	return "%s:%dx%d" % [t.get_class(), t.get_width(), t.get_height()]


static func _col(c: Color) -> String:
	return c.to_html(true)


func _material_sig(m: Material) -> String:
	if m == null:
		return "none"
	var full := ""
	if m is BaseMaterial3D:
		var b: BaseMaterial3D = m
		full = "|".join([
			"std", _col(b.albedo_color), _tex_sig(b.albedo_texture),
			"m" + num(b.metallic), _tex_sig(b.metallic_texture),
			"r" + num(b.roughness), _tex_sig(b.roughness_texture),
			"n%s" % b.normal_enabled, _tex_sig(b.normal_texture), num(b.normal_scale),
			"ao%s" % b.ao_enabled, _tex_sig(b.ao_texture),
			"e%s" % b.emission_enabled, _col(b.emission), num(b.emission_energy_multiplier), _tex_sig(b.emission_texture),
			"t%d" % b.transparency, "sh%d" % b.shading_mode, "cull%d" % b.cull_mode, "bl%d" % b.blend_mode,
			"tri%s%s" % [b.uv1_triplanar, b.uv1_world_triplanar], nums(v3(b.uv1_scale)), nums(v3(b.uv1_offset)),
			"f%d" % b.texture_filter, "dd%d" % b.depth_draw_mode, "nd%s" % b.no_depth_test,
			"bb%d" % b.billboard_mode, "rim%s" % b.rim_enabled, "cc%s" % b.clearcoat_enabled,
			"rf%s" % b.refraction_enabled, "df%d" % b.distance_fade_mode, "sp%d" % b.specular_mode, num(b.metallic_specular),
		])
	elif m is ShaderMaterial:
		var sm: ShaderMaterial = m
		var code := sm.shader.code if sm.shader else ""
		var params := PackedStringArray()
		if sm.shader:
			for u in sm.shader.get_shader_uniform_list():
				var val = sm.get_shader_parameter(u.name)
				params.append("%s=%s" % [u.name, _tex_sig(val) if val is Texture2D else str(val)])
		full = "shader|%s|%s" % [code.md5_text(), ";".join(params)]
	else:
		full = m.get_class()
	var h := full.md5_text().left(10)
	_materials[h] = full
	return h


func _mesh_sig(mesh: Mesh) -> String:
	if mesh == null:
		return "nomesh"
	var verts := 0
	if mesh is ArrayMesh:
		for i in mesh.get_surface_count():
			verts += (mesh as ArrayMesh).surface_get_array_len(i)
	return "%s:%d:%d:%s" % [mesh.get_class(), mesh.get_surface_count(), verts, nums(v3(mesh.get_aabb().size))]


func _surface_materials(mi: GeometryInstance3D, mesh: Mesh) -> String:
	if mi.material_override:
		return "ovr:" + _material_sig(mi.material_override)
	var out := PackedStringArray()
	if mesh:
		for i in mesh.get_surface_count():
			var m: Material = null
			if mi is MeshInstance3D:
				m = (mi as MeshInstance3D).get_active_material(i)
			else:
				m = mesh.surface_get_material(i)
			out.append(_material_sig(m))
	return "+".join(out)


static func _shape_sig(s: Shape3D) -> Array:
	# -> [signature, local AABB]
	if s is BoxShape3D:
		return ["box", AABB(-s.size * 0.5, s.size)]
	if s is SphereShape3D:
		return ["sphere", AABB(-Vector3.ONE * s.radius, Vector3.ONE * s.radius * 2.0)]
	if s is CapsuleShape3D:
		return ["capsule", AABB(Vector3(-s.radius, -s.height * 0.5, -s.radius), Vector3(s.radius * 2.0, s.height, s.radius * 2.0))]
	if s is CylinderShape3D:
		return ["cylinder", AABB(Vector3(-s.radius, -s.height * 0.5, -s.radius), Vector3(s.radius * 2.0, s.height, s.radius * 2.0))]
	var box := AABB()
	var n := 0
	var pts := PackedVector3Array()
	if s is ConvexPolygonShape3D:
		pts = s.points
	elif s is ConcavePolygonShape3D:
		pts = s.get_faces()
	for p in pts:
		box = AABB(p, Vector3.ZERO) if n == 0 else box.expand(p)
		n += 1
	return ["%s:%d" % [s.get_class(), n], box]


# ------------------------------------------------------------------ collection
func _collect() -> void:
	for f in main._flicker:
		_flicker_base[f[0]] = f[1]
	_environment()
	_rooms()
	_walk(main, "Main")
	_doors()
	_markers()
	_mission()
	_cover()
	_navigation()
	for ck in _census:
		_add("census", ck, [_census[ck]])
	for h in _materials:
		_add("materials", h + " = " + _materials[h])
	for name in sections:
		sections[name].sort()


func _skip(n: Node) -> bool:
	return n is CanvasLayer or n == player or n is Teslabot or n.name == "Autopilot" or n is Camera3D and n.get_parent() == main


func _walk(n: Node, scope: String) -> void:
	for c in n.get_children():
		if _skip(c):
			continue
		var s := scope
		if n == main:
			s = String(c.name) if String(c.name) in ["Level", "Mission"] else "Main"
		_node(c, s)
		_walk(c, s)


func _room_of_light(l: Node) -> String:
	for name in Game.rooms:
		if l in Game.rooms[name].lights:
			return name
	return ""


func _node(n: Node, scope: String) -> void:
	# Effects pooled under the scene root are runtime machinery, not the level.
	var in_level := scope != "Main"
	if in_level:
		var ck := "%s|%s" % [scope, n.get_class()]
		_census[ck] = _census.get(ck, 0) + 1
	if n is CollisionShape3D and in_level:
		var cs: CollisionShape3D = n
		var body := cs.get_parent() as CollisionObject3D
		if cs.shape and body:
			var sig := _shape_sig(cs.shape)
			_add("colliders", "%s|%s|%s|layer%d|mask%d|surface=%s|disabled=%s" % [scope, body.get_class(), sig[0], body.collision_layer, body.collision_mask, str(body.get_meta("surface", "")), cs.disabled],
				aabb6(world_aabb(cs.global_transform, sig[1])) + quat4(cs.global_transform.basis))
	elif n is MultiMeshInstance3D and in_level:
		var mm: MultiMeshInstance3D = n
		if mm.multimesh:
			_add("multimeshes", "%s|%s|%s|n%d|shadow%d|vis=%s" % [scope, _mesh_sig(mm.multimesh.mesh), _surface_materials(mm, mm.multimesh.mesh), mm.multimesh.instance_count, mm.cast_shadow, mm.is_visible_in_tree()],
				aabb6(world_aabb(mm.global_transform, multimesh_aabb(mm.multimesh))))
	elif n is MeshInstance3D and in_level:
		var mi: MeshInstance3D = n
		if mi.mesh:
			_add("meshes", "%s|%s|%s|shadow%d|vis=%s|layers%d|gi%d|range=%s" % [scope, _mesh_sig(mi.mesh), _surface_materials(mi, mi.mesh), mi.cast_shadow, mi.is_visible_in_tree(), mi.layers, mi.gi_mode, num(mi.visibility_range_end)],
				aabb6(world_aabb(mi.global_transform, mi.mesh.get_aabb())) + quat4(mi.global_transform.basis))
	elif n is Light3D and in_level:
		var l: Light3D = n
		var energy: float = _flicker_base.get(l, l.light_energy)
		var key := "%s|%s|room=%s|shadow=%s|vis=%s|flicker=%s|%s|bake%d" % [scope, l.get_class(), _room_of_light(l), l.shadow_enabled, l.visible, l.has_meta("flicker"), _col(l.light_color), l.light_bake_mode]
		var vals: Array = v3(l.global_position) + v3(-l.global_transform.basis.z.normalized() if not (l is OmniLight3D) else Vector3.ZERO)
		vals += [energy, l.light_indirect_energy, l.light_volumetric_fog_energy, l.light_specular, l.distance_fade_begin if l.distance_fade_enabled else -1.0, l.distance_fade_length if l.distance_fade_enabled else -1.0]
		if l is OmniLight3D:
			vals += [l.omni_range, l.omni_attenuation]
		elif l is SpotLight3D:
			vals += [l.spot_range, l.spot_attenuation, l.spot_angle, l.spot_angle_attenuation]
		_add("lights", key, vals)
	elif n is ReflectionProbe and in_level:
		var p: ReflectionProbe = n
		_add("probes", "%s|update%d|interior=%s|box=%s|shadows=%s|ambient%d|cull%d" % [scope, p.update_mode, p.interior, p.box_projection, p.enable_shadows, p.ambient_mode, p.cull_mask],
			v3(p.global_position) + v3(p.size) + v3(p.origin_offset) + [p.intensity, p.max_distance])
	elif n is Label3D and in_level:
		var lb: Label3D = n
		var text := lb.text
		var note := lb.get_parent()
		if note and note.get_script() and note.get_script().resource_path.get_file() == "code_note.gd" and text == str(note.get("code")):
			text = "<code>"   # the arms locker draws a new code at every start, by design
		_add("labels", "%s|%s|size%d|%s|bb%d|vis=%s" % [scope, text.c_escape(), lb.font_size, _col(lb.modulate), lb.billboard, lb.is_visible_in_tree()],
			v3(lb.global_position) + quat4(lb.global_transform.basis) + [lb.pixel_size])
	elif n is Decal and in_level:
		var d: Decal = n
		_add("decals", "%s|%s|%s|%s|vis=%s" % [scope, _tex_sig(d.texture_albedo), _tex_sig(d.texture_normal), _col(d.modulate), d.is_visible_in_tree()],
			v3(d.global_position) + quat4(d.global_transform.basis) + v3(d.size) + [d.albedo_mix, d.normal_fade])
	elif n is AudioStreamPlayer3D and in_level:
		var a: AudioStreamPlayer3D = n
		# volume and filter cutoff of the room beds follow the listener; not recorded
		_add("audio", "%s|%s|bus=%s" % [scope, _stream_sig(a.stream), a.bus], v3(a.global_position) + [a.max_distance, a.unit_size, a.panning_strength])
	elif n is GPUParticlesCollisionHeightField3D:
		var hf: GPUParticlesCollisionHeightField3D = n
		_add("particles", "%s|heightfield|res%d|update%d" % [scope, hf.resolution, hf.update_mode], v3(hf.global_position) + v3(hf.size))
	elif n is GPUParticles3D and (n as GPUParticles3D).emitting and not (n as GPUParticles3D).one_shot:
		# continuous emitters only: dust volumes and level effects, not pooled one-shots
		var gp: GPUParticles3D = n
		_add("particles", "%s|emitter|n%d" % [scope, gp.amount], v3(gp.global_position) + aabb6(gp.visibility_aabb) + [gp.lifetime])
	if in_level and n is Area3D and (n as Area3D).reverb_bus_enabled:
		# Added in M5.2 stage 2: the editor cannot keep a reverb zone's bus name
		# across a save (the buses exist only while the game runs), and no
		# section recorded it.
		var rz: Area3D = n
		_add("reverb", "%s|bus=%s" % [scope, rz.reverb_bus_name], v3(rz.global_position) + [rz.reverb_bus_amount, rz.reverb_bus_uniformity])
	if in_level and n.has_method("get_prompt") and n is Node3D:
		var groups := PackedStringArray()
		for g in n.get_groups():
			if not String(g).begins_with("_"):
				groups.append(String(g))
		groups.sort()
		_add("interactables", "%s|%s|groups=%s|prompt=%s" % [scope, n.get_class(), ",".join(groups), str(n.get_prompt(player)).c_escape()], v3((n as Node3D).global_position))


static func _stream_sig(s: AudioStream) -> String:
	if s == null:
		return "-"
	var p := s.resource_path
	if p != "" and not ("::" in p):
		return p.get_file()
	return "%s:%.2fs" % [s.get_class(), s.get_length()]


func _environment() -> void:
	var skip := ["resource_local_to_scene", "resource_name", "resource_path", "resource_scene_unique_id", "script"]
	for res in [main.env, main.env.sky if main.env.sky else null]:
		if res == null:
			continue
		for p in res.get_property_list():
			if not (p.usage & PROPERTY_USAGE_STORAGE) or p.name in skip:
				continue
			var v = res.get(p.name)
			if v is float:
				v = num(v)
			elif v is Color:
				v = _col(v)
			elif v is Resource:
				v = v.get_class()
			_add("environment", "%s.%s=%s" % [res.get_class(), p.name, str(v)])


func _rooms() -> void:
	for name in Game.rooms:
		var r: Dictionary = Game.rooms[name]
		_add("rooms", "%s|lit=%s|lights=%d" % [name, r.lit, r.lights.size()], aabb6(r.aabb))


func _doors() -> void:
	for id in main.level.doors:
		var d: Door = main.level.doors[id]
		_add("doors", "%s|locked=%s|reason=%s" % [id, d.locked, d.lock_reason],
			v3(d.global_position) + [d.base_yaw, d.width, d.open_angle, d.target, d.max_open[1], d.max_open[-1], d.speed])


func _markers() -> void:
	var lv: Level = main.level
	_add("markers", "player_start", v3(lv.player_start.origin) + quat4(lv.player_start.basis))
	_add("markers", "extraction", v3(lv.extraction_pos))
	if lv.extraction_area:
		_add("markers", "extraction_area", v3(lv.extraction_area.global_position))
	if lv.console:
		_add("markers", "console", v3(lv.console.global_position))
	for s in lv.spawns:
		_add("markers", "level_spawn|group=%s|patrol=%d" % [str(s.get("group", "")), (s.get("patrol", []) as Array).size()], v3(s.pos) + [float(s.get("yaw", 0.0))])
	var ex: ExpansionState = lv.expansion
	if ex:
		_add("markers", "core_center", v3(ex.core_center))
		for i in ex.alarm_points.size():
			_add("markers", "alarm_point", v3(ex.alarm_points[i]))
		_add("markers", "stations|breakers=%d|capacitors=%d|caches=%d|emergency_lights=%d" % [ex.breakers.size(), ex.capacitors.size(), ex.caches.size(), ex.emergency_lights.size()])


func _mission() -> void:
	var m: MissionRunner = main.mission
	for id in m.specs:
		var s: Dictionary = m.specs[id]
		var vals: Array = v3(s.pos) + v3(s.face) + [float(s.leash)]
		for p in s.patrol:
			vals += v3(p)
		_add("mission_spawns", "%s|dormant=%s|hunt=%s|patrol=%d|start=%s" % [id, s.dormant, s.hunt, s.patrol.size(), id in main.mission.start_set], vals)
	_add("mission_spawns", "_tunables|lift=%s|board=%s|restore_rifle=%d|restore_pistol=%d|upload=%s|connect=%s" % [num(main.mission.def.tunable("lift_time")), num(main.mission.def.tunable("board_time")), main.mission.def.restore_min_ammo[0], main.mission.def.restore_min_ammo[1], num(main.level.console.UPLOAD_TIME), num(main.level.console.CONNECT_TIME)])


func _cover() -> void:
	for c in main.director.cover_points:
		var vals: Array = v3(c.pos) + v3(c.normal) + v3(c.peek)
		if c.has("peek2"):
			vals += v3(c.peek2)
		_add("cover", "cover|peek2=%s" % c.has("peek2"), vals)


func _navigation() -> void:
	var region: NavigationRegion3D = main.level.nav
	var nm: NavigationMesh = region.navigation_mesh
	_add("navigation", "params|geometry%d|mask%d|filter=%s%s%s" % [nm.geometry_parsed_geometry_type, nm.geometry_collision_mask, nm.filter_low_hanging_obstacles, nm.filter_ledge_spans, nm.filter_walkable_low_height_spans],
		[nm.cell_size, nm.cell_height, nm.agent_radius, nm.agent_height, nm.agent_max_climb, nm.agent_max_slope, nm.region_min_size, nm.region_merge_size, nm.edge_max_length, nm.edge_max_error, nm.detail_sample_distance, nm.detail_sample_max_error])
	var verts := nm.get_vertices()
	var per_room := {}
	var total := 0.0
	var box := AABB()
	for i in verts.size():
		box = AABB(verts[i], Vector3.ZERO) if i == 0 else box.expand(verts[i])
	for pi in nm.get_polygon_count():
		var poly := nm.get_polygon(pi)
		var area := 0.0
		var centre := Vector3.ZERO
		for k in poly.size():
			centre += verts[poly[k]]
		centre /= maxf(1.0, float(poly.size()))
		for k in range(1, poly.size() - 1):
			area += (verts[poly[k]] - verts[poly[0]]).cross(verts[poly[k + 1]] - verts[poly[0]]).length() * 0.5
		total += area
		var room := Game.room_at(region.global_transform * centre + Vector3.UP * 0.5)
		if room == "":
			room = "(none)"
		if not per_room.has(room):
			per_room[room] = [0.0, 0]
		per_room[room][0] += area
		per_room[room][1] += 1
	_add("navigation", "mesh|polygons=%d|vertices=%d" % [nm.get_polygon_count(), verts.size()], [total] + aabb6(box))
	for room in per_room:
		_add("navigation", "walkable|%s|polygons=%d" % [room, per_room[room][1]], [per_room[room][0]])


# ------------------------------------------------------------------ text form
func to_text(meta: Dictionary) -> String:
	var out := PackedStringArray()
	out.append("# Relay Nine: BREACH level fingerprint, format %d" % FORMAT)
	var keys := meta.keys()
	keys.sort()
	for k in keys:
		out.append("# %s: %s" % [k, meta[k]])
	var names := sections.keys()
	names.sort()
	for name in names:
		out.append("")
		out.append("## %s (%d)" % [name, sections[name].size()])
		out.append_array(PackedStringArray(sections[name]))
	return "\n".join(out) + "\n"


static func parse(text: String) -> Dictionary:
	var secs := {}
	var cur := ""
	for line in text.split("\n"):
		line = line.trim_suffix("\r")
		if line.begins_with("## "):
			cur = line.substr(3).get_slice(" (", 0)
			secs[cur] = []
		elif line == "" or line.begins_with("#"):
			continue
		elif cur != "":
			secs[cur].append(line)
	return secs


static func _split(line: String) -> Array:
	var i := line.rfind("\t")
	var key := line if i < 0 else line.left(i)
	var vals := PackedFloat64Array()
	if i >= 0:
		for s in line.substr(i + 1).split(",", false):
			vals.append(s.to_float())
	return [key, vals]


static func _close(a: PackedFloat64Array, b: PackedFloat64Array, tol: float) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if absf(a[i] - b[i]) > tol:
			return false
	return true


## Compares two parsed fingerprints. With tol = 0 the sections must be the same
## text. With tol > 0, lines whose keys match and whose numbers all lie within
## tol of each other count as equal (for comparing a baked scene, whose saved
## transforms can differ in the last digit, against the procedural level).
## Returns { section -> { "base": n, "cand": n, "missing": [...], "extra": [...] } }
## for sections that differ; an empty dictionary means the fingerprints match.
static func compare(base: Dictionary, cand: Dictionary, tol := 0.0) -> Dictionary:
	var diff := {}
	var names := {}
	for n in base:
		names[n] = true
	for n in cand:
		names[n] = true
	for name in names:
		var a: Array = base.get(name, [])
		var b: Array = cand.get(name, [])
		if a == b:
			continue
		var left := {}      # line -> count, baseline only
		var right := {}
		for l in a:
			left[l] = left.get(l, 0) + 1
		for l in b:
			if left.get(l, 0) > 0:
				left[l] -= 1
			else:
				right[l] = right.get(l, 0) + 1
		var missing := []
		var extra := []
		for l in left:
			for i in left[l]:
				missing.append(l)
		for l in right:
			for i in right[l]:
				extra.append(l)
		if tol > 0.0 and not missing.is_empty() and not extra.is_empty():
			var pool := {}   # key -> Array of [vals, line]
			for l in extra:
				var s := _split(l)
				if not pool.has(s[0]):
					pool[s[0]] = []
				pool[s[0]].append([s[1], l])
			var still_missing := []
			for l in missing:
				var s := _split(l)
				var found := -1
				var cands: Array = pool.get(s[0], [])
				for i in cands.size():
					if _close(s[1], cands[i][0], tol):
						found = i
						break
				if found >= 0:
					cands.remove_at(found)
				else:
					still_missing.append(l)
			missing = still_missing
			extra = []
			for k in pool:
				for e in pool[k]:
					extra.append(e[1])
		if missing.is_empty() and extra.is_empty():
			continue
		missing.sort()
		extra.sort()
		diff[name] = {"base": a.size(), "cand": b.size(), "missing": missing, "extra": extra}
	return diff


static func diff_text(diff: Dictionary, limit := 40) -> String:
	var out := PackedStringArray()
	var names := diff.keys()
	names.sort()
	for name in names:
		var d: Dictionary = diff[name]
		out.append("## %s: baseline %d entries, candidate %d; %d only in baseline, %d only in candidate" % [name, d.base, d.cand, d.missing.size(), d.extra.size()])
		for l in d.missing.slice(0, limit):
			out.append("- " + l)
		if d.missing.size() > limit:
			out.append("- ... %d more" % (d.missing.size() - limit))
		for l in d.extra.slice(0, limit):
			out.append("+ " + l)
		if d.extra.size() > limit:
			out.append("+ ... %d more" % (d.extra.size() - limit))
		out.append("")
	return "\n".join(out)
