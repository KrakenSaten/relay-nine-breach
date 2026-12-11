class_name UIKit
## The look the menus share: the briefing's palette and type, and the few
## controls built from them (menu entries, buttons, panels, the backdrop that
## blurs what is behind a screen).

const AMBER := Color(0.93, 0.7, 0.3)
const RED := Color(0.88, 0.3, 0.24)
const CYAN := Color(0.62, 0.86, 0.92)
const INK := Color(0.91, 0.92, 0.89)
const BODY := Color(0.7, 0.74, 0.73)
const MUTED := Color(0.47, 0.52, 0.53)
const LINE := Color(0.2, 0.24, 0.26)
const PANEL_BG := Color(0.016, 0.021, 0.025, 0.8)
const VOID := Color(0.016, 0.02, 0.024)

static var _fonts := {}
static var _shaders := {}


# ------------------------------------------------------------------ type
## "display" (condensed, for titles), "head", "title", "bold", "body",
## "label", "mono".
static func font(kind: String) -> Font:
	if _fonts.has(kind):
		return _fonts[kind]
	var f: Font
	match kind:
		"display": f = _var(600, 75, 3)
		"hero": f = _var(700, 75, 6)
		"head": f = _var(600, 100, 2)
		"title": f = _var(600, 100, 1)
		"bold": f = _var(700, 100, 0)
		"label": f = _var(500, 100, 1)
		"mono":
			var sm := SystemFont.new()
			sm.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "Courier New"])
			var mv := FontVariation.new()
			mv.base_font = sm
			mv.spacing_glyph = 1
			f = mv
		_: f = _var(350, 100, 0)
	_fonts[kind] = f
	return f


static func _var(weight: int, width: int, spacing: int) -> Font:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial"])
	var fv := FontVariation.new()
	fv.base_font = sf
	var ts := TextServerManager.get_primary_interface()
	fv.variation_opentype = {ts.name_to_tag("wght"): weight, ts.name_to_tag("wdth"): width}
	fv.spacing_glyph = spacing
	return fv


static func label(text: String, kind: String, size: int, col: Color, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


# ------------------------------------------------------------------ boxes
static func box(bg: Color, border := Color(0, 0, 0, 0), widths := Vector4.ZERO, margins := Vector4.ZERO) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.border_width_left = int(widths.x)
	s.border_width_top = int(widths.y)
	s.border_width_right = int(widths.z)
	s.border_width_bottom = int(widths.w)
	s.content_margin_left = margins.x
	s.content_margin_top = margins.y
	s.content_margin_right = margins.z
	s.content_margin_bottom = margins.w
	return s


static func panel(margin := 28.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(PANEL_BG, LINE, Vector4(1, 1, 1, 1), Vector4(margin, margin * 0.8, margin, margin * 0.8)))
	return p


static func spacer(h := 8.0, w := 0.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## A thin rule with an amber start, as under the briefing's headings.
static func rule(width := 0.0, accent := 80.0) -> Control:
	var r := Control.new()
	r.custom_minimum_size = Vector2(width, 2)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.draw.connect(func():
		r.draw_line(Vector2(0, 1), Vector2(r.size.x, 1), LINE, 1.0)
		r.draw_line(Vector2(0, 1), Vector2(minf(accent, r.size.x), 1), AMBER, 2.0))
	return r


# ------------------------------------------------------------------ buttons
## An ordinary button: outlined, amber on hover and focus. `selected` marks
## the current choice of a set.
static func button(text: String, cb: Callable, selected := false, size := 17) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", font("label"))
	b.add_theme_font_size_override("font_size", size)
	var m := Vector4(18, 9, 18, 9)
	var n := box(Color(AMBER, 0.14) if selected else Color(0.05, 0.06, 0.068, 0.85), AMBER if selected else LINE, Vector4(1, 1, 1, 1), m)
	var h := box(Color(AMBER, 0.1), Color(AMBER, 0.85), Vector4(1, 1, 1, 1), m)
	var p := box(Color(AMBER, 0.22), AMBER, Vector4(1, 1, 1, 1), m)
	var d := box(Color(0.04, 0.045, 0.05, 0.6), Color(LINE, 0.6), Vector4(1, 1, 1, 1), m)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", p)
	var f := box(Color(0, 0, 0, 0), Color(AMBER, 0.85), Vector4(1, 1, 1, 1), m)
	f.draw_center = false                # focus is an outline; the fill says "selected"
	b.add_theme_stylebox_override("focus", f)
	b.add_theme_stylebox_override("disabled", d)
	b.add_theme_color_override("font_color", INK if selected else BODY)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_focus_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_disabled_color", Color(MUTED, 0.6))
	b.pressed.connect(func():
		click()
		cb.call())
	b.focus_entered.connect(tick)
	b.mouse_entered.connect(func():
		if not b.disabled and b.focus_mode != Control.FOCUS_NONE:
			b.grab_focus())
	return b


## An entry of a menu list: large condensed type, an amber bar that grows in
## from the left on focus. `note` is a quiet second line of context.
static func entry(text: String, cb: Callable, note := "", size := 34) -> MenuEntry:
	var e := MenuEntry.new()
	e.setup(text, note, size)
	e.pressed.connect(func():
		click()
		cb.call())
	return e


## Give a control the keyboard focus if it can take it (deferred calls may
## arrive after the control has left the screen).
static func focus(c: Control) -> void:
	if is_instance_valid(c) and c.is_inside_tree() and c.is_visible_in_tree() and c.focus_mode != Control.FOCUS_NONE:
		c.grab_focus()


static func click() -> void:
	Sfx.play("ui_click", -8.0)


static func tick() -> void:
	Sfx.play("ui_hack_tick", -22.0, 0.05)


# ------------------------------------------------------------------ shaders
static func shader(code: String) -> ShaderMaterial:
	if not _shaders.has(code):
		var s := Shader.new()
		s.code = code
		_shaders[code] = s
	var m := ShaderMaterial.new()
	m.shader = _shaders[code]
	return m


## Full-screen rect that shows what is behind it blurred and darkened: the
## paused game behind the pause menu, the menu scene behind settings.
static func blur_backdrop(darken := 0.62, amount := 3.2) -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	var m := shader(BLUR_SHADER)
	m.set_shader_parameter("darken", darken)
	m.set_shader_parameter("lod", amount)
	r.material = m
	return r


const BLUR_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float darken = 0.62;
uniform float lod = 3.2;
void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * 6.0;
	vec3 c = textureLod(screen_tex, SCREEN_UV, lod).rgb * 0.4;
	c += textureLod(screen_tex, SCREEN_UV + vec2(px.x, px.y), lod).rgb * 0.15;
	c += textureLod(screen_tex, SCREEN_UV + vec2(-px.x, px.y), lod).rgb * 0.15;
	c += textureLod(screen_tex, SCREEN_UV + vec2(px.x, -px.y), lod).rgb * 0.15;
	c += textureLod(screen_tex, SCREEN_UV + vec2(-px.x, -px.y), lod).rgb * 0.15;
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(lum) * vec3(0.92, 1.0, 1.04), 0.35);
	vec2 v = (SCREEN_UV - 0.5) * vec2(1.5, 1.0);
	float vig = smoothstep(0.35, 1.05, length(v));
	c *= (1.0 - darken) * (1.0 - vig * 0.55);
	c += vec3(0.016, 0.02, 0.024) * darken;
	COLOR = vec4(c, 1.0);
}
"""


## Film grain, scanlines and a vignette over a whole screen; `side` darkens
## the left part so text over a 3D scene stays readable.
const GRADE_SHADER := """
shader_type canvas_item;
uniform float side = 0.0;
uniform float strength = 1.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = UV;
	vec2 v = (uv - 0.5) * vec2(1.35, 1.0);
	float vig = smoothstep(0.38, 1.0, length(v));
	float a = vig * 0.72;
	a = max(a, side * smoothstep(0.62, 0.0, uv.x) * 0.78);
	a = max(a, smoothstep(0.75, 1.0, uv.y) * 0.5);
	float scan = 0.5 + 0.5 * sin(uv.y * 1080.0 * 3.14159);
	a += scan * 0.035 * strength;
	float n = hash(floor(uv * vec2(1920.0, 1080.0) * 0.5) + fract(TIME * 13.0) * 61.0) - 0.5;
	vec3 col = vec3(0.016, 0.02, 0.024) + n * 0.045 * strength;
	COLOR = vec4(col, clamp(a + abs(n) * 0.05 * strength, 0.0, 1.0));
}
"""


## A menu entry (see UIKit.entry).
class MenuEntry extends Button:
	var _bar := 0.0
	var _to := 0.0
	var _note := ""

	func setup(p_text: String, note: String, size: int) -> void:
		text = p_text
		_note = note
		flat = true
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		focus_mode = Control.FOCUS_ALL
		add_theme_font_override("font", UIKit.font("display"))
		add_theme_font_size_override("font_size", size)
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = 26
		empty.content_margin_right = 26
		empty.content_margin_top = 7
		empty.content_margin_bottom = 7 + (18 if note != "" else 0)
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, empty)
		add_theme_color_override("font_color", UIKit.BODY)
		add_theme_color_override("font_hover_color", UIKit.INK)
		add_theme_color_override("font_focus_color", UIKit.INK)
		add_theme_color_override("font_pressed_color", UIKit.AMBER)
		add_theme_color_override("font_disabled_color", Color(UIKit.MUTED, 0.55))
		process_mode = Node.PROCESS_MODE_ALWAYS
		set_process(false)
		focus_entered.connect(func():
			UIKit.tick()
			_slide(1.0))
		focus_exited.connect(func(): _slide(0.0))
		mouse_entered.connect(func():
			if not disabled:
				UIKit.focus(self))

	func _slide(to: float) -> void:
		_to = to
		set_process(true)

	## Moved here, not by a Tween: the pause menu runs in a paused tree.
	func _process(delta: float) -> void:
		_bar = move_toward(_bar, _to, delta / 0.14)
		queue_redraw()
		if _bar == _to:
			set_process(false)

	func _draw() -> void:
		if _bar > 0.01:
			draw_rect(Rect2(0, 0, size.x * _bar, size.y), Color(UIKit.AMBER, 0.07 * _bar))
			draw_rect(Rect2(0, 0, 4, size.y), Color(UIKit.AMBER, _bar))
		if _note != "":
			draw_string(UIKit.font("mono"), Vector2(27, size.y - 9), _note, HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
				Color(UIKit.AMBER, 0.9) if _bar > 0.5 else UIKit.MUTED)
