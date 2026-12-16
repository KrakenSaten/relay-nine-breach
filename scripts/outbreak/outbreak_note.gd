class_name OutbreakNote
extends StaticBody3D
## SILENT OUTBREAK: something written, left behind. One sentence per
## artefact; reading it makes no noise.

@export var title := ""
@export_multiline var text := ""
var read := false


func _ready() -> void:
	collision_layer = 1 << 4
	collision_mask = 0


func get_prompt(_p: Node) -> String:
	return "[F] READ"


func interact(_p: Node3D) -> void:
	read = true
	Sfx.play_local("so_pickup_item", -14.0, 0.05)
	Game.say(title.to_upper() + "\n" + text, 7.0)
