extends Node
## Developer tool, not part of a build: saves a picture of every menu screen,
## then starts the mission and saves the briefing, the HUD and the in-game
## menus. Started by the main menu when the game is run from the project with
##
##     -- --ui_shots=<folder>
##
## It drives the real screens; nothing is compared with anything.

var dir := ""


func run(p_dir: String) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	dir = p_dir
	DirAccess.make_dir_recursive_absolute(dir)
	var menu: MainMenu = get_tree().current_scene
	await wait(5.0)
	await take("01_main_menu")
	menu._show("ops")
	await wait(0.6)
	await take("02_operations")
	menu._show("home")
	for i in SettingsScreen.TABS.size():
		menu._show("settings")
		menu._settings.open(i)
		await wait(0.5)
		await take("0%d_settings_%s" % [3 + i, SettingsScreen.TABS[i].to_lower()])
	menu._settings._begin_capture("interact", "Interact", 0)
	await wait(0.3)
	await take("07_settings_rebind")
	menu._settings._end_capture()
	menu._settings.back()
	menu._show("credits")
	await wait(0.5)
	await take("08_credits")
	menu._credits.back()
	menu._show("exit")
	await wait(0.3)
	await take("09_exit")
	menu._show("home")
	menu._launch(menu._mission)
	# The game scene: wait for the briefing.
	var root: GameRoot = null
	for i in 600:
		await wait(0.1)
		root = get_tree().current_scene as GameRoot
		if root and root.menus and root.menus.screen == "briefing":
			break
	if root == null:
		push_error("ui_shots: the game scene did not start")
		get_tree().quit(1)
		return
	await wait(7.0)
	await take("10_briefing")
	root.menus.briefing.start_deploy()
	for i in 200:
		await wait(0.1)
		if Game.is_active() and not root.menus.briefing.visible:
			break
	await wait(2.5)
	await take("11_hud")
	root.menus.open("pause")
	await wait(1.2)
	await take("12_pause")
	root.menus.open("settings")
	root.menus.settings.open(1)
	await wait(0.5)
	await take("13_pause_settings")
	root.menus.open("loadout")
	await wait(0.5)
	await take("14_loadout")
	root.menus._ask("menu")
	await wait(0.5)
	await take("15_confirm")
	root.menus.open("failed")
	await wait(0.5)
	await take("16_operator_down")
	root.menus.open("complete")
	await wait(0.5)
	await take("17_mission_complete")
	# Back to the main menu from a mission.
	root.menus._to_menu()
	for i in 100:
		await wait(0.1)
		if get_tree().current_scene is MainMenu:
			break
	if not (get_tree().current_scene is MainMenu):
		push_error("ui_shots: the main menu did not come back")
		get_tree().quit(1)
		return
	await wait(4.0)
	await take("18_back_at_main_menu")
	get_tree().quit()


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func take(shot: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join(shot + ".png"))
