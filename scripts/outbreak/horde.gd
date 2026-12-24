extends Node
## The population of SILENT OUTBREAK and the one rule it lives by: sound moves
## through rooms.
##
##   A LOUD noise (LOUD or more: an unsuppressed shot, a kicked door, the
##   freight lift) brings every infected in that room and in every room next to
##   it, straight at the player. Rooms further away hear nothing of it.
##
##   Any other noise is heard as far as it carries in its own room, and less far
##   in the next one: through an open door about half, through a closed one a
##   quarter. Whoever hears it goes to look.
##
## Which rooms are neighbours comes from the level: its doors (Director.doors)
## and the open passages the mission names. The population is finite: it is
## placed at the start and nothing is spawned later.

signal alarm(room: String, count: int)

const Infected := preload("res://scripts/outbreak/infected.gd")
const Gore := preload("res://scripts/outbreak/gore.gd")
const LOUD := 25.0
const NEXT_OPEN := 0.55
const NEXT_CLOSED := 0.25
## How long a loud noise gives the player's position away (s).
const GIVEN_AWAY := 14.0
const CRY_RADIUS := 7.0
## [RECRUIT, OPERATOR, VETERAN]
const SENSE := [0.7, 1.0, 1.35]
const HEARING := [0.85, 1.0, 1.2]
const PACE := [0.92, 1.0, 1.08]
const BITE := [0.7, 1.0, 1.35]
const ATTACKERS := [1, 2, 3]

var all: Array = []
var by_id := {}
var _links := {}          # room -> {other room: Array of Door, empty = open passage}
## Room -> share of a quiet noise that is left there (wind, machinery). A loud
## noise is not covered by anything.
var masking := {}
## Rooms behind a locked door: nothing in them hears the rest of the level, and
## the other way round. The mission takes a room out when its door opens.
var sealed := []
## Robots are enemies too (Director.feud says it to the robots).
var feud := false
var quarrels := 0         # blows and shots that have fallen between them
var _director: Director
var _blood: Array[CPUParticles3D] = []
var _mist: Array[CPUParticles3D] = []
var _bi := 0
var gore: Gore


## `passages`: pairs of rooms that open into each other without a door.
func setup(director: Director, passages: Array) -> void:
	_director = director
	Infected.set_cold(0.0)
	for dd in director.doors:
		_link(dd.rooms[0], dd.rooms[1], dd.node)
	for p in passages:
		_link(p[0], p[1], null)
	Game.noise.connect(_on_noise)
	for i in 8:
		_blood.append(_make_blood())
		_mist.append(_make_mist())
	gore = Gore.new()
	add_child(gore)


func _link(a: String, b: String, door: Node) -> void:
	if a == "" or b == "" or a == b:
		return
	for pair in [[a, b], [b, a]]:
		if not _links.has(pair[0]):
			_links[pair[0]] = {}
		var to: Dictionary = _links[pair[0]]
		if door == null:
			to[pair[1]] = []                       # open: whatever doors there are besides do not matter
		elif not to.has(pair[1]):
			to[pair[1]] = [door]
		elif not (to[pair[1]] as Array).is_empty():
			(to[pair[1]] as Array).append(door)


func neighbours(room: String) -> Array:
	return (_links.get(room, {}) as Dictionary).keys()


## The room a point is in; in a doorway or a gap between rooms, the nearest one.
func room_of(pos: Vector3) -> String:
	var p := pos + Vector3.UP * 0.5
	var r := Game.room_at(p)
	if r != "":
		return r
	var best := 1e9
	for n in Game.rooms:
		var b: AABB = Game.rooms[n].aabb
		var d := p.distance_to(p.clamp(b.position, b.end))
		if d < best:
			best = d
			r = n
	return r


# ------------------------------------------------------------------ population
func add(id: String, pos: Vector3, face: Vector3, asleep: bool, look: int, parent: Node) -> Infected:
	var b := Infected.new()
	b.setup(self, id, asleep, look)
	parent.add_child(b)
	b.place(snap(pos) + Vector3(0, 0.05, 0), face)
	all.append(b)
	by_id[id] = b
	return b


## Somebody who died in an earlier chapter (StoryMemory).
func add_body(id: String, pos: Vector3, face: Vector3, look: int, parent: Node) -> Infected:
	var b := add(id, pos, face, false, look, parent)
	b.lay_dead()
	gore.pool(b.global_position)
	return b


func living() -> Array:
	return all.filter(func(b): return is_instance_valid(b) and not b.is_dead())


## For a checkpoint: who is still up, where, and whether it sleeps.
func save() -> Array:
	var out := []
	for b in living():
		out.append({"id": b.spawn_id, "pos": b.global_position, "asleep": b.state == Infected.S.SLEEP})
	return out


# ------------------------------------------------------------------ sound
func _on_noise(pos: Vector3, radius: float, source: Node) -> void:
	if not Game.is_active():
		return
	if source != null and source.is_in_group("infected"):
		return
	var here := room_of(pos)
	if feud and source is Teslabot and radius >= LOUD:
		# One of theirs going up: heard as far as a shot, but it says nothing of the player.
		for b in living():
			if b.room() == here or (b.room() in neighbours(here) and not (b.room() in sealed or here in sealed)):
				b.hear(pos, 0.8)
		return
	if radius >= LOUD:
		raise_alarm(pos, here)
		return
	for b in living():
		var reach := radius * float(HEARING[Difficulty.index()]) * _carry(here, b.room()) * float(masking.get(here, 1.0))
		var d: float = b.global_position.distance_to(pos)
		if reach > 0.0 and d < reach:
			b.hear(pos, 1.0 - d / reach)


## The share of a noise that reaches `to` from `from`.
func _carry(from: String, to: String) -> float:
	if from == to:
		return 1.0
	if from in sealed or to in sealed:
		return 0.0
	var links: Dictionary = _links.get(from, {})
	if not links.has(to):
		return 0.0
	var between: Array = links[to]
	if between.is_empty():
		return NEXT_OPEN
	for d in between:
		if (d as Door).is_open():
			return NEXT_OPEN
	return NEXT_CLOSED


## Everyone in this room and the rooms next to it comes.
func raise_alarm(pos: Vector3, here: String) -> int:
	var rooms := neighbours(here).filter(func(r): return not (r in sealed or here in sealed))
	rooms.append(here)
	var n := 0
	for b in living():
		if b.room() in rooms:
			var d: float = b.global_position.distance_to(pos)
			b.rouse(pos, GIVEN_AWAY, 0.15 + d * 0.02 + randf() * 0.4)
			n += 1
	alarm.emit(here, n)
	return n


## One that has found the player cries out; those close by in the same room
## come to see.
func on_cry(who: Node3D) -> void:
	var r: String = who.room()
	for b in living():
		if b != who and b.room() == r and b.global_position.distance_to(who.global_position) < CRY_RADIUS:
			b.hear(who.stimulus if who.stimulus != Vector3.ZERO else who.global_position, 0.7)


func on_died(who: Node3D) -> void:
	gore.pool(who.global_position)


# ------------------------------------------------------------------ services
func snap(p: Vector3) -> Vector3:
	return _director.snap(p)


func space() -> PhysicsDirectSpaceState3D:
	return _director.space()


func doors() -> Array:
	return _director.doors


func sense() -> float:
	return SENSE[Difficulty.index()]


func pace() -> float:
	return PACE[Difficulty.index()]


func bite() -> float:
	return BITE[Difficulty.index()]


## Few claw at once; the others crowd and wait their turn.
func may_attack(who: Node) -> bool:
	var n := 0
	for b in all:
		if b != who and is_instance_valid(b) and b.is_attacking():
			n += 1
	return n < int(ATTACKERS[Difficulty.index()])


func separation(who: Node3D) -> Vector3:
	var out := Vector3.ZERO
	for b in all:
		if b == who or not is_instance_valid(b) or b.is_dead():
			continue
		var off: Vector3 = who.global_position - b.global_position
		if absf(off.y) > 1.5:
			continue
		off.y = 0.0
		var l := off.length()
		if l < 1.0 and l > 0.01:
			out += off / l * (1.0 - l) * 2.2
	return out


# ------------------------------------------------------------------ blood
func _make_blood() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = 26
	p.lifetime = 0.6
	p.explosiveness = 0.95
	p.local_coords = false
	p.direction = Vector3(0, 0, -1)
	p.spread = 34.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.6
	p.gravity = Vector3(0, -8.0, 0)
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.3
	p.particle_flag_align_y = true          # drops drawn out along their way
	var q := SphereMesh.new()
	q.radius = 0.0055
	q.height = 0.034
	q.radial_segments = 6
	q.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.24, 0.02, 0.016)
	m.roughness = 0.15
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


## A short red haze at the wound.
func _make_mist() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = 6
	p.lifetime = 0.4
	p.explosiveness = 1.0
	p.local_coords = false
	p.direction = Vector3(0, 0, -1)
	p.spread = 30.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.1
	p.gravity = Vector3(0, -0.8, 0)
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0)])
	p.color_ramp = g
	var soft := Gradient.new()
	soft.colors = PackedColorArray([Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.25), Color(1, 1, 1, 0)])
	soft.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var t := GradientTexture2D.new()
	t.gradient = soft
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.22, 0.018, 0.014)
	m.albedo_texture = t
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.roughness = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.16)
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


## `dir`: the way the drops fly, back out of the wound.
func blood(pos: Vector3, dir: Vector3, amount: float) -> void:
	var p := _blood[_bi]
	var haze := _mist[_bi]
	haze.global_position = pos + dir * 0.05
	haze.restart()
	haze.emitting = true
	gore.hit(pos, -dir, amount)
	_bi = (_bi + 1) % _blood.size()
	p.global_position = pos
	if dir.length() > 0.01:
		var up := Vector3.UP if absf(dir.normalized().y) < 0.95 else Vector3.RIGHT
		p.global_transform.basis = Basis.looking_at(dir.normalized(), up)
	p.initial_velocity_max = 2.6 * amount
	p.restart()
	p.emitting = true
