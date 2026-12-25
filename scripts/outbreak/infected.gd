extends CharacterBody3D
## One of the infected (SILENT OUTBREAK). A body that hears: it knows what it
## has heard, seen or been told by a loud noise, and nothing else. No squad, no
## Director, no ranged attack.
##
##   SLEEP        lies still and looks dead; wakes to noise or to being hurt
##   RISE         getting up
##   WANDER       drifts about the room it is in
##   INVESTIGATE  walks to where a noise came from
##   SEARCH       has lost what it came for; looks around, then wanders there
##   CHASE        after the player; claws when it reaches them
##   FEUD         claws at a robot (only where the mission makes them enemies: Horde.feud)
##   DEAD
##
## What it hears is decided in one place, for all of them: Horde
## (scripts/outbreak/horde.gd). The hit contract is the one the weapons know: hit
## areas on physics layer 4 with the metas "bot" and "zone", and take_damage().
## Difficulty changes senses, speed and damage, never health.

enum S { SLEEP, RISE, WANDER, INVESTIGATE, SEARCH, CHASE, DEAD, FEUD }

const Anim := preload("res://scripts/outbreak/infected_anim.gd")
const MODEL := "res://assets/models/infected.glb"
const MAX_HP := 100.0
## A shot to the head ends it with any weapon at any range in the facility.
const ZONE_MULT := {"head": 6.0, "torso": 1.0, "arm": 0.6, "leg": 0.7}

const SPEED_WANDER := 0.75
const SPEED_INVESTIGATE := 1.45
const SPEED_CHASE := 3.5            # the player walks at 4.3 and sprints at 6.6
const WANDER_RADIUS := 4.5
const SIGHT_LIT := 11.0
const SIGHT_DARK := 4.5
const SIGHT_TORCH := 15.0           # a player carrying a light is seen from here, lit room or not
const SIGHT_STEAM := 2.2
const SIGHT_COS := 0.3              # half angle of the view, about 72 degrees
const LOSE_AFTER := 5.0             # s without sight or sound before the chase is given up
const REACH := 1.55
const WINDUP := 0.55                # from the raised arms to the blow: time to step back
const ATTACK_LEN := 1.15
const DAMAGE := 20.0
const DOOR_CHASE := 1.4             # s of battering before a closed door gives
const DOOR_CALM := 2.4
const RISE_LEN := 1.7

var horde: Node                     # Horde; set before the node enters the tree
var spawn_id := ""
var state := S.WANDER
var hp := MAX_HP
var home := Vector3.ZERO
var awareness := 0.0                # 0..1 while it is noticing the player
var stimulus := Vector3.ZERO
var agent: NavigationAgent3D
var model: Node3D
var anim: Anim

var _joints := {}
var _areas: Array[Area3D] = []
var _face_dir := Vector3.FORWARD
var _target := Vector3.ZERO
var _speed := 0.0
var _has_move := false
var _pause_t := 0.0
var _sense_t := 0.0
var _path_t := 0.0
var _state_t := 0.0
var _since_seen := 100.0            # s since it last had the player's true position
var _know_t := 0.0                  # s left in which a loud noise has given the player away
var _rouse_t := -1.0                # >= 0: about to answer a loud noise
var _attack_t := -1.0
var _attack_cd := 0.0
var _struck := false
var _stun := 0.0
var _shove_cd := 0.0
var _push := Vector3.ZERO
var _voice_t := 0.0
var _pitch := 1.0
var _looks_left := 0
var _door_t := 0.0
var _door_work := 0.0
var _at_door := false
var _bang_t := 0.0
var _stuck_t := 0.0
var _recover_t := 0.0               # s left of stepping back onto the navigation mesh
var _recover_to := Vector3.ZERO
var _last_pos := Vector3.ZERO
var _sees_now := false
var _dead_t := 0.0
## Asleep so deeply that only a loud noise, a hurt or get_up() wakes it.
var deaf := false
const ROBOT_SIGHT := 6.0
const ROBOT_LOST := 14.0
const ROBOT_CLAW := 26.0            # of a unit's 300, before its armour
const ARC_HURT := 55.0
var _robot: Node3D = null
var _robot_t := 0.0


## `look`: 0..3, which of the night shift this was.
func setup(owner_horde: Node, id: String, asleep: bool, look: int) -> void:
	horde = owner_horde
	spawn_id = id
	state = S.SLEEP if asleep else S.WANDER
	_look = look


var _look := 0
var _skins: Array[MeshInstance3D] = []
var _wound_n := 0
var _breath: GPUParticles3D


func _ready() -> void:
	add_to_group("infected")
	collision_layer = 1 << 2
	collision_mask = 1 | (1 << 1) | (1 << 2)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	model = (load(MODEL) as PackedScene).instantiate()
	add_child(model)
	var skel := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	anim = Anim.new()
	_joints = anim.build_joints(model, skel)
	_dress()
	_hit_area("head", "head", Vector3(0, 0.135, -0.01), Vector3(0.18, 0.26, 0.23))
	_hit_area("torso", "torso", Vector3(0, 0.2, 0), Vector3(0.4, 0.5, 0.27))
	_hit_area("torso", "pelvis", Vector3(0, -0.02, 0), Vector3(0.33, 0.24, 0.24))
	for s in ["L", "R"]:
		_hit_area("arm", "shoulder_" + s, Vector3(0, -0.14, 0), Vector3(0.14, 0.34, 0.14))
		_hit_area("arm", "elbow_" + s, Vector3(0, -0.2, 0), Vector3(0.12, 0.42, 0.13))
		_hit_area("leg", "hip_" + s, Vector3(0, -0.2, 0), Vector3(0.18, 0.44, 0.2))
		_hit_area("leg", "knee_" + s, Vector3(0, -0.24, -0.02), Vector3(0.15, 0.5, 0.2))
	anim.setup(self, model)
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.6
	agent.target_desired_distance = 0.7
	agent.radius = 0.4
	agent.height = 1.8
	agent.path_max_distance = 3.0
	add_child(agent)
	_pitch = randf_range(0.86, 1.14)
	_voice_t = randf_range(2.0, 14.0)
	_sense_t = randf() * 0.12
	_pause_t = randf_range(0.5, 5.0)
	_last_pos = global_position
	if state == S.SLEEP:
		anim.lie_down(true)
	if _cold > 0.0:
		_make_breath()


## Put it somewhere, facing `face`. Called once it is in the tree.
func place(pos: Vector3, face: Vector3) -> void:
	global_position = pos
	home = pos
	_last_pos = pos
	face.y = 0.0
	if face.length() < 0.05:
		face = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	_face_dir = face.normalized()
	look_at(global_position + _face_dir, Vector3.UP)


## Sees nothing for a while.
func grace(secs: float) -> void:
	_sense_t = secs


func eye_pos() -> Vector3:
	var h: Node3D = _joints.head
	return h.global_position + Vector3.UP * 0.12 if h else global_position + Vector3.UP * 1.6


func room() -> String:
	return horde.room_of(global_position)


func is_dead() -> bool:
	return state == S.DEAD


# ------------------------------------------------------------------ body
static var _mats := {}

## What the night shift wore and looked like. Multipliers on the baked maps (linear).
const CLOTH := [Vector3(0.44, 0.54, 0.76), Vector3(0.72, 0.60, 0.42), Vector3(0.42, 0.53, 0.38), Vector3(0.54, 0.54, 0.56), Vector3(0.29, 0.31, 0.35)]
const HAIR := [Vector3(0.28, 0.20, 0.15), Vector3(0.12, 0.10, 0.09), Vector3(0.90, 0.66, 0.38), Vector3(0.75, 0.74, 0.72)]
const SKIN := [Vector3(1.0, 1.0, 1.0), Vector3(0.80, 0.71, 0.62), Vector3(1.05, 0.97, 0.88), Vector3(0.52, 0.40, 0.32)]
const VEST := [Vector3(1.7, 0.66, 0.12), Vector3(1.2, 1.55, 0.14)]
const HELMET := [Vector3(1.35, 1.0, 0.18), Vector3(1.45, 1.45, 1.4), Vector3(0.22, 0.42, 1.1)]
## Render layer 3: decals of the level (layer 1) do not land on them.
const LAYER := 1 << 2
const WOUNDS := ["wound_a", "wound_b", "wound_c"]


## One material for each part of the model, shared by all of them; what differs
## from one to the next is in the shader's instance parameters.
static func _material(part: String) -> Material:
	if _mats.has(part):
		return _mats[part]
	var m := ShaderMaterial.new()
	var set_name := "infected_body" if part in ["infected_body", "infected_vest", "infected_helmet"] else "infected_head"
	var dir := "res://assets/textures/%s/" % set_name
	if part == "infected_eye":
		m.shader = preload("res://scripts/outbreak/infected_eye.gdshader")
	else:
		m.shader = preload("res://scripts/outbreak/infected.gdshader")
		m.set_shader_parameter("arm_map", load(dir + "arm.jpg"))
		m.set_shader_parameter("normal_map", load(dir + "normal.jpg"))
		if part in ["infected_body", "infected_vest"]:
			m.set_shader_parameter("weave_map", load("res://assets/textures/denim_fabric_05/normal.jpg"))
			m.set_shader_parameter("weave", 0.55)
	m.set_shader_parameter("albedo_map", load(dir + "albedo.jpg"))
	if part != "infected_eye":
		m.set_shader_parameter("frost", _cold)
	_mats[part] = m
	return m


static var _cold := 0.0


## 0..1: how cold the place is. There is rime on them, and their breath shows.
## Set by the mission before anybody is added.
static func set_cold(v: float) -> void:
	_cold = v
	for part in _mats:
		if part != "infected_eye":
			_mats[part].set_shader_parameter("frost", v)


static var _breath_mesh: QuadMesh
static var _breath_mat: ParticleProcessMaterial


## The breath of one that is up, a few soft sprites from the mouth.
func _make_breath() -> void:
	if _breath_mesh == null:
		_breath_mesh = QuadMesh.new()
		_breath_mesh.size = Vector2(0.2, 0.2)
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
		m.albedo_color = Color(0.8, 0.88, 0.95, 0.16)
		m.roughness = 1.0
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		m.albedo_texture = t
		_breath_mesh.material = m
		_breath_mat = ParticleProcessMaterial.new()
		_breath_mat.direction = Vector3(0, 0.12, -1)
		_breath_mat.spread = 11.0
		_breath_mat.initial_velocity_min = 0.35
		_breath_mat.initial_velocity_max = 0.6
		_breath_mat.damping_min = 0.4
		_breath_mat.damping_max = 0.6
		_breath_mat.gravity = Vector3(0, 0.12, 0)
		_breath_mat.scale_min = 0.6
		_breath_mat.scale_max = 1.5
		var fade := Gradient.new()
		fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		fade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
		var ramp := GradientTexture1D.new()
		ramp.gradient = fade
		_breath_mat.color_ramp = ramp
	_breath = GPUParticles3D.new()
	_breath.amount = 7
	_breath.lifetime = 1.4
	_breath.explosiveness = 0.55       # in puffs, not in a stream
	_breath.speed_scale = randf_range(0.8, 1.2)
	_breath.process_material = _breath_mat
	_breath.draw_pass_1 = _breath_mesh
	_breath.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_breath.visibility_aabb = AABB(Vector3(-1, -0.6, -1.4), Vector3(2, 1.6, 2))
	_breath.visibility_range_end = 16.0
	(_joints["head"] as Node3D).add_child(_breath)
	_breath.position = Vector3(0, 0.06, -0.12)
	_breath.emitting = state != S.SLEEP      # one that lies still is taken for dead


## `_look` decides the vest and the helmet; the rest is drawn from its id, so that
## one that comes back with a checkpoint is the same person.
func _dress() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(spawn_id)
	var vest := _look in [1, 2]
	var helmet := _look in [1, 3]
	var face := rng.randi() % 2
	var tints := {"body": CLOTH[rng.randi() % CLOTH.size()], "vest": VEST[rng.randi() % VEST.size()], "helmet": HELMET[rng.randi() % HELMET.size()],
		"hair": HAIR[rng.randi() % HAIR.size()]}
	var skin: Vector3 = SKIN[rng.randi() % SKIN.size()]
	var stain := rng.randf_range(0.25, 1.0)          # how much of somebody else is on this one
	model.scale = Vector3.ONE * rng.randf_range(0.96, 1.04)
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name)
		if (nm == "vest" and not vest) or (nm == "helmet" and not helmet) or nm == "head%d" % (1 - face) or (nm == "hair" and (helmet or face == 1)):
			mi.free()
			continue
		mi.layers = LAYER
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			mi.set_surface_override_material(i, _material(src.resource_name if src else "infected_body"))
		if nm == "eyes":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		mi.set_instance_shader_parameter("tint", tints.get(nm, Vector3.ONE))
		mi.set_instance_shader_parameter("stain", stain)
		mi.set_instance_shader_parameter("skin", skin if nm in ["body", "head0", "head1"] else Vector3.ONE)
		if nm == "mouth":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 16.0
		_skins.append(mi)


## A wound where the body was struck, `dir` the way it went. It is written in the
## bind pose, through the joint whose hit area is nearest.
func _mark(pos: Vector3, dir: Vector3, radius: float) -> void:
	var best := INF
	var joint := "torso"
	for a in _areas:
		var cs := a.get_child(0) as CollisionShape3D
		var half: Vector3 = (cs.shape as BoxShape3D).size * 0.5
		var l := cs.global_transform.affine_inverse() * pos
		var d := l.distance_to(l.clamp(-half, half)) + l.length() * 0.1
		if d < best:
			best = d
			joint = String(a.get_parent().name)
	var to_bind: Transform3D = anim.bind_of(joint) * (_joints[joint] as Node3D).global_transform.affine_inverse()
	var p := to_bind * pos
	var v := (to_bind.basis * dir).normalized()
	var key: String = WOUNDS[_wound_n % WOUNDS.size()]
	_wound_n += 1
	for mi in _skins:
		mi.set_instance_shader_parameter(key, Vector4(p.x, p.y, p.z, radius))
		mi.set_instance_shader_parameter(key + "_dir", Vector4(v.x, v.y, v.z, 0.0))


func _hit_area(zone: String, joint: String, at: Vector3, size: Vector3) -> void:
	var a := Area3D.new()
	a.collision_layer = 1 << 3
	a.collision_mask = 0
	a.monitoring = false
	a.set_meta("bot", self)
	a.set_meta("zone", zone)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	a.add_child(cs)
	cs.position = at
	(_joints[joint] as Node3D).add_child(a)
	_areas.append(a)


# ------------------------------------------------------------------ every tick
func _physics_process(dt: float) -> void:
	if state == S.DEAD:
		_dead_t += dt
		velocity = Vector3(0, velocity.y - 14.0 * dt, 0) if not is_on_floor() else Vector3.ZERO
		move_and_slide()
		anim.update(dt, 0.0, false, -1.0, 0.0)
		if _dead_t > 2.5 and is_on_floor():
			set_physics_process(false)
		return
	_state_t += dt
	_stun = maxf(0.0, _stun - dt)
	_shove_cd = maxf(0.0, _shove_cd - dt)
	_attack_cd = maxf(0.0, _attack_cd - dt)
	_know_t = maxf(0.0, _know_t - dt)
	_since_seen += dt
	if Game.is_active():
		_sense_t -= dt
		if _sense_t <= 0.0:
			_sense_t += 0.12
			_sense(0.12)
		if _rouse_t >= 0.0:
			_rouse_t -= dt
			if _rouse_t < 0.0:
				_answer()
	if state == S.SLEEP and _state_t > 1.5 and is_on_floor():
		return                     # settled: nothing moves until it wakes
	match state:
		S.SLEEP:
			_has_move = false
		S.RISE:
			_has_move = false
			if _state_t >= RISE_LEN:
				_enter(S.CHASE if _know_t > 0.0 else (S.FEUD if _robot_stands() else S.INVESTIGATE))
		S.WANDER:
			_wander(dt)
		S.INVESTIGATE:
			_investigate()
		S.SEARCH:
			_search(dt)
		S.CHASE:
			_chase(dt)
		S.FEUD:
			_feud(dt)
	_steer(dt)
	_speak(dt)
	var hv := Vector2(velocity.x, velocity.z).length()
	anim.update(dt, hv, state in [S.CHASE, S.FEUD], _attack_t, _stun)


func _enter(s: S) -> void:
	if state == S.DEAD:
		return
	var was := state
	state = s
	if was == S.FEUD:
		_attack_t = -1.0
	_state_t = 0.0
	_door_work = 0.0
	match s:
		S.RISE:
			anim.lie_down(false)
			if _breath:
				_breath.emitting = true
			Sfx.play_3d("infected_moan", eye_pos(), -4.0, 0.06, 5.0, _pitch)
		S.WANDER:
			home = horde.snap(global_position)
			_pause_t = randf_range(1.0, 4.0)
			_has_move = false
			awareness = 0.0
		S.INVESTIGATE:
			_go(stimulus, SPEED_INVESTIGATE)
		S.SEARCH:
			_looks_left = 3
			_pause_t = 1.2
			_has_move = false
		S.FEUD:
			_path_t = 0.0
			Sfx.play_3d("infected_alert", eye_pos(), -4.0, 0.05, 8.0, _pitch)
		S.CHASE:
			awareness = 1.0
			_path_t = 0.0
			if was != S.CHASE:
				Sfx.play_3d("infected_alert", eye_pos(), -2.0, 0.05, 8.0, _pitch)
				_voice_t = randf_range(2.0, 4.0)
				horde.on_cry(self)


# ------------------------------------------------------------------ senses
## How strongly it sees the player now: awareness gained per second, 0 = not at all.
func _sight() -> float:
	var p: Player = Game.player
	if p == null or not p.alive or state in [S.SLEEP, S.RISE]:
		return 0.0
	var eye := eye_pos()
	var to := p.get_chest_point() - eye
	var d := to.length()
	var reach := SIGHT_LIT if Game.is_lit(p.global_position) else SIGHT_DARK
	var hs := Vector2(p.velocity.x, p.velocity.z).length()
	if p.is_crouched():
		reach *= 0.65
	if hs < 0.4:
		reach *= 0.8
	elif hs > 5.0:
		reach *= 1.25
	if p.torch_on:
		reach = maxf(reach, SIGHT_TORCH)
	if state == S.CHASE:
		reach = maxf(reach * 1.5, 9.0)
	if Game.room_obscured(horde.room_of(p.global_position)) or Game.room_obscured(room()):
		reach = SIGHT_STEAM
	if d > reach:
		return 0.0
	var flat := Vector3(to.x, 0, to.z)
	if d > 0.9 and flat.length() > 0.05 and _face_dir.dot(flat.normalized()) < (SIGHT_COS if state != S.CHASE else -0.2):
		return 0.0
	var q := PhysicsRayQueryParameters3D.create(eye, p.get_aim_point(), 1)
	q.exclude = [get_rid()]
	if not horde.space().intersect_ray(q).is_empty():
		q.to = p.get_chest_point()
		if not horde.space().intersect_ray(q).is_empty():
			return 0.0
	return lerpf(4.5, 0.8, clampf(d / reach, 0.0, 1.0)) * horde.sense()


func _sense(dt: float) -> void:
	var gain := _sight()
	_sees_now = gain > 0.0
	if state == S.CHASE:
		if _sees_now:
			_since_seen = 0.0
		return
	if gain > 0.0:
		awareness = minf(1.0, awareness + gain * dt)
		stimulus = Game.player.global_position
		if awareness >= 1.0:
			_since_seen = 0.0
			_enter(S.CHASE)
		elif awareness > 0.45 and state == S.WANDER:
			_enter(S.INVESTIGATE)
	else:
		awareness = maxf(0.0, awareness - dt * 0.25)
	if horde.feud and state in [S.WANDER, S.INVESTIGATE, S.SEARCH]:
		_robot_t -= dt
		if _robot_t <= 0.0:
			_robot_t = 0.5
			_look_for_robot()


## A noise it can place, roughly. `clarity`: 1 = beside it, 0 = barely heard.
func hear(pos: Vector3, clarity: float) -> void:
	if state == S.DEAD or (deaf and state == S.SLEEP):
		return
	var err := lerpf(3.0, 0.4, clarity)
	var at: Vector3 = horde.snap(pos + Vector3(randf_range(-err, err), 0.0, randf_range(-err, err)))
	match state:
		S.CHASE:
			if not _sees_now and _know_t <= 0.0:
				_since_seen = minf(_since_seen, LOSE_AFTER * 0.4)
				_target = at
				_path_t = 0.25
				_go(at, _chase_speed())
		S.SLEEP:
			if clarity > 0.3:
				stimulus = at
				_enter(S.RISE)
		S.RISE:
			stimulus = at
		S.FEUD:
			pass                       # it has its hands full
		_:
			# Steps it is already walking toward do not restart the walk each time.
			var fresh := state != S.INVESTIGATE or stimulus.distance_to(at) > 1.5
			stimulus = at
			awareness = maxf(awareness, 0.3 * clarity)
			if fresh:
				_enter(S.INVESTIGATE)


## A loud noise in its room or the next one: it comes for whoever made it.
## For `secs` it knows where the player is; after that it has its senses.
func rouse(pos: Vector3, secs: float, delay: float) -> void:
	if state == S.DEAD:
		return
	stimulus = pos
	_know_t = maxf(_know_t, secs + delay)
	if state != S.CHASE and _rouse_t < 0.0:
		_rouse_t = delay


## One that was killed in an earlier chapter: a body, where it fell.
func lay_dead() -> void:
	state = S.DEAD
	hp = 0.0
	_has_move = false
	collision_layer = 0
	for a in _areas:
		a.collision_layer = 0
	anim.lie_down(true)
	anim.fall(Vector3.BACK, true)
	if _breath:
		_breath.emitting = false


## Nobody else's blood on this one: it fell ill, and lay down.
func wash() -> void:
	for mi in _skins:
		mi.set_instance_shader_parameter("stain", 0.0)


func facing() -> Vector3:
	return _face_dir


func look() -> int:
	return _look


## It gets up by itself, and has nothing in particular in mind.
func get_up() -> void:
	deaf = false
	if state == S.SLEEP:
		stimulus = global_position
		_enter(S.RISE)


func _answer() -> void:
	_rouse_t = -1.0
	_since_seen = 0.0
	if state == S.SLEEP:
		_enter(S.RISE)
	elif state != S.RISE:
		_enter(S.CHASE)


# ------------------------------------------------------------------ what it does
func _wander(dt: float) -> void:
	if _has_move:
		if agent.is_navigation_finished() or _at_door:
			_has_move = false
			_pause_t = randf_range(2.0, 8.0)
		return
	_pause_t -= dt
	if _pause_t > 0.0:
		return
	_pause_t = 1.5
	var a := randf() * TAU
	var to: Vector3 = horde.snap(home + Vector3(cos(a), 0, sin(a)) * randf_range(1.5, WANDER_RADIUS))
	# It keeps to its room and its floor.
	if absf(to.y - home.y) < 0.8 and horde.room_of(to) == horde.room_of(home):
		_go(to, SPEED_WANDER)


func _investigate() -> void:
	if agent.is_navigation_finished() or global_position.distance_to(stimulus) < 1.0 or _state_t > 25.0:
		_enter(S.SEARCH)


func _search(dt: float) -> void:
	if _has_move:
		if agent.is_navigation_finished():
			_has_move = false
			_pause_t = randf_range(1.0, 2.5)
		return
	_pause_t -= dt
	if _pause_t > 0.0:
		return
	_looks_left -= 1
	if _looks_left < 0:
		_enter(S.WANDER)
		return
	var a := randf() * TAU
	_go(horde.snap(stimulus + Vector3(cos(a), 0, sin(a)) * randf_range(1.0, 4.0)), SPEED_INVESTIGATE)
	_pause_t = 1.0


func _chase_speed() -> float:
	return SPEED_CHASE * horde.pace()


func _chase(dt: float) -> void:
	var p: Player = Game.player
	if p == null or not p.alive:
		_enter(S.WANDER)
		return
	var knows := _sees_now or _know_t > 0.0
	if knows:
		_target = p.global_position
		_since_seen = 0.0
	_path_t -= dt
	if knows and _path_t <= 0.0:
		_path_t = 0.25
		_go(_target, _chase_speed())
	var to := p.global_position - global_position
	var flat := Vector2(to.x, to.z).length()
	if _attack_t >= 0.0:
		_attack(dt, p, flat, to)
		return
	if _stun > 0.0:
		return
	if knows and flat < REACH and absf(to.y) < 1.4 and _attack_cd <= 0.0 and horde.may_attack(self) and _reaches(p):
		_attack_t = 0.0
		_struck = false
		Sfx.play_3d("infected_attack", eye_pos(), 0.0, 0.05, 6.0, _pitch)
		return
	if _since_seen > LOSE_AFTER:
		stimulus = _target
		_enter(S.SEARCH)


## No wall, closed door or grating between its shoulders and the player. The
## leaf of an open door does not count: within reach it gets an arm round its
## edge. (The navigation does not know leaves, so a player standing behind one
## would otherwise be out of reach for good, with the infected at arm's length.)
func _reaches(p: Player) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.25, p.get_chest_point(), 1)
	var skip: Array[RID] = [get_rid()]
	for i in 3:
		q.exclude = skip
		var hit: Dictionary = horde.space().intersect_ray(q)
		if hit.is_empty():
			return true
		var n: Node = hit.collider
		while n != null and not (n is Door):
			n = n.get_parent()
		if n == null or not (n as Door).is_open():
			return false
		skip.append(hit.rid)
	return false


func _attack(dt: float, p: Player, flat: float, to: Vector3) -> void:
	_attack_t += dt
	if not _struck and _attack_t >= WINDUP:
		_struck = true
		var dir := Vector3(to.x, 0, to.z).normalized()
		if flat < REACH + 0.25 and absf(to.y) < 1.4 and _face_dir.dot(dir) > 0.35 and _reaches(p):
			p.take_damage(DAMAGE * horde.bite(), global_position + Vector3.UP * 1.2)
			Sfx.play_3d("claw_hit", p.get_chest_point(), -4.0, 0.08, 4.0)
	if _attack_t >= ATTACK_LEN:
		_attack_t = -1.0
		_attack_cd = randf_range(0.35, 0.8)


## Clawing at the player (Horde.may_attack counts them).
func is_attacking() -> bool:
	return _attack_t >= 0.0 and state != S.FEUD


# ------------------------------------------------------------------ robots
func is_up() -> bool:
	return not (state in [S.SLEEP, S.DEAD])


func _robot_stands() -> bool:
	return is_instance_valid(_robot) and _robot.state != Teslabot.S.DEAD


func _look_for_robot() -> void:
	var best := ROBOT_SIGHT
	for b in get_tree().get_nodes_in_group("teslabot"):
		var d: float = b.global_position.distance_to(global_position)
		if d >= best or b.state == Teslabot.S.DEAD or b.is_dormant():
			continue
		var q := PhysicsRayQueryParameters3D.create(eye_pos(), b.eye_pos(), 1)
		q.exclude = [get_rid()]
		if horde.space().intersect_ray(q).is_empty():
			best = d
			_robot = b
	if best < ROBOT_SIGHT:
		_enter(S.FEUD)


func _feud(dt: float) -> void:
	var to: Vector3 = _robot.global_position - global_position if _robot_stands() else Vector3.INF
	if not _robot_stands() or to.length() > ROBOT_LOST:
		_robot = null
		stimulus = global_position
		_enter(S.SEARCH)
		return
	var flat := Vector2(to.x, to.z).length()
	if _attack_t >= 0.0:
		_attack_t += dt
		if not _struck and _attack_t >= WINDUP:
			_struck = true
			if flat < REACH + 0.35 and absf(to.y) < 1.4:
				var dir := Vector3(to.x, 0.0, to.z).normalized()
				var kills: int = Game.stats.kills
				_robot.take_damage(ROBOT_CLAW, "torso", _robot.global_position + Vector3.UP * 1.2 - dir * 0.25, dir, -dir, null)
				Game.stats.kills = kills          # not the player's work
				Sfx.play_3d("impact_metal", _robot.global_position + Vector3.UP * 1.2, -5.0, 0.12, 6.0, 0.8)
				horde.quarrels += 1
		if _attack_t >= ATTACK_LEN:
			_attack_t = -1.0
			_attack_cd = randf_range(0.35, 0.8)
		return
	_path_t -= dt
	if _path_t <= 0.0:
		_path_t = 0.3
		_go(_robot.global_position, _chase_speed())
	if _stun <= 0.0 and flat < REACH and absf(to.y) < 1.4 and _attack_cd <= 0.0:
		_attack_t = 0.0
		_struck = false
		Sfx.play_3d("infected_attack", eye_pos(), -2.0, 0.05, 6.0, _pitch)


## Hit by a robot's arc, whoever it was meant for.
func struck_by_arc(by: Node3D, pos: Vector3, dir: Vector3) -> void:
	if state == S.DEAD:
		return
	horde.quarrels += 1
	hp -= ARC_HURT
	_mark(pos, dir, 0.05)
	horde.blood(pos, -dir, 0.6)
	if hp <= 0.0:
		var kills: int = Game.stats.kills
		_die(dir, false)
		Game.stats.kills = kills                  # not the player's work
		return
	anim.jolt(global_transform.basis.inverse() * dir, 1.4)
	_stun = maxf(_stun, 0.4)
	_attack_t = -1.0
	Sfx.play_3d("infected_hurt", eye_pos(), -3.0, 0.06, 5.0, _pitch)
	_robot = by
	deaf = false
	if state == S.SLEEP:
		_enter(S.RISE)
	elif not (state in [S.RISE, S.CHASE, S.FEUD]):
		_enter(S.FEUD)


# ------------------------------------------------------------------ moving
func _go(pos: Vector3, speed: float) -> void:
	_target = pos
	_speed = speed
	_has_move = true
	agent.target_position = pos


func _steer(dt: float) -> void:
	var desired := Vector3.ZERO
	_at_door = false
	if _has_move and _stun <= 0.0 and state not in [S.SLEEP, S.RISE] and not agent.is_navigation_finished():
		var to := agent.get_next_path_position() - global_position
		to.y = 0.0
		if to.length() > 0.05:
			desired = to.normalized() * _speed * (0.25 if _attack_t >= 0.0 else 1.0)
		if _blocked_by_door(dt):
			_at_door = true
			desired = Vector3.ZERO
	# Pushed off the navigation mesh into the margin round a desk or a corner,
	# the straight line to the next point of the way runs into the obstacle:
	# back onto the mesh first (see the stuck check below).
	if _recover_t > 0.0 and desired != Vector3.ZERO:
		_recover_t -= dt
		var back := _recover_to - global_position
		back.y = 0.0
		if back.length() > 0.05:
			desired = back.normalized() * maxf(_speed, 1.5)
		else:
			_recover_t = 0.0
	# Nobody stands inside anybody else.
	if state not in [S.SLEEP, S.RISE]:
		desired += horde.separation(self)
	_push = _push.move_toward(Vector3.ZERO, 9.0 * dt)
	var hv := Vector3(velocity.x, 0, velocity.z).move_toward(desired + _push, (8.0 if _push == Vector3.ZERO else 40.0) * dt)
	velocity.x = hv.x
	velocity.z = hv.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - 14.0 * dt
	if hv.length() > 0.01 or not is_on_floor():
		move_and_slide()
		# Walked into the leaf of an open door (the navigation does not know
		# leaves): push it over to the far side, as the robots do.
		if desired.length() > 0.4:
			for i in get_slide_collision_count():
				var n: Node = get_slide_collision(i).get_collider()
				while n != null and not (n is Door):
					n = n.get_parent()
				if n != null and (n as Door).is_open():
					(n as Door).bot_open(self)
					break
	# Facing
	var face := Vector3.ZERO
	var p: Player = Game.player
	if state == S.FEUD and _robot_stands():
		face = _robot.global_position - global_position
	elif state == S.CHASE and p and (_sees_now or _attack_t >= 0.0):
		face = p.global_position - global_position
	elif state in [S.INVESTIGATE, S.WANDER] and awareness > 0.2 and _sees_now:
		face = stimulus - global_position
	elif desired.length() > 0.3:
		face = desired
	face.y = 0.0
	if face.length() > 0.05 and _stun <= 0.0 and state not in [S.SLEEP, S.RISE]:
		_face_dir = Teslabot.turn_toward(_face_dir, face.normalized(), 1.0 - exp(-(5.0 if state == S.CHASE else 2.6) * dt))
		look_at(global_position + _face_dir, Vector3.UP)
	# Caught on something: a step to the side, then on.
	if desired.length() > 0.4 and _attack_t < 0.0:
		_stuck_t += dt
		if _stuck_t >= 0.8:
			if global_position.distance_to(_last_pos) < desired.length() * 0.8 * 0.2:
				var on: Vector3 = horde.snap(global_position)
				if Vector2(on.x - global_position.x, on.z - global_position.z).length() > 0.1:
					_recover_to = on          # off the mesh: back onto it, then on
					_recover_t = 0.6
				else:
					_push = desired.normalized().cross(Vector3.UP) * (1.6 if randf() < 0.5 else -1.6)
				if state == S.WANDER:
					_has_move = false
			_stuck_t = 0.0
			_last_pos = global_position
	else:
		_stuck_t = 0.0
		_last_pos = global_position


## A closed door on the way: one that wanders turns back; one that has heard
## or seen something batters it until it gives. A locked door is not on any way
## (it blocks the navigation).
func _blocked_by_door(dt: float) -> bool:
	_door_t -= dt
	_bang_t -= dt
	if _door_t > 0.0:
		return _door_work > 0.0
	_door_t = 0.15
	var path := agent.get_current_navigation_path()
	var i0 := agent.get_current_navigation_path_index()
	for dd in horde.doors():
		var d: Door = dd.node
		var c: Vector3 = dd.center
		if d.locked or absf(c.y - global_position.y) > 1.5 or Vector2(c.x - global_position.x, c.z - global_position.z).length() > 1.5:
			continue
		var n: Vector3 = dd.normal
		var prev := global_position
		for k in range(i0, mini(i0 + 5, path.size())):
			var sa := (prev - c).dot(n)
			var sb := (path[k] - c).dot(n)
			if sa * sb < 0.0:
				var cross := prev.lerp(path[k], sa / (sa - sb))
				if Vector2(cross.x - c.x, cross.z - c.z).length() < 0.9:
					if d.is_open():
						d.bot_open(self)       # a leaf standing open toward it is pushed over
						_door_work = 0.0
						return false
					if state == S.WANDER:
						return true
					_door_work += 0.15
					if _bang_t <= 0.0:
						_bang_t = randf_range(0.45, 0.8)
						Sfx.play_3d("impact_metal", c + Vector3.UP * 1.2, -3.0, 0.12, 7.0, 0.7)
					if _door_work >= (DOOR_CHASE if state == S.CHASE else DOOR_CALM):
						_door_work = 0.0
						d.bot_open(self)
						return false
					return true
				break
			prev = path[k]
	_door_work = 0.0
	return false


func _speak(dt: float) -> void:
	if state in [S.SLEEP, S.RISE]:
		return
	_voice_t -= dt
	if _voice_t > 0.0:
		return
	var chasing := state == S.CHASE
	_voice_t = randf_range(2.5, 5.0) if chasing else randf_range(7.0, 18.0)
	var p: Player = Game.player
	if p and p.global_position.distance_to(global_position) < 30.0:
		if chasing and randf() < 0.5:
			Sfx.play_3d("infected_alert", eye_pos(), -5.0, 0.08, 7.0, _pitch)
		else:
			Sfx.play_3d("infected_moan", eye_pos(), -7.0 if not chasing else -3.0, 0.06, 5.0, _pitch)


## A foot touches the ground (called by the animation).
func on_step(left: bool, limp_left: bool) -> void:
	var p: Player = Game.player
	if p and p.global_position.distance_to(global_position) < 40.0:
		var out := _face_dir.cross(Vector3.UP) * (-0.12 if left else 0.12)
		if Fx.footstep(self, global_position + out, _face_dir, left, left == limp_left):
			Sfx.play_3d("step_snow", global_position, -10.0 if state == S.CHASE else -15.0, 0.12, 3.5)
	if p and p.global_position.distance_to(global_position) < 18.0:
		Sfx.play_3d("infected_step", global_position, -9.0 if state == S.CHASE else -14.0, 0.12, 3.5)


# ------------------------------------------------------------------ being hurt
## Can the knife end this one without a sound? Asleep; or unaware, from
## behind or the side.
func can_takedown(p: Node3D) -> bool:
	if state == S.SLEEP:
		return true
	if state in [S.DEAD, S.RISE, S.CHASE] or awareness > 0.75 or _rouse_t >= 0.0:
		return false
	var to := p.global_position - global_position
	to.y = 0.0
	return to.length() > 0.01 and _face_dir.dot(to.normalized()) < 0.25


## The knife. From behind it kills and nobody hears; from the front it is a
## wound and a struggle, and ends one that has been knocked off balance.
func knife_hit(p: Node3D, pos: Vector3, dir: Vector3) -> Dictionary:
	if state == S.DEAD:
		return {"kill": false, "zone": "torso"}
	if can_takedown(p):
		_mark(pos, dir, 0.034)
		horde.blood(pos, -dir, 0.7)
		Sfx.play_3d("knife_kill", pos, -6.0, 0.04, 4.0)
		Game.stats["takedowns"] = int(Game.stats.get("takedowns", 0)) + 1
		_die(dir, true)
		return {"kill": true, "zone": "torso", "weak": true, "damage": hp, "silent": true}
	Game.emit_noise(global_position, 5.0, p)
	Sfx.play_3d("knife_hit", pos, -5.0, 0.07, 5.0)
	if _stun > 0.0:
		_mark(pos, dir, 0.034)
		horde.blood(pos, -dir, 1.0)
		_die(dir, false)
		return {"kill": true, "zone": "torso", "weak": true, "damage": hp}
	return _wound(36.0, "torso", pos, dir, 0.35)


func take_damage(amount: float, zone: String, pos: Vector3, dir: Vector3, _normal: Vector3, _attacker: Node) -> Dictionary:
	if state == S.DEAD:
		return {"kill": false, "zone": zone}
	if zone == "head":
		Game.stats.head_hits += 1
	Sfx.play_3d("flesh_hit", pos, -4.0, 0.08, 5.0)
	return _wound(amount * float(ZONE_MULT.get(zone, 1.0)), zone, pos, dir, 0.3)


func _wound(dmg: float, zone: String, pos: Vector3, dir: Vector3, stagger: float) -> Dictionary:
	hp -= dmg
	_mark(pos, dir, 0.05 if zone == "head" else 0.042)
	horde.blood(pos, -dir, clampf(dmg / 40.0, 0.5, 1.4))
	var res := {"kill": hp <= 0.0, "zone": zone, "weak": zone == "head", "damage": dmg}
	if hp <= 0.0:
		_die(dir, false)
		return res
	anim.jolt(global_transform.basis.inverse() * dir, dmg / 34.0)
	_stun = maxf(_stun, stagger)
	_attack_t = -1.0
	_attack_cd = maxf(_attack_cd, 0.3)
	Sfx.play_3d("infected_hurt", eye_pos(), -3.0, 0.06, 5.0, _pitch)
	# Being hurt tells it where that came from.
	_know_t = maxf(_know_t, 4.0)
	stimulus = Game.player.global_position if Game.player else global_position
	if state == S.SLEEP:
		_enter(S.RISE)
	elif state not in [S.CHASE, S.RISE]:
		_enter(S.CHASE)
	return res


## The boot (the kick key), and a door kicked into its face. Buys a moment, and
## no more than one: it cannot be shoved again for a while.
func shove(dir: Vector3, secs := 1.3) -> bool:
	if state in [S.DEAD, S.SLEEP, S.RISE] or _shove_cd > 0.0:
		return false
	_shove_cd = 3.5
	_stun = secs
	_attack_t = -1.0
	dir.y = 0.0
	_push = dir.normalized() * 4.2
	anim.jolt(global_transform.basis.inverse() * dir, 1.6)
	_know_t = maxf(_know_t, 3.0)
	if state != S.CHASE:
		_enter(S.CHASE)
	Sfx.play_3d("infected_hurt", eye_pos(), -4.0, 0.08, 5.0, _pitch)
	return true


## The body reaching the floor; let down by hand after a knife from behind.
func _thud(silent: bool) -> void:
	var at := global_position
	get_tree().create_timer(0.5 if silent else 0.35, false).timeout.connect(func():
		Sfx.play_3d("body_lower" if silent else "body_fall", at + Vector3.UP * 0.2, -4.0 if silent else -6.0, 0.06, 4.0))


func _die(dir: Vector3, silent: bool) -> void:
	state = S.DEAD
	hp = 0.0
	_attack_t = -1.0
	_has_move = false
	_rouse_t = -1.0
	collision_layer = 0
	for a in _areas:
		a.collision_layer = 0
	Game.stats.kills += 1
	anim.fall(global_transform.basis.inverse() * dir, silent)
	if _breath:
		_breath.emitting = false
	if not silent:
		Sfx.play_3d("infected_death", eye_pos(), -2.0, 0.06, 6.0, _pitch)
	_thud(silent)
	# A body going down is heard close by; one that is lowered hardly at all.
	Game.emit_noise(global_position, 1.5 if silent else 4.0, null)
	horde.on_died(self)
