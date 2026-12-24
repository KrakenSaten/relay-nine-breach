extends StaticBody3D
## Generic hold-to-use station (terminal, lift call panel, valve...).

signal done
@export var prompt := "[HOLD F] USE"
@export var hold_time := 1.5
@export var active := true            # false -> no prompt (wrong mission stage)
@export var locked_text := ""         # shown instead of the prompt when blocked
@export var blocked := false
@export var once := true
## Not a machine: using it makes none of the interface's sounds.
@export var silent := false
var _progress := 0.0
var _tick := 0.0
var _done := false

func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	set_meta("surface", "metal")

func get_prompt(_p: Node) -> String:
	if not active or (_done and once):
		return ""
	if blocked:
		return locked_text
	return prompt

func hold(_p: Node, delta: float) -> float:
	if not active or blocked or (_done and once):
		return 0.0
	if delta < 0.0:
		_progress = 0.0
		return 0.0
	_progress += delta
	_tick -= delta
	if _tick <= 0.0 and not silent:
		_tick = 0.25
		Sfx.play("ui_hack_tick", -9.0)
	if _progress >= hold_time:
		_progress = 0.0
		_done = true
		if not silent:
			Sfx.play("ui_hack_done", -4.0)
		done.emit()
		return 1.0
	return _progress / hold_time

func reset_done() -> void:
	_done = false


## Checkpoint state: whether the station has been used.
func save_state() -> Dictionary:
	return {"done": _done}


func load_state(s: Dictionary) -> void:
	_done = s.get("done", _done)
