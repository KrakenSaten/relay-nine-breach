extends StaticBody3D
## A sheet of paper with an arms locker's code on it, held by a magnet. It can be
## read by looking at it; the key only makes the keypad remember.

signal read

var title := "ARMS LOCKER"
var code := ""
var known := false


func _ready() -> void:
	collision_layer = 1 << 4
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.2, 0.26, 0.04)
	cs.shape = bs
	add_child(cs)
	_sheet(Vector2(0.148, 0.21), Vector3.ZERO, MatLib.flat(Color(0.86, 0.83, 0.70), 0.0, 0.9))
	_sheet(Vector2(0.022, 0.022), Vector3(0.0, 0.092, 0.003), MatLib.flat(Color(0.62, 0.05, 0.03), 0.0, 0.4))
	_write(title + "\nNEW CODE", 0.055, 26)
	_write(code, 0.0, 74)
	_write("Do NOT write it\non the locker again.", -0.062, 18)


func _sheet(size: Vector2, at: Vector3, mat: Material) -> void:
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.position = at
	add_child(mi)


func _write(text: String, y: float, size: int) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.0007
	l.outline_size = 0
	l.shaded = true
	l.modulate = Color(0.05, 0.07, 0.2)
	l.position = Vector3(0.0, y, 0.002)
	add_child(l)


func get_prompt(_p: Node) -> String:
	return "" if known else "[F] READ THE NOTE"


func interact(_p: Node) -> void:
	if known:
		return
	known = true
	Sfx.play_3d("note_paper", global_position, -8.0, 0.05, 2.5)
	read.emit()
