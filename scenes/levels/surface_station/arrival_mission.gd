extends MissionScript
## ARRIVAL, the first chapter of the story. Harald walks up to Relay Station
## Nine on the third day without contact. Nobody is there, and nothing
## happens: no population, no fight. What is wrong is only to be seen.
##
##   OUTSIDE  from the helicopter through the storm door
##   LOOK     the radio room and the observation gallery, in either order
##   DOWN     Freight Lift 2
##
## The level is the one of SURFACE, before the lights go out. What belongs to
## that mission is switched off here at run time. The quarters are locked from
## the inside: those who are in there are met later.

const OUTSIDE := "outside"
const LOOK := "look"
const DOWN := "down"
const DONE := "done"

const Surface := preload("res://scenes/levels/surface_station/surface_mission.gd")
const HoldStation := preload("res://scripts/level/objects/hold_station.gd")
const STORM_DOOR := "S7"
const QUARTERS_DOOR := "S6"
## What has to be looked at, and the station that shows the way there.
const PLACES := {"radio": "generator", "gallery": "transmitter"}
## Nothing has been typed for two days.
const LOGS := {
	"ARRIVALS LOG": ["DAY 1, 21:50: Storm coming. Thirty-four researchers and the technical crew, all accounted for.", "SESSION LOCKED. Last key pressed 51 hours ago."],
	"RADIO LOG": ["SESSION LOCKED. Last key pressed 49 hours ago.", "LINE 1: 41 missed calls."],
	"WATCH LOG": ["SESSION LOCKED. Last key pressed 50 hours ago."],
}

var _lift: Node
var _room := ""


func setup() -> void:
	level.player_start = level.marker("story/start")
	level.door(STORM_DOOR).set_locked(false)
	level.door(QUARTERS_DOOR).set_locked(true, "QUARTERS - LOCKED FROM THE INSIDE")
	for id in ["generator", "transmitter", "crank", "snowcat"]:
		level.station(id).active = false
	for n in level.find_children("*", "StaticBody3D", true, false):
		if "pistol_max" in n:              # nothing to stock up on before anything has happened
			n.active = false
		elif "lines" in n and LOGS.has(n.title):
			var text: Array[String] = []
			text.assign(LOGS[n.title])
			n.lines = text
	_lift = HoldStation.new()
	_lift.prompt = "[HOLD F] TAKE FREIGHT LIFT 2 DOWN"
	_lift.active = false
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.8, 1.8, 0.12)
	cs.shape = bs
	_lift.add_child(cs)
	level.add_child(_lift)
	_lift.collision_layer = 1 << 4         # looked at, not run into
	_lift.global_transform = level.marker("story/lift")
	_lift.done.connect(func(): runner.fire("lift"))
	for r in Game.rooms:
		Game.set_room_lit(r, true)
	if runner.main.env:
		Surface.air(runner.main.env, true)


func on_spawn() -> void:
	Game.player.camera.far = Surface.FAR
	for w in Game.player.weapons:
		if w.id == "pistol":
			w.ammo = int(runner.def.tunable("start_rounds", 12.0))
			w.reserve = 0
			w.ammo_changed.emit()


func on_stage_entered(stage: String) -> void:
	match stage:
		OUTSIDE:
			Game.say("No tracks but mine. The lights are on.", 4.0)
		LOOK:
			Game.say("Hello? ... Coats on the hooks. Nobody has gone out in this.", 5.0)
			refresh_objective()
		DOWN:
			_lift.active = true
			runner.queue(4.5, func():
				Game.say("The night shift works below. The lift is up here, with its gate open.", 5.0), "hint_lift")
		DONE:
			Sfx.play_3d("lift_call", _lift.global_position, 0.0, 0.0, 6.0)


func refresh_objective(quiet := false) -> void:
	if runner.stage != LOOK or Game.player == null:
		return
	var at: Vector3 = Game.player.global_position
	var mark := Vector3.ZERO
	var best := INF
	for r in PLACES:
		var p: Vector3 = (level.station(PLACES[r]) as Node3D).global_position
		if not (r in flags.seen) and p.distance_to(at) < best:
			best = p.distance_to(at)
			mark = p
	Game.set_objective("LOOK FOR THE STAFF %d/%d: RADIO ROOM, OBSERVATION GALLERY" % [flags.seen.size(), PLACES.size()], mark, quiet)


func process_active(_delta: float) -> void:
	var p: Player = Game.player
	if p == null:
		return
	var r := Game.room_at(p.global_position + Vector3.UP * 0.5)
	if r != "" and r != _room:
		_room = r
		_enter(r)
	if runner.stage != OUTSIDE and not flags.shut and _room != "yard":
		_shut_storm_door(p)


func _enter(r: String) -> void:
	if runner.stage == OUTSIDE and r == "arrival":
		runner.fire("inside")
	elif runner.stage == LOOK and PLACES.has(r) and not (r in flags.seen):
		flags.seen.append(r)
		Game.say("The phones are off the hook. All of them. The relay hums on." if r == "radio" else "A pane is gone, and there is snow on the floor. Nobody has swept it up.", 5.0)
		runner.fire(r + "_seen")
		refresh_objective()


## The storm takes the door once the player is well inside.
func _shut_storm_door(p: Player) -> void:
	var d := level.door(STORM_DOOR)
	if p.global_position.distance_to(d.global_position) < 4.0:
		return
	flags.shut = true
	d.target = 0.0
	d.speed = 6.0
	d.set_locked(true, "YARD - STORM LOCK, KEY NEEDED")
	Sfx.play_3d("door_breach", d.global_position + Vector3.UP, -8.0, 0.05, 8.0)
	runner.queue(1.5, func():
		Game.say("The storm took the door, and the lock has dropped. I will need a key to get out that way.", 4.5), "hint_door")
