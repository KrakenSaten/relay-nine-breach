extends StaticBody3D
## A part of the arms locker that can be looked at and used: a key, the door,
## something on a shelf. What it says and does is the locker's (ArmsLocker).

var says := Callable()             # -> String
var does := Callable()             # (player)
var struck := Callable()           # (position, normal): a bullet; only where the body stops one


static func make(parent: Node3D, at: Vector3, size: Vector3, layer: int, text: Callable, act: Callable) -> StaticBody3D:
	var p = load("res://scripts/outbreak/locker_part.gd").new()
	p.says = text
	p.does = act
	p.collision_layer = layer
	p.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	p.add_child(cs)
	p.position = at
	parent.add_child(p)
	return p


func get_prompt(_p: Node) -> String:
	return says.call() if says.is_valid() else ""


func interact(p: Node) -> void:
	if does.is_valid():
		does.call(p)


func take_hit(_dmg: float, pos: Vector3, _dir: Vector3, normal: Vector3) -> void:
	if struck.is_valid():
		struck.call(pos, normal)
	else:
		Fx.impact(pos, normal, "metal")
