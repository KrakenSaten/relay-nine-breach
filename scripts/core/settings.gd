extends Node
## Player preferences: display, graphics, audio, mouse and key bindings.
##
## Every value lives here, is applied from here and is saved from here. A
## change made anywhere (the settings screen, F3, F11) goes through `touch()`,
## which applies it at once and writes the file shortly after, so no way of
## leaving a screen can lose it.
##
## Validation runs (`--autotest`, `--bench`) never read or write the player's
## file and never move the window: they run on the defaults below.

signal changed
signal bindings_changed

const PATH := "user://settings.cfg"

# ------------------------------------------------------------------ graphics
const PRESETS := ["Low", "Medium", "High", "Ultra"]
## The individual graphics options and the names of their levels.
const DETAIL := {
	"shadows": ["Low", "Medium", "High", "Ultra"],
	"ao": ["Off", "Low", "Medium", "High"],
	"gi": ["Off", "On", "High"],
	"reflections": ["Off", "On", "High"],
	"fog": ["Simple", "Volumetric", "Filtered", "High"],
	"aa": ["Off", "FXAA", "TAA"],
}
## What each preset sets the options to.
const PRESET_DETAIL := [
	{"shadows": 0, "ao": 0, "gi": 0, "reflections": 0, "fog": 0, "aa": 1},
	{"shadows": 1, "ao": 1, "gi": 0, "reflections": 0, "fog": 1, "aa": 1},
	{"shadows": 2, "ao": 2, "gi": 1, "reflections": 1, "fog": 2, "aa": 2},
	{"shadows": 3, "ao": 3, "gi": 2, "reflections": 2, "fog": 3, "aa": 2},
]
## The Low preset never renders above this share of the output resolution.
const LOW_SCALE_CAP := 0.77

# ------------------------------------------------------------------ display
enum WindowMode { WINDOWED, BORDERLESS, FULLSCREEN }
const WINDOW_MODES := ["Windowed", "Borderless", "Fullscreen"]
const RESOLUTIONS := [
	Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080),
	Vector2i(2560, 1080), Vector2i(2560, 1440), Vector2i(3440, 1440), Vector2i(3840, 2160),
]
const FPS_LIMITS := [0, 30, 60, 90, 120, 144, 165, 240]

# ------------------------------------------------------------------ input
## Rebindable actions, in the order the controls screen lists them:
## [action, label, group].
const ACTIONS := [
	["move_forward", "Move forward", "MOVEMENT"],
	["move_back", "Move back", "MOVEMENT"],
	["move_left", "Move left", "MOVEMENT"],
	["move_right", "Move right", "MOVEMENT"],
	["sprint", "Sprint", "MOVEMENT"],
	["crouch", "Crouch", "MOVEMENT"],
	["jump", "Jump", "MOVEMENT"],
	["lean_left", "Lean left", "MOVEMENT"],
	["lean_right", "Lean right", "MOVEMENT"],
	["fire", "Fire", "WEAPON"],
	["aim", "Aim down sights", "WEAPON"],
	["reload", "Reload", "WEAPON"],
	["fire_mode", "Fire mode", "WEAPON"],
	["weapon_1", "Carbine", "WEAPON"],
	["weapon_2", "Sidearm", "WEAPON"],
	["weapon_next", "Next weapon", "WEAPON"],
	["weapon_prev", "Previous weapon", "WEAPON"],
	["interact", "Interact", "EQUIPMENT"],
	["kick", "Breach door", "EQUIPMENT"],
	["deploy", "Deploy shield", "EQUIPMENT"],
	["night_vision", "Night vision", "EQUIPMENT"],
	["loadout", "Loadout", "EQUIPMENT"],
	["pause", "Pause", "EQUIPMENT"],
]
## A binding is one integer: a physical key code, or minus a mouse button.
const DEFAULT_BINDS := {
	"move_forward": [KEY_W], "move_back": [KEY_S], "move_left": [KEY_A], "move_right": [KEY_D],
	"sprint": [KEY_SHIFT], "crouch": [KEY_CTRL, KEY_C], "jump": [KEY_SPACE],
	"lean_left": [KEY_Q], "lean_right": [KEY_E],
	"fire": [-MOUSE_BUTTON_LEFT], "aim": [-MOUSE_BUTTON_RIGHT],
	"reload": [KEY_R], "fire_mode": [KEY_B],
	"weapon_1": [KEY_1], "weapon_2": [KEY_2],
	"weapon_next": [-MOUSE_BUTTON_WHEEL_DOWN], "weapon_prev": [-MOUSE_BUTTON_WHEEL_UP],
	"interact": [KEY_F], "kick": [KEY_V], "deploy": [KEY_G], "night_vision": [KEY_N],
	"loadout": [KEY_T], "pause": [KEY_ESCAPE, KEY_P],
}
## Not rebindable and never given to another action.
const RESERVED := [KEY_ESCAPE, KEY_F3, KEY_F11]
const SLOTS := 2

# ------------------------------------------------------------------ values
var quality := 2
var detail := {}                 # option -> level; see DETAIL
var render_scale := 1.0
var window_mode: int = WindowMode.WINDOWED
var resolution := Vector2i(1920, 1080)
var vsync := false
var fps_limit := 0
var fov := 90.0
var show_fps := false
var difficulty := 1               # Difficulty.RECRUIT / OPERATOR / VETERAN
var outbreak_difficulty := 1      # SILENT OUTBREAK: CAUTIOUS / QUIET / DEAD SILENT
var view_bob := true             # the camera moves with the stride and leans into strafes

var master_volume := 0.85
var effects_volume := 1.0
var ambience_volume := 1.0
var interface_volume := 1.0

var sensitivity := 0.0022
var ads_sens_mult := 0.8
var invert_y := false
var binds := {}                  # action -> Array of codes, at most SLOTS

## Local gameplay telemetry (docs/TELEMETRY.md). Off unless the player turns
## it on; only an explicit `true` in the file opts in.
var telemetry_enabled := false

## True in a validation run: defaults only, nothing read, written or resized.
var sandboxed := false

var _env: Environment
var _viewport: Viewport
var _dirty := false
var _dirty_t := 0.0
var _applied_mode := -1
var _applied_res := Vector2i.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	sandboxed = "--autotest" in args or "--bench" in args
	detail = PRESET_DETAIL[quality].duplicate()
	reset_binds(false)
	if OS.has_feature("template"):
		window_mode = WindowMode.BORDERLESS     # a first start of the built game fills the screen
	if not sandboxed:
		load_settings()
	# Command-line override for benchmarks: -- --quality=0..3
	for a in args:
		if a.begins_with("--quality="):
			quality = clampi(int(a.get_slice("=", 1)), 0, 3)
			detail = PRESET_DETAIL[quality].duplicate()
	_apply_binds()
	apply_audio()
	apply_display()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		flush()


func _process(delta: float) -> void:
	if _dirty:
		_dirty_t -= delta
		if _dirty_t <= 0.0:
			flush()


func _unhandled_key_input(event: InputEvent) -> void:
	if sandboxed or not event.is_pressed() or event.is_echo():
		return
	var k := event as InputEventKey
	if k.physical_keycode == KEY_F11 or (k.physical_keycode in [KEY_ENTER, KEY_KP_ENTER] and k.alt_pressed):
		window_mode = WindowMode.WINDOWED if window_mode != WindowMode.WINDOWED else WindowMode.BORDERLESS
		touch()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ storage
func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	quality = clampi(int(cfg.get_value("gfx", "quality", quality)), 0, 3)
	detail = PRESET_DETAIL[quality].duplicate()
	for k in DETAIL:
		detail[k] = clampi(int(cfg.get_value("gfx", k, detail[k])), 0, DETAIL[k].size() - 1)
	render_scale = clampf(float(cfg.get_value("gfx", "render_scale", render_scale)), 0.5, 1.0)
	vsync = bool(cfg.get_value("gfx", "vsync", vsync))
	fps_limit = maxi(0, int(cfg.get_value("gfx", "fps_limit", fps_limit)))
	window_mode = clampi(int(cfg.get_value("display", "mode", window_mode)), 0, 2)
	var res = cfg.get_value("display", "resolution", resolution)
	if res is Vector2i and res.x >= 640 and res.y >= 360:
		resolution = res
	fov = clampf(float(cfg.get_value("view", "fov", fov)), 70.0, 110.0)
	show_fps = bool(cfg.get_value("view", "show_fps", show_fps))
	view_bob = bool(cfg.get_value("view", "view_bob", view_bob))
	difficulty = clampi(int(cfg.get_value("game", "difficulty", difficulty)), 0, 2)
	outbreak_difficulty = clampi(int(cfg.get_value("game", "outbreak_difficulty", outbreak_difficulty)), 0, 2)
	sensitivity = clampf(float(cfg.get_value("input", "sensitivity", sensitivity)), 0.0002, 0.02)
	ads_sens_mult = clampf(float(cfg.get_value("input", "ads_multiplier", ads_sens_mult)), 0.2, 2.0)
	invert_y = bool(cfg.get_value("input", "invert_y", invert_y))
	master_volume = clampf(float(cfg.get_value("audio", "master", master_volume)), 0.0, 1.0)
	effects_volume = clampf(float(cfg.get_value("audio", "effects", effects_volume)), 0.0, 1.0)
	ambience_volume = clampf(float(cfg.get_value("audio", "ambience", ambience_volume)), 0.0, 1.0)
	interface_volume = clampf(float(cfg.get_value("audio", "interface", interface_volume)), 0.0, 1.0)
	telemetry_enabled = typeof(cfg.get_value("privacy", "local_telemetry", false)) == TYPE_BOOL and cfg.get_value("privacy", "local_telemetry", false) == true
	for row in ACTIONS:
		var a: String = row[0]
		if not cfg.has_section_key("keys", a):
			continue
		var stored = cfg.get_value("keys", a)
		if stored is Array:
			var list: Array = []
			for c in stored:
				if (c is int) and c != 0 and list.size() < SLOTS and not (c in list):
					list.append(c)
			binds[a] = list
	_repair_binds()


func save_settings() -> void:
	_dirty = false
	if sandboxed:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("gfx", "quality", quality)
	for k in DETAIL:
		cfg.set_value("gfx", k, detail[k])
	cfg.set_value("gfx", "render_scale", render_scale)
	cfg.set_value("gfx", "vsync", vsync)
	cfg.set_value("gfx", "fps_limit", fps_limit)
	cfg.set_value("display", "mode", window_mode)
	cfg.set_value("display", "resolution", resolution)
	cfg.set_value("view", "fov", fov)
	cfg.set_value("view", "show_fps", show_fps)
	cfg.set_value("view", "view_bob", view_bob)
	cfg.set_value("game", "difficulty", difficulty)
	cfg.set_value("game", "outbreak_difficulty", outbreak_difficulty)
	cfg.set_value("input", "sensitivity", sensitivity)
	cfg.set_value("input", "ads_multiplier", ads_sens_mult)
	cfg.set_value("input", "invert_y", invert_y)
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "effects", effects_volume)
	cfg.set_value("audio", "ambience", ambience_volume)
	cfg.set_value("audio", "interface", interface_volume)
	cfg.set_value("privacy", "local_telemetry", telemetry_enabled)
	for a in binds:
		cfg.set_value("keys", a, binds[a])
	cfg.save(PATH)


## A value changed: apply everything now, save in a moment.
func touch() -> void:
	apply()
	apply_display()
	_dirty = true
	_dirty_t = 0.4


## A value changed that nothing has to be re-applied for: save in a moment.
func mark() -> void:
	_dirty = true
	_dirty_t = 0.4
	changed.emit()


## Put one group of settings back to its defaults: "display", "graphics",
## "audio" or "controls".
func reset_group(group: String) -> void:
	match group:
		"display":
			window_mode = WindowMode.BORDERLESS if OS.has_feature("template") else WindowMode.WINDOWED
			resolution = Vector2i(1920, 1080)
			vsync = false
			fps_limit = 0
			fov = 90.0
			show_fps = false
			view_bob = true
		"graphics":
			quality = 2
			detail = PRESET_DETAIL[quality].duplicate()
			render_scale = 1.0
		"audio":
			master_volume = 0.85
			effects_volume = 1.0
			ambience_volume = 1.0
			interface_volume = 1.0
		"controls":
			sensitivity = 0.0022
			ads_sens_mult = 0.8
			invert_y = false
			reset_binds()
		"data":
			set_telemetry(false)   # recording off; what is stored stays until deleted
	touch()


## Turn local telemetry recording on or off (Settings, DATA).
func set_telemetry(on: bool) -> void:
	telemetry_enabled = on
	var g = get_node_or_null("/root/Game")
	if g:
		g.telemetry.enabled = on
	mark()


## Write a pending change now (a screen closes, the game quits).
func flush() -> void:
	if _dirty:
		save_settings()


# ------------------------------------------------------------------ audio
func apply_audio() -> void:
	_bus("Master", master_volume)
	_bus("Effects", effects_volume)
	_bus("Ambience", ambience_volume)
	_bus("Interface", interface_volume)


func _bus(bus: String, linear: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i != -1:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(linear, 0.0001)))


## Gain for ambience that does not play through the Ambience bus (the room
## beds of a level, which stay on the bus the level gives them).
func ambience_db() -> float:
	return linear_to_db(maxf(ambience_volume, 0.0001))


# ------------------------------------------------------------------ display
func screen_size() -> Vector2i:
	return DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())


## Window sizes that fit the screen the game is on, plus the current one.
func resolutions() -> Array:
	var out: Array = []
	var s := screen_size()
	for r in RESOLUTIONS:
		if r.x <= s.x and r.y <= s.y:
			out.append(r)
	if not (resolution in out):
		out.append(resolution)
	out.sort_custom(func(a, b): return a.x * a.y < b.x * b.y)
	return out


## The size the picture is put out at: the window, or the screen.
func output_size() -> Vector2i:
	return resolution if window_mode == WindowMode.WINDOWED else screen_size()


## The size the 3D scene is rendered at before it is scaled to the output.
func render_size() -> Vector2i:
	var o := output_size()
	var s := effective_scale()
	return Vector2i(roundi(o.x * s), roundi(o.y * s))


func effective_scale() -> float:
	return minf(render_scale, LOW_SCALE_CAP) if (quality == 0 and not is_custom()) else render_scale


func apply_display() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = fps_limit
	if sandboxed or DisplayServer.get_name() == "headless" or Engine.is_embedded_in_editor():
		return
	if window_mode == _applied_mode and (window_mode != WindowMode.WINDOWED or resolution == _applied_res):
		return
	var win := get_window()
	match window_mode:
		WindowMode.WINDOWED:
			if win.mode != Window.MODE_WINDOWED:
				win.mode = Window.MODE_WINDOWED
			win.borderless = false
			var area := DisplayServer.screen_get_usable_rect(win.current_screen)
			var size := Vector2i(mini(resolution.x, area.size.x), mini(resolution.y, area.size.y))
			win.size = size
			win.position = area.position + (area.size - size) / 2
		WindowMode.BORDERLESS:
			win.mode = Window.MODE_FULLSCREEN
		WindowMode.FULLSCREEN:
			win.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
	_applied_mode = window_mode
	_applied_res = resolution


# ------------------------------------------------------------------ graphics
func register(env: Environment, vp: Viewport) -> void:
	_env = env
	_viewport = vp
	apply()


func set_quality(q: int, persist := true) -> void:
	quality = clampi(q, 0, 3)
	detail = PRESET_DETAIL[quality].duplicate()
	apply()
	if persist:
		_dirty = true
		_dirty_t = 0.0


func set_detail(key: String, level: int) -> void:
	detail[key] = clampi(level, 0, DETAIL[key].size() - 1)
	# If the options now match a preset exactly, that is the preset.
	for q in PRESET_DETAIL.size():
		if PRESET_DETAIL[q] == detail:
			quality = q
	touch()


## The options no longer match the preset they started from.
func is_custom() -> bool:
	return detail != PRESET_DETAIL[quality]


func preset_name() -> String:
	return "Custom" if is_custom() else PRESETS[quality]


func apply() -> void:
	apply_audio()
	if _env == null or _viewport == null or not is_instance_valid(_viewport):
		changed.emit()
		return
	var e := _env
	var d := detail
	# Ambient occlusion and indirect light
	e.ssao_enabled = d.ao >= 1
	e.ssao_radius = 1.2
	e.ssao_intensity = 2.2
	e.ssil_enabled = d.gi >= 2
	e.ssr_enabled = d.reflections >= 1
	e.ssr_max_steps = 48 if d.reflections >= 2 else 32
	e.sdfgi_enabled = d.gi >= 1 and not ("--nosdfgi" in OS.get_cmdline_user_args())
	e.glow_enabled = true
	e.volumetric_fog_enabled = d.fog >= 1
	e.fog_enabled = d.fog == 0
	RenderingServer.environment_set_volumetric_fog_volume_size(64 if d.fog >= 3 else 48, 64)
	RenderingServer.environment_set_volumetric_fog_filter_active(d.fog >= 2)
	RenderingServer.environment_set_ssao_quality(
		[RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, RenderingServer.ENV_SSAO_QUALITY_LOW, RenderingServer.ENV_SSAO_QUALITY_MEDIUM, RenderingServer.ENV_SSAO_QUALITY_HIGH][d.ao],
		d.ao < 3, 0.5, 2, 50, 300)
	RenderingServer.environment_set_sdfgi_ray_count(RenderingServer.ENV_SDFGI_RAY_COUNT_32 if d.gi >= 2 else RenderingServer.ENV_SDFGI_RAY_COUNT_16)
	# Shadows
	var shadow_size: int = [2048, 4096, 4096, 8192][d.shadows]
	RenderingServer.positional_soft_shadow_filter_set_quality(
		[RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][d.shadows])
	_viewport.positional_shadow_atlas_size = shadow_size
	# Anti-aliasing and resolution
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	var scale := effective_scale()
	# Set the upscaler before TAA: FSR2 does its own temporal AA.
	var fsr := scale < 0.99
	_viewport.use_taa = false
	_viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if fsr else Viewport.SCALING_3D_MODE_BILINEAR
	_viewport.scaling_3d_scale = scale
	_viewport.use_taa = d.aa == 2 and not fsr
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if d.aa == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	_viewport.mesh_lod_threshold = [4.0, 2.0, 1.0, 1.0][d.shadows]
	changed.emit()


# ------------------------------------------------------------------ bindings
func reset_binds(apply_now := true) -> void:
	binds.clear()
	for a in DEFAULT_BINDS:
		binds[a] = (DEFAULT_BINDS[a] as Array).duplicate()
	if apply_now:
		_binds_changed()


## The binding code of an input event, or 0 if it cannot be bound.
func code_of(event: InputEvent) -> int:
	if event is InputEventKey:
		var k: int = (event as InputEventKey).physical_keycode
		return 0 if (k == KEY_NONE or k in RESERVED) else k
	if event is InputEventMouseButton:
		var b: int = (event as InputEventMouseButton).button_index
		return -b if b >= MOUSE_BUTTON_LEFT and b <= MOUSE_BUTTON_XBUTTON2 else 0
	return 0


## Give `action` the binding `code` in `slot`. Returns the label of the action
## that had it before and lost it, or "".
func set_bind(action: String, slot: int, code: int) -> String:
	if code == 0 or not binds.has(action):
		return ""
	var lost := ""
	for row in ACTIONS:
		var other: String = row[0]
		if other != action and code in binds[other]:
			binds[other].erase(code)
			lost = row[1]
	var list: Array = binds[action]
	if action == "pause":
		slot = 1                      # the first pause key is always Esc
	var at := list.find(code)
	if at != -1 and at != slot:
		list.remove_at(at)
		slot = mini(slot, list.size())
	if slot < list.size():
		list[slot] = code
	else:
		list.append(code)
	_binds_changed()
	return lost


func clear_bind(action: String, slot: int) -> void:
	if not binds.has(action) or slot >= binds[action].size():
		return
	if action == "pause" and slot == 0:
		return
	binds[action].remove_at(slot)
	_binds_changed()


func _binds_changed() -> void:
	_apply_binds()
	_dirty = true
	_dirty_t = 0.4
	bindings_changed.emit()


## Stored bindings may be older than the action list, or edited by hand.
func _repair_binds() -> void:
	for a in DEFAULT_BINDS:
		if not binds.has(a):
			binds[a] = (DEFAULT_BINDS[a] as Array).duplicate()
	var pause: Array = binds["pause"]
	pause.erase(KEY_ESCAPE)
	pause.push_front(KEY_ESCAPE)
	if pause.size() > SLOTS:
		pause.resize(SLOTS)


func _event_of(code: int) -> InputEvent:
	if code > 0:
		var ev := InputEventKey.new()
		ev.physical_keycode = code as Key
		return ev
	var mb := InputEventMouseButton.new()
	mb.button_index = (-code) as MouseButton
	return mb


func _apply_binds() -> void:
	for a in binds:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		InputMap.action_erase_events(a)
		for code in binds[a]:
			InputMap.action_add_event(a, _event_of(code))
	if not InputMap.has_action("toggle_fps"):
		InputMap.add_action("toggle_fps")
		InputMap.action_add_event("toggle_fps", _event_of(KEY_F3))


## What is printed on the key (or the name of the mouse button).
func code_label(code: int) -> String:
	if code == 0:
		return ""
	if code < 0:
		match -code:
			MOUSE_BUTTON_LEFT: return "LMB"
			MOUSE_BUTTON_RIGHT: return "RMB"
			MOUSE_BUTTON_MIDDLE: return "MMB"
			MOUSE_BUTTON_WHEEL_UP: return "WHEEL UP"
			MOUSE_BUTTON_WHEEL_DOWN: return "WHEEL DOWN"
			MOUSE_BUTTON_WHEEL_LEFT: return "WHEEL LEFT"
			MOUSE_BUTTON_WHEEL_RIGHT: return "WHEEL RIGHT"
			MOUSE_BUTTON_XBUTTON1: return "MOUSE 4"
			MOUSE_BUTTON_XBUTTON2: return "MOUSE 5"
		return "MOUSE %d" % -code
	# The headless display server (validation runs without a window) has no
	# keyboard layout: asking it raises an engine error every time, which the
	# HUD's prompts did on every physics tick. There the physical key's own
	# name is used, as it is whenever the layout has no mapping.
	var kc := KEY_NONE if DisplayServer.get_name() == "headless" else DisplayServer.keyboard_get_keycode_from_physical(code as Key)
	var s := OS.get_keycode_string(kc if kc != KEY_NONE else (code as Key)).to_upper()
	match s:
		"ESCAPE": return "ESC"
		"CONTROL": return "CTRL"
		"BACKSPACE": return "BKSP"
		"": return "KEY %d" % code
	return s


## The first key bound to an action, as printed on the key: "F", "LMB".
func key(action: String) -> String:
	var list: Array = binds.get(action, [])
	return code_label(list[0]) if not list.is_empty() else "UNBOUND"


## The key in the form the interface prints it: "[F]".
func prompt(action: String) -> String:
	return "[%s]" % key(action)
