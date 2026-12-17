class_name OutbreakHud
extends CanvasLayer
## SILENT OUTBREAK's interface, on top of the shared HUD (which shows the
## prompts and messages and keeps the damage vignette). Sparse on purpose:
##   * a small ring near the crosshair when the player makes noise
##     (tier 2 and up), sized by how loud it was;
##   * the equipment line: what is in hand, rounds, bottles, bandages;
##   * health as four segments, shown only when it changes;
##   * the objective when it changes, and while listening;
##   * LISTEN: the edges darken, and what is heard is written at the edge it
##     comes from (captions of the infected's voices);
##   * being grabbed: the struggle prompt and a red edge;
##   * F9 in a development build: every infected's state over its head.

const BONE := Color(0.88, 0.86, 0.8)
const EMBER := Color(0.85, 0.25, 0.18)
const DIM := Color(0.62, 0.62, 0.6)

var player: Player
var kit: OutbreakKit
var _root: Control
var _ring: Control
var _gear: Label
var _ammo: Label
var _obj: Label
var _seg: Control
var _edge: ColorRect
var _caps: Control
var _debug: Control
var _rings: Array = []      # [tier, age]
var _seg_t := 0.0
var _obj_t := 0.0
var _last_health := 100.0
var _caps_list: Array = []   # [text, screen dir (Vector2), age]
var _show_debug := false
var _gear_t := 6.0
var _last_gear := ""


func bind(p: Player) -> void:
	player = p
	kit = p.tools as OutbreakKit
	if kit:
		kit.changed.connect(func(): _gear_t = 5.0)
	Game.sound.connect(_on_sound)
	Game.objective_changed.connect(func(t, _pos):
		_obj.text = t
		_obj_t = 7.0)
	_last_health = p.health


func _ready() -> void:
	layer = 5
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_edge = ColorRect.new()
	_edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge.material = UIKit.shader("""
shader_type canvas_item;
uniform float listen = 0.0;
uniform float grab = 0.0;
uniform float t = 0.0;
void fragment() {
	vec2 d = UV - 0.5;
	float r = length(d * vec2(1.6, 1.0));
	float v = smoothstep(0.35, 0.95, r);
	vec3 col = mix(vec3(0.0), vec3(0.45, 0.02, 0.01), grab);
	float a = v * (0.55 * listen + grab * (0.55 + 0.25 * sin(t * 9.0)));
	COLOR = vec4(col, a);
}
""")
	_root.add_child(_edge)
	_ring = Control.new()
	_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	_root.add_child(_ring)
	_caps = Control.new()
	_caps.set_anchors_preset(Control.PRESET_FULL_RECT)
	_caps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caps.draw.connect(_draw_caps)
	_root.add_child(_caps)
	_debug = Control.new()
	_debug.set_anchors_preset(Control.PRESET_FULL_RECT)
	_debug.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_debug.draw.connect(_draw_debug)
	_root.add_child(_debug)
	_gear = UIKit.label("", "mono", 14, DIM)
	_gear.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_gear.offset_left = 44
	_gear.offset_top = -64
	_gear.offset_right = 900
	_gear.offset_bottom = -40
	_root.add_child(_gear)
	_ammo = UIKit.label("", "display", 30, BONE)
	_ammo.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_ammo.offset_left = -300
	_ammo.offset_right = -44
	_ammo.offset_top = -86
	_ammo.offset_bottom = -40
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_root.add_child(_ammo)
	_obj = UIKit.label("", "title", 18, BONE)
	_obj.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_obj.offset_left = -500
	_obj.offset_right = 500
	_obj.offset_top = 30
	_obj.offset_bottom = 60
	_obj.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_obj)
	_seg = Control.new()
	_seg.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_seg.offset_left = 44
	_seg.offset_top = -84
	_seg.offset_right = 300
	_seg.offset_bottom = -72
	_seg.draw.connect(_draw_seg)
	_root.add_child(_seg)


func _on_sound(_pos: Vector3, tier: float, kind: String, source: Node) -> void:
	if player == null:
		return
	if source == player and tier >= 1.9 and kind != "struggle":
		_rings.append([tier, 0.0])
	# Captions while listening: the voices and blows of the infected.
	if kit and kit.listening and source is Infected and kind in ["voice", "door"]:
		_caption("moan" if kind == "voice" else "battering", (source as Node3D).global_position)


func _caption(what: String, at: Vector3) -> void:
	var cam := player.camera
	var local := cam.global_transform.affine_inverse() * at
	var dir := Vector2(local.x, local.z).normalized()
	var where := ""
	if OutbreakAcoustics.instance:
		var o := OutbreakAcoustics.instance.obstruction(at)
		if o.x < -9.0:
			where = ", behind a wall"
		elif o.x < -1.0:
			where = ", beyond a door"
	_caps_list.append(["[" + what + where + "]", dir, 0.0])
	if _caps_list.size() > 4:
		_caps_list.pop_front()


func _process(delta: float) -> void:
	if player == null:
		return
	if Input.is_physical_key_pressed(KEY_F9) and OS.is_debug_build():
		if not _f9_was:
			_show_debug = not _show_debug
		_f9_was = true
	else:
		_f9_was = false
	for r in _rings:
		r[1] += delta
	_rings = _rings.filter(func(r): return r[1] < 0.9)
	for c in _caps_list:
		c[2] += delta
	_caps_list = _caps_list.filter(func(c): return c[2] < 3.5)
	# Equipment line: fades out unless something changed.
	var w := player.weapon()
	var hand := "KNIFE" if kit == null or kit.knife_out else ("P-12 SUPPRESSED" if kit.suppressor_fitted else "P-12")
	var parts: Array[String] = [hand]
	parts.append("LIGHT %s" % ("ON" if kit and kit.light_on else "OFF"))
	if kit and kit.bottles > 0:
		parts.append("BOTTLES %d" % kit.bottles)
	if kit and kit.meds > 0:
		parts.append("BANDAGES %d" % kit.meds)
	if kit and kit.knife_out and kit.pistol_found:
		parts.append("P-12 %d" % (w.ammo + w.reserve))
	if kit and kit.suppressor_found and not kit.suppressor_fitted:
		parts.append(("SUPPRESSOR - HOLD %s" % Settings.prompt("fire_mode")) if kit.pistol_found else "SUPPRESSOR")
	if kit and kit.key_found:
		parts.append("LIFT KEY")
	var gear := "    ".join(parts)
	if gear != _last_gear:
		_last_gear = gear
		_gear_t = 5.0
	_gear.text = gear
	var listening := kit != null and kit.listening
	_gear_t -= delta
	_gear.modulate.a = clampf(_gear_t, 0.0, 1.0) * 0.9 + (0.5 if listening else 0.0)
	# Rounds: while the pistol is in hand or reloading, or when there are none.
	var show_ammo := kit != null and not kit.knife_out
	_ammo.visible = show_ammo
	if show_ammo:
		_ammo.text = "RELOADING" if w.is_reloading() else "%d  /  %d" % [w.ammo, w.reserve]
		_ammo.add_theme_color_override("font_color", EMBER if w.ammo == 0 else BONE)
	# Objective: when it changes, and while listening.
	_obj_t -= delta
	_obj.modulate.a = maxf(clampf(_obj_t, 0.0, 1.0), 0.85 if listening else 0.0)
	# Health segments: on damage or healing.
	if absf(player.health - _last_health) > 0.5:
		if player.health < _last_health - 0.5 or player.health > _last_health + 5.0:
			_seg_t = 3.5
		_last_health = player.health
	_seg_t -= delta
	_seg.modulate.a = clampf(_seg_t, 0.0, 1.0)
	var sm: ShaderMaterial = _edge.material
	sm.set_shader_parameter("listen", kit._listen_k if kit else 0.0)
	sm.set_shader_parameter("grab", 1.0 if kit and kit.grabbed_by != null else 0.0)
	sm.set_shader_parameter("t", Time.get_ticks_msec() / 1000.0)
	_ring.queue_redraw()
	_seg.queue_redraw()
	_caps.queue_redraw()
	_debug.visible = _show_debug
	if _show_debug:
		_debug.queue_redraw()


var _f9_was := false


func _draw_ring() -> void:
	var c := _ring.size / 2.0
	for r in _rings:
		var tier: float = r[0]
		var age: float = r[1]
		var k := age / 0.9
		var rad := 10.0 + tier * 7.0 + k * 10.0
		var a := (1.0 - k) * clampf((tier - 1.5) / 2.0, 0.25, 0.85)
		var col := BONE if tier < 3.5 else EMBER
		col.a = a
		_ring.draw_arc(c, rad, 0.0, TAU, 48, col, 1.5, true)


func _draw_seg() -> void:
	if player == null:
		return
	var seg: float = float(player.kit.get("health_segment", 25.0))
	var n := int(round(100.0 / seg))
	for i in n:
		var lo := i * seg
		var fill := clampf((player.health - lo) / seg, 0.0, 1.0)
		var r := Rect2(Vector2(i * 46.0, 0), Vector2(40, 6))
		_seg.draw_rect(r, Color(0, 0, 0, 0.5))
		_seg.draw_rect(Rect2(r.position, Vector2(40 * fill, 6)), EMBER if player.health < 35.0 else BONE)


func _draw_caps() -> void:
	var c := _caps.size / 2.0
	var font := UIKit.font("mono")
	for e in _caps_list:
		var dir: Vector2 = e[1]
		var age: float = e[2]
		var p := c + Vector2(dir.x, dir.y) * Vector2(c.x * 0.55, c.y * 0.55)
		var a := clampf(3.5 - age, 0.0, 1.0) * 0.85
		var txt: String = e[0]
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		_caps.draw_string(font, p - Vector2(w * 0.5, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.9, 0.88, 0.82, a))


## Developer view: each infected's state, agitation and awareness; the last
## sound's reach per room.
func _draw_debug() -> void:
	var cam := player.camera
	var font := UIKit.font("mono")
	for u in get_tree().get_nodes_in_group("infected"):
		var i := u as Infected
		var at := i.global_position + Vector3.UP * 2.1
		if cam.is_position_behind(at):
			continue
		var sp := cam.unproject_position(at)
		var col := Color(0.6, 0.9, 0.6) if i.state in [Infected.S.IDLE, Infected.S.FEED, Infected.S.DORMANT] else (Color(1, 0.8, 0.3) if i.state in [Infected.S.ORIENT, Infected.S.INVESTIGATE, Infected.S.SEARCH, Infected.S.BATTER] else Color(1, 0.3, 0.25))
		_debug.draw_string(font, sp, i.describe(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
	var ac := OutbreakAcoustics.instance
	if ac and not ac.last_event.is_empty():
		var y := 140.0
		_debug.draw_string(font, Vector2(30, y), "last sound: %s tier %.1f in %s" % [ac.last_event.kind, ac.last_event.tier, ac.last_event.src], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.8, 0.85, 0.9))
		for r in ac.last_event.prop:
			y += 16.0
			var e: Dictionary = ac.last_event.prop[r]
			_debug.draw_string(font, Vector2(30, y), "  %-12s loss %.2f  dist %4.1f  -> %.2f" % [r, e.loss, e.dist, float(ac.last_event.tier) - float(e.loss) - OutbreakAcoustics.distance_loss(e.dist)], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.7, 0.75, 0.8))
