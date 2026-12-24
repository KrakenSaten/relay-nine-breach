extends StaticBody3D
## The lift's fuse: a hand's length of porcelain with brass at both ends. Like the
## other finds (SuppressorPickup) it is on the interaction layer only.

signal taken


func _ready() -> void:
	collision_layer = 1 << 4
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.36, 0.24, 0.36)
	cs.shape = bs
	cs.position = Vector3(0, 0.1, 0)
	add_child(cs)
	var brass := MatLib.flat(Color(0.55, 0.40, 0.16), 1.0, 0.35)
	_part(0.024, 0.11, 0.0, MatLib.flat(Color(0.80, 0.78, 0.70), 0.0, 0.25))
	for x in [-0.07, 0.07]:
		_part(0.026, 0.034, x, brass)
	for x in [-0.1, 0.1]:
		_part(0.009, 0.03, x, brass)


func _part(radius: float, length: float, x: float, mat: Material) -> void:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = length
	c.radial_segments = 20
	c.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.material_override = mat
	mi.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x, 0.027, 0.0))
	add_child(mi)


func get_prompt(_p: Node) -> String:
	return "[F] TAKE THE LIFT FUSE"


func interact(_p: Node) -> void:
	taken.emit()
	queue_free()
