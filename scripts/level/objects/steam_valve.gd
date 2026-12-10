extends "res://scripts/level/objects/hold_station.gd"
## Steam purge valve: floods a room with steam (robots' sight collapses).

@export var room := ""
@export var volume: FogVolume
@export var center := Vector3.ZERO
var cooldown := 0.0

func get_prompt(p: Node) -> String:
	if cooldown > 0.0:
		return "STEAM PURGE RECHARGING"
	return super.get_prompt(p)

func _process(dt: float) -> void:
	cooldown = maxf(0.0, cooldown - dt)
	if cooldown <= 0.0 and _done:
		_done = false
	var obscured: bool = Game.room_obscured(room)
	if volume:
		var target := 0.55 if obscured else 0.0
		var m: FogMaterial = volume.material
		m.density = move_toward(m.density, target, dt * (0.6 if obscured else 0.08))
		volume.visible = m.density > 0.01
	if obscured and randf() < dt * 6.0:
		Fx.smoke(center + Vector3(randf_range(-7, 7), randf_range(0.3, 3.0), randf_range(-9, 9)))


## Nothing about the valve is kept across a checkpoint: a restart finds it
## ready, whatever the cooldown was.
func save_state() -> Dictionary:
	return {}


func load_state(_s: Dictionary) -> void:
	pass
