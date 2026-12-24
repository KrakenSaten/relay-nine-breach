class_name Teslabot
extends CharacterBody3D
## Teslabot security unit. Perception (vision cone + light, hearing), squad
## coordination through the Director, cover/peek, flanking, telegraphed arc
## attacks, per-zone damage with functional consequences, procedural animation.

enum S { PATROL, SUSPICIOUS, INVESTIGATE, COMBAT, SEARCH, STAGGER, DEAD }

const MAX_HP := 300.0
const ZONE_MULT := {"head": 2.0, "core": 2.7, "torso": 0.85, "pelvis": 0.8, "arm_R": 0.7, "arm_L": 0.6, "leg_L": 0.65, "leg_R": 0.65}
const ZONE_HP := {"head": 70.0, "arm_R": 85.0, "leg_L": 90.0, "leg_R": 90.0, "core": 9999.0}
const SIGHT_LIT := 26.0
const SIGHT_DARK := 9.0
const SIGHT_DARK_IR := 18.0   # infrared optics once alerted
const FOV_HALF := deg_to_rad(58)
const WALK := 1.7
const RUN := 3.8
const ARC_DAMAGE := 30.0
const WINDUP := 0.48

@export var patrol_points: Array[Vector3] = []
@export var squad_name := ""
var director: Node
var state := S.PATROL
var hp := MAX_HP
var zone_hp := {}
var blinded := false
var arm_damaged := false
var limp := 0.0               # 0..1
var role := "assault"         # assault | flanker | cover | overwatch | pusher
var awareness := 0.0
var target_visible := false
var last_seen_t := -100.0
var last_known := Vector3.ZERO
var stimulus := Vector3.ZERO

var agent: NavigationAgent3D
var model: Node3D
var bones := {}
var hitboxes: Array[Area3D] = []
var eye_mats: Array = []
var core_mat: StandardMaterial3D
var tip_mat: StandardMaterial3D
var charge_light: OmniLight3D
var eye_light: SpotLight3D
var hum: AudioStreamPlayer3D

var _t := 0.0
var _think_t := 0.0
var _sense_t := 0.0
var _patrol_i := 0
var _wait := 0.0
var _phase := 0.0
var _gait_amp := 0.0
var _move_target := Vector3.ZERO
var _has_move := false
var _move_speed := WALK
var _face_dir := Vector3.FORWARD
var _aim_point := Vector3.ZERO
var _aim_blend := 0.0       # 0 lowered, 1 aiming
var _attack_t := -1.0       # >=0 during windup
var _attack_cd := 1.0
var _has_token := false
var _cover: Dictionary = {}
var _cover_phase := ""      # "", "hide", "peek"
var _cover_t := 0.0
var _search_t := 0.0
var _stagger_t := 0.0
var _flinch := Vector3.ZERO
var _recent_dmg := 0.0
var _death_t := 0.0
var _death_dir := 1.0
var _spark_t := 0.0
var _step_side := 0
var _last_step_phase := 0.0
var _stuck_t := 0.0
var _stuck_n := 0
var _last_pos := Vector3.ZERO
var _door_cd := 0.0
var _alerted_once := false
var _servo_cd := 0.0
var _rest := {}
var _crouch_b := 0.0
var anim: BotAnim
## Debug/capture controls (autopilot only)
var debug_drive := false
var debug_face := Vector3.ZERO
var _last_hit_local := Vector3(0, 0, 1)
var _cap_warned := false
## M2 combat refinement
## The infected, where a mission makes them enemies (Director.feud): the one in
## sight, and the one this charge is meant for (null: the player).
const FOE_SIGHT := 14.0
const FOE_SIGHT_DARK := 9.0
const FOE_CLOSE := 2.5          # this near, it is dealt with even with the player in sight
var _foe_t := 0.0
var _at: Node3D = null
var suppression := 0.0          # 0..1, from near misses/hits; decays
var _push_t := 0.0              # aggressive push window (e.g. player reloading)
var _push_target := Vector3.ZERO
var _entry: Dictionary = {}     # room-entry plan from the director
var _visited: Array = []        # [pos, time] search memory
var _scan_t := 0.0
# M4: guard posts, sentries and dormant units
var spawn_id := ""
var post := Vector3.ZERO        # guard post (centre of the leash)
var leash := 0.0                # > 0: movement confined to this radius around the post
var post_face := Vector3.ZERO   # facing while holding the post
var dormant := false            # powered down in a charge bay until wake()
var dormant_k := 0.0            # 0 awake .. 1 slumped (read by BotAnim)
var _wake_t := 0.0
var _waking := false
var _wake_delay := 0.0
var _wake_target := Vector3.ZERO
var _hum_db := -14.0
var _door_scan_t := 0.0
var _anim_acc := 0.0
var _anim_interval := 0.0
var _lod_t := 0.0
var _sep := Vector3.ZERO
var _sep_n := 0
var _idle_ticks := 0
var _far := false
var _far_t := 0.0
var _tick_n := 0
var _ai_every := 1
var _skip_dt := 0.0
var _door_ray_n := 0
# M5.3C: temperament, difficulty, readable state
var persona := "line"           # BotProfile.TYPES key
var profile: Dictionary = BotProfile.TYPES["line"]
var hunter := false             # the mission sends it looking for the player
var _diff: Dictionary = {}      # Difficulty.cur() when the unit was made
var _eye_col := Color(1.0, 0.18, 0.05)
var _led_mat: StandardMaterial3D
var _eye_now := Color(1.0, 0.18, 0.05)
var _committed := false         # the charge has stopped following the target
var _relocate := false          # move before the next shot (skirmishers)
var _fell_back := false         # has already retreated to cover once, hurt
var _rush_t := -1.0             # >= 0 during an overcharge rush
var _rush_checked := false
var _settled_t := 0.0           # seconds the wreck has lain still
var _asleep := false            # a wreck that no longer simulates
var _dorm_n := 0
var _glance_t := 5.0
var _glance_on := false
var _glance_yaw := 0.0
var _patrol_dir := 1


func _ready() -> void:
	add_to_group("teslabot")
	collision_layer = 1 << 2
	collision_mask = 1 | (1 << 1) | (1 << 2)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36   # must stay inside the navmesh agent radius (0.4)
	cap.height = 2.0
	cs.shape = cap
	cs.position.y = 1.0
	add_child(cs)
	model = (load("res://assets/models/teslabot.glb") as PackedScene).instantiate()
	add_child(model)
	MatLib.remap_scene(model)
	# Shadow budget: only large exterior parts cast shadows.
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var sz: float = mi.get_aabb().size.length()
		if String(mi.name).begins_with("internal_") or sz < 0.22 or String(mi.name).begins_with("led") or String(mi.name).ends_with("_leds") or String(mi.name).begins_with("eye"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if sz < 0.12:
			mi.visibility_range_end = 22.0
	for n in ["pelvis", "torso", "head", "core", "shoulder_L", "shoulder_R", "elbow_L", "elbow_R", "hip_L", "hip_R", "knee_L", "knee_R", "ankle_L", "ankle_R", "muzzle"]:
		bones[n] = model.find_child(n, true, false)
		if bones[n]:
			_rest[n] = bones[n].transform
	_setup_materials()
	_setup_hitboxes()
	_collect_armor()
	anim = BotAnim.new(self)
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.7
	agent.target_desired_distance = 0.9
	agent.radius = 0.45
	agent.height = 2.0
	agent.path_max_distance = 3.0
	add_child(agent)
	charge_light = OmniLight3D.new()
	charge_light.light_color = Color(0.5, 0.75, 1.0)
	charge_light.omni_range = 4.0
	charge_light.light_energy = 0.0
	charge_light.shadow_enabled = false
	bones.muzzle.add_child(charge_light)
	# Optic casts a faint red cone: readable facing/awareness at a glance.
	eye_light = SpotLight3D.new()
	eye_light.light_color = Color(1.0, 0.25, 0.12)
	eye_light.light_energy = 1.2
	eye_light.spot_range = 9.0
	eye_light.spot_angle = 24.0
	eye_light.shadow_enabled = false
	eye_light.light_volumetric_fog_energy = 0.6
	bones.head.add_child(eye_light)
	eye_light.position = Vector3(0, 0.1, -0.22)
	_diff = Difficulty.cur()
	set_persona(BotProfile.pick(spawn_id, leash > 0.0, hunter))
	hum = Sfx.loop_3d("robot_idle_loop", self, -14.0, 2.0)
	if hum:
		hum.pitch_scale = profile.pitch
	for z in ZONE_HP:
		zone_hp[z] = ZONE_HP[z]
	_face_dir = -global_transform.basis.z
	_last_pos = global_position
	Game.noise.connect(_on_noise)
	_attack_cd = randf_range(0.5, 1.5)
	_think_t = randf() * 0.4
	_sense_t = randf() * 0.15
	if dormant:
		dormant_k = 1.0
		_set_powered(0.0)


## Optics, eye light and idle hum (0 = powered down, 1 = live).
func _set_powered(k: float) -> void:
	for m in eye_mats:
		m.emission_energy_multiplier = 16.0 * k
	eye_light.visible = k > 0.05
	eye_light.light_energy = 1.2 * k
	if hum:
		hum.volume_db = lerpf(-60.0, _hum_db, k)


## Wake a dormant unit (scripted event or when damaged); it then hunts `target`.
func wake(target: Vector3, delay := 0.0) -> void:
	if not dormant or state == S.DEAD:
		return
	dormant = false
	_waking = true
	_wake_target = target
	_wake_delay = delay
	_wake_t = 0.0
	if delay <= 0.0:
		Sfx.play_3d("robot_wake" if ResourceLoader.exists("res://assets/audio/robot_wake.wav") else "robot_alert", eye_pos(), 0.0, 0.03, 10.0)


func is_dormant() -> bool:
	return dormant or _waking


func _update_dormant(dt: float) -> void:
	if _waking:
		if _wake_delay > 0.0:
			_wake_delay -= dt
			if _wake_delay <= 0.0:
				Sfx.play_3d("robot_wake" if ResourceLoader.exists("res://assets/audio/robot_wake.wav") else "robot_alert", eye_pos(), 0.0, 0.03, 10.0)
		else:
			_wake_t += dt
			var k := clampf(_wake_t / 1.6, 0.0, 1.0)
			dormant_k = 1.0 - k * k * (3.0 - 2.0 * k)
			# optics stutter on, then hold
			_set_powered(k if fmod(_wake_t, 0.18) > 0.06 or k > 0.8 else k * 0.2)
			if _wake_t >= 1.8:
				_waking = false
				dormant_k = 0.0
				_set_powered(1.0)
				awareness = 0.9
				if _wake_target != Vector3.ZERO and state != S.COMBAT:
					alert_to(_wake_target)
				return
	if not is_on_floor():
		velocity.y -= 12.0 * dt
	else:
		velocity = Vector3(0, -0.5, 0)
	move_and_slide()
	anim.update(dt, 0.3 * dormant_k, 0.0, 0.0, false, false, 0.0, 0.0)


func _setup_materials() -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		for i in mesh.get_surface_count():
			var m := mesh.surface_get_material(i)
			if m == null:
				continue
			match m.resource_name:
				"eye_glow":
					var em := MatLib.flat(Color(1, 0.25, 0.1), 0.0, 0.3, Color(1.0, 0.18, 0.05), 9.0).duplicate()
					mi.set_surface_override_material(i, em)
					eye_mats.append(em)
				"core_glow":
					core_mat = MatLib.flat(Color(0.6, 0.8, 1), 0.0, 0.3, Color(0.45, 0.75, 1.0), 6.0).duplicate()
					mi.set_surface_override_material(i, core_mat)
				"arc_tip":
					tip_mat = MatLib.flat(Color(0.6, 0.8, 1), 0.0, 0.3, Color(0.5, 0.8, 1.0), 2.0).duplicate()
					mi.set_surface_override_material(i, tip_mat)
				"copper":
					mi.set_surface_override_material(i, MatLib.flat(Color(0.72, 0.4, 0.22), 1.0, 0.32))


func _hitbox(zone: String, bone: String, offset: Vector3, size: Vector3) -> void:
	var a := Area3D.new()
	a.collision_layer = 1 << 3
	a.collision_mask = 0
	a.monitoring = false
	a.monitorable = true
	a.set_meta("bot", self)
	a.set_meta("zone", zone)
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	a.add_child(cs)
	bones[bone].add_child(a)
	# Bone origins are at joints in model space; offsets are model-space from the joint.
	a.position = offset
	hitboxes.append(a)


func _setup_hitboxes() -> void:
	_hitbox("head", "head", Vector3(0, 0.04, -0.07), Vector3(0.29, 0.22, 0.36))
	_hitbox("torso", "torso", Vector3(0, 0.34, -0.02), Vector3(0.62, 0.62, 0.44))
	_hitbox("core", "core", Vector3(0, 0.0, 0.05), Vector3(0.3, 0.38, 0.14))
	_hitbox("pelvis", "pelvis", Vector3(0, -0.02, 0), Vector3(0.38, 0.24, 0.26))
	_hitbox("arm_R", "elbow_R", Vector3(0, 0, -0.2), Vector3(0.17, 0.17, 0.5))
	_hitbox("arm_R", "shoulder_R", Vector3(0.02, -0.14, 0), Vector3(0.14, 0.34, 0.14))
	_hitbox("arm_L", "elbow_L", Vector3(0, 0, -0.15), Vector3(0.16, 0.2, 0.32))
	_hitbox("arm_L", "shoulder_L", Vector3(-0.02, -0.14, 0), Vector3(0.14, 0.34, 0.14))
	for s in ["L", "R"]:
		_hitbox("leg_" + s, "hip_" + s, Vector3(0.01 * (1 if s == "R" else -1), -0.21, 0), Vector3(0.16, 0.42, 0.18))
		_hitbox("leg_" + s, "knee_" + s, Vector3(0, -0.22, 0), Vector3(0.14, 0.46, 0.16))
		_hitbox("leg_" + s, "ankle_" + s, Vector3(0, -0.05, -0.05), Vector3(0.16, 0.1, 0.3))


# ------------------------------------------------------------------ perception
## Give the unit a temperament (BotProfile): numbers for its behaviour, and
## the optics colour and voice pitch a player can tell it by.
func set_persona(id: String) -> void:
	persona = id if BotProfile.TYPES.has(id) else "line"
	profile = BotProfile.TYPES[persona]
	_eye_col = profile.eye
	_eye_now = _eye_col
	for m in eye_mats:
		m.emission = _eye_col
		m.albedo_color = _eye_col
	if eye_light:
		eye_light.light_color = _eye_col.lerp(Color(1.0, 0.25, 0.12), 0.35)
	# The status lamps on the body carry the same colour: they are what is
	# seen of a unit from across a hall, long before its optics.
	if _led_mat == null:
		_led_mat = MatLib.flat(_eye_col, 0.0, 0.3, _eye_col, 5.0).duplicate()
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			var n := String(mi.name)
			if n.begins_with("led") or n.ends_with("_leds"):
				for i in (mi as MeshInstance3D).mesh.get_surface_count():
					(mi as MeshInstance3D).set_surface_override_material(i, _led_mat)
	_led_mat.albedo_color = _eye_col
	_led_mat.emission = _eye_col
	if hum:
		hum.pitch_scale = profile.pitch


func _run() -> float:
	return RUN * float(profile.speed)


func _walk() -> float:
	return WALK * float(profile.speed)


func _windup() -> float:
	return float(_diff.windup) * float(profile.windup) * (1.35 if arm_damaged else 1.0)


## A sound in this unit's voice.
func _voice(snd: String, at: Vector3, db: float, unit := 6.0) -> void:
	Sfx.play_3d(snd, at, db, 0.03, unit, float(profile.pitch))


## Take a job in the squad. Leaving cover gives the cover point back, also
## between "cover" and "overwatch": overwatch holds its point without a phase,
## and _think_cover does nothing with a point that has none.
func set_role(r: String) -> void:
	if r == role:
		return
	if role in ["cover", "overwatch"]:
		_cover = {}
		_cover_phase = ""
		if director:
			director.release_cover(self)
	role = r


func eye_pos() -> Vector3:
	return bones.head.global_position + Vector3(0, 0.1, 0)


func head_forward() -> Vector3:
	var f = -bones.head.global_transform.basis.z
	f.y = 0
	return f.normalized()


func _los(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = [get_rid()]
	return director.space().intersect_ray(q).is_empty()


func _sense(dt: float) -> void:
	var p: Player = Game.player
	if p == null or not p.alive:
		target_visible = false
		return
	var eye := eye_pos()
	var aim := p.get_aim_point()
	var d := eye.distance_to(aim)
	var alert: bool = state in [S.COMBAT, S.SEARCH, S.INVESTIGATE] or director.alert_level > 0.5
	var range_ := SIGHT_LIT if Game.is_lit(aim) else (SIGHT_DARK_IR if alert else SIGHT_DARK)
	if blinded:
		range_ *= 0.35
	if Game.room_obscured(Game.room_at(aim + Vector3.UP * 0.1)) or Game.room_obscured(Game.room_at(eye)):
		range_ = minf(range_, 3.0)
	var to := (aim - eye)
	var flat := Vector3(to.x, 0, to.z).normalized()
	var ang := head_forward().angle_to(flat)
	# Central cone, close-range peripheral vision, and a proximity sense.
	var in_cone := ang < FOV_HALF or d < 2.2 or (ang < deg_to_rad(80) and d < 10.0)
	var seen := false
	if d < range_ and in_cone:
		seen = _los(eye, aim) or _los(eye, p.get_chest_point())
	target_visible = seen
	if seen:
		var gain := 3.6 * (1.0 - d / range_) + 0.5
		if p.is_crouched():
			gain *= 0.6
		if ang > FOV_HALF * 0.6:
			gain *= 0.5
		if state in [S.COMBAT, S.SEARCH, S.INVESTIGATE] or director.alert_level > 0.5:
			gain *= 3.0
		gain *= float(_diff.sense) * float(profile.sense)
		awareness = minf(awareness + gain * dt, 1.5)
		stimulus = p.global_position
		if awareness >= 1.0:
			last_seen_t = _t
			last_known = p.global_position
			director.report_sighting(self, p.global_position)
			if state != S.COMBAT and state != S.STAGGER:
				_enter_combat()
		elif state == S.PATROL:
			_set_state(S.SUSPICIOUS)
	else:
		if state == S.PATROL or state == S.SUSPICIOUS:
			awareness = maxf(0.0, awareness - 0.15 * dt)


func _on_noise(pos: Vector3, radius: float, source: Node) -> void:
	if state == S.DEAD or is_dormant():
		return
	var d := global_position.distance_to(pos)
	radius *= float(_diff.hearing)
	if d > radius:
		return
	var loud := 1.0 - d / radius
	if state == S.COMBAT:
		if source == Game.player and not target_visible:
			last_known = pos
		return
	stimulus = pos
	if radius > 20.0 * float(_diff.hearing):
		# Gunfire or a breach: go investigate immediately, high suspicion.
		awareness = maxf(awareness, 0.85)
		last_known = pos
		_set_state(S.INVESTIGATE)
	else:
		awareness = minf(awareness + 0.5 * loud + 0.1, 0.95)
		if state == S.PATROL:
			_set_state(S.SUSPICIOUS)
		elif state == S.SUSPICIOUS and awareness > 0.6:
			last_known = pos
			_set_state(S.INVESTIGATE)


func alert_to(pos: Vector3) -> void:
	# Called by the director when a squadmate spots the player.
	if state == S.DEAD or state == S.COMBAT or is_dormant():
		return
	last_known = pos
	stimulus = pos
	awareness = maxf(awareness, 0.9)
	_set_state(S.SEARCH)
	_search_t = 28.0 * float(_diff.search)
	_go(pos, _run())


func _enter_combat() -> void:
	var first := state != S.COMBAT
	_set_state(S.COMBAT)
	if first and not _alerted_once:
		_alerted_once = true
		_voice("robot_alert", eye_pos(), 0.0, 8.0)
		director.alert(self, last_known)
	if first and anim:
		# Contact: the head and gun arm snap up.
		anim.impulse("head", Vector3(-4.0, 0, 0))
		anim.impulse("shoulder_R", Vector3(-5.0, 0, 0))
	set_role(director.assign_role(self))


func _set_state(s: int) -> void:
	if state == S.DEAD:
		return
	if s != S.COMBAT:
		_release_token()
		_cover = {}
		_cover_phase = ""
		director.release_cover(self)
	# A room-entry plan belongs to the state that made it. Kept across a
	# change, it left the unit facing its doorway for seconds.
	if not _entry.is_empty() and s != state and not (s in [S.COMBAT, S.SEARCH]):
		director.entry_done(_entry.door, self)
		_entry = {}
	if s != state:
		_react(state, s)
	if s == S.SUSPICIOUS:
		_has_move = false
		_wait = 2.5
	if s == S.INVESTIGATE:
		_go(last_known if last_known != Vector3.ZERO else stimulus, _run() * 0.75)
		_search_t = 9.0
	state = s


## What a change of state looks and sounds like, so the player can read it:
## a short servo query when something catches its attention, a hydraulic
## sigh when it gives up and goes back to its round.
func _react(from: int, to: int) -> void:
	if anim == null or not is_inside_tree() or is_dormant():
		return
	var head: Vector3 = bones.head.global_position
	match to:
		S.SUSPICIOUS:
			_voice("robot_servo_short" if ResourceLoader.exists("res://assets/audio/robot_servo_short_0.wav") else "robot_servo", head, -4.0, 5.0)
			anim.impulse("head", Vector3(3.0, 0, 0))
		S.INVESTIGATE:
			if from in [S.PATROL, S.SUSPICIOUS]:
				_voice("robot_servo", head, -3.0, 6.0)
				anim.impulse("torso", Vector3(2.0, 0, 0))
		S.SEARCH:
			if from == S.COMBAT:
				_voice("robot_hydraulic", head, -6.0, 6.0)
		S.PATROL:
			if from in [S.SEARCH, S.INVESTIGATE]:
				_voice("robot_hydraulic_hiss" if ResourceLoader.exists("res://assets/audio/robot_hydraulic_hiss_0.wav") else "robot_hydraulic", head, -8.0, 5.0)


# ------------------------------------------------------------------ suppression / squad hooks
## Near misses and hits pin the unit: it breaks for cover, delays or cancels a
## charge, aims worse, and learns roughly where the fire came from even when
## the shot was suppressed.
func suppress(from: Vector3, amount: float) -> void:
	if state == S.DEAD:
		return
	var before := suppression
	suppression = minf(1.0, suppression + amount * float(profile.pinned))
	var guess := from + Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5))
	if state != S.COMBAT:
		last_known = guess
		stimulus = guess
		awareness = maxf(awareness, 0.95)
		if state in [S.PATROL, S.SUSPICIOUS, S.SEARCH]:
			_set_state(S.INVESTIGATE)
	elif not target_visible:
		last_known = guess
	if suppression > 0.55:
		if _attack_t >= 0.0 and _attack_t < WINDUP * 0.5:
			_cancel_attack()
		if role != "cover" and role != "overwatch" and _rush_t < 0.0:
			set_role("cover")
			_cover = {}
		if before <= 0.55 and director and _diff.flank:
			director.on_suppressed(self)


func push(t: float) -> void:
	if state == S.COMBAT and limp < 0.5:
		_push_t = maxf(_push_t, t)


func set_push_target(pos: Vector3) -> void:
	_push_target = pos
	_go(pos, _run())


func visited_recently(pt: Vector3) -> bool:
	for v in _visited:
		if v[0].distance_to(pt) < 2.5 and _t - v[1] < 20.0:
			return true
	return false


# ------------------------------------------------------------------ damage
func take_damage(amount: float, zone: String, pos: Vector3, dir: Vector3, normal: Vector3, attacker: Node) -> Dictionary:
	if state == S.DEAD:
		return {"kill": false, "zone": zone}
	if dormant and attacker:
		wake(attacker.global_position)
	var mult: float = ZONE_MULT.get(zone, 1.0)
	var dmg := amount * mult
	hp -= dmg
	_recent_dmg += dmg
	var res := {"kill": false, "zone": zone, "weak": zone in ["head", "core"], "damage": dmg}
	if attacker:
		suppress(attacker.global_position, 0.22)
	if zone == "head":
		Game.stats.head_hits += 1
	if zone == "core":
		Game.stats.core_hits += 1
		# Audible warning when the capacitor is close to overloading.
		if not _cap_warned and hp < MAX_HP * 0.4 and hp > 0.0:
			_cap_warned = true
			Sfx.play_3d("robot_capacitor_whine", bones.core.global_position, 0.0, 0.0, 6.0)
	# A hit that hurts is heard: a metallic knock, louder on the weak points.
	if dmg > 20.0 and ResourceLoader.exists("res://assets/audio/robot_hit.wav"):
		_voice("robot_hit", pos, -7.0 if not res.weak else -3.0, 5.0)
	Fx.impact(pos, normal, "weak" if zone == "core" or (zone == "head" and not blinded) else "robot")
	# Visible component damage: plates come off as their zone takes punishment.
	_armor_damage(zone, dmg, dir)
	# Zone damage consequences
	if zone_hp.has(zone):
		zone_hp[zone] -= amount
		if zone_hp[zone] <= 0.0:
			_break_zone(zone, pos)
	# Flinch
	var local_dir := global_transform.basis.inverse() * dir
	_last_hit_local = local_dir
	anim.hit(zone, local_dir, dmg / 30.0)
	if zone == "core" or _recent_dmg > 45.0:
		_stagger(0.45 if zone == "core" else 0.3)
	# Being shot reveals the shooter's direction.
	if state != S.COMBAT and attacker:
		last_known = attacker.global_position
		awareness = 1.0
		_enter_combat()
	if hp <= 0.0:
		_die(dir, zone == "core")
		res.kill = true
		Game.stats.kills += 1
		if zone == "core":
			Game.stats.core_kills += 1
	return res


func _break_zone(zone: String, pos: Vector3) -> void:
	match zone:
		"head":
			if blinded:
				return
			blinded = true
			_pop_plate("head", Vector3(0, 0.3, -1).normalized(), "armor_head_1")
			for m in eye_mats:
				m.emission_energy_multiplier = 0.4
			eye_light.light_energy = 0.15
			Fx.mini_arcs(pos, 5, 0.4)
			Sfx.play_3d("robot_zap", pos, 0.0)
			Fx.smoke(pos)
		"arm_R":
			if arm_damaged:
				return
			arm_damaged = true
			Fx.mini_arcs(pos, 4, 0.35)
			Sfx.play_3d("robot_zap", pos, -2.0)
			_cancel_attack()                      # the charge is lost with the arm
			if anim:
				anim.impulse("shoulder_R", Vector3(9.0, 0, 4.0))
			Fx.smoke(pos)
		"leg_L", "leg_R":
			if limp < 0.5:
				limp = 1.0
				Sfx.play_3d("robot_zap", pos, -2.0)
				Fx.mini_arcs(pos, 3, 0.3)
				_stagger(0.55)                        # the leg gives: it stumbles
				if role in ["flanker", "pusher", "assault"] and _rush_t < 0.0:
					set_role("cover")                 # a unit that cannot run stops trying to


func _stagger(dur: float) -> void:
	if state == S.DEAD:
		return
	if _stagger_t <= 0.0 and anim:
		anim.stagger(_last_hit_local)
		Sfx.play_3d("robot_stagger", bones.torso.global_position, -2.0, 0.08, 5.0)
		velocity += global_transform.basis * (_last_hit_local * Vector3(1, 0, 1)).normalized() * 1.4
	_cancel_attack()
	_stagger_t = maxf(_stagger_t, dur)


func explosion_damage(amount: float, from: Vector3) -> void:
	if state == S.DEAD:
		return
	hp -= amount
	_stagger(0.6)
	if hp <= 0.0:
		_die((global_position - from).normalized(), false)
		Game.stats.kills += 1


func _die(dir: Vector3, overload: bool) -> void:
	_cancel_attack()
	_release_token()
	director.release_cover(self)
	state = S.DEAD
	director.on_bot_died(self)
	_death_t = 0.0
	var local := global_transform.basis.inverse() * dir
	_death_dir = 1.0 if local.z < 0.0 else -1.0  # fall away from the shot
	anim.start_death(local, overload)
	collision_layer = 0
	collision_mask = 1
	for a in hitboxes:
		a.collision_layer = 0
	# The optics do not cut out: they stutter and fade (see _animate_death).
	eye_light.visible = false
	if hum:
		hum.stop()
	_voice("robot_death", global_position + Vector3.UP, 2.0, 8.0)
	_rush_t = -1.0
	_settled_t = 0.0
	for i in (6 if overload else 3):
		var zones := ["core", "torso"] if overload else ["torso", "arm_R", "arm_L", "head", "leg_L", "leg_R"]
		_pop_plate(zones[randi() % zones.size()], dir + Vector3(randf_range(-0.6, 0.6), 0.8, randf_range(-0.6, 0.6)))
	var core_pos: Vector3 = bones.core.global_position
	if overload:
		# Capacitor overload: an electrical burst that hurts everything nearby.
		Fx.overload(core_pos)
		Sfx.play_3d("tesla_shot", core_pos, 4.0, 0.0, 10.0)
		for b in get_tree().get_nodes_in_group("teslabot"):
			if b != self and b.global_position.distance_to(core_pos) < 4.5:
				var f: float = 1.0 - b.global_position.distance_to(core_pos) / 4.5
				b.explosion_damage(120.0 * f + 30.0, core_pos)
		var p: Player = Game.player
		if p and p.global_position.distance_to(core_pos) < 3.5:
			p.take_damage(35.0 * (1.0 - p.global_position.distance_to(core_pos) / 3.5) + 5.0, core_pos)
		Game.emit_noise(core_pos, 30.0, self)
		Fx.shockwave(core_pos, 4.5, 0.35)
	else:
		Fx.mini_arcs(core_pos, 4, 0.5)
		Fx.smoke(core_pos)
	if core_mat:
		core_mat.emission_energy_multiplier = 0.6


# ------------------------------------------------------------------ attack
func _request_token() -> bool:
	if _has_token:
		return true
	_has_token = director.request_attack_token(self)
	return _has_token


func _release_token() -> void:
	if _has_token and director:
		director.release_attack_token(self)
	_has_token = false


## With nobody else to see to, a unit shoots the infected it can see.
func _feud(dt: float) -> void:
	_foe_t -= dt
	if _foe_t > 0.0:
		return
	_foe_t = 0.3
	if _attack_t >= 0.0 or _attack_cd > 0.0:
		return
	var best := FOE_CLOSE if target_visible else (FOE_SIGHT if Game.is_lit(global_position) else FOE_SIGHT_DARK)
	var foe: Node3D = null
	for b in get_tree().get_nodes_in_group("infected"):
		if not b.is_up():
			continue
		var to: Vector3 = b.global_position - global_position
		var d := to.length()
		to.y = 0.0
		if d < best and (d < 4.0 or head_forward().angle_to(to.normalized()) < deg_to_rad(100)) and _los(eye_pos(), b.eye_pos()):
			best = d
			foe = b
	if foe:
		_start_attack(foe)


## What the charge is aimed at.
func _mark() -> Vector3:
	return _at.eye_pos() + Vector3.DOWN * 0.35 if is_instance_valid(_at) else Game.player.get_chest_point()


func _start_attack(foe: Node3D = null) -> void:
	_at = foe
	_attack_t = 0.0
	_committed = false
	# The charge is the warning: its pitch says how long this unit takes.
	Sfx.play_3d("tesla_charge", bones.muzzle.global_position, -2.0, 0.03, 5.0, clampf(WINDUP / _windup(), 0.75, 1.3))
	_aim_point = _mark()


func _cancel_attack() -> void:
	if _attack_t >= 0.0:
		_attack_t = -1.0
		_attack_cd = randf_range(0.6, 1.0)
		_committed = false
		charge_light.light_energy = 0.0
		charge_light.light_color = Color(0.5, 0.75, 1.0)
		if tip_mat:
			tip_mat.emission_energy_multiplier = 2.0
		_release_token()


func _update_attack(dt: float) -> void:
	var windup := _windup()
	_attack_t += dt
	var k := clampf(_attack_t / windup, 0.0, 1.0)
	charge_light.light_energy = k * k * 4.0
	charge_light.omni_range = 4.0 + k * 2.0
	if tip_mat:
		tip_mat.emission_energy_multiplier = 2.0 + k * 14.0
	if randf() < dt * 14.0:
		Fx.arc(bones.muzzle.global_position, bones.muzzle.global_position + Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), randf_range(-0.3, 0.3)), 0.01, 0.05, 0, false)
	# Tracking lags behind the target: strafing during the windup can dodge.
	# For the last part of the charge the unit is committed: the aim stays
	# where it was, the light turns white and the capacitor clicks. A player
	# who moves on that cue is missed.
	if k < 1.0 - float(_diff.commit):
		var track: float = float(_diff.track) if not blinded else 2.0
		_aim_point = _aim_point.lerp(_mark(), 1.0 - exp(-track * dt))
	elif not _committed:
		_committed = true
		charge_light.light_color = Color(0.95, 0.97, 1.0)
		charge_light.light_energy = 6.0
		_voice("robot_servo_short" if ResourceLoader.exists("res://assets/audio/robot_servo_short_0.wav") else "robot_servo", bones.muzzle.global_position, 0.0, 6.0)
	if _attack_t >= windup:
		_fire_arc()
		_attack_t = -1.0
		_committed = false
		charge_light.light_energy = 0.0
		charge_light.light_color = Color(0.5, 0.75, 1.0)
		charge_light.omni_range = 4.0
		if tip_mat:
			tip_mat.emission_energy_multiplier = 2.0
		_attack_cd = randf_range(0.85, 1.45) * (1.25 if arm_damaged else 1.0) * float(_diff.cooldown) * float(profile.cooldown)
		_relocate = bool(profile.relocate)
		_release_token()


func _fire_arc() -> void:
	var p: Player = Game.player
	var from: Vector3 = bones.muzzle.global_position
	var d := from.distance_to(_aim_point)
	var err := 0.05 + d * 0.012
	if arm_damaged: err += 0.25
	if blinded: err += 0.45
	err += suppression * 0.35
	var moving: Vector3 = _at.velocity if is_instance_valid(_at) else p.velocity
	var lat := Vector2(moving.x, moving.z).length()
	err += lat * 0.05
	err *= float(_diff.err) * float(profile.err)
	var off := Vector3(randf_range(-1, 1), randf_range(-0.6, 0.8), randf_range(-1, 1)).normalized() * randf() * err
	var target := _aim_point + off
	var dir := (target - from).normalized()
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 60.0, 1 | (1 << 1) | (1 << 2))
	q.exclude = [get_rid()]
	var hit = director.space().intersect_ray(q)
	var end := from + dir * 60.0
	if hit:
		end = hit.position
		var c: Object = hit.collider
		if c == p:
			p.take_damage(float(_diff.arc_damage) * randf_range(0.9, 1.1), from)
		elif c.has_method("take_hit"):
			c.take_hit(ARC_DAMAGE, hit.position, dir, hit.normal)
		elif c is Teslabot:
			c.explosion_damage(10.0, from)
		elif director.feud and c.has_method("struck_by_arc"):
			c.struck_by_arc(self, hit.position, dir)
		else:
			Fx.impact(hit.position, hit.normal, "metal")
			Fx.decal(hit.position, hit.normal, 0.35, true)
	Fx.arc(from, end, 0.03, 0.16, 3, true)
	Sfx.play_3d("tesla_shot", from, 1.0, 0.06, 9.0)
	Game.emit_noise(from, 18.0, self)
	anim.impulse("shoulder_R", Vector3(6.0, 0, 0))
	anim.impulse("torso", Vector3(-1.5, 0, 0))


# ------------------------------------------------------------------ movement
func _go(pos: Vector3, speed: float) -> void:
	if leash > 0.0:
		var off := pos - post
		off.y = 0.0
		if off.length() > leash:
			pos = director.snap(post + off.normalized() * leash)
	_move_target = pos
	_move_speed = speed
	_has_move = true
	agent.target_position = pos


func _stop() -> void:
	_has_move = false


func _physics_process(dt: float) -> void:
	_t += dt
	if state == S.DEAD:
		_animate_death(dt)
		return
	if director == null:
		return
	if is_dormant():
		# A unit asleep in its bay does nothing: it is looked at eight times a
		# second until it starts to wake.
		if dormant and not _waking and dormant_k >= 1.0 and is_on_floor():
			_dorm_n += 1
			if _dorm_n % 15 != 0:
				return
			dt *= 15.0
		_update_dormant(dt)
		return
	# AI LOD: units far from the player and not fighting tick at 40 Hz
	# (dt accumulated; movement scaled below so speeds are unchanged).
	_far_t -= dt
	if _far_t <= 0.0:
		_far_t = 0.5
		var pl: Node3D = Game.player
		_far = pl != null and pl.global_position.distance_to(global_position) > 22.0
		if _far:
			for dd in director.doors:
				if Vector2(dd.center.x - global_position.x, dd.center.z - global_position.z).length() < 3.5:
					_far = false   # full rate while negotiating a doorway
					break
	_tick_n += 1
	_ai_every = 3 if (_far and state in [S.PATROL, S.SUSPICIOUS] and _stagger_t <= 0.0 and _attack_t < 0.0) else 1
	if _tick_n % _ai_every != 0:
		_skip_dt += dt
		return
	dt += _skip_dt
	_skip_dt = 0.0
	_recent_dmg = maxf(0.0, _recent_dmg - 60.0 * dt)
	suppression = maxf(0.0, suppression - 0.3 * dt)
	_push_t = maxf(0.0, _push_t - dt)
	_attack_cd -= dt
	_door_cd -= dt
	_sense_t -= dt
	var _p0 := Time.get_ticks_usec()
	if _sense_t <= 0.0 and not debug_drive:
		_sense(0.15)
		_sense_t = 0.15
	var _p1 := Time.get_ticks_usec()
	if _stagger_t > 0.0:
		_stagger_t -= dt
		velocity.x = move_toward(velocity.x, 0, dt * 12)
		velocity.z = move_toward(velocity.z, 0, dt * 12)
	else:
		_think_t -= dt
		if _think_t <= 0.0 and not debug_drive:
			var _t0 := Time.get_ticks_usec()
			_think()
			var _us := Time.get_ticks_usec() - _t0
			Fx.events["think_us"] = Fx.events.get("think_us", 0) + _us
			_think_t = 0.35
		if director.feud and not debug_drive:
			_feud(dt)
		if _attack_t >= 0.0:
			_update_attack(dt)
		_steer(dt)
	var _p2 := Time.get_ticks_usec()
	if not is_on_floor():
		velocity.y -= 12.0 * dt
	else:
		velocity.y = -0.5
	# Units holding still on the floor (aiming, scanning, posted) skip the
	# collision sweep; it is the largest per-unit cost.
	if is_on_floor() and Vector2(velocity.x, velocity.z).length() < 0.03:
		_idle_ticks += 1
	else:
		_idle_ticks = 0
	if _idle_ticks < 3 or _idle_ticks % 8 == 0:
		if _ai_every > 1:
			# move_and_slide integrates over one physics tick; cover the skipped ones
			var v := velocity
			velocity *= float(_ai_every)
			move_and_slide()
			velocity = v if not is_on_floor() else Vector3(velocity.x / _ai_every, v.y, velocity.z / _ai_every)
		else:
			move_and_slide()
	var _p3 := Time.get_ticks_usec()
	var _p4 := Time.get_ticks_usec()
	_damage_fx(dt)
	if Game.autotest:
		var ev: Dictionary = Fx.events
		ev["prof_sense"] = ev.get("prof_sense", 0) + (_p1 - _p0)
		ev["prof_think_steer"] = ev.get("prof_think_steer", 0) + (_p2 - _p1)
		ev["prof_move"] = ev.get("prof_move", 0) + (_p3 - _p2)
		ev["prof_fx"] = ev.get("prof_fx", 0) + (Time.get_ticks_usec() - _p4)


## Animation runs once per rendered frame (not per 120 Hz physics tick),
## thinned out with distance and when off-screen; dt is accumulated so the
## gait and springs stay correct.
func _process(delta: float) -> void:
	if state == S.DEAD or director == null or is_dormant():
		return
	_anim_acc += delta
	_lod_t -= delta
	if _lod_t <= 0.0:
		_lod_t = 0.25 + randf() * 0.05
		_anim_interval = _anim_lod()
	if _anim_acc >= _anim_interval or _attack_t >= 0.0 or _stagger_t > 0.0:
		var t0 := Time.get_ticks_usec()
		_animate(_anim_acc)
		_anim_acc = 0.0
		if Game.autotest:
			Fx.events["prof_anim"] = Fx.events.get("prof_anim", 0) + (Time.get_ticks_usec() - t0)


func _anim_lod() -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 1.0 / 120.0
	var d := cam.global_position.distance_to(global_position)
	if not cam.is_position_in_frustum(global_position + Vector3.UP * 1.2):
		return 1.0 / 30.0 if d < 10.0 else 1.0 / 15.0
	if d > 24.0:
		return 1.0 / 30.0
	if d > 10.0:
		return 1.0 / 60.0
	return 1.0 / 120.0   # never more often than the old per-tick rate


func _think() -> void:
	var p: Player = Game.player
	match state:
		S.PATROL:
			if patrol_points.is_empty():
				if leash > 0.0 and Vector2(global_position.x - post.x, global_position.z - post.z).length() > 0.9:
					if not _has_move or agent.is_navigation_finished():
						_go(post, WALK)
				else:
					_stop()
				return
			if not _has_move or agent.is_navigation_finished():
				if _wait > 0.0:
					_wait -= 0.35
					_stop()
				else:
					# A round is not a clock: now and then a unit turns back the way
					# it came, or lingers.
					if not Game.autotest and patrol_points.size() > 2 and randf() < 0.18:
						_patrol_dir = -_patrol_dir
					_patrol_i = posmod(_patrol_i + _patrol_dir, patrol_points.size())
					_go(patrol_points[_patrol_i], _walk())
					_wait = randf_range(1.5, 3.5) if (Game.autotest or randf() < 0.75) else randf_range(4.0, 7.0)
		S.SUSPICIOUS:
			_stop()
			_wait -= 0.35
			if awareness > 0.65:
				last_known = stimulus
				_set_state(S.INVESTIGATE)
			elif _wait <= 0.0 and awareness < 0.3:
				_set_state(S.PATROL)
		S.INVESTIGATE:
			_search_t -= 0.35
			if agent.is_navigation_finished() or _search_t < 0.0:
				_set_state(S.SEARCH)
				_search_t = 8.0
		S.SEARCH:
			_search_t -= 0.35
			if _search_t <= 0.0 and director.since_seen() > 25.0:
				awareness = 0.3
				_set_state(S.PATROL)
			elif _try_entry(last_known):
				pass
			elif not _has_move or agent.is_navigation_finished():
				# Pause and scan at each point, then move to the next distinct one.
				_scan_t -= 0.35
				if _scan_t <= 0.0:
					_visited.append([global_position, _t])
					if _visited.size() > 12:
						_visited.pop_front()
					_go(director.search_point(self), WALK * 1.6)
					_scan_t = randf_range(1.0, 2.0)
				else:
					_stop()
		S.COMBAT:
			_think_combat(p)


func _think_combat(p: Player) -> void:
	if p == null or not p.alive:
		_set_state(S.SEARCH)
		return
	var since := _t - last_seen_t
	if target_visible:
		last_known = p.global_position
	# A flanker is out of sight of the target on purpose. While the squad still
	# has contact it keeps its job; it used to give up after four seconds of
	# not seeing the target itself, usually half way round.
	var hold_limit := (8.0 if role in ["overwatch", "pusher"] else 4.0) * float(_diff.hold)
	if role == "flanker" or _rush_t >= 0.0:
		since = minf(since, director.since_seen())
		hold_limit = maxf(hold_limit, 10.0)
	if since > hold_limit:
		# Lost contact: search where the target was last known.
		_set_state(S.SEARCH)
		_search_t = 14.0 * float(_diff.search)
		_go(director.shared_last_known(last_known), _run() * 0.8)
		return
	var d := global_position.distance_to(p.global_position)
	if _think_rush(p, d):
		return
	# Hurt past its nerve, a unit breaks off for cover, once.
	if not _fell_back and float(profile.nerve) > 0.0 and hp < MAX_HP * float(profile.nerve):
		_fell_back = true
		set_role("cover")
		_cover = {}
	# Attack decision (suppressed units hold fire unless the target is close)
	var pinned := suppression > 0.7 and d > 6.0
	if target_visible and not pinned and _attack_t < 0.0 and _attack_cd <= 0.0 and d < 30.0:
		if _request_token():
			_start_attack()
			if d > 5.0 and _push_t <= 0.0:
				_stop()
			return
	if _attack_t >= 0.0:
		return
	# Room entry when the target is in an adjacent room and out of sight
	if not target_visible and _try_entry(director.shared_last_known(last_known)):
		return
	if not _entry.is_empty():
		director.entry_done(_entry.door, self)
		_entry = {}
	# Reload/opening push: close the distance hard.
	if _push_t > 0.0:
		_go(director.snap(p.global_position if target_visible else director.predicted_position()), _run())
		return
	# A skirmisher does not shoot twice from one place.
	if _relocate:
		_relocate = false
		var to_p := (p.global_position - global_position)
		to_p.y = 0.0
		var side := to_p.normalized().cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
		_go(director.snap(global_position + side * randf_range(3.0, 5.0) - to_p.normalized() * randf_range(-1.0, 1.5)), _run())
		return
	match role:
		"flanker":
			if agent.is_navigation_finished() and _has_move and not target_visible:
				# At the flank and still blind to the target: come in on it.
				_go(director.snap(director.predicted_position()), _run() * 0.85)
			elif not _has_move or randf() < 0.12:
				_go(director.flank_position(self, last_known), _run())
			if d < 6.0 and target_visible:
				_stop()
		"cover":
			_think_cover(p)
		"overwatch":
			# Hold the angle on the last known position; reposition only if blind to it.
			if not director._ray_clear(eye_pos(), last_known + Vector3.UP * 1.2):
				if not _has_move or agent.is_navigation_finished():
					var c: Dictionary = director.find_cover(self, last_known + Vector3.UP * 1.4)
					if not c.is_empty():
						_cover = c
						_go(c.peek, _run())
					else:
						_go(director.snap(last_known.lerp(global_position, 0.6)), WALK * 1.5)
			else:
				_stop()
		"pusher":
			if agent.is_navigation_finished() or not _has_move:
				# Arrived at the bearing: sweep into the predicted position.
				_go(director.predicted_position(), _run() * 0.8)
		_:
			# Assault: hold a preferred band; close in when the target hides.
			var pref: float = profile.band
			if not target_visible or d > 16.0:
				_go(director.snap(director.predicted_position()), _run())
			elif d < minf(4.5, pref * 0.6):
				var away := (global_position - p.global_position).normalized()
				_go(director.snap(global_position + away * 3.0 + away.cross(Vector3.UP) * randf_range(-2, 2)), WALK * 1.4)
			elif d > pref + 3.0 or randf() < 0.3:
				# Strafe across the target's line instead of standing in the open.
				var side := (p.global_position - global_position).normalized().cross(Vector3.UP) * randf_range(-3.5, 3.5)
				_go(director.snap(global_position + side + (p.global_position - global_position).normalized() * 1.5), WALK * 1.6)


## Overcharge rush: an aggressor that is nearly destroyed stops shooting,
## overcharges its capacitor and runs at the target. It announces it (the
## capacitor whine, a pulsing core, sparks) and it can be stopped: destroy it,
## take a leg, or keep away for a few seconds and the capacitor goes on its
## own. If it arrives, it is the same overload as a destroyed core.
func _think_rush(p: Player, d: float) -> bool:
	if _rush_t < 0.0:
		if _rush_checked or not profile.rush or not _diff.rush or hp > MAX_HP * 0.28 or limp > 0.5:
			return false
		_rush_checked = true
		if absi(hash(spawn_id + "rush")) % 100 >= 65:
			return false
		_rush_t = 0.0
		_cancel_attack()
		set_role("assault")
		Sfx.play_3d("robot_capacitor_whine", bones.core.global_position, 3.0, 0.0, 10.0)
		_voice("robot_alert", eye_pos(), 2.0, 9.0)
		if anim:
			anim.impulse("torso", Vector3(-5.0, 0, 0))
	_rush_t += 0.35
	_go(director.snap(p.global_position), _run() * 1.25)
	if limp > 0.5:
		_rush_t += 0.35               # a broken leg: the capacitor wins the race
	if d < 2.4 or _rush_t > 5.0:
		Game.stats.kills += 1
		_die((global_position - p.global_position).normalized(), true)
	return true


## Stack on the near side of a doorway into the target's room, wait for a
## partner (or briefly), open the door, then enter on crossing lines.
func _try_entry(target: Vector3) -> bool:
	var plan: Dictionary = director.plan_entry(self, target)
	if plan.is_empty():
		if not _entry.is_empty():
			director.entry_done(_entry.door, self)
			_entry = {}
		return false
	if _entry.is_empty() or _entry.door != plan.door:
		if not _entry.is_empty():
			director.entry_done(_entry.door, self)   # leave the stack at the other door
		_entry = plan
		_entry.phase = "moving"
		_go(plan.stack, _run() * 0.9)
		return true
	_entry.t = _entry.get("t", 0.0) + 0.35
	if (_entry.phase == "moving" and _entry.t > 6.0) or (_entry.phase == "entering" and _entry.t > 4.5):
		director.entry_done(_entry.door, self)
		_entry = {}
		_visited.append([global_position, _t])
		return false
	match _entry.phase:
		"moving":
			if agent.is_navigation_finished() or global_position.distance_to(_entry.stack) < 0.9:
				_entry.phase = "stacked"
				_stop()
		"stacked":
			_stop()
			if director.entry_go(_entry.door, self):
				var dn: Node = director.door_node(_entry.door)
				if dn and not dn.is_open():
					dn.bot_open(self)
				_entry.phase = "entering"
				_entry.t = 0.0
				_go(_entry.inside, _run())
		"entering":
			if agent.is_navigation_finished() or global_position.distance_to(_entry.inside) < 1.0:
				director.entry_done(_entry.door, self)
				_entry = {}
				_visited.append([global_position, _t])
				return false
	return true


func _think_cover(p: Player) -> void:
	if _cover.is_empty():
		_cover = director.find_cover(self, p.get_chest_point())
		if _cover.is_empty():
			set_role("assault")
			return
		_cover_phase = "hide"
		_go(_cover.pos, _run())
		return
	if _cover_phase == "hide":
		if agent.is_navigation_finished():
			_cover_t += 0.35
			if _cover_t > randf_range(0.8, 2.0) + suppression * 2.5 and _attack_cd <= 0.2 and suppression < 0.6:
				_cover_phase = "peek"
				_cover_t = 0.0
				_go(_cover.peek, WALK * 1.6)
	elif _cover_phase == "peek":
		_cover_t += 0.35
		if _cover_t > 3.0 or (_attack_t < 0.0 and _attack_cd > 0.8 and _cover_t > 1.0):
			_cover_phase = "hide"
			_cover_t = 0.0
			_go(_cover.pos, WALK * 1.6)
	# Re-evaluate if the cover no longer protects.
	if randf() < 0.08:
		director.release_cover(self)
		_cover = {}


## One step of the turn from `from` toward `to` (both unit length, horizontal).
## The turn is finished outright once less than a twelfth of a degree is left.
## Without that, a unit standing still keeps halving the remaining angle until
## the cross product of the two directions is a subnormal number, at which
## point Vector3.slerp() can no longer normalise its rotation axis and the
## engine reports "The axis ... must be normalized" on every physics tick from
## then on (about 12 s after the unit last turned, for a post that faces along
## a world axis).
static func turn_toward(from: Vector3, to: Vector3, weight: float) -> Vector3:
	var d := from.dot(to)
	if d <= -0.99 or d >= 0.999999:
		return to
	return from.slerp(to, weight).normalized()


func _steer(dt: float) -> void:
	var desired := Vector3.ZERO
	var spd := _move_speed * (1.0 - 0.45 * limp)
	if _attack_t >= 0.0:
		spd *= 0.35
	if _has_move and not agent.is_navigation_finished():
		var nxt := agent.get_next_path_position()
		var to := nxt - global_position
		to.y = 0
		if to.length() > 0.05:
			desired = to.normalized() * spd
		_try_open_doors(desired)
	# Separation from squadmates (recomputed every 3rd tick)
	_sep_n -= 1
	if _sep_n <= 0:
		_sep_n = 3
		_sep = Vector3.ZERO
		for b in director.bots:
			if b == self or b.state == S.DEAD:
				continue
			var off: Vector3 = global_position - b.global_position
			off.y = 0
			var l := off.length()
			if l < 1.4 and l > 0.01:
				_sep += off / l * (1.4 - l) * 2.0
	desired += _sep
	var hv := Vector3(velocity.x, 0, velocity.z)
	hv = hv.move_toward(desired, 9.0 * dt)
	velocity.x = hv.x
	velocity.z = hv.z
	# Facing: toward target in combat, else toward motion
	var face := _face_dir
	var p: Player = Game.player
	if _attack_t >= 0.0 and is_instance_valid(_at):
		face = _at.global_position - global_position
	elif state == S.COMBAT and p and (target_visible or _attack_t >= 0.0):
		face = (p.global_position - global_position)
	elif not _entry.is_empty() and _entry.phase == "stacked" and state in [S.COMBAT, S.SEARCH]:
		face = _entry.look - global_position
	elif state == S.COMBAT and role == "overwatch":
		face = last_known - global_position
	elif state == S.SUSPICIOUS or (state == S.SEARCH and not _has_move):
		face = stimulus - global_position
	elif hv.length() > 0.3:
		face = hv
	elif state == S.PATROL and post_face != Vector3.ZERO:
		# A posted unit watches its arc, and now and then looks somewhere else
		# for a few seconds: it cannot be timed like a turret.
		_glance_t -= dt
		if _glance_t <= 0.0:
			_glance_on = not _glance_on and not Game.autotest
			_glance_t = randf_range(2.0, 4.0) if _glance_on else randf_range(6.0, 14.0)
			_glance_yaw = randf_range(0.5, 1.1) * (1.0 if randf() < 0.5 else -1.0)
		face = post_face.rotated(Vector3.UP, _glance_yaw) if _glance_on else post_face
	if debug_face != Vector3.ZERO:
		face = debug_face
	face.y = 0
	if face.length() > 0.01:
		_face_dir = turn_toward(_face_dir, face.normalized(), 1.0 - exp(-4.0 * dt))
		look_at(global_position + _face_dir, Vector3.UP)
	# Stuck detection over 0.6 s windows (per-frame movement at 120 Hz is
	# ~1.4 cm when walking, so a per-frame threshold flagged every walker).
	if _has_move and desired.length() > 0.5 and _attack_t < 0.0:
		_stuck_t += dt
		if _stuck_t >= 0.6:
			var moved := global_position.distance_to(_last_pos)
			if moved < desired.length() * 0.6 * 0.25:
				_stuck_n += 1
				if _stuck_n >= 2:
					# Side-step, then resume the same destination.
					_stuck_n = 0
					var dest := _move_target
					var side := desired.normalized().cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
					global_position += side * 0.05
					agent.target_position = dest
			else:
				_stuck_n = 0
			_stuck_t = 0.0
			_last_pos = global_position
	else:
		_stuck_t = 0.0
		_stuck_n = 0
		_last_pos = global_position


func _try_open_doors(desired: Vector3) -> void:
	if _door_cd > 0.0 or desired.length() < 0.1:
		return
	_door_ray_n += 1
	if _door_ray_n % 4 != 0:
		return
	# Path-based: open a closed door the planned path runs through (an angled
	# approach along a wall never points the probe ray at the leaf).
	_door_scan_t -= get_physics_process_delta_time() * 4.0   # runs every 4th tick
	if _door_scan_t <= 0.0:
		_door_scan_t = 0.2
		var path := agent.get_current_navigation_path()
		var i0 := agent.get_current_navigation_path_index()
		for dd in director.doors:
			var d: Node = dd.node
			if d.locked:
				continue
			var c: Vector3 = dd.center
			if Vector2(c.x - global_position.x, c.z - global_position.z).length() > 2.6:
				continue
			var n: Vector3 = dd.normal
			var prev := global_position
			for k in range(i0, mini(i0 + 6, path.size())):
				# The segment must cross the door plane near the opening (a unit
				# that has already crossed leaves the door alone).
				var sa := (prev - c).dot(n)
				var sb := (path[k] - c).dot(n)
				if sa * sb < 0.0:
					var cross := prev.lerp(path[k], sa / (sa - sb))
					if Vector2(cross.x - c.x, cross.z - c.z).length() < 0.9:
						var was: float = d.target
						d.bot_open(self)
						if d.target != was:
							_door_cd = 1.5
							return
						break
				prev = path[k]
	var from := global_position + Vector3.UP * 1.0
	var q := PhysicsRayQueryParameters3D.create(from, from + desired.normalized() * 1.6, 1)
	q.exclude = [get_rid()]
	var hit = director.space().intersect_ray(q)
	if hit:
		var c: Node = hit.collider
		while c and not c.has_method("bot_open"):
			c = c.get_parent()
			if c is Window:
				c = null
		if c:
			c.bot_open(self)
			_door_cd = 1.5


# ------------------------------------------------------------------ animation
func _animate(dt: float) -> void:
	var spd := Vector3(velocity.x, 0, velocity.z).length()
	# Crouch behind cover while hiding (hitboxes follow the bones).
	var want_crouch := 1.0 if (state == S.COMBAT and role == "cover" and _cover_phase == "hide" and spd < 0.6) else 0.0
	_crouch_b = move_toward(_crouch_b, want_crouch, dt * 2.6)
	var c := _crouch_b * _crouch_b * (3.0 - 2.0 * _crouch_b)
	var aim_target := Vector3.ZERO
	var aiming := false
	var p: Player = Game.player
	if _attack_t >= 0.0 and is_instance_valid(_at):
		aiming = true
		aim_target = _aim_point
	elif p and state == S.COMBAT and (target_visible or _attack_t >= 0.0):
		aiming = true
		aim_target = _aim_point if _attack_t >= 0.0 else p.get_chest_point()
	elif state == S.COMBAT and role == "overwatch":
		aiming = true
		aim_target = last_known + Vector3.UP * 1.3
	_aim_blend = move_toward(_aim_blend, 1.0 if aiming or state == S.COMBAT else 0.0, dt * 3.0)
	var torso_yaw := 0.0
	var aim_pitch := 0.0
	if aiming:
		var local = global_transform.basis.inverse() * (aim_target - bones.torso.global_position)
		torso_yaw = atan2(-local.x, -local.z)
		aim_pitch = atan2(local.y + 0.3, Vector2(local.x, local.z).length())
	anim.update(dt, c, torso_yaw, aim_pitch, aiming, _attack_t >= 0.0, _stagger_t, limp)
	# Eye brightness follows awareness (readable alert state).
	if not blinded:
		var e := 5.0 + 10.0 * clampf(awareness, 0.0, 1.0)
		# The optics say what the unit is doing: its own colour on its round, a
		# slow amber pulse while it wonders, hard red in a fight, a quick
		# flicker while it searches.
		var col := _eye_col
		if state == S.COMBAT:
			e = 16.0
			col = _eye_col.lerp(Color(1.0, 0.1, 0.03), 0.7)
		elif state == S.SUSPICIOUS:
			col = Color(1.0, 0.62, 0.08)
			e *= 0.7 + 0.5 * (0.5 + 0.5 * sin(_t * 5.0))
		elif state in [S.SEARCH, S.INVESTIGATE]:
			col = _eye_col.lerp(Color(1.0, 0.5, 0.06), 0.5)
			e *= 0.75 + 0.35 * (0.5 + 0.5 * sin(_t * 11.0))
		_eye_now = _eye_now.lerp(col, 1.0 - exp(-8.0 * dt))
		for m in eye_mats:
			m.emission_energy_multiplier = e
			m.emission = _eye_now
		eye_light.light_energy = 0.4 + clampf(awareness, 0.0, 1.0) * 0.9
	# An overcharging core pulses faster and faster, and throws sparks.
	if _rush_t >= 0.0 and core_mat:
		var beat := 6.0 + _rush_t * 5.0
		core_mat.emission_energy_multiplier = 8.0 + 14.0 * (0.5 + 0.5 * sin(_t * beat))
		core_mat.emission = Color(1.0, 0.75, 0.5)
		if randf() < dt * 9.0:
			Fx.mini_arcs(bones.core.global_position, 2, 0.5)
	# Quick servo whirs on snappy aim changes
	_servo_cd -= dt
	if _servo_cd <= 0.0 and absf(anim._sp.torso_yaw[1]) > 2.2:
		Sfx.play_3d("robot_servo_short" if ResourceLoader.exists("res://assets/audio/robot_servo_short_0.wav") else "robot_servo", bones.torso.global_position, -9.0, 0.12, 3.0)
		_servo_cd = 0.6


func _head_scan() -> float:
	if state == S.SUSPICIOUS:
		var ls := global_transform.basis.inverse() * (stimulus - global_position)
		return clampf(atan2(-ls.x, -ls.z), -0.9, 0.9)
	if state in [S.PATROL, S.SEARCH, S.INVESTIGATE]:
		return sin(_t * (0.6 if state == S.PATROL else 1.4)) * (0.5 if state == S.PATROL else 0.8)
	return 0.0


## Called by BotAnim at each foot contact.
func _footfall(side: String, run: float) -> void:
	var foot: Node3D = bones.get("ankle_" + side)
	var pos: Vector3 = foot.global_position if foot else global_position
	if Fx.footstep(self, Vector3(pos.x, global_position.y, pos.z), -global_transform.basis.z, side == "L", false, 1.35):
		Sfx.play_3d("step_snow", pos, -6.0, 0.08, 4.0)
	var heavy := run > 0.4 and ResourceLoader.exists("res://assets/audio/robot_step_heavy_0.wav")
	Sfx.play_3d("robot_step_heavy" if heavy else "robot_step", pos, -5.0 + run * 3.0, 0.08, 4.0)
	if run > 0.5 and randf() < 0.6:
		Fx.dust_puff(Vector3(pos.x, 0.03, pos.z))
	if randf() < 0.15:
		Sfx.play_3d("robot_hydraulic_hiss" if ResourceLoader.exists("res://assets/audio/robot_hydraulic_hiss_0.wav") else "robot_hydraulic", pos + Vector3.UP * 0.5, -14.0, 0.1, 3.0)


## Called by BotAnim when the falling body hits the floor.
func _ground_impact(n: int) -> void:
	var pos: Vector3 = bones.torso.global_position
	pos.y = 0.1
	Sfx.play_3d("robot_collapse" if ResourceLoader.exists("res://assets/audio/robot_collapse_0.wav") else "robot_step", pos, 3.0 - n * 4.0, 0.05, 8.0)
	Fx.dust_puff(pos, 1.6)
	Fx.smoke(pos)
	if n == 1:
		Fx.mini_arcs(bones.core.global_position, 3, 0.4)


func _bone_rot(n: String, r: Vector3) -> void:
	var b: Node3D = bones.get(n)
	if b == null:
		return
	var rest: Transform3D = _rest[n]
	b.transform = Transform3D(rest.basis * Basis.from_euler(r), b.position if n == "pelvis" else rest.origin)


func _animate_death(dt: float) -> void:
	_death_t += dt
	var t := _death_t
	anim.update_death(dt)
	# The optics stutter out over the first second.
	if t < 1.2:
		var k := maxf(0.0, 1.0 - t / 1.0)
		var flick := 1.0 if fmod(t, 0.13) > 0.05 else 0.15
		for m in eye_mats:
			m.emission_energy_multiplier = 14.0 * k * k * flick
	# A wreck is moved only until it lies still, and after its last sparks it
	# stops simulating altogether (it used to slide and collide for ever).
	if _settled_t < 0.75:
		if not is_on_floor():
			velocity.y -= 12.0 * dt
		velocity.x = move_toward(velocity.x, 0, dt * 6)
		velocity.z = move_toward(velocity.z, 0, dt * 6)
		move_and_slide()
		_settled_t = _settled_t + dt if (t > 2.5 and is_on_floor() and velocity.length() < 0.6) else 0.0
		if _settled_t >= 0.75 and t < 9.0:
			Fx.smoke_column(bones.core.global_position)
	if t > 21.0:
		for m in eye_mats:
			m.emission_energy_multiplier = 0.0
		if core_mat:
			core_mat.emission_energy_multiplier = 0.0
		_asleep = true
		set_physics_process(false)
		set_process(false)
		return
	# Residual sparks from the wreck for a while
	if t < 20.0:
		_spark_t -= dt
		if _spark_t <= 0.0:
			_spark_t = randf_range(1.2, 3.5)
			var c: Vector3 = bones.core.global_position
			Fx.mini_arcs(c, 2, 0.3)
			Sfx.play_3d("robot_zap", c, -10.0, 0.2, 3.0)
	if core_mat:
		core_mat.emission_energy_multiplier = maxf(0.0, 0.6 - t * 0.05) * (0.5 + 0.5 * sin(t * 23.0))


func _damage_fx(dt: float) -> void:
	var frac := hp / MAX_HP
	_spark_t -= dt
	if _spark_t > 0.0:
		return
	if frac < 0.5 or blinded or arm_damaged or limp > 0.0:
		_spark_t = randf_range(0.4, 1.4) * (0.5 + frac)
		var where: Vector3 = bones.torso.global_position + Vector3(0, 0.4, 0)
		if blinded and randf() < 0.5:
			where = bones.head.global_position + Vector3(0, 0.1, 0)
		elif arm_damaged and randf() < 0.5:
			where = bones.elbow_R.global_position
		elif limp > 0.0 and randf() < 0.5:
			where = bones.knee_L.global_position
		Fx.mini_arcs(where, 2, 0.25)
		if randf() < 0.4:
			Sfx.play_3d("robot_zap", where, -12.0, 0.2, 3.0)
		if frac < 0.35 and randf() < 0.4:
			Fx.smoke(where)
		if blinded:
			for m in eye_mats:
				m.emission_energy_multiplier = randf_range(0.0, 2.0)
	else:
		_spark_t = 0.5



# ------------------------------------------------------------------ armour plates
## armor_<zone>_<n> nodes from the M2 model; each zone sheds plates in order
## as accumulated damage crosses thresholds, revealing internal_* machinery.
const ARMOR_BUDGET := {"head": 60.0, "torso": 170.0, "core": 50.0, "arm_R": 80.0, "arm_L": 70.0, "leg_L": 85.0, "leg_R": 85.0}
var _armor := {}       # zone -> Array[Node3D] (remaining)
var _armor_n := {}     # zone -> initial count
var _armor_dmg := {}   # zone -> accumulated damage
const MAX_DEBRIS := 36
static var _debris: Array = []   # shared across all units


func _collect_armor() -> void:
	for n in model.find_children("armor_*", "Node3D", true, false):
		var parts: PackedStringArray = String(n.name).split("_")
		if parts.size() < 3:
			continue
		var zone := parts[1] if parts.size() == 3 else parts[1] + "_" + parts[2]
		if not _armor.has(zone):
			_armor[zone] = []
		# Only top-level armour pieces (not meshes nested inside another plate)
		if n.get_parent() and String(n.get_parent().name).begins_with("armor_"):
			continue
		_armor[zone].append(n)
	for z in _armor:
		_armor_n[z] = _armor[z].size()
		_armor_dmg[z] = 0.0


func _armor_damage(zone: String, dmg: float, dir: Vector3) -> void:
	var z := zone
	if z == "pelvis":
		z = "torso"
	if not _armor.has(z) or _armor[z].is_empty():
		return
	_armor_dmg[z] += dmg
	var n: int = _armor_n[z]
	var step: float = ARMOR_BUDGET.get(z, 80.0) / float(n + 1)
	var should_be_gone := int(_armor_dmg[z] / step)
	while n - _armor[z].size() < should_be_gone and not _armor[z].is_empty():
		_pop_plate(z, dir + Vector3(0, 0.5, 0))


func _pop_plate(zone: String, dir: Vector3, preferred := "") -> void:
	if not _armor.has(zone) or _armor[zone].is_empty():
		return
	var plate: Node3D = null
	for p in _armor[zone]:
		if preferred != "" and String(p.name).begins_with(preferred):
			plate = p
	if plate == null:
		plate = _armor[zone][randi() % _armor[zone].size()]
	_armor[zone].erase(plate)
	Fx._ev("armor_pop")
	if not is_instance_valid(plate) or not plate.is_visible_in_tree():
		return
	var xf := plate.global_transform
	var rb := RigidBody3D.new()
	rb.collision_layer = 0
	rb.collision_mask = 1
	rb.mass = 4.0
	var piece: Node3D = plate.duplicate()
	plate.visible = false
	# Debris budget: oldest pieces are removed first; debris casts no shadows.
	_debris.append(rb)
	while _debris.size() > MAX_DEBRIS:
		var old = _debris.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	for mi in piece.find_children("*", "MeshInstance3D", true, true) + ([piece] if piece is MeshInstance3D else []):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(rb)
	rb.global_transform = xf
	rb.add_child(piece)
	piece.transform = Transform3D.IDENTITY
	var aabb := AABB()
	var first := true
	for mi in piece.find_children("*", "MeshInstance3D", true, true) + ([piece] if piece is MeshInstance3D else []):
		var a: AABB = (mi as MeshInstance3D).get_aabb()
		if mi != piece:
			a = (mi as Node3D).transform * a
		aabb = a if first else aabb.merge(a)
		first = false
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = aabb.size.max(Vector3.ONE * 0.04)
	cs.shape = bs
	cs.position = aabb.get_center()
	rb.add_child(cs)
	var d := dir.normalized() if dir.length() > 0.01 else Vector3.UP
	rb.linear_velocity = velocity + d * randf_range(2.0, 4.0) + Vector3.UP * randf_range(1.0, 2.5)
	rb.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	Fx.mini_arcs(xf.origin, 2, 0.25)
	Sfx.play_3d("robot_armor_break" if ResourceLoader.exists("res://assets/audio/robot_armor_break_0.wav") else "impact_metal", xf.origin, 2.0, 0.1, 5.0)
	# Debris settles, then is cleaned up.
	var t := rb.create_tween()
	t.tween_interval(3.5)
	t.tween_callback(func(): if is_instance_valid(rb): rb.freeze = true)
	t.tween_interval(24.0)
	t.tween_callback(rb.queue_free)
