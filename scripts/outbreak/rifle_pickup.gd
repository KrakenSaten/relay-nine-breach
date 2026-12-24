extends StaticBody3D
## The security office's rifle, standing against the wall in its lock. Like the
## other finds (SuppressorPickup) it is on the interaction layer only.

signal taken

## Held by the control-wing lockdown until the mission lets go of it.
var locked := true


func _ready() -> void:
	collision_layer = 1 << 4
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.34, 0.95, 0.3)
	cs.shape = bs
	cs.position = Vector3(0, 0.48, 0.02)
	add_child(cs)
	var gun: Node3D = (load(WeaponDefs.WEAPONS.rifle.model) as PackedScene).instantiate()
	add_child(gun)
	# On its butt, the muzzle leaning on the wall behind (-Z).
	gun.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(80.0)), Vector3(0, 0.3, 0.05))
	MatLib.remap_scene(gun)


func get_prompt(_p: Node) -> String:
	return "SECURITY RIFLE - HELD BY THE LOCKDOWN" if locked else "[F] TAKE THE RIFLE"


func interact(_p: Node) -> void:
	if locked:
		Sfx.play_3d("door_locked", global_position + Vector3.UP * 0.5, -6.0)
		return
	taken.emit()
	queue_free()
