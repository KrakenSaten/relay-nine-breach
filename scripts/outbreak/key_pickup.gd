extends StaticBody3D
## A key on a red tag, lying on a desk. Like the suppressor (SuppressorPickup)
## it is on the interaction layer only: it stops no bullet and blocks no path.

signal taken

@export var prompt := "[F] TAKE THE YARD KEY"


func _ready() -> void:
	collision_layer = 1 << 4
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.36, 0.24, 0.36)
	cs.shape = bs
	cs.position = Vector3(0, 0.1, 0)
	add_child(cs)
	var steel := MatLib.flat(Color(0.55, 0.55, 0.52), 0.9, 0.35)
	_part(Vector3(0.05, 0.006, 0.1), Vector3(0, 0.006, 0), MatLib.flat(Color(0.62, 0.05, 0.03), 0.0, 0.5, Color(0.5, 0.04, 0.02), 0.35))
	_part(Vector3(0.024, 0.004, 0.024), Vector3(0.0, 0.005, -0.068), steel)
	_part(Vector3(0.008, 0.004, 0.06), Vector3(0.0, 0.005, -0.108), steel)
	_part(Vector3(0.016, 0.004, 0.008), Vector3(0.008, 0.005, -0.13), steel)


func _part(size: Vector3, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	add_child(mi)


func get_prompt(_p: Node) -> String:
	return prompt


func interact(_p: Node) -> void:
	taken.emit()
	queue_free()
