extends StaticBody3D
## The suppressor, lying where the response team left it. Seen and picked up
## by hand; it stops no bullet and blocks no path (it is on the interaction
## layer only).

signal taken

const SCENE := "res://assets/models/attachments.glb"
const PART := "suppressor"

@export var prompt := "[F] TAKE THE SUPPRESSOR"


func _ready() -> void:
	collision_layer = 1 << 4
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.34, 0.24, 0.42)      # easier to look at than the can itself
	cs.shape = bs
	cs.position = Vector3(0, 0.1, 0)
	add_child(cs)
	var root := (load(SCENE) as PackedScene).instantiate()
	var part: Node3D = root.get_node_or_null(PART)
	if part:
		root.remove_child(part)
		part.owner = null
		part.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.022, 0.06))
		add_child(part)
		MatLib.remap_scene(part)
	root.free()


func get_prompt(_p: Node) -> String:
	return prompt


func interact(_p: Node) -> void:
	taken.emit()
	queue_free()
