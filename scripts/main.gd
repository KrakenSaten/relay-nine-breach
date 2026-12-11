extends Node3D
## Bootstraps the mission: environment, level, navigation, player, Teslabots,
## HUD/menus. The objective flow, encounters and checkpoints live in Mission.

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


## The mission the game plays: a MissionDef, which names its level scene.
const DEFAULT_MISSION := "res://scenes/levels/substation_9b/substation_9b_mission.tres"
## Where the legacy conversion tool writes the facility's scenes.
const BAKED_LEVEL := "res://scenes/levels/substation_9b/substation_9b.tscn"
## Legacy tooling, present in the project but never in an export: the code
## that originally built the facility (`--level=procedural`, for comparison
## with the scenes) and the tool that wrote the scenes from it (`--bake-level`).
const LEGACY_BUILDER := "res://tools/legacy_level/level_builder.gd"
const LEVEL_BAKER := "res://tools/legacy_level/level_baker.gd"


func _ready() -> void:
	_setup_env()
	var args := OS.get_cmdline_user_args()
	var legacy := ResourceLoader.exists(LEGACY_BUILDER)
	var baking := "--bake-level" in args and legacy and ResourceLoader.exists(LEVEL_BAKER)
	var mode := "baked"
	var mission_path := DEFAULT_MISSION
	for a in args:
		if a.begins_with("--level="):
			mode = a.get_slice("=", 1)
		elif a.begins_with("--mission=") and Game.autotest:
			mission_path = a.get_slice("=", 1)   # validation runs only: a test mission
	mission_def = load(mission_path) as MissionDef
	if mission_def == null:
		push_error("no mission definition at %s" % mission_path)
		get_tree().quit(3)
		return
	if (mode == "procedural" or "--bake-level" in args) and not legacy:
		push_error("the legacy level builder is not part of this build; only the scene-based level can be loaded")
		get_tree().quit(3)
		return
	var t0 := Time.get_ticks_usec()
	if mode == "procedural" or baking:
		mode = "procedural"
		level = load(LEGACY_BUILDER).new()
		level.set("reference_build", baking)
	else:
		mode = "baked"
		level = (load(mission_def.level_scene) as PackedScene).instantiate()
	level.name = "Level"
	add_child(level)
	level.build()
	Game.set_meta("level_mode", mode)
	Game.set_meta("level_build_ms", (Time.get_ticks_usec() - t0) / 1000.0)
	if baking:
		# Developer tool, not part of play: write the level out as scenes and quit.
		var baker = load(LEVEL_BAKER).new()
		var code: int = baker.bake(level, BAKED_LEVEL)
		get_tree().quit(code)
		return
	mission = MissionRunner.new()
	mission.name = "Mission"
	add_child(mission)
	mission.setup(self, level, mission_def)   # applies checkpoint world state before the bake
	mission.completed.connect(func(): _end_t = 1.5)
	Fx.setup(self)
	# Heightfield so debris particles land on floors and props.
	var hf := GPUParticlesCollisionHeightField3D.new()
	hf.size = Vector3(78.0, 14.0, 80.0)
	hf.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_1024
	hf.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	add_child(hf)
	hf.global_position = Vector3(13.0, 5.0, -24.0)
	# Dust motes in the large spaces (visible in the light shafts).
	Fx.motes(Vector3(20.5, 4.5, -14.0), Vector3(22.0, 8.5, 23.0), 260)
	Fx.motes(Vector3(8.0, 3.0, 7.0), Vector3(15.0, 5.5, 13.0), 140)
	Fx.motes(Vector3(-15.0, 4.5, -16.5), Vector3(17.0, 8.0, 25.0), 160)
	Fx.motes(Vector3(41.0, 5.0, -16.0), Vector3(17.0, 9.0, 27.0), 160)
	Fx.motes(Vector3(22.0, 6.0, -52.0), Vector3(19.0, 11.0, 19.0), 180)
	level.bake_nav()
	director = Director.new()
	director.name = "Director"
	add_child(director)
	director.setup(get_world_3d())
	mission.director = director
	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.global_transform = level.player_start
	hud = preload("res://scripts/ui/hud.gd").new()
	add_child(hud)
	hud.bind(player)
	menus = preload("res://scripts/ui/menus.gd").new()
	add_child(menus)
	menus.player = player
	menus.deploy.connect(_on_deploy)
	player.died.connect(func(): _end_t = 2.5)
	for l in level.find_children("*", "Light3D", true, false):
		if l.has_meta("flicker"):
			_flicker.append([l, l.light_energy, 0.0])
	Sfx.loop_2d("ambience_facility", -11.0)
	# Navigation map needs a sync before path queries are valid.
	var map := get_world_3d().navigation_map
	for i in 120:
		await get_tree().physics_frame
		if NavigationServer3D.map_get_path(map, Vector3(8, 0, 11), Vector3(15, 0, -31), true).size() > 0:
			break
	director.cover_points = level.build_cover_points()
	director.setup_doors(level.doors)
	var space := get_world_3d().direct_space_state
	for d in level.doors.values():
		d.fit_swing(space)
	mission.spawn_start()
	# Shader warm-up in front of the camera while the briefing covers the screen.
	var cam_t := player.camera.global_transform
	Fx.warmup(cam_t.origin - cam_t.basis.z * 4.0 + Vector3(0, -0.8, 0), cam_t.basis.z)
	for w in player.weapons:
		w._flash.visible = true
		w.visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	for w in player.weapons:
		w._flash.visible = false
	player.weapons[1].visible = false
	Game.state = Game.State.BRIEFING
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
		ap.run(self)
	elif mission.restoring:
		# Checkpoint respawn: straight back in, never through the briefing.
		mission.resume()
		menus.hide_all()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		menus.open("briefing")
	if ui_flow:
		var ap: Node = _new_autopilot(ap_path)
		if ap == null:
			return
		ap.name = "Autopilot"
		add_child(ap)
		ap.run(self)


## A validation run whose harness does not load must end, with the INCOMPLETE
## exit code, instead of leaving an input-less game window open for ever.
func _new_autopilot(path: String) -> Node:
	var script: GDScript = load(path)
	if script == null or not script.can_instantiate():
		push_error("Validation harness failed to load (%s); ending with exit code 3 (INCOMPLETE)." % path)
		get_tree().quit(3)
		return null
	return script.new()


func _setup_env() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.2, 0.24, 0.3)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.45
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_strength = 0.9
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.2
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 0.8)
	env.set_glow_level(3, 0.5)
	env.set_glow_level(4, 0.3)
	env.volumetric_fog_density = 0.022
	env.volumetric_fog_albedo = Color(0.76, 0.78, 0.82)
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_detail_spread = 1.6
	env.volumetric_fog_gi_inject = 0.5
	env.volumetric_fog_ambient_inject = 0.15
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.fog_light_color = Color(0.12, 0.12, 0.13)
	env.fog_density = 0.012
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.15
	env.sdfgi_energy = 0.9
	env.sdfgi_bounce_feedback = 0.4
	env.ssr_fade_in = 0.1
	env.ssr_depth_tolerance = 0.3
	env.ssil_intensity = 0.8
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 0.95
	we.environment = env
	add_child(we)
	var cam_attr := CameraAttributesPractical.new()
	# Gentle eye adaptation between dark corridors and bright halls.
	cam_attr.auto_exposure_enabled = true
	cam_attr.auto_exposure_scale = 0.35
	cam_attr.auto_exposure_speed = 0.6
	cam_attr.auto_exposure_min_sensitivity = 160.0
	cam_attr.auto_exposure_max_sensitivity = 520.0
	we.camera_attributes = cam_attr
	Settings.register(env, get_viewport())


func _on_deploy() -> void:
	Game.begin_mission()
	mission.begin()


func _process(delta: float) -> void:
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
			menus.open("complete" if Game.state == Game.State.COMPLETE else "failed")
