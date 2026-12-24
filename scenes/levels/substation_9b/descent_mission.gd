extends "res://scenes/levels/substation_9b/night_shift_mission.gd"
## THE STORY, chapter 2: Night Shift and what lies behind it. The infected hold
## the substation; the robots hold the control wing and the relay, and have sealed
## themselves in.
##
##   POWER    as in NIGHT SHIFT: both main breakers
##   WING     release the control-wing lockdown at the panel in the security office;
##            it lets go of a rifle too
##   CONTROL  past the robots to the relay console, and ask for the channel
##   CORE     Relay Nine refuses. The core opens: three capacitor stacks
##   EXTRACT  the core goes, and with it all the light and the hum: back up, past
##            everybody who was left alive on the way down
##   HOLD     stay alive until it is down
##   BOARD    board it
##
## The set pieces of the core are DEADBAND's own (Ops, below), told by Harald.
## While the machines run they cover a part of every quiet noise (HUM). When the core
## is out nothing does, the locks on current let go, and the robots that are left
## come looking.
##
## Robots and infected are enemies of one another here (Director.feud, Horde.feud).
## A robot's shot is a noise like any other, and those who hear it come: a bottle
## in the right place sets the one upon the other.

const WING := "wing"
const CONTROL := "control"
const CORE := "core"
const EXTRACT := "extract"

const Ops := preload("res://scenes/levels/substation_9b/substation_9b_mission.gd")
const RiflePickup := preload("res://scripts/outbreak/rifle_pickup.gd")
## Every way into the control wing: the data centre is part of it here.
const WING_DOORS := ["D4", "D5", "D6", "D7", "D11"]
const WING_ROOMS := ["servers", "control", "antechamber", "core"]
## The ammunition cache in relay control.
const WING_CACHE := 2
## Share of a quiet noise that is left beside running machines.
const HUM := {"hall": 0.65, "pump": 0.65, "switchgear": 0.7, "servers": 0.6, "control": 0.75}
## Those who are the first to notice that it has gone quiet.
const NEAR_WING := ["hall", "passage", "corridor", "switchgear"]

var _ops: Ops
var _shot: Array = []          # posts in the wing: the robots got to them first
var _rifle: Node
var _room := ""


func setup() -> void:
	super.setup()
	_ops = Ops.new()
	_ops.name = "Ops"
	_ops.runner = runner
	_ops.ex = ex
	add_child(_ops)
	_shot = _posts.filter(func(p): return p[0].get_slice("/", 1) in WING_ROOMS)
	_posts = _posts.filter(func(p): return not (p in _shot))


func _close_wing() -> void:
	for id in WING_DOORS:
		level.door(id).set_locked(true, "SEALED - CONTROL-WING LOCKDOWN")
		level.nav_block_door(id)
	level.console.powered = false
	level.console.unpowered_text = "RELAY CONSOLE - STANDBY"
	ex.lockdown_panel.active = false


func _retire_robots() -> void:
	super._retire_robots()
	var c = ex.caches[WING_CACHE]
	c.rifle = int(round(60.0 * float(Difficulty.cur().cache)))
	c.rifle_max = c.rifle
	c.refresh()


# ------------------------------------------------------------------ population
func on_spawn() -> void:
	# In the order they were found: the checkpoint fills the slots by number.
	for id in flags.guns:
		Game.player.give(id)
	super.on_spawn()
	if not flags.lockdown:
		horde.sealed.append_array(WING_ROOMS)
	_hum()
	horde.feud = true
	runner.director.feud = true
	for i in _shot.size():
		var at := level.spawn_point(_shot[i][0])
		horde.add_body(_shot[i][0], at.pos, at.face, i % 4, runner.main)
	if not ("rifle" in flags.guns):
		_rifle = RiflePickup.new()
		_rifle.locked = not flags.lockdown
		_rifle.taken.connect(_take_rifle)
		level.add_child(_rifle)
		_rifle.global_transform = level.marker("story/rifle")


func on_save() -> void:
	super.on_save()
	flags.guns = Game.player.weapons.slice(2).map(func(w): return w.id)


func _take_rifle() -> void:
	var p: Player = Game.player
	var gun := p.give("rifle")
	gun.ammo = gun.stats.mag
	gun.reserve = int(runner.def.tunable("rifle_rounds", 60.0))
	gun.ammo_changed.emit()
	var slot := p.weapons.find(gun)
	flags.guns = p.weapons.slice(2).map(func(w): return w.id)
	p._request_switch(slot)
	Game.say("A VK-9 carbine, two spare magazines. It is loud. For what is in there, I will need it.   %s" % Settings.prompt("weapon_%d" % (slot + 1)), 5.0)


# ------------------------------------------------------------------ flow
func accept_trigger(id: String) -> bool:
	return _ops.accept_trigger(id)


func on_trigger(id: String) -> void:
	match id:
		"lockdown":
			_open_wing()
		"console_connected":
			_ask_for_channel()
		"console_completed", "capacitor_0", "capacitor_1", "capacitor_2":
			_ops.on_trigger(id)
		"lift_called":
			super.on_trigger(id)
			_get_up([])                    # nobody sleeps through that
		_:
			super.on_trigger(id)


func on_progress(stage: String) -> void:
	if stage == CORE:
		_ops.on_progress(stage)
	else:
		super.on_progress(stage)


func on_stage_entered(stage: String) -> void:
	match stage:
		POWER:
			Game.stats["takedowns"] = 0
			refresh_objective()
			Game.say("Four at the gate, and more behind them. This is where it began.", 4.5)
			runner.queue(5.5, func():
				Game.say("The office door is dead with the power. The other one is not. Both main breakers, in the switchgear hall.", 5.5), "hint_doors")
			runner.queue(12.5, func():
				Game.say("There is a log on the desk. And a rifle by the panel, locked in.", 4.5), "hint_log")
		WING:
			_power_on()
			ex.lockdown_panel.active = true
			_hum()
			runner.queue(18.0, func():
				Game.say("The machines are running again. They cover a quiet step, close by.", 4.5), "hint_hum")
			runner.queue(11.5, func():
				Game.say("The channel is let go of from Relay Control, and that wing is sealed. The panel is back in the security office.", 5.5), "hint_wing")
		CONTROL:
			level.console.powered = true
		CORE:
			_refused()
		EXTRACT:
			_overload()
		_:
			super.on_stage_entered(stage)


func on_stage_resumed(stage: String) -> void:
	match stage:
		WING:
			ex.lockdown_panel.active = true
		EXTRACT:
			ex.lift_panel.active = true
		_:
			super.on_stage_resumed(stage)


func refresh_objective(quiet := false) -> void:
	if runner.stage == CORE:
		_ops.refresh_objective(quiet)
	else:
		super.refresh_objective(quiet)


func process_always(delta: float) -> void:
	super.process_always(delta)
	_ops.process_always(delta)


func process_active(delta: float) -> void:
	super.process_active(delta)
	if horde.quarrels > 0 and not flags.quarrel:
		flags.quarrel = true
		Game.say("They are at each other's throats, the sick and the machines. Good. Let them.", 4.5)
	if runner.stage == CORE:
		_ops.process_active(delta)
	elif flags.core and Game.player:
		var r := Game.room_at(Game.player.global_position + Vector3.UP * 0.5)
		if r != "" and r != _room:
			_room = r
			_look_back(r)


# ------------------------------------------------------------------ the wing
func _open_wing() -> void:
	flags.lockdown = true
	ex.set_lockdown_released()
	for id in WING_DOORS:
		level.door(id).set_locked(false)
		level.nav_unblock_door(id)
	level.rebake()
	horde.sealed.clear()
	if is_instance_valid(_rifle):
		_rifle.locked = false
	Sfx.play("relay_voice_beep_1", -6.0, 0.0)
	Game.say("The wing is open. The rifle by the panel is free too. ... Something started moving in there. Those are not feet.", 6.0)


func _ask_for_channel() -> void:
	Game.set_state(Game.State.HACK)
	Game.set_objective("HOLD THE CONSOLE - ASKING RELAY NINE FOR THE CHANNEL", level.console.global_position)
	Game.say("It hears me. So do they.", 3.0)
	Game.emit_noise(level.console.global_position, 18.0, Game.player)
	for b in runner.director.bots:
		if b.state != Teslabot.S.DEAD and not b.is_dormant():
			b.alert_to(level.console.global_position)


## As DEADBAND's complication: alarm, D3 slams shut, the core opens.
func _refused() -> void:
	flags.complication = true
	if level.console.screen_light:
		level.console.screen_light.light_color = Color(1.0, 0.15, 0.08)
	Sfx.play("relay_voice_beep_2", -2.0, 0.0)
	Game.say("RELAY NINE: REFUSED. STATION PERSONNEL INTERFERE WITH TRANSMISSION.", 4.5)
	Game.set_objective("RELAY NINE HAS REFUSED", level.console.global_position)
	_ops._emergency_lighting(true)
	_ops._alarm(true)
	runner.queue(0.9, func():
		_ops._seal_countermeasure_door(false)
		level.nav_unblock("blast")
		level.rebake(), "seal")
	runner.queue(2.0, func():
		if runner.alive("d1"):
			runner.bots.d1.wake(Game.player.global_position, 0.0), "wake")
	runner.queue(3.6, func():
		ex.blast_door.open_now()
		Game.emit_noise(ex.blast_door.global_position, 18.0, null), "blast")
	runner.queue(5.5, func():
		Game.say("They kept it sending. That was all they were ever told to do. ... Then I put it out. Three stacks, round the core.", 6.0)
		_ops._update_core_objective(true), "core")


# ------------------------------------------------------------------ the core
func _overload() -> void:
	flags.core = true
	_ops._core_count_shown = false
	var c := ex.core_center + Vector3.UP * 4.0
	Game.set_objective("GET CLEAR OF THE CORE", c)
	Game.say("It is going up. Out.", 3.0)
	Sfx.play_3d("core_overload", c, 8.0, 0.0, 30.0)
	for t in [0.0, 1.3, 2.9]:
		runner.queue(t, func():
			Fx.overload(c + Vector3(randf_range(-1, 1), randf_range(-2, 2), randf_range(-1, 1)))
			if ex.core_glow:
				ex.core_glow.light_energy = randf_range(2.0, 14.0)
			Fx.mini_arcs(c, 6, 3.0), "overload")
	runner.queue(4.3, func():
		Fx.overload(c)
		Fx.shockwave(ex.core_center + Vector3.UP * 1.0, 14.0, 0.9)
		Fx.smoke_column(ex.core_center)
		Game.emit_noise(c, 60.0, null)
		if ex.core_glow:
			ex.core_glow.visible = false
		_ops._core_dark()
		for b in runner.director.bots:
			if b.state != Teslabot.S.DEAD and b.global_position.distance_to(ex.core_center) < 9.0:
				b.explosion_damage(90.0, ex.core_center), "core_out")
	runner.queue(5.0, _silence, "silence")


## No light, no hum. For the first time in three days it is quiet down here.
func _silence() -> void:
	_lighting()
	_go_quiet()
	_let_go()
	level.rebake()
	if Game.player == null or not Game.player.alive:
		return
	Game.set_state(Game.State.EXTRACT)
	ex.lift_panel.active = true
	Game.say("Quiet. ... Nothing hums any more. Whoever is left down here can hear me breathe. The lift has its own supply.", 6.0)
	runner.queue(6.5, func():
		Game.say("The locks on current have let go. The corridor is open again, and what is left of the machines is looking for me.", 5.5), "hint_back")
	runner.show_objective()
	runner.fire("blackout")
	_get_up(NEAR_WING)
	var at: Vector3 = Game.player.global_position
	for id in runner.bots:
		if runner.alive(id) and not runner.bots[id].is_dormant():
			runner.hunt(runner.bots[id], at)


## Those in `rooms` who still lie down get up; no rooms: all of them.
func _get_up(rooms: Array) -> void:
	for b in horde.living():
		if rooms.is_empty() or b.room() in rooms:
			b.get_up()


## What the machines cover, as long as they run.
func _hum() -> void:
	horde.masking = HUM.duplicate() if int(flags.power) >= 2 and not flags.core else {}


func _go_quiet() -> void:
	_hum()
	_ops._alarm(false)
	level.hushed = true
	var bed: AudioStreamPlayer = runner.main._ambience
	if is_instance_valid(bed):
		bed.create_tween().tween_property(bed, "volume_db", -50.0, 5.0)


## The door the relay had slammed is held by a magnet, and there is no current.
func _let_go() -> void:
	level.door(Ops.COUNTERMEASURE_DOOR).set_locked(false)
	level.nav_unblock_door(Ops.COUNTERMEASURE_DOOR)


## On the way back: what became of those who were in this room on the way down.
## Each of the three things is said once.
func _look_back(room: String) -> void:
	var here := _posts.filter(func(p): return p[0].get_slice("/", 1) == room).map(func(p): return p[0])
	if here.is_empty():
		return
	var left := horde.living().filter(func(b): return b.spawn_id in here).size()
	var what := "all" if left == here.size() else ("none" if left == 0 else "some")
	if what in flags.looked_back:
		return
	flags.looked_back.append(what)
	Game.say({"all": "I went round them in here. They are awake now, all of them.",
		"none": "Nobody in here to hear me. I saw to that on the way down.",
		"some": "Not all of them. There were more in here, and they are up."}[what], 4.5)


func _lighting() -> void:
	if not flags.core:
		super._lighting()
		return
	for r in Game.rooms:
		Game.set_room_lit(r, r == "dock")
	if runner.main.env:
		runner.main.env.ambient_light_energy = 0.14
		runner.main.env.fog_light_color = Color(0.05, 0.05, 0.055)
	if _ops:
		_ops._refresh_probes()


# ------------------------------------------------------------------ checkpoints
func on_restore_world(cp: Dictionary) -> void:
	super.on_restore_world(cp)
	if flags.lockdown:
		for id in WING_DOORS:
			level.nav_unblock_door(id)
	_ops.on_restore_world(cp)
	if flags.core:
		_let_go()


func on_resume(cp: Dictionary) -> void:
	_ops.on_resume(cp)
	if flags.core:
		_go_quiet()


func _hand_over() -> void:
	super._hand_over()
	for w in Game.player.weapons:
		if w.id == "rifle":
			Game.carry["rifle"] = [w.ammo, w.reserve]
