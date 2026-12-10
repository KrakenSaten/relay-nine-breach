@tool
extends EditorPlugin
## Temporary, never committed: performs three ordinary editor edits on the
## office room scene through the editor's own API, saves the scene, and saves
## pictures of the editor window before and after each.

const OUT := "C:/Users/ANDRWG~1/AppData/Local/Temp/claude/s/492750559989/scratchpad/r/out/demo/"
const ROOM := "res://scenes/levels/substation_9b/rooms/office.tscn"


func _enter_tree() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		EditorInterface.get_base_control().queue_redraw()
		await get_tree().process_frame


func _shot(name: String) -> void:
	await _frames(12)
	var img := EditorInterface.get_base_control().get_viewport().get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("DEMO SHOT ", name)


func _surface() -> Control:
	var vp := EditorInterface.get_editor_viewport_3d(0)
	var p := vp.get_parent().get_parent()
	for k in p.get_children():
		if k is Control and k.get_class() == "Control":
			return k
	return null


func _focus(n: Node) -> void:
	var sel := EditorInterface.get_selection()
	sel.clear()
	sel.add_node(n)
	EditorInterface.edit_node(n)
	await _frames(10)
	var s := _surface()
	if s:
		for pressed in [true, false]:
			var ev := InputEventKey.new()
			ev.keycode = KEY_F
			ev.physical_keycode = KEY_F
			ev.pressed = pressed
			s.gui_input.emit(ev)
	await _frames(90)


func _find(root: Node, script_file: String, title := "") -> Node:
	for n in root.find_children("*", "", true, false):
		var sc: Script = n.get_script()
		if sc and sc.resource_path.get_file() == script_file and (title == "" or n.get("title") == title):
			return n
	return null


func _run() -> void:
	await get_tree().create_timer(10.0).timeout
	DirAccess.make_dir_recursive_absolute(OUT)
	EditorInterface.open_scene_from_path(ROOM)
	await _frames(150)
	EditorInterface.set_main_screen_editor("3D")
	var root := EditorInterface.get_edited_scene_root()
	var log: Array = []

	# 1. Re-label a terminal: two properties in the inspector.
	var term := _find(root, "terminal.gd", "SEC LOG")
	await _focus(term)
	await _shot("1_terminal_before")
	term.set("title", "DUTY ROSTER")
	var lines: Array[String] = ["Night shift: two technicians, one guard.", "Day shift cancelled until Relay Nine is back in sync."]
	term.set("lines", lines)
	log.append("terminal %s: title 'SEC LOG' -> 'DUTY ROSTER', lines replaced" % root.get_path_to(term))
	await _focus(term)
	await _shot("1_terminal_after")

	# 2. Re-aim a lamp: rotate the fixture.
	var lamp: Node3D = root.get_node("Fixtures/TrofferLight")
	await _focus(lamp)
	await _shot("2_lamp_before")
	lamp.rotation_degrees = Vector3(0, 0, 28.0)
	log.append("lamp %s: rotated 28 degrees about Z" % root.get_path_to(lamp))
	await _focus(lamp)
	await _shot("2_lamp_after")

	# 3. Move a prop: the model and its collision body, selected together.
	var prop: Node3D = root.get_node("Static/server_rack")
	var body: Node3D = root.get_node_or_null("Static/server_rack_Collider")
	await _focus(prop)
	await _shot("3_prop_before")
	var by := Vector3(0.0, 0.0, 1.2)
	prop.position += by
	if body:
		body.position += by
	log.append("prop %s%s: moved by %s" % [root.get_path_to(prop), " and its collider" if body else "", by])
	await _focus(prop)
	await _shot("3_prop_after")

	EditorInterface.mark_scene_as_unsaved()
	var err := EditorInterface.save_scene()
	print("DEMO SAVE ", err)
	var f := FileAccess.open(OUT + "edits.txt", FileAccess.WRITE)
	f.store_string("\n".join(PackedStringArray(log)) + "\n")
	f.close()
	await _frames(30)
	get_tree().quit()
