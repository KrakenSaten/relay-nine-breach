extends StaticBody3D
## Wall breaker panel. Shoot it or switch it off to black out its room:
## robots' sight range drops sharply in the dark (room-clearing opportunity).

## The room (a RoomVolume's room_name) this panel switches.
@export var room := ""
var hp := 50.0
var dead := false
@export var led: MeshInstance3D
## The plate above the panel; shows the room name.
@export var label: Label3D


func _ready() -> void:
	add_to_group("room_breaker")
	refresh()


## A restart from a checkpoint taken after this panel was destroyed: dead and
## dark again, without the sparks and the noise.
func restore_dead() -> void:
	dead = true
	hp = 0.0
	if led:
		led.visible = false


## Show what the properties say (the room name on the plate).
func refresh() -> void:
	if label:
		label.text = "BREAKER " + room.to_upper()


func get_prompt(_p: Node) -> String:
	return "" if dead else "[F] CUT POWER TO " + room.to_upper()


func interact(_p: Node) -> void:
	_kill(false)


func take_hit(dmg: float, pos: Vector3, _dir: Vector3, normal: Vector3) -> void:
	Fx.impact(pos, normal, "metal")
	if dead:
		return
	hp -= dmg
	if hp <= 0.0:
		_kill(true)


func _kill(shot: bool) -> void:
	if dead:
		return
	dead = true
	Game.set_room_lit(room, false)
	Fx.mini_arcs(global_position, 6, 0.5)
	Fx.smoke(global_position, -global_transform.basis.z)
	Sfx.play_3d("robot_zap", global_position, 2.0)
	Sfx.play_3d("robot_death", global_position, -8.0)
	Game.emit_noise(global_position, 14.0 if shot else 6.0, Game.player)
	Game.say("POWER CUT: " + room.to_upper() + " IS DARK", 2.5)
	if led:
		led.visible = false
