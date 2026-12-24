extends MissionScript
## SILENT OUTBREAK, first mission: NIGHT SHIFT. The Substation 9-B of DEADBAND
## on a night without robots: the night shift is infected, and it hears.
##
## The player is Harald, a Norwegian research coordinator and former soldier, sent
## to find out why more than thirty researchers have not answered for three days
## while the relay goes on forwarding. The logs answer it: every call that came in
## woke the infected, so the last who were well took the station off the air.
##
##   POWER  wake in the locked security office with a knife, a pistol and six
##          rounds; close both main breakers in the switchgear hall
##   CALL   call Freight Lift 2 from the dock: the loudest thing of the night
##   HOLD   stay alive until it is down
##   BOARD  board it
##
## Somewhere on the way lies a suppressor, in one of the places marked
## "night/suppressor/<n>" (drawn anew for each run, kept by checkpoints; the
## log in the office says where). Until it is found the knife is the only
## quiet way to kill: a shot brings everyone in the room and the rooms next to
## it (Horde).
##
## In the dock stands a locker with a support gun, for the wait and for whoever
## comes to it. Its code hangs by breaker A. The gun goes up in the lift too.
##
## The level is not changed. Its places for this mission are a scene of their
## own (OVERLAY); what belongs to the robots is taken out or switched off in
## setup(), at run time.

const ID := "silent_outbreak_night_shift"
const POWER := "power"
const CALL := "call"
const HOLD := "hold"
const BOARD := "board"
const DONE := "done"

const OVERLAY := preload("res://scenes/levels/substation_9b/night_shift_overlay.tscn")
const Horde := preload("res://scripts/outbreak/horde.gd")
const Grade := preload("res://scripts/outbreak/night_grade.gdshader")
const LockerKit := preload("res://scripts/outbreak/locker_kit.gd")
const BottleKit := preload("res://scripts/outbreak/bottle_kit.gd")
const SuppressorPickup := preload("res://scripts/outbreak/suppressor_pickup.gd")
## Between the office and the corridor: opens with main power.
const OFFICE_DOOR := "D2"
## Rooms that open into each other without a door.
const PASSAGES := [["hall", "passage"], ["passage", "dock"], ["hall", "dock"],
	["dock", "crawl"], ["crawl", "pump"], ["servers", "antechamber"]]
## Lit from the start (on the battery supply), and dark for good.
const LIT_ON_BATTERY := ["office", "corridor", "dock"]
const DARK_FOR_GOOD := ["tunnel", "crawl"]
## Rounds in the pistol cases of the level, in the level's order.
const CACHE_ROUNDS := [0, 6, 6]

var ex: ExpansionState
var horde: Horde
var _posts: Array = []        # [id, asleep]
var _motor: AudioStreamPlayer3D
var _lift_t := -1.0
var _lift_calls := 0
var _obj_t := 0.0
var _tired := false


func setup() -> void:
	ex = level.expansion
	_add_overlay()
	level.player_start = level.marker("night/start")
	_retire_robots()
	level.door(OFFICE_DOOR).set_locked(true, "MAGNETIC LOCK - NO MAIN POWER")
	level.nav_block_door(OFFICE_DOOR)
	if int(flags.suppressor_at) < 0:
		flags.suppressor_at = randi() % level.marker_series("night/suppressor").size()
	_write_logs()
	for id in level.marker_series("beacon"):
		var t := level.marker(id)
		var info := level.marker_info(id)
		var omni: bool = info.get("omni", false)
		var facing := Vector3.ZERO if omni else (-t.basis.z).snapped(Vector3.ONE * 0.000001)
		ex.emergency(t.origin, facing, omni, float(info.get("mount", 0.0)))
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


## This mission's places join the level's own.
func _add_overlay() -> void:
	var o := OVERLAY.instantiate()
	level.add_child(o)
	for n in o.find_children("*", "Marker3D", true, false):
		if n is SpawnPoint:
			level.spawn_points[n.id] = n.point()
			_posts.append([n.id, n.group == "sleeper"])
		elif n is LevelMarker:
			level.markers[n.id] = n.global_transform
			if not n.data.is_empty():
				level.marker_data[n.id] = n.data


## Everything of DEADBAND's that this mission has no use for.
func _retire_robots() -> void:
	var parked := level.find_child("teslabot", true, false)
	if parked:
		parked.free()               # the unit on display in its charge bay
	_close_wing()
	var case := level.find_child("ArmoryCase", true, false)
	if case:
		case.enabled = false
	for i in ex.caches.size():
		var c = ex.caches[i]
		var rounds: int = CACHE_ROUNDS[i] if i < CACHE_ROUNDS.size() else 0
		c.rifle = 0
		c.rifle_max = 0
		c.pistol = int(round(rounds * float(Difficulty.cur().cache)))
		c.pistol_max = c.pistol
		c.refresh()


## The control wing stands open here, and its console has nothing to say.
func _close_wing() -> void:
	level.console.powered = false
	level.console.unpowered_text = "RELAY CONSOLE - FORWARDING, NO OPERATOR"
	ex.lockdown_panel.active = false
	ex.set_lockdown_released()


func _write_logs() -> void:
	var hint: String = level.marker_info("night/suppressor/%d" % int(flags.suppressor_at)).get("hint", "")
	var logs := {
		"SEC LOG": ["SEC-2, DAY 2: They do not see well. They HEAR. One shot and the next room came too.",
			"Reyes had the suppressor for the P-12. Last seen " + hint + ".",
			"The phone rang again today. I counted nine at the door. We have taken it off the hook."],
		"SHIFT LOG 2207": ["DAY 1, 22:07 - Four down with fever since the ventilation fault.",
			"23:30 - They got up again. They do not answer.",
			"DAY 2 - Freight Lift 2 needs main power. It is not a quiet machine. Leave it."],
		"RELAY 9": ["RELAY 9: NOMINAL. Traffic forwarded, last 72 h: 100 %.", "Calls TO this station: 41. Answered: 0.", "Maintenance units withdrawn for service, 14 days ago."],
		"PUMP LOG": ["PUMP 2-B, DAY 2: They lie down when it is quiet. They look dead. Check twice.",
			"The steam valve blinds them as well as it blinds us.", "They go to a sound, not to a face. An empty bottle down the hall bought me the door.", "Walk. Do not run."],
		"GRID LOG": ["TODAY: Both main breakers opened, BY HAND, two minutes after the lift came down. The relay has its own supply.",
			"Breaker A by the south wall, the code for the weapons locker in the dock beside it. B up on the east gallery.", "With the lights back on they will see you further off."],
	}
	for n in level.find_children("Terminal*", "StaticBody3D", true, false):
		if "lines" in n and logs.has(n.title):
			var text: Array[String] = []
			text.assign(logs[n.title])
			n.lines = text


# ------------------------------------------------------------------ population
func on_spawn() -> void:
	horde = Horde.new()
	horde.name = "Horde"
	add_child(horde)
	horde.setup(runner.director, PASSAGES)
	horde.gore.dress(_posts.map(func(p): return [level.spawn_point(p[0]).pos, p[1]]))
	var known := {}
	if runner.restoring:
		for e in flags.population:
			known[e.id] = e
	var back: Vector3 = Game.checkpoint.respawn.origin if runner.restoring else Vector3.ZERO
	for i in _posts.size():
		var id: String = _posts[i][0]
		var at := level.spawn_point(id)
		var pos: Vector3 = at.pos
		var asleep: bool = _posts[i][1]
		if runner.restoring:
			if not known.has(id):
				continue                    # it was dead
			asleep = known[id].asleep
			# Nobody waits on top of the respawn point: of the place it was in
			# and the place it started from, the one further away.
			var was: Vector3 = known[id].pos
			if was.distance_to(back) > 12.0 or was.distance_to(back) > pos.distance_to(back):
				pos = was
		var b := horde.add(id, pos, at.face, asleep, i % 4, runner.main)
		if runner.restoring:
			b.grace(3.0)                    # a moment to look round after the restart
	var gun := _pistol()
	if not runner.restoring:
		# In the story: what was left on the surface, but never less than six.
		var from: Dictionary = Game.carry if Game.carry.get("to", "") == ID else {}
		var rounds := maxi(int(runner.def.tunable("start_rounds", 6.0)), int(from.get("rounds", 0)))
		gun.ammo = mini(rounds, int(gun.stats.mag))
		gun.reserve = rounds - gun.ammo
		if from.has("bottles"):
			Game.player.bottles = int(from.bottles)
	if flags.suppressor:
		gun.fit_extra("muzzle", "suppressor")
	else:
		var s := SuppressorPickup.new()
		s.taken.connect(func(): runner.fire("suppressor"))
		level.add_child(s)
		s.global_transform = level.marker("night/suppressor/%d" % int(flags.suppressor_at))
	LockerKit.give_back(flags)
	level.station("locker").belts = int(runner.def.tunable("locker_belts", 50.0))
	level.station("locker").rounds = int(runner.def.tunable("locker_rounds", 12.0))
	LockerKit.install(runner, "in the dock, by the freight lift")
	BottleKit.install(runner, "night/bottle")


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
		"breaker_0", "breaker_1":
			_close_breaker(int(id.right(1)))
		"lift_called":
			_call_lift()


func on_progress(stage: String) -> void:
	if stage == POWER:
		refresh_objective()


func on_stage_entered(stage: String) -> void:
	match stage:
		POWER:
			Game.stats["takedowns"] = 0
			refresh_objective()
			Game.say("Thirty people. No bodies in here, no answer. The office door is dead. The other one is not.", 5.0)
			runner.queue(6.0, func():
				Game.say("They came when I called out. So: the knife, from behind. A shot brings this room and every room next to it.", 5.5), "hint_noise")
			runner.queue(12.5, func():
				Game.say("Somebody kept a log on the desk. I should read it.", 4.0), "hint_log")
		CALL:
			_power_on()
			ex.lift_panel.active = true
		HOLD:
			_lift_t = runner.def.tunable("lift_time", 40.0)
		BOARD:
			_lift_down()
		DONE:
			Sfx.play("ui_hack_done", 0.0)
			_hand_over()


## What goes up in the lift with the player, for the mission that follows.
func _hand_over() -> void:
	StoryMemory.remember(runner, horde)
	var gun := _pistol()
	Game.carry = {"to": "silent_outbreak_surface", "ammo": gun.ammo, "reserve": gun.reserve,
		"suppressor": flags.suppressor, "health": Game.player.health, "bottles": Game.player.bottles}
	for w in Game.player.weapons:
		if w.id == "support_gun":
			Game.carry["support_gun"] = [w.ammo, w.reserve]


func on_stage_resumed(stage: String) -> void:
	if stage == CALL:
		ex.lift_panel.active = true
	elif stage == HOLD:
		# Saved while the lift was on its way: it starts down again.
		_lift_t = runner.def.tunable("lift_time", 40.0)
		_lift_calls = 2
		_run_motor()


func refresh_objective(quiet := false) -> void:
	if runner.stage != POWER or Game.player == null:
		return
	var at: Vector3 = Game.player.global_position
	var mark := level.extraction_pos
	var best := INF
	for b in ex.breakers:
		var d: float = b.global_position.distance_to(at)
		if not b.thrown and d < best:
			best = d
			mark = b.global_position
	var text := "RESTORE MAIN POWER %d/2: SWITCHGEAR HALL" % int(flags.power)
	if not flags.suppressor:
		text += "   |   OPTIONAL: FIND THE SUPPRESSOR"
	Game.set_objective(text, mark, quiet)


func _take_suppressor() -> void:
	flags.suppressor = true
	var gun := _pistol()
	gun.fit_extra("muzzle", "suppressor")
	gun.reserve += int(runner.def.tunable("suppressor_rounds", 6.0))
	gun.ammo_changed.emit()
	Sfx.play("suppressor_fit", -3.0, 0.0)
	Game.say("Suppressor fitted. A shot is now heard a few metres off, not a room away.", 5.0)
	refresh_objective(true)


func _close_breaker(i: int) -> void:
	var b = ex.breakers[i]
	b.throw_now()
	flags.power = int(flags.power) + 1
	Sfx.play_3d("breaker_close" if ResourceLoader.exists("res://assets/audio/breaker_close.wav") else "door_breach", b.global_position + Vector3.UP * 1.3, 0.0, 0.0, 9.0)
	Game.emit_noise(b.global_position, 18.0, Game.player)      # heard, but not across the wall
	if int(flags.power) == 1:
		Game.say("One breaker closed. The other one, and there is power for the lift.", 4.0)


func _power_on() -> void:
	level.door(OFFICE_DOOR).set_locked(false)
	level.nav_unblock_door(OFFICE_DOOR)
	level.rebake()
	_lighting()
	Sfx.play("breaker_hum_rise" if ResourceLoader.exists("res://assets/audio/breaker_hum_rise.wav") else "ui_hack_done", -6.0, 0.0)
	Game.say("Main power is back. You can see them now. They can see you.", 5.0)
	if not flags.support_gun:
		runner.queue(6.0, func():
			Game.say("There is a locker with heavy weapons in the dock. Its code hangs by breaker A.", 5.0), "hint_locker")


func _call_lift() -> void:
	flags.lift = true
	ex.lift_panel.active = false
	_lift_calls = 1
	Sfx.play_3d("lift_call" if ResourceLoader.exists("res://assets/audio/lift_call.wav") else "ui_hack_done", ex.lift_panel.global_position + Vector3.UP, 0.0, 0.0, 6.0)
	_run_motor()
	Game.say("The lift is coming down. Everything near the dock heard it.", 4.0)
	Game.emit_noise(level.extraction_pos, 40.0, Game.player)


func _run_motor() -> void:
	if _motor or not ResourceLoader.exists("res://assets/audio/lift_motor_loop.wav"):
		return
	var h := Node3D.new()
	level.add_child(h)
	h.global_position = runner.place("marker:lift/motor")
	_motor = Sfx.level_loop("lift_motor_loop", h, -4.0, 10.0)


func _lift_down() -> void:
	if _motor:
		_motor.get_parent().queue_free()
		_motor = null
	Sfx.play_3d("lift_arrive" if ResourceLoader.exists("res://assets/audio/lift_arrive.wav") else "door_open", runner.place("marker:lift/arrive"), 4.0, 0.0, 12.0)
	Game.say("The lift is down. Get on.", 3.0)


func process_always(_delta: float) -> void:
	if int(flags.power) >= 2:
		return
	var t := Time.get_ticks_msec() / 1000.0
	for k in ex.emergency_lights.size():
		(ex.emergency_lights[k][0] as Light3D).light_energy = 1.0 + 0.6 * sin(t * 1.6 + k * 0.9)


func process_active(delta: float) -> void:
	_obj_t -= delta
	if _obj_t <= 0.0:
		_obj_t = 1.0
		refresh_objective(true)
	if runner.stage == HOLD and _lift_t > 0.0:
		var shown := ceili(_lift_t)
		_lift_t -= delta
		if ceili(_lift_t) != shown:
			Game.set_objective("STAY ALIVE - LIFT ARRIVING 0:%02d" % maxi(0, ceili(_lift_t)), level.extraction_pos, true)
		if _lift_calls == 1 and _lift_t < runner.def.tunable("lift_time", 40.0) * 0.5:
			_lift_calls = 2                # half way: the brakes
			Game.emit_noise(level.extraction_pos, 40.0, Game.player)
		if _lift_t <= 0.0:
			runner.fire("lift_arrived")
	if runner.stage == BOARD and level.beacon:
		level.beacon.light_energy = 3.0 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 160.0))


# ------------------------------------------------------------------ light
## Which rooms are lit, the red beacons and the fill light, as the state of the
## breakers says. A room whose wall breaker the player cut stays dark.
func _lighting() -> void:
	var power := int(flags.power) >= 2
	var cut: Array = runner._cut_rooms()
	for r in Game.rooms:
		Game.set_room_lit(r, not (r in cut) and not (r in DARK_FOR_GOOD) and (power or r in LIT_ON_BATTERY))
	for e in ex.emergency_lights:
		var l: Light3D = e[0]
		l.visible = not power
		l.light_energy = 0.0 if power else 1.0
		(e[1] as MeshInstance3D).material_override = MatLib.flat(Color(0.35, 0.05, 0.03), 0.0, 0.4) if power else MatLib.flat(Color(1.0, 0.2, 0.1), 0.0, 0.4, Color(1.0, 0.1, 0.04), 3.0)
	if runner.main.env:
		# The environment is this run's own copy (game_root), so DEADBAND keeps its look.
		var e: Environment = runner.main.env
		e.ambient_light_energy = 0.34 if power else 0.17
		e.ambient_light_color = Color(0.19, 0.24, 0.28) if power else Color(0.14, 0.21, 0.30)
		e.volumetric_fog_density = 0.027 if power else 0.036
		e.volumetric_fog_albedo = Color(0.70, 0.76, 0.76) if power else Color(0.62, 0.72, 0.82)
		e.adjustment_saturation = 0.84 if power else 0.78
		e.adjustment_contrast = 1.10
	if power:
		_tired_lights()
	# The probes hold the light they were captured in: capture them again,
	# one after another.
	var i := 0
	for rp in level.find_children("*", "ReflectionProbe", true, false):
		i += 1
		runner.queue(0.12 * i, func():
			if is_instance_valid(rp):
				rp.position.y += 0.002 if int(rp.position.y * 1000.0) % 2 == 0 else -0.002, "probe")


## The mains are back, but not every lamp takes it well: some of them flicker.
func _tired_lights() -> void:
	if _tired:
		return
	_tired = true
	var known: Array = runner.main._flicker.map(func(f): return f[0])
	var n := 0
	for r in Game.rooms:
		for l in Game.rooms[r].lights:
			if is_instance_valid(l) and l is Light3D and not l in known and not l.has_meta("flicker"):      # the lit glass of a lamp is in the list as well
				n += 1
				if n % 6 == 0:
					runner.main._flicker.append([l, l.light_energy, 0.0])


func on_restore_world(_cp: Dictionary) -> void:
	_write_logs()                          # the place drawn in the saved run
	if int(flags.power) >= 2:
		level.nav_unblock_door(OFFICE_DOOR)
	_lighting()
