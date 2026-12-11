class_name LoadingScreen
extends CanvasLayer
## Covers the screen while GameRoot loads a level: the mission's title, what
## is being done, and how far along it is. It also covers the shader warm-up
## that follows the load, and says so in plain words when loading fails.
##
## The controls are part of scenes/game.tscn; this script only fills them.

@export var title: Label
@export var status: Label
@export var bar: ProgressBar

var _shown := 0.0


func begin(mission_title: String) -> void:
	visible = true
	title.text = mission_title.to_upper()
	# The menus' type and colours (the controls themselves are in the scene).
	title.add_theme_font_override("font", UIKit.font("display"))
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", UIKit.INK)
	status.add_theme_font_override("font", UIKit.font("mono"))
	status.add_theme_font_size_override("font_size", 14)
	status.add_theme_color_override("font_color", UIKit.AMBER)
	bar.add_theme_stylebox_override("background", UIKit.box(Color(UIKit.LINE, 0.8)))
	bar.add_theme_stylebox_override("fill", UIKit.box(UIKit.AMBER))
	bar.custom_minimum_size = Vector2(520, 3)
	progress("LOADING", 0.0)


## `fraction` is 0..1 over the whole start-up; it never moves backwards.
func progress(what: String, fraction: float) -> void:
	_shown = maxf(_shown, clampf(fraction, 0.0, 1.0))
	status.text = "%s   %d %%" % [what, int(round(_shown * 100.0))]
	bar.value = _shown * 100.0


func fail(text: String) -> void:
	visible = true
	status.text = "COULD NOT START\n" + text
	status.modulate = Color(1.0, 0.45, 0.35)
	bar.visible = false


## The game is ready: the briefing, or play, takes over.
func finish() -> void:
	queue_free()
