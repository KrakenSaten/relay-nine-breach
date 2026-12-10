@tool
class_name CoverSource
extends Node3D
## An obstacle the squad AI can take cover behind: an axis-aligned box. The
## node's position is the box's low corner (smallest x, y and z); `size` is
## its extent. Cover points are generated around the four sides at load
## (Level.build_cover_points). Rotation and scale are ignored.
##
## The box is drawn in the editor only. Nothing is rendered in the game.

@export var size := Vector3(1.0, 1.0, 1.0):
	set(v):
		size = v
		_update_preview()

var _preview: MeshInstance3D


func aabb() -> AABB:
	return AABB(global_position, size)


func _ready() -> void:
	_update_preview()


func _update_preview() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	if _preview == null:
		_preview = MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.2, 0.8, 1.0, 0.18)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_preview.material_override = mat
		_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_preview, false, Node.INTERNAL_MODE_BACK)   # internal: never saved with the scene
	var bm := BoxMesh.new()
	bm.size = size
	_preview.mesh = bm
	_preview.position = size * 0.5
