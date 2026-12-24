extends Weapon
## The knife, as one of the operator's weapons: it is carried, drawn, swayed
## and put away by Weapon, and has no rounds. Fire stabs. What a stab does is the
## target's business (knife_hit); this finds the target.
##
## The model is built in the space of the pistol, with the handle where the
## pistol's grip is, so the right hand uses the same socket and finger pose.
## Here the model is tipped forward about the handle.

const REACH := 1.9
const LUNGE := 0.13            # s from the press to the blade arriving
const SWING := 0.46
const RECOVER := 0.12
## What a stab does to a capacitor stack (420): slow, but it can be done without a round left.
const STACK_DAMAGE := 45.0
const HANDLE := Vector3(0.0, -0.066, -0.004)
const REST_TILT := Vector3(-0.95, 0.25, 0.12)
const LEFT_REST := Vector3(-0.3, -0.52, -0.06)
## The rays of a stab, in shares of the view's right and up.
const FAN := [Vector2(0, 0), Vector2(0.12, 0), Vector2(-0.12, 0), Vector2(0, -0.14), Vector2(0, 0.12),
	Vector2(0.24, -0.06), Vector2(-0.24, -0.06), Vector2(0, -0.32), Vector2(0.14, -0.28), Vector2(-0.14, -0.28)]

## A stab now would kill without a sound (the HUD shows it).
var takedown_ready := false
var _swing_t := -1.0
var _struck := false
var _quiet := false
var _alt := false
var _probe_t := 0.0


func setup(weapon_id: String, p: Node, att: Dictionary) -> void:
	super.setup(weapon_id, p, att)
	ammo = 0
	reserve = 0


func start_reload() -> void:
	pass


## A stab cut short by a change of weapon does not go on at the next draw.
func set_equipped(on: bool) -> void:
	super.set_equipped(on)
	if on:
		_swing_t = -1.0


## Nothing is fitted to a knife.
func apply_loadout(att: Dictionary) -> void:
	loadout = att.duplicate()
	if stats.is_empty():
		compute_stats()


func current_spread() -> float:
	return 1.0


func trigger(held: bool, delta: float) -> void:
	_cooldown -= delta
	var pressed := held and not _trigger_held_last
	_trigger_held_last = held
	if _swing_t >= 0.0:
		_swing_t += delta
		if not _struck and _swing_t >= LUNGE:
			_struck = true
			_strike()
		if _swing_t >= SWING:
			_swing_t = -1.0
			_cooldown = RECOVER
	elif pressed and can_fire():
		_swing_t = 0.0
		_struck = false
		_alt = not _alt
		var t := _probe()
		_quiet = t.has("bot") and t.bot.can_takedown(player)
		if _quiet:
			Sfx.play_local("knife_swing_quiet", -7.0, 0.05)
		else:
			Sfx.play_local("knife_swing", -6.0, 0.06)


func _strike() -> void:
	var t := _probe()
	if t.has("bot"):
		player.on_hit_confirmed(t.bot.knife_hit(player, t.pos, t.dir))
	elif t.has("wall"):
		if t.what.has_method("destroy") and t.what.has_method("take_hit"):
			t.what.take_hit(STACK_DAMAGE, t.wall, t.dir, t.normal)
		Sfx.play_3d("knife_steel" if t.metal else "knife_stone", t.wall, -7.0, 0.07, 4.0)
		Game.emit_noise(t.wall, 4.0, player)


## The first body the blade could reach, else the wall in front of it.
func _probe() -> Dictionary:
	var cam: Camera3D = player.camera
	var b := cam.global_transform.basis
	var from := cam.global_position
	var out := {}
	for i in FAN.size():
		var f: Vector2 = FAN[i]
		var dir := (-b.z + b.x * f.x + b.y * f.y).normalized()
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * REACH, 1 | (1 << 3))
		q.collide_with_areas = true
		q.exclude = [player.get_rid()]
		var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			continue
		var c: Object = hit.collider
		if c is Area3D and c.has_meta("bot"):
			var bot = c.get_meta("bot")
			if is_instance_valid(bot) and bot.has_method("knife_hit"):
				return {"bot": bot, "pos": hit.position, "dir": dir}
		elif i == 0 and from.distance_to(hit.position) < 1.35:
			out = {"wall": hit.position, "what": c, "dir": dir, "normal": hit.normal, "metal": c.get_meta("surface", "") == "metal"}
	return out


# ------------------------------------------------------------------ presentation
func update_view(delta: float, _aim: bool, sprinting: bool, move_speed: float, look_delta: Vector2, crouched: bool, grounded: bool) -> void:
	super.update_view(delta, false, sprinting, move_speed, look_delta, crouched, grounded)
	_probe_t -= delta
	if _probe_t <= 0.0:
		_probe_t = 0.1
		var t := _probe()
		takedown_ready = t.has("bot") and t.bot.can_takedown(player) and not player.at_ease
	var tilt := REST_TILT
	var move := Vector3.ZERO
	if _swing_t >= 0.0:
		# Back a little, through, and home.
		var out := smoothstep(0.03, LUNGE + 0.02, _swing_t) * (1.0 - smoothstep(LUNGE + 0.08, SWING, _swing_t))
		var back := smoothstep(0.0, 0.05, _swing_t) * (1.0 - smoothstep(0.05, LUNGE, _swing_t))
		if _quiet:
			# From behind: reach over, then in.
			move = Vector3(-0.1, 0.09, -0.26) * out + Vector3(0.03, 0.06, 0.05) * back
			tilt += Vector3(-0.35, 0.2, 0.3) * out
		else:
			var s := -1.0 if _alt else 1.0
			move = Vector3(-0.13 * (1.0 if s > 0.0 else 0.6), 0.07, -0.24) * out + Vector3(0.06, 0.03, 0.05) * back
			tilt += Vector3(-0.5, 0.35 * s, 0.7 * s) * out + Vector3(0.25, 0.0, -0.3 * s) * back
	position += move
	var turn := Transform3D(Basis.from_euler(tilt), Vector3.ZERO)
	model.transform = Transform3D(Basis.IDENTITY, HANDLE) * turn * Transform3D(Basis.IDENTITY, -HANDLE)


## The right hand holds the knife; the left stays out of sight until it is
## needed for a handle, a lever or a panel.
func hand_targets() -> Dictionary:
	var r = _sock_xf(["sock_hand_R"])
	if r == null:
		return {}
	var rest := Transform3D((r as Transform3D).basis, LEFT_REST)
	_reach = move_toward(_reach, 1.0 if reach_point != null else 0.0, get_physics_process_delta_time() * 4.0)
	var kind := "fist"
	if _reach > 0.0 and reach_point != null:
		var at: Vector3 = player.camera.global_transform.affine_inverse() * (reach_point as Vector3)
		var press := Transform3D(Basis.looking_at(at.normalized(), Vector3.UP) * Basis(Vector3.RIGHT, -PI / 2), at - at.normalized() * 0.17)
		rest = rest.interpolate_with(press, _reach * _reach * (3.0 - 2.0 * _reach))
		kind = "point"
	return {"R": r, "L": rest, "kind": kind}
