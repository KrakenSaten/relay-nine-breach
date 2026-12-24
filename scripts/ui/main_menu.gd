class_name MainMenu
extends Node3D
## The front of the game (scenes/main_menu.tscn): title, mission launch,
## settings, credits, exit. Behind the interface the relay core chamber runs
## live, so the graphics settings show their effect as they are changed.
##
## Starting a mission hands its definition to GameRoot through
## `Game.selected_mission` and changes to the game scene, which loads the
## level behind its own loading screen.
##
## A validation run (`--autotest`, `--bench`) and `--skip-menu` go straight to
## the game scene.

## The scene that plays a mission (a GameRoot).
@export_file("*.tscn") var game_scene := "res://scenes/game.tscn"
## The missions offered, in order: MissionDef resources.
@export var missions: Array[String] = ["res://scenes/levels/substation_9b/substation_9b_mission.tres", "res://scenes/levels/substation_9b/night_shift_mission.tres", "res://scenes/levels/surface_station/surface_mission.tres"]
## The missions told as one: a StoryDef resource, offered above them.
@export_file("*.tres") var story := "res://scenes/story/story.tres"
## A room scene shown behind the menu.
@export_file("*.tscn") var backdrop_scene := "res://scenes/levels/substation_9b/rooms/core.tscn"
## Where the camera rests and what it looks at, in the backdrop's coordinates.
@export var camera_from := Vector3(25.4, 1.15, -43.2)
@export var camera_at := Vector3(20.6, 4.4, -52.0)
## The middle of the machine in the backdrop: where its glow and its arcs are.
@export var core_at := Vector3(22.0, 4.3, -52.0)
@export var camera_fov := 46.0

## Developer tool that pictures the menus; in the project, never in a build.
const SHOT_TOOL := "res://tools/dev/ui_shots.gd"
## Developer tool that walks the operator through the movement, view and
## checkpoint cases of M5.3B and pictures them; in the project, never in a build.
const PLAY_TOOL := "res://tools/dev/play_check.gd"
const MISSION_NOTES := {
	"substation_9b_deadband": "SUBSTATION 9-B  ·  NIGHT  ·  SOLO INSERTION",
}

var env: Environment
var camera: Camera3D
var screen := "home"

var _ui: CanvasLayer
var _home: Control
var _title_box: Control
var _entries: VBoxContainer
var _ops: Control
var _ops_begin: Button
var _story_row: HBoxContainer    # the story
var _ops_row: HBoxContainer      # one button per operation
var _ops_info: VBoxContainer     # what the chosen one is
var _defs := {}                  # mission path -> MissionDef
var _diff_row: HBoxContainer
var _diff_text: Label
var _confirm: Control
var _confirm_yes: Button
var _confirm_title: Label
var _confirm_do := Callable()
var _go_on: Button               # the saved story, if there is one
var _settings: SettingsScreen
var _credits: CreditsScreen
var _fade: ColorRect
var _hints: Label
var _breach: Label
var _ambience: Array = []
var _lights: Array = []          # [Light3D, base energy]
var _core_light: OmniLight3D
var _t := 0.0
var _arc_t := 3.0
var _busy := false
var _mission := ""
var _last_focus: Control


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if Settings.sandboxed or "--skip-menu" in args:
		get_tree().change_scene_to_file.call_deferred(game_scene)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = false
	Game.state = Game.State.BRIEFING
	Game.player = null
	Game.director = null
	Game.checkpoint = {}
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_world()
	_build_ui()
	_show("home")
	_intro()
	for a in args:
		for pair in [["--ui_shots=", SHOT_TOOL], ["--play_check=", PLAY_TOOL], ["--bot_check=", "res://tools/dev/bot_check.gd"]]:
			if a.begins_with(pair[0]) and ResourceLoader.exists(pair[1]):
				var tool: Node = load(pair[1]).new()
				get_tree().root.add_child.call_deferred(tool)
				tool.run.call_deferred(a.get_slice("=", 1))


func _exit_tree() -> void:
	# The loops play on the Sfx service, which outlives this scene.
	for p in _ambience:
		if is_instance_valid(p):
			p.queue_free()
	_ambience.clear()


# ------------------------------------------------------------------ the scene behind
func _build_world() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.2, 0.24, 0.3)
	env.ambient_light_energy = 0.32
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.12
	env.tonemap_white = 6.0
	env.ssr_fade_in = 0.1
	env.ssr_depth_tolerance = 0.3
	env.ssil_intensity = 0.8
	env.sdfgi_use_occlusion = true
	env.sdfgi_bounce_feedback = 0.4
	env.sdfgi_min_cell_size = 0.15
	env.sdfgi_energy = 0.9
	env.glow_enabled = true
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 0.8)
	env.set_glow_level(3, 0.5)
	env.set_glow_level(4, 0.3)
	env.glow_intensity = 0.55
	env.glow_strength = 0.95
	env.glow_bloom = 0.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 1.3
	env.fog_light_color = Color(0.1, 0.11, 0.13)
	env.fog_density = 0.02
	env.volumetric_fog_density = 0.06
	env.volumetric_fog_albedo = Color(0.74, 0.8, 0.88)
	env.volumetric_fog_gi_inject = 0.5
	env.volumetric_fog_anisotropy = 0.6
	env.volumetric_fog_length = 40.0
	env.volumetric_fog_detail_spread = 1.6
	env.volumetric_fog_ambient_inject = 0.12
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.1
	env.adjustment_saturation = 0.88
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	if ResourceLoader.exists(backdrop_scene):
		var scene := load(backdrop_scene) as PackedScene
		if scene:
			var room := scene.instantiate()
			room.name = "Backdrop"
			add_child(room)
			_dress(room)
	camera = Camera3D.new()
	camera.fov = camera_fov
	camera.near = 0.08
	camera.far = 120.0
	add_child(camera)
	camera.look_at_from_position(camera_from, camera_at)
	camera.make_current()
	Settings.register(env, get_viewport())
	Fx.setup(self)
	Fx.motes(core_at + Vector3(0, 1.0, 0), Vector3(18, 9, 18), 260)
	_ambience.append(Sfx.loop_2d("ambience_core", -15.0))
	_ambience.append(Sfx.loop_2d("electric_buzz_loop", -30.0))


## The chamber as the menu shows it: the work lights low, the core alive.
func _dress(room: Node) -> void:
	for l in room.find_children("*", "Light3D", true, false):
		var light := l as Light3D
		light.light_energy *= 0.5
		_lights.append([light, light.light_energy])
	_core_light = OmniLight3D.new()
	_core_light.light_color = Color(1.0, 0.46, 0.16)
	_core_light.light_energy = 2.4
	_core_light.omni_range = 9.0
	_core_light.omni_attenuation = 1.4
	_core_light.light_volumetric_fog_energy = 1.6
	add_child(_core_light)
	_core_light.global_position = core_at + Vector3(1.7, -3.1, 2.9)
	var rim := OmniLight3D.new()
	rim.light_color = Color(0.45, 0.68, 1.0)
	rim.light_energy = 1.1
	rim.omni_range = 14.0
	rim.light_volumetric_fog_energy = 1.4
	add_child(rim)
	rim.global_position = core_at + Vector3(-5.5, 3.5, -5.5)
	_lights.append([rim, rim.light_energy])


func _process(delta: float) -> void:
	if camera == null:
		return
	_t += delta
	# A slow drift: never still, never noticed.
	var off := Vector3(sin(_t * 0.075) * 0.95, sin(_t * 0.11) * 0.16, cos(_t * 0.06) * 0.6)
	var at := camera_at + Vector3(sin(_t * 0.05) * 0.5, sin(_t * 0.09) * 0.25, 0.0)
	camera.look_at_from_position(camera_from + off, at)
	if _core_light:
		_core_light.light_energy = 2.4 + sin(_t * 1.7) * 0.35 + sin(_t * 7.3) * 0.12
	# The core discharges now and then.
	_arc_t -= delta
	if _arc_t <= 0.0:
		_arc_t = randf_range(3.5, 9.0)
		_discharge()


func _discharge() -> void:
	var from := core_at + Vector3(randf_range(-0.6, 0.6), randf_range(-1.2, 0.4), randf_range(-0.6, 0.6))
	var dir := Vector3(randf_range(-1, 1), randf_range(-0.2, 0.5), randf_range(-1, 1)).normalized()
	Fx.arc(from, from + dir * randf_range(1.6, 3.4), 0.03, 0.16, 2, true)
	Fx.mini_arcs(from, 3, 0.8)
	Sfx.play_3d("arc_crackle", from, -10.0, 0.12, 9.0)
	if _breach:
		var tw := create_tween()
		tw.tween_property(_breach, "modulate:a", 0.72, 0.03)
		tw.tween_property(_breach, "modulate:a", 1.0, 0.05)
		tw.tween_property(_breach, "modulate:a", 0.86, 0.03)
		tw.tween_property(_breach, "modulate:a", 1.0, 0.18)


# ------------------------------------------------------------------ interface
func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 20
	add_child(_ui)
	var grade := ColorRect.new()
	grade.set_anchors_preset(Control.PRESET_FULL_RECT)
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gm := UIKit.shader(UIKit.GRADE_SHADER)
	gm.set_shader_parameter("side", 1.0)
	grade.material = gm
	_ui.add_child(grade)
	_home = Control.new()
	_home.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_home)
	_build_home()
	_build_ops()
	_settings = SettingsScreen.new()
	_ui.add_child(_settings)
	_settings.closed.connect(func(): _show("home"))
	_credits = CreditsScreen.new()
	_ui.add_child(_credits)
	_credits.closed.connect(func(): _show("home"))
	_build_confirm()
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_fade)


func _build_home() -> void:
	# Left column: title and entries, centred vertically.
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	column.offset_left = 118
	column.offset_right = 118 + 760
	column.offset_top = 0
	column.offset_bottom = -60
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home.add_child(column)
	_title_box = VBoxContainer.new()
	_title_box.add_theme_constant_override("separation", -6)
	_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_title_box)
	var kick := UIKit.label("SUBSTATION 9-B   //   GRID CONTROL RELAY   //   NO UPLINK", "mono", 14, UIKit.AMBER)
	_title_box.add_child(kick)
	_title_box.add_child(UIKit.spacer(16))
	var rn := UIKit.label("RELAY NINE", "display", 54, Color(UIKit.INK, 0.92))
	_title_box.add_child(rn)
	_breach = UIKit.label("BREACH", "hero", 176, UIKit.INK)
	_breach.add_theme_constant_override("line_spacing", -20)
	_title_box.add_child(_breach)
	column.add_child(UIKit.spacer(4))
	var r := UIKit.rule(560.0, 120.0)
	r.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(r)
	column.add_child(UIKit.spacer(34))
	_entries = VBoxContainer.new()
	_entries.add_theme_constant_override("separation", 2)
	_entries.custom_minimum_size.x = 560
	_entries.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(_entries)
	var saved := StorySave.describe()
	if saved != "":
		_go_on = UIKit.entry("CONTINUE", _continue_story, saved)
		_entries.add_child(_go_on)
	_entries.add_child(UIKit.entry("DEPLOY", func(): _show("ops"), "SELECT AN OPERATION"))
	_entries.add_child(UIKit.entry("SETTINGS", func(): _show("settings"), "DISPLAY  ·  GRAPHICS  ·  AUDIO  ·  CONTROLS"))
	_entries.add_child(UIKit.entry("CREDITS", func(): _show("credits")))
	_entries.add_child(UIKit.entry("EXIT", func(): _show("exit")))
	# Footer
	var ver := UIKit.label("BUILD %s   ·   DEVELOPMENT" % ProjectSettings.get_setting("application/config/version"), "mono", 13, UIKit.MUTED)
	ver.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	ver.offset_left = 120
	ver.offset_top = -52
	ver.offset_bottom = -30
	ver.offset_right = 800
	_home.add_child(ver)
	_hints = UIKit.label("W S  /  ARROWS   SELECT          ENTER   CONFIRM          ESC   BACK          F11   FULLSCREEN", "mono", 13, UIKit.MUTED)
	_hints.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hints.offset_left = -1100
	_hints.offset_right = -120
	_hints.offset_top = -52
	_hints.offset_bottom = -30
	_home.add_child(_hints)


## The operations panel: what can be played, and the way into it.
func _build_ops() -> void:
	_ops = Control.new()
	_ops.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ops.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ops.visible = false
	_home.add_child(_ops)
	var holder := VBoxContainer.new()
	holder.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	holder.offset_left = -900
	holder.offset_right = -118
	holder.offset_top = 0
	holder.offset_bottom = -60
	holder.alignment = BoxContainer.ALIGNMENT_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ops.add_child(holder)
	var panel := UIKit.panel(34.0)
	holder.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	v.add_child(UIKit.label("OPERATIONS", "mono", 13, UIKit.AMBER))
	for path in [story] + missions:
		var def: MissionDef = (load(path) as MissionDef) if ResourceLoader.exists(path) else null
		if def:
			_defs[path] = def
			if _mission == "":
				_mission = path
	if Game.story:
		_mission = Game.story.resource_path   # back from the story, whatever its chapter
	elif Game.selected_mission in _defs:
		_mission = Game.selected_mission      # back from a mission: that one again
	_story_row = HBoxContainer.new()
	v.add_child(_story_row)
	if story in _defs:
		v.add_child(UIKit.label("SINGLE OPERATIONS", "mono", 13, UIKit.MUTED))
	_ops_row = HBoxContainer.new()
	_ops_row.add_theme_constant_override("separation", 8)
	_ops_row.visible = _defs.size() > 1
	v.add_child(_ops_row)
	_ops_info = VBoxContainer.new()
	_ops_info.add_theme_constant_override("separation", 10)
	v.add_child(_ops_info)
	v.add_child(UIKit.spacer(4))
	v.add_child(UIKit.label("DIFFICULTY", "mono", 13, UIKit.MUTED))
	_diff_row = HBoxContainer.new()
	_diff_row.add_theme_constant_override("separation", 8)
	v.add_child(_diff_row)
	_diff_text = UIKit.label("", "body", 16, UIKit.BODY, true)
	_diff_text.custom_minimum_size = Vector2(700, 66)
	v.add_child(_diff_text)
	v.add_child(UIKit.spacer(6))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	_ops_begin = UIKit.button("BEGIN BRIEFING", func(): _launch(_mission), true, 19)
	_ops_begin.custom_minimum_size = Vector2(300, 52)
	_ops_begin.disabled = _mission == ""
	row.add_child(_ops_begin)
	var back := UIKit.button("BACK", func(): _show("home"), false, 19)
	back.custom_minimum_size = Vector2(150, 52)
	row.add_child(back)
	_ops_begin.focus_neighbor_right = _ops_begin.get_path_to(back)
	back.focus_neighbor_left = back.get_path_to(_ops_begin)
	_refresh_operation()
	if _mission == "":
		v.add_child(UIKit.label("NO OPERATION IS AVAILABLE IN THIS BUILD.", "mono", 14, UIKit.RED))


## The operation buttons, and what the chosen one is about.
func _refresh_operation() -> void:
	for box in [_story_row, _ops_row, _ops_info]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	for path in _defs:
		var p: String = path
		var b := UIKit.button(_defs[p].title.to_upper(), func():
			_mission = p
			_refresh_operation()
			_focus_operation.call_deferred(p), _mission == p, 17)
		b.set_meta("path", p)
		var alone: bool = _defs[p] is StoryDef
		b.custom_minimum_size = Vector2(300 if alone or missions.size() < 3 else 228, 42)
		(_story_row if alone else _ops_row).add_child(b)
	_refresh_difficulty()
	var def: MissionDef = _defs.get(_mission)
	if def == null:
		return
	_ops_begin.text = "BEGIN BRIEFING" if def.briefing else "BEGIN"
	var add := func(c: Control) -> void: _ops_info.add_child(c)
	add.call(UIKit.label(def.title.to_upper(), "display", 46, UIKit.INK))
	add.call(UIKit.label(def.menu_note if def.menu_note != "" else MISSION_NOTES.get(def.id, ""), "mono", 13, UIKit.CYAN))
	add.call(UIKit.rule(0.0, 72.0))
	add.call(UIKit.spacer(2))
	add.call(UIKit.label("SITUATION", "mono", 13, UIKit.MUTED))
	add.call(UIKit.label(def.menu_situation if def.menu_situation != "" else Briefing.SITREP, "body", 17, UIKit.BODY, true))
	add.call(UIKit.spacer(2))
	add.call(UIKit.label("PRIMARY OBJECTIVE", "mono", 13, UIKit.MUTED))
	add.call(UIKit.label(def.menu_primary if def.menu_primary != "" else Briefing.PRIMARY, "title", 18, UIKit.INK, true))


func _focus_operation(path: String) -> void:
	for b in _story_row.get_children() + _ops_row.get_children():
		if b.get_meta("path") == path:
			UIKit.focus(b)


## The difficulty buttons of the operations panel, and what the chosen level
## changes. The choice is a setting: it is kept for the next start.
func _refresh_difficulty() -> void:
	for c in _diff_row.get_children():
		_diff_row.remove_child(c)
		c.queue_free()
	for i in Difficulty.LEVELS.size():
		var lvl: int = i
		var b := UIKit.button(Difficulty.LEVELS[i].name, func():
			Settings.difficulty = lvl
			Settings.mark()
			_refresh_difficulty(), Settings.difficulty == i, 17)
		b.custom_minimum_size = Vector2(150, 42)
		_diff_row.add_child(b)
	var level := clampi(Settings.difficulty, 0, 2)
	var def: MissionDef = _defs.get(_mission)
	var notes: Array = def.difficulty_notes if def else []
	_diff_text.text = notes[level] if notes.size() > level else Difficulty.LEVELS[level].summary


func _build_confirm() -> void:
	_confirm = ColorRect.new()
	(_confirm as ColorRect).color = Color(0, 0, 0, 0.6)
	_confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.visible = false
	_ui.add_child(_confirm)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.add_child(cc)
	var p := UIKit.panel(40.0)
	p.add_theme_stylebox_override("panel", UIKit.box(Color(0.02, 0.026, 0.03, 0.96), UIKit.LINE, Vector4(1, 1, 1, 1), Vector4(56, 36, 56, 36)))
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 22)
	p.add_child(v)
	_confirm_title = UIKit.label("", "display", 38, UIKit.INK)
	_confirm_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_confirm_title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	_confirm_yes = UIKit.button("EXIT", func(): _confirm_do.call(), true, 19)
	_confirm_yes.custom_minimum_size = Vector2(190, 50)
	row.add_child(_confirm_yes)
	var no := UIKit.button("STAY", func(): _show("home"), false, 19)
	no.custom_minimum_size = Vector2(190, 50)
	row.add_child(no)


# ------------------------------------------------------------------ screens
func _show(s: String) -> void:
	if _busy:
		return
	var from := screen
	screen = s
	var overlay := s in ["settings", "credits"]
	_home.visible = not overlay
	_ops.visible = s == "ops"
	_confirm.visible = s in ["exit", "over"]
	for e in _entries.get_children():
		(e as Button).focus_mode = Control.FOCUS_ALL if s == "home" else Control.FOCUS_NONE
		(e as Button).mouse_filter = Control.MOUSE_FILTER_STOP if s == "home" else Control.MOUSE_FILTER_IGNORE
	_entries.modulate.a = 1.0 if s == "home" else 0.35
	match s:
		"home":
			var idx: int = {"ops": 0, "over": 0, "settings": 1, "credits": 2, "exit": 3}.get(from, 0)
			if _go_on and from != "home":
				idx += 1                # the saved story stands first
			UIKit.focus.call_deferred(_entries.get_child(idx))
		"ops":
			_ops.modulate.a = 0.0
			create_tween().tween_property(_ops, "modulate:a", 1.0, 0.22)
			UIKit.focus.call_deferred(_ops_begin)
		"settings":
			_settings.open()
		"credits":
			_credits.open()
		"exit":
			_confirm_title.text = "EXIT TO DESKTOP?"
			_confirm_yes.text = "EXIT"
			_confirm_do = _quit
			UIKit.focus.call_deferred(_confirm_yes)
		"over":
			_confirm_title.text = "START THE STORY OVER? THE SAVE IS LOST."
			_confirm_yes.text = "START OVER"
			_confirm_do = func(): _launch(_mission, true)
			UIKit.focus.call_deferred(_confirm_yes)


func _unhandled_input(event: InputEvent) -> void:
	if _busy or camera == null:
		return
	if event.is_action_pressed("ui_cancel"):
		match screen:
			"home": _show("exit")
			"settings": _settings.back()
			"credits": _credits.back()
			_: _show("home")
		UIKit.click()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and screen == "home":
		# W and S move through the entries like the arrow keys.
		var k: int = (event as InputEventKey).physical_keycode
		if k == KEY_W or k == KEY_S:
			var ev := InputEventAction.new()
			ev.action = "ui_up" if k == KEY_W else "ui_down"
			ev.pressed = true
			Input.parse_input_event(ev)
			get_viewport().set_input_as_handled()


func _intro() -> void:
	_fade.color.a = 1.0
	_title_box.modulate.a = 0.0
	_entries.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_interval(0.25)
	tw.tween_property(_fade, "color:a", 0.0, 1.5).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(_title_box, "modulate:a", 1.0, 1.1).set_delay(0.5)
	tw.parallel().tween_property(_entries, "modulate:a", 1.0, 0.7).set_delay(1.1)


## Start a mission: fade out, then the game scene and its loading screen.
func _launch(path: String, over := false) -> void:
	if _busy or path == "":
		return
	if _defs.get(path) is StoryDef and _go_on and not over:
		_show("over")
		return
	_busy = true
	Game.story = _defs[path] if _defs.get(path) is StoryDef else null
	Game.chapter = 0
	Game.world = {}
	Game.selected_mission = Game.story.chapters[0].mission if Game.story else path
	Game.checkpoint = {}
	Game.carry = {}
	if Game.story:
		StorySave.write()
	_leave()


## On with the saved story: its last checkpoint, or the start of its chapter.
func _continue_story() -> void:
	if _busy or not StorySave.resume():
		return
	_busy = true
	_leave()


## Fade out, then the game scene, which loads what Game says.
func _leave() -> void:
	Prologue.forget()
	Settings.flush()
	Sfx.play("ui_hack_done", -9.0, 0.0)
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.55).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): get_tree().change_scene_to_file(game_scene))


func _quit() -> void:
	Settings.flush()
	get_tree().quit()
