extends Node3D
## Developer tool, not part of a build: a dark concrete room with a group of
## SILENT OUTBREAK infected (InfectedBody) in their different modes, lit by a
## flashlight-like spot at the camera and a dim amber emergency light.
##
##     godot --path . res://tools/dev/infected_preview.tscn -- --shots=<folder> [--gallery]
##
## Without --shots it just runs (fly-less fixed camera). With --shots it takes
## a series of in-engine screenshots from several angles and moments, times
## 300 frames of animation and quits. --gallery lays out every pose in a row
## for close inspection instead of the scene.

const IB := preload("res://scripts/outbreak/infected_body.gd")

var shots_dir := ""
var gallery := false
var cam: Camera3D
var flash: SpotLight3D
var amber: OmniLight3D
var bodies: Array[InfectedBody] = []
var modes: Array[String] = []
var _t := 0.0
var _circle: InfectedBody
var _pursuer: InfectedBody
var _pursue_z := -4.5
var _pursue_dir := 1.0
var _pursue_turn := 0.0
var _seq: InfectedBody
var _seq_t := 0.0
var _seq_i := 0
var _riser: InfectedBody
var _rise_t := 0.0
var _timing := false
var _anim_us := 0
var _frame_us := 0
var _frames := 0
var _last_us := 0
var _follow: InfectedBody
var _follow_off := Vector3.ZERO
const SEQ := [["idle", 2.0], ["dead", 3.5], ["rise", 3.0], ["idle", 2.0], ["takedown_victim", 3.0], ["rise", 3.2]]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots_dir = a.substr(8)
		if a == "--gallery":
			gallery = true
	_build_room()
	if gallery:
		_build_gallery()
	else:
		_build_scene()
	if shots_dir != "":
		DirAccess.make_dir_recursive_absolute(shots_dir)
		_run_shots()


func _build_room() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.2, 0.24, 0.3)
	env.ambient_light_energy = 0.12
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.45
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssil_enabled = true
	env.ssil_intensity = 0.8
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_strength = 0.9
	env.glow_bloom = 0.04
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_light_color = Color(0.12, 0.12, 0.13)
	env.fog_density = 0.012
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.022
	env.volumetric_fog_albedo = Color(0.76, 0.78, 0.82)
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 48.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 0.95
	var we := WorldEnvironment.new()
	we.environment = env
	var ca := CameraAttributesPractical.new()
	ca.auto_exposure_enabled = true
	ca.auto_exposure_scale = 0.35
	ca.auto_exposure_speed = 0.6
	ca.auto_exposure_min_sensitivity = 160.0
	ca.auto_exposure_max_sensitivity = 520.0
	we.camera_attributes = ca
	add_child(we)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(26, 26)
	floor_mi.mesh = pm
	floor_mi.material_override = MatLib.pbr("hangar_concrete_floor", 0.5, Color(0.75, 0.75, 0.75))
	add_child(floor_mi)
	var wall_mat := MatLib.pbr("concrete_wall_008", 0.5, Color(0.7, 0.7, 0.7))
	_box(Vector3(0, 2.0, -6.15), Vector3(16, 4, 0.3), wall_mat)
	_box(Vector3(6.15, 2.0, -1), Vector3(0.3, 4, 14), wall_mat)
	_box(Vector3(-7.15, 2.0, -1), Vector3(0.3, 4, 14), wall_mat)
	_box(Vector3(0, 4.1, -1), Vector3(16, 0.2, 14), wall_mat)
	# a steel door on the right wall (batter target)
	_box(Vector3(5.97, 1.05, -2.0), Vector3(0.06, 2.1, 1.0), MatLib.pbr("painted_metal_shutter", 1.0, Color(0.5, 0.55, 0.6), 0.6))
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.05
	add_child(cam)
	flash = SpotLight3D.new()
	# same light as the game's SILENT OUTBREAK flashlight (outbreak_kit.gd)
	flash.light_color = Color(1.0, 0.93, 0.82)
	flash.light_energy = 7.5
	flash.spot_range = 26.0
	flash.spot_attenuation = 1.35
	flash.spot_angle = 26.0
	flash.spot_angle_attenuation = 0.85
	flash.shadow_enabled = true
	flash.shadow_bias = 0.03
	flash.shadow_normal_bias = 1.2
	flash.light_specular = 0.6
	flash.light_volumetric_fog_energy = 0.55
	flash.light_projector = _cookie()
	cam.add_child(flash)
	flash.position = Vector3(0.2, -0.22, 0.12)
	amber = OmniLight3D.new()
	amber.light_color = Color(1.0, 0.55, 0.15)
	amber.light_energy = 1.4
	amber.omni_range = 9.0
	amber.shadow_enabled = true
	amber.position = Vector3(3.2, 3.2, -4.6)
	add_child(amber)
	var lamp := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.3, 0.12, 0.12)
	lamp.mesh = lm
	lamp.material_override = MatLib.flat(Color(1, 0.6, 0.2), 0.0, 0.5, Color(1.0, 0.5, 0.12), 3.0)
	lamp.position = amber.position + Vector3(0, 0.15, -0.3)
	add_child(lamp)
	_place_cam(Vector3(0, 1.65, 6.5), Vector3(0.3, 0.9, -1.5))


static func _cookie() -> ImageTexture:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_L8)
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var r := sqrt(u * u + v * v)
			var val := clampf(exp(-r * r * 9.0) + exp(-r * r * 2.2) * 0.55 + exp(-pow((r - 0.72) / 0.06, 2.0)) * 0.12, 0.0, 1.0)
			if r > 0.98:
				val = 0.0
			img.set_pixel(x, y, Color(val, val, val))
	return ImageTexture.create_from_image(img)


func _box(pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)


func _add(variant: Dictionary, seed: int, pos: Vector3, yaw: float, mode: String) -> InfectedBody:
	var b := IB.new()
	add_child(b)
	b.position = pos
	b.rotation.y = yaw
	b.setup(variant, seed)
	b.make_hitboxes(self)
	bodies.append(b)
	modes.append(mode)
	return b


func _build_scene() -> void:
	_add({"outfit": "hivis", "hat": "hardhat", "tint": 0.2, "height": 1.80}, 11, Vector3(-1.3, 0, 1.2), PI - 0.35, "idle")
	_circle = _add({"outfit": "coverall", "tint": 0.1, "ear_defenders": true, "height": 1.76}, 22, Vector3(2.2, 0, -0.5), 0.0, "shamble")
	_pursuer = _add({"outfit": "tech", "tint": 0.1, "height": 1.84}, 33, Vector3(-4.3, 0, -4.5), PI, "pursue")
	_add({"outfit": "labcoat", "female": true, "height": 1.66}, 44, Vector3(0.78, 0, -2.4), PI * 0.5, "feed")
	_add({"outfit": "coverall", "tint": 0.9, "height": 1.78}, 55, Vector3(0.0, 0, -2.4), -PI * 0.5, "corpse_lie")
	_add({"outfit": "coverall", "tint": 0.5, "height": 1.72}, 66, Vector3(-2.3, 0, -1.6), 0.6, "dormant_lie")
	_add({"outfit": "hivis", "tint": 0.8, "hat": "hardhat_white", "height": 1.75}, 77, Vector3(-1.2, 0, -5.98), PI, "dormant_sit")
	_add({"outfit": "coverall", "tint": 0.4, "visor": true, "height": 1.82}, 88, Vector3(5.42, 0, -2.0), -PI * 0.5, "batter")
	_seq = _add({"outfit": "hivis", "tint": 0.7, "height": 1.77}, 99, Vector3(1.6, 0, 2.0), PI + 0.4, "idle")
	_riser = _add({"outfit": "tech", "tint": 0.5, "female": true, "height": 1.63}, 111, Vector3(-3.4, 0, 0.4), 2.0, "dormant_lie")
	# silhouette subject: under the amber light, far from the camera
	_add({"outfit": "coverall", "tint": 0.1, "height": 1.79}, 122, Vector3(2.6, 0, -4.4), PI - 0.6, "idle")


func _build_gallery() -> void:
	var g := [
		["idle", {"outfit": "coverall", "hat": "none", "tint": 0.0}], ["dormant_lie", {"outfit": "coverall", "tint": 0.5}],
		["corpse_lie", {"outfit": "labcoat"}], ["dormant_sit", {"outfit": "tech"}], ["feed", {"outfit": "coverall", "tint": 0.9}],
		["batter", {"outfit": "hivis", "tint": 0.8}], ["grab", {"outfit": "tech", "female": true}], ["lunge", {"outfit": "coverall"}],
		["scream", {"outfit": "labcoat", "visor": true}], ["pursue", {"outfit": "coverall", "tint": 0.4}],
	]
	for i in g.size():
		var x := -5.0 + (i % 5) * 2.5
		var z := -1.0 - 3.0 * float(i / 5)
		var seed := 1000 + i * 7
		_add(g[i][1], seed, Vector3(x, 0, z), PI, g[i][0])


func _place_cam(p: Vector3, target: Vector3) -> void:
	cam.position = p
	cam.look_at(target, Vector3.UP)


func _process(delta: float) -> void:
	_t += delta
	var now := Time.get_ticks_usec()
	if _timing and _last_us > 0:
		_frame_us += now - _last_us
	_last_us = now
	if _follow != null:
		var fp := _follow.global_position
		_place_cam(fp + _follow_off, fp + Vector3(0, 0.75, 0))
	IB.set_flashlight(flash.global_position, -flash.global_transform.basis.z, flash.visible)
	var t0 := Time.get_ticks_usec()
	for i in bodies.size():
		var b := bodies[i]
		var vel := Vector3.ZERO
		if b == _circle:
			var w := 0.8 / 1.5
			var a := _t * w
			var c := Vector3(2.2, 0, -0.5)
			var np := c + Vector3(cos(a), 0, sin(a)) * 1.5
			vel = Vector3(-sin(a), 0, cos(a)) * 0.8
			b.position = np
			b.look_at(np + vel, Vector3.UP)
		elif b == _pursuer:
			vel = _pursue(b, delta)
		elif b == _seq:
			_seq_t += delta
			var step: Array = SEQ[_seq_i]
			if _seq_t > float(step[1]):
				_seq_t = 0.0
				_seq_i = (_seq_i + 1) % SEQ.size()
				if String(SEQ[_seq_i][0]) == "dead":
					b.impulse("torso", -b.global_transform.basis.z * -1.0 + Vector3(0.3, 0, 0), 1.5)
			modes[i] = String(SEQ[_seq_i][0])
		elif b == _riser:
			_rise_t += delta
			var ph := fmod(_rise_t, 8.0)
			modes[i] = "dormant_lie" if ph < 3.0 else ("rise" if ph < 5.5 else "idle")
		elif modes[i] == "lunge" and gallery:
			pass
		b.drive(delta, vel, modes[i])
	if _timing:
		_anim_us += Time.get_ticks_usec() - t0
		_frames += 1


func _pursue(b: InfectedBody, delta: float) -> Vector3:
	if _pursue_turn > 0.0:
		_pursue_turn -= delta
		b.rotation.y = lerp_angle(b.rotation.y, (PI if _pursue_dir > 0.0 else 0.0), 1.0 - exp(-8.0 * delta))
		return Vector3.ZERO
	var spd := 2.9
	_pursue_z += _pursue_dir * spd * delta
	if _pursue_z > 2.5 or _pursue_z < -4.8:
		_pursue_dir = -_pursue_dir
		_pursue_turn = 0.7
	b.position = Vector3(-4.3, 0, _pursue_z)
	b.rotation.y = PI if _pursue_dir > 0.0 else 0.0
	return Vector3(0, 0, _pursue_dir * spd)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var p := shots_dir.path_join(name + ".png")
	img.save_png(p)
	print("SHOT ", p)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _run_shots() -> void:
	if gallery:
		_place_cam(Vector3(0, 1.7, 4.2), Vector3(0, 0.8, -1.5))
		await _wait(3.0)
		await _shot("gallery_wide")
		# portraits of the first body (front and three-quarter), it looks at the camera
		var pb := bodies[0]
		for k in 2:
			var hp0 := pb.head_point()
			var f0 := -pb.global_transform.basis.z
			var side := pb.global_transform.basis.x
			var cp := hp0 + f0 * 0.95 + side * (0.0 if k == 0 else 0.55) + Vector3(0, 0.12, 0)
			_place_cam(cp, hp0 + Vector3(0, -0.08, 0))
			cam.fov = 40.0
			pb.look_at_point(cp, 1.0)
			await _wait(1.0)
			await _shot("gallery_portrait_%d" % k)
		pb.look_at_point(Vector3.ZERO, 0.0)
		cam.fov = 70.0
		for i in bodies.size():
			var b := bodies[i]
			var p := b.global_position
			_place_cam(p + Vector3(0.9, 1.2, 2.0), p + Vector3(0, 0.75, 0))
			await _wait(0.4 if i > 0 else 1.0)
			await _shot("gallery_%02d_%s" % [i, modes[i]])
		_quit()
		return
	await _wait(2.5)
	await _shot("01_wide_t2")
	await _wait(3.5)
	await _shot("02_wide_t6")
	_place_cam(Vector3(3.6, 0.55, 3.2), Vector3(-0.5, 0.7, -2.0))
	await _wait(1.5)
	await _shot("03_low_angle")
	# close-up of the hi-vis body at 1.5 m, flashlight at the camera
	var hv := bodies[0]
	var hp := hv.head_point()
	var fwd := -hv.global_transform.basis.z
	_place_cam(hp + fwd * 1.5 + Vector3(0, -0.25, 0), hv.chest_point())
	await _wait(1.2)
	await _shot("04_closeup_hivis_flash")
	# silhouette: coverall body at 8 m lit only by the amber light
	var sil := bodies[bodies.size() - 1]
	var sp := sil.global_position
	flash.visible = false
	for b in bodies:
		b.visible = b == sil
	_place_cam(sp + Vector3(-1.5, 1.6, 7.85), sp + Vector3(0, 1.0, 0))
	await _wait(2.5)
	await _shot("05_silhouette_amber_8m")
	for b in bodies:
		b.visible = true
	flash.visible = true
	# face close-up (0.8 m, slightly below eye level, flashlight on); the body looks at the camera
	var fc := hv.head_point() + fwd * 0.8 + Vector3(0.12, -0.1, 0)
	_place_cam(fc, hv.head_point() + Vector3(0, -0.04, 0))
	hv.look_at_point(fc, 1.0)
	await _wait(0.9)
	await _shot("04b_face_closeup")
	hv.look_at_point(fc, 0.0)
	# inspection close-ups
	var looks := [
		["06_feed", bodies[3], Vector3(1.2, 1.3, 1.6)],
		["07_dormant_lie", bodies[5], Vector3(1.4, 1.5, 1.2)],
		["08_dormant_sit", bodies[6], Vector3(0.6, 1.4, 2.2)],
		["09_batter", bodies[7], Vector3(-1.8, 1.5, 1.3)],
		["10_shamble", _circle, Vector3(1.8, 1.4, 1.8)],
		["11_pursue", _pursuer, Vector3(2.2, 1.4, 0.5)],
	]
	for l in looks:
		var b: InfectedBody = l[1]
		var off: Vector3 = l[2]
		_place_cam(b.global_position + off, b.global_position + Vector3(0, 0.7, 0))
		if b == _circle or b == _pursuer:
			_follow = b
			_follow_off = off
		await _wait(0.8)
		await _shot(l[0])
		_follow = null
	# the sequence body through dead / rise / takedown
	_seq_i = 0
	_seq_t = 0.0
	var sq := _seq.global_position
	_place_cam(sq + Vector3(1.6, 1.5, 2.0), sq + Vector3(0, 0.6, 0))
	var marks := [[2.3, "12_seq_dead_falling"], [3.4, "13_seq_dead_down"], [6.5, "14_seq_rise_mid"], [9.0, "15_seq_risen"], [10.9, "16_seq_takedown_jerk"], [12.5, "17_seq_takedown_down"], [14.3, "18_seq_rise2"]]
	var start := _t
	for m in marks:
		var wt: float = m[0]
		while _t - start < wt:
			await get_tree().process_frame
		await _shot(m[1])
	# timing: 300 frames with the whole group animating
	_place_cam(Vector3(0, 1.65, 6.5), Vector3(0.3, 0.9, -1.5))
	await _wait(0.5)
	_timing = true
	_last_us = 0
	while _frames < 300:
		await get_tree().process_frame
	_timing = false
	var awake := 0
	for i in bodies.size():
		if not modes[i] in ["dormant_lie", "dormant_sit", "corpse_lie", "corpse_sit"]:
			awake += 1
	print("TIMING bodies=%d awake=%d anim_ms_per_frame=%.3f frame_ms=%.2f (%d frames)" % [bodies.size(), awake, _anim_us / 1000.0 / _frames, _frame_us / 1000.0 / maxf(1.0, _frames - 1), _frames])
	_quit()


func _quit() -> void:
	await get_tree().process_frame
	get_tree().quit()
