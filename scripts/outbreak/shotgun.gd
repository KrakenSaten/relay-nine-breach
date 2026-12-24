extends Weapon
## The pump shotgun, found in the arms locker. Carried, aimed and swayed by
## Weapon; its own are the pattern of a shot, the pump after it, and the
## loading: one shell at a time, broken off with the trigger.

const PELLETS := 9
const CONE := 4.6                 # degrees across, round the line of the shot
const NEAR := 5.0                 # m: full damage up to here, FAR_SHARE of it from FAR on
const FAR := 18.0
const FAR_SHARE := 0.3
const SHOVE := 6.5                # m: whoever is still standing is thrown back
const SHELL_TIME := 0.56
const PUMP_BACK := 0.085

var _pump_t := -1.0
var _pump_done := {}
var _ejecting := false
var _first := false               # the first shell of this loading
var _stop := false
var _from_empty := false
var _load := 0.0                  # 0..1: held for loading
var _shell: Node3D
var _shell_rest := Transform3D.IDENTITY


func setup(weapon_id: String, p: Node, att: Dictionary) -> void:
	super.setup(weapon_id, p, att)
	var pump := _find_prefixed(model, "pump")
	if pump:
		_parts["pump"] = [pump, pump.transform]
	_shell = _find_prefixed(model, "shell_load")
	if _shell:
		_shell_rest = _shell.transform
		_shell.visible = false
		var mi: MeshInstance3D = _shell if _shell is MeshInstance3D else _shell.find_children("*", "MeshInstance3D", true, false)[0]
		_shell_mesh = mi.mesh


# ------------------------------------------------------------------ firing
func trigger(held: bool, delta: float) -> void:
	if is_reloading():
		_cooldown -= delta
		if held and not _trigger_held_last and ammo > 0:
			_stop = true
		_trigger_held_last = held
		return
	super.trigger(held, delta)


func _shoot() -> void:
	ammo -= 1
	_shots_in_burst += 1
	Game.stats.shots += 1
	var cam: Camera3D = player.camera
	var b := cam.global_transform.basis
	var from := cam.global_position
	var line := _scatter(-b.z, b, current_spread())
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var muzzle_pos := muzzle.global_position if muzzle else global_position
	var struck := {}                  # body -> zone -> {damage, pos, dir, normal}
	var near := {}                    # body -> distance of the closest pellet
	for i in PELLETS:
		var dir := _scatter(line, b, CONE)
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 60.0, 1 | (1 << 3))
		q.collide_with_areas = true
		q.exclude = [player.get_rid()]
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty():
			continue
		var col: Object = hit.collider
		var dist := from.distance_to(hit.position)
		var dmg: float = stats.damage * lerpf(1.0, FAR_SHARE, clampf((dist - NEAR) / (FAR - NEAR), 0.0, 1.0))
		if col is Area3D and col.has_meta("bot"):
			var bot = col.get_meta("bot")
			if is_instance_valid(bot):
				near[bot] = minf(near.get(bot, INF), dist)
				var zones: Dictionary = struck.get_or_add(bot, {})
				var z: Dictionary = zones.get_or_add(col.get_meta("zone"), {"damage": 0.0, "pos": hit.position, "dir": dir, "normal": hit.normal})
				z.damage += dmg
		elif col.has_method("take_hit"):
			col.take_hit(dmg, hit.position, dir, hit.normal)
		else:
			Fx.impact(hit.position, hit.normal, col.get_meta("surface", "concrete"))
		if i < 2:
			Fx.tracer(muzzle_pos + dir * 0.5, hit.position)
	_settle(struck, line, near)
	_pump_t = 0.0
	_pump_done = {}
	_present_shot(muzzle_pos)


## The pellets that met one body count as one blow for each part of it, and as
## one hit on the screen.
func _settle(struck: Dictionary, line: Vector3, near: Dictionary) -> void:
	var best := {}
	for bot in struck:
		var res := {}
		for zone in struck[bot]:
			var z: Dictionary = struck[bot][zone]
			res = bot.take_damage(z.damage, zone, z.pos, z.dir, z.normal, player)
			if best.is_empty() or (res.kill and not best.kill):
				best = res
			if res.kill:
				break
		if not res.get("kill", false) and near[bot] < SHOVE and bot.has_method("shove"):
			bot.shove(line)
	if not best.is_empty():
		Game.stats.hits += 1
		player.on_hit_confirmed(best)


func _scatter(dir: Vector3, b: Basis, cone: float) -> Vector3:
	var r := sqrt(randf()) * deg_to_rad(cone) * 0.5
	var a := randf() * TAU
	return dir.rotated(b.x, sin(a) * r).rotated(b.y, cos(a) * r).normalized()


## The hull leaves with the pump, not with the shot.
func _eject_shell() -> void:
	if _ejecting:
		super._eject_shell()


func _shot_audio(_supp: bool) -> void:
	var cls: String = ROOM_CLASS.get(Game.room_at(player.global_position + Vector3.UP), "medium")
	_burst_n = 0
	Sfx.weapon_layer("shotgun_close", -1.5, 0.03)
	Sfx.weapon_layer("shot_room_" + cls, 0.0, 0.02)
	_blast(LV_PUNCH + 2.0)
	_wall_slaps(false, cls)


# ------------------------------------------------------------------ loading
func start_reload() -> void:
	if is_reloading() or reserve <= 0 or _equip < 0.9 or ammo >= stats.mag or _pump_t >= 0.0:
		return
	_from_empty = ammo == 0
	_stop = false
	_first = true
	_next_shell()
	Game.emit_noise(player.global_position, 8.0, player)
	Game.reload_heard.emit(player.global_position)


func _next_shell() -> void:
	_reload_len = SHELL_TIME * (1.25 if _first else 1.0)
	_reload_t = 0.0
	_reload_loaded = false
	_reload_empty = false
	_reload_events = {}


func _more() -> bool:
	return not _stop and ammo < stats.mag and reserve > 0 and _equip_target > 0.5


func _reload_step() -> void:
	_rl_event("pouch", 0.2, "rifle_mag_pouch", "", -12.0)
	if _reload_t >= 0.62 and not _reload_loaded:
		Sfx.play_local("shotgun_shell", -3.0, 0.05)
		_finish_load()


func _finish_load() -> void:
	ammo += 1
	reserve -= 1
	_reload_loaded = true
	ammo_changed.emit()


## The pose of loading is held from shell to shell (see update_view).
func _reload_pose(_t: float) -> Array:
	return [Vector3.ZERO, Vector3.ZERO]


func update_view(delta: float, aiming: bool, sprinting: bool, move_speed: float, look_delta: Vector2, crouched: bool, grounded: bool) -> void:
	var was := is_reloading()
	super.update_view(delta, aiming, sprinting, move_speed, look_delta, crouched, grounded)
	if was and not is_reloading():
		if _more():
			_first = false
			_next_shell()
		elif _from_empty:
			_from_empty = false          # the first of them still has to go into the chamber
			_pump_t = 0.12
			_pump_done = {"eject": true}
			_cooldown = maxf(_cooldown, 0.42)     # no shot before the action is closed
	_load = move_toward(_load, 1.0 if is_reloading() else 0.0, delta * 4.5)
	var e := _ease(_load)
	var push := sin(clampf((_reload_t - 0.5) / 0.25, 0.0, 1.0) * PI) if is_reloading() else 0.0
	var back := _stroke()
	position += Vector3(-0.07, 0.075, 0.09) * e + Vector3(0.0, 0.006, 0.0) * push + Vector3(0.0, -0.008, 0.018) * back
	rotation += Vector3(0.42, 0.22, -0.55) * e + Vector3(0.02, 0.0, 0.0) * push + Vector3(0.05, 0.0, -0.06) * back


# ------------------------------------------------------------------ the pump
## How far back the fore-end is, 0..1.
func _stroke() -> float:
	if _pump_t < 0.0:
		return 0.0
	return smoothstep(0.17, 0.30, _pump_t) * (1.0 - smoothstep(0.36, 0.49, _pump_t))


func _animate_parts(delta: float) -> void:
	if _pump_t >= 0.0:
		_pump_t += delta
		_pump_event("back", 0.17, func(): Sfx.weapon_layer("shotgun_pump_back", -4.0, 0.03))
		_pump_event("eject", 0.28, _throw_hull)
		_pump_event("fwd", 0.37, func(): Sfx.weapon_layer("shotgun_pump_fwd", -3.0, 0.03))
		if _pump_t > 0.52:
			_pump_t = -1.0
	var back := _stroke()
	_slide_part("pump", PUMP_BACK * back)
	_slide_part("bolt", 0.062 * back)
	if _parts.has("trigger"):
		var tr: Array = _parts.trigger
		tr[0].transform = (tr[1] as Transform3D).rotated_local(Vector3.RIGHT, -0.25 if _trigger_held_last else 0.0)
	if _shell and not is_reloading():
		_shell.visible = false


func _pump_event(key: String, at: float, what: Callable) -> void:
	if _pump_t >= at and not _pump_done.has(key):
		_pump_done[key] = true
		what.call()


func _throw_hull() -> void:
	_ejecting = true
	_eject_shell()
	_ejecting = false


func _slide_part(part: String, by: float) -> void:
	if _parts.has(part):
		_parts[part][0].transform = (_parts[part][1] as Transform3D).translated(Vector3(0, 0, by))


## The left hand: from the fore-end to the pouch, up to the loading port with a
## shell, and for the next one, or back.
func _reload_left(support: Transform3D) -> Array:
	var v = _sock_xf(["sock_hand_L_load"])
	if v == null:
		return [support, ""]
	var port: Transform3D = v
	var pouch := Transform3D(port.basis, Vector3(-0.16, -0.5, -0.12))
	var under := port.translated(Vector3(0.0, -0.05, 0.02))
	var t := _reload_t
	var hand := port
	if t < 0.24:
		hand = (support if _first else port).interpolate_with(pouch, _ease(t / 0.24))
	elif t < 0.50:
		hand = pouch.interpolate_with(under, _ease((t - 0.24) / 0.26))
	elif t < 0.62:
		hand = under.interpolate_with(port, _ease((t - 0.50) / 0.12))
	elif t > 0.70 and not _more():
		hand = port.interpolate_with(support, _ease((t - 0.70) / 0.30))
	if _shell:
		_shell.visible = t > 0.24 and t < 0.62
		var space := _xf(_shell.get_parent() as Node3D)
		_shell.transform = space.affine_inverse() * hand * port.affine_inverse() * space * _shell_rest
	return [hand, ""]
