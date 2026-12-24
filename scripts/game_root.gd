class_name GameRoot
extends Node3D
## The running game (scenes/game.tscn): loads the level and the mission that a
## MissionDef names, and owns what every mission needs around them: the
## environment, the player, the squad director, effects, HUD and menus.
##
## It knows no facility. What a level wants from it (ambience, dust in the
## air, where debris may land) the level says with its own nodes; what a
## mission does is the MissionRunner's business.
##
## Start-up, in order:
##   1. the mission definition (small, loaded at once);
##   2. the level scene, behind the loading screen (on a loader thread with
##      live progress if `threaded_loading` is on);
##   3. level, mission, navigation, player, HUD, menus, units;
##   4. shader warm-up behind the loading screen;
##   5. the briefing (or straight back into play after a restart from a
##      checkpoint).
## "Restart" reloads this scene; nothing of a previous run outlives it.

## The mission to play: a MissionDef resource.
@export_file("*.tres") var mission_path := ""
@export var world_environment: WorldEnvironment
@export var loading: LoadingScreen
## Load the level scene on a loader thread, with live progress. Off (the
## default): load it on the main thread behind the same screen, which then
## shows the step but cannot move while the scene loads.
##
## Off by default because of what was measured in M5.2 stage 4: with loader
## sub-threads the engine crashed in 2 of about 90 starts. With one loader
## thread it did not crash in 38 starts and was about as fast as the main
## thread, but 38 starts do not clear a fault that showed twice in 90.
@export var threaded_loading := false

var level: Level
var player: Player
var director: Director
var hud: CanvasLayer
var menus: CanvasLayer
var env: Environment
var mission: MissionRunner
var mission_def: MissionDef
var _flicker := []
var _end_t := -1.0
var _ambience: AudioStreamPlayer
var _pending_scene := ""       # level scene being loaded on a thread
var _mode := "baked"
var _t0 := 0
var _failed := false

## Legacy tooling, present in the project but never in an export: the code
## that originally built the first facility (`--level=procedural`, for
## comparison with the scenes) and the tool that wrote the scenes from it
## (`--bake-level`).
const LEGACY_BUILDER := "res://tools/legacy_level/level_builder.gd"
const LEVEL_BAKER := "res://tools/legacy_level/level_baker.gd"

## Share of the progress bar given to reading the level from disk; the rest is
## building it.
const LOAD_SHARE := 0.6


func _ready() -> void:
	# A reload must not leave anything pointing into the scene before it.
	Game.player = null
	Game.director = null
	Game.state = Game.State.BRIEFING     # nothing is in play while loading
	Game.set_meta("load_started_ms", Time.get_ticks_msec())
	# A private copy for this run. The scene's own Environment is a cached
	# resource that Settings keeps alive across a restart: what the mission
	# changes in it (the blackout) would still be there in the next run.
	env = world_environment.environment.duplicate()
	world_environment.environment = env
	Settings.register(env, get_viewport())
	var args := OS.get_cmdline_user_args()
	var legacy := ResourceLoader.exists(LEGACY_BUILDER)
	var baking := "--bake-level" in args and legacy and ResourceLoader.exists(LEVEL_BAKER)
	var path := mission_path if Game.selected_mission == "" else Game.selected_mission
	for a in args:
		if a.begins_with("--level="):
			_mode = a.get_slice("=", 1)
		elif a.begins_with("--mission=") and Game.autotest:
			path = a.get_slice("=", 1)   # validation runs only: a test mission
	mission_def = (load(path) as MissionDef) if ResourceLoader.exists(path) else null
	if mission_def == null:
		_fail("No mission definition at '%s'." % path)
		return
	if (_mode == "procedural" or "--bake-level" in args) and not legacy:
		_fail("The legacy level builder is not part of this build; only the scene-based level can be loaded.")
		return
	var chapter := StoryDef.chapter_line()
	loading.begin(chapter if chapter != "" else mission_def.title)
	_t0 = Time.get_ticks_usec()
	if _mode == "procedural" or baking:
		# Developer paths: the level built in code, at once.
		_mode = "procedural"
		var built: Level = load(LEGACY_BUILDER).new()
		built.set("reference_build", baking)
		_start(built, baking)
		return
	_mode = "baked"
	if not ResourceLoader.exists(mission_def.level_scene):
		_fail("Mission '%s' names a level scene that does not exist: '%s'." % [mission_def.id, mission_def.level_scene])
		return
	# One loader thread, and not before the scene this one replaced is gone.
	# Loading with sub-threads crashed the engine in 2 of about 90 starts (heap
	# corruption; once at the first start after a texture came out half-sized,
	# once at a restart).
	await get_tree().process_frame
	await get_tree().process_frame
	if not threaded_loading:
		var scene := load(mission_def.level_scene) as PackedScene
		var lvl: Level = scene.instantiate() as Level if scene else null
		if lvl == null:
			_fail("'%s' is not a level scene." % mission_def.level_scene)
			return
		_start(lvl, false)
		return
	var err := ResourceLoader.load_threaded_request(mission_def.level_scene, "PackedScene", false)
	if err != OK:
		_fail("Could not start loading '%s' (error %d)." % [mission_def.level_scene, err])
		return
	_pending_scene = mission_def.level_scene


## Follow the threaded load; start the game when the level scene is in memory.
func _poll_loading() -> void:
	var progress := []
	match ResourceLoader.load_threaded_get_status(_pending_scene, progress):
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			loading.progress("LOADING", (progress[0] if not progress.is_empty() else 0.0) * LOAD_SHARE)
		ResourceLoader.THREAD_LOAD_LOADED:
			var scene := ResourceLoader.load_threaded_get(_pending_scene) as PackedScene
			var path := _pending_scene
			_pending_scene = ""
			if scene == null:
				_fail("'%s' is not a scene." % path)
				return
			var lvl := scene.instantiate() as Level
			if lvl == null:
				_fail("The root of '%s' is not a Level." % path)
				return
			_start(lvl, false)
		_:
			var path := _pending_scene
			_pending_scene = ""
			_fail("Loading '%s' failed." % path)


## Something needed to start is missing or broken: say so and stop, instead
## of leaving a black window. A validation run ends INCOMPLETE (exit 3).
func _fail(text: String) -> void:
	_failed = true
	push_error(text)
	if loading:
		loading.fail(text)
	if Game.autotest:
		get_tree().quit(3)


func _start(lvl: Level, baking: bool) -> void:
	level = lvl
	level.name = "Level"
	add_child(level)
	level.build()
	Game.set_meta("level_mode", _mode)
	Game.set_meta("level_build_ms", (Time.get_ticks_usec() - _t0) / 1000.0)
	if baking:
		# Developer tool, not part of play: write the level out as scenes and quit.
		var baker = load(LEVEL_BAKER).new()
		var code: int = baker.bake(level, mission_def.level_scene)
		get_tree().quit(code)
		return
	mission = MissionRunner.new()
	mission.name = "Mission"
	add_child(mission)
	mission.setup(self, level, mission_def)   # applies checkpoint world state before the bake
	mission.completed.connect(func():
		_end_t = 1.5
		if Game.story and not more_story():
			StorySave.clear())         # finished
	Fx.setup(self)
	_level_effects()
	loading.progress("NAVIGATION", LOAD_SHARE + 0.15)
	await get_tree().process_frame
	level.bake_nav()
	director = Director.new()
	director.name = "Director"
	add_child(director)
	director.setup(get_world_3d())
	mission.director = director
	player = Player.new()
	player.name = "Player"
	player.kit = mission_def.kit.duplicate()
	player.shields_left = mission_def.shields
	player.has_torch = mission_def.torch
	player.variants = mission_def.variants
	add_child(player)
	player.global_transform = level.player_start
	hud = preload("res://scripts/ui/hud.gd").new()
	add_child(hud)
	hud.bind(player)
	menus = preload("res://scripts/ui/menus.gd").new()
	add_child(menus)
	menus.def = mission_def
	menus.player = player
	menus.deploy.connect(_on_deploy)
	player.died.connect(func(): _end_t = 2.5)
	for l in level.find_children("*", "Light3D", true, false):
		if l.has_meta("flicker"):
			_flicker.append([l, l.light_energy, 0.0])
	if level.ambience_loop != "":
		_ambience = Sfx.loop_2d(level.ambience_loop, level.ambience_db)
	loading.progress("UNITS", LOAD_SHARE + 0.3)
	# The navigation map needs a sync before path queries are valid: wait
	# until a path from the player's start to the first unit's post exists.
	var map := get_world_3d().navigation_map
	var from := level.player_start.origin
	var to: Vector3 = mission.specs[mission.start_set[0]].pos if not mission.start_set.is_empty() else from
	for i in 120:
		await get_tree().physics_frame
		if NavigationServer3D.map_get_path(map, from, to, true).size() > 0:
			break
	director.cover_points = level.build_cover_points()
	director.setup_doors(level.doors)
	var space := get_world_3d().direct_space_state
	for d in level.doors.values():
		d.fit_swing(space)
	mission.spawn_start()
	loading.progress("SHADERS", 1.0)
	# Shader warm-up in front of the camera while the screen is covered.
	var cam_t := player.camera.global_transform
	Fx.warmup(cam_t.origin - cam_t.basis.z * 4.0 + Vector3.DOWN * 0.8, cam_t.basis.z)
	for w in player.weapons:
		w._flash.visible = true
		w.visible = true
	menus.warm(true)        # the menus' backdrop shader, so the first pause does not hitch
	await get_tree().process_frame
	await get_tree().process_frame
	menus.warm(false)
	for w in player.weapons:
		w._flash.visible = false
		w.visible = w == player.weapon()
	Game.state = Game.State.BRIEFING
	Game.set_meta("ready_ms", Time.get_ticks_msec())
	# The test harness ships only in validation builds (excluded from release).
	# --ui_flow runs it on top of the normal start (briefing or checkpoint resume).
	var ap_path := "res://scripts/test/autopilot.gd"
	var ui_flow := Game.autotest and "--ui_flow" in OS.get_cmdline_user_args() and ResourceLoader.exists(ap_path)
	if Game.autotest and not ui_flow and ResourceLoader.exists(ap_path):
		var ap: Node = _new_autopilot(ap_path)
		if ap == null:
			return
		ap.name = "Autopilot"
		add_child(ap)
		if mission.restoring:
			mission.resume()
		loading.finish()
		ap.run(self)
	elif mission.restoring:
		# Checkpoint respawn: straight back in, never through the briefing.
		mission.resume()
		menus.hide_all()
		loading.finish()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif not mission_def.briefing:
		menus.hide_all()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if Prologue.due(mission_def) and not Game.autotest:
			var opening := Prologue.new()
			add_child(opening)
			opening.finished.connect(func():
				player.hold_fire()
				_on_deploy())
			opening.play(mission_def)
		else:
			_on_deploy()
		loading.finish()
	else:
		menus.open("briefing")
		loading.finish()
	if ui_flow:
		var ap: Node = _new_autopilot(ap_path)
		if ap == null:
			return
		ap.name = "Autopilot"
		add_child(ap)
		ap.run(self)


## What the level asks of the game's effects: where debris particles may
## land, and dust in the air of its large rooms.
func _level_effects() -> void:
	# Heightfield so debris particles land on floors and props: the volume the
	# level names, or else everything it contains.
	var hf := GPUParticlesCollisionHeightField3D.new()
	var bounds := level.bounds()
	var field_at := bounds.get_center()
	var field_size := bounds.size
	if level.has_marker("fx/debris_field"):
		field_at = level.marker("fx/debris_field").origin
		field_size = level.marker_info("fx/debris_field").get("size", field_size)
	hf.size = field_size
	hf.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_1024
	hf.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	add_child(hf)
	hf.global_position = field_at
	# Dust motes (visible in the light shafts): one volume per "dust/<n>" marker.
	for id in level.marker_series("dust"):
		var info := level.marker_info(id)
		Fx.motes(level.marker(id).origin, info.get("size", Vector3.ONE), int(info.get("amount", 100)))


func _exit_tree() -> void:
	# The ambience loop plays on the Sfx service, which outlives this scene.
	if is_instance_valid(_ambience):
		_ambience.queue_free()
	_ambience = null
	if _pending_scene != "":
		# Let an unfinished load finish and drop it, so nothing is left queued.
		ResourceLoader.load_threaded_get(_pending_scene)
		_pending_scene = ""


## A validation run whose harness does not load must end, with the INCOMPLETE
## exit code, instead of leaving an input-less game window open for ever.
func _new_autopilot(path: String) -> Node:
	var script: GDScript = load(path)
	if script == null or not script.can_instantiate():
		push_error("Validation harness failed to load (%s); ending with exit code 3 (INCOMPLETE)." % path)
		get_tree().quit(3)
		return null
	return script.new()


## Is a story being played that goes on after this mission?
func more_story() -> bool:
	return Game.story != null and Game.story.has_chapter(Game.chapter + 1)


## Straight into the next chapter. What the player takes along is in Game.carry.
func next_chapter() -> void:
	Game.chapter += 1
	Game.selected_mission = Game.story.chapters[Game.chapter].mission
	Game.checkpoint = {}
	StorySave.write()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _fade_to_next() -> void:
	player.input_enabled = false
	var c := CanvasLayer.new()
	c.layer = 30
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.color = Color(0, 0, 0, 0)
	c.add_child(r)
	add_child(c)
	var tw := create_tween()
	tw.tween_property(r, "color:a", 1.0, 1.2).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(next_chapter)


func _on_deploy() -> void:
	Game.begin_mission()
	mission.begin()


func _process(delta: float) -> void:
	if _pending_scene != "":
		_poll_loading()
		return
	# Light flicker
	for f in _flicker:
		var l: Light3D = f[0]
		f[2] -= delta
		if f[2] <= 0.0:
			f[2] = randf_range(0.03, 0.4) if randf() < 0.7 else randf_range(1.0, 3.0)
			l.light_energy = f[1] * (randf_range(0.0, 0.35) if randf() < 0.45 else 1.0)
	if _end_t > 0.0:
		_end_t -= delta
		if _end_t <= 0.0 and not Game.autotest:
			if Game.state == Game.State.COMPLETE and more_story():
				_fade_to_next()
			else:
				menus.open("complete" if Game.state == Game.State.COMPLETE else "failed")
