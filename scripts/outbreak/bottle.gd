extends Node3D
## An empty bottle in the air (SILENT OUTBREAK). It breaks on the first thing it
## meets, and those who hear it go to where it broke, not to whoever threw it:
## the noise has no player behind it, and is far from loud enough to raise an
## alarm (Horde.LOUD).
##
## The flight is worked out by step(), which the aiming line uses too, so the
## bottle lands where the ring on the floor was.

const SPEED := 12.5
const LIFT := 0.16              # the throw goes a little above where the player looks
const GRAVITY := 11.0
const NOISE := 15.0             # m, in the room it breaks in; less through a door
const TICK := 1.0 / 60.0
const MAX_TIME := 4.0
## The level, and the hit areas of the infected.
const MASK := 1 | (1 << 3)

static var _glass: StandardMaterial3D
static var _label: StandardMaterial3D

var _vel := Vector3.ZERO
var _from := Vector3.ZERO
var _skip: Array[RID] = []
var _left := 0.0
var _age := 0.0
var _body: Node3D


## The bottle itself, standing on its foot. Also what lies about to be found.
static func build() -> Node3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.albedo_color = Color(0.16, 0.09, 0.03, 0.86)
		_glass.roughness = 0.07
		_glass.metallic_specular = 0.7
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_label = StandardMaterial3D.new()
		_label.albedo_color = Color(0.62, 0.55, 0.40)
		_label.roughness = 0.9
	var root := Node3D.new()
	_part(root, 0.034, 0.034, 0.155, 0.0775, _glass)
	_part(root, 0.0135, 0.034, 0.045, 0.1775, _glass)
	_part(root, 0.0125, 0.0135, 0.062, 0.231, _glass)
	_part(root, 0.0155, 0.0155, 0.012, 0.262, _glass)
	_part(root, 0.0346, 0.0346, 0.062, 0.085, _label)
	return root


static func _part(root: Node3D, top: float, bottom: float, height: float, y: float, mat: Material) -> void:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = 16
	c.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.material_override = mat
	mi.position.y = y
	root.add_child(mi)


## The speed of a throw along `look`, from somebody moving at `carried`.
static func launch(look: Vector3, carried: Vector3) -> Vector3:
	return (look + Vector3.UP * LIFT).normalized() * SPEED + Vector3(carried.x, 0.0, carried.z) * 0.5


## One step of the flight: {"pos", "vel"}, and "hit" (a ray result) if it ends here.
static func step(space: PhysicsDirectSpaceState3D, pos: Vector3, vel: Vector3, dt: float, skip: Array[RID]) -> Dictionary:
	var next_vel := vel + Vector3.DOWN * GRAVITY * dt
	var next := pos + (vel + next_vel) * 0.5 * dt
	var q := PhysicsRayQueryParameters3D.create(pos, next, MASK)
	q.collide_with_areas = true
	q.exclude = skip
	var hit := space.intersect_ray(q)
	# Rooms, triggers and sound zones are areas as well: only a body with a hit zone stops it.
	while not hit.is_empty() and hit.collider is Area3D and not hit.collider.has_meta("bot"):
		skip = skip.duplicate()
		skip.append(hit.rid)
		q.exclude = skip
		hit = space.intersect_ray(q)
	var out := {"pos": next, "vel": next_vel}
	if not hit.is_empty():
		out.pos = hit.position
		out["hit"] = hit
	return out


## Where a throw would end: {"points": PackedVector3Array, "hit": Dictionary}.
static func path(space: PhysicsDirectSpaceState3D, pos: Vector3, vel: Vector3, skip: Array[RID]) -> Dictionary:
	var points := PackedVector3Array([pos])
	var hit := {}
	var t := 0.0
	while t < MAX_TIME:
		var s := step(space, pos, vel, TICK, skip)
		pos = s.pos
		vel = s.vel
		points.append(pos)
		if s.has("hit"):
			hit = s.hit
			break
		t += TICK
	return {"points": points, "hit": hit}


## Call once it is in the tree.
func throw_from(pos: Vector3, vel: Vector3, skip: Array[RID]) -> void:
	global_position = pos
	_from = pos
	_vel = vel
	_skip = skip
	_body = build()
	_body.position.y = -0.12
	var pivot := Node3D.new()
	pivot.add_child(_body)
	add_child(pivot)
	_body = pivot
	_body.rotation = Vector3(-1.2, randf() * TAU, 0.0)


func _physics_process(dt: float) -> void:
	_age += dt
	if _age > MAX_TIME:
		queue_free()               # it flew out of the level
		return
	_body.rotate_object_local(Vector3.RIGHT, -13.0 * dt)
	# The same steps as the aiming line, whatever the physics rate is.
	_left += dt
	while _left >= TICK:
		_left -= TICK
		var s := step(get_world_3d().direct_space_state, global_position, _vel, TICK, _skip)
		_vel = s.vel
		global_position = s.pos
		if s.has("hit"):
			_break(s.hit)
			return


func _break(hit: Dictionary) -> void:
	set_physics_process(false)
	_body.visible = false
	var at: Vector3 = hit.position + hit.normal * 0.05
	Sfx.play_3d("glass_hit", at, 2.0, 0.06, 9.0, 1.35)
	_shards(at, hit.normal)
	_litter(at)
	# The one it strikes knows well enough where it came from.
	if hit.collider is Area3D:
		var body = hit.collider.get_meta("bot")
		if is_instance_valid(body) and body.has_method("rouse"):
			body.rouse(_from, 3.0, 0.1)
	Game.emit_noise(at, NOISE, self)
	get_tree().create_timer(1.6, false).timeout.connect(queue_free)


## What is left of it on the floor, for the rest of the mission.
func _litter(at: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var lying: Array[Transform3D] = []
	for i in 14:
		var from := at + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(0.03, 0.55) + Vector3.UP * 0.1
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 4.0, 1)
		var f := space.intersect_ray(q)
		if f.is_empty() or f.normal.y < 0.8:
			continue
		var turn := Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5 + randf_range(-0.12, 0.12))
		lying.append(Transform3D(turn.scaled(Vector3.ONE * randf_range(0.6, 2.2)), f.position + Vector3.UP * 0.004))
	if lying.is_empty():
		return
	var shard := PrismMesh.new()
	shard.size = Vector3(0.018, 0.024, 0.003)
	shard.material = _glass
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = shard
	mm.instance_count = lying.size()
	for i in lying.size():
		mm.set_instance_transform(i, lying[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 14.0
	get_parent().add_child(mi)
	mi.global_transform = Transform3D.IDENTITY


func _shards(at: Vector3, normal: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = 22
	p.lifetime = 1.1
	p.explosiveness = 1.0
	p.local_coords = false
	p.direction = normal
	p.spread = 62.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 3.4
	p.gravity = Vector3(0, -9.8, 0)
	p.angular_velocity_min = -500.0
	p.angular_velocity_max = 500.0
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.5
	var m := PrismMesh.new()
	m.size = Vector3(0.018, 0.024, 0.003)
	m.material = _glass
	p.mesh = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = at
	p.emitting = true
