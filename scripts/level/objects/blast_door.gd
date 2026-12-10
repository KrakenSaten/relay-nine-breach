extends Node3D
## Sliding blast door (opens once, scripted).

@export var body: AnimatableBody3D
@export var slide := Vector3.RIGHT * 2.5
var opened := false
var _t := -1.0
@export_storage var _rest := Vector3.ZERO

## Loaded from a scene: the body exists already. Its saved position cannot be
## trusted (a body with sync_to_physics reads back its last physics position,
## which was still the origin when the scene was written), so place it at rest.
func _ready() -> void:
	if body and not opened:
		body.position = _rest


func setup(leaf: Node3D, size: Vector3, offset := Vector3.ZERO) -> void:
	body = AnimatableBody3D.new()
	body.collision_layer = 1
	body.sync_to_physics = true
	body.set_meta("surface", "metal")
	add_child(body)
	body.position = offset
	if leaf:
		body.add_child(leaf)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = Vector3(0, size.y * 0.5, 0)
	body.add_child(cs)
	_rest = offset   # with sync_to_physics the position reads back stale until the next tick

func open_now(instant := false) -> void:
	if opened:
		return
	opened = true
	if instant:
		body.position = _rest + slide
		return
	_t = 0.0
	Sfx.play_3d("blast_door_open" if ResourceLoader.exists("res://assets/audio/blast_door_open.wav") else "door_open", global_position + Vector3.UP * 1.5, 4.0, 0.0, 12.0)
	Fx.smoke(global_position + Vector3.UP * 0.4)
	Fx.smoke(global_position + Vector3(0.8, 0.4, 0))

func _physics_process(dt: float) -> void:
	if _t < 0.0:
		return
	_t += dt
	var k := clampf((_t - 0.6) / 2.6, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	body.position = _rest + slide * k
	if _t > 3.4:
		_t = -1.0

func bot_open(_bot: Node) -> void:
	pass   # robots cannot open a blast door

func is_open() -> bool:
	return opened


## Checkpoint state: whether the door has opened. An open door comes back open.
func save_state() -> Dictionary:
	return {"opened": opened}


func load_state(s: Dictionary) -> void:
	if s.get("opened", false):
		open_now(true)
