extends StaticBody3D
## Readable log terminal for environmental storytelling.

@export var title := "LOG"
## Array[String], not PackedStringArray: Godot 4.7.2 drops packed-array node
## properties when an export converts a text scene to binary.
@export var lines: Array[String] = []
var _read := false


func get_prompt(_p: Node) -> String:
	return "[F] READ " + title


func interact(_p: Node) -> void:
	Sfx.play("ui_click", -6.0)
	Game.say("\n".join(lines), 7.0)
	_read = true
