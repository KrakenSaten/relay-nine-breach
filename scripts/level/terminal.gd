extends StaticBody3D
## Readable log terminal for environmental storytelling. In a level scene:
## an instance of scenes/components/terminal_*.tscn; set `title` and `lines`
## on the instance.

@export var title := "LOG"
## Array[String], not PackedStringArray: Godot 4.7.2 drops packed-array node
## properties when an export converts a text scene to binary.
@export var lines: Array[String] = []
## The text on the screen; shows the title.
@export var label: Label3D
var _read := false


func _ready() -> void:
	refresh()


## Show what the properties say (the title on the screen).
func refresh() -> void:
	if label:
		label.text = title + "\n> _"


func get_prompt(_p: Node) -> String:
	return "[F] READ " + title


func interact(_p: Node) -> void:
	Sfx.play("ui_click", -6.0)
	var text := "\n".join(lines)
	Game.say(text, maxf(7.0, text.length() * 0.045))      # long enough to read
	_read = true
