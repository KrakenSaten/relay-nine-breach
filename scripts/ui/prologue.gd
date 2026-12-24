class_name Prologue
extends CanvasLayer
## The opening of a mission without a briefing (MissionDef.prologue): a few cards of text on
## black, read one after another. Any key or a click goes on, Escape skips the rest. Nothing
## moves in the level meanwhile. Shown once for each start from the menu, not after every
## death.

signal finished

const BLACK := Color(0.008, 0.012, 0.018)
const PICTURE_W := 1180.0
const LINE_FADE := 0.9
const LINE_GAP := 0.75
const KEEP := 1.6              # s before a card goes on by itself, besides the reading time
const PER_CHAR := 0.052

static var _seen := ""

var _cards: Array[String] = []
var _at := -1
var _box: VBoxContainer
var _shade: ColorRect
var _hint: Label
var _wind: AudioStreamPlayer
var _tw: Tween
var _full := false             # the whole card is on the screen
var _over := false


## Whether the opening of this mission is still to be shown.
static func due(def: MissionDef) -> bool:
	return not StoryDef.opening(def).is_empty() and _seen != def.id


## A new start from the menu shows it again.
static func forget() -> void:
	_seen = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 15
	_shade = ColorRect.new()
	_shade.color = BLACK
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_shade)
	_box = VBoxContainer.new()
	_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.add_theme_constant_override("separation", 20)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.add_child(_box)
	_hint = UIKit.label("ANY KEY   CONTINUE          ESC   SKIP", "mono", 13, UIKit.MUTED)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hint.offset_top = -72
	_hint.offset_bottom = -50
	_shade.add_child(_hint)


## The picture fills the right of the screen; the text keeps to the left of it.
func _lay_out(picture: Texture2D) -> void:
	var left := 160.0 if picture else 360.0
	_box.offset_left = left
	_box.offset_right = -PICTURE_W + 110.0 if picture else -left
	_hint.offset_left = left
	_hint.offset_right = left + 700.0
	if picture == null:
		return
	var r := TextureRect.new()
	r.texture = picture
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	r.offset_left = -PICTURE_W
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.12, 0.42])
	g.colors = PackedColorArray([BLACK, Color(BLACK, 0.86), Color(BLACK, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	var edge := TextureRect.new()
	edge.texture = t
	edge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.add_child(edge)
	_shade.add_child(r)
	_shade.move_child(r, 0)
	r.modulate = Color(0.82, 0.82, 0.82, 0.0)
	r.create_tween().tween_property(r, "modulate:a", 1.0, 3.0).set_trans(Tween.TRANS_SINE)


func play(def: MissionDef) -> void:
	_seen = def.id
	_cards = StoryDef.opening(def)
	_lay_out(def.prologue_image)
	get_tree().paused = true
	_wind = Sfx.loop_2d("wind_inside_loop", -4.0)
	_next()


func _next() -> void:
	_at += 1
	if _at >= _cards.size():
		_end()
		return
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_full = false
	if _tw:
		_tw.kill()
	_tw = create_tween()
	var text := _cards[_at]
	var lines := text.split("\n", false)
	for i in lines.size():
		# The first line of the first card is where and when.
		var head := _at == 0 and i == 0
		var l := UIKit.label(lines[i], "mono" if head else "body", 16 if head else 26, UIKit.AMBER if head else UIKit.INK, true)
		l.modulate.a = 0.0
		_box.add_child(l)
		_tw.tween_property(l, "modulate:a", 1.0, LINE_FADE)
		_tw.tween_interval(LINE_GAP)
	_tw.tween_callback(func(): _full = true)
	_tw.tween_interval(KEEP + text.length() * PER_CHAR)
	_tw.tween_callback(_next)


## The rest of the card at once; the next press goes on.
func _show_all() -> void:
	_tw.kill()
	for l in _box.get_children():
		l.modulate.a = 1.0
	_full = true
	_tw = create_tween()
	_tw.tween_interval(KEEP + _cards[_at].length() * PER_CHAR)
	_tw.tween_callback(_next)


func _input(event: InputEvent) -> void:
	if _at < 0 or _over:
		return
	var pressed: bool = (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) and event.is_pressed() and not event.is_echo()
	if not pressed:
		return
	get_viewport().set_input_as_handled()
	if event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		_end()
	elif _full:
		_next()
	else:
		_show_all()


func _end() -> void:
	if _over:
		return
	_over = true
	if _tw:
		_tw.kill()
	get_tree().paused = false
	finished.emit()
	_tw = create_tween()
	_tw.tween_property(_shade, "modulate:a", 0.0, 1.4)
	if _wind:
		_tw.parallel().tween_property(_wind, "volume_db", -50.0, 1.4)
	_tw.tween_callback(queue_free)


func _exit_tree() -> void:
	if is_instance_valid(_wind):
		_wind.queue_free()
