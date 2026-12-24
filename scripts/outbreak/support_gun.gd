extends Weapon
## The RN-60 support gun, found in the heavy weapons locker: belt-fed, slow to
## raise and heavy to carry. Carried, aimed and swayed by Weapon; its own are the
## belt that runs, the barrel that heats up, and the change of box under a cover
## that has to be opened.
##
## It is held steadier on one knee. A hot barrel throws its rounds wider, so
## short bursts pay; it never jams.

const HEAT_SHOT := 1.0 / 75.0       # of a full heat, per shot
const COOLING := 0.085              # per second
const HOT := 0.45                   # from here on the barrel glows and smokes
const HOT_SPREAD := 1.1             # degrees, at full heat
const KNEE := 0.62                  # recoil and spread on one knee
const COVER_ANGLE := -1.28
const FORE_END := Vector3(0.0, -0.018, -0.368)     # the middle of what the left hand holds

## The change of box, in parts of its whole time.
const T_LATCH := 0.10               # the hand is on the cover
const T_OPEN := 0.18
const T_GRAB := 0.29                # the hand is on the box
const T_OUT := 0.40
const T_IN := 0.60
const T_BELT := 0.68                # the new belt lies in the tray
const T_CLOSE := 0.80

var heat := 0.0

var _belt: Array = []               # [node, rest], nearest the chamber first
var _barrel_mat: BaseMaterial3D
var _smoke_t := 0.0


func setup(weapon_id: String, p: Node, att: Dictionary) -> void:
	super.setup(weapon_id, p, att)
	var cover := _find_prefixed(model, "feed_cover")
	if cover:
		_parts["cover"] = [cover, cover.transform]
	while true:
		var n := model.find_child("belt_%d" % _belt.size(), true, false) as Node3D
		if n == null:
			break
		_belt.append([n, n.transform])
	var barrel := model.find_child("barrel", true, false) as MeshInstance3D
	if barrel:
		var m := barrel.get_active_material(0) as BaseMaterial3D
		if m:
			_barrel_mat = m.duplicate()
			_barrel_mat.emission_enabled = true
			_barrel_mat.emission = Color(1.0, 0.2, 0.03)
			_barrel_mat.emission_energy_multiplier = 0.0
			barrel.set_surface_override_material(0, _barrel_mat)
	var hull := CylinderMesh.new()
	hull.top_radius = 0.0052
	hull.bottom_radius = 0.0058
	hull.height = 0.05
	hull.radial_segments = 8
	hull.material = (_shell_mesh as CylinderMesh).material
	_shell_mesh = hull


# ------------------------------------------------------------------ firing
func current_spread() -> float:
	var s := super.current_spread() + HOT_SPREAD * heat * heat
	return s * (KNEE if player.is_crouched() else 1.0)


func _shoot() -> void:
	var k: float = KNEE if player.is_crouched() else 1.0
	stats.recoil_v = def.recoil_v * k
	stats.recoil_h = def.recoil_h * k
	heat = minf(1.0, heat + HEAT_SHOT)
	super._shoot()


func _shot_audio(_supp: bool) -> void:
	var now := Game.now()
	_burst_n = _burst_n + 1 if now - _last_shot_t < 0.2 else 0
	_last_shot_t = now
	var cls: String = ROOM_CLASS.get(Game.room_at(player.global_position + Vector3.UP), "medium")
	Sfx.weapon_layer("support_close", -2.0, 0.025)
	Sfx.weapon_layer("support_mech", -8.0, 0.04)
	_blast(LV_PUNCH)
	Sfx.weapon_layer("shot_room_" + cls, LV_ROOM - minf(6.0, _burst_n * 0.8), 0.02)
	_wall_slaps(false, cls)


## It cools in the hand and on the back.
func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	heat = maxf(0.0, heat - COOLING * delta)


# ------------------------------------------------------------------ the change of box
## An open bolt: there is no round in the chamber to count.
func _finish_load() -> void:
	var take := mini(maxi(0, int(stats.mag) - ammo), reserve)
	ammo += take
	reserve -= take
	_reload_loaded = true
	ammo_changed.emit()


func _reload_step() -> void:
	_rl_event("open", T_LATCH + 0.01, "support_cover_open", "rifle_mag_release", -3.0)
	_rl_event("off", T_GRAB + 0.01, "support_box_off", "rifle_mag_release", -3.0)
	_rl_event("pouch", 0.44, "rifle_mag_pouch", "", -7.0)
	_rl_event("on", T_IN - 0.01, "support_box_on", "rifle_mag_seat", -2.0)
	_rl_event("belt", T_BELT - 0.05, "support_belt", "", -4.0)
	_rl_event("close", T_CLOSE - 0.02, "support_cover_close", "rifle_mag_seat", -2.0)
	if _reload_t >= T_CLOSE and not _reload_loaded:
		_finish_load()
	if _reload_empty:
		_rl_event("cock", 0.87, "support_cock", "rifle_charge_pull", -2.0)
	if mag_node:
		var away := 0.0
		if _reload_t < T_IN:
			away = smoothstep(T_GRAB, T_OUT, _reload_t) * (1.0 - smoothstep(T_IN - 0.13, T_IN, _reload_t))
		mag_node.transform = mag_rest.translated(Vector3(-0.10, -0.42, 0.06) * away)


## Held level and across the body, so that the tray under the cover is seen.
func _reload_pose(t: float) -> Array:
	var e := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.88, 1.0, t))
	var push := sin(clampf((t - T_CLOSE + 0.05) / 0.10, 0.0, 1.0) * PI)
	var pull := _cocking(t)
	return [Vector3(-0.10, 0.045, 0.05) * e + Vector3(0.0, -0.014, 0.0) * push + Vector3(0.0, 0.0, 0.022) * pull,
		Vector3(-0.12, 0.30, 0.10) * e + Vector3(-0.03, 0.0, 0.0) * push]


func _cocking(t: float) -> float:
	return clampf(1.0 - absf(t - 0.90) / 0.035, 0.0, 1.0) if _reload_empty else 0.0


## How far the cover is open, 0..1.
func _cover(t: float) -> float:
	return smoothstep(T_LATCH, T_OPEN, t) * (1.0 - smoothstep(T_CLOSE - 0.07, T_CLOSE, t))


func _animate_parts(delta: float) -> void:
	super._animate_parts(delta)
	var t := _reload_t if is_reloading() else -1.0
	if _parts.has("cover"):
		var c: Array = _parts.cover
		c[0].transform = (c[1] as Transform3D).rotated_local(Vector3.RIGHT, COVER_ANGLE * _cover(t) if t >= 0.0 else 0.0)
	if _parts.has("charging_handle"):
		var ch: Array = _parts.charging_handle
		ch[0].transform = (ch[1] as Transform3D).translated(Vector3(0, 0, 0.085 * _cocking(t)))
	_run_belt(t)
	_glow(delta)


## Each round moves up into the place of the one before it. The belt goes with
## its box, and ends where the rounds do.
func _run_belt(t: float) -> void:
	var left := ammo
	if t >= T_GRAB and t < T_BELT:
		left = 0
	elif t >= T_BELT and not _reload_loaded:
		left = mini(int(stats.mag), ammo + reserve)
	for i in _belt.size():
		var n: Node3D = _belt[i][0]
		n.visible = i < left
		if not n.visible:
			continue
		var rest: Transform3D = _belt[i][1]
		var from: Vector3 = (_belt[i + 1][1] as Transform3D).origin if i + 1 < _belt.size() else rest.origin + Vector3(0.0, -0.0148, 0.0)
		rest.origin = rest.origin.lerp(from, _cycle if t < 0.0 else 0.0)
		n.transform = rest


func _glow(delta: float) -> void:
	var hot := clampf((heat - HOT) / (1.0 - HOT), 0.0, 1.0)
	if _barrel_mat:
		_barrel_mat.emission_energy_multiplier = hot * hot * 2.2
	if hot <= 0.0 or _trigger_held_last:
		return
	_smoke_t -= delta
	if _smoke_t <= 0.0 and muzzle:
		_smoke_t = lerpf(0.7, 0.25, hot)
		Fx.smoke(muzzle.global_position, Vector3.UP)


## The support hold, turned round the bore from below to the left flank and over,
## with its middle at `at` in the space of `part`: how the hand meets the cover,
## the tray and the cocking handle.
func _round_to(support: Transform3D, part: Transform3D, at: Vector3, degrees: float) -> Transform3D:
	var held := transform.affine_inverse() * support
	held.origin -= FORE_END
	return part * Transform3D(Basis(Vector3.BACK, deg_to_rad(degrees)), at) * held


## The left hand: the cover, the box and the new one, the belt, the cover, and
## after an empty belt the cocking handle.
func _reload_left(support: Transform3D) -> Array:
	var v = _mag_hand_xf()
	if v == null or not _parts.has("cover"):
		return [support, ""]
	var box: Transform3D = v
	var latch := _round_to(support, _xf(_parts.cover[0]), Vector3(0.0, 0.006, 0.235), -95.0)
	var tray := _round_to(support, transform, Vector3(-0.012, 0.014, -0.15), -80.0)
	var t := _reload_t
	if t < T_LATCH:
		return [support.interpolate_with(latch, _ease(t / T_LATCH)), ""]
	if t < T_OPEN:
		return [latch, ""]
	if t < T_GRAB:
		return [latch.interpolate_with(box, _ease((t - T_OPEN) / (T_GRAB - T_OPEN))), ""]
	if t < T_IN + 0.01:
		return [box, ""]
	if t < T_BELT:
		return [box.interpolate_with(tray, _ease((t - T_IN - 0.01) / (T_BELT - T_IN - 0.01))), ""]
	if t < T_CLOSE - 0.06:
		return [tray.interpolate_with(latch, _ease((t - T_BELT) / (T_CLOSE - 0.06 - T_BELT))), ""]
	if t < T_CLOSE + 0.01:
		return [latch, ""]
	if _reload_empty and _parts.has("charging_handle"):
		var knob := _round_to(support, _xf(_parts.charging_handle[0]), Vector3(0.012, 0.03, 0.0), -115.0)
		if t < 0.865:
			return [latch.interpolate_with(knob, _ease((t - T_CLOSE - 0.01) / (0.865 - T_CLOSE - 0.01))), "fist"]
		if t < 0.92:
			return [knob, "fist"]
		return [knob.interpolate_with(support, _ease((t - 0.92) / 0.08)), ""]
	return [latch.interpolate_with(support, _ease((t - T_CLOSE - 0.01) / (0.97 - T_CLOSE))), ""]
