extends Node3D
## Prints in the snow where someone has actually stepped, and the snow a boot carries
## in on a dry floor. The player, the infected and the robots report their steps
## through Fx.footstep(); nothing is laid out beforehand.
##
## Decals on the level's own geometry (render layer 1), like the blood in gore.gd.
## The pictures come from tools/surface/build_footprints.py: 0.30 x 0.60 m, toe up.

const PRINT := [preload("res://assets/decals/boot_l.png"), preload("res://assets/decals/boot_r.png")]
const PRINT_N := [preload("res://assets/decals/boot_l_normal.png"), preload("res://assets/decals/boot_r_normal.png")]
const DRAG := [preload("res://assets/decals/boot_drag_l.png"), preload("res://assets/decals/boot_drag_r.png")]
const DRAG_N := [preload("res://assets/decals/boot_drag_l_normal.png"), preload("res://assets/decals/boot_drag_r_normal.png")]
const TRACKED := [preload("res://assets/decals/boot_snow_l.png"), preload("res://assets/decals/boot_snow_r.png")]
const SIZE := Vector2(0.30, 0.60)
const MAX_PRINTS := 160         # the oldest is snowed over first
const OLD := 24                 # that many of the oldest are on their way out
const CARRIED := 9              # steps on a dry floor before the soles are clean
const MELTS := 45.0
const FADE_AT := 22.0
const FADE_LEN := 8.0

var _prints: Array[Decal] = []
var _next := 0
var _soles := {}                # instance id -> steps of snow left under the boots


func _init() -> void:
	name = "Footprints"


## A foot comes down at `at`. `ahead`: where the toe points. `left`: which foot.
## True if the ground is snow.
func step(who: CollisionObject3D, at: Vector3, ahead: Vector3, left: bool, drag := false, scale_by := 1.0) -> bool:
	ahead.y = 0.0
	if ahead.length() < 0.01:
		return false
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN * 0.5, 1)
	if who:
		q.exclude = [who.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or hit.normal.y < 0.7:
		return false
	var id := who.get_instance_id() if who else 0
	var i := 0 if left else 1
	if hit.collider.get_meta("surface", "") == "snow":
		_soles[id] = CARRIED
		_lay(DRAG[i] if drag else PRINT[i], DRAG_N[i] if drag else PRINT_N[i], hit.position, hit.normal, ahead, scale_by, 1.0)
		return true
	var carried: int = _soles.get(id, 0)
	if carried <= 0:
		return false
	_soles[id] = carried - 1
	var d := _lay(TRACKED[i], null, hit.position, hit.normal, ahead, scale_by, float(carried) / CARRIED)
	var t := d.create_tween()
	t.tween_property(d, "modulate:a", 0.0, MELTS)
	d.set_meta("tween", t)
	return false


func _lay(tex: Texture2D, bumps: Texture2D, pos: Vector3, normal: Vector3, ahead: Vector3, scale_by: float, strength: float) -> Decal:
	var d := _take()
	d.texture_albedo = tex
	d.texture_normal = bumps
	d.modulate = Color(1, 1, 1, strength)
	# On snow the box reaches up, since drifts lie higher than the ground that carries.
	var tall := 0.7 if bumps else 0.12
	d.size = Vector3(SIZE.x * scale_by, tall, SIZE.y * scale_by)
	var back := (normal * ahead.dot(normal) - ahead).normalized().rotated(normal, randf_range(-0.09, 0.09))
	d.global_transform = Transform3D(Basis(normal.cross(back), normal, back), pos + normal * (0.2 if bumps else 0.0))
	return d


func _take() -> Decal:
	if _prints.size() < MAX_PRINTS:
		var d := Decal.new()
		d.cull_mask = 1
		d.upper_fade = 0.05
		d.lower_fade = 0.05
		d.normal_fade = 0.4      # not up the walls the drifts lean on
		d.distance_fade_enabled = true
		d.distance_fade_begin = FADE_AT
		d.distance_fade_length = FADE_LEN
		add_child(d)
		_prints.append(d)
		return d
	var used := _prints[_next]
	_next = (_next + 1) % MAX_PRINTS
	for k in OLD:                # drifting over: weaker for every step taken since
		var o := _prints[(_next + k) % MAX_PRINTS]
		o.modulate.a = minf(o.modulate.a, float(k + 1) / OLD)
	if used.has_meta("tween"):
		(used.get_meta("tween") as Tween).kill()
		used.remove_meta("tween")
	return used
