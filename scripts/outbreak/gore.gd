extends Node3D
## Blood that stays, in SILENT OUTBREAK: on the wall behind a body that is hit, on
## the floor under it, the pool that spreads beneath one that is down, and what the
## night left behind before the player woke (dress()).
##
## All of it is decals on the level's own geometry (render layer 1): the infected
## and the player's hands are on other layers and are not painted. Doors move, so
## nothing is put on them.

const SPLATS := [preload("res://assets/decals/blood_splat_1.png"), preload("res://assets/decals/blood_splat_2.png"), preload("res://assets/decals/blood_splat_3.png")]
const POOLS := [preload("res://assets/decals/blood_pool_1.png"), preload("res://assets/decals/blood_pool_2.png")]
const SPRAYS := [preload("res://assets/decals/blood_spray_1.png"), preload("res://assets/decals/blood_spray_2.png")]
const SMEAR := preload("res://assets/decals/blood_smear_1.png")
const HAND := preload("res://assets/decals/blood_hand_1.png")
const MAX_FRESH := 48           # what the fight leaves; the oldest goes first
const FADE_AT := 20.0
const FADE_LEN := 6.0

var _fresh: Array[Decal] = []
var _next := 0
var _wet: Texture2D             # occlusion, roughness, metal of blood
var _dry: Texture2D


func _init() -> void:
	name = "Gore"
	_wet = _flat(Color(1.0, 0.16, 0.0))
	_dry = _flat(Color(1.0, 0.55, 0.0))


static func _flat(c: Color) -> Texture2D:
	var im := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	im.fill(c)
	return ImageTexture.create_from_image(im)


# ------------------------------------------------------------------ the fight
## A hit at `pos` that went `dir`: through the body onto what is behind it, and down.
func hit(pos: Vector3, dir: Vector3, amount: float) -> void:
	var w := _ray(pos, pos + dir.normalized() * (1.4 + 1.6 * amount))
	if not w.is_empty() and absf(w.normal.y) < 0.4:
		var s := randf_range(0.45, 0.8) * clampf(amount, 0.6, 1.4)
		_place(_take(), SPRAYS.pick_random(), _wet, w.position, w.normal, Vector3.DOWN, Vector2(s, s))
	var away := Vector3(dir.x, 0.0, dir.z).normalized() * randf_range(0.1, 0.6)
	var f := _ray(pos + away * 0.2, pos + away + Vector3.DOWN * 3.0)
	if not f.is_empty() and f.normal.y > 0.8:
		var s := randf_range(0.35, 0.7) * clampf(amount, 0.6, 1.4)
		_place(_take(), SPLATS.pick_random(), _wet, f.position, f.normal, _any_way(), Vector2(s, s))


## Blood runs out from under a body for a while.
func pool(pos: Vector3) -> void:
	var f := _ray(pos + Vector3.UP * 0.5, pos + Vector3.DOWN * 1.5)
	if f.is_empty() or f.normal.y < 0.8:
		return
	var d := _take()
	var s := randf_range(0.95, 1.45)
	_place(d, POOLS.pick_random(), _wet, f.position, f.normal, _any_way(), Vector2(0.15, 0.15))
	var t := d.create_tween()
	d.set_meta("tween", t)
	t.tween_interval(0.7)
	t.tween_property(d, "size", Vector3(s, 0.25, s), 11.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# ------------------------------------------------------------------ before the player woke
## Old blood where the infected are: `posts` = [position, asleep]. The same places in
## every run of the mission. Every surface is looked up, none is assumed.
func dress(posts: Array) -> void:
	var rng := RandomNumberGenerator.new()
	for i in posts.size():
		rng.seed = 7919 * (i + 1)
		var at: Vector3 = posts[i][0]
		var asleep: bool = posts[i][1]
		var f := _ray(at + Vector3.UP * 0.6, at + Vector3.DOWN * 1.0)
		if not f.is_empty() and f.normal.y > 0.8:
			var way := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
			if asleep:
				var s := rng.randf_range(1.1, 1.7)
				_place(_new(), POOLS[i % 2], _dry, f.position, f.normal, way, Vector2(s, s))
				if rng.randf() < 0.6:
					# It dragged itself here.
					var l := rng.randf_range(1.6, 2.6)
					var m := _ray(f.position + way * l * 0.62 + Vector3.UP * 0.6, f.position + way * l * 0.62 + Vector3.DOWN * 0.4)
					if not m.is_empty() and m.normal.y > 0.8 and absf(m.position.y - f.position.y) < 0.03:
						_place(_new(), SMEAR, _dry, m.position, m.normal, way.cross(Vector3.UP), Vector2(l, l * 0.375))
			elif rng.randf() < 0.65:
				var s := rng.randf_range(0.7, 1.3)
				_place(_new(), SPLATS[i % 3], _dry, f.position, f.normal, way, Vector2(s, s))
		# The nearest flat piece of wall, at the height of a hand
		var turn := rng.randf() * TAU
		var put := 0
		for k in 10:
			if put >= (1 if asleep else 2):
				break
			var dir := Vector3.FORWARD.rotated(Vector3.UP, turn + TAU * k / 10.0)
			var from := at + Vector3.UP * rng.randf_range(1.0, 1.5)
			var w := _flat_wall(from, dir, 4.5)
			if w.is_empty():
				continue
			put += 1
			if rng.randf() < 0.55:
				var s := rng.randf_range(0.30, 0.36)
				_place(_new(), HAND, _dry, w.position, w.normal, Vector3.DOWN.rotated(w.normal, rng.randf_range(-0.35, 0.35)), Vector2(s, s))
			else:
				var s := rng.randf_range(0.7, 1.2)
				_place(_new(), SPRAYS[k % 2], _dry, w.position, w.normal, Vector3.DOWN, Vector2(s, s))


## A wall with enough even surface around the point to carry a decal.
func _flat_wall(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var w := _ray(from, from + dir * reach)
	if w.is_empty() or absf(w.normal.y) > 0.05:
		return {}
	var n: Vector3 = w.normal
	var side := n.cross(Vector3.UP).normalized()
	for o in [side * 0.3, -side * 0.3, Vector3.UP * 0.35, Vector3.DOWN * 0.35]:
		var q: Vector3 = w.position + n * 0.2 + o
		var h := _ray(q, q - n * 0.4)
		if h.is_empty() or absf((h.position - w.position).dot(n)) > 0.02:
			return {}
	return w


# ------------------------------------------------------------------ decals
func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	var n: Node = h.get("collider")
	while n:
		if n is Door:
			return {}
		n = n.get_parent()
	return h


func _any_way() -> Vector3:
	return Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)


func _new() -> Decal:
	var d := Decal.new()
	d.cull_mask = 1
	d.upper_fade = 0.3
	d.lower_fade = 0.3
	d.distance_fade_enabled = true
	d.distance_fade_begin = FADE_AT
	d.distance_fade_length = FADE_LEN
	add_child(d)
	return d


func _take() -> Decal:
	if _fresh.size() < MAX_FRESH:
		_fresh.append(_new())
		return _fresh.back()
	var d := _fresh[_next]
	_next = (_next + 1) % MAX_FRESH
	if d.has_meta("tween"):
		(d.get_meta("tween") as Tween).kill()
		d.remove_meta("tween")
	return d


## `down`: where the lower edge of the picture points.
func _place(d: Decal, tex: Texture2D, orm: Texture2D, pos: Vector3, normal: Vector3, down: Vector3, size: Vector2) -> void:
	d.texture_albedo = tex
	d.texture_orm = orm
	d.size = Vector3(size.x, 0.25, size.y)
	var z := (down - normal * down.dot(normal)).normalized()
	d.global_transform = Transform3D(Basis(normal.cross(z), normal, z), pos)
