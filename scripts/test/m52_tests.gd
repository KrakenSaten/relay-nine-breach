extends RefCounted
## M5.2 stage 0 safety net, driven by the autopilot (validation builds only).
##
##   --rv_fingerprint   write <shots>/fingerprint.txt for the loaded level
##       --baseline=<file>         compare with a stored fingerprint (checks)
##       --write_baseline=<file>   store it as the new reference (no checks)
##       --fp_tol=<metres>         numeric tolerance for the comparison (default 0)
##   --rv_golden        level-only fixed-pose captures in the deterministic profile
##       --golden=<dir>            compare with stored reference images (checks)
##       --write_golden=<dir>      store them as the new reference (no checks)
##   --rv_fingerprint_selftest   the comparison itself, on hand-made input
##       --golden_shadows=uniform  equal shadow-map slots for every light (see
##                                 _enter_deterministic); for comparing two
##                                 builds with each other, not with the stored set
##   --perturb=<kind>   deliberately change the loaded level before either mode,
##                      to prove the comparison notices: prop_shift (one prop
##                      moved 10 cm), light_dim (one light at 80 %), collider_shift
##                      (one invisible collider moved 5 cm), mesh_hide (one prop hidden).
##                      Two more change nothing in the level, only the order in
##                      which the renderer receives it: light_order, mesh_reenter
##
## Every check here is timing-independent: captures wait for frame counts, not
## seconds, and the fingerprint is pure data. A mismatch is a FAIL on any
## machine. Reference images are only meaningful on the graphics adapter that
## recorded them; on another adapter the golden mode ends INVALID.

const Fingerprint := preload("res://scripts/test/level_fingerprint.gd")

## Deterministic capture profile.
const CAPTURE_SIZE := Vector2i(1920, 1080)
const STORE_SIZE := Vector2i(960, 540)    # stored and compared at half size (2x2 box filter)
const SETTLE_FRAMES := 150                # frames rendered at each pose before the capture
const TILE := 32                          # tile edge, in stored pixels, for the local metric

## Acceptance thresholds for a golden comparison, per image, in 8-bit levels
## (0..255). Set by rule from measurement, not by taste; the numbers and the
## procedure are in docs/REPORT_M52_STAGE0.md section 4:
##   threshold = 10 x the largest run-to-run difference seen in repeat runs of
##   the unchanged game on the reference machine, rounded up, and it must stay
##   at least 5 x below the smallest deliberate change (--perturb).
## Measured: noise <= 0.00017 mean, <= 0.047 worst tile (8 runs); smallest
## deliberate change 0.047 mean, 3.92 worst tile (one prop moved 10 cm).
## Do not raise these to make a comparison pass. If the noise itself has
## changed, repeat the measurement and record it.
const GOLDEN_MAX_MEAN := 0.002            # mean absolute difference over the image
const GOLDEN_MAX_TILE := 0.5              # mean absolute difference of the worst 32x32 tile

## name, eye position, look-at target. Covers all 13 rooms of Substation 9-B.
const POSES := [
	["g01_dock", Vector3(8.0, 1.6, 11.0), Vector3(8.0, 1.6, -2.0)],
	["g02_dock_crawl_mouth", Vector3(4.2, 1.6, 3.4), Vector3(0.0, 0.7, 2.0)],
	["g03_corridor", Vector3(7.5, 1.6, -1.5), Vector3(7.5, 1.4, -20.0)],
	["g04_office", Vector3(5.0, 1.6, -4.0), Vector3(-4.0, 1.2, -11.0)],
	["g05_passage_to_hall", Vector3(13.2, 1.0, -2.6), Vector3(22.0, 2.5, -14.0)],
	["g06_hall_deep", Vector3(28.0, 1.6, -4.0), Vector3(14.0, 2.0, -20.0)],
	["g07_servers", Vector3(13.9, 1.6, -27.0), Vector3(14.5, 1.4, -36.0)],
	["g08_control", Vector3(27.0, 1.6, -29.0), Vector3(27.0, 1.2, -37.0)],
	["g09_pump_from_gallery", Vector3(-7.2, 5.8, -28.9), Vector3(-17.5, 0.5, -12.0)],
	["g10_pump_floor", Vector3(-8.6, 1.6, -9.2), Vector3(-21.0, 3.2, -27.0)],
	["g11_tunnel", Vector3(4.6, 1.6, -28.5), Vector3(-6.0, 1.2, -28.5)],
	["g12_crawlway", Vector3(-1.5, 0.6, 2.0), Vector3(-10.0, 0.55, 2.0)],
	["g13_switchgear_from_gallery", Vector3(49.0, 5.8, -5.5), Vector3(37.0, 1.0, -22.0)],
	["g14_switchgear_aisle", Vector3(33.6, 1.6, -12.5), Vector3(44.0, 1.2, -12.5)],
	["g15_blast_door", Vector3(15.5, 1.6, -33.0), Vector3(15.5, 1.8, -38.0)],
	["g16_antechamber", Vector3(15.5, 1.6, -39.0), Vector3(17.5, 1.6, -42.5)],
	["g17_core_from_entry", Vector3(17.0, 1.6, -42.6), Vector3(22.0, 3.2, -52.0)],
	["g18_core_corner", Vector3(30.2, 1.6, -60.2), Vector3(20.0, 3.0, -48.0)],
]

var ap
var main
var player: Player


func _init(autopilot) -> void:
	ap = autopilot
	main = ap.main
	player = ap.player


func L(s: String) -> void:
	ap.L(s)


func req(name: String, ok: bool, detail := "") -> bool:
	return ap.require(name, ok, detail, false)


func _arg(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


func _frames(n: int) -> void:
	for i in n:
		await ap.get_tree().process_frame


# ------------------------------------------------------------------ deliberate changes
func _level_nodes(type: String) -> Array:
	return main.level.find_children("*", type, true, false)


## The node of `type` nearest to `at`, chosen the same way every run.
func _nearest(type: String, at: Vector3, filter: Callable) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for n in _level_nodes(type):
		if not filter.call(n):
			continue
		var d: float = (n as Node3D).global_position.distance_to(at)
		if d < best_d:
			best_d = d
			best = n
	return best


## All four act on things in view of pose g01_dock, so the golden mode has
## something to see; the fingerprint sees them wherever they are.
func perturb() -> void:
	var kind := _arg("--perturb=")
	if kind == "":
		return
	var focus := Vector3(8.0, 0.5, 5.0)
	match kind:
		"prop_shift":
			var mi := _nearest("MeshInstance3D", focus, func(n): return n.is_visible_in_tree() and n.mesh != null and n.mesh.get_aabb().size.length() > 0.8 and n.mesh.get_aabb().size.length() < 3.0)
			mi.global_position += Vector3(0.10, 0.0, 0.0)
			L("PERTURB prop_shift: mesh at %s moved 10 cm along +X" % mi.global_position.snapped(Vector3.ONE * 0.01))
		"mesh_hide":
			var mi := _nearest("MeshInstance3D", focus, func(n): return n.is_visible_in_tree() and n.mesh != null and n.mesh.get_aabb().size.length() > 0.8 and n.mesh.get_aabb().size.length() < 3.0)
			mi.visible = false
			L("PERTURB mesh_hide: mesh at %s hidden" % mi.global_position.snapped(Vector3.ONE * 0.01))
		"light_dim":
			var l := _nearest("Light3D", Vector3(8.0, 4.0, 5.0), func(n): return n.visible and not n.has_meta("flicker"))
			l.light_energy *= 0.8
			L("PERTURB light_dim: %s at %s set to 80 %% energy" % [l.get_class(), l.global_position.snapped(Vector3.ONE * 0.01)])
		"light_order":
			# Not a change to the level: every shadow-casting light leaves the
			# scene and re-enters it in reverse order. Shows how much of a golden
			# difference can come from the order lights are handed to the renderer.
			var lights: Array = main.level.find_children("*", "Light3D", true, false).filter(func(n): return n.shadow_enabled)
			lights.reverse()
			for l in lights:
				var par: Node = l.get_parent()
				par.remove_child(l)
				par.add_child(l)
			L("PERTURB light_order: %d shadow-casting lights re-entered the scene in reverse order" % lights.size())
		"mesh_reenter":
			# Diagnostic: every shadow-casting mesh instance leaves and re-enters.
			var ms: Array = main.level.find_children("*", "MeshInstance3D", true, false)
			var mh: Array = []
			for m in ms:
				mh.append([m.get_parent(), m.get_index()])
			for m in ms:
				m.get_parent().remove_child(m)
			for i in ms.size():
				mh[i][0].add_child(ms[i])
			for i in ms.size():
				mh[i][0].move_child(ms[i], mini(mh[i][1], mh[i][0].get_child_count() - 1))
			L("PERTURB mesh_reenter: %d mesh instances re-entered the scene in tree order" % ms.size())
		"collider_shift":
			var cs := _nearest("CollisionShape3D", focus, func(n): return n.get_parent() is StaticBody3D and n.get_parent().collision_layer == 1)
			cs.global_position += Vector3(0.05, 0.0, 0.0)
			L("PERTURB collider_shift: collider at %s moved 5 cm along +X" % cs.global_position.snapped(Vector3.ONE * 0.01))
		_:
			req("unknown --perturb kind '%s'" % kind, false)
	ap.validation.metric("perturb", kind)


# ------------------------------------------------------------------ fingerprint
func fingerprint() -> void:
	L("LEVEL FINGERPRINT")
	# The Environment carries a few values that follow the graphics preset; pin
	# the preset so the fingerprint does not depend on the user's saved settings.
	Settings.set_quality(2, false)
	await _frames(4)
	perturb()
	var fp = Fingerprint.capture(main)
	var counts := {}
	var total := 0
	for name in fp.sections:
		counts[name] = fp.sections[name].size()
		total += counts[name]
	var meta := {
		"level": "substation_9b",
		"game_version": str(ProjectSettings.get_setting("application/config/version")),
		"level_seed": Level.REFERENCE_SEED,
		"entries": total,
	}
	var text: String = fp.to_text(meta)
	var out_path: String = ap.out_dir.path_join("fingerprint.txt")
	_store(out_path, text)
	ap.validation.metric("fingerprint_sha256", text.sha256_text())
	ap.validation.metric("resource_sharing", _resource_sharing())
	ap.validation.metric("fingerprint_sections", counts)
	L("  %d entries in %d sections -> %s" % [total, counts.size(), out_path])
	var write_to := _arg("--write_baseline=")
	if write_to != "":
		DirAccess.make_dir_recursive_absolute(write_to.get_base_dir())
		_store(write_to, text)
		L("  baseline written: %s (no comparison in this run)" % write_to)
		return
	var base_path := _arg("--baseline=")
	if base_path == "":
		L("  no --baseline given: nothing compared")
		return
	if not FileAccess.file_exists(base_path):
		req("fingerprint baseline exists (%s)" % base_path.get_file(), false, base_path)
		return
	var tol := float(_arg("--fp_tol=")) if _arg("--fp_tol=") != "" else 0.0
	var base: Dictionary = Fingerprint.parse(FileAccess.get_file_as_string(base_path))
	var cand: Dictionary = Fingerprint.parse(text)
	if "--reference_is_subset" in OS.get_cmdline_user_args():
		# An older reference: every one of its lines must still be there.
		_compare_text("fingerprint holds everything the reference has", FileAccess.get_file_as_string(base_path), text, "fingerprint_lineage_diff.txt")
		return
	_structural_lines(base, cand)
	var diff: Dictionary = Fingerprint.compare(base, cand, tol)
	var names := {}
	for n in base:
		names[n] = true
	for n in cand:
		names[n] = true
	var sorted := names.keys()
	sorted.sort()
	for name in sorted:
		var n_base: int = (base.get(name, []) as Array).size()
		if diff.has(name):
			var d: Dictionary = diff[name]
			req("fingerprint section '%s' matches the baseline" % name, false, "%d entries in baseline, %d now; %d only in baseline, %d only now" % [d.base, d.cand, d.missing.size(), d.extra.size()])
		else:
			req("fingerprint section '%s' matches the baseline" % name, true, "%d entries" % n_base)
	if not diff.is_empty():
		var diff_path: String = ap.out_dir.path_join("fingerprint_diff.txt")
		_store(diff_path, Fingerprint.diff_text(diff))
		L("  differences written to %s" % diff_path)
	req("fingerprint tolerance is the documented one", tol == 0.0 or _arg("--fp_tol=") != "", "tolerance %.4f m" % tol)
	L("LEVEL FINGERPRINT done (tolerance %.4f m)" % tol)


## Removes the line with this key from a parsed section and returns its (first) number.
## A line that is expected to differ by a known amount for a structural
## reason (--fp_structural=<section>:<key>:<delta>, any number of them):
## checked against that exact amount, reported as its own condition, then
## left out of the section comparison. A line one side does not have counts
## as 0 there. Used for node-count lines of the census only; the reasons are
## in docs/REPORT_M52_STAGE1.md and docs/REPORT_M52_STAGE2.md.
func _structural_lines(base: Dictionary, cand: Dictionary) -> void:
	var seen: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fp_structural="):
			var spec := a.substr(16).rsplit(":", true, 1)
			var sk := spec[0].split(":", true, 1)
			if not base.has(sk[0]) and not cand.has(sk[0]):
				continue   # this text has no such section (a state dump has no census)
			var want := float(spec[1])
			var bl := _take_line(base, sk[0], sk[1])
			var cl := _take_line(cand, sk[0], sk[1])
			var got: float = cl - bl
			req("structural line %s '%s' differs by exactly %s" % [sk[0], sk[1], spec[1]], is_equal_approx(got, want), "reference %s, now %s" % [bl, cl])
			seen.append({"section": sk[0], "key": sk[1], "reference": bl, "now": cl, "expected_delta": want})
	if not seen.is_empty():
		ap.validation.metric("fingerprint_structural", seen)
	# --fp_ignore=<section>:<key>: a line known to differ by design. Taken out
	# of both sides before the comparison and reported with both values.
	var ignored: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fp_ignore="):
			var sk := a.substr(12).split(":", true, 1)
			if not base.has(sk[0]) and not cand.has(sk[0]):
				continue
			var pair := []
			for side in [base, cand]:
				var lines: Array = side.get(sk[0], [])
				var found := ""
				for i in lines.size():
					if String(lines[i]).begins_with(sk[1] + "\t"):
						found = lines[i]
						lines.remove_at(i)
						break
				pair.append(found)
			L("  KNOWN DIFFERENCE (reported, not judged) %s '%s': %s" % [sk[0], sk[1], "same on both sides" if pair[0] == pair[1] else "differs"])
			ignored.append({"section": sk[0], "key": sk[1], "same": pair[0] == pair[1]})
	if not ignored.is_empty():
		ap.validation.metric("lines_not_judged", ignored)
	# --fp_changed=<file>: lines changed on purpose by an approved level edit
	# made after the reference was recorded (validation/lineage_exceptions/).
	# Each entry names one exact reference line and the exact line that must
	# replace it now. Both must be found, or the check fails; a pair found is
	# taken out of both sides. Anything else that differs is judged as usual.
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--fp_changed="):
			continue
		var path := a.substr(13)
		if not FileAccess.file_exists(path):
			req("approved-change list exists (%s)" % path.get_file(), false, path)
			continue
		var pairs: Array = []
		var section := ""
		var old_line := ""
		for raw in FileAccess.get_file_as_string(path).split("\n"):
			var l := raw.trim_suffix("\r")
			if l.begins_with("section "):
				section = l.substr(8).strip_edges()
			elif l.begins_with("- "):
				old_line = l.substr(2)
			elif l.begins_with("+ ") and old_line != "":
				pairs.append([section, old_line, l.substr(2)])
				old_line = ""
		var applicable := 0
		var found := 0
		for p in pairs:
			if not base.has(p[0]) and not cand.has(p[0]):
				continue   # this text has no such section (a state dump has no meshes)
			applicable += 1
			var b: Array = base.get(p[0], [])
			var c: Array = cand.get(p[0], [])
			var bi := b.find(p[1])
			var ci := c.find(p[2])
			if bi >= 0 and ci >= 0:
				b.remove_at(bi)
				c.remove_at(ci)
				found += 1
		if applicable > 0:
			req("approved level changes in %s: every documented line changed exactly as documented" % path.get_file(), found == applicable, "%d of %d found" % [found, applicable])
			ap.validation.metric("approved_changes_" + path.get_file().get_basename(), {"pairs": applicable, "found": found})


func _take_line(secs: Dictionary, section: String, key: String) -> float:
	var lines: Array = secs.get(section, [])
	for i in lines.size():
		var l: String = lines[i]
		if l.begins_with(key + "\t"):
			lines.remove_at(i)
			return l.get_slice("\t", l.get_slice_count("\t") - 1).get_slice(",", 0).to_float()
	return 0.0


## How many distinct resource objects the level's geometry uses. Sharing is
## what keeps memory and draw-call state down; a count that is higher in one
## level mode than the other means something was duplicated.
func _resource_sharing() -> Dictionary:
	var meshes := {}
	var mats := {}
	var shapes := {}
	var uses := 0
	var fp = Fingerprint.new()
	var mat_sigs := {}
	var model_mats := {}
	var model_sigs := {}
	for mi in main.level.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		uses += 1
		meshes[mi.mesh.get_instance_id()] = true
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.get_active_material(i)
			if m:
				mats[m.get_instance_id()] = true
				var sig: String = fp._material_sig(m)
				mat_sigs[sig] = true
				if m.resource_path.contains("assets/models/meshes/"):
					model_mats[m.get_instance_id()] = true
					model_sigs[sig] = true
	for cs in main.level.find_children("*", "CollisionShape3D", true, false):
		if cs.shape:
			shapes[cs.shape.get_instance_id()] = true
	return {"mesh_instances": uses, "distinct_meshes": meshes.size(), "distinct_materials": mats.size(), "distinct_material_contents": mat_sigs.size(),
		"materials_inside_model_mesh_files": model_mats.size(), "their_distinct_contents": model_sigs.size(), "distinct_shapes": shapes.size()}


func _store(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		req("can write %s" % path, false)
		return
	f.store_string(text)
	f.close()


# ------------------------------------------------------------------ golden captures
## Puts the game into a state where a rendered frame depends only on the level:
## no actors, no HUD, no particles, no temporal effects, nothing advancing.
func _enter_deterministic() -> Camera3D:
	var win: Window = ap.get_window()
	win.mode = Window.MODE_WINDOWED
	win.size = CAPTURE_SIZE
	Settings.set_quality(2, false)          # High preset as the starting point: SSR, SSAO, volumetric fog
	var vp: Viewport = main.get_viewport()
	vp.use_taa = false                       # temporal accumulation depends on frame history
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 1.0
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	main.env.volumetric_fog_temporal_reprojection_enabled = false
	if "--golden_shadows=uniform" in OS.get_cmdline_user_args():
		# Every shadow gets the same-sized slot (64 of them), so no light can be
		# given a smaller map than another because of the order the renderer
		# happens to hold them in. Used to compare two builds of the level with
		# each other; the stored references were recorded without it.
		for q in 4:
			vp.set_positional_shadow_atlas_quadrant_subdiv(q, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16)
	# SDFGI off. It is the one feature that could not be made repeatable: with
	# identical level state, whole surfaces came out lit or unlit from run to run
	# (mean difference up to 10.8, worst tile up to 140 of 255). Its inputs are
	# geometry, lights and materials, which the fingerprint covers exactly.
	main.env.sdfgi_enabled = false
	var attr: CameraAttributesPractical = main.get_node("WorldEnvironment").camera_attributes if main.has_node("WorldEnvironment") else null
	for we in main.find_children("*", "WorldEnvironment", false, false):
		attr = we.camera_attributes
	if attr:
		attr.auto_exposure_enabled = false   # adapts over time
	# Actors out.
	for b in main.director.bots.duplicate():
		b.queue_free()
	main.director.bots.clear()
	main.mission.bots.clear()
	# Light flicker back to the authored energy, then stop it.
	for f in main._flicker:
		f[0].light_energy = f[1]
	main.set_process(false)
	# Only the level renders: effect pools, warm-up decals, dust, player, HUD off.
	for c in main.get_children():
		if c is CanvasLayer:
			c.visible = false
		elif c is Node3D and not (String(c.name) in ["Level", "Mission"]):
			c.visible = false
	for p in main.level.find_children("*", "GPUParticles3D", true, false):
		p.visible = false
	var cam := Camera3D.new()
	cam.name = "GoldenCamera"
	cam.process_mode = Node.PROCESS_MODE_ALWAYS
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 90.0
	cam.near = 0.02
	cam.far = 250.0
	main.add_child(cam)
	cam.make_current()
	ap.get_tree().paused = true              # doors, audio beds, mission timers: stopped
	# Shadow maps are handed out as lights come into view, and a light keeps
	# the slot it was given. Whatever the player's camera saw before this
	# profile took effect would otherwise decide the sharpness of shadows in
	# the first poses. Emptying the atlas lets the capture camera's own fixed
	# sequence of poses decide, the same way in every run.
	if not ("--golden_shadows=uniform" in OS.get_cmdline_user_args()):
		# A light keeps the shadow slot it was first given, and which slot that
		# is depends on what the player's camera saw before this profile took
		# over, and for how long. Emptying the atlas hands the slots out again
		# for the capture camera's own fixed sequence of poses. (Not needed, and
		# not done, when every slot has the same size.)
		var atlas := vp.positional_shadow_atlas_size
		vp.positional_shadow_atlas_size = atlas / 2
		await _frames(2)
		vp.positional_shadow_atlas_size = atlas
		await _frames(2)
	await _recapture_probes()
	return cam


## Reflection probes capture the level once, one after another, over the first
## hundred or so frames after load. Until this profile takes effect that is a
## level with units in it, flickering lamps and another quality preset, and how
## many frames are drawn before it takes effect depends on how fast the machine
## starts. A probe caught on the wrong side of that moment tints the glossy
## surfaces of its room: enough to fail a comparison, in a different room
## each time. So the probes are taken out and put back here, with the profile
## in effect: they capture again from nothing, in scene order, exactly as
## they do when a level loads, and the captures wait until all are done.
func _recapture_probes() -> void:
	var probes: Array = main.level.find_children("*", "ReflectionProbe", true, false)
	var shown: Array = []
	for rp in probes:
		if rp.visible:
			shown.append(rp)
			rp.visible = false
	await _frames(4)
	for rp in shown:
		rp.visible = true
	# One update-once probe renders at a time: six faces and a filter pass each.
	await _frames(shown.size() * 12 + 30)
	L("  %d reflection probes captured again inside the capture profile" % shown.size())


func _capture(cam: Camera3D, pose: Array) -> Image:
	cam.global_transform = Transform3D(Basis(), pose[1]).looking_at(pose[2], Vector3.UP)
	var held_since := Time.get_ticks_msec()
	await _frames(SETTLE_FRAMES)
	# The renderer moves a light to a better-fitting shadow slot only once its
	# slot is half a second old, by the clock. 150 frames take about that long
	# on this machine, so whether a pose was captured before or after such a
	# move used to depend on the frame rate of the moment. Hold every pose
	# well past that, then let the moved shadows be drawn.
	while Time.get_ticks_msec() - held_since < 800:
		await _frames(1)
	await _frames(12)
	var img: Image = await ap.grab_frame(main.get_viewport(), String(pose[0]))
	if img == null:
		return null
	img.convert(Image.FORMAT_RGB8)
	if img.get_size() == CAPTURE_SIZE:
		img.shrink_x2()
	return img


## Mean absolute difference over the image, and over its worst TILE x TILE tile.
static func image_diff(a: Image, b: Image) -> Dictionary:
	var w := a.get_width()
	var h := a.get_height()
	var da := a.get_data()
	var db := b.get_data()
	var tw := int(ceil(float(w) / TILE))
	var th := int(ceil(float(h) / TILE))
	var sums := PackedInt64Array()
	sums.resize(tw * th)
	var counts := PackedInt32Array()
	counts.resize(tw * th)
	var total := 0
	var i := 0
	for y in h:
		var row := (y / TILE) * tw
		for x in w:
			var d: int = absi(da[i] - db[i]) + absi(da[i + 1] - db[i + 1]) + absi(da[i + 2] - db[i + 2])
			i += 3
			if d != 0:
				total += d
				sums[row + x / TILE] += d
	var worst := 0.0
	var worst_at := Vector2i.ZERO
	for t in tw * th:
		var tx := t % tw
		var ty := t / tw
		var n := mini(TILE, w - tx * TILE) * mini(TILE, h - ty * TILE) * 3
		var m := float(sums[t]) / float(n)
		if m > worst:
			worst = m
			worst_at = Vector2i(tx * TILE, ty * TILE)
	return {"mean": float(total) / float(w * h * 3), "tile": worst, "tile_at": [worst_at.x, worst_at.y]}


func _capture_environment() -> Dictionary:
	var win: Window = ap.get_window()
	return {
		"adapter": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_driver_name(),
		"api_version": RenderingServer.get_video_adapter_api_version(),
		"engine": "%s.%s.%s" % [Engine.get_version_info().major, Engine.get_version_info().minor, Engine.get_version_info().patch],
		"capture_size": "%dx%d" % [main.get_viewport().get_texture().get_width(), main.get_viewport().get_texture().get_height()],
		"window_mode": win.mode,
	}


## Where the reference set of the current graphics driver is kept when `dir`
## holds a set recorded with another one.
func _driver_dir(dir: String, env: Dictionary) -> String:
	var tag := ("%s_%s" % [env.adapter, env.api_version]).to_lower()
	var slug := ""
	for i in tag.length():
		var c := tag[i]
		slug += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "." else "_"
	while slug.contains("__"):
		slug = slug.replace("__", "_")
	return dir.trim_suffix("/") + "_drivers/" + slug


func _same_driver(dir: String, env: Dictionary) -> bool:
	var meta_path := dir.path_join("golden.json")
	if not FileAccess.file_exists(meta_path):
		return true      # nothing recorded there: the usual "reference exists" check reports it
	var meta = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	if not (meta is Dictionary) or not meta.has("environment"):
		return true
	return str(meta.environment.get("adapter", "")) == str(env.adapter) and str(meta.environment.get("api_version", "")) == str(env.api_version)


func golden() -> void:
	L("GOLDEN CAPTURES: %d level-only poses, deterministic profile, %d settle frames each" % [POSES.size(), SETTLE_FRAMES])
	# Comparing pictures needs pictures. Without a rendering device the run
	# judges nothing and says so (SKIPPED), instead of waiting for a frame
	# that is never drawn.
	if not ap.validation.rendering_available():
		ap.validation.skip("golden captures need a rendering device; this process has %s" % ap.validation.rendering_description())
		L("GOLDEN CAPTURES skipped: no rendering device")
		return
	var write_dir := _arg("--write_golden=")
	var base_dir := _arg("--golden=")
	L("  before the capture profile: %d frames drawn, %d ms since start, level '%s' ready in %.0f ms" % [Engine.get_frames_drawn(), Time.get_ticks_msec(), str(Game.get_meta("level_mode", "?")), float(Game.get_meta("level_build_ms", 0.0))])
	# --golden_pre_frames=<n>: let n more frames be drawn before the capture
	# profile takes effect, as a slow start does. The result must not depend
	# on it.
	var pre := int(_arg("--golden_pre_frames=")) if _arg("--golden_pre_frames=") != "" else 0
	if pre > 0:
		await _frames(pre)
		L("  %d extra frame(s) before the capture profile: %d drawn now" % [pre, Engine.get_frames_drawn()])
	var cam := await _enter_deterministic()
	await _frames(30)
	perturb()
	_store(ap.out_dir.path_join("golden_state.txt"), Fingerprint.capture(main).to_text({"note": "level state at capture time"}))
	var env := _capture_environment()
	ap.validation.metric("capture_environment", env)
	var sized: bool = env.capture_size == "%dx%d" % [CAPTURE_SIZE.x, CAPTURE_SIZE.y]
	if not sized:
		ap.validation.invalidate("the game window could not be set to %dx%d (got %s); golden captures need that size" % [CAPTURE_SIZE.x, CAPTURE_SIZE.y, env.capture_size])
	var base_meta := {}
	# Captures are comparable only with a reference from the same graphics
	# driver. A reference set recorded with another driver is never judged
	# against and never overwritten: the set for this driver, if one was
	# recorded, lives beside it in <dir>_drivers/<adapter and driver>/.
	if base_dir != "" and (not _same_driver(base_dir, env) or not FileAccess.file_exists(base_dir.path_join("golden.json"))) and FileAccess.file_exists(_driver_dir(base_dir, env).path_join("golden.json")):
		base_dir = _driver_dir(base_dir, env)
		L("  reference set for this graphics driver: %s" % base_dir)
	if write_dir != "" and FileAccess.file_exists(write_dir.path_join("golden.json")) and not _same_driver(write_dir, env):
		write_dir = _driver_dir(write_dir, env)
		L("  the existing reference set is from another graphics driver and is kept; writing %s" % write_dir)
	ap.validation.metric("golden_reference_dir", base_dir)
	if base_dir != "":
		var meta_path := base_dir.path_join("golden.json")
		if not FileAccess.file_exists(meta_path):
			req("golden reference exists (%s)" % meta_path, false)
			return
		base_meta = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
		for k in ["adapter", "api_version", "renderer", "engine", "capture_size"]:
			if str(base_meta.environment.get(k, "")) != str(env[k]):
				ap.validation.invalidate("golden reference was recorded with %s '%s'; this run has '%s'. Reference images are only comparable on the same graphics adapter, driver, renderer, engine and size (validation/README.md: a new graphics driver)" % [k, base_meta.environment.get(k, ""), env[k]])
	var comparable: bool = sized and ap.validation.d.invalid.is_empty()
	# Poses whose difference from the stored reference is known and explained
	# (--golden_known=a,b,...): measured and reported, not judged. Every other
	# pose is judged as usual. See docs/REPORT_M52_STAGE1.md before using this.
	var known: PackedStringArray = _arg("--golden_known=").split(",", false)
	var known_seen := 0
	var results := {}
	var worst_mean := 0.0
	var worst_tile := 0.0
	for pose in POSES:
		var img: Image = await _capture(cam, pose)
		if img == null:
			return   # no frame arrived; grab_frame recorded the failed check
		var name: String = pose[0]
		img.save_webp(ap.out_dir.path_join(name + ".webp"), false)
		if write_dir != "":
			DirAccess.make_dir_recursive_absolute(write_dir)
			img.save_webp(write_dir.path_join(name + ".webp"), false)
		if base_dir != "":
			var ref_path := base_dir.path_join(name + ".webp")
			var ref := Image.load_from_file(ref_path) if FileAccess.file_exists(ref_path) else null
			if ref == null:
				req("golden reference image %s exists" % name, false)
				continue
			ref.convert(Image.FORMAT_RGB8)
			if ref.get_size() != img.get_size():
				req("golden %s has the reference size" % name, false, "%s vs %s" % [img.get_size(), ref.get_size()])
				continue
			var d := image_diff(ref, img)
			results[name] = d
			worst_mean = maxf(worst_mean, d.mean)
			worst_tile = maxf(worst_tile, d.tile)
			var detail := "mean %.5f (limit %.3f), worst tile %.3f at %s (limit %.1f)" % [d.mean, GOLDEN_MAX_MEAN, d.tile, d.tile_at, GOLDEN_MAX_TILE]
			if comparable and name in known:
				known_seen += 1
				L("  KNOWN DIFFERENCE (reported, not judged) %s: %s" % [name, detail])
			elif comparable:
				req("golden %s matches the reference" % name, d.mean <= GOLDEN_MAX_MEAN and d.tile <= GOLDEN_MAX_TILE, detail)
			else:
				L("  (not judged) %s: %s" % [name, detail])
	ap.validation.metric("golden", results)
	if not known.is_empty():
		ap.validation.metric("golden_not_judged", Array(known))
		# Only where the reference is comparable at all: elsewhere the run is
		# INVALID already and no pose is judged or excused.
		req("every pose named in --golden_known exists (%d named)" % known.size(), known_seen == known.size() or base_dir == "" or not comparable, "%d found" % known_seen)
	ap.validation.metric("golden_worst", {"mean": worst_mean, "tile": worst_tile})
	if write_dir != "":
		var meta := {
			"format": 1, "poses": POSES.map(func(p): return p[0]),
			"environment": env, "settle_frames": SETTLE_FRAMES,
			"stored_size": "%dx%d" % [STORE_SIZE.x, STORE_SIZE.y],
			"game_version": str(ProjectSettings.get_setting("application/config/version")),
			"level_seed": Level.REFERENCE_SEED,
		}
		_store(write_dir.path_join("golden.json"), JSON.stringify(meta, "  ") + "\n")
		L("  reference written: %s (no comparison in this run)" % write_dir)
	elif base_dir != "":
		L("  worst over %d poses: mean %.4f, tile %.3f" % [results.size(), worst_mean, worst_tile])
	L("GOLDEN CAPTURES done")


# ------------------------------------------------------------------ component state
## --rv_state: what every scripted node of the level holds right after load:
## its script, each script variable, and what its signals are connected to.
## Written to <shots>/component_state.txt and compared like the fingerprint
## (--baseline=, --write_baseline=). This is how a level loaded from scenes is
## shown to have restored the state the builders set up in code.
func component_state() -> void:
	L("COMPONENT STATE")
	Settings.set_quality(2, false)
	await _frames(4)
	var text := _state_text()
	_store(ap.out_dir.path_join("component_state.txt"), text)
	var write_to := _arg("--write_baseline=")
	if write_to != "":
		_store(write_to, text)
		L("  reference written: %s (no comparison in this run)" % write_to)
		return
	var base_path := _arg("--baseline=")
	if base_path == "" or not FileAccess.file_exists(base_path):
		req("component state reference exists", base_path == "", base_path)
		return
	_compare_text("component state matches the reference", FileAccess.get_file_as_string(base_path), text, "component_state_diff.txt")
	L("COMPONENT STATE done")


## Compare two fingerprint-format texts exactly; one check, and a diff file on
## a mismatch. --fp_structural lines are handled as in the fingerprint run.
## With --reference_is_subset the check is that nothing of the reference is
## missing or changed: lines the reference does not have are counted and
## reported, not judged. That is for comparing with a reference recorded
## before variables or node kinds were added, never for a regression check.
func _compare_text(label: String, base_text: String, text: String, diff_name: String, lineage := false) -> bool:
	var base: Dictionary = Fingerprint.parse(base_text)
	var cand: Dictionary = Fingerprint.parse(text)
	if lineage or "--reference_is_subset" in OS.get_cmdline_user_args():
		_structural_lines(base, cand)     # lines known to differ from an older reference
	var diff: Dictionary = Fingerprint.compare(base, cand)
	if diff.is_empty():
		return req(label, true, "%d lines" % text.count("\n"))
	var missing := 0
	var extra := 0
	for name in diff:
		missing += diff[name].missing.size()
		extra += diff[name].extra.size()
	_store(ap.out_dir.path_join(diff_name), Fingerprint.diff_text(diff, 100000))
	if lineage or "--reference_is_subset" in OS.get_cmdline_user_args():
		ap.validation.metric("lines_not_in_reference_" + diff_name.get_basename(), extra)
		return req(label + " (every reference line present; %d lines the reference does not have)" % extra, missing == 0, "%d reference lines missing or changed" % missing)
	return req(label, false, "%d only in reference, %d only now" % [missing, extra])


## --rv_cpstate=<objectives|relay core|extraction>: what a restart from that
## checkpoint restores. Phase A plays the mission's own events up to the
## checkpoint (with two ammunition caches partly and fully emptied first),
## dies and restarts. Phase B, in the reloaded scene, writes the level
## fingerprint and the component state of the restored level and compares
## them with stored references (--baseline_dir=, --write_baseline_dir=).
func checkpoint_state() -> void:
	var which := _arg("--rv_cpstate=")
	var slug := which.replace(" ", "_")
	var m = main.mission
	var lv = main.level
	if Game.checkpoint.has("rv_cpstate"):
		Game.checkpoint.erase("rv_cpstate")
		L("CHECKPOINT STATE '%s' phase B: restored level" % which)
		var guard := 0
		while Game.checkpoint.get("pending", false) and guard < 600:
			await _frames(1)
			guard += 1
		Settings.set_quality(2, false)
		await _frames(6)
		req("restored from checkpoint '%s'" % which, m.stage == {"objectives": "upload", "relay core": "core", "extraction": "extract"}.get(which, "?"), "stage %s" % m.stage)
		# The alarm pulses the emergency beacons every frame. Stop it and put the
		# beacons at the level a restore sets, so the dump does not depend on timing.
		m.set_process(false)
		if Game.emergency:
			m.logic._emergency_lighting(true)
		# After a lighting change the mission nudges each reflection probe by
		# 2 mm, one every 0.12 s, to make it capture again, and a probe can be
		# nudged more than once. How far each has moved by now is a matter of
		# timing; put them back on the centimetre the level has them at.
		for rp in lv.find_children("*", "ReflectionProbe", true, false):
			var y: float = rp.position.y
			if absf(y - snappedf(y, 0.01)) < 0.0049:
				rp.position.y = snappedf(y, 0.01)
		var fp = Fingerprint.capture(main)
		var texts := {
			"fingerprint": fp.to_text({"level": "substation_9b", "checkpoint": which}),
			"state": _state_text(),
		}
		var write_dir := _arg("--write_baseline_dir=")
		var base_dir := _arg("--baseline_dir=")
		# --lineage_dir=: an older reference (recorded before variables or node
		# kinds were added). Compared as well, with "nothing of the reference
		# missing or changed" as the rule; see _compare_text.
		var lineage_dir := _arg("--lineage_dir=")
		for kind in texts:
			var fname := "checkpoint_%s_%s.txt" % [slug, kind]
			_store(ap.out_dir.path_join(fname), texts[kind])
			if write_dir != "":
				DirAccess.make_dir_recursive_absolute(write_dir)
				_store(write_dir.path_join(fname), texts[kind])
				L("  reference written: %s" % write_dir.path_join(fname))
				continue
			if base_dir != "":
				if req("checkpoint reference exists (%s)" % fname, FileAccess.file_exists(base_dir.path_join(fname)), base_dir):
					_compare_text("checkpoint '%s': restored %s matches the reference" % [which, kind], FileAccess.get_file_as_string(base_dir.path_join(fname)), texts[kind], fname.replace(".txt", "_diff.txt"))
			if lineage_dir != "":
				if req("0.5.1 checkpoint reference exists (%s)" % fname, FileAccess.file_exists(lineage_dir.path_join(fname)), lineage_dir):
					_compare_text("checkpoint '%s': restored %s holds what 0.5.1 restored" % [which, kind], FileAccess.get_file_as_string(lineage_dir.path_join(fname)), texts[kind], fname.replace(".txt", "_lineage_diff.txt"), true)
		L("CHECKPOINT STATE done")
		return
	L("CHECKPOINT STATE '%s' phase A: play to the checkpoint, die, restart" % which)
	await ap._wait(3.0)
	var caches: Array = m.level.expansion.caches
	caches[0].rifle = 37
	caches[0].pistol = 11
	caches[0].refresh()
	caches[2].rifle = 0
	caches[2].pistol = 0
	caches[2].refresh()
	# As a completed hold leaves a station: marked used, then the signal.
	m.level.expansion.lockdown_panel._done = true
	m.level.expansion.lockdown_panel.done.emit()
	m.level.expansion.breakers[0].done.emit()
	m.level.expansion.breakers[1].done.emit()
	if which != "objectives":
		await ap._wait(1.2)
		lv.console.uploading = true
		lv.console.connected.emit()
		lv.console.progress = 0.995
		var t0 := 0.0
		while m.stage != "core" and t0 < 15.0:
			await ap._wait(0.25)
			t0 += 0.25
		if which == "extraction":
			await ap._wait(4.0)
			for c in m.level.expansion.capacitors:
				c.destroy()
	var t := 0.0
	while Game.checkpoint.get("name", "") != which and t < 30.0:
		await ap._wait(0.25)
		t += 0.25
	if not req("phase A: checkpoint '%s' saved" % which, Game.checkpoint.get("name", "") == which, str(Game.checkpoint.get("name", "none"))):
		return
	Game.checkpoint["rv_cpstate"] = true
	# No units in the restored scene: they open doors and would make the level
	# state depend on how long the dump takes. What is compared is the level.
	Game.checkpoint["bots"] = []
	# For the same reason, no door leaf open at the save: since M6.0 a
	# checkpoint keeps where each leaf stood, and whether a patrolling unit had
	# pushed one open before the save is timing. The references were recorded
	# with every leaf closed; the leaf restore itself is --rv_cpfidelity's.
	for k in Game.checkpoint.get("components", {}):
		if String(k).begins_with("door/"):
			Game.checkpoint.components[k].erase("open")
	player.bot_input.god = false
	player.take_damage(9999.0, player.global_position + Vector3.FORWARD)
	await ap._wait(2.5)
	ap._write_log_named("rv_cpstate_phaseA.txt")
	main.menus._restart_checkpoint()
	Game.set_meta("rv_reload_pending", true)


func _state_text() -> String:
	var lines: Array = []
	var nodes: Array = main.level.find_children("*", "", true, false)
	nodes.push_front(main.level)
	for n in nodes:
		var sc: Script = n.get_script()
		if sc == null or n is RoomVolume:   # room volumes exist only in a baked level; the rooms are in the fingerprint
			continue
		var where := "-"
		if n is Node3D:
			where = Fingerprint.nums(Fingerprint.v3((n as Node3D).global_position))
		var head := "%s|%s|%s" % ["level" if n == main.level else sc.resource_path.get_file(), n.get_class(), where]
		for p in n.get_property_list():
			if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
				continue
			if n == main.level and p.name in ["rng", "_beds", "props_root", "_kit_root", "reference_build", "nav_source_group", "matlib_materials", "_fixture_seq"]:
				continue   # builder-only or baked-only fields, run-time ambience players, the navigation source rule (different by design)
			if p.name == "_breach_t":
				continue   # a running timer
			if p.name == "code" and sc.resource_path.get_file() in ["arms_locker.gd", "code_note.gd"]:
				continue   # the arms locker draws a new code at every start, by design; the note shows it
			lines.append("%s|var %s\t%s" % [head, p.name, _describe(n.get(p.name))])
		for sig in sc.get_script_signal_list():
			var targets := PackedStringArray()
			for c in n.get_signal_connection_list(sig.name):
				var cb: Callable = c.callable
				var obj := cb.get_object()
				targets.append("%s.%s" % [obj.get_class() if obj else "null", String(cb.get_method())])
			targets.sort()
			lines.append("%s|signal %s\t%s" % [head, sig.name, ",".join(targets)])
	var ex = main.level.expansion
	for p in ex.get_property_list():
		if (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) and not (p.name in ["level", "b", "kit", "env"]):
			lines.append("expansion|var %s\t%s" % [p.name, _describe(ex.get(p.name))])
	lines.sort()
	var text := "# Relay Nine: BREACH component state (scripted level nodes after load)\n\n## state (%d)\n%s\n" % [lines.size(), "\n".join(PackedStringArray(lines))]
	ap.validation.metric("component_state_lines", lines.size())
	L("  %d state lines" % lines.size())
	return text


## A value as text that does not depend on node names or resource files.
func _describe(v) -> String:
	if v is Node:
		return "<%s at %s>" % [v.get_class(), Fingerprint.nums(Fingerprint.v3((v as Node3D).global_position)) if v is Node3D else "-"]
	if v is Resource:
		return "<%s>" % v.get_class()
	if v is Object:
		return "<object %s>" % v.get_class()
	if v is float:
		return Fingerprint.num(v)
	if v is Vector3:
		return "(" + Fingerprint.nums(Fingerprint.v3(v)) + ")"
	if v is Array:
		var parts := PackedStringArray()
		for e in v:
			parts.append(_describe(e))
		return "[" + ", ".join(parts) + "]"
	if v is Dictionary:
		var parts := PackedStringArray()
		var keys: Array = v.keys()
		keys.sort()
		for k in keys:
			parts.append("%s: %s" % [str(k), _describe(v[k])])
		return "{" + ", ".join(parts) + "}"
	return var_to_str(v).replace("\n", " ")


# ------------------------------------------------------------------ comparer self-test
## --rv_fingerprint_selftest: the fingerprint comparison on hand-made input,
## so its exact and tolerant modes are known to behave before they are trusted
## with a real level.
func fingerprint_selftest() -> void:
	L("FINGERPRINT COMPARER SELF-TEST")
	var base := {"s": ["a|x\t1.000,2.000,3.000", "a|x\t1.000,2.000,3.000", "b|y\t5.000"], "t": ["only\t0.000"]}
	req("identical fingerprints compare equal", Fingerprint.compare(base, base.duplicate(true)).is_empty())
	var moved := {"s": ["a|x\t1.000,2.000,3.000", "a|x\t1.001,2.000,3.000", "b|y\t5.000"], "t": ["only\t0.000"]}
	var d: Dictionary = Fingerprint.compare(base, moved)
	req("a 1 mm change is a difference in exact mode", d.has("s") and d.s.missing.size() == 1 and d.s.extra.size() == 1 and not d.has("t"))
	req("the same change is accepted with a 1.5 mm tolerance", Fingerprint.compare(base, moved, 0.0015).is_empty())
	var far := {"s": ["a|x\t1.000,2.000,3.000", "a|x\t1.010,2.000,3.000", "b|y\t5.000"], "t": ["only\t0.000"]}
	req("a 10 mm change is still a difference with a 1.5 mm tolerance", not Fingerprint.compare(base, far, 0.0015).is_empty())
	var rekeyed := {"s": ["a|x\t1.000,2.000,3.000", "a|z\t1.000,2.000,3.000", "b|y\t5.000"], "t": ["only\t0.000"]}
	req("a changed key is a difference at any tolerance", not Fingerprint.compare(base, rekeyed, 1.0).is_empty())
	var fewer := {"s": ["a|x\t1.000,2.000,3.000", "b|y\t5.000"], "t": ["only\t0.000"]}
	d = Fingerprint.compare(base, fewer, 0.0015)
	req("a missing duplicate entry is reported", d.has("s") and d.s.missing.size() == 1 and d.s.extra.is_empty())
	var extra_section := base.duplicate(true)
	extra_section["u"] = ["new\t1.000"]
	d = Fingerprint.compare(base, extra_section)
	req("a new section is reported", d.has("u") and d.u.extra.size() == 1)
	var parsed: Dictionary = Fingerprint.parse("# header\r\n\r\n## s (2)\r\nk\t1.000\r\nk2\t\r\n")
	req("stored text parses the same with Windows line endings", parsed.has("s") and parsed.s == ["k\t1.000", "k2\t"])
	req("negative zero prints as zero", Fingerprint.num(-0.0001) == "0.000" and Fingerprint.num(-0.0006) == "-0.001")
	L("FINGERPRINT COMPARER SELF-TEST done")


# ------------------------------------------------------------------ scene lint
## --rv_scene_lint: what the level's scene files store, read from the files
## themselves (no level is needed for it):
##   * no packed array (PackedStringArray, PackedVector3Array, ...) on a node,
##     as a property value, as a meta, or as a stored variable of a node's
##     script. Godot 4.7.2 drops packed-array script properties of nodes when
##     an export converts a text scene to binary; a typed Array survives.
##   * every scene loads.
## Editor only: an export has no scene files to read.
func scene_lint() -> void:
	L("SCENE LINT")
	var files: Array = []
	var dirs: Array = ["res://scenes/levels", "res://scenes/components"]
	if _arg("--lint_dir=") != "":
		dirs = [_arg("--lint_dir=")]     # the runner points this at a scene that must fail
	for dir in dirs:
		_scene_files(dir, files)
	files.sort()
	var bad: Array = []
	var unloadable: Array = []
	var nodes := 0
	var checked_scripts := {}
	for f in files:
		var ps := load(f) as PackedScene
		if ps == null:
			unloadable.append(f)
			continue
		var st := ps.get_state()
		for i in st.get_node_count():
			nodes += 1
			for j in st.get_node_property_count(i):
				var pname := String(st.get_node_property_name(i, j))
				var v = st.get_node_property_value(i, j)
				if _is_packed(typeof(v)):
					bad.append("%s: node '%s' stores %s as a packed array" % [f.get_file(), st.get_node_name(i), pname])
				if pname == "script" and v is Script and not checked_scripts.has(v.resource_path):
					checked_scripts[v.resource_path] = true
					for p in (v as Script).get_script_property_list():
						if (p.usage & PROPERTY_USAGE_STORAGE) and (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) and _is_packed(p.type):
							bad.append("%s: stored variable '%s' is a packed array (used in %s)" % [v.resource_path.get_file(), p.name, f.get_file()])
	# A node of an instanced scene changed in the scene that instances it is
	# kept by the export only if that instance is marked [editable]: the
	# editor, which does the export, drops the changes of an instance it does
	# not show as editable. Running from the project they still apply, so
	# nothing but the exported game shows it (2026-12-25: the 144 material
	# overrides of dressing.tscn).
	var unmarked: Array = []
	for f in files:
		for m in _unmarked_instances(f):
			unmarked.append("%s: instance '%s' has changed children but no [editable]" % [f.get_file(), m])
	for b in bad + unmarked:
		L("  " + b)
	req("every level and component scene loads", unloadable.is_empty(), ", ".join(PackedStringArray(unloadable)))
	req("every instance whose children a scene changes is marked editable", unmarked.is_empty(), "%d found" % unmarked.size())
	req("no packed array is stored on a node in the level and component scenes", bad.is_empty(), "%d found in %d scenes, %d nodes, %d scripts" % [bad.size(), files.size(), nodes, checked_scripts.size()])
	ap.validation.metric("scene_lint", {"scenes": files.size(), "nodes": nodes, "scripts": checked_scripts.size(), "packed_arrays": bad.size()})
	L("SCENE LINT done")


## Instances in a text scene that have children changed by it (override nodes:
## no type, no instance of their own) but no [editable path] line.
func _unmarked_instances(f: String) -> Array:
	var text := FileAccess.get_file_as_string(f)
	var editable := {}
	var instances := {}
	var overrides: Array = []
	var re := RegEx.create_from_string("^\\[node name=\"([^\"]+)\"([^\\]]*)\\]")
	for line in text.split("\n"):
		if line.begins_with("[editable path=\""):
			editable[line.get_slice("\"", 1)] = true
			continue
		var m := re.search(line)
		if m == null:
			continue
		var rest := m.get_string(2)
		if not rest.contains("parent=\""):
			continue                      # the root
		var parent := rest.get_slice("parent=\"", 1).get_slice("\"", 0)
		var path := m.get_string(1) if parent == "." else parent + "/" + m.get_string(1)
		if rest.contains("instance="):
			instances[path] = true
		elif not rest.contains("type=\""):
			overrides.append(parent)
	var missing := {}
	for parent in overrides:
		var best := ""
		for inst in instances:
			if (parent == inst or parent.begins_with(inst + "/")) and inst.length() > best.length():
				best = inst
		if best != "" and not editable.has(best):
			missing[best] = true
	return missing.keys()


func _is_packed(t: int) -> bool:
	return t >= TYPE_PACKED_BYTE_ARRAY and t <= TYPE_PACKED_VECTOR4_ARRAY


func _scene_files(dir: String, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		if f.ends_with(".tscn"):
			out.append(dir.path_join(f))
	for s in d.get_directories():
		_scene_files(dir.path_join(s), out)
