extends MissionScript
## Operation DEADBAND: the set pieces of the Substation 9-B mission. The
## stages, the roster, the waves and the checkpoints are data
## (substation_9b_mission.tres); this is what only this mission does.
##
##   INFILTRATE  release the control-wing lockdown (security office) and close
##               both main breakers (switchgear hall), in either order
##   UPLOAD      connect the override at relay control and defend it
##   CORE        Relay Nine rejects the override: alarm, emergency lighting,
##               D3 slams sealed, the charge-bay units wake, the core opens;
##               destroy the three capacitor stacks around the relay array
##   EXTRACT     the core overloads, then blackout; reach the dock by any
##               route and call Freight Lift 2
##   LIFT        hold the dock until the lift arrives
##   BOARD       board it
##
## Places are the level's: markers "beacon/<n>", "dispatch/...", "lift/...",
## "arc/transformer/<n>", and the stations of the facility.

const INFILTRATE := "infiltrate"
const UPLOAD := "upload"
const CORE := "core"
const EXTRACT := "extract"
const LIFT := "lift"
const BOARD := "board"
const DONE := "done"

## Doors sealed by the control-wing lockdown.
const LOCKDOWN_DOORS := ["D5", "D6", "D11"]
## The door Relay Nine slams shut when it rejects the override.
const COUNTERMEASURE_DOOR := "D3"
const LockerKit := preload("res://scripts/outbreak/locker_kit.gd")

var ex: ExpansionState
var _alarms: Array = []
var _motor: AudioStreamPlayer3D
var _lift_t := -1.0
var _obj_t := 0.0
var _arc_t := 5.0
## The capacitor count is on screen (from 5.5 s after the override is rejected).
var _core_count_shown := false


func setup() -> void:
	ex = level.expansion
	# Red beacons for the M1-M3 rooms (the expansion places its own). Wall
	# beacons light their own room only (spots aimed off the wall); the
	# corridor ceiling beacons keep omni light but cast shadows.
	for id in level.marker_series("beacon"):
		var t := level.marker(id)
		var info := level.marker_info(id)
		var omni: bool = info.get("omni", false)
		ex.emergency(t.origin, Vector3.ZERO if omni else _axis(-t.basis.z), omni, float(info.get("mount", 0.0)))
	# The console room is reachable only once the lockdown is released.
	for id in LOCKDOWN_DOORS:
		level.door(id).set_locked(true, "SEALED - CONTROL-WING LOCKDOWN")
		level.nav_block_door(id)
	level.console.powered = false
	level.console.unpowered_text = "CONSOLE UNPOWERED - CLOSE BOTH MAIN BREAKERS (SWITCHGEAR HALL)"


## A marker's direction without the rounding noise of its rotation.
static func _axis(v: Vector3) -> Vector3:
	return Vector3(snappedf(v.x, 0.000001), snappedf(v.y, 0.000001), snappedf(v.z, 0.000001))


## The heavy weapons locker in the dock: a support gun for whoever finds the code.
func on_spawn() -> void:
	LockerKit.give_back(flags)
	LockerKit.install(runner, "in the dock, by the freight lift")


# ------------------------------------------------------------------ triggers
func accept_trigger(id: String) -> bool:
	match id:
		"console_completed":
			return not (Game.player and not Game.player.alive)
		"capacitor_0", "capacitor_1", "capacitor_2":
			return not flags.caps[int(id.right(1))]
	return true


func on_trigger(id: String) -> void:
	match id:
		"lockdown":
			_on_lockdown()
		"breaker_0", "breaker_1":
			_on_breaker(int(id.right(1)))
		"console_connected":
			_on_console_connected()
		"console_completed":
			flags.upload = true
		"capacitor_0", "capacitor_1", "capacitor_2":
			flags.caps[int(id.right(1))] = true
			var n: int = flags.caps.count(true)
			if n < 3:
				Game.say("CAPACITOR STACK DOWN - %d/3" % n, 2.5)
		"lift_called":
			flags.lift = true


func on_progress(stage: String) -> void:
	match stage:
		INFILTRATE:
			_update_infiltrate_objective(true)
		CORE:
			_update_core_objective(true)


func on_stage_entered(stage: String) -> void:
	match stage:
		INFILTRATE:
			_update_infiltrate_objective(true)
			Game.say("Insertion complete. Comms dark. The armory case behind you configures your carbine.", 5.0)
			get_tree().create_timer(5.5).timeout.connect(func():
				if runner.stage == INFILTRATE:
					Game.say("Relay control is sealed and unpowered. Lockdown panel: security office. Main breakers: switchgear hall.", 5.5))
			runner.queue(17.0, func():
				if runner.stage == INFILTRATE:
					Game.say("Heavy weapons locker by the freight lift. Its code hangs beside the breaker on the south wall of the switchgear hall.", 5.5), "hint_locker")
		UPLOAD:
			level.console.powered = true
		CORE:
			_complication()
		EXTRACT:
			_core_overload()
		LIFT:
			_lift_called()
		BOARD:
			_lift_arrived()
		DONE:
			Sfx.play("ui_hack_done", 0.0)


func refresh_objective(quiet := false) -> void:
	match runner.stage:
		INFILTRATE:
			_update_infiltrate_objective(not quiet)
		CORE:
			_update_core_objective(not quiet)


# ------------------------------------------------------------------ infiltrate
func _update_infiltrate_objective(loud := false) -> void:
	var parts := []
	parts.append("LOCKDOWN RELEASED" if flags.lockdown else "RELEASE LOCKDOWN: SECURITY OFFICE")
	parts.append("MAIN POWER %d/2: SWITCHGEAR HALL" % flags.power if flags.power < 2 else "MAIN POWER RESTORED")
	var targets := []
	if not flags.lockdown:
		targets.append(ex.lockdown_panel.global_position)
	for br in ex.breakers:
		if not br.thrown:
			targets.append(br.global_position)
	var mark := level.console.global_position
	if not targets.is_empty() and Game.player:
		var pp: Vector3 = Game.player.global_position
		targets.sort_custom(func(a, c): return a.distance_to(pp) < c.distance_to(pp))
		mark = targets[0]
	Game.set_objective("   |   ".join(parts), mark, not loud)


func _on_lockdown() -> void:
	flags.lockdown = true
	ex.set_lockdown_released()
	for id in LOCKDOWN_DOORS:
		level.door(id).set_locked(false)
		level.nav_unblock_door(id)
	level.rebake()
	Sfx.play("relay_voice_beep_1" if ResourceLoader.exists("res://assets/audio/relay_voice_beep_1.wav") else "ui_objective", -6.0, 0.0)
	Game.say("Control-wing lockdown released: D5, D6 and D11 unsealed. Relay Nine has noticed.", 4.0)
	var n := runner.dispatch(ex.lockdown_panel.global_position, 2)
	if n > 0:
		Game.emit_noise(ex.lockdown_panel.global_position, 10.0, Game.player)


func _on_breaker(i: int) -> void:
	var br: M4Objects.BreakerLever = ex.breakers[i]
	br.throw_now()
	flags.power += 1
	Sfx.play_3d("breaker_close" if ResourceLoader.exists("res://assets/audio/breaker_close.wav") else "door_breach", br.global_position + Vector3.UP * 1.3, 2.0, 0.0, 10.0)
	Game.emit_noise(br.global_position, 24.0, Game.player)
	if flags.power == 1:
		Game.say("Breaker closed. Relay Nine registered the load change - units are coming to check.", 4.0)
		runner.dispatch(runner.place("marker:dispatch/switchgear"), 2)
	else:
		Sfx.play("breaker_hum_rise" if ResourceLoader.exists("res://assets/audio/breaker_hum_rise.wav") else "ui_hack_done", -6.0, 0.0)
		Game.say("Main power restored. The relay control console is live.", 4.0)


# ------------------------------------------------------------------ upload
func _on_console_connected() -> void:
	Game.set_state(Game.State.HACK)
	Game.set_objective("DEFEND THE CONSOLE - OVERRIDE UPLOADING", level.console.global_position)
	Game.say("Relay Nine has detected the uplink. Units converging on relay control.", 4.0)
	Game.emit_noise(level.console.global_position, 60.0, Game.player)
	for b in runner.director.bots:
		if b.state != Teslabot.S.DEAD and not b.is_dormant():
			b.alert_to(level.console.global_position)


# ------------------------------------------------------------------ complication
func _complication() -> void:
	if level.console.screen_light:
		level.console.screen_light.light_color = Color(1.0, 0.15, 0.08)
	Sfx.play("relay_voice_beep_2" if ResourceLoader.exists("res://assets/audio/relay_voice_beep_2.wav") else "robot_alert", -2.0, 0.0)
	Game.say("UPLOAD 100%  //  RELAY NINE: OVERRIDE REJECTED. COUNTERMEASURES ACTIVE.", 4.5)
	Game.set_objective("RELAY NINE REJECTED THE OVERRIDE", level.console.global_position)
	_emergency_lighting(true)
	_alarm(true)
	runner.queue(0.9, func():
		_seal_countermeasure_door(false)
		level.nav_unblock("blast")
		level.rebake())
	runner.queue(2.0, func():
		var pp: Vector3 = Game.player.global_position
		if runner.alive("d1"): runner.bots.d1.wake(pp, 0.0)
		if runner.alive("d2"): runner.bots.d2.wake(pp, 0.9)
		Game.say("Charge bays 04 and 06: units coming online.", 3.0))
	runner.queue(3.6, func():
		ex.blast_door.open_now()
		Game.emit_noise(ex.blast_door.global_position, 18.0, null))
	runner.queue(5.5, func():
		Game.say("The core blast door is open. Relay Nine is exposed - destroy its three capacitor stacks.", 5.0)
		_update_core_objective(true))
	flags.complication = true


func _seal_countermeasure_door(instant: bool) -> void:
	var d: Door = level.door(COUNTERMEASURE_DOOR)
	d.target = 0.0
	d.speed = 9.0
	if instant:
		d.open_angle = 0.0
	d.set_locked(true, "SEALED - RELAY COUNTERMEASURE")
	level.nav_block_door(COUNTERMEASURE_DOOR)
	if not instant:
		Sfx.play_3d("door_breach", d.global_position + Vector3.UP, 4.0, 0.0, 10.0)


func _emergency_lighting(on: bool) -> void:
	Game.emergency = on
	for e in ex.emergency_lights:
		var l: Light3D = e[0]
		l.visible = on
		l.light_energy = 2.4 if on else 0.0
		(e[1] as MeshInstance3D).material_override = MatLib.flat(Color(1.0, 0.2, 0.1), 0.0, 0.4, Color(1.0, 0.1, 0.04), 6.0) if on else MatLib.flat(Color(0.35, 0.05, 0.03), 0.0, 0.4)
	# Normal lighting browns out to a third.
	for r in Game.rooms:
		for n in Game.rooms[r].lights:
			if n is Light3D and is_instance_valid(n):
				if not n.has_meta("e0"):
					n.set_meta("e0", n.light_energy)
				n.light_energy = n.get_meta("e0") * (0.3 if on else 1.0)
	_refresh_probes()


## Interior reflection probes were captured under the normal lighting; capture
## them again after a lighting change so metal stops reflecting dead lamps.
func _refresh_probes() -> void:
	# Moving an update-once probe re-captures it; stagger them over ~1.5 s
	# through the event queue (no coroutine can outlive a scene reload).
	var i := 0
	for rp in level.find_children("*", "ReflectionProbe", true, false):
		i += 1
		runner.queue(0.12 * i, func():
			if is_instance_valid(rp):
				rp.position.y += 0.002 if int(rp.position.y * 1000.0) % 2 == 0 else -0.002, "probe")


func _alarm(on: bool) -> void:
	for a in _alarms:
		a.queue_free()
	_alarms.clear()
	if not on or not ResourceLoader.exists("res://assets/audio/alarm_loop.wav"):
		return
	for p in ex.alarm_points:
		var h := Node3D.new()
		level.add_child(h)
		h.global_position = p
		var pl := Sfx.level_loop("alarm_loop", h, -9.0, 9.0)
		if pl:
			pl.max_distance = 34.0
		_alarms.append(h)


# ------------------------------------------------------------------ core
func _update_core_objective(loud := false) -> void:
	_core_count_shown = true
	var n := 0
	var mark := ex.core_center
	var best := 1e9
	for i in ex.capacitors.size():
		if flags.caps[i]:
			n += 1
		elif Game.player:
			var d: float = ex.capacitors[i].global_position.distance_to(Game.player.global_position)
			if d < best:
				best = d
				mark = ex.capacitors[i].global_position
	Game.set_objective("DESTROY RELAY NINE: CAPACITOR STACKS %d/3" % n, mark + Vector3.UP * 0.6, not loud)


func _core_overload() -> void:
	flags.core = true
	_core_count_shown = false
	var c := ex.core_center + Vector3.UP * 4.0
	Game.set_objective("RELAY NINE OVERLOADING - GET CLEAR", c)
	Game.say("All stacks down. The relay is overloading - get clear!", 3.0)
	Sfx.play_3d("core_overload" if ResourceLoader.exists("res://assets/audio/core_overload.wav") else "capacitor_destroyed", c, 8.0, 0.0, 30.0)
	for t in [0.0, 1.3, 2.9]:
		runner.queue(t, func():
			Fx.overload(c + Vector3(randf_range(-1, 1), randf_range(-2, 2), randf_range(-1, 1)))
			if ex.core_glow:
				ex.core_glow.light_energy = randf_range(2.0, 14.0)
			Fx.mini_arcs(c, 6, 3.0))
	runner.queue(4.3, func():
		Fx.overload(c)
		Fx.shockwave(ex.core_center + Vector3.UP * 1.0, 14.0, 0.9)
		Fx.smoke_column(ex.core_center)
		Game.emit_noise(c, 60.0, null)
		if ex.core_glow:
			ex.core_glow.visible = false
		_core_dark()
		for b in runner.director.bots:
			if b.state != Teslabot.S.DEAD and b.global_position.distance_to(ex.core_center) < 9.0:
				b.explosion_damage(90.0, ex.core_center))
	runner.queue(5.0, _blackout)


func _core_dark() -> void:
	if ex.core_array == null:
		return
	var dead := MatLib.flat(Color(0.08, 0.09, 0.1), 0.6, 0.5)
	for mi in ex.core_array.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = mi.mesh
		for s in m.get_surface_count():
			var mat = mi.get_active_material(s)
			if mat is BaseMaterial3D and mat.emission_enabled:
				mi.set_surface_override_material(s, dead)
	if ex.core_array is MeshInstance3D:
		ex.core_array.material_override = dead


func _blackout(silent := false) -> void:
	for r in Game.rooms:
		if r != "dock":
			Game.set_room_lit(r, false)
	# Without the grid, only emergency beacons and the lift's own supply
	# remain: drop the ambient fill so the extraction is genuinely dark.
	if runner.main.env:
		runner.main.env.ambient_light_energy = 0.14
		runner.main.env.fog_light_color = Color(0.05, 0.05, 0.055)
	_refresh_probes()
	if silent:
		return
	if Game.player and not Game.player.alive:
		return
	Game.set_state(Game.State.EXTRACT)
	runner.set_stage(EXTRACT)
	ex.lift_panel.active = true
	Game.say("RELAY NINE IS DOWN. The grid is collapsing - units are on battery and hunting. Get to Freight Lift 2.", 5.5)
	runner.show_objective()
	var pp: Vector3 = Game.player.global_position
	runner.fire("blackout")       # the search squad arrives; the extraction checkpoint follows
	runner.dispatch(pp, 3)


# ------------------------------------------------------------------ lift
func _lift_called() -> void:
	_lift_t = runner.def.tunable("lift_time")
	ex.lift_panel.active = false
	Sfx.play_3d("lift_call" if ResourceLoader.exists("res://assets/audio/lift_call.wav") else "ui_hack_done", ex.lift_panel.global_position + Vector3.UP, 0.0, 0.0, 6.0)
	if ResourceLoader.exists("res://assets/audio/lift_motor_loop.wav"):
		var h := Node3D.new()
		level.add_child(h)
		h.global_position = runner.place("marker:lift/motor")
		_motor = Sfx.level_loop("lift_motor_loop", h, -4.0, 10.0)
	Game.say("Freight Lift 2 is on its way down. The whole facility heard that - hold the dock.", 4.0)
	Game.emit_noise(level.extraction_pos, 40.0, Game.player)


func _lift_arrived() -> void:
	if _motor:
		_motor.get_parent().queue_free()
		_motor = null
	Sfx.play_3d("lift_arrive" if ResourceLoader.exists("res://assets/audio/lift_arrive.wav") else "door_open", runner.place("marker:lift/arrive"), 4.0, 0.0, 12.0)
	Game.say("Lift is down - get on!", 3.0)


# ------------------------------------------------------------------ every frame
func process_always(delta: float) -> void:
	_arc_t -= delta
	if _arc_t <= 0.0:
		_arc_t = randf_range(3.5, 8.0)
		_ambient_arc()
	if Game.emergency:
		# Beacons pulse (rotating-beacon rhythm, offset per light).
		var tt := Time.get_ticks_msec() / 1000.0
		for k in ex.emergency_lights.size():
			var l: Light3D = ex.emergency_lights[k][0]
			l.light_energy = 2.4 + 1.8 * sin(tt * 3.4 + k * 0.9)


func process_active(delta: float) -> void:
	_obj_t -= delta
	if _obj_t <= 0.0:
		_obj_t = 1.0
		if runner.stage == INFILTRATE:
			_update_infiltrate_objective()
		elif runner.stage == CORE and flags.complication and _core_count_shown:
			_update_core_objective()
	if runner.stage == LIFT and _lift_t > 0.0:
		var prev := ceili(_lift_t)
		_lift_t -= delta
		if ceili(_lift_t) != prev:
			Game.set_objective("HOLD THE DOCK - LIFT ARRIVING 0:%02d" % maxi(0, ceili(_lift_t)), level.extraction_pos, true)
		if _lift_t <= 0.0:
			runner.fire("lift_arrived")
	if runner.stage == BOARD:
		level.beacon.light_energy = 3.0 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 160.0))


## Live equipment arcs now and then: the energised transformers (once main
## power is back) and the relay array (until it is destroyed). Only when the
## player is near enough to see or hear it.
func _ambient_arc() -> void:
	var p: Player = Game.player
	if p == null:
		return
	var spots := []
	if flags.power >= 2:
		for id in level.marker_series("arc/transformer"):
			var o := level.marker(id).origin
			spots.append([o + Vector3(-0.6 + randf() * 1.2, 0.0, 0.0), o + Vector3(randf_range(-1.5, 1.5), 1.7, -0.8)])
	if not flags.core:
		var c := ex.core_center
		var a := randf() * TAU
		spots.append([c + Vector3(0, 6.6, 0), c + Vector3(cos(a) * 3.2, 9.6, sin(a) * 3.2)])
	for sp in spots:
		if sp[0].distance_to(p.global_position) < 26.0:
			Fx.arc(sp[0], sp[1], 0.03, 0.12, 2, true)
			Sfx.play_3d("arc_crackle" if ResourceLoader.exists("res://assets/audio/arc_crackle_0.wav") else "tesla_shot", sp[0], -4.0, 0.1, 6.0)
			return


# ------------------------------------------------------------------ checkpoints
## What belongs to no single object: navigation blockers, the lockdown
## display, the D3 leaf position, and the lighting states of the
## complication and the dead core.
func on_restore_world(_cp: Dictionary) -> void:
	if flags.lockdown:
		ex.set_lockdown_released()
		for id in LOCKDOWN_DOORS:
			level.nav_unblock_door(id)
	if flags.complication:
		var d3: Door = level.door(COUNTERMEASURE_DOOR)
		d3.target = 0.0
		d3.speed = 9.0
		d3.open_angle = 0.0
		level.nav_block_door(COUNTERMEASURE_DOOR)
		level.nav_unblock("blast")
		_emergency_lighting(true)
	if flags.core:
		if ex.core_glow:
			ex.core_glow.visible = false
		_core_dark()
		_blackout(true)


func on_resume(_cp: Dictionary) -> void:
	if flags.complication:
		_emergency_lighting(true)   # re-applies to lights registered after setup
		_alarm(true)


func on_stage_resumed(stage: String) -> void:
	if stage == EXTRACT:
		ex.lift_panel.active = true
