class_name CreditsScreen
extends Control
## Credits and licences: who made what, and the notices a distributed build
## must carry (the engine's licence, its third-party components, the game's
## third-party assets). The texts come from Legal, so they match the build.

signal closed

var _text: RichTextLabel


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	add_child(UIKit.blur_backdrop(0.78))
	var safe := MarginContainer.new()
	safe.set_anchors_preset(Control.PRESET_FULL_RECT)
	safe.add_theme_constant_override("margin_left", 110)
	safe.add_theme_constant_override("margin_right", 110)
	safe.add_theme_constant_override("margin_top", 58)
	safe.add_theme_constant_override("margin_bottom", 44)
	add_child(safe)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	safe.add_child(col)
	col.add_child(UIKit.label("RELAY NINE: BREACH  //  %s" % ProjectSettings.get_setting("application/config/version"), "mono", 13, UIKit.AMBER))
	col.add_child(UIKit.label("CREDITS", "display", 52, UIKit.INK))
	col.add_child(UIKit.spacer(14))
	col.add_child(UIKit.rule(0.0, 96.0))
	col.add_child(UIKit.spacer(22))
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 44)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	# Left: the short version.
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 480
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)
	var v := Engine.get_version_info()
	for pair in [
		["GAME", "Relay Nine Project"],
		["DESIGN, CODE, FACILITY, WEAPONS, TESLABOTS, SOUND", "Made for this project"],
		["ENGINE", "Godot Engine %s.%s.%s\nMIT licence" % [v.major, v.minor, v.patch]],
		["MODELS AND TEXTURES", "Poly Haven and its contributors\nCC0 1.0, credited in full on the right"],
	]:
		left.add_child(UIKit.label(pair[0], "mono", 13, UIKit.MUTED, true))
		left.add_child(UIKit.label(pair[1], "title", 20, UIKit.INK, true))
		left.add_child(UIKit.spacer(14))
	# Right: every notice in full.
	var panel := UIKit.panel(24.0)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(panel)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = false
	_text.selection_enabled = true
	_text.focus_mode = Control.FOCUS_ALL
	_text.add_theme_font_override("normal_font", UIKit.font("mono"))
	_text.add_theme_font_size_override("normal_font_size", 14)
	_text.add_theme_color_override("default_color", UIKit.BODY)
	_text.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var sb := _text.get_v_scroll_bar()
	sb.add_theme_stylebox_override("scroll", UIKit.box(Color(UIKit.LINE, 0.35), Color(0, 0, 0, 0), Vector4.ZERO, Vector4(3, 0, 3, 0)))
	for st in ["grabber", "grabber_highlight", "grabber_pressed"]:
		sb.add_theme_stylebox_override(st, UIKit.box(Color(UIKit.AMBER, 0.55 if st == "grabber" else 0.9)))
	panel.add_child(_text)
	col.add_child(UIKit.spacer(16))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	col.add_child(foot)
	var back_b := UIKit.button("BACK", back)
	back_b.name = "Back"
	foot.add_child(back_b)
	foot.add_child(UIKit.label("ESC", "mono", 13, UIKit.MUTED))


func open() -> void:
	if _text.text == "":
		_text.text = Legal.full_text()
	visible = true
	_text.scroll_to_line(0)
	UIKit.focus.call_deferred(_text)


func back() -> void:
	visible = false
	closed.emit()
