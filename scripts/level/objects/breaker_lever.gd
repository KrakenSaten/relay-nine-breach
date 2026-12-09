extends "res://scripts/level/objects/hold_station.gd"
## Main breaker: a hold station that throws a lever and lights lamps.

@export_storage var lever: Node3D
@export_storage var lamp_on: Node3D
@export_storage var lamp_off: Node3D
var thrown := false
var _a := 0.0

func throw_now(instant := false) -> void:
	thrown = true
	_done = true
	if instant:
		_a = 1.0
	if lamp_on: lamp_on.visible = true
	if lamp_off: lamp_off.visible = false

func _process(dt: float) -> void:
	if thrown and _a < 1.0:
		_a = minf(1.0, _a + dt * 4.0)
		if _a >= 1.0:
			Fx.mini_arcs(global_position + Vector3.UP * 0.2, 4, 0.4)
	if lever:
		lever.rotation.x = deg_to_rad(lerpf(-45.0, 45.0, _a))
