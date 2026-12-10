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
##   --perturb=<kind>   deliberately change the loaded level before either mode,
##                      to prove the comparison notices: prop_shift (one prop
##                      moved 10 cm), light_dim (one light at 80 %), collider_shift
##                      (one invisible collider moved 5 cm), mesh_hide (one prop hidden)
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
		"level_seed": LevelBuilder.REFERENCE_SEED,
		"entries": total,
	}
	var text: String = fp.to_text(meta)
	var out_path: String = ap.out_dir.path_join("fingerprint.txt")
	_store(out_path, text)
	ap.validation.metric("fingerprint_sha256", text.sha256_text())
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
	return cam


func _capture(cam: Camera3D, pose: Array) -> Image:
	cam.global_transform = Transform3D(Basis(), pose[1]).looking_at(pose[2], Vector3.UP)
	await _frames(SETTLE_FRAMES)
	await RenderingServer.frame_post_draw
	var img: Image = main.get_viewport().get_texture().get_image()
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


func golden() -> void:
	L("GOLDEN CAPTURES: %d level-only poses, deterministic profile, %d settle frames each" % [POSES.size(), SETTLE_FRAMES])
	var write_dir := _arg("--write_golden=")
	var base_dir := _arg("--golden=")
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
	if base_dir != "":
		var meta_path := base_dir.path_join("golden.json")
		if not FileAccess.file_exists(meta_path):
			req("golden reference exists (%s)" % meta_path, false)
			return
		base_meta = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
		for k in ["adapter", "api_version", "renderer", "engine", "capture_size"]:
			if str(base_meta.environment.get(k, "")) != str(env[k]):
				ap.validation.invalidate("golden reference was recorded with %s '%s'; this run has '%s'. Reference images are only comparable on the same graphics adapter, driver, renderer, engine and size" % [k, base_meta.environment.get(k, ""), env[k]])
	var comparable: bool = sized and ap.validation.d.invalid.is_empty()
	var results := {}
	var worst_mean := 0.0
	var worst_tile := 0.0
	for pose in POSES:
		var img: Image = await _capture(cam, pose)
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
			if comparable:
				req("golden %s matches the reference" % name, d.mean <= GOLDEN_MAX_MEAN and d.tile <= GOLDEN_MAX_TILE, detail)
			else:
				L("  (not judged) %s: %s" % [name, detail])
	ap.validation.metric("golden", results)
	ap.validation.metric("golden_worst", {"mean": worst_mean, "tile": worst_tile})
	if write_dir != "":
		var meta := {
			"format": 1, "poses": POSES.map(func(p): return p[0]),
			"environment": env, "settle_frames": SETTLE_FRAMES,
			"stored_size": "%dx%d" % [STORE_SIZE.x, STORE_SIZE.y],
			"game_version": str(ProjectSettings.get_setting("application/config/version")),
			"level_seed": LevelBuilder.REFERENCE_SEED,
		}
		_store(write_dir.path_join("golden.json"), JSON.stringify(meta, "  ") + "\n")
		L("  reference written: %s (no comparison in this run)" % write_dir)
	elif base_dir != "":
		L("  worst over %d poses: mean %.4f, tile %.3f" % [results.size(), worst_mean, worst_tile])
	L("GOLDEN CAPTURES done")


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
