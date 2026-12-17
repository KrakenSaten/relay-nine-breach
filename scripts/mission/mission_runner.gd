class_name MissionRunner
extends Node
## Plays a MissionDef in a Level: the stage machine, the roster and its
## waves, scripted events and checkpoints. It knows no facility and no
## particular mission; everything it does is asked for by the definition or
## by the mission's own logic (a MissionScript).
##
## How a mission moves:
##   * a trigger fires (a station's signal, the player holding an area, units
##     going down, a timer, or the logic calling fire());
##   * the logic hears it first (on_trigger) and may refuse it (accept_trigger);
##   * waves and checkpoints that follow the trigger are queued;
##   * if the trigger is a goal of the current stage and every goal has now
##     fired, the next stage is entered, which fires "stage:<id>" in turn.
##
## Game.checkpoint survives scene reloads, so "restart from checkpoint"
## reloads the level and this node rebuilds the recorded state.

signal stage_changed(stage: String)
signal trigger_fired(id: String)
## The stage marked `ends_mission` was entered.
signal completed

var def: MissionDef
var logic: MissionScript
var main: Node
var level: Level
var director: Director
var stage := ""
## Mission variables, saved with every checkpoint. Starts as def.variables.
var flags := {}
## Roster id -> {pos, patrol, face, leash, dormant, hunt}: the roster entry
## joined with its spawn point in the level.
var specs := {}
## Roster ids present at the start, in roster order.
var start_set: Array = []
var bots := {}           # roster id -> unit (a Teslabot, or the roster entry's own kind)
var restoring := false
var _events: Array = []  # [time_left, Callable, label]
var _met := {}           # goals of the current stage that have fired
var _hold := {}          # AREA_HOLD trigger id -> seconds held
var _timed := {}         # TIMER trigger ids that have fired in this stage
var _stage_t := 0.0


func setup(m: Node, lvl: Level, definition: MissionDef) -> void:
	main = m
	level = lvl
	def = definition
	stage = def.first_stage
	flags = def.variables.duplicate(true)
	_build_roster()
	logic = def.logic.new() if def.logic else MissionScript.new()
	logic.name = "Logic"
	logic.runner = self
	add_child(logic)
	logic.setup()
	for t in def.triggers:
		if t.kind == MissionTrigger.Kind.STATION_SIGNAL:
			var st := level.station(t.station)
			if st == null or not st.has_signal(t.signal_name):
				push_error("mission '%s': trigger '%s' needs signal '%s' of station '%s', which the level does not have" % [def.id, t.id, t.signal_name, t.station])
				continue
			st.connect(t.signal_name, _on_station_signal.bind(t.id))
	# A definition that does not fit its level is reported when the mission
	# loads, not when the broken part is reached (audit BR-43, KNOWN_ISSUES D7).
	# Reported, never fatal: an error in a development build, a warning in a
	# release build. The validation harness reads the list from Game.
	var problems := validate()
	Game.set_meta("mission_problems", problems)
	for p in problems:
		if OS.is_debug_build():
			push_error("mission '%s': %s" % [def.id, p])
		else:
			push_warning("mission '%s': %s" % [def.id, p])
	stage_changed.connect(_telemetry_stage)
	Game.mission_state_changed.connect(_on_game_state)
	restoring = Game.checkpoint.get("pending", false)
	if restoring:
		_apply_world(Game.checkpoint)


## What the definition refers to and this level does not have. Empty = sound.
func validate() -> PackedStringArray:
	var out := def.problems()
	for r in def.roster:
		if level.spawn_point(r.point if r.point != "" else r.id).is_empty():
			out.append("roster '%s': the level has no spawn point '%s'" % [r.id, r.point if r.point != "" else r.id])
	for t in def.triggers:
		if t.kind == MissionTrigger.Kind.STATION_SIGNAL and (level.station(t.station) == null or not level.station(t.station).has_signal(t.signal_name)):
			out.append("trigger '%s': no station '%s' with signal '%s'" % [t.id, t.station, t.signal_name])
		if t.kind == MissionTrigger.Kind.AREA_HOLD and level.area(t.area) == null:
			out.append("trigger '%s': the level has no area '%s'" % [t.id, t.area])
		if t.kind in [MissionTrigger.Kind.AREA_HOLD, MissionTrigger.Kind.TIMER] and t.stage == "":
			out.append("trigger '%s': an area hold or a timer needs a stage" % t.id)
	for s in def.stages:
		if s.objective_at != "" and not has_place(s.objective_at):
			out.append("stage '%s': objective place '%s' does not exist" % [s.id, s.objective_at])
	for w in def.waves:
		if w.order != MissionWave.Order.NONE and not has_place(w.order_at):
			out.append("wave on '%s': place '%s' does not exist" % [w.on, w.order_at])
	for c in def.checkpoints:
		if c.respawn_marker != "" and not level.has_marker(c.respawn_marker):
			out.append("checkpoint '%s': the level has no marker '%s'" % [c.name, c.respawn_marker])
	return out


# ------------------------------------------------------------------ places
## A place by name: "player", "station:<id>", "marker:<id>", "spawn:<id>",
## "area:<id>". The level owns every coordinate.
func place(ref: String) -> Vector3:
	if ref == "player":
		return Game.player.global_position if Game.player else Vector3.ZERO
	var kind := ref.get_slice(":", 0)
	var id := ref.substr(kind.length() + 1)
	match kind:
		"station":
			var st := level.station(id)
			if st is Node3D:
				return (st as Node3D).global_position
		"marker":
			if level.has_marker(id):
				return level.marker(id).origin
		"spawn":
			var sp := level.spawn_point(id)
			if not sp.is_empty():
				return sp.pos
		"area":
			var a := level.area(id)
			if a:
				return a.global_position
	push_error("mission '%s': unknown place '%s'" % [def.id, ref])
	return Vector3.ZERO


func has_place(ref: String) -> bool:
	if ref == "player":
		return true
	var kind := ref.get_slice(":", 0)
	var id := ref.substr(kind.length() + 1)
	match kind:
		"station":
			return level.station(id) is Node3D
		"marker":
			return level.has_marker(id)
		"spawn":
			return not level.spawn_point(id).is_empty()
		"area":
			return level.area(id) != null
	return false


# ------------------------------------------------------------------ roster
func _build_roster() -> void:
	specs.clear()
	start_set.clear()
	for r in def.roster:
		var sp := level.spawn_point(r.point if r.point != "" else r.id)
		if sp.is_empty():
			push_error("mission '%s': roster '%s' has no spawn point in the level" % [def.id, r.id])
			continue
		specs[r.id] = {"pos": sp.pos, "patrol": sp.patrol, "leash": r.leash, "face": sp.face, "dormant": r.dormant, "hunt": r.hunt,
			"unit": r.unit, "variant": r.variant}
		if r.at_start:
			start_set.append(r.id)


func spawn(id: String, pos_override = null, dormant_override = null) -> Node3D:
	var s: Dictionary = specs[id]
	if s.get("unit") != null:
		return _spawn_unit(id, s, pos_override, dormant_override)
	var b := Teslabot.new()
	var pts: Array[Vector3] = []
	for p in s.patrol:
		pts.append(director.snap(p))
	b.patrol_points = pts
	b.spawn_id = id
	b.hunter = bool(s.get("hunt", false))
	b.dormant = s.dormant if dormant_override == null else dormant_override
	var pos: Vector3 = s.pos if pos_override == null else pos_override
	if s.leash > 0.0:
		b.post = director.snap(s.pos)
		b.leash = s.leash
		b.post_face = s.face.normalized()
	director.register(b)
	main.add_child(b)
	b.global_position = director.snap(pos) + Vector3(0, 0.05, 0)
	var face: Vector3 = s.face if s.face != Vector3.ZERO else ((pts[0] - b.global_position) if not pts.is_empty() else Vector3.FORWARD)
	face.y = 0.0
	if face.length() > 0.01:
		b.look_at(b.global_position + face.normalized() + Vector3(0.001, 0, 0.001), Vector3.UP)
		b._face_dir = face.normalized()
	bots[id] = b
	return b


## A unit of another kind than the Teslabot (MissionSpawn.unit). The unit
## contract, all the runner asks of such a unit:
##   properties  spawn_id, patrol_points (Array[Vector3]), dormant, hunter,
##               post, leash (set before it enters the tree)
##   setup_unit(variant)   before it enters the tree
##   face(dir)             once it stands at its place
##   alert_to(pos), is_dormant(), is_dead(), grace(seconds)
##   save_unit() -> Dictionary, load_unit(state)   checkpoint state
## It does not join the squad director: the director only snaps places to the
## navigation mesh for it.
func _spawn_unit(id: String, s: Dictionary, pos_override, dormant_override) -> Node3D:
	var b: Node3D = (s.unit as Script).new()
	var pts: Array[Vector3] = []
	for p in s.patrol:
		pts.append(director.snap(p))
	b.set("spawn_id", id)
	b.set("patrol_points", pts)
	b.set("hunter", bool(s.get("hunt", false)))
	b.set("dormant", s.dormant if dormant_override == null else dormant_override)
	if s.leash > 0.0:
		b.set("post", director.snap(s.pos))
		b.set("leash", s.leash)
	b.call("setup_unit", s.get("variant", {}))
	main.add_child(b)
	var pos: Vector3 = s.pos if pos_override == null else pos_override
	b.global_position = director.snap(pos) + Vector3(0, 0.05, 0)
	var face: Vector3 = s.face if s.face != Vector3.ZERO else ((pts[0] - b.global_position) if not pts.is_empty() else Vector3.FORWARD)
	face.y = 0.0
	if face.length() > 0.01:
		b.call("face", face.normalized())
	bots[id] = b
	return b


## A unit that is gone or down, of any kind.
static func unit_dead(b: Object) -> bool:
	if not is_instance_valid(b):
		return true
	if b.has_method("is_dead"):
		return b.call("is_dead")
	return b.get("state") == Teslabot.S.DEAD


func spawn_start() -> void:
	if restoring:
		_spawn_from_checkpoint()
		return
	for id in start_set:
		spawn(id)


## Send a unit to search around a place.
func hunt(b: Node3D, around: Vector3) -> void:
	if b and not unit_dead(b):
		var off := Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
		b.call("alert_to", director.snap(around + off))


## Send up to `n` idle roaming units (not posted, not dormant) toward `pos`.
func dispatch(pos: Vector3, n: int) -> int:
	var pool := []
	for b in director.bots:
		if b.state in [Teslabot.S.PATROL, Teslabot.S.SUSPICIOUS] and b.leash <= 0.0 and not b.is_dormant():
			pool.append(b)
	pool.sort_custom(func(a, c): return a.global_position.distance_to(pos) < c.global_position.distance_to(pos))
	var k := 0
	for b in pool.slice(0, n):
		hunt(b, pos)
		k += 1
	return k


func alive(id: String) -> bool:
	return bots.has(id) and not unit_dead(bots[id])


# ------------------------------------------------------------------ flow
func begin() -> void:
	_telemetry_begin("")
	enter_stage(def.first_stage)


## Make `id` the current stage and nothing else: no objective, no hooks, no
## waves. For the logic's own sequences; a mission normally moves by goals.
func set_stage(id: String) -> void:
	if id != stage:
		_met.clear()
		_hold.clear()
		_timed.clear()
		_stage_t = 0.0
	stage = id
	stage_changed.emit(id)


func enter_stage(id: String) -> void:
	var s := def.stage(id)
	if s == null:
		push_error("mission '%s': no stage '%s'" % [def.id, id])
		return
	_met.clear()
	_hold.clear()
	_timed.clear()
	_stage_t = 0.0
	stage = id
	stage_changed.emit(id)
	if s.game_state >= 0:
		Game.set_state(s.game_state)
	if s.objective_on_entry and s.objective != "":
		show_objective()
	logic.on_stage_entered(id)
	if s.ends_mission:
		Game.checkpoint = {}
		Game.telemetry.end_attempt("completed", Game.stats, Game.now())
		completed.emit()
	_follow("stage:" + id)


## Show the current stage's objective: its text if it has one, otherwise
## whatever the mission's logic writes for it.
func show_objective(quiet := false) -> void:
	var s := def.stage(stage)
	if s == null or s.objective == "":
		logic.refresh_objective(quiet)
		return
	var at := (place(s.objective_at) if s.objective_at != "" else Vector3.ZERO) + s.objective_offset
	Game.set_objective(s.objective, at, quiet)


## Something happened. Fired by stations, areas, units and timers as the
## definition says, and by the mission's logic for triggers of kind SCRIPT.
func fire(id: String) -> void:
	var t := def.trigger(id)
	if t == null:
		push_error("mission '%s': no trigger '%s'" % [def.id, id])
		return
	if t.stage != "" and t.stage != stage:
		return
	if not logic.accept_trigger(id):
		return
	if Game.autotest:
		print("[mission] trigger %s at %.2f (stage %s)" % [id, Time.get_ticks_msec() / 1000.0, stage])
	logic.on_trigger(id)
	trigger_fired.emit(id)
	_follow(id)
	var s := def.stage(stage)
	if s == null or not (id in s.goals):
		return
	_met[id] = true
	for g in s.goals:
		if not _met.has(g):
			logic.on_progress(stage)
			return
	if s.next != "":
		enter_stage(s.next)


func _on_station_signal(...args: Array) -> void:
	fire(String(args[-1]))


## Queue the waves and checkpoints that follow `on`.
func _follow(on: String) -> void:
	for w in def.waves:
		if w.on != on:
			continue
		if w.delay <= 0.0:
			_run_wave(w)
		else:
			queue(w.delay, _run_wave.bind(w), w.label)
	for c in def.checkpoints:
		if c.on != on:
			continue
		if c.delay <= 0.0:
			_run_checkpoint(c)
		else:
			queue(c.delay, _run_checkpoint.bind(c), c.label)


func _run_wave(w: MissionWave) -> void:
	if w.only_in_game_state >= 0 and Game.state != w.only_in_game_state:
		return
	if w.only_in_stage != "" and stage != w.only_in_stage:
		return
	var at := place(w.order_at) if w.order != MissionWave.Order.NONE else Vector3.ZERO
	for id in w.units:
		var b := spawn(id)
		match w.order:
			MissionWave.Order.ALERT:
				b.call("alert_to", at)
			MissionWave.Order.HUNT:
				hunt(b, at)
			MissionWave.Order.HUNT_HUNTERS:
				if specs[id].hunt:
					hunt(b, at)


func _run_checkpoint(c: MissionCheckpoint) -> void:
	if c.only_in_stage != "" and stage != c.only_in_stage:
		return
	if c.respawn_marker != "":
		save_checkpoint(c.name, level.marker(c.respawn_marker))
	elif Game.player:
		save_checkpoint(c.name, _safe_xform(Game.player.global_transform))


func _process(delta: float) -> void:
	# Scripted events
	var i := 0
	while i < _events.size():
		var e: Array = _events[i]
		e[0] -= delta
		if e[0] <= 0.0:
			_events.remove_at(i)
			if Game.autotest:
				print("[mission] event %s fired at %.2f" % [e[2], Time.get_ticks_msec() / 1000.0])
			e[1].call()
		else:
			i += 1
	logic.process_always(delta)
	if not Game.is_active() or Game.player == null:
		return
	logic.process_active(delta)
	_stage_t += delta
	for t in def.triggers:
		if t.stage != stage:
			continue
		match t.kind:
			MissionTrigger.Kind.TIMER:
				if _stage_t >= t.seconds and not _timed.has(t.id):
					_timed[t.id] = true
					fire(t.id)
			MissionTrigger.Kind.AREA_HOLD:
				var p: Player = Game.player
				var a := level.area(t.area)
				if a and p.alive and a.overlaps_body(p):
					var held: float = _hold.get(t.id, 0.0) + delta
					_hold[t.id] = held
					if t.hold_text != "":
						Game.say(t.hold_text % maxf(0.0, t.seconds - held), 0.3)
					if held >= t.seconds:
						_hold[t.id] = 0.0
						fire(t.id)
				else:
					_hold[t.id] = 0.0
			MissionTrigger.Kind.UNITS_DOWN:
				if _timed.has(t.id):
					continue
				var seen := 0
				var down := 0
				for id in t.units:
					if bots.has(id):
						seen += 1
						if not alive(id):
							down += 1
				if seen > 0 and down == seen:
					_timed[t.id] = true
					fire(t.id)


## Run `cb` in `t` seconds of mission time (paused with the game, and gone
## with the scene: no coroutine can outlive a reload).
func queue(t: float, cb: Callable, label := "") -> void:
	_events.append([t, cb, label if label != "" else "%.1fs" % t])
	if Game.autotest:
		print("[mission] queued %s at %.2f (+%.1f s)" % [label, Time.get_ticks_msec() / 1000.0, t])


# ------------------------------------------------------------------ checkpoints
func _safe_xform(t: Transform3D) -> Transform3D:
	var p := director.snap(t.origin) + Vector3(0, 0.05, 0)
	var f := -t.basis.z
	f.y = 0.0
	return Transform3D(Basis.looking_at(f.normalized() if f.length() > 0.01 else Vector3.FORWARD, Vector3.UP), p)


func save_checkpoint(cp_name: String, respawn: Transform3D) -> void:
	var p: Player = Game.player
	if p == null or not p.alive or not Game.is_active():
		return
	var bl := []
	for id in bots:
		var b: Node3D = bots[id]
		if not unit_dead(b):
			var e := {"id": id, "pos": b.global_position, "dormant": b.get("dormant")}
			if b.has_method("save_unit"):
				e["unit"] = b.call("save_unit")
			bl.append(e)
	Game.checkpoint = {"name": cp_name, "stage": stage, "flags": flags.duplicate(true), "respawn": respawn,
		"loadout": p.loadout.duplicate(), "bots": bl, "stats": Game.stats.duplicate(), "elapsed": Game.elapsed(),
		"state": Game.state, "pending": false,
		"ammo": p.weapons.map(func(w): return [w.ammo, w.reserve]),
		"components": level.save_components(),
		"goals": _met.keys(),
		# The stage clock and the timer and unit-count triggers of this stage
		# that have already fired (M6.0, KNOWN_ISSUES D6): without them a
		# restart ran the stage's timers again from zero, and a timer that had
		# fired fired again, with its waves.
		"stage_t": _stage_t,
		"timed": _timed.keys(),
		# The operator as they stood, and the rooms whose power is cut.
		"player": p.save_state(),
		"cut_rooms": _cut_rooms()}
	Game.telemetry.checkpoint(cp_name)
	Game.say("CHECKPOINT - " + cp_name.to_upper(), 2.0)


## The wall breaker panels of the level (each cuts the power of one room).
func _room_breakers() -> Array:
	var out := []
	for b in level.find_children("*", "StaticBody3D", true, false):
		if b.has_method("restore_dead"):
			out.append(b)
	return out


## Rooms whose panel has been destroyed.
func _cut_rooms() -> Array:
	var out := []
	for b in _room_breakers():
		if b.dead:
			out.append(b.room)
	return out


## World state that must exist before the navmesh bake (doors, lights).
##
## Each object of the level restores itself from what it saved
## (Level.load_components). What belongs to no single object (navigation
## blockers, lighting states) is the mission logic's to put back.
func _apply_world(cp: Dictionary) -> void:
	flags = cp.flags.duplicate(true)
	_met.clear()
	for g in cp.get("goals", []):
		_met[g] = true
	# The stage clock goes on from where it stood; it only runs again once the
	# mission is in play (resume()). A checkpoint saved before M6.0 has neither
	# key: the clock then starts from zero, as it did.
	_stage_t = float(cp.get("stage_t", 0.0))
	_timed.clear()
	for t in cp.get("timed", []):
		_timed[t] = true
	level.load_components(cp.get("components", {}))
	# A room whose breaker panel was destroyed stays dark, and the panel stays
	# dead. (Lighting the mission itself controls is the logic's, below.)
	for b in _room_breakers():
		if b.room in cp.get("cut_rooms", []):
			b.restore_dead()
			Game.set_room_lit(b.room, false)
	logic.on_restore_world(cp)


func _restore_ammo(p: Player, saved: Array) -> void:
	for i in mini(saved.size(), p.weapons.size()):
		var w = p.weapons[i]
		var least: int = def.restore_min_ammo[i] if i < def.restore_min_ammo.size() else 0
		least = int(round(least * float(Difficulty.cur().ammo_floor)))
		w.ammo = clampi(saved[i][0], 0, w.stats.mag)
		w.reserve = clampi(saved[i][1], 0, int(w.def.reserve))
		if w.ammo + w.reserve < least:
			w.reserve = mini(int(w.def.reserve), least - w.ammo)
		w.ammo_changed.emit()


func _spawn_from_checkpoint() -> void:
	var cp: Dictionary = Game.checkpoint
	var respawn: Transform3D = cp.respawn
	for e in cp.bots:
		var id: String = e.id
		var pos: Vector3 = e.pos
		if pos.distance_to(respawn.origin) < 12.0:
			pos = specs[id].pos   # no unit waiting on top of the respawn point
		var b := spawn(id, pos, e.dormant)
		if b is Teslabot:
			(b as Teslabot)._sense_t = 3.0       # a moment of grace after the respawn
		else:
			b.call("grace", 3.0)
			if e.has("unit"):
				b.call("load_unit", e.unit)
		if specs[id].hunt and not e.dormant:
			hunt(b, respawn.origin)


## Called once the player exists, when the level was loaded for a restart
## from a checkpoint.
func resume() -> void:
	var cp: Dictionary = Game.checkpoint
	Game.begin_mission()
	Game.stats = cp.stats.duplicate()
	Game.start_time -= cp.elapsed
	_telemetry_begin(String(cp.name))
	logic.on_resume(cp)
	Game.set_state(cp.state)
	var p: Player = Game.player
	p.global_transform = cp.respawn
	p.set_loadout(cp.loadout)
	_restore_ammo(p, cp.get("ammo", []))
	p.load_state(cp.get("player", {}))
	stage = cp.stage
	logic.on_stage_resumed(stage)
	# A written objective returns silently; one the logic composes announces
	# itself, as it does whenever it changes.
	var s := def.stage(stage)
	if s and s.objective != "":
		show_objective(true)
	else:
		logic.refresh_objective(false)
	Game.checkpoint.pending = false
	Game.say("RESTARTED FROM CHECKPOINT - " + String(cp.name).to_upper(), 3.0)
	stage_changed.emit(stage)

# ------------------------------------------------------------------ local telemetry
## Hooks for the opt-in local telemetry (docs/TELEMETRY.md). Each does nothing
## unless the player turned recording on, and none can stop the game.
func _telemetry_begin(from_checkpoint: String) -> void:
	Game.telemetry.begin_attempt(def.id, Difficulty.level_name(), str(ProjectSettings.get_setting("application/config/version")), from_checkpoint, Game.stats, Game.now())


func _telemetry_stage(id: String) -> void:
	Game.telemetry.stage(id, Game.now())


func _on_game_state(s: int) -> void:
	if s == Game.State.FAILED:
		Game.telemetry.end_attempt("died", Game.stats, Game.now())


## The scene goes away with an attempt still open: a restart from a
## checkpoint, or the player left the mission (main menu, restart, quit).
func _exit_tree() -> void:
	var g = get_node_or_null("/root/Game")
	if g and g.telemetry.has_open_attempt():
		g.telemetry.end_attempt("restarted" if g.checkpoint.get("pending", false) else "abandoned", g.stats, g.now())
