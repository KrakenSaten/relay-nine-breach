extends StaticBody3D
## An empty bottle standing about, to be taken along and thrown (Bottle). Like
## the suppressor (SuppressorPickup) it is on the interaction layer only: it
## stops no bullet and blocks no path.

signal taken

const Bottle := preload("res://scripts/outbreak/bottle.gd")


func _ready() -> void:
	collision_layer = 1 << 4
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.22, 0.34, 0.22)
	cs.shape = bs
	cs.position = Vector3(0, 0.16, 0)
	add_child(cs)
	add_child(Bottle.build())


func get_prompt(p: Node) -> String:
	return "[F] TAKE THE BOTTLE" if p.bottles < Player.MAX_BOTTLES else "NO ROOM FOR ANOTHER BOTTLE"


func interact(p: Node) -> void:
	if p.bottles >= Player.MAX_BOTTLES:
		return
	p.bottles += 1
	Sfx.play_3d("foley_cloth", global_position, -4.0, 0.1, 3.0)
	taken.emit()
	queue_free()
