extends StaticBody3D
## Destructible capacitor stack (shoot it).

signal destroyed
@export var hp := 420.0
var dead := false
@export_storage var intact: Node3D
@export_storage var broken: Node3D
@export_storage var glow: OmniLight3D

func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	set_meta("surface", "metal")

func get_prompt(_p: Node) -> String:
	return "" if dead else "CAPACITOR STACK - DESTROY IT"

func take_hit(dmg: float, pos: Vector3, _dir: Vector3, normal: Vector3) -> void:
	if dead:
		Fx.impact(pos, normal, "metal")
		return
	Fx.impact(pos, normal, "weak")
	Sfx.play_3d("capacitor_hit" if ResourceLoader.exists("res://assets/audio/capacitor_hit_0.wav") else "robot_weakpoint", pos, 0.0, 0.08, 6.0)
	hp -= dmg
	if glow:
		glow.light_energy = 2.0 + randf() * 3.0
	if hp <= 0.0:
		destroy()

func destroy(silent := false) -> void:
	if dead:
		return
	dead = true
	if intact: intact.visible = false
	if broken: broken.visible = true
	if glow: glow.visible = false
	if silent:
		return   # checkpoint restore: state only, no events
	var c := global_position + Vector3.UP * 1.3
	Fx.overload(c)
	Sfx.play_3d("capacitor_destroyed" if ResourceLoader.exists("res://assets/audio/capacitor_destroyed.wav") else "robot_death", c, 4.0, 0.0, 12.0)
	Game.emit_noise(c, 30.0, Game.player)
	destroyed.emit()
