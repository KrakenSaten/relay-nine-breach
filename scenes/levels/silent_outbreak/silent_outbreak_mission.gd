extends MissionScript
## SILENT OUTBREAK, the Six-Room Slice: what only this mission does. The
## stages, the roster and the checkpoints are data
## (silent_outbreak_mission.tres); the places, bodies and pickups are the
## overlay's (silent_outbreak_overlay.gd).
##
##   AWAKEN   the security office is sealed by the lockdown; something
##            batters the door to the corridor. A knife and a flashlight,
##            nothing else. Get out through the pump station, past the
##            first of them, feeding.
##   SEARCH   find what happened to the response team: their last stand on
##            the pump-station gallery, and the duty pistol with what was
##            left in it.
##   KEY      the lift key, in Service Corridor C, where the batterer and
##            its group are. Through the tunnel (the medic's bag: the
##            suppressor), or the long way through the crawlway and the
##            dock (a box of rounds).
##   CALL     call Freight Lift 2. The loudest thing anyone does tonight.
##   LIFT     survive until it arrives: hide in the crawlway, or hold.
##   BOARD    get on.
##
## The facility is dark: no room has power, amber emergency beacons only.
## Sound is the currency (OutbreakAcoustics).

const SEALED := {"D2": "LOCKDOWN - OPENED FROM CONTROL ONLY", "D3": "SEALED", "D7": "SEALED", "D5": "SEALED", "D6": "SEALED", "D11": "SEALED"}
## Openings without a hinged door, for the sound graph.
const PASSAGES := [
	{"a": "pump", "b": "crawl", "pos": Vector3(-10.0, 0.6, -3.0), "kind": "duct"},
	{"a": "crawl", "b": "dock", "pos": Vector3(0.0, 0.6, 2.0), "kind": "duct"},
	{"a": "passage", "b": "dock", "pos": Vector3(13.25, 0.9, 0.0), "kind": "open"},
	{"a": "passage", "b": "hall", "pos": Vector3(13.25, 0.9, -2.0), "kind": "open"},
	{"a": "antechamber", "b": "core", "kind": "open"},
]
## Rooms whose machinery or water masks a little.
const FLOORS := {"pump": 0.15, "dock": 0.05}

var acoustics: OutbreakAcoustics
var ex: ExpansionState
var _lift_t := -1.0
var _lift_noise_t := 0.0
var _distant_t := 25.0
var _motor: AudioStreamPlayer3D
var _alarm: AudioStreamPlayer3D
var _alarm_light: OmniLight3D
var _work_light: SpotLight3D
var _env_set := false


func setup() -> void:
	ex = level.expansion
	acoustics = OutbreakAcoustics.new()
	acoustics.name = "Acoustics"
	add_child(acoustics)
	acoustics.setup(level, PASSAGES, FLOORS)
	# No power anywhere: emergency beacons only (the overlay's).
	for r in Game.rooms:
		Game.set_room_lit(r, false)
	for b in runner._room_breakers():
		b.restore_dead()
	for id in SEALED:
		var d: Door = level.door(id)
		if d:
			d.set_locked(true, SEALED[id])
			level.nav_block_door(id)
	# Operation DEADBAND's own equipment is not part of this night.
	for n in level.find_children("*", "StaticBody3D", true, false):
		var sp: String = n.scene_file_path
		if sp.ends_with("ammo_cache.tscn") or sp.ends_with("armory_case.tscn"):
			(n as Node3D).visible = false
			(n as CollisionObject3D).collision_layer = 0
	if ex.lockdown_panel:
		ex.lockdown_panel.blocked = true
		ex.lockdown_panel.locked_text = "LOCKDOWN PANEL - NO RESPONSE FROM CONTROL"
	if ex.lift_panel:
		ex.lift_panel.active = true
		ex.lift_panel.blocked = true
		ex.lift_panel.locked_text = "FREIGHT LIFT 2 - KEY REQUIRED"
		ex.lift_panel.prompt = "[HOLD F] CALL FREIGHT LIFT 2"
	_retext_terminals()
	_refresh_probes()
	# Everything taken is kept with the checkpoints (the player's counts are).
	for id in level.stations:
		var st: Node = level.stations[id]
		if st is OutbreakPickup:
			(st as OutbreakPickup).taken.connect(_mark.bind(String(id)))


## The facility's terminals speak about this night.
func _retext_terminals() -> void:
	var texts := {
		"office": ["SECURITY 9-B", ["02:12 LOCKDOWN ENGAGED FROM CONTROL. OFFICE SEALED.", "02:19 RESPONSE TEAM IN VIA PUMP STATION 2. ARMED.", "02:26 SHOTS, PUMP STATION 2 GALLERY. MANY.", "02:30 NO RADIO CONTACT.", "02:44 NON-RESPONSIVE PERSONNEL AT DOOR D2.", "DUTY WEAPON LOCKER: ISSUED TO RESPONSE TEAM 02:20."]],
		"pump": ["PUMP STATION 2", ["PUMPS 1-3: NO POWER.", "LAST OPERATOR LOGIN 01:58.", "GALLERY ACCESS: WEST STAIR."]],
		"dock": ["FREIGHT LIFT 2", ["CALL REQUIRES KEY (DUTY TECHNICIAN, CORRIDOR C).", "WARNING: LIFT MOTOR AND ALARM ARE AUDIBLE FACILITY-WIDE."]],
	}
	for n in level.find_children("*", "StaticBody3D", true, false):
		if not (n.get_script() and String((n.get_script() as Script).resource_path).ends_with("terminal.gd")):
			continue
		var r := Game.room_at((n as Node3D).global_position)
		if texts.has(r):
			n.set("title", texts[r][0])
			var ls: Array[String] = []
			for l in texts[r][1]:
				ls.append(l)
			n.set("lines", ls)
			n.call("refresh")


func _refresh_probes() -> void:
	var i := 0
	for rp in level.find_children("*", "ReflectionProbe", true, false):
		i += 1
		runner.queue(0.3 + 0.1 * i, func():
			if is_instance_valid(rp):
				rp.position.y += 0.002 if int(rp.position.y * 1000.0) % 2 == 0 else -0.002, "probe")


## A darker, cleaner look than DEADBAND's haze: less fog, deeper blacks, so
## the beacons and the flashlight carry the picture.
func _environment() -> void:
	_env_set = true
	var env: Environment = runner.main.get("env")
	if env == null:
		return
	env.fog_density *= 0.35
	env.volumetric_fog_density *= 0.45
	env.ambient_light_energy *= 0.25
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.82
	env.adjustment_contrast = 1.08


# ------------------------------------------------------------------ triggers
func on_trigger(id: String) -> void:
	match id:
		"pistol_taken":
			_mark("so_pistol")
		"suppressor_taken":
			_mark("so_kitbag")
		"ammo_taken":
			_mark("so_ammo_dock")
		"key_taken":
			_mark("so_key")
			if ex.lift_panel:
				ex.lift_panel.blocked = false
		"lift_called":
			_lift_called()


func _mark(station_id: String) -> void:
	var t: Dictionary = flags.get("taken", {})
	t[station_id] = true
	flags["taken"] = t


func on_stage_entered(stage: String) -> void:
	if stage == "awaken":
		Game.stats["so_rounds_left"] = 0
		# Context, once, and no more tutorial than this.
		runner.queue(6.0, func():
			Game.say("%s FLASHLIGHT      %s KNIFE      HOLD %s LISTEN      %s TAKE DOWN FROM BEHIND" % [Settings.prompt("night_vision"), Settings.prompt("fire"), Settings.prompt("loadout"), Settings.prompt("interact")], 6.0), "hint_keys")


var _listen_hint := false
var _first_seen := false


func refresh_objective(_quiet := false) -> void:
	pass


# ------------------------------------------------------------------ the lift
func _lift_called() -> void:
	_lift_t = runner.def.tunable("lift_time", 50.0)
	_lift_noise_t = 0.0
	ex.lift_panel.active = false
	Sfx.play_3d("lift_call", ex.lift_panel.global_position + Vector3.UP, 0.0, 0.0, 6.0)
	var h := Node3D.new()
	h.name = "LiftMotor"
	level.add_child(h)
	h.global_position = runner.place("marker:lift/motor")
	_motor = Sfx.level_loop("lift_motor_loop", h, -2.0, 12.0)
	_alarm = Sfx.level_loop("extraction_alarm", h, -4.0, 14.0)
	# Alarm red over the dock; the lift's white work light comes with the car.
	_alarm_light = OmniLight3D.new()
	_alarm_light.light_color = Color(1.0, 0.12, 0.06)
	_alarm_light.omni_range = 16.0
	_alarm_light.light_energy = 0.0
	_alarm_light.shadow_enabled = true
	_alarm_light.add_to_group("so_light")
	level.add_child(_alarm_light)
	_alarm_light.global_position = Vector3(6.0, 4.6, 8.0)
	Game.say("The lift motor starts somewhere above. Everything in the building heard that.", 4.5)
	Game.emit_sound(level.extraction_pos + Vector3.UP * 2.0, 4.6, "lift", Game.player)
	Game.emit_noise(level.extraction_pos, 40.0, Game.player, "lift", 4.6)


func _lift_arrived() -> void:
	if _motor:
		_motor.queue_free()
		_motor = null
	Sfx.play_3d("lift_arrive", runner.place("marker:lift/arrive"), 4.0, 0.0, 12.0)
	_work_light = SpotLight3D.new()
	_work_light.light_color = Color(0.92, 0.95, 1.0)
	_work_light.light_energy = 6.0
	_work_light.spot_range = 9.0
	_work_light.spot_angle = 55.0
	_work_light.shadow_enabled = true
	level.add_child(_work_light)
	_work_light.global_transform = Transform3D(Basis.looking_at(Vector3.DOWN + Vector3(0, 0, -0.35), Vector3.FORWARD), runner.place("marker:so/lift_light"))
	Game.say("The lift is down. Get on.", 3.0)


# ------------------------------------------------------------------ every frame
func process_always(_delta: float) -> void:
	if not _env_set and runner.main and runner.main.get("env") != null:
		_environment()


func process_active(delta: float) -> void:
	var p: Player = Game.player
	if p == null:
		return
	if runner.stage == "awaken" and Game.room_at(p.global_position + Vector3.UP * 0.5) == "pump":
		runner.fire("reached_pump")
	if runner.stage == "awaken" and not _listen_hint and p.global_position.distance_to(Vector3(-5.6, 0.0, -7.0)) < 1.8:
		_listen_hint = true
		Game.say("HOLD %s AND STAND STILL TO LISTEN BEFORE YOU OPEN IT" % Settings.prompt("loadout"), 4.0)
	if not _first_seen:
		_first_contact(p)
	if p.weapons.size() > 0:
		Game.stats["so_rounds_left"] = p.weapons[0].ammo + p.weapons[0].reserve
	# Shots by kind, for the debrief.
	_distant(delta)
	if runner.stage == "lift" and _lift_t > 0.0:
		var prev := ceili(_lift_t)
		_lift_t -= delta
		_lift_noise_t -= delta
		if _lift_noise_t <= 0.0:
			_lift_noise_t = 6.0
			Game.emit_sound(level.extraction_pos + Vector3.UP * 2.0, 4.4, "lift", p)
		if ceili(_lift_t) != prev:
			Game.set_objective("SURVIVE - THE LIFT ARRIVES IN 0:%02d" % maxi(0, ceili(_lift_t)), level.extraction_pos, true)
		if _alarm_light:
			_alarm_light.light_energy = 1.6 + 1.4 * sin(Time.get_ticks_msec() / 1000.0 * 4.2)
		if _lift_t <= 0.0:
			_lift_arrived()
			runner.fire("lift_arrived")
	if runner.stage == "board" and _alarm_light:
		_alarm_light.light_energy = 1.6 + 1.4 * sin(Time.get_ticks_msec() / 1000.0 * 4.2)


## The first time the player actually sees one of them (the feeder, most
## likely): a swell of dread, once, and silence after it.
func _first_contact(p: Player) -> void:
	var cam := p.camera
	var fwd := -cam.global_transform.basis.z
	for u in get_tree().get_nodes_in_group("infected"):
		var i := u as Infected
		if i == null or i.state == Infected.S.DEAD or i.is_dormant():
			continue
		var at: Vector3 = i.global_position + Vector3.UP * 1.0
		var to := at - cam.global_position
		var d := to.length()
		if d > 14.0 or fwd.dot(to / d) < 0.82:
			continue
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, at, 1)
		q.exclude = [p.get_rid()]
		if not cam.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			continue
		_first_seen = true
		Game.stats["so_first_contact_t"] = Game.elapsed()
		Sfx.play_local("so_first_contact", -6.0, 0.0)
		return


## The rest of the facility, sealed off: audible, not reachable. Now and then
## something batters a sealed door, or groans, somewhere beyond.
func _distant(delta: float) -> void:
	_distant_t -= delta
	if _distant_t > 0.0:
		return
	var stir := 0.0
	for r in acoustics.memory:
		stir += acoustics.memory[r]
	_distant_t = randf_range(28.0, 70.0) / (1.0 + stir * 0.15)
	var spots := [Vector3(9.6, 1.2, -11.0), Vector3(9.6, 1.2, -29.0), Vector3(12.0, 1.4, -18.0), Vector3(18.0, 1.4, -32.0)]
	var at: Vector3 = spots[randi() % spots.size()]
	var o := acoustics.obstruction(at)
	if randf() < 0.5:
		Sfx.play_3d("so_batter", at, -6.0 + o.x * 0.5, 0.1, 5.0)
	else:
		Sfx.play_3d("so_groan", at, -4.0 + o.x * 0.5, 0.1, 6.0)


# ------------------------------------------------------------------ checkpoints
func on_restore_world(_cp: Dictionary) -> void:
	var taken: Dictionary = flags.get("taken", {})
	for id in taken:
		var st := level.station(id)
		if st and st.has_method("load_state"):
			st.load_state({"done": true})
	if taken.has("so_key") and ex.lift_panel:
		ex.lift_panel.blocked = false
