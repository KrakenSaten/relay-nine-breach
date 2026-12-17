extends Node
## Developer tool, not part of a build: pictures SILENT OUTBREAK's screens:
## the operations panel (both tabs), the title card, play with the
## interface, LISTEN, the pause menu and the debrief. Started by the main
## menu when the game is run from the project with
##
##     -- --so_shots=<folder>

var dir := ""


func run(p_dir: String) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	dir = p_dir
	DirAccess.make_dir_recursive_absolute(dir)
	var menu: MainMenu = get_tree().current_scene
	await wait(5.0)
	await take("so_01_main_menu")
	menu._show("ops")
	await wait(0.8)
	await take("so_02_ops_deadband")
	for p in menu._defs:
		if (menu._defs[p] as MissionDef).mode == "outbreak":
			menu._select_op(p)
	await wait(0.6)
	await take("so_03_ops_silent_outbreak")
	menu._show("home")
	menu._launch(menu._mission)
	var root: GameRoot = null
	for i in 600:
		await wait(0.1)
		root = get_tree().current_scene as GameRoot
		if root and root.get_node_or_null("TitleCard") != null:
			break
	await wait(4.5)
	await take("so_04_title_card")
	var card := root.get_node_or_null("TitleCard")
	if card:
		card.call("_finish")
	for i in 200:
		await wait(0.1)
		if Game.is_active():
			break
	await wait(5.0)
	await take("so_05_awakening")
	var kit: OutbreakKit = root.player.tools
	kit.toggle_light()
	await wait(1.5)
	await take("so_06_flashlight")
	kit.listening = true
	kit._listen_k = 1.0
	await wait(0.2)
	await take("so_07_listen")
	root.menus.open("pause")
	await wait(1.2)
	await take("so_08_pause")
	root.menus.open("failed")
	await wait(0.6)
	await take("so_09_debrief_failed")
	root.menus.open("complete")
	await wait(0.6)
	await take("so_10_debrief_complete")
	get_tree().quit(0)


func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func take(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join(n + ".png"))
	print("so_shots: ", n)
