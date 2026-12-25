class_name Player
extends CharacterBody3D
## First-person operator: movement, lean, crouch, sprint, ADS, weapons,
## interaction, door breaching, deployable shield, health.

signal damaged(amount: float, from_pos: Vector3)
signal hit_confirmed(result: Dictionary)
signal died
signal interact_prompt(text: String, progress: float)
signal weapon_changed

const STAND_H := 1.75
const CROUCH_H := 1.15
const EYE_STAND := 1.62
const EYE_CROUCH := 1.08
const WALK := 4.3
const SPRINT := 6.6
const CROUCH_SPEED := 2.3
const ADS_SPEED := 2.7
## Ground acceleration (m/s2): speeding up, slowing to a stop, and turning
## against the current motion. Sprint builds up more slowly than a walk.
const ACCEL := 46.0
const DECEL := 58.0
const REVERSE_ACCEL := 78.0
const SPRINT_ACCEL := 30.0
const AIR_ACCEL := 10.0
## Out of doors at the surface station: steps are in snow.
const SNOW_ROOMS := ["roof", "yard"]
const JUMP_V := 4.6
const GRAVITY_UP := 15.0
const GRAVITY_DOWN := 20.0
const JUMP_BUFFER := 0.13       # a jump pressed this long before landing still counts
const COYOTE := 0.1             # and one pressed this long after walking off an edge
const PITCH_LIMIT := 1.535889   # 88 degrees: the view never passes vertical
## Ledges up to this height are walked up without a jump.
const STEP_HEIGHT := 0.4
## Obstacles the operator climbs onto with Jump: top between these heights
## above the feet (lower ones are stepped or jumped), within this reach.
const MANTLE_MIN := 0.55
const MANTLE_MAX := 1.35
const MANTLE_REACH := 0.7
## Health a restart from a checkpoint never goes below, on the standard
## difficulty (Difficulty.health_floor sets it per level).
const RESTORE_MIN_HEALTH := 40.0
const LEAN_ANGLE := 0.24
const LEAN_SHIFT := 0.2
const KNIFE := preload("res://scripts/outbreak/knife.gd")
const SHOTGUN := preload("res://scripts/outbreak/shotgun.gd")
const SUPPORT_GUN := preload("res://scripts/outbreak/support_gun.gd")
const BOTTLE := preload("res://scripts/outbreak/bottle.gd")
const MAX_BOTTLES := 3

var health := 100.0
var alive := true
var camera: Camera3D
var lean_pivot: Node3D
var head: Node3D
var weapon_holder: Node3D
var weapons: Array[Weapon] = []
var current := 0
var loadout := WeaponDefs.DEFAULT_LOADOUT.duplicate()
var shields_left := 1
## Empty bottles to throw, on the deploy key in place of the shield. -1: the
## mission has none (BottleKit).
var bottles := -1
var _throw_aim := false
var _throw_was := false
var _throw_t := 0.0
var _throw_ring: MeshInstance3D
## The weapons carried, in slot order (MissionDef.kit; set before _ready).
var kit: Array[String] = ["rifle", "pistol"]
## Other makes of the weapons carried: weapon id -> WeaponDefs.VARIANTS key
## (MissionDef.variants; set before _ready).
var variants := {}
## A flashlight takes the place of the goggles (MissionDef.torch).
var has_torch := false
## Nothing is known to be hostile yet: the HUD says nothing of quiet kills and
## loud shots, and the knife does not point anybody out (ARRIVAL).
var at_ease := false
var torch_on := false
var _torch: SpotLight3D
## Night vision: image intensifier with a battery (drains on, recharges off).
var nv_on := false
var nv_battery := 1.0
const NV_DRAIN := 1.0 / 75.0
const NV_RECHARGE := 1.0 / 40.0
var _nv_light: OmniLight3D
var deployed_shield: Node3D = null
var arms: Node3D   # FPArmsSkinned (M3) or FPArms (M2 fallback)

var input_enabled := true
## Draw the view between physics ticks (see _process). Off shows it as the
## last tick left it; kept as a switch so the difference can be measured.
var smooth_view := true
var _fire_hold := false
var _pitch := 0.0
var _recoil_pitch := 0.0      # accumulated recoil that auto-recovers
var _recoil_yaw_vel := 0.0
var _lean := 0.0
var _crouched := false
var _crouch_blend := 0.0
var _sprinting := false
var _aiming := false
var _look_delta := Vector2.ZERO
var _look_accum := Vector2.ZERO
var _step_dist := 0.0
var _print_dist := 0.0
var _print_left := false
var _last_damage_t := -100.0
var _shake := 0.0
var _land_dip := 0.0
var _was_on_floor := true
var _fall_speed := 0.0
var _switch_to := -1
var _focus: Node = null
var _hold_progress := 0.0
var _shape: CapsuleShape3D
var _col: CollisionShape3D
var _fov_cur := 90.0
var _lean_ray: RayCast3D
var _clip_ray: RayCast3D
var _time := 0.0
var _jump_buf := 0.0
var _jump_was := false
var _air_t := 0.0
var _mantle := {}                # a climb in progress: from, to, t, dur, crouch
var _mantle_blend := 0.0         # 0..1, for the view
# Presentation (see _process): the body moves on physics ticks, the view is
# drawn between them.
var _pos_prev := Vector3.ZERO
var _pos_cur := Vector3.ZERO
var _rig_pos := Vector3(0, 0.95, 0)   # lean pivot, as the tick left it
var _head_y := 0.0
var _step_vis := 0.0             # height the view still has to catch up after a step
var _recoil_vis := 0.0           # recoil the view has not shown yet (radians)
var _w_prev := Transform3D.IDENTITY
var _w_cur := Transform3D.IDENTITY
var _w_of: Weapon = null
var _land_v := 0.0               # landing dip spring
var _bob_phase := 0.0
var _bob_amt := 0.0
var _roll := 0.0
var _step_side := 1.0
var _vm_light: OmniLight3D
## Optional scripted input for automated captures/benchmarks.
var bot_input: Dictionary = {}


func _ready() -> void:
	add_to_group("player")
	collision_layer = 1 << 1
	collision_mask = 1
	floor_max_angle = deg_to_rad(46)
	floor_snap_length = 0.3
	_shape = CapsuleShape3D.new()
	_shape.radius = 0.32
	_shape.height = STAND_H
	_col = CollisionShape3D.new()
	_col.shape = _shape
	_col.position.y = STAND_H / 2.0
	add_child(_col)
	lean_pivot = Node3D.new()
	lean_pivot.position.y = 0.95
	add_child(lean_pivot)
	head = Node3D.new()
	head.position.y = EYE_STAND - 0.95
	lean_pivot.add_child(head)
	camera = Camera3D.new()
	camera.near = 0.02
	camera.far = 250.0
	camera.keep_aspect = Camera3D.KEEP_WIDTH   # FOV setting is horizontal, as in most PC shooters
	camera.fov = Settings.fov
	camera.current = true
	# Viewmodel lives on layer 2 so world-only effects can exclude it.
	camera.cull_mask = 0xFFFFF
	head.add_child(camera)
	weapon_holder = Node3D.new()
	camera.add_child(weapon_holder)
	_lean_ray = RayCast3D.new()
	_lean_ray.collision_mask = 1
	_lean_ray.add_exception(self)
	head.add_child(_lean_ray)
	_clip_ray = RayCast3D.new()
	_clip_ray.collision_mask = 1
	_clip_ray.target_position = Vector3(0, 0, -0.9)
	camera.add_child(_clip_ray)
	# Weak IR illuminator: only switched on with the goggles.
	_nv_light = OmniLight3D.new()
	_nv_light.light_color = Color(0.85, 0.9, 1.0)
	_nv_light.light_energy = 0.0
	_nv_light.omni_range = 14.0
	_nv_light.omni_attenuation = 1.2
	_nv_light.shadow_enabled = false
	_nv_light.light_volumetric_fog_energy = 0.0
	_nv_light.light_specular = 0.1
	camera.add_child(_nv_light)
	_nv_light.position = Vector3(0, 0.1, -0.3)
	# A weak neutral light on the viewmodel alone (render layer 2), from behind
	# the shoulder: the weapon keeps its own colour and shape in rooms lit
	# sodium-orange or emergency red, and in the dark.
	_vm_light = OmniLight3D.new()
	_vm_light.light_color = Color(0.86, 0.92, 1.0)
	_vm_light.light_energy = 1.1
	_vm_light.omni_range = 2.4
	_vm_light.omni_attenuation = 0.6
	_vm_light.light_specular = 0.35
	_vm_light.shadow_enabled = false
	_vm_light.light_volumetric_fog_energy = 0.0
	_vm_light.light_cull_mask = 1 << 1
	camera.add_child(_vm_light)
	_vm_light.position = Vector3(0.22, 0.3, 0.35)
	if has_torch:
		_torch = SpotLight3D.new()
		_torch.light_color = Color(1.0, 0.94, 0.82)
		_torch.light_energy = 5.0
		_torch.spot_range = 22.0
		_torch.spot_angle = 24.0
		_torch.spot_angle_attenuation = 1.4
		_torch.shadow_enabled = true
		_torch.light_volumetric_fog_energy = 0.6
		_torch.visible = false
		camera.add_child(_torch)
		_torch.position = Vector3(-0.16, -0.12, -0.1)
	for wid in kit:
		_add_weapon(wid)
	weapons[0].visible = true
	# M3 skinned arms when available, else the M2 rigid arms.
	var sk := FPArmsSkinned.new()
	sk.name = "ArmsSkinned"
	weapon_holder.add_child(sk)
	sk.player_ref = self
	sk.setup()
	if sk.ok:
		arms = sk
	else:
		sk.queue_free()
		var rigid := FPArms.new()
		rigid.name = "Arms"
		weapon_holder.add_child(rigid)
		rigid.setup()
		arms = rigid
	Game.player = self
	_pos_prev = global_position
	_pos_cur = global_position


func _add_weapon(wid: String) -> Weapon:
	var w: Weapon
	if WeaponDefs.WEAPONS[wid].get("melee", false):
		w = KNIFE.new()
	elif wid == "shotgun":
		w = SHOTGUN.new()
	elif wid == "support_gun":
		w = SUPPORT_GUN.new()
	else:
		w = Weapon.new()
	weapon_holder.add_child(w)
	w.setup(wid, self, loadout)
	w.visible = false
	weapons.append(w)
	return w


## A weapon found in the field: it gets the next slot. The one already carried
## is returned if there is one.
func give(wid: String) -> Weapon:
	for w in weapons:
		if w.id == wid:
			return w
	var got := _add_weapon(wid)
	got._equip = 0.0
	got._equip_target = 0.0
	return got


func get_aim_point() -> Vector3:
	return camera.global_position + Vector3(0, -0.15, 0)


func get_chest_point() -> Vector3:
	return camera.global_position + Vector3(0, -0.55 + _crouch_blend * 0.25, 0)


func weapon() -> Weapon:
	return weapons[current]


func is_crouched() -> bool:
	return _crouched


func movement_spread() -> float:
	var h := Vector2(velocity.x, velocity.z).length()
	var s := clampf(h / WALK, 0.0, 1.5)
	if not is_on_floor():
		s += 1.5
	if _crouched:
		s *= 0.6
	return s


func apply_recoil(v: float, h: float) -> void:
	var m := 1.0
	if _crouched:
		m = 0.82
	var kick := deg_to_rad(v * m)
	var before := _pitch
	_pitch = minf(_pitch + kick, PITCH_LIMIT)
	_recoil_pitch += _pitch - before
	# The aim moves at once; the view follows within a few frames.
	_recoil_vis -= _pitch - before
	_recoil_yaw_vel += deg_to_rad(h * m) * 40.0
	_shake = minf(_shake + 0.15, 0.6)


func on_hit_confirmed(res: Dictionary) -> void:
	hit_confirmed.emit(res)


func set_loadout(l: Dictionary) -> void:
	loadout = l.duplicate()
	weapons[0].apply_loadout(loadout)
	weapon_changed.emit()


# ------------------------------------------------------------------ input
## Mouse travel for aiming, in physical screen pixels. `relative` is scaled by
## the window's content-scale factor (this project stretches a 1920x1080 canvas
## to the window), which made the turn rate depend on window size.
## `screen_relative` is the unscaled motion, so the same hand movement turns
## the same angle at any resolution.
static func look_delta(event: InputEventMouseMotion) -> Vector2:
	return event.screen_relative


func apply_look(rel: Vector2, sens: float) -> void:
	_look_accum += rel
	rotate_y(-rel.x * sens)
	_pitch = clampf(_pitch - rel.y * sens, -PITCH_LIMIT, PITCH_LIMIT)
	# Pulling down against recoil consumes the recovery budget.
	if rel.y > 0.0:
		_recoil_pitch = maxf(0.0, _recoil_pitch - rel.y * sens)


func _unhandled_input(event: InputEvent) -> void:
	if not alive or not input_enabled or Game.autotest:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := Settings.sensitivity
		if _aiming:
			sens *= Settings.ads_sens_mult * weapon().stats.get("ads_sens", 1.0) * (weapon().stats.ads_fov / 0.86)
		var rel := look_delta(event)
		if Settings.invert_y:
			rel.y = -rel.y
		apply_look(rel, sens)
	elif event.is_action_pressed("weapon_1"):
		_request_switch(0)
	elif event.is_action_pressed("weapon_2"):
		_request_switch(1)
	elif event.is_action_pressed("weapon_3"):
		_request_switch(2)
	elif event.is_action_pressed("weapon_4"):
		_request_switch(3)
	elif event.is_action_pressed("weapon_5"):
		_request_switch(4)
	elif event.is_action_pressed("weapon_next"):
		_request_switch((current + 1) % weapons.size())
	elif event.is_action_pressed("weapon_prev"):
		_request_switch((current + weapons.size() - 1) % weapons.size())
	elif event.is_action_pressed("reload"):
		weapon().start_reload()
	elif event.is_action_pressed("fire_mode"):
		weapon().toggle_fire_mode()
	elif event.is_action_pressed("crouch"):
		_toggle_crouch()
	elif event.is_action_pressed("kick"):
		_kick()
	elif event.is_action_pressed("deploy") and bottles < 0:
		_deploy_shield()        # with bottles, the key is held: _update_throw
	elif event.is_action_pressed("night_vision"):
		toggle_nv()


func _act(name: String) -> bool:
	if bot_input.has(name):
		return bot_input[name]
	if not input_enabled or Game.autotest:
		return false
	var down := Input.is_action_pressed(name)
	if name == "fire" and _fire_hold:
		if down:
			return false
		_fire_hold = false
	return down


## Play is starting or resuming with the fire button possibly still down (the
## click that skipped the title card or closed a menu): that press is not a
## shot. Fire works again once the button has been released.
func hold_fire() -> void:
	_fire_hold = Input.is_action_pressed("fire")


func _move_vec() -> Vector2:
	if bot_input.has("move"):
		return bot_input.move
	if not input_enabled or Game.autotest:
		return Vector2.ZERO
	return Input.get_vector("move_left", "move_right", "move_forward", "move_back")


func _request_switch(i: int) -> void:
	if i == current or _switch_to != -1 or i >= weapons.size():
		return
	_switch_to = i
	weapon().set_equipped(false)
	Sfx.play_local(weapon().def.get("holster_sound", "weapon_holster"), -4.0)


func _toggle_crouch() -> void:
	if _crouched:
		if _can_stand():
			_crouched = false
	else:
		_crouched = true
		_sprinting = false


func _can_stand() -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := CapsuleShape3D.new()
	s.radius = _shape.radius - 0.02
	s.height = STAND_H
	q.shape = s
	q.transform = Transform3D(Basis(), global_position + Vector3(0, STAND_H / 2.0 + 0.02, 0))
	q.collision_mask = 1
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# ------------------------------------------------------------------ update
func _physics_process(delta: float) -> void:
	_time += delta
	# The tick works on the true position; _process puts the view back between ticks.
	lean_pivot.position = _rig_pos
	head.position.y = _head_y
	weapon_holder.transform = Transform3D.IDENTITY
	var tick_from := global_position
	if tick_from.distance_squared_to(_pos_cur) > 0.0001:
		_pos_cur = tick_from          # moved from outside (spawn, checkpoint): nothing to blend
		_step_vis = 0.0
	if not alive:
		_death_cam(delta)
		_pos_prev = global_position
		_pos_cur = global_position
		return
	if not _mantle.is_empty():
		_mantle_step(delta)
		_pos_prev = tick_from
		_pos_cur = global_position
		_present_tick(delta, weapon(), 0.0)
		return
	var w := weapon()
	# Switching
	if _switch_to != -1 and w.is_lowered():
		w.visible = false
		current = _switch_to
		_switch_to = -1
		w = weapon()
		w.visible = true
		w._equip = 0.0
		w.set_equipped(true)
		Sfx.play_local(w.def.get("draw_sound", "weapon_draw"), -3.0)
		weapon_changed.emit()
	# Stance
	var mv := _move_vec()
	var was_aiming := _aiming
	_aiming = _act("aim") and alive
	if _aiming and not was_aiming and ResourceLoader.exists("res://assets/audio/cloth_raise.wav"):
		Sfx.play_local("cloth_raise", -8.0, 0.08)
	var want_sprint := _act("sprint") and mv.y < -0.3 and not _aiming and (is_on_floor() or _sprinting)
	if want_sprint and _crouched and _can_stand():
		_crouched = false
	_sprinting = want_sprint and not _crouched
	if _sprinting and w.is_reloading() and w._reload_t < 0.3:
		w.cancel_reload()
	if bot_input.has("crouch_set") and bot_input.crouch_set != _crouched:
		_toggle_crouch()
	_crouch_blend = move_toward(_crouch_blend, 1.0 if _crouched else 0.0, delta * 7.0)
	var h := lerpf(STAND_H, CROUCH_H, _crouch_blend)
	_shape.height = h
	_col.position.y = h / 2.0
	var eye := lerpf(EYE_STAND, EYE_CROUCH, _crouch_blend)
	# Movement
	var speed := WALK
	if _sprinting:
		speed = SPRINT
	elif _crouched:
		speed = CROUCH_SPEED
	if _aiming:
		speed = minf(speed, ADS_SPEED * w.stats.get("ads_move_mult", 1.0))
	speed *= w.stats.move_mult
	if absf(_lean) > 0.3:
		speed = minf(speed, 3.0)
	var wish := (global_transform.basis * Vector3(mv.x, 0, mv.y))
	wish.y = 0
	wish = wish.limit_length(1.0) * speed
	var hv := Vector3(velocity.x, 0, velocity.z)
	var grounded := is_on_floor()
	var acc := AIR_ACCEL
	if grounded:
		if wish.length() < 0.01:
			acc = DECEL
		elif hv.length() > 0.5 and hv.dot(wish) < 0.0:
			acc = REVERSE_ACCEL
		elif _sprinting and hv.length() > WALK * 0.9:
			acc = SPRINT_ACCEL
		else:
			acc = ACCEL
	hv = hv.move_toward(wish, acc * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	# Jump: remembered briefly before landing and after leaving an edge.
	var jump_down := _act("jump")
	if jump_down and not _jump_was:
		_jump_buf = JUMP_BUFFER
	_jump_was = jump_down
	_jump_buf = maxf(0.0, _jump_buf - delta)
	_air_t = 0.0 if grounded else _air_t + delta
	if _jump_buf > 0.0 and mv.y < -0.1 and _try_mantle(grounded):
		_jump_buf = 0.0
	elif not grounded and jump_down and mv.y < -0.1 and velocity.y < 1.5 and _try_mantle(false):
		_jump_buf = 0.0
	if not _mantle.is_empty():
		_pos_prev = tick_from
		_pos_cur = global_position
		_present_tick(delta, w, 0.0)
		return
	if not grounded:
		velocity.y -= (GRAVITY_UP if velocity.y > 0.0 else GRAVITY_DOWN) * delta
		_fall_speed = maxf(_fall_speed, -velocity.y)
	if _jump_buf > 0.0 and not _crouched and (grounded or (_air_t < COYOTE and velocity.y <= 0.0)):
		velocity.y = JUMP_V
		_jump_buf = 0.0
		_air_t = COYOTE
		Sfx.play_3d("foley_cloth", global_position + Vector3.UP, -16.0, 0.1, 3.0)
	if grounded and velocity.y <= 0.01 and wish.length() > 0.5:
		_try_step(wish, delta)
	move_and_slide()
	# Landing
	if is_on_floor() and not _was_on_floor:
		_land_v -= clampf(_fall_speed * 0.3, 0.3, 2.4)
		_shake = minf(_shake + clampf((_fall_speed - 4.0) * 0.06, 0.0, 0.3), 1.0)
		_footstep(true)
		for left: bool in [true, false]:
			_print_foot(left, -global_transform.basis.z)
		_fall_speed = 0.0
	_was_on_floor = is_on_floor()
	# Landing dip: a damped spring, so the view sinks and comes back up.
	_land_v += (-190.0 * _land_dip_s - 21.0 * _land_v) * delta
	_land_dip_s += _land_v * delta
	_land_dip = maxf(0.0, -_land_dip_s)
	# Footsteps
	var hs := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and hs > 0.5:
		_step_dist += hs * delta
		var stride := 2.4 if _sprinting else (1.4 if _crouched else 1.9)
		if _step_dist > stride:
			_step_dist = 0.0
			_step_side = -_step_side
			_footstep(false)
		# The prints follow the feet, which are closer together than the sounds.
		_print_dist += hs * delta
		if _print_dist > (1.15 if _sprinting else (0.5 if _crouched else 0.72)):
			_print_dist = 0.0
			_print_left = not _print_left
			_print_foot(_print_left, Vector3(velocity.x, 0.0, velocity.z))
	# Lean
	var lean_in := 0.0
	if _act("lean_left"): lean_in -= 1.0
	if _act("lean_right"): lean_in += 1.0
	if _sprinting: lean_in = 0.0
	var max_lean := _lean_limit(signf(lean_in)) if lean_in != 0.0 else 1.0
	_lean = move_toward(_lean, lean_in * max_lean, delta * 5.5)
	var lean_e := _lean * (1.5 - 0.5 * _lean * _lean)    # eased at the ends
	lean_pivot.rotation.z = -lean_e * LEAN_ANGLE
	var crouch_e := _crouch_blend * _crouch_blend * (3.0 - 2.0 * _crouch_blend)
	eye = lerpf(EYE_STAND, EYE_CROUCH, crouch_e)
	_rig_pos = Vector3(lean_e * LEAN_SHIFT, lerpf(0.95, 0.6, crouch_e), 0.0)
	lean_pivot.position = _rig_pos
	_head_y = eye - _rig_pos.y - _land_dip
	head.position.y = _head_y
	# Recoil recovery and yaw kick
	var rec := deg_to_rad(w.stats.recoil_recover) * delta
	var r := minf(rec, _recoil_pitch)
	if not (_act("fire") and w.can_fire() and w.ammo > 0) or w._cooldown > 0.12:
		_pitch = maxf(_pitch - r, -PITCH_LIMIT)
		_recoil_pitch -= r
	rotate_y(-_recoil_yaw_vel * delta)
	_recoil_yaw_vel = lerpf(_recoil_yaw_vel, 0.0, 1.0 - exp(-25.0 * delta))
	if bot_input.has("look"):
		var lk: Vector2 = bot_input.look
		rotate_y(-lk.x * delta)
		_pitch = clampf(_pitch - lk.y * delta, -1.4, 1.4)
	_pitch = clampf(_pitch, -PITCH_LIMIT, PITCH_LIMIT)
	head.rotation.x = _pitch
	_shake = move_toward(_shake, 0.0, delta * 2.0)
	# Weapon
	if _sprinting:
		w.trigger(false, delta)
	else:
		w.trigger(_act("fire"), delta)
	_clip_ray.force_raycast_update()
	var wall_d := 1.0
	if _clip_ray.is_colliding():
		wall_d = camera.global_position.distance_to(_clip_ray.get_collision_point())
	w.update_clip(wall_d)
	_pos_prev = tick_from
	_pos_cur = global_position
	_present_tick(delta, w, hs)
	# Interaction
	_update_interact(delta)
	_update_throw()
	# Night vision battery
	if nv_on:
		nv_battery = maxf(0.0, nv_battery - NV_DRAIN * delta)
		if nv_battery <= 0.0:
			toggle_nv()
			Game.say("NIGHT VISION BATTERY DEPLETED", 2.0)
	else:
		nv_battery = minf(1.0, nv_battery + NV_RECHARGE * delta)
	# Regen
	if _time - _last_damage_t > float(Difficulty.cur().regen_delay) and health < 100.0:
		health = minf(100.0, health + 7.0 * delta)


## The part of a tick that drives the viewmodel: weapon pose, hands.
func _present_tick(delta: float, w: Weapon, hs: float) -> void:
	_mantle_blend = move_toward(_mantle_blend, 0.0 if _mantle.is_empty() else 1.0, delta * 7.0)
	_look_delta = _look_accum
	_look_accum = Vector2.ZERO
	var busy := _sprinting or not _mantle.is_empty()
	w.update_view(delta, _aiming and _mantle.is_empty(), busy, hs, _look_delta / maxf(delta * 60.0, 0.001), _crouched, is_on_floor())
	var ht := w.hand_targets()
	arms.visible = not ht.is_empty() and w.visible
	if arms.visible:
		if arms is FPArmsSkinned:
			(arms as FPArmsSkinned).weapon_ref = w
		arms.solve(ht, ht.get("kind", "open"))
	if w != _w_of:
		_w_of = w
		_w_cur = w.transform
	_w_prev = _w_cur
	_w_cur = w.transform


# ------------------------------------------------------------------ the view, every frame
## The body moves on physics ticks (120 a second). Drawn as it stands after
## the last tick, the view steps at that rate whatever the frame rate is, which
## shows as judder at any frame rate that is not a multiple of it. Here the
## view is placed between the last two ticks instead, and everything that is
## only seen (pitch, recoil, bob, roll, field of view, the weapon in the
## hands) moves every frame.
func _process(delta: float) -> void:
	if not alive:
		return
	var f := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	var off := Vector3.ZERO
	if smooth_view and global_position.distance_squared_to(_pos_cur) < 0.0001 and _pos_prev.distance_squared_to(_pos_cur) < 1.0:
		off = global_transform.basis.inverse() * (_pos_prev.lerp(_pos_cur, f) - global_position)
	# A step up moves the body at once; the eyes take a moment.
	_step_vis = lerpf(_step_vis, 0.0, 1.0 - exp(-16.0 * delta))
	off.y += _step_vis
	# Bob and roll follow the stride; both nearly vanish through the sights.
	var hs := Vector2(velocity.x, velocity.z).length()
	var w := weapon()
	var calm: float = 1.0 - w.ads * 0.8
	var moving := 1.0 if (is_on_floor() and hs > 0.6 and _mantle.is_empty()) else 0.0
	_bob_amt = lerpf(_bob_amt, moving * clampf(hs / WALK, 0.0, 1.6), 1.0 - exp(-9.0 * delta))
	var stride := 2.4 if _sprinting else (1.4 if _crouched else 1.9)
	_bob_phase = _step_dist / stride * PI
	var bob := Vector3.ZERO
	if Settings.view_bob:
		bob = Vector3(sin(_bob_phase) * 0.006 * _step_side, -absf(sin(_bob_phase)) * 0.011, 0.0) * _bob_amt * calm * (0.6 if _crouched else 1.0)
	lean_pivot.position = _rig_pos + off + bob
	head.position.y = _head_y
	# Pitch, with the part of the recoil the view has yet to show.
	_recoil_vis = lerpf(_recoil_vis, 0.0, 1.0 - exp(-48.0 * delta))
	head.rotation.x = clampf(_pitch + _recoil_vis, -PITCH_LIMIT, PITCH_LIMIT)
	# Roll: into strafes, with the climb, and the shake of hits and shots.
	var lv := global_transform.basis.inverse() * velocity
	var roll_to := 0.0
	if Settings.view_bob:
		roll_to = -clampf(lv.x / WALK, -1.0, 1.0) * 0.011 * calm
	_roll = lerpf(_roll, roll_to, 1.0 - exp(-7.0 * delta))
	var climb := sin(_mantle_blend * PI) * 0.05
	camera.rotation.z = _roll + climb + sin(_time * 47.0) * 0.012 * _shake
	camera.rotation.x = sin(_time * 53.0) * 0.008 * _shake - _mantle_blend * 0.12
	# Field of view
	var target_fov := Settings.fov
	if w.ads > 0.0:
		target_fov = lerpf(Settings.fov, Settings.fov * w.ads_fov(), w.ads * w.ads * (3.0 - 2.0 * w.ads))
	if _sprinting:
		target_fov += 4.0 * clampf((hs - WALK) / (SPRINT - WALK), 0.0, 1.0)
	_fov_cur = lerpf(_fov_cur, target_fov, 1.0 - exp(-16.0 * delta))
	camera.fov = _fov_cur
	# The weapon and hands, between their last two poses.
	if w == _w_of and smooth_view:
		weapon_holder.transform = _w_prev.interpolate_with(_w_cur, f) * _w_cur.affine_inverse()


# ------------------------------------------------------------------ steps and ledges
## Walk up a ledge of at most STEP_HEIGHT that blocks the way: raise, advance,
## settle. Called before the move of a tick, on the ground only.
func _try_step(wish: Vector3, delta: float) -> bool:
	# Probe the way the player is pushing, a little further than one tick: a
	# body resting against the ledge has no speed left to probe with.
	var hv := wish
	var motion := wish.normalized() * maxf(wish.length() * delta, 0.05)
	var col := KinematicCollision3D.new()
	if not test_move(global_transform, motion, col):
		return false
	if col.get_normal().angle_to(Vector3.UP) <= floor_max_angle:
		return false                  # a slope: the ordinary move walks it
	var xf := global_transform
	var up := Vector3.UP * STEP_HEIGHT
	if test_move(xf, up, col):
		up = col.get_travel()
	if up.y < 0.06:
		return false
	xf.origin += up
	var fwd := hv.normalized() * 0.09
	if test_move(xf, fwd, col):
		fwd = col.get_travel()
		if fwd.length() < 0.025:
			return false              # a wall, not a step
	xf.origin += fwd
	if not test_move(xf, Vector3.DOWN * (up.y + 0.02), col):
		return false                  # nothing to stand on
	if col.get_normal().angle_to(Vector3.UP) > floor_max_angle:
		return false
	var gain: float = up.y + col.get_travel().y
	if gain < 0.03 or gain > STEP_HEIGHT:
		return false
	global_position = xf.origin + col.get_travel()
	_step_vis -= gain
	return true


func _fits(feet: Vector3, height: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := CapsuleShape3D.new()
	s.radius = _shape.radius - 0.02
	s.height = height
	q.shape = s
	q.transform = Transform3D(Basis(), feet + Vector3(0, height / 2.0 + 0.03, 0))
	q.collision_mask = 1
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Is there a ledge ahead to climb onto? Solid, still, roughly level, with
## room on top to stand or crouch and room above to get there. Starts the
## climb and returns true if so.
func _try_mantle(grounded: bool) -> bool:
	if _crouched and not _can_stand():
		return false
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		return false
	fwd = fwd.normalized()
	var space := get_world_3d().direct_space_state
	var feet := global_position
	# Something solid ahead, between shin and chest.
	var wall_d := INF
	for hgt in [0.3, 0.75, 1.15]:
		var q := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * hgt, feet + Vector3.UP * hgt + fwd * (MANTLE_REACH + _shape.radius), 1)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit and absf(hit.normal.y) < 0.5:
			wall_d = minf(wall_d, feet.distance_to(Vector3(hit.position.x, feet.y, hit.position.z)))
	if wall_d == INF:
		return false
	# Its top, a little way in.
	var lowest := MANTLE_MIN if grounded else 0.3
	var over := feet + fwd * (wall_d + 0.3) + Vector3.UP * (MANTLE_MAX + 0.1)
	var qd := PhysicsRayQueryParameters3D.create(over, over + Vector3.DOWN * (MANTLE_MAX + 0.1 - lowest), 1)
	qd.exclude = [get_rid()]
	var top := space.intersect_ray(qd)
	if not top or top.normal.y < 0.82:
		return false
	var body: Object = top.collider
	if body == null or body is AnimatableBody3D or body.has_meta("no_mantle") or body.has_method("breach"):
		return false                  # doors and moving things are not climbed
	var height: float = top.position.y - feet.y
	if height < lowest or height > MANTLE_MAX:
		return false
	var dest: Vector3 = top.position + Vector3.UP * 0.02
	var crouch := false
	if not _fits(dest, STAND_H):
		if not _fits(dest, CROUCH_H):
			return false
		crouch = true
	if not _fits(feet + Vector3.UP * (height + 0.02), CROUCH_H):
		return false                  # no headroom to rise past the edge
	_mantle = {"from": feet, "to": dest, "t": 0.0, "dur": 0.3 + height * 0.24, "crouch": crouch}
	velocity = Vector3.ZERO
	_sprinting = false
	_fall_speed = 0.0
	weapon().cancel_reload()
	Sfx.play_3d("foley_cloth", feet + Vector3.UP, -8.0, 0.1, 3.0)
	if ResourceLoader.exists("res://assets/audio/cloth_raise.wav"):
		Sfx.play_local("cloth_raise", -6.0, 0.08)
	Game.emit_noise(feet, 4.0, self)
	return true


## One tick of a climb: up first, then over the edge.
func _mantle_step(delta: float) -> void:
	_mantle.t += delta / float(_mantle.dur)
	var t: float = minf(_mantle.t, 1.0)
	var from: Vector3 = _mantle.from
	var to: Vector3 = _mantle.to
	var rise := 1.0 - pow(1.0 - minf(t / 0.72, 1.0), 2.0)
	var over := clampf((t - 0.3) / 0.7, 0.0, 1.0)
	over = over * over * (3.0 - 2.0 * over)
	var p := from.lerp(to, over)
	p.y = lerpf(from.y, to.y, rise)
	global_position = p
	velocity = Vector3.ZERO
	weapon().trigger(false, delta)
	if t >= 1.0:
		if _mantle.crouch:
			_crouched = true
		var fwd := -global_transform.basis.z
		fwd.y = 0.0
		velocity = fwd.normalized() * 1.2
		_mantle = {}
		_was_on_floor = true
		_air_t = 0.0
		_land_v -= 0.9
		_footstep(true)


func is_mantling() -> bool:
	return not _mantle.is_empty()


func _lean_limit(dir: float) -> float:
	# Prevent leaning the camera through walls.
	_lean_ray.position = Vector3.ZERO
	_lean_ray.global_position = global_position + Vector3(0, head.global_position.y - global_position.y, 0)
	_lean_ray.target_position = _lean_ray.global_transform.basis.inverse() * (global_transform.basis.x * dir * 0.6)
	_lean_ray.force_raycast_update()
	if _lean_ray.is_colliding():
		var d := _lean_ray.global_position.distance_to(_lean_ray.get_collision_point())
		return clampf((d - 0.22) / 0.38, 0.0, 1.0)
	return 1.0


## The toe points between where the body faces and where it goes; walking
## backwards leaves prints that face the way one looks.
func _print_foot(left: bool, way: Vector3) -> void:
	var facing := -global_transform.basis.z
	way = way.normalized()
	if way.dot(facing) < -0.1:
		way = -way
	var ahead := (facing + way).normalized()
	var out := ahead.cross(Vector3.UP) * (-0.11 if left else 0.11)
	Fx.footstep(self, global_position + out, ahead, left)


func _footstep(land: bool) -> void:
	var on_metal := false
	var col := get_last_slide_collision()
	if col and col.get_collider() and col.get_collider().get_meta("surface", "") == "metal":
		on_metal = true
	var vol := -14.0
	var radius := 5.0
	if _sprinting:
		vol = -8.0
		radius = 12.0
	elif _crouched:
		vol = -22.0
		radius = 1.5
	if land:
		vol = -6.0
		radius = 9.0
	var step := "step_metal" if on_metal else "step_concrete"
	if Game.room_at(global_position + Vector3.UP * 0.5) == "crawl" and ResourceLoader.exists("res://assets/audio/crawl_step_0.wav"):
		step = "crawl_step"   # thin sheet-metal duct
		vol += 6.0
	elif Game.room_at(global_position + Vector3.UP * 0.5) in SNOW_ROOMS:
		step = "step_snow"
	Sfx.play_3d(step, global_position, vol, 0.1, 3.0)
	if not _crouched and randf() < (0.8 if _sprinting else 0.35):
		Sfx.play_3d("foley_cloth", global_position + Vector3.UP, vol - 6.0, 0.1, 3.0)
	Game.emit_noise(global_position, radius, self)


func _update_interact(delta: float) -> void:
	var q := PhysicsRayQueryParameters3D.create(camera.global_position, camera.global_position - camera.global_transform.basis.z * 2.4, 1 | (1 << 4))
	q.collide_with_areas = true
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var target: Node = null
	if hit:
		var c: Node = hit.collider
		while c and not c.has_method("get_prompt"):
			c = c.get_parent()
			if c == get_tree().current_scene:
				c = null
		target = c
	if target != _focus:
		if _focus and is_instance_valid(_focus) and _focus.has_method("hold"):
			_focus.hold(self, -1.0)   # looking away resets a hold in progress
		_hold_progress = 0.0
		_focus = target
	if _focus == null:
		weapon().reach_point = null
		interact_prompt.emit("", 0.0)
		return
	var prompt: String = _focus.get_prompt(self)
	if prompt == "":
		interact_prompt.emit("", 0.0)
		weapon().reach_point = null
		return
	var holding := _act("interact")
	# Reach toward what we're using (console, door, breaker) while F is held.
	weapon().reach_point = hit.position if holding and hit else null
	if _focus.has_method("hold"):
		if holding:
			_hold_progress = _focus.hold(self, delta)
		else:
			_focus.hold(self, -1.0)
		interact_prompt.emit(prompt, _hold_progress)
	else:
		# Some things only say what they are (a capacitor stack, a steam valve).
		if _focus.has_method("interact") and ((holding and not _interact_was) or bot_input.get("interact_tap", false)):
			_focus.interact(self)
		interact_prompt.emit(prompt, 0.0)
	_interact_was = holding


var _interact_was := false
var _land_dip_s := 0.0


func _kick() -> void:
	# The infected within a boot's reach (no other mission has any).
	var fwd := -camera.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	for b in get_tree().get_nodes_in_group("infected"):
		var off: Vector3 = b.global_position - global_position
		if absf(off.y) > 1.2:
			continue
		off.y = 0.0
		if off.length() < 1.7 and off.normalized().dot(fwd) > 0.6 and _boot_reaches(b) and b.shove(fwd):
			Sfx.play_3d("impact_metal", b.global_position + Vector3.UP, -10.0, 0.1, 4.0, 0.6)
			Game.emit_noise(global_position, 6.0, self)
			_shake = minf(_shake + 0.35, 1.0)
			_land_v -= 0.8
			return
	var q := PhysicsRayQueryParameters3D.create(camera.global_position, camera.global_position - camera.global_transform.basis.z * 2.0, 1)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		var c: Node = hit.collider
		while c and not c.has_method("breach"):
			c = c.get_parent()
			if c == get_tree().current_scene:
				c = null
		if c:
			c.breach(self)
			_shake = 0.6
			_land_v -= 1.3
			return
	Sfx.play("weapon_switch", -10.0)


## Nothing between the boot and `b`: a closed door is kicked, not whoever is behind it.
func _boot_reaches(b: Node3D) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.9, b.global_position + Vector3.UP * 0.9, 1)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _deploy_shield() -> void:
	if shields_left <= 0 or not is_on_floor():
		Game.say("NO SHIELD AVAILABLE", 1.5)
		return
	var fwd := -global_transform.basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var pos := global_position + fwd * 1.0
	# Check space
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.6, 0), pos + Vector3(0, 0.6, 0) + fwd * 0.3, 1)
	q.exclude = [get_rid()]
	if get_world_3d().direct_space_state.intersect_ray(q):
		Game.say("NOT ENOUGH SPACE", 1.5)
		return
	var s := preload("res://scripts/level/deploy_shield.gd").new()
	get_tree().current_scene.add_child(s)
	s.global_position = pos
	s.look_at(pos - fwd, Vector3.UP)
	shields_left -= 1
	Sfx.play_3d("door_breach", pos, -12.0)
	Game.emit_noise(pos, 6.0, self)


## The deploy key, held: a ring where the bottle would break. Let go: it is thrown.
func _update_throw() -> void:
	if bottles < 0:
		return
	var down := _act("deploy")
	if down and not _throw_was:
		if bottles > 0:
			_throw_aim = true
		else:
			Game.say("NOTHING TO THROW", 1.5)
	if _throw_aim:
		if down:
			# The line of flight is a few hundred rays: thirty times a second is enough.
			if not _throw_was or _time - _throw_t > 1.0 / 30.0:
				_throw_t = _time
				_show_throw()
		else:
			_throw_bottle()
	_throw_was = down


func _throw_start() -> Vector3:
	# From beside the head, but never from the far side of a wall.
	var from := camera.global_position
	var to := from + camera.global_transform.basis * Vector3(-0.22, -0.08, -0.3)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = [get_rid()]
	return to if get_world_3d().direct_space_state.intersect_ray(q).is_empty() else from


func _show_throw() -> void:
	if _throw_ring == null:
		var t := TorusMesh.new()
		t.inner_radius = 0.17
		t.outer_radius = 0.2
		t.rings = 24
		t.ring_segments = 6
		_throw_ring = MeshInstance3D.new()
		_throw_ring.mesh = t
		_throw_ring.material_override = MatLib.unshaded(Color(0.92, 0.72, 0.32, 0.55))
		_throw_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_throw_ring.top_level = true
		add_child(_throw_ring)
	var vel: Vector3 = BOTTLE.launch(-camera.global_transform.basis.z, velocity)
	var me: Array[RID] = [get_rid()]
	var hit: Dictionary = BOTTLE.path(get_world_3d().direct_space_state, _throw_start(), vel, me).hit
	_throw_ring.visible = not hit.is_empty()
	if hit.is_empty():
		return
	var n: Vector3 = hit.normal
	var side := n.cross(Vector3.RIGHT if absf(n.x) < 0.9 else Vector3.FORWARD).normalized()
	_throw_ring.global_transform = Transform3D(Basis(side, n, side.cross(n)), hit.position + n * 0.02)


func _throw_bottle() -> void:
	_end_throw()
	bottles -= 1
	var me: Array[RID] = [get_rid()]
	var b := BOTTLE.new()
	get_tree().current_scene.add_child(b)
	b.throw_from(_throw_start(), BOTTLE.launch(-camera.global_transform.basis.z, velocity), me)
	Sfx.play_local("knife_swing", -9.0, 0.08)
	_shake = minf(_shake + 0.12, 1.0)


func _end_throw() -> void:
	_throw_aim = false
	if _throw_ring:
		_throw_ring.visible = false


## A menu opened while aiming: the bottle stays in the hand.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and _throw_aim:
		_end_throw()


func toggle_nv() -> void:
	if has_torch:
		torch_on = not torch_on
		_torch.visible = torch_on
		Sfx.play_local("ui_click", -10.0)
		return
	if not nv_on and nv_battery < 0.08:
		Game.say("NIGHT VISION RECHARGING", 1.5)
		return
	nv_on = not nv_on
	_nv_light.light_energy = 0.45 if nv_on else 0.0
	Sfx.play("ads_in", -2.0, 0.0)
	Sfx.play("ui_hack_tick", -12.0 if nv_on else -16.0, 0.0)


func pick_up_shield() -> void:
	shields_left += 1


## What a checkpoint keeps of the operator: health, shields and the goggles'
## battery. A shield standing in the level counts as carried (it is not in
## the level after a restart).
func save_state() -> Dictionary:
	var out_shields := shields_left
	for s in get_tree().get_nodes_in_group("deployed_shield"):
		if not s.is_queued_for_deletion():
			out_shields += 1
	return {"health": health, "shields": out_shields, "nv_battery": nv_battery, "bottles": bottles}


## A restart returns what was saved, with one allowance: health never below
## RESTORE_MIN_HEALTH, so a checkpoint taken at the edge of death can still
## be played from.
func load_state(s: Dictionary) -> void:
	if s.is_empty():
		return
	health = clampf(maxf(float(s.get("health", health)), float(Difficulty.cur().health_floor)), 1.0, 100.0)
	shields_left = maxi(0, int(s.get("shields", shields_left)))
	bottles = clampi(int(s.get("bottles", bottles)), -1, MAX_BOTTLES)
	nv_battery = clampf(float(s.get("nv_battery", nv_battery)), 0.0, 1.0)
	_last_damage_t = _time


func take_damage(amount: float, from_pos: Vector3) -> void:
	if not alive or Game.state == Game.State.COMPLETE:
		return
	if Game.autotest and bot_input.get("god", false):
		Game.stats["god_absorbed"] = Game.stats.get("god_absorbed", 0.0) + amount
		damaged.emit(amount, from_pos)
		return
	health -= amount
	_last_damage_t = _time
	Game.stats.damage_taken += amount
	_shake = minf(_shake + 0.5, 1.0)
	damaged.emit(amount, from_pos)
	Sfx.play("player_hurt", -3.0)
	# Hit flinch
	_pitch = minf(_pitch + deg_to_rad(randf_range(0.8, 1.8)), PITCH_LIMIT)
	rotate_y(deg_to_rad(randf_range(-1.2, 1.2)))
	if health <= 0.0:
		health = 0.0
		alive = false
		_end_throw()
		if _torch:
			_torch.visible = false
		weapon().visible = false
		died.emit()
		Game.set_state(Game.State.FAILED)


func _death_cam(delta: float) -> void:
	velocity.y -= 12.0 * delta
	velocity.x = lerpf(velocity.x, 0, delta * 4)
	velocity.z = lerpf(velocity.z, 0, delta * 4)
	move_and_slide()
	_head_y = move_toward(_head_y, -0.55, delta * 1.6)
	head.position.y = _head_y
	_death_roll = move_toward(_death_roll, 0.9, delta * 1.4)
	camera.rotation.z = _death_roll


var _death_roll := 0.0
