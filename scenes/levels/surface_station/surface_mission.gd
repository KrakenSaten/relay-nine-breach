extends MissionScript
## SILENT OUTBREAK, second mission: SURFACE. Freight Lift 2 has stopped at the
## surface station, on a cliff over the frozen sea. The night shift got there
## first.
##
##   POWER     close the station breaker in the radio room
##   SIGNAL    start the transmitter by the windows of the observation gallery
##   HOLD      the dish turns, and everyone in the station hears it; it freezes fast
##   ROOF      free the dish by hand, up on the roof
##   QUARTERS  the signal is out; the yard key is in the bunk room, behind the mess
##   YARD      through the storm door to the snowcat, and start it
##   WARM      its engine needs most of a minute, and is not quiet
##   LEAVE     get in and drive
##
## The rules are those of NIGHT SHIFT (Horde). New here is the wind: in the
## gallery, where a pane is gone, it covers part of every quiet sound, and more
## of it out of doors. Rooms behind a locked door take no part until it opens.
##
## After NIGHT SHIFT the player arrives with what was left (Game.carry).
## Started from the menu, the pistol holds a few rounds and a suppressor lies in
## the arrival hall.

const ID := "silent_outbreak_surface"
const POWER := "power"
const SIGNAL := "signal"
const HOLD := "hold"
const ROOF := "roof"
const QUARTERS := "quarters"
const YARD := "yard"
const WARM := "warm"
const LEAVE := "leave"
const DONE := "done"

const Horde := preload("res://scripts/outbreak/horde.gd")
const Grade := preload("res://scripts/outbreak/night_grade.gdshader")
const BottleKit := preload("res://scripts/outbreak/bottle_kit.gd")
const SuppressorPickup := preload("res://scripts/outbreak/suppressor_pickup.gd")
const KeyPickup := preload("res://scripts/outbreak/key_pickup.gd")
const LockerKit := preload("res://scripts/outbreak/locker_kit.gd")
const LAMP_ON := preload("res://scenes/levels/surface_station/materials/window_lit.tres")
## The doors the mission opens, and the rooms that lie behind each.
const LOCKS := {"S5": ["roof"], "S6": ["mess", "bunk"], "S7": ["yard"]}
## Rooms that open into each other without a door.
const PASSAGES := [["link", "gallery"]]
## Lit before the breaker is closed.
const LIT_ON_BATTERY := ["arrival"]
## How far the player can see: the mountains and the sky are drawn.
const FAR := 4000.0

var horde: Horde
var _motor: AudioStreamPlayer3D
var _left := -1.0
var _half := false
var _engine: AudioStreamPlayer3D
var _rev_t := 0.0
var _dish := {}          # part of the dish -> how it stands in the scene


func setup() -> void:
	StoryMemory.restore_level(runner)
	for d in LOCKS:
		level.nav_block_door(d)
	for p in level.find_children("dish_*", "MeshInstance3D", true, false):
		if p.visible:
			_dish[p] = p.basis
	_lighting()
	_film()


## Vignette and grain, between the picture and the HUD.
func _film() -> void:
	var c := CanvasLayer.new()
	c.layer = 1
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = Grade
	r.material = m
	c.add_child(r)
	add_child(c)


# ------------------------------------------------------------------ population
func on_spawn() -> void:
	Game.player.camera.far = FAR
	horde = Horde.new()
	horde.name = "Horde"
	add_child(horde)
	horde.setup(runner.director, PASSAGES)
	Horde.Infected.set_cold(1.0)
	horde.masking = {"gallery": runner.def.tunable("wind", 0.7), "roof": runner.def.tunable("wind_outside", 0.5), "yard": runner.def.tunable("wind_outside", 0.5)}
	for d in LOCKS:
		if not (d in flags.opened):
			horde.sealed.append_array(LOCKS[d])
	var posts := _posts()
	horde.gore.dress(posts.map(func(p): return [p.global_position, p.group == "sleeper"]))
	var known := {}
	if runner.restoring:
		for e in flags.population:
			known[e.id] = e
	var back: Vector3 = Game.checkpoint.respawn.origin if runner.restoring else Vector3.ZERO
	# In the story: who was met here before, on the way down.
	var bodies := StoryMemory.lay_bodies(runner, horde, runner.main)
	var before := StoryMemory.living(runner)
	for i in posts.size():
		var post: SpawnPoint = posts[i]
		if post.id in bodies:
			continue
		var pos := post.global_position
		var asleep := post.group == "sleeper"
		var look := i % 4
		if before.has(post.id):
			look = before[post.id].look
			asleep = false
			if before[post.id].pos.distance_to(level.player_start.origin) > 10.0:
				pos = before[post.id].pos
		if runner.restoring:
			if not known.has(post.id):
				continue                    # it was dead
			asleep = known[post.id].asleep
			# Of the place it was in and the place it started from, the one
			# further from the respawn point, unless it was well away.
			var was: Vector3 = known[post.id].pos
			if was.distance_to(back) > 12.0 or was.distance_to(back) > pos.distance_to(back):
				pos = was
		var b := horde.add(post.id, pos, post.facing, asleep, look, runner.main)
		if runner.restoring:
			b.grace(3.0)
	_equip()


## The infected posts of the level, in scene order.
func _posts() -> Array:
	return level.find_children("*", "Marker3D", true, false).filter(func(n): return n is SpawnPoint and n.id != "")


func _equip() -> void:
	var gun := _pistol()
	if not runner.restoring:
		var from: Dictionary = Game.carry if Game.carry.get("to", "") == ID else {}
		if from.is_empty():
			gun.ammo = int(runner.def.tunable("start_rounds", 6.0))
			gun.reserve = 0
		else:
			gun.ammo = int(from.ammo)
			gun.reserve = int(from.reserve)
			flags.suppressor = bool(from.suppressor)
			_carry_up(from)
			Game.player.bottles = int(from.get("bottles", 0))
			Game.player.health = maxf(float(from.health), runner.def.tunable("least_health", 40.0))
	if flags.suppressor:
		gun.fit_extra("muzzle", "suppressor")
	else:
		var s := SuppressorPickup.new()
		s.taken.connect(func(): runner.fire("suppressor"))
		level.add_child(s)
		s.global_transform = level.marker("suppressor")
	LockerKit.give_back(flags)               # what was found; its rounds come with the checkpoint
	if not flags.key:
		var k := KeyPickup.new()
		k.taken.connect(func(): runner.fire("key"))
		level.add_child(k)
		k.global_transform = level.marker("key")
	gun.ammo_changed.emit()
	LockerKit.install(runner, "in the arrival hall")
	BottleKit.install(runner, "bottle")


## The guns from below, with the rounds they have left: id -> [ammo, reserve]. In
## the order LockerKit.give_back() hands them out again after a restart.
func _carry_up(from: Dictionary) -> void:
	for id in LockerKit.GUNS:
		if from.has(id):
			flags[id] = true
			var gun: Weapon = Game.player.give(id)
			gun.ammo = int(from[id][0])
			gun.reserve = int(from[id][1])


func on_save() -> void:
	flags.population = horde.save()


func _pistol() -> Weapon:
	for w in Game.player.weapons:
		if w.id == "pistol":
			return w
	return null


# ------------------------------------------------------------------ flow
func on_trigger(id: String) -> void:
	match id:
		"suppressor":
			_take_suppressor()
		"breaker":
			_close_breaker()
		"signal_started":
			_turn_dish()
		"dish_freed":
			_free_dish()
		"key":
			flags.key = true
			Sfx.play("suppressor_fit", -8.0, 0.0)
		"engine":
			_start_engine()


func on_stage_entered(stage: String) -> void:
	match stage:
		POWER:
			Game.stats["takedowns"] = 0
			Game.say("The lights were on when I came through here. Somebody has put them out." if Game.story == null else "Dark up here too. The relay took the lights with it.", 5.0)
			runner.queue(6.0, func():
				Game.say("There is an emergency transmitter in the gallery. It needs the station breaker." if Game.story == null else "Nothing holds the channel now. The transmitter only needs current: the breaker in the radio room.", 5.0), "hint_power")
		ROOF:
			_dish_frozen()
		QUARTERS:
			_open("S6")
			Game.say("Now they know. But nothing flies in this. There is a snowcat in the yard.", 5.0)
			runner.queue(6.0, func():
				Game.say("The quarters have come unsealed. The yard key is in the bunk room, behind the mess." if Game.story == null else "The quarters again. The driver had the yard key, and the driver never left the bunk room.", 5.0), "hint_quarters")
		YARD:
			_open("S7")
			Game.say("The key turns the storm lock too: arrival hall, west side.", 4.5)
		LEAVE:
			Game.say("She is warm. Get in.", 3.0)
		DONE:
			Sfx.play("ui_hack_done", 0.0)
	_stations(stage)


func on_stage_resumed(stage: String) -> void:
	_stations(stage, true)


## What can be used in a stage, and the clock of the two that are waited out.
## Saved while waiting: the wait starts again.
func _stations(stage: String, resumed := false) -> void:
	_transmitter().active = stage == SIGNAL
	level.station("crank").active = stage == ROOF
	var cat := level.station("snowcat")
	cat.active = stage in [YARD, LEAVE]
	if stage == LEAVE:
		cat.reset_done()
		cat.prompt = "[HOLD F] DRIVE"
		cat.hold_time = 1.2
	match stage:
		HOLD:
			_left = _wait(HOLD)
			_half = false
		WARM:
			_left = _wait(WARM)
			_rev_t = 0.0
	if stage == LEAVE or (stage == WARM and resumed):
		_engine_on()
	elif stage == WARM:
		runner.queue(3.4, _engine_on, "engine_on")          # when the starter has done its work


func _wait(stage: String) -> float:
	return runner.def.tunable("signal_time", 30.0) if stage == HOLD else runner.def.tunable("warm_time", 45.0)


## Unlock a door of LOCKS: for the player, for the navigation and for sound.
func _open(id: String) -> void:
	if id in flags.opened:
		return
	flags.opened.append(id)
	level.door(id).set_locked(false)
	level.nav_unblock_door(id)
	level.rebake()
	for r in LOCKS[id]:
		horde.sealed.erase(r)
	Sfx.play_3d("breaker_close", level.door(id).global_position + Vector3.UP, -4.0, 0.0, 6.0)


func _transmitter() -> Node:
	return level.station("transmitter")


func _take_suppressor() -> void:
	flags.suppressor = true
	var gun := _pistol()
	gun.fit_extra("muzzle", "suppressor")
	gun.ammo_changed.emit()
	Sfx.play("suppressor_fit", -3.0, 0.0)
	Game.say("Suppressor fitted. A shot is now heard a few metres off, not a room away.", 5.0)


func _close_breaker() -> void:
	flags.power = true
	var b = level.station("generator")
	b.throw_now()
	Sfx.play_3d("breaker_close", b.global_position + Vector3.UP * 1.3, 0.0, 0.0, 9.0)
	Sfx.play("breaker_hum_rise", -6.0, 0.0)
	Game.emit_noise(b.global_position, 18.0, Game.player)
	_lighting()
	Game.say("The station has power. The gallery is lit now, and so are you.", 5.0)


## The loudest thing on the surface: heard in the gallery and, through the
## roof, in the radio room, so by everyone in the station.
func _turn_dish() -> void:
	flags.signal = true
	Sfx.play_3d("lift_call", _transmitter().global_position + Vector3.UP, 0.0, 0.0, 6.0)
	_motor = _loop("lift_motor_loop", level.marker("mast").origin, 0.0, 14.0)
	_turn(0.7, _wait(HOLD))
	Game.say("The dish is turning. Everyone heard that.", 4.0)
	_uproar()


## Turn the dish to `angle` from how it stands in the scene, in `secs`.
func _turn(angle: float, secs: float) -> void:
	for p in _dish:
		var base: Basis = _dish[p]
		if secs <= 0.0:
			p.basis = base.rotated(Vector3.UP, angle)
		else:
			var from := 0.7 if angle > 0.7 else 0.0
			var tw: Tween = p.create_tween()
			tw.tween_method(func(a: float): p.basis = base.rotated(Vector3.UP, a), from, angle, secs)


func _loop(sound: String, at: Vector3, db: float, unit: float) -> AudioStreamPlayer3D:
	var h := Node3D.new()
	level.add_child(h)
	h.global_position = at
	return Sfx.level_loop(sound, h, db, unit)


func _uproar() -> void:
	for id in ["transmitter", "generator"]:
		Game.emit_noise((level.station(id) as Node3D).global_position, 40.0, Game.player)


func _dish_frozen() -> void:
	if _motor:
		_motor.get_parent().queue_free()
		_motor = null
	Sfx.play_3d("dish_jam", level.marker("mast").origin, 2.0, 0.0, 16.0)
	_open("S5")
	Game.say("It has stopped. The gear is frozen, somebody has to free it by hand.", 5.0)
	runner.queue(6.0, func():
		Game.say("The roof stair is open, at the east end of the gallery.", 4.5), "hint_roof")


## By hand, and with a crack that carries over the whole roof.
func _free_dish() -> void:
	flags.sent = true
	var at := level.marker("mast").origin
	Sfx.play_3d("dish_jam", at, 2.0, 0.0, 16.0, 1.25)
	_turn(2.3, 9.0)
	Game.emit_noise((level.station("crank") as Node3D).global_position, 40.0, Game.player)


# ------------------------------------------------------------------ the snowcat
func _start_engine() -> void:
	Sfx.play_3d("snowcat_start", level.station("snowcat").global_position + Vector3.UP, 0.0, 0.0, 10.0)
	Game.say("The engine is cold. Keep them off it until it runs.", 4.0)


## Engine and lamps; also after a restart from a checkpoint.
func _engine_on() -> void:
	if _engine:
		return
	_engine = _loop("snowcat_loop", level.station("snowcat").global_position + Vector3.UP, -2.0, 9.0)
	for l in level.find_children("HeadLight*", "SpotLight3D", true, false):
		l.visible = true
	for m in level.find_children("cat_lamps", "MeshInstance3D", true, false):
		m.material_override = LAMP_ON


func process_active(delta: float) -> void:
	if not (runner.stage in [HOLD, WARM]) or _left <= 0.0:
		return
	var hold: bool = runner.stage == HOLD
	var at: Vector3 = (_transmitter() if hold else level.station("snowcat")).global_position + Vector3.UP
	var shown := ceili(_left)
	_left -= delta
	if ceili(_left) != shown:
		Game.set_objective(("STAY ALIVE - THE DISH TURNS: 0:%02d" if hold else "STAY ALIVE - THE ENGINE WARMS UP: 0:%02d") % maxi(0, ceili(_left)), at, true)
	if hold:
		if not _half and _left < _wait(HOLD) * 0.5:
			_half = true
			_uproar()
	else:
		_rev_t -= delta
		if _rev_t <= 0.0:                 # it revs up now and then: heard in the yard and the hall
			_rev_t = 12.0
			Game.emit_noise(at, 40.0, Game.player)
	if _left <= 0.0:
		runner.fire("dish_stopped" if hold else "engine_warm")


# ------------------------------------------------------------------ light
## Which rooms are lit, and the air. The night outside is part of the level;
## this is the fill light and the fog of this run's own environment.
func _lighting() -> void:
	var power: bool = flags.power
	var cut: Array = runner._cut_rooms()
	for r in Game.rooms:
		Game.set_room_lit(r, not (r in cut) and (power or r in LIT_ON_BATTERY))
	if runner.main.env:
		air(runner.main.env, power)


## The fill light and the fog of the surface, with the station lit or dark.
static func air(e: Environment, power: bool) -> void:
	e.background_color = Color(0.13, 0.21, 0.24)          # only where the sky sphere is not drawn
	e.background_mode = Environment.BG_COLOR
	e.ambient_light_energy = 0.30 if power else 0.20
	e.ambient_light_color = Color(0.17, 0.25, 0.30) if power else Color(0.12, 0.23, 0.28)
	e.volumetric_fog_density = 0.012                      # thin: the view has to carry
	e.volumetric_fog_albedo = Color(0.68, 0.78, 0.84)
	e.adjustment_saturation = 0.92
	e.adjustment_contrast = 1.08


func on_restore_world(_cp: Dictionary) -> void:
	for d in flags.opened:
		level.nav_unblock_door(d)
	if flags.sent:
		_turn(2.3, 0.0)
	elif flags.signal:
		_turn(0.7, 0.0)
	_lighting()
