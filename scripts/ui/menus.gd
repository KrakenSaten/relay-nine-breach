extends CanvasLayer
## Pause, settings, loadout (attachments) and end-of-mission screens; hosts the
## tactical briefing (Briefing) before deployment and for review from pause.
##
## The screens are lists built into `content`, over the game blurred behind
## them. Settings is the shared SettingsScreen.

signal deploy

const MAIN_MENU := "res://scenes/main_menu.tscn"
const ACCENT := UIKit.AMBER

var font: Font
var panel: Control
var content: VBoxContainer
var screen := ""
var player: Player
var briefing: Briefing
var settings: SettingsScreen
var ui_test := false   # validation runs that drive the real menus (--ui_flow)
var _dim: ColorRect
var _center: Control
var _hints: Label
var _pending := ""     # what the confirmation screen is asking about


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	ui_test = "--ui_flow" in OS.get_cmdline_user_args()
	font = UIKit.font("label")
	_dim = UIKit.blur_backdrop(0.66)
	_dim.name = "Dim"
	add_child(_dim)
	var grade := ColorRect.new()
	grade.set_anchors_preset(Control.PRESET_FULL_RECT)
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gm := UIKit.shader(UIKit.GRADE_SHADER)
	gm.set_shader_parameter("side", 1.0)
	gm.set_shader_parameter("strength", 0.6)
	grade.material = gm
	_dim.add_child(grade)
	# The list: a column on the left, centred vertically.
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	column.offset_left = 118
	column.offset_right = 118 + 1180
	column.offset_top = 40
	column.offset_bottom = -70
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	_center = column
	panel = column
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 4)
	content.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(content)
	_hints = UIKit.label("W S  /  ARROWS   SELECT          ENTER   CONFIRM          ESC   BACK", "mono", 13, UIKit.MUTED)
	_hints.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hints.offset_left = 120
	_hints.offset_right = 1200
	_hints.offset_top = -52
	_hints.offset_bottom = -30
	add_child(_hints)
	settings = SettingsScreen.new()
	settings.name = "Settings"
	add_child(settings)
	settings.closed.connect(_back)
	Game.request_loadout.connect(func(): open("loadout"))
	briefing = Briefing.new()
	briefing.name = "Briefing"
	add_child(briefing)
	briefing.deploy_confirmed.connect(_deploy)
	briefing.request.connect(_on_briefing_request)
	hide_all()


func hide_all() -> void:
	screen = ""
	visible = false
	Settings.flush()
	if settings:
		settings.visible = false
	if briefing:
		briefing.dismiss()
	get_tree().paused = false
	if is_instance_valid(player):
		player.hold_fire()
	if Game.state not in [Game.State.COMPLETE, Game.State.FAILED, Game.State.BRIEFING]:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Draw the backdrop once behind the loading screen, so its shader is
## compiled before the player first opens a menu.
func warm(on: bool) -> void:
	visible = on
	_dim.visible = on
	_center.visible = false
	_hints.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if Game.autotest and not ui_test:
		return
	var esc: bool = event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_ESCAPE
	if screen == "":
		if event.is_action_pressed("pause") and Game.is_active():
			open("pause")
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("loadout") and Game.is_active() and Game.mode != "outbreak":
			open("loadout")
			get_viewport().set_input_as_handled()
		return
	if screen == "pause" and event.is_action_pressed("pause"):
		hide_all()
		get_viewport().set_input_as_handled()
	elif esc:
		match screen:
			"briefing_review": open("pause")
			"licences": _back()
			"settings": settings.back()
			"loadout", "confirm": _back()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and _center.visible:
		# W and S move through a list like the arrow keys.
		var k: int = (event as InputEventKey).physical_keycode
		if k == KEY_W or k == KEY_S:
			var ev := InputEventAction.new()
			ev.action = "ui_up" if k == KEY_W else "ui_down"
			ev.pressed = true
			Input.parse_input_event(ev)
			get_viewport().set_input_as_handled()


func open(s: String) -> void:
	screen = s
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for c in content.get_children():
		content.remove_child(c)
		c.queue_free()
	var brief := s in ["briefing", "briefing_review"]
	var list := not brief and s != "settings"
	_dim.visible = not brief
	_center.visible = list
	_hints.visible = list
	settings.visible = false
	if brief:
		briefing.present("deploy" if s == "briefing" else "review", get_parent())
	else:
		briefing.dismiss()
	match s:
		"pause": _pause()
		"settings": settings.open()
		"loadout": _loadout()
		"licences": _licences()
		"confirm": _confirm()
		"complete": _end(true)
		"failed": _end(false)
	if list:
		_focus_first.call_deferred()


func _focus_first() -> void:
	for c in content.find_children("*", "Button", true, false):
		var b := c as Button
		if not b.disabled and b.focus_mode != Control.FOCUS_NONE and b.is_visible_in_tree():
			b.grab_focus()
			return


# ---------------------------------------------------------------- pieces
func _title(t: String, size := 34, col := UIKit.INK) -> Label:
	var l := UIKit.label(t, "display", size, col)
	content.add_child(l)
	return l


func _kicker(t: String, col := UIKit.AMBER) -> Label:
	var l := UIKit.label(t, "mono", 13, col)
	content.add_child(l)
	return l


func _text(t: String, size := 16, col := UIKit.BODY) -> Label:
	var l := UIKit.label(t, "body", size, col, true)
	l.custom_minimum_size.x = 760
	content.add_child(l)
	return l


## An entry of the list (a direct child of `content`).
func _entry(t: String, cb: Callable, note := "") -> Button:
	var e := UIKit.entry(t, cb, note, 30)
	e.custom_minimum_size.x = 620
	e.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	content.add_child(e)
	return e


func _button(t: String, cb: Callable, parent: Control = null, selected := false) -> Button:
	var b := UIKit.button(t, cb, selected)
	(parent if parent else content).add_child(b)
	if parent == null:
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return b


func _spacer(h := 8) -> void:
	content.add_child(UIKit.spacer(h))


func _rule() -> void:
	var r := UIKit.rule(560.0, 120.0)
	r.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	content.add_child(r)


# ---------------------------------------------------------------- screens
func _on_briefing_request(what: String) -> void:
	match what:
		"loadout": open("loadout")
		"settings": open("settings")
		"quit": _to_menu()
		"return": open("pause")


func _deploy() -> void:
	hide_all()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	deploy.emit()


func _pause() -> void:
	_kicker("OPERATION SUSPENDED   //   DIFFICULTY  " + Difficulty.level_name())
	_title("PAUSED", 76)
	_rule()
	_spacer(6)
	_kicker("CURRENT OBJECTIVE", UIKit.MUTED)
	_text(Game.objective_text if Game.objective_text != "" else "-", 18, UIKit.INK)
	_spacer(18)
	_entry("RESUME", hide_all)
	if Game.mode != "outbreak":
		_entry("MISSION BRIEFING", func(): open("briefing_review"))
		_entry("LOADOUT", func(): open("loadout"))
	_entry("SETTINGS", func(): open("settings"))
	if _has_checkpoint():
		_entry("RESTART FROM CHECKPOINT - " + String(Game.checkpoint.name).to_upper(), _restart_checkpoint)
	_entry("RESTART MISSION", func(): _ask("restart"))
	_entry("MAIN MENU", func(): _ask("menu"))
	_entry("QUIT TO DESKTOP", func(): _ask("quit"))


func _back() -> void:
	open("briefing" if Game.state == Game.State.BRIEFING else "pause")


## Leaving the mission loses what was done since the last checkpoint: ask.
func _ask(what: String) -> void:
	_pending = what
	open("confirm")


func _confirm() -> void:
	var titles := {"restart": "RESTART THE MISSION?", "menu": "RETURN TO THE MAIN MENU?", "quit": "QUIT TO DESKTOP?"}
	_kicker("CONFIRM")
	_title(titles.get(_pending, "CONFIRM?"), 52)
	_rule()
	_spacer(6)
	_text("The operation ends here. Progress in this mission, checkpoints included, is not kept.", 18)
	_spacer(18)
	_entry("NO, GO BACK", _back)
	_entry("YES", _confirmed)


func _confirmed() -> void:
	match _pending:
		"restart": _restart()
		"menu": _to_menu()
		"quit":
			Settings.flush()
			get_tree().quit()


func _to_menu() -> void:
	Settings.flush()
	Game.checkpoint = {}
	Game.state = Game.State.BRIEFING
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU)


## Godot Engine and third-party notices. Distributed builds must carry them;
## the same texts are written next to the executable by the release script.
## (The main menu shows them under Credits.)
func _licences() -> void:
	_kicker("RELAY NINE: BREACH")
	_title("LICENCES AND CREDITS", 44)
	_spacer(6)
	var box := RichTextLabel.new()
	box.bbcode_enabled = false
	box.selection_enabled = true
	box.custom_minimum_size = Vector2(1180, 620)
	box.add_theme_font_override("normal_font", UIKit.font("mono"))
	box.add_theme_font_size_override("normal_font_size", 14)
	box.add_theme_color_override("default_color", UIKit.BODY)
	box.text = Legal.full_text()
	content.add_child(box)
	_spacer()
	_button("BACK", _back)


func _loadout() -> void:
	_kicker("ARMORY")
	_title("VK-9 CARBINE  //  LOADOUT", 44)
	_rule()
	_spacer(4)
	var l: Dictionary = player.loadout if player else WeaponDefs.DEFAULT_LOADOUT
	for slot in ["optic", "muzzle", "grip", "mag"]:
		_kicker(slot.to_upper())
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		content.add_child(row)
		for att in WeaponDefs.SLOTS[slot]:
			var a: String = att
			var s: String = slot
			_button(WeaponDefs.ATTACHMENTS[a].label, _pick.bind(s, a), row, l[slot] == a)
		_text(WeaponDefs.ATTACHMENTS[l[slot]].desc, 15, UIKit.MUTED)
		_spacer(2)
	if player:
		var st: Dictionary = player.weapons[0].stats
		_spacer(4)
		var stats := UIKit.label("DAMAGE %.0f   RPM %.0f   MAG %d   RELOAD %.2fs   AIM %.2fs   V-RECOIL %.2f   H-RECOIL %.2f   NOISE %.0fm   ADS ZOOM %.2fx" % [
			st.damage, st.rpm, st.mag, st.reload, st.ads_time, st.recoil_v, st.recoil_h, st.noise, 0.86 / st.ads_fov], "mono", 14, UIKit.CYAN)
		content.add_child(stats)
		_text("Changes apply immediately. Magazine size changes take effect on the next reload.", 14, UIKit.MUTED)
	_spacer()
	_button("BACK", _back)


func _pick(slot: String, att: String) -> void:
	if player:
		var nl: Dictionary = player.loadout.duplicate()
		nl[slot] = att
		player.set_loadout(nl)
	open("loadout")


func _restart() -> void:
	Game.checkpoint = {}
	get_tree().paused = false
	get_tree().reload_current_scene()


func _restart_checkpoint() -> void:
	Game.checkpoint.pending = true
	get_tree().paused = false
	get_tree().reload_current_scene()


func _has_checkpoint() -> bool:
	return Game.checkpoint.has("name") and Game.state != Game.State.COMPLETE


func _end(win: bool) -> void:
	if Game.mode == "outbreak":
		_end_outbreak(win)
		return
	var s := Game.stats
	_kicker(("OPERATION DEADBAND" if win else "SIGNAL LOST") + "   //   " + Difficulty.level_name(), ACCENT if win else UIKit.RED)
	_title("MISSION COMPLETE" if win else "OPERATOR DOWN", 76, UIKit.INK if win else UIKit.RED)
	_rule()
	_spacer(6)
	_text("Relay Nine destroyed. Extraction on Freight Lift 2 confirmed." if win else "The Teslabots hold Substation 9-B.", 19, UIKit.INK)
	_spacer(10)
	var acc = 0.0 if s.shots == 0 else float(s.hits) / s.shots * 100.0
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 44)
	grid.add_theme_constant_override("v_separation", 2)
	content.add_child(grid)
	var cells := [
		["TIME", "%d:%02d" % [int(Game.elapsed()) / 60, int(Game.elapsed()) % 60]],
		["KILLS", str(s.kills)],
		["ACCURACY", "%.0f%%" % acc],
		["CORE OVERLOADS", str(s.core_kills)],
		["OPTIC HITS", str(s.head_hits)],
		["DAMAGE TAKEN", str(int(s.damage_taken))],
	]
	for c in cells:
		grid.add_child(UIKit.label(c[0], "mono", 13, UIKit.MUTED))
	for c in cells:
		grid.add_child(UIKit.label(c[1], "display", 34, UIKit.INK))
	_spacer(18)
	if not win and _has_checkpoint():
		_entry("RESTART FROM CHECKPOINT - " + String(Game.checkpoint.name).to_upper(), _restart_checkpoint)
	_entry("RESTART MISSION", _restart)
	_entry("MAIN MENU", _to_menu)
	_entry("QUIT TO DESKTOP", func():
		Settings.flush()
		get_tree().quit())


## SILENT OUTBREAK's debrief: the night as the facility heard it.
func _end_outbreak(win: bool) -> void:
	var s := Game.stats
	var root := get_parent()
	var def: MissionDef = root.get("mission_def") if root else null
	var t: Dictionary = def.end_texts if def else {}
	var ember := Color(0.82, 0.22, 0.16)
	_kicker(String(t.get("win_kicker" if win else "fail_kicker", "SILENT OUTBREAK")) + "   //   " + Difficulty.level_name(), Color(0.86, 0.84, 0.78) if win else ember)
	_title(String(t.get("win_title" if win else "fail_title", "SURVIVED" if win else "YOU WERE HEARD")), 76, UIKit.INK if win else ember)
	_rule()
	_spacer(6)
	_text(String(t.get("win_text" if win else "fail_text", "")), 19, UIKit.INK)
	_spacer(10)
	var heard: Dictionary = s.get("so_heard_by", {})
	var total_heard := 0
	for k in heard:
		total_heard += int(heard[k])
	var parts: Array[String] = []
	var names := {"gunshot": "by gunfire", "footstep": "by footsteps", "impact": "by rounds landing", "door": "by doors",
		"thrown": "by something you threw", "struggle": "in a struggle", "handling": "by reloading or handling", "machine": "by machinery", "": "by other noise"}
	for k in heard:
		parts.append("%d %s" % [int(heard[k]), names.get(k, "by " + String(k))])
	var line := "Nothing heard you." if total_heard == 0 else ("You were heard %d time%s: %s." % [total_heard, "" if total_heard == 1 else "s", ", ".join(parts)])
	_text(line, 17, UIKit.BODY)
	_spacer(8)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 44)
	grid.add_theme_constant_override("v_separation", 2)
	content.add_child(grid)
	var cells := [
		["TIME", "%d:%02d" % [int(Game.elapsed()) / 60, int(Game.elapsed()) % 60]],
		["SHOTS", "%d / %d" % [int(s.get("so_shots_loud", 0)), int(s.get("so_shots_supp", 0))]],
		["TAKEDOWNS", str(int(s.get("so_takedowns", 0)))],
		["PURSUITS", str(int(s.get("so_pursuits", 0)))],
		["GRABS", str(int(s.get("so_grabs", 0)))],
		["ROUNDS LEFT", str(int(s.get("so_rounds_left", 0)))],
	]
	for c in cells:
		grid.add_child(UIKit.label(c[0], "mono", 13, UIKit.MUTED))
	for c in cells:
		grid.add_child(UIKit.label(c[1], "display", 34, UIKit.INK))
	_text("SHOTS: unsuppressed / suppressed", 13, UIKit.MUTED)
	_spacer(18)
	if not win and _has_checkpoint():
		_entry("RESTART FROM CHECKPOINT - " + String(Game.checkpoint.name).to_upper(), _restart_checkpoint)
	_entry("RESTART MISSION", _restart)
	_entry("MAIN MENU", _to_menu)
	_entry("QUIT TO DESKTOP", func():
		Settings.flush()
		get_tree().quit())
