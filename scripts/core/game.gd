extends Node
## Mission state, world events (noise), room lighting state and run statistics.

signal objective_changed(text: String, target: Vector3)
signal mission_state_changed(state: int)
signal noise(pos: Vector3, radius: float, source: Node)
signal hack_progress(value: float)
signal message(text: String, seconds: float)
signal notice(text: String, seconds: float)
signal request_loadout
signal reload_heard(pos: Vector3)

enum State { BRIEFING, INFILTRATE, HACK, EXTRACT, COMPLETE, FAILED, CORE }

var state := State.BRIEFING
var player: Node = null
var director: Node = null
var objective_text := ""
var objective_pos := Vector3.ZERO
var rooms := {}            # name -> {aabb: AABB, lit: bool, lights: Array}
var stats := {}
var start_time := 0.0
var autotest := false
var emergency := false     # relay countermeasures active (red lighting, alarm)
var checkpoint := {}       # survives scene reloads; filled by Mission
var selected_mission := ""  # MissionDef path chosen in the main menu; "" = the game scene's own
## What a mission hands to the one that continues it ("to": that mission's
## id, and whatever its script wrote). Kept across a restart of the second
## mission; the main menu clears it.
var carry := {}
## The story being played (StoryDef), or null for a mission on its own, and the
## chapter it has come to. Set by the main menu; kept across a restart.
var story: Resource = null
var chapter := 0
## How each level was left (StoryMemory): level scene -> what is remembered.
var world := {}
var _obscured := {}        # room -> time (s) until which it is filled with steam
var _clock := 100.0        # simulated seconds; see now(). Starts well above zero: "never" is a negative time in several timers
## Local gameplay telemetry (docs/TELEMETRY.md): records nothing unless the
## player opted in. Outlives scene reloads, like the checkpoint.
var telemetry := Telemetry.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	autotest = "--autotest" in OS.get_cmdline_user_args() or "--bench" in OS.get_cmdline_user_args()
	reset_stats()
	telemetry.enabled = Settings.telemetry_enabled


func reset_stats() -> void:
	stats = {"shots": 0, "hits": 0, "kills": 0, "head_hits": 0, "core_hits": 0, "core_kills": 0, "damage_taken": 0, "time": 0.0}


func begin_mission() -> void:
	reset_stats()
	start_time = now()
	emergency = false
	_obscured.clear()
	set_state(State.INFILTRATE)


func is_active() -> bool:
	return state in [State.INFILTRATE, State.HACK, State.EXTRACT, State.CORE]


# --- Steam / smoke ----------------------------------------------------------
func obscure_room(name: String, seconds: float) -> void:
	_obscured[name] = now() + seconds


func room_obscured(name: String) -> bool:
	return name != "" and _obscured.get(name, 0.0) > now()


func set_state(s: int) -> void:
	state = s
	mission_state_changed.emit(s)


func set_objective(text: String, pos: Vector3, quiet := false) -> void:
	var changed := text != objective_text
	objective_text = text
	objective_pos = pos
	objective_changed.emit(text, pos)
	if changed and not quiet:
		Sfx.play("ui_objective", -6.0, 0.0)


## The time of the simulation, in seconds: it advances with the physics ticks
## and stands still while the game is paused. Everything that happens in the
## world (the mission clock, the units' timers, doors, steam) is timed by it,
## so a pause costs the player nothing and gives the units nothing.
func now() -> float:
	return _clock


func _physics_process(delta: float) -> void:
	if not get_tree().paused:
		_clock += delta


func elapsed() -> float:
	return now() - start_time


func emit_noise(pos: Vector3, radius: float, source: Node = null) -> void:
	noise.emit(pos, radius, source)


func say(text: String, seconds := 3.0) -> void:
	message.emit(text, seconds)


## A word from the game itself (a checkpoint), in a corner: it does not cut short
## what somebody is saying.
func note(text: String, seconds := 3.0) -> void:
	notice.emit(text, seconds)


# --- Rooms -----------------------------------------------------------------
func add_room(name: String, aabb: AABB) -> void:
	rooms[name] = {"aabb": aabb, "lit": true, "lights": []}


func room_at(p: Vector3) -> String:
	for n in rooms:
		if rooms[n].aabb.has_point(p):
			return n
	return ""


func is_lit(p: Vector3) -> bool:
	var r := room_at(p)
	return r == "" or rooms[r].lit


func set_room_lit(name: String, lit: bool) -> void:
	if not rooms.has(name):
		return
	rooms[name].lit = lit
	for l in rooms[name].lights:
		if is_instance_valid(l):
			l.visible = lit
