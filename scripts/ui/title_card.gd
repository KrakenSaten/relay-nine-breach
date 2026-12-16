class_name TitleCard
extends CanvasLayer
## A mission that has no briefing starts behind this card (MissionDef
## title_card): a few lines of text on black, one at a time, then play. The
## player knows nothing; the card says where and when, not what to do.
##
## Any key or click after the first line skips to the end.

signal finished

const BONE := Color(0.86, 0.84, 0.78)
const EMBER := Color(0.82, 0.22, 0.16)

var _bg: ColorRect
var _box: VBoxContainer
var _hint: Label
var _lines: Array[Label] = []
var _t := 0.0
var _done := false
var _skip_ok := false


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bg = ColorRect.new()
	_bg.color = Color(0, 0, 0, 1)
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_bg)
	_box = VBoxContainer.new()
	_box.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_box.offset_left = 180
	_box.offset_top = -120
	_box.offset_right = 1400
	_box.offset_bottom = 160
	_box.add_theme_constant_override("separation", 14)
	add_child(_box)
	_hint = UIKit.label("", "mono", 13, UIKit.MUTED)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hint.offset_left = 180
	_hint.offset_top = -90
	_hint.offset_right = 900
	_hint.offset_bottom = -60
	_hint.modulate.a = 0.0
	add_child(_hint)


## Show `lines`: the first as the title, the second as its accent line, the
## rest as plain lines. An empty list ends at once.
func present(lines: Array[String]) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	if lines.is_empty():
		_finish()
		return
	for i in lines.size():
		var l: Label
		if i == 0:
			l = UIKit.label(lines[i], "display", 64, BONE)
		elif i == 1:
			l = UIKit.label(lines[i], "mono", 15, EMBER)
		else:
			l = UIKit.label(lines[i], "mono", 17, UIKit.BODY)
		l.modulate.a = 0.0
		_box.add_child(l)
		if i == 1:
			_box.add_child(UIKit.rule(0.0, 96.0))
		_lines.append(l)
	Sfx.play("so_title_hit", -4.0, 0.0)
	var tw := create_tween()
	for i in _lines.size():
		tw.tween_property(_lines[i], "modulate:a", 1.0, 1.1 if i == 0 else 0.7).set_trans(Tween.TRANS_SINE).set_delay(0.5 if i == 0 else 0.9)
	tw.tween_callback(func(): _skip_ok = true)
	tw.tween_callback(func():
		_hint.text = "PRESS ANY KEY"
		create_tween().tween_property(_hint, "modulate:a", 0.8, 0.6))


func _process(delta: float) -> void:
	_t += delta
	if _t > 1.2:
		_skip_ok = true
	# Nobody at the keys: begin on its own.
	if _t > 16.0 and not _done:
		_finish()


func _input(event: InputEvent) -> void:
	if _done or not _skip_ok:
		return
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed)
	if pressed:
		get_viewport().set_input_as_handled()
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	var tw := create_tween()
	for l in _lines:
		tw.parallel().tween_property(l, "modulate:a", 0.0, 0.5)
	tw.parallel().tween_property(_hint, "modulate:a", 0.0, 0.3)
	tw.tween_property(_bg, "color:a", 0.0, 1.6).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(queue_free)
	# Play starts as the black lifts.
	finished.emit()
