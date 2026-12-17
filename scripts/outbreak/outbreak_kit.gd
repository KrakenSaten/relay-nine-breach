class_name OutbreakKit
extends Node3D
## SILENT OUTBREAK: what the night-shift security officer carries (a knife,
## a shoulder flashlight; the duty pistol once it is found), and what they
## can do with it. A child of the Player
## (MissionDef.kit "tools"); it sees the input before the player does.
##
## The same physical keys as DEADBAND, with this mode's meanings (concept
## D-24): 1 knife, 2 pistol; F use, take down, check a body, break a grab
## with the knife; V shove (kick a door when nothing is in front); N
## flashlight; G throw; hold T listen; hold B fit the suppressor, or heal.
##
## Noise: a takedown is tier 1, a knife strike 1.5-2, a shove 2, a struggle
## 3, healing 2, a thrown bottle 3 where it lands.

signal changed
signal noise_made(tier: float)

const TAKEDOWN_TIME := 1.25
const FIT_TIME := 2.2
const HEAL_TIME := 2.4
const KNIFE_REACH := 1.9

var player: Player
var knife_out := true
var light_on := false
var listening := false
## The duty pistol is not carried at the start (kit "pistol_start"): it is
## found on the response team's last stand. Until then the hands hold the
## knife and nothing else.
var pistol_found := false
var suppressor_found := false
var suppressor_fitted := false
var bottles := 0
var meds := 0
var key_found := false
## What the hands are busy with: an infected being taken down or a body
## being checked; others ignore the player's touch while it lasts.
var busy_with: Node = null
var grabbed_by: Node = null
var prompt := ""

var _knife: Node3D
var _light: SpotLight3D
var _light_aim := Basis.IDENTITY
var _light_dir := Vector3.FORWARD
var _swing_t := -1.0
var _draw := 1.0             # 0 = put away, 1 = in hand
var _takedown_t := -1.0
var _takedown_target: Node = null
var _hold := ""              # "fit", "heal", "listen"
var _hold_t := 0.0
var _grab_t := 0.0
var _grab_loop: AudioStreamPlayer
var _listen_k := 0.0
var _breath_t := 2.0
var _cand: Node = null       # what F / the knife would act on
var _cand_kind := ""         # "takedown", "check", "corpse", "finish"
var _bus_amb := -1
var _amb_db0 := 0.0
var _knife_kick := 0.0


func _ready() -> void:
	player = get_parent()
	# The infected stand in the way: a crowd is a wall.
	player.collision_mask |= 1 << 2
	_build_knife()
	_dress_arms()
	_build_light()
	_grab_loop = AudioStreamPlayer.new()
	_grab_loop.bus = "Effects"
	add_child(_grab_loop)
	_bus_amb = AudioServer.get_bus_index("Ambience")
	if _bus_amb >= 0:
		_amb_db0 = AudioServer.get_bus_volume_db(_bus_amb)
	pistol_found = bool(player.kit.get("pistol_start", true))
	_apply_draw(true)
	player.weapons[0].fired.connect(_on_fired)


## Shots, for the debrief: loud or suppressed.
func _on_fired() -> void:
	var key := "so_shots_supp" if bool(player.weapons[0].stats.get("suppressed", false)) else "so_shots_loud"
	Game.stats[key] = int(Game.stats.get(key, 0)) + 1


func _exit_tree() -> void:
	if _bus_amb >= 0:
		AudioServer.set_bus_volume_db(_bus_amb, _amb_db0)
	Infected.listen_boost = 0.0


# ------------------------------------------------------------------ the arms
## Not the operator's tactical gloves: the night guard's own hands, bare,
## cold and a little dirty, in the navy sleeves of a security uniform.
func _dress_arms() -> void:
	if player.arms == null:
		return
	var skin := StandardMaterial3D.new()
	skin.albedo_texture = _skin_tex()
	skin.albedo_color = Color(0.9, 0.78, 0.7)
	skin.roughness = 0.58
	skin.subsurf_scatter_enabled = true
	skin.subsurf_scatter_strength = 0.35
	skin.subsurf_scatter_skin_mode = true
	skin.rim_enabled = true
	skin.rim = 0.15
	skin.rim_tint = 0.6
	var palm := skin.duplicate() as StandardMaterial3D
	palm.albedo_color = Color(0.95, 0.76, 0.68)
	var sleeve := StandardMaterial3D.new()
	sleeve.albedo_texture = _cloth_tex()
	sleeve.albedo_color = Color(0.11, 0.13, 0.2)
	sleeve.roughness = 0.92
	sleeve.uv1_scale = Vector3(6, 6, 6)
	var watch := MatLib.flat(Color(0.03, 0.03, 0.03), 0.3, 0.35)
	var map := {"glove": skin, "glove_palm": palm, "fabric_jacket": sleeve, "watch": watch}
	for mi in (player.arms as Node).find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(i)
			if src != null and map.has(src.resource_name):
				m.set_surface_override_material(i, map[src.resource_name])


## Skin: warm base, uneven tone, darker knuckle creases and grime, a few
## dried specks of someone else's blood.
static func _skin_tex() -> ImageTexture:
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var tone := FastNoiseLite.new()
	tone.seed = 31
	tone.frequency = 0.03
	var fine := FastNoiseLite.new()
	fine.seed = 32
	fine.frequency = 0.35
	var grime := FastNoiseLite.new()
	grime.seed = 33
	grime.frequency = 0.06
	grime.fractal_octaves = 3
	for y in n:
		for x in n:
			var t := 0.5 + 0.5 * tone.get_noise_2d(x, y)
			var f := 0.5 + 0.5 * fine.get_noise_2d(x, y)
			var g := clampf(grime.get_noise_2d(x, y) * 1.8 - 0.2, 0.0, 1.0)
			var c := Color(0.74, 0.55, 0.45).lerp(Color(0.66, 0.44, 0.38), t)
			c = c.darkened(0.08 * f)
			c = c.lerp(Color(0.3, 0.25, 0.2), g * 0.45)
			if fine.get_noise_2d(x * 1.7, y * 1.7) > 0.72:
				c = c.lerp(Color(0.25, 0.04, 0.03), 0.7)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Uniform twill: a fine diagonal weave with wear.
static func _cloth_tex() -> ImageTexture:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var wear := FastNoiseLite.new()
	wear.seed = 41
	wear.frequency = 0.05
	for y in n:
		for x in n:
			var tw := 0.5 + 0.5 * sin(float(x + y) * 1.6)
			var w := 0.5 + 0.5 * wear.get_noise_2d(x, y)
			var v := 0.78 + 0.16 * tw + 0.2 * w
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ the knife
func _build_knife() -> void:
	_knife = Node3D.new()
	_knife.name = "Knife"
	player.weapon_holder.add_child(_knife)
	var steel := MatLib.flat(Color(0.075, 0.077, 0.08), 0.55, 0.5)   # black-coated blade
	var dark := MatLib.flat(Color(0.035, 0.036, 0.04), 0.1, 0.72)
	var edge := MatLib.flat(Color(0.66, 0.67, 0.68), 1.0, 0.16)
	# Handle: along -Y of the hand (the grip line), blade continuing up (+Y local is the blade).
	_part(_knife, _box(Vector3(0.024, 0.115, 0.032)), Vector3(0, -0.005, 0), dark)
	_part(_knife, _box(Vector3(0.05, 0.008, 0.036)), Vector3(0, 0.056, 0), dark)
	var blade := _blade_mesh()
	_part(_knife, blade, Vector3(0, 0.06, 0), steel)
	_part(_knife, _box(Vector3(0.0015, 0.13, 0.004)), Vector3(0, 0.125, 0.0135), edge)
	for mi in _knife.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = 1 << 1
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


## A clip-point blade, 15 cm, as a thin prism.
func _blade_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.0028
	var prof := [Vector2(0.0, -0.014), Vector2(0.0, 0.016), Vector2(0.11, 0.014), Vector2(0.15, 0.0), Vector2(0.13, -0.006), Vector2(0.02, -0.014)]
	var pts: Array[Vector3] = []
	for v in prof:
		pts.append(Vector3(0, (v as Vector2).x, (v as Vector2).y))
	for side in [-1.0, 1.0]:
		st.set_normal(Vector3(side, 0, 0))
		for i in range(1, pts.size() - 1):
			var a: Vector3 = pts[0] + Vector3(w * side, 0, 0)
			var b: Vector3 = pts[i] + Vector3(w * side * 0.4, 0, 0)
			var c: Vector3 = pts[i + 1] + Vector3(w * side * 0.4, 0, 0)
			if side > 0:
				st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
			else:
				st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
	for i in pts.size():
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[(i + 1) % pts.size()]
		var n := Vector3(0, p1.z - p0.z, -(p1.y - p0.y)).normalized()
		st.set_normal(n)
		st.add_vertex(p0 + Vector3(w, 0, 0)); st.add_vertex(p0 - Vector3(w, 0, 0)); st.add_vertex(p1 + Vector3(w, 0, 0))
		st.add_vertex(p1 + Vector3(w, 0, 0)); st.add_vertex(p0 - Vector3(w, 0, 0)); st.add_vertex(p1 - Vector3(w, 0, 0))
	return st.commit()


func _part(parent: Node3D, mesh: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.material_override = mat
	parent.add_child(mi)
	return mi


## Where the hands are while the knife is drawn, in the weapon holder's
## space (the arms solve to these). Built from the duty pistol's own hand
## sockets (the rig's known grip), moved lower and to the side: the right
## hand holds the knife low and forward, the left is half raised, guarding.
var _rest_r := Transform3D.IDENTITY
var _rest_l := Transform3D.IDENTITY
var _knife_in_hand := Transform3D.IDENTITY
var _rest_ok := false


func _rest_hands() -> void:
	_rest_ok = true
	var w := player.weapons[0]
	var hip: Vector3 = w.def.hip_pos
	var sr: Node3D = w._find_prefixed(w.model, "sock_hand_R")
	var sl: Node3D = w._find_prefixed(w.model, "sock_hand_L")
	var to_w := w.transform.affine_inverse()
	var rel_r: Transform3D = to_w * w._xf(sr) if sr else Transform3D(Basis(), Vector3(0, -0.06, 0.05))
	var rel_l: Transform3D = to_w * w._xf(sl) if sl else rel_r
	# Knife hand: lower, a little out and forward, the wrist cocked so the
	# blade rides forward and up; guard hand: off the weapon, to the left.
	_rest_r = Transform3D(Basis.from_euler(Vector3(0.12, 0.08, -0.08)), hip + Vector3(-0.03, 0.015, -0.03)) * rel_r
	_rest_l = Transform3D(Basis.from_euler(Vector3(0.1, 0.35, 0.5)), hip + Vector3(-0.31, -0.12, 0.08)) * rel_l
	# The knife in the right hand: handle in the fist, the blade along the
	# pistol's barrel line tipped up (a forward fighting grip).
	var blade := Vector3(-0.08, 0.32, -1.0).normalized()
	var x := Vector3.RIGHT
	var z := x.cross(blade).normalized()
	var k_holder := Transform3D(Basis(x, blade, z), _rest_r.origin + Vector3(0.0, 0.035, -0.035))
	_knife_in_hand = _rest_r.affine_inverse() * k_holder


func hand_targets() -> Dictionary:
	if not _rest_ok:
		_rest_hands()
	var t := _time()
	var sway := Vector3(sin(t * 1.3) * 0.004, sin(t * 2.1) * 0.003, 0)
	var r := _rest_r
	var l := _rest_l
	r.origin += sway
	l.origin += sway * 0.7
	var down := 1.0 - _draw
	r.origin += Vector3(0.05, -0.25, 0.12) * down
	l.origin += Vector3(-0.08, -0.3, 0.1) * down
	var kind := "open"
	# A strike: the hand drives forward and up, then returns.
	if _swing_t >= 0.0:
		var k: float = sin(clampf(_swing_t / 0.32, 0.0, 1.0) * PI)
		r.origin += Vector3(-0.07, 0.09, -0.24) * k
		r.basis = Basis(Vector3.RIGHT, -0.45 * k) * r.basis
	# A takedown: the left hand reaches over the mouth, the right drives in.
	if _takedown_t >= 0.0:
		var a := clampf(_takedown_t / 0.35, 0.0, 1.0)
		var b := clampf((_takedown_t - 0.35) / 0.3, 0.0, 1.0)
		var settle := clampf((_takedown_t - 0.9) / 0.35, 0.0, 1.0)
		l.origin = l.origin.lerp(Vector3(-0.05, -0.05, -0.5), a * (1.0 - settle))
		kind = "fist" if a > 0.6 else "open"
		r.origin += Vector3(-0.1, 0.13, -0.2) * b * (1.0 - settle)
		r.basis = Basis(Vector3.RIGHT, -0.6 * b * (1.0 - settle)) * r.basis
	if grabbed_by != null:
		l.origin = _rest_l.origin + Vector3(0.12, 0.12, -0.1) + Vector3(sin(t * 17.0) * 0.012, sin(t * 13.0) * 0.012, 0)
		kind = "fist"
	r.origin.z += _knife_kick
	_knife.transform = r * _knife_in_hand
	return {"R": r, "L": l, "kind": kind}


func _time() -> float:
	return Time.get_ticks_msec() / 1000.0


func _apply_draw(knife: bool) -> void:
	if not knife and not pistol_found:
		knife = true
	knife_out = knife
	player.weapon_blocked = knife
	var w := player.weapon()
	if knife:
		w.set_equipped(false)
	else:
		w.visible = true
		w._equip = 0.0
		w.set_equipped(true)
	_draw = 0.0
	Sfx.play_local("weapon_holster" if ResourceLoader.exists("res://assets/audio/weapon_holster.wav") else "weapon_switch", -8.0)
	changed.emit()


# ------------------------------------------------------------------ the light
func _build_light() -> void:
	_light = SpotLight3D.new()
	_light.name = "Flashlight"
	_light.light_color = Color(1.0, 0.93, 0.82)
	_light.light_energy = 0.0
	_light.spot_range = 26.0
	_light.spot_attenuation = 1.35
	_light.spot_angle = 26.0
	_light.spot_angle_attenuation = 0.85
	_light.shadow_enabled = true
	_light.shadow_bias = 0.03
	_light.shadow_normal_bias = 1.2
	_light.light_specular = 0.6
	_light.light_volumetric_fog_energy = 0.55
	_light.light_projector = _cookie()
	# A world light: the viewmodel keeps its own fill.
	get_tree().current_scene.add_child.call_deferred(_light)


## The beam's pattern: a hot centre, a soft corona and a faint ring, with a
## little unevenness from the reflector, like a real torch.
static func _cookie() -> ImageTexture:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_L8)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.09
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var r := sqrt(u * u + v * v)
			var hot := exp(-r * r * 9.0)
			var corona := exp(-r * r * 2.2) * 0.55
			var ring := exp(-pow((r - 0.72) / 0.06, 2.0)) * 0.12
			var val := clampf((hot + corona + ring) * (0.93 + 0.07 * noise.get_noise_2d(x, y)), 0.0, 1.0)
			if r > 0.98:
				val = 0.0
			img.set_pixel(x, y, Color(val, val, val))
	return ImageTexture.create_from_image(img)


func toggle_light() -> void:
	light_on = not light_on
	Sfx.play_local("so_flashlight_on" if light_on else "so_flashlight_off", -6.0)
	changed.emit()


func _update_light(delta: float) -> void:
	if not is_instance_valid(_light) or not _light.is_inside_tree():
		return
	var cam := player.camera
	# Shoulder-mounted: right shoulder, a little below the eyes. It follows
	# the view through a soft spring, so a fast turn sweeps the beam behind.
	var at := cam.global_transform * Vector3(0.2, -0.22, 0.12)
	var want := -cam.global_transform.basis.z
	var k := 1.0 - exp(-14.0 * delta)
	_light_dir = _light_dir.lerp(want, k).normalized()
	_light.global_position = at
	if _light_dir.length() > 0.01:
		_light.look_at(at + _light_dir, Vector3.UP if absf(_light_dir.y) < 0.98 else Vector3.FORWARD)
	var e_target := 5.5 if light_on else 0.0
	_light.light_energy = move_toward(_light.light_energy, e_target, delta * 60.0)
	_light.visible = _light.light_energy > 0.01
	Infected.set_flashlight(at, _light_dir, light_on)


# ------------------------------------------------------------------ input
## Returns true when the event was this mode's.
func handle_input(event: InputEvent) -> bool:
	if not player.alive:
		return false
	if grabbed_by != null:
		if event.is_action_pressed("interact") or (event.is_action_pressed("fire") and knife_out):
			_break_grab(true)
			return true
		if event.is_action_pressed("kick"):
			_break_grab(false)
			return true
		if (event.is_action_pressed("fire") or event.is_action_pressed("aim")) and pistol_found:
			return false   # the pistol at point-blank range
		return true
	if _takedown_t >= 0.0:
		return true
	if event.is_action_pressed("weapon_1"):
		if not knife_out:
			_apply_draw(true)
		return true
	if event.is_action_pressed("weapon_2"):
		if knife_out and pistol_found:
			_apply_draw(false)
		return true
	if event.is_action_pressed("weapon_next") or event.is_action_pressed("weapon_prev"):
		if pistol_found:
			_apply_draw(not knife_out)
		return true
	if (event.is_action_pressed("reload") or event.is_action_pressed("aim")) and not pistol_found:
		return true
	if event.is_action_pressed("night_vision"):
		toggle_light()
		return true
	if event.is_action_pressed("deploy"):
		_throw()
		return true
	if event.is_action_pressed("kick"):
		_shove()
		return true
	if event.is_action_pressed("fire_mode") or event.is_action_pressed("loadout"):
		return true   # held: see _physics_process
	if event.is_action_pressed("fire") and knife_out:
		_strike()
		return true
	if event.is_action_pressed("interact") and _cand != null:
		_use_candidate()
		return true
	return false


func _held(action: String) -> bool:
	if Game.autotest:
		return player.bot_input.get(action, false)
	return player.input_enabled and Input.is_action_pressed(action)


# ------------------------------------------------------------------ every tick
func _physics_process(delta: float) -> void:
	if player == null or not player.alive:
		if grabbed_by:
			end_grab(grabbed_by)
		_set_listen(false)
		return
	_draw = move_toward(_draw, 1.0, delta * 3.5)
	_knife.visible = knife_out
	if knife_out:
		player.weapon().visible = false
	if _swing_t >= 0.0:
		_swing_t += delta
		if _swing_t > 0.4:
			_swing_t = -1.0
	_knife_kick = move_toward(_knife_kick, 0.0, delta * 0.6)
	_update_light(delta)
	if _takedown_t >= 0.0:
		_takedown_step(delta)
		return
	if grabbed_by != null:
		_grab_step(delta)
		return
	_find_candidate()
	_holds(delta)
	_player_breath(delta)
	_emit_prompt()


func _process(_delta: float) -> void:
	if knife_out and player and player.alive:
		hand_targets()   # keeps the knife on the hand between ticks


## LISTEN, fitting the suppressor, healing: actions held down.
func _holds(delta: float) -> void:
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	# LISTEN: still, holding T.
	_set_listen(_held("loadout") and speed < 0.6)
	var b := _held("fire_mode")
	var what := ""
	if b:
		if suppressor_found and not suppressor_fitted and pistol_found:
			what = "fit"
		elif meds > 0 and player.health < 99.0:
			what = "heal"
	if what != _hold:
		_hold = what
		_hold_t = 0.0
		if what == "fit":
			if _pursued():
				Game.say("NOT NOW - THEY ARE ON YOU", 1.5)
				_hold = ""
				return
			if knife_out:
				_apply_draw(false)
			Sfx.play_local("so_supp_thread", -4.0, 0.0)
		elif what == "heal":
			Sfx.play_local("so_heal", -4.0, 0.0)
			Game.emit_noise(player.global_position, 3.0, player, "handling", 1.9)
	if _hold == "":
		player.move_locked = false
		return
	player.move_locked = true
	_hold_t += delta
	var need := FIT_TIME if _hold == "fit" else HEAL_TIME
	if _hold_t >= need:
		if _hold == "fit":
			_fit_suppressor()
		else:
			meds -= 1
			player.health = minf(100.0, player.health + 50.0)
			Game.say("BANDAGED", 1.5)
			changed.emit()
		_hold = ""
		player.move_locked = false


func hold_progress() -> float:
	if _hold == "":
		return 0.0
	return clampf(_hold_t / (FIT_TIME if _hold == "fit" else HEAL_TIME), 0.0, 1.0)


## The duty pistol, taken from the dead: it comes into the hand at once,
## with what was left in it.
func take_pistol(rounds: int) -> void:
	pistol_found = true
	var w := player.weapons[0]
	w.ammo = clampi(rounds, 0, int(w.stats.mag))
	w.ammo_changed.emit()
	Game.stats["so_pistol_t"] = Game.elapsed()
	_apply_draw(false)
	changed.emit()


func _fit_suppressor() -> void:
	suppressor_fitted = true
	var l: Dictionary = player.loadout.duplicate()
	l["muzzle"] = "pistol_suppressor"
	player.set_loadout(l)
	Sfx.play_local("so_supp_seat", -2.0, 0.0)
	Game.say("SUPPRESSOR FITTED", 2.5)
	Game.stats["so_suppressor_t"] = Game.elapsed()
	changed.emit()


func _pursued() -> bool:
	for u in get_tree().get_nodes_in_group("infected"):
		var i := u as Infected
		if i.state in [Infected.S.PURSUE, Infected.S.LUNGE, Infected.S.GRAB] and i.global_position.distance_to(player.global_position) < 18.0:
			return true
	return false


func _set_listen(on: bool) -> void:
	if on == listening:
		_listen_k = move_toward(_listen_k, 1.0 if on else 0.0, get_physics_process_delta_time() * 2.5)
	else:
		listening = on
		Sfx.play_local("so_listen_in" if on else "so_listen_out", -4.0, 0.0)
		changed.emit()
	_listen_k = move_toward(_listen_k, 1.0 if on else 0.0, get_physics_process_delta_time() * 2.5)
	# Your own world goes quiet; distant and obstructed sounds come forward.
	if _bus_amb >= 0:
		AudioServer.set_bus_volume_db(_bus_amb, _amb_db0 - 11.0 * _listen_k)
	Infected.listen_boost = _listen_k


## The player's own breath: calm, or hard after running and when hurt. It
## masks what they hear, a little, by being there.
func _player_breath(delta: float) -> void:
	_breath_t -= delta
	if _breath_t > 0.0 or listening:
		return
	var hard := player.health < 45.0 or Vector2(player.velocity.x, player.velocity.z).length() > 5.0
	_breath_t = randf_range(2.2, 3.4) if hard else randf_range(4.5, 8.0)
	Sfx.play_local("so_player_breath_hard" if hard else "so_player_breath", -12.0 if hard else -20.0, 0.05)


# ------------------------------------------------------------------ candidates
func _find_candidate() -> void:
	_cand = null
	_cand_kind = ""
	var cam := player.camera
	var fwd := -cam.global_transform.basis.z
	var best := 0.0
	for u in get_tree().get_nodes_in_group("infected"):
		var i := u as Infected
		if i.state == Infected.S.DEAD:
			continue
		var c := i.global_position + Vector3.UP * (0.35 if i.state == Infected.S.DORMANT else 1.2)
		var to := c - cam.global_position
		var d := to.length()
		if d > 2.3:
			continue
		var facing := fwd.dot(to / d)
		if facing < 0.55:
			continue
		var score := facing * 2.0 - d
		if score > best and i.can_takedown(player):
			best = score
			_cand = i
			_cand_kind = "check" if i.state == Infected.S.DORMANT else ("finish" if i.state == Infected.S.STAGGER else "takedown")
	for n in get_tree().get_nodes_in_group("outbreak_corpse"):
		var c3: Node3D = n
		if bool(c3.get("checked")):
			continue
		var to3 := c3.global_position + Vector3.UP * 0.35 - cam.global_position
		var d3 := to3.length()
		if d3 > 2.2:
			continue
		var f3 := fwd.dot(to3 / d3)
		if f3 < 0.55:
			continue
		var s3 := f3 * 2.0 - d3
		if s3 > best:
			best = s3
			_cand = c3
			_cand_kind = "corpse"


func _emit_prompt() -> void:
	var text := ""
	match _cand_kind:
		"takedown":
			text = "[F] TAKEDOWN"
		"check", "corpse":
			text = "[F] CHECK BODY"
		"finish":
			text = "[F] FINISH"
	if _hold != "":
		text = "FITTING THE SUPPRESSOR" if _hold == "fit" else "BANDAGING"
		player.interact_prompt.emit(text, hold_progress())
		return
	if text != "":
		player.interact_prompt.emit(text, 0.0)
	prompt = text


func _use_candidate() -> void:
	if _cand == null:
		return
	if _cand_kind == "corpse":
		_check_corpse(_cand)
	elif _cand_kind == "finish":
		(_cand as Infected).knife_hit(player, -player.camera.global_transform.basis.z)
		_swing_t = 0.0
		if not knife_out:
			_apply_draw(true)
	else:
		_begin_takedown(_cand as Infected)


## A body on the floor: the knife settles it. A Sleeper dies silently; a
## corpse is only a corpse. It costs time.
func _check_corpse(c: Node3D) -> void:
	busy_with = c
	if not knife_out:
		_apply_draw(true)
	_swing_t = 0.0
	Sfx.play_3d("so_knife_stab", c.global_position + Vector3.UP * 0.3, -10.0, 0.08, 2.0)
	c.set("checked", true)
	Game.emit_sound(c.global_position, 0.8, "struggle", player)
	busy_with = null


func _begin_takedown(i: Infected) -> void:
	if not knife_out:
		_apply_draw(true)
	_takedown_t = 0.0
	_takedown_target = i
	busy_with = i
	player.move_locked = true
	Sfx.play_local("so_takedown", -4.0, 0.03)
	i.takedown(player)


func _takedown_step(delta: float) -> void:
	_takedown_t += delta
	# The view settles on the one being taken down.
	if is_instance_valid(_takedown_target):
		var head: Vector3 = (_takedown_target as Infected).body.head_point()
		_aim_toward(head + Vector3.DOWN * 0.15 * clampf(_takedown_t, 0.0, 1.0), delta, 6.0)
	player.interact_prompt.emit("", 0.0)
	if _takedown_t >= TAKEDOWN_TIME:
		_takedown_t = -1.0
		_takedown_target = null
		busy_with = null
		player.move_locked = false


func _aim_toward(p: Vector3, delta: float, rate: float) -> void:
	var to := p - player.camera.global_position
	var flat := Vector3(to.x, 0, to.z)
	if flat.length() < 0.05:
		return
	var fwd := -player.global_transform.basis.z
	var yaw := fwd.signed_angle_to(flat.normalized(), Vector3.UP)
	player.rotate_y(yaw * (1.0 - exp(-rate * delta)))


func _strike() -> void:
	if _swing_t >= 0.0:
		return
	_swing_t = 0.0
	Sfx.play_local("so_knife_slash", -6.0, 0.08)
	if _cand != null and _cand_kind in ["takedown", "check"]:
		_begin_takedown(_cand as Infected)
		return
	if _cand != null and _cand_kind == "corpse":
		_check_corpse(_cand)
		return
	var i := _front_infected(KNIFE_REACH)
	if i:
		i.knife_hit(player, -player.camera.global_transform.basis.z)
	noise_made.emit(1.2)


func _front_infected(reach: float) -> Infected:
	var cam := player.camera
	var fwd := -cam.global_transform.basis.z
	var best: Infected = null
	var bd := reach
	for u in get_tree().get_nodes_in_group("infected"):
		var i := u as Infected
		if i.state == Infected.S.DEAD:
			continue
		var to := i.global_position + Vector3.UP * 1.1 - cam.global_position
		var d := Vector3(to.x, 0, to.z).length()
		if d < bd and fwd.dot(to.normalized()) > 0.5:
			bd = d
			best = i
	return best


func _shove() -> void:
	var i := _front_infected(1.7)
	if i:
		Sfx.play_local("so_shove", -3.0, 0.06)
		var dir := -player.global_transform.basis.z
		i.shove(dir)
		Game.emit_noise(player.global_position, 5.0, player, "struggle", 2.0)
		return
	# Nothing in front: a kick at a door, as the operator would (loud).
	var q := PhysicsRayQueryParameters3D.create(player.camera.global_position, player.camera.global_position - player.camera.global_transform.basis.z * 2.0, 1)
	q.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		var c: Node = hit.collider
		while c and not c.has_method("breach"):
			c = c.get_parent()
			if c == get_tree().current_scene:
				c = null
		if c:
			c.breach(player)


# ------------------------------------------------------------------ throwing
func _throw() -> void:
	if bottles <= 0:
		Game.say("NOTHING TO THROW", 1.2)
		return
	bottles -= 1
	changed.emit()
	Sfx.play_local("so_throw", -6.0, 0.08)
	var b := ThrownBottle.new()
	get_tree().current_scene.add_child(b)
	var cam := player.camera
	b.global_position = cam.global_position + (-cam.global_transform.basis.z) * 0.45 + cam.global_transform.basis.x * 0.15
	b.linear_velocity = (-cam.global_transform.basis.z + Vector3.UP * 0.18).normalized() * 12.5 + player.velocity * 0.5
	b.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-4, 4), randf_range(-9, 9))
	b.thrower = player


# ------------------------------------------------------------------ the grab
## An infected's lunge connected. False if the player is already held (that
## one bites instead).
func begin_grab(i: Node) -> bool:
	if grabbed_by != null or _takedown_t >= 0.0 or not player.alive:
		return false
	grabbed_by = i
	_grab_t = 0.0
	player.move_locked = true
	_set_listen(false)
	_hold = ""
	var s: AudioStream = Sfx.stream("so_grab_struggle_loop")
	if s:
		s = s.duplicate()
		if s is AudioStreamWAV:
			(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			(s as AudioStreamWAV).loop_end = int(s.get_length() * (s as AudioStreamWAV).mix_rate)
		_grab_loop.stream = s
		_grab_loop.volume_db = -6.0
		_grab_loop.play()
	player.apply_recoil(3.0, 2.0)
	Game.say("BREAK FREE  -  [F] KNIFE   [V] SHOVE", 2.0)
	changed.emit()
	return true


func end_grab(i: Node) -> void:
	if grabbed_by != i:
		return
	grabbed_by = null
	player.move_locked = false
	_grab_loop.stop()
	changed.emit()


func _grab_step(delta: float) -> void:
	_grab_t += delta
	if not is_instance_valid(grabbed_by) or (grabbed_by as Infected).state != Infected.S.GRAB:
		end_grab(grabbed_by)
		return
	_aim_toward((grabbed_by as Infected).body.head_point(), delta, 4.0)
	player.interact_prompt.emit("[F] KNIFE    [V] SHOVE", 0.0)


func _break_grab(knife: bool) -> void:
	var i := grabbed_by as Infected
	if i == null:
		return
	end_grab(i)
	if knife:
		if not knife_out:
			_apply_draw(true)
		_swing_t = 0.0
		i.knife_hit(player, -player.global_transform.basis.z)
		if i.state == Infected.S.GRAB:
			i.release(true)
	else:
		Sfx.play_local("so_shove", -2.0, 0.06)
		i.shove(-player.global_transform.basis.z)


# ------------------------------------------------------------------ checkpoint
func save_state() -> Dictionary:
	return {"knife": knife_out, "light": light_on, "pistol": pistol_found, "supp_found": suppressor_found, "supp_fitted": suppressor_fitted,
		"bottles": bottles, "meds": meds, "key": key_found}


func load_state(s: Dictionary) -> void:
	pistol_found = bool(s.get("pistol", bool(player.kit.get("pistol_start", true))))
	suppressor_found = bool(s.get("supp_found", false))
	suppressor_fitted = bool(s.get("supp_fitted", false))
	bottles = int(s.get("bottles", 0))
	meds = int(s.get("meds", 0))
	key_found = bool(s.get("key", false))
	light_on = bool(s.get("light", false))
	if suppressor_fitted:
		var l: Dictionary = player.loadout.duplicate()
		l["muzzle"] = "pistol_suppressor"
		player.set_loadout(l)
	_apply_draw(bool(s.get("knife", true)))
	changed.emit()
