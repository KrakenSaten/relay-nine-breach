class_name SettingsScreen
extends Control
## The settings screen: display, graphics, audio and controls. Used by the
## main menu and by the pause menu; it sits over whatever is behind it, which
## shows through blurred, so a graphics change is seen as it is made.
##
## Every change is applied at once and saved by Settings shortly after; there
## is nothing to confirm and no way to leave that loses a change.

signal closed

const TABS := ["DISPLAY", "GRAPHICS", "AUDIO", "CONTROLS", "DATA"]
const GROUPS := ["display", "graphics", "audio", "controls", "data"]
const DETAIL_TEXT := {
	"shadows": ["Shadow quality", "Resolution and softness of the shadows cast by lamps. Ultra uses a larger shadow atlas."],
	"ao": ["Ambient occlusion", "Contact shading in corners and under equipment."],
	"gi": ["Global illumination", "Light bouncing between surfaces. High traces more rays and adds screen-space indirect light. The most expensive option on this list."],
	"reflections": ["Reflections", "Screen-space reflections on wet floors and bare metal."],
	"fog": ["Volumetric fog", "Light shafts and haze in the air. Simple replaces them with flat distance fog."],
	"aa": ["Anti-aliasing", "TAA is the smoothest, FXAA the cheapest. With render scale below 100 %, FSR 2 does the anti-aliasing itself."],
}

var tab := 0
var _rows: Array = []
var _list: VBoxContainer
var _scroll: ScrollContainer
var _tab_buttons: Array = []
var _info_title: Label
var _info_body: Label
var _info_extra: Label
var _status: Label
var _reset: Button
var _capture := {}
var _capture_box: Control
var _capture_action: Label
var _focus_row: Row


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	_build()
	Settings.bindings_changed.connect(_refresh)


# ------------------------------------------------------------------ open / close
func open(p_tab := -1) -> void:
	if p_tab >= 0:
		tab = p_tab
	visible = true
	_status.text = ""
	_show_tab(tab)


## Leave the screen (the host calls this for Esc). Cancels a key capture
## instead if one is running.
func back() -> void:
	if not _capture.is_empty():
		_end_capture()
		return
	Settings.flush()
	visible = false
	closed.emit()


func capturing() -> bool:
	return not _capture.is_empty()


# ------------------------------------------------------------------ layout
func _build() -> void:
	add_child(UIKit.blur_backdrop(0.74))
	var safe := MarginContainer.new()
	safe.set_anchors_preset(Control.PRESET_FULL_RECT)
	safe.add_theme_constant_override("margin_left", 110)
	safe.add_theme_constant_override("margin_right", 110)
	safe.add_theme_constant_override("margin_top", 58)
	safe.add_theme_constant_override("margin_bottom", 44)
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(safe)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	safe.add_child(col)
	# Header
	var head := HBoxContainer.new()
	col.add_child(head)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	head.add_child(hv)
	hv.add_child(UIKit.label("SYSTEM  //  CONFIGURATION", "mono", 13, UIKit.AMBER))
	hv.add_child(UIKit.label("SETTINGS", "display", 52, UIKit.INK))
	var grow := Control.new()
	grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(grow)
	var note := UIKit.label("CHANGES APPLY AT ONCE AND ARE SAVED", "mono", 13, UIKit.MUTED)
	note.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(note)
	col.add_child(UIKit.spacer(18))
	# Tabs
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	col.add_child(tabs)
	for i in TABS.size():
		var b := TabButton.new()
		b.setup(TABS[i])
		var ti := i
		b.pressed.connect(func():
			UIKit.click()
			_show_tab(ti))
		tabs.add_child(b)
		_tab_buttons.append(b)
	var th := UIKit.label("Q  /  E", "mono", 13, UIKit.MUTED)
	th.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	th.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tabs.add_child(th)
	col.add_child(UIKit.rule(0.0, 0.0))
	col.add_child(UIKit.spacer(18))
	# Body
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 44)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	var sb := _scroll.get_v_scroll_bar()
	sb.add_theme_stylebox_override("scroll", UIKit.box(Color(UIKit.LINE, 0.35), Color(0, 0, 0, 0), Vector4.ZERO, Vector4(3, 0, 3, 0)))
	for st in ["grabber", "grabber_highlight", "grabber_pressed"]:
		sb.add_theme_stylebox_override(st, UIKit.box(Color(UIKit.AMBER, 0.55 if st == "grabber" else 0.9)))
	body.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 0)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	var info := UIKit.panel(26.0)
	info.custom_minimum_size = Vector2(470, 0)
	info.size_flags_vertical = Control.SIZE_FILL
	body.add_child(info)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 12)
	info.add_child(iv)
	_info_title = UIKit.label("", "head", 21, UIKit.INK, true)
	iv.add_child(_info_title)
	iv.add_child(UIKit.rule(0.0, 56.0))
	_info_body = UIKit.label("", "body", 17, UIKit.BODY, true)
	iv.add_child(_info_body)
	_info_extra = UIKit.label("", "mono", 14, UIKit.CYAN, true)
	iv.add_child(_info_extra)
	col.add_child(UIKit.spacer(16))
	# Footer
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	col.add_child(foot)
	var back_b := UIKit.button("BACK", back)
	back_b.name = "Back"
	foot.add_child(back_b)
	var esc := UIKit.label("ESC", "mono", 13, UIKit.MUTED)
	foot.add_child(esc)
	_status = UIKit.label("", "mono", 14, UIKit.AMBER)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.clip_text = true
	foot.add_child(_status)
	_reset = UIKit.button("RESET TO DEFAULTS", _reset_tab)
	foot.add_child(_reset)
	_build_capture()


func _build_capture() -> void:
	_capture_box = ColorRect.new()
	(_capture_box as ColorRect).color = Color(0.0, 0.0, 0.0, 0.72)
	_capture_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_capture_box.mouse_filter = Control.MOUSE_FILTER_STOP
	_capture_box.visible = false
	add_child(_capture_box)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capture_box.add_child(cc)
	var p := UIKit.panel(44.0)
	p.add_theme_stylebox_override("panel", UIKit.box(Color(0.02, 0.026, 0.03, 0.97), UIKit.AMBER, Vector4(1, 1, 1, 1), Vector4(64, 40, 64, 40)))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var a := UIKit.label("PRESS A KEY OR MOUSE BUTTON", "mono", 14, UIKit.AMBER)
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(a)
	_capture_action = UIKit.label("", "display", 44, UIKit.INK)
	_capture_action.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_capture_action)
	var c := UIKit.label("ESC  CANCEL", "mono", 13, UIKit.MUTED)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(c)


# ------------------------------------------------------------------ tabs
func _show_tab(i: int) -> void:
	tab = clampi(i, 0, TABS.size() - 1)
	for k in _tab_buttons.size():
		_tab_buttons[k].set_active(k == tab)
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_rows.clear()
	_focus_row = null
	match tab:
		0: _tab_display()
		1: _tab_graphics()
		2: _tab_audio()
		3: _tab_controls()
		4: _tab_data()
	_reset.text = "RESET %s TO DEFAULTS" % TABS[tab]
	_scroll.scroll_vertical = 0
	_refresh()
	if not _rows.is_empty():
		UIKit.focus.call_deferred(_rows[0])


func _reset_tab() -> void:
	Settings.reset_group(GROUPS[tab])
	_status.text = "%s RESTORED TO DEFAULTS" % TABS[tab]
	_refresh()


func _tab_display() -> void:
	_choice("Window mode",
		"Borderless fills the screen and switches to other windows instantly. Fullscreen takes the display exclusively. F11 or Alt+Enter toggles between windowed and borderless at any time.",
		func(): return Settings.WINDOW_MODES,
		func(): return Settings.window_mode,
		func(i): Settings.window_mode = i; Settings.touch())
	var res := _choice("Resolution",
		"Size of the game window. In borderless and fullscreen the game always puts out the display's own resolution; use render scale (Graphics) to render fewer pixels.",
		func(): return Settings.resolutions().map(func(r): return "%d × %d" % [r.x, r.y]),
		func(): return Settings.resolutions().find(Settings.resolution),
		func(i): Settings.resolution = Settings.resolutions()[i]; Settings.touch())
	res.enabled = func(): return Settings.window_mode == Settings.WindowMode.WINDOWED
	res.text_override = func():
		if Settings.window_mode == Settings.WindowMode.WINDOWED:
			return ""
		var s := Settings.screen_size()
		return "NATIVE  %d × %d" % [s.x, s.y]
	_toggle("V-Sync",
		"Synchronises frames with the display. Removes tearing; adds a little input delay.",
		func(): return Settings.vsync,
		func(v): Settings.vsync = v; Settings.touch())
	_choice("Frame-rate limit",
		"Caps the frame rate. Useful with V-Sync off to keep the graphics card cool and quiet.",
		func(): return Settings.FPS_LIMITS.map(func(f): return "Unlimited" if f == 0 else "%d FPS" % f),
		func(): return maxi(0, Settings.FPS_LIMITS.find(Settings.fps_limit)),
		func(i): Settings.fps_limit = Settings.FPS_LIMITS[i]; Settings.touch())
	_slider("Field of view",
		"Horizontal breadth of the view, in degrees. Aiming down sights narrows it by the optic's magnification.",
		70, 110, 1,
		func(): return Settings.fov,
		func(v): Settings.fov = v; Settings.mark(),
		func(v): return "%d°" % int(v))
	_toggle("Camera motion",
		"The view moves a little with each stride and leans into strafes. Off keeps the camera level; the weapon still moves in the hands.",
		func(): return Settings.view_bob,
		func(v): Settings.view_bob = v; Settings.mark())
	_toggle("Frame-rate counter",
		"Shows frames per second and frame time in the corner. F3 toggles it during play.",
		func(): return Settings.show_fps,
		func(v): Settings.show_fps = v; Settings.mark())


func _tab_graphics() -> void:
	var preset := _choice("Quality preset",
		"Sets every option below at once. Changing a single option afterwards makes the preset Custom.",
		func(): return Settings.PRESETS,
		func(): return Settings.quality,
		func(i): Settings.set_quality(i); Settings.touch())
	preset.text_override = func(): return "CUSTOM" if Settings.is_custom() else ""
	var scale := _slider("Render scale",
		"Share of the output resolution the 3D scene is rendered at. Below 100 % the picture is rebuilt with FSR 2: much faster, slightly softer.",
		50, 100, 5,
		func(): return Settings.render_scale * 100.0,
		func(v): Settings.render_scale = v / 100.0; Settings.touch(),
		func(v): return "%d %%" % int(v))
	scale.extra = func():
		var r := Settings.render_size()
		var o := Settings.output_size()
		var t := "3D RENDERED AT %d × %d\nOUTPUT %d × %d" % [r.x, r.y, o.x, o.y]
		if Settings.effective_scale() < Settings.render_scale - 0.001:
			t += "\nTHE LOW PRESET CAPS RENDER SCALE AT %d %%" % int(Settings.LOW_SCALE_CAP * 100.0)
		return t
	_header("DETAIL")
	for key in ["shadows", "ao", "gi", "reflections", "fog", "aa"]:
		var k: String = key
		_choice(DETAIL_TEXT[k][0], DETAIL_TEXT[k][1],
			func(): return Settings.DETAIL[k],
			func(): return Settings.detail[k],
			func(i): Settings.set_detail(k, i))


func _tab_audio() -> void:
	var pct := func(v): return "%d %%" % int(v)
	_slider("Master volume", "Everything.", 0, 100, 1,
		func(): return Settings.master_volume * 100.0,
		func(v): Settings.master_volume = v / 100.0; Settings.apply_audio(); Settings.mark(), pct)
	_slider("Effects", "Weapons, impacts, footsteps, machines and the Teslabots.", 0, 100, 1,
		func(): return Settings.effects_volume * 100.0,
		func(v): Settings.effects_volume = v / 100.0; Settings.apply_audio(); Settings.mark(), pct)
	_slider("Ambience", "Room tone and the background hum of the facility.", 0, 100, 1,
		func(): return Settings.ambience_volume * 100.0,
		func(v): Settings.ambience_volume = v / 100.0; Settings.apply_audio(); Settings.mark(), pct)
	_slider("Interface", "Menu sounds, objective chimes and hit markers.", 0, 100, 1,
		func(): return Settings.interface_volume * 100.0,
		func(v): Settings.interface_volume = v / 100.0; Settings.apply_audio(); Settings.mark(); UIKit.tick(), pct)


func _tab_controls() -> void:
	_header("MOUSE")
	_slider("Sensitivity",
		"How far the view turns for a given hand movement. The same at every resolution.",
		0.5, 8.0, 0.1,
		func(): return Settings.sensitivity * 1000.0,
		func(v): Settings.sensitivity = v / 1000.0; Settings.mark(),
		func(v): return "%.1f" % v)
	_slider("Aiming sensitivity",
		"Multiplier applied while aiming down sights. Magnifying optics slow the turn further in proportion to their zoom.",
		0.3, 1.5, 0.05,
		func(): return Settings.ads_sens_mult,
		func(v): Settings.ads_sens_mult = v; Settings.mark(),
		func(v): return "%.2f ×" % v)
	_toggle("Invert vertical look",
		"Moving the mouse forward looks down.",
		func(): return Settings.invert_y,
		func(v): Settings.invert_y = v; Settings.mark())
	var group := ""
	for a in Settings.ACTIONS:
		if a[2] != group:
			group = a[2]
			_header("KEYS  //  " + group)
		_bind(a[0], a[1])


# ------------------------------------------------------------------ rows
## Local gameplay telemetry (docs/TELEMETRY.md): the opt-in, a readable
## export and deletion. Nothing here sends anything anywhere.
func _tab_data() -> void:
	_header("LOCAL GAMEPLAY TELEMETRY")
	var stored := func() -> String:
		var n: int = Game.telemetry.record_count()
		return "%s\n%d ATTEMPT%s STORED (%.1f KB)\nFOLDER: %s" % [
			"RECORDING" if Settings.telemetry_enabled else "NOT RECORDING",
			n, "" if n == 1 else "S", Game.telemetry.stored_bytes() / 1024.0,
			ProjectSettings.globalize_path(Game.telemetry.dir)]
	var rec := _toggle("Record mission attempts",
		"Off unless you turn it on. Keeps a short record of each mission attempt on this computer only: mission, difficulty, how long it took, the stages reached, checkpoints, deaths and restarts, shots, hits and damage taken. No names, no device identifiers, no dates. Nothing is sent anywhere. It helps tune the difficulty and pacing.",
		func(): return Settings.telemetry_enabled,
		func(v): Settings.set_telemetry(v))
	rec.extra = stored
	var ex := _action("Export a readable copy",
		"Writes everything recorded so far, as readable text (JSON), to telemetry_export.json in the folder below. Share it by hand if you want to.",
		"EXPORT", func():
			var p: String = Game.telemetry.export_copy(str(ProjectSettings.get_setting("application/config/version")))
			_status.text = ("EXPORTED TO " + p) if p != "" else "EXPORT FAILED: " + Game.telemetry.last_error.to_upper()
			_refresh())
	ex.extra = stored
	var armed := {"until": 0}
	var del := _action("Delete stored data",
		"Deletes everything recorded, the exported copy included. Press twice to confirm. Recording stays on or off as set above.",
		"DELETE", func():
			if Time.get_ticks_msec() > int(armed.until):
				armed.until = Time.get_ticks_msec() + 4000
				_status.text = "PRESS DELETE AGAIN TO REMOVE ALL TELEMETRY DATA"
				return
			armed.until = 0
			_status.text = "TELEMETRY DATA DELETED" if Game.telemetry.delete_all() else "SOME TELEMETRY FILES COULD NOT BE DELETED"
			_refresh())
	del.extra = stored


## A row that does one thing when chosen (Enter, or its button).
func _action(title: String, desc: String, label: String, run: Callable) -> Row:
	var r := _add_row(title, desc)
	var b := UIKit.button(label, run, false, 15)
	b.focus_mode = Control.FOCUS_NONE   # the row keeps the keyboard focus
	r.widgets.add_child(b)
	r.watch(b)
	r.on_accept = run
	return r


func _add_row(title: String, desc: String) -> Row:
	var r := Row.new()
	r.setup(title, desc)
	r.focused.connect(_on_row_focus)
	_list.add_child(r)
	_rows.append(r)
	return r


func _header(text: String) -> void:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 22)
	m.add_theme_constant_override("margin_top", 22)
	m.add_theme_constant_override("margin_bottom", 6)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(UIKit.label(text, "mono", 13, UIKit.AMBER))
	_list.add_child(m)


func _choice(title: String, desc: String, names: Callable, getter: Callable, setter: Callable) -> Row:
	var r := _add_row(title, desc)
	var prev := Chevron.new()
	prev.dir = -1
	var view := ChoiceView.new()
	var next := Chevron.new()
	next.dir = 1
	for c in [prev, view, next]:
		r.widgets.add_child(c)
		r.watch(c)
	var step := func(dir: int, wrap: bool):
		if not r.is_enabled():
			return
		var n: int = names.call().size()
		var cur: int = getter.call()
		var i: int = (cur + dir + n) % n if wrap else clampi(cur + dir, 0, n - 1)
		if i != cur or cur < 0:
			setter.call(maxi(i, 0))
			UIKit.tick()
			_refresh()
	r.on_step = func(dir): step.call(dir, false)
	r.on_accept = func(): step.call(1, true)
	prev.pressed.connect(func(): step.call(-1, false))
	next.pressed.connect(func(): step.call(1, false))
	view.pressed.connect(func(): step.call(1, true))
	r.refresh = func():
		var list: Array = names.call()
		var i: int = getter.call()
		var on: bool = r.is_enabled()
		var over: String = r.text_override.call() if r.text_override.is_valid() else ""
		view.text = over if over != "" else (String(list[i]).to_upper() if i >= 0 and i < list.size() else "-")
		view.count = list.size() if on else 0
		view.index = i
		view.dim = not on
		prev.disabled = not on or i <= 0
		next.disabled = not on or i >= list.size() - 1
		for c in [prev, view, next]:
			c.queue_redraw()
	return r


func _toggle(title: String, desc: String, getter: Callable, setter: Callable) -> Row:
	return _choice(title, desc,
		func(): return ["Off", "On"],
		func(): return 1 if getter.call() else 0,
		func(i): setter.call(i == 1))


func _slider(title: String, desc: String, mn: float, mx: float, step: float, getter: Callable, setter: Callable, fmt: Callable) -> Row:
	var r := _add_row(title, desc)
	var s := ValueSlider.new()
	s.mn = mn
	s.mx = mx
	s.step = step
	var v := UIKit.label("", "bold", 18, UIKit.INK)
	v.custom_minimum_size.x = 96
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r.widgets.add_child(s)
	r.widgets.add_child(v)
	r.watch(s)
	var apply := func(x: float):
		setter.call(x)
		v.text = fmt.call(x)
		_update_info()
	s.changed.connect(apply)
	r.on_step = func(dir):
		var x: float = clampf(snappedf(s.value + dir * step, step), mn, mx)
		if x != s.value:
			s.value = x
			s.queue_redraw()
			apply.call(x)
	r.refresh = func():
		s.value = clampf(snappedf(getter.call(), step), mn, mx)
		v.text = fmt.call(s.value)
		s.queue_redraw()
	return r


func _bind(action: String, title: String) -> Row:
	var r := _add_row(title, "Click a slot, or press Enter, then press the key or mouse button to use. Right-click a slot to clear it. A key already in use moves to the new action.")
	var caps: Array = []
	for slot in Settings.SLOTS:
		var cap := KeyCap.new()
		var sl: int = slot
		cap.pressed.connect(func(): _begin_capture(action, title, sl))
		cap.cleared.connect(func():
			Settings.clear_bind(action, sl)
			_status.text = "%s: BINDING CLEARED" % title.to_upper())
		r.widgets.add_child(cap)
		r.watch(cap)
		caps.append(cap)
	r.on_accept = func(): _begin_capture(action, title, 0)
	r.refresh = func():
		var list: Array = Settings.binds.get(action, [])
		for slot in caps.size():
			var cap: KeyCap = caps[slot]
			cap.text = Settings.code_label(list[slot]) if slot < list.size() else ("UNBOUND" if slot == 0 else "")
			cap.missing = slot == 0 and list.is_empty()
			cap.disabled = action == "pause" and slot == 0
			cap.restyle()
	return r


func _on_row_focus(r: Row) -> void:
	_focus_row = r
	_update_info()


func _update_info() -> void:
	if _focus_row == null or not is_instance_valid(_focus_row):
		_info_title.text = ""
		_info_body.text = ""
		_info_extra.text = ""
		return
	_info_title.text = _focus_row.title.to_upper()
	_info_body.text = _focus_row.desc
	_info_extra.text = _focus_row.extra.call() if _focus_row.extra.is_valid() else ""


func _refresh() -> void:
	for r in _rows:
		if r.refresh.is_valid():
			r.refresh.call()
		r.restyle()
	_update_info()


# ------------------------------------------------------------------ key capture
func _begin_capture(action: String, title: String, slot: int) -> void:
	if action == "pause":
		slot = 1
	_capture = {"action": action, "title": title, "slot": slot}
	_capture_action.text = title.to_upper()
	_capture_box.visible = true
	UIKit.click()


func _end_capture() -> void:
	_capture = {}
	_capture_box.visible = false


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _capture.is_empty():
		if event is InputEventKey and event.pressed and not event.echo and not (get_viewport().gui_get_focus_owner() is LineEdit):
			var k: int = (event as InputEventKey).physical_keycode
			if k == KEY_Q or k == KEY_E:
				_show_tab((tab + (1 if k == KEY_E else -1) + TABS.size()) % TABS.size())
				UIKit.click()
				get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey or event is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		_end_capture()
		return
	var code := Settings.code_of(event)
	if code == 0:
		_status.text = "THAT KEY IS RESERVED"
		return
	var title: String = _capture.title
	var lost := Settings.set_bind(_capture.action, _capture.slot, code)
	_status.text = "%s  =  %s" % [title.to_upper(), Settings.code_label(code)]
	if lost != "":
		_status.text += "     ·     %s LOST THAT KEY" % lost.to_upper()
	_end_capture()
	UIKit.tick()


# ------------------------------------------------------------------ controls
class TabButton extends Button:
	var _active := false

	func setup(t: String) -> void:
		text = t
		flat = true
		focus_mode = Control.FOCUS_NONE
		add_theme_font_override("font", UIKit.font("head"))
		add_theme_font_size_override("font_size", 19)
		var e := StyleBoxEmpty.new()
		e.content_margin_left = 22
		e.content_margin_right = 22
		e.content_margin_top = 10
		e.content_margin_bottom = 12
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, e)
		add_theme_color_override("font_hover_color", UIKit.INK)
		add_theme_color_override("font_pressed_color", UIKit.INK)
		set_active(false)

	func set_active(on: bool) -> void:
		_active = on
		add_theme_color_override("font_color", UIKit.INK if on else UIKit.MUTED)
		queue_redraw()

	func _draw() -> void:
		if _active:
			draw_rect(Rect2(0, 0, size.x, size.y), Color(UIKit.AMBER, 0.07))
			draw_rect(Rect2(0, size.y - 3, size.x, 3), UIKit.AMBER)


class Row extends PanelContainer:
	signal focused(row)
	var title := ""
	var desc := ""
	var widgets: HBoxContainer
	var on_step := Callable()
	var on_accept := Callable()
	var refresh := Callable()
	var extra := Callable()
	var enabled := Callable()
	var text_override := Callable()
	var _label: Label
	var _hot := false

	func setup(p_title: String, p_desc: String) -> void:
		title = p_title
		desc = p_desc
		focus_mode = Control.FOCUS_ALL
		custom_minimum_size.y = 56
		var e := StyleBoxEmpty.new()
		e.content_margin_left = 22
		e.content_margin_right = 16
		add_theme_stylebox_override("panel", e)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(h)
		_label = UIKit.label(title, "label", 19, UIKit.BODY)
		_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(_label)
		widgets = HBoxContainer.new()
		widgets.add_theme_constant_override("separation", 10)
		widgets.alignment = BoxContainer.ALIGNMENT_END
		widgets.mouse_filter = Control.MOUSE_FILTER_IGNORE
		widgets.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(widgets)
		mouse_entered.connect(func(): UIKit.focus(self))

	## A widget inside the row: pointing at it selects the row too.
	func watch(c: Control) -> void:
		c.mouse_entered.connect(func(): UIKit.focus(self))

	func is_enabled() -> bool:
		return enabled.call() if enabled.is_valid() else true

	func restyle() -> void:
		_label.add_theme_color_override("font_color", Color(UIKit.MUTED, 0.7) if not is_enabled() else (UIKit.INK if _hot else UIKit.BODY))
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_FOCUS_ENTER:
			_hot = true
			restyle()
			focused.emit(self)
		elif what == NOTIFICATION_FOCUS_EXIT:
			_hot = false
			restyle()

	func _draw() -> void:
		if _hot:
			draw_rect(Rect2(0, 0, size.x, size.y), Color(UIKit.AMBER, 0.07))
			draw_rect(Rect2(0, 0, 3, size.y), UIKit.AMBER)
		draw_line(Vector2(0, size.y - 0.5), Vector2(size.x, size.y - 0.5), Color(UIKit.LINE, 0.7), 1.0)

	func _gui_input(event: InputEvent) -> void:
		if event.is_action_pressed("ui_left", true):
			if on_step.is_valid():
				on_step.call(-1)
			accept_event()
		elif event.is_action_pressed("ui_right", true):
			if on_step.is_valid():
				on_step.call(1)
			accept_event()
		elif event.is_action_pressed("ui_accept"):
			if on_accept.is_valid():
				on_accept.call()
			accept_event()


## The current value of a choice, with one pip per option under it.
class ChoiceView extends Control:
	signal pressed
	var text := ""
	var count := 0
	var index := 0
	var dim := false

	func _init() -> void:
		custom_minimum_size = Vector2(300, 44)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			pressed.emit()
			accept_event()

	func _draw() -> void:
		var f := UIKit.font("bold")
		var col := Color(UIKit.MUTED, 0.75) if dim else UIKit.INK
		var pips := count > 1 and count <= 8
		var base := 26.0 if pips else 29.0
		draw_string(f, Vector2(0, base), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, col)
		if pips:
			var w := 22.0
			var gap := 5.0
			var total := count * w + (count - 1) * gap
			var x := (size.x - total) * 0.5
			for i in count:
				draw_rect(Rect2(x + i * (w + gap), 36, w, 3), UIKit.AMBER if i == index else Color(UIKit.LINE, 0.9))


class Chevron extends Control:
	signal pressed
	var dir := 1
	var disabled := false
	var _over := false

	func _init() -> void:
		custom_minimum_size = Vector2(38, 44)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func():
			_over = true
			queue_redraw())
		mouse_exited.connect(func():
			_over = false
			queue_redraw())

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if not disabled:
				pressed.emit()
			accept_event()

	func _draw() -> void:
		var c := size * 0.5
		var col := Color(UIKit.LINE, 0.9) if disabled else (UIKit.AMBER if _over else UIKit.BODY)
		var d := float(dir)
		draw_polyline(PackedVector2Array([c + Vector2(-4 * d, -8), c + Vector2(4 * d, 0), c + Vector2(-4 * d, 8)]), col, 2.0, true)


class ValueSlider extends Control:
	signal changed(v: float)
	var mn := 0.0
	var mx := 1.0
	var step := 0.1
	var value := 0.0
	var _drag := false
	const PAD := 9.0

	func _init() -> void:
		custom_minimum_size = Vector2(380, 44)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_drag = event.pressed
			if _drag:
				_set_from(event.position.x)
			accept_event()
		elif event is InputEventMouseMotion and _drag:
			_set_from(event.position.x)
			accept_event()

	func _set_from(x: float) -> void:
		var t := clampf((x - PAD) / maxf(size.x - PAD * 2.0, 1.0), 0.0, 1.0)
		var v := clampf(snappedf(mn + t * (mx - mn), step), mn, mx)
		if v != value:
			value = v
			queue_redraw()
			changed.emit(v)

	func _draw() -> void:
		var cy := size.y * 0.5
		var w := size.x - PAD * 2.0
		var t := (value - mn) / maxf(mx - mn, 0.0001)
		draw_rect(Rect2(PAD, cy - 1, w, 2), Color(UIKit.LINE, 1.0))
		for i in 11:
			var tx := PAD + w * i / 10.0
			draw_rect(Rect2(tx - 0.5, cy + 6, 1, 4), Color(UIKit.LINE, 0.9))
		draw_rect(Rect2(PAD, cy - 1.5, w * t, 3), UIKit.AMBER)
		var hx := PAD + w * t
		draw_rect(Rect2(hx - 3.5, cy - 11, 7, 22), UIKit.INK)
		draw_rect(Rect2(hx - 3.5, cy - 11, 7, 3), UIKit.AMBER)


class KeyCap extends Button:
	signal cleared
	var missing := false

	func _init() -> void:
		custom_minimum_size = Vector2(176, 40)
		focus_mode = Control.FOCUS_NONE
		add_theme_font_override("font", UIKit.font("mono"))
		add_theme_font_size_override("font_size", 15)
		restyle()

	func restyle() -> void:
		var m := Vector4(10, 6, 10, 6)
		var empty := text == ""
		var edge := UIKit.RED if missing else (Color(UIKit.LINE, 0.7) if empty else Color(UIKit.BODY, 0.45))
		add_theme_stylebox_override("normal", UIKit.box(Color(0.05, 0.06, 0.068, 0.25 if empty else 0.9), edge, Vector4(1, 1, 1, 3), m))
		add_theme_stylebox_override("hover", UIKit.box(Color(UIKit.AMBER, 0.12), UIKit.AMBER, Vector4(1, 1, 1, 3), m))
		add_theme_stylebox_override("pressed", UIKit.box(Color(UIKit.AMBER, 0.24), UIKit.AMBER, Vector4(1, 1, 1, 3), m))
		add_theme_stylebox_override("disabled", UIKit.box(Color(0.04, 0.045, 0.05, 0.5), Color(UIKit.LINE, 0.8), Vector4(1, 1, 1, 3), m))
		add_theme_color_override("font_color", UIKit.RED if missing else UIKit.INK)
		add_theme_color_override("font_hover_color", UIKit.INK)
		add_theme_color_override("font_disabled_color", UIKit.MUTED)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and not disabled:
			cleared.emit()
			accept_event()
