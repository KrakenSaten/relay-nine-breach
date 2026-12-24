extends MissionScript
## ARRIVAL, the first chapter of the story. Harald walks up to Relay Station
## Nine on the third day without contact, and nobody is there. Then somebody is.
##
##   OUTSIDE   from the helicopter through the storm door
##   LOOK      the radio room and the observation gallery, in either order
##   KNOCK     the quarters are locked from the inside; the lock is turned
##   QUARTERS  two lie on the mess floor, two in the bunk room, all quite still
##   FIRST     the one Harald tries to wake gets up
##   SEND      so do the others; the distress signal, from the gallery
##   DOWN      the channel is held from below: Freight Lift 2
##
## Until FIRST nothing is hostile and nothing says that it will be. The four in the
## quarters sleep through any quiet noise (Infected.deaf); a shot or a knife
## wakes them early, and the chapter goes on from there.
##
## The level is the one of SURFACE, before the lights go out. What belongs to
## that mission is switched off here at run time. What is left in the pistol, and
## the bottles, go down in the lift (Game.carry).

const OUTSIDE := "outside"
const LOOK := "look"
const KNOCK := "knock"
const QUARTERS := "quarters"
const FIRST := "first"
const SEND := "send"
const DOWN := "down"
const DONE := "done"

const Surface := preload("res://scenes/levels/surface_station/surface_mission.gd")
const Horde := preload("res://scripts/outbreak/horde.gd")
const BottleKit := preload("res://scripts/outbreak/bottle_kit.gd")
const HoldStation := preload("res://scripts/level/objects/hold_station.gd")
const STORM_DOOR := "S7"
const QUARTERS_DOOR := "S6"
const ROOF_DOOR := "S5"
## What has to be looked at, and the station that shows the way there.
const PLACES := {"radio": "generator", "gallery": "transmitter"}
## Who lies in the quarters. The first of them is the one that is touched.
const LYING := ["bunk/2", "bunk/1", "mess/2", "mess/1"]
## s after the first one is dealt with, until each of the others gets up.
const FOLLOW := [0.5, 4.0, 9.0]
## s the first encounter lasts at most before the chapter moves on.
const FIRST_TIME := 12.0
## Nothing has been typed for two days.
const LOGS := {
	"ARRIVALS LOG": ["DAY 1, 21:50: Storm coming. Thirty-four researchers and the technical crew, all accounted for.", "SESSION LOCKED. Last key pressed 51 hours ago."],
	"RADIO LOG": ["SESSION LOCKED. Last key pressed 49 hours ago.", "LINE 1: 41 missed calls."],
	"WATCH LOG": ["SESSION LOCKED. Last key pressed 50 hours ago."],
	"MESS NOTICE": ["SESSION LOCKED. Last key pressed 48 hours ago."],
}

var horde: Horde
var _lift: Node
var _knock: Node
var _touch: Node
var _room := ""
var _first_t := 0.0


func setup() -> void:
	level.player_start = level.marker("story/start")
	level.door(STORM_DOOR).set_locked(false)
	level.door(QUARTERS_DOOR).set_locked(true, "QUARTERS - LOCKED FROM THE INSIDE")
	for d in [STORM_DOOR, QUARTERS_DOOR, ROOF_DOOR]:
		level.nav_block_door(d)
	for id in ["generator", "transmitter", "crank", "snowcat"]:
		level.station(id).active = false
	for n in level.find_children("*", "StaticBody3D", true, false):
		if "pistol_max" in n:              # nothing to stock up on before anything has happened
			n.active = false
		elif "lines" in n and LOGS.has(n.title):
			var text: Array[String] = []
			text.assign(LOGS[n.title])
			n.lines = text
	_lift = _spot("[HOLD F] TAKE FREIGHT LIFT 2 DOWN", 1.5, Vector3(1.8, 1.8, 0.12), level.marker("story/lift"), "lift")
	_knock = _spot("[HOLD F] KNOCK", 1.0, Vector3(1.3, 1.9, 0.12), level.marker("story/knock"), "knocked")
	for r in Game.rooms:
		Game.set_room_lit(r, true)
	if runner.main.env:
		Surface.air(runner.main.env, true)


## A place to hold the use key at. It is looked at, not run into.
func _spot(prompt: String, secs: float, size: Vector3, at: Transform3D, trigger: String) -> Node:
	var s := HoldStation.new()
	s.prompt = prompt
	s.hold_time = secs
	s.silent = true
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	s.add_child(cs)
	level.add_child(s)
	_offer(s, false)
	s.global_transform = at
	s.done.connect(func(): runner.fire(trigger))
	return s


## One that is not in use lets the eye through to what is behind it.
func _offer(s: Node, on: bool) -> void:
	s.active = on
	s.collision_layer = 1 << 4 if on else 0


# ------------------------------------------------------------------ population
func on_spawn() -> void:
	Game.player.camera.far = Surface.FAR
	if not runner.restoring:
		for w in Game.player.weapons:
			if w.id == "pistol":
				w.ammo = int(runner.def.tunable("start_rounds", 12.0))
				w.reserve = 0
				w.ammo_changed.emit()
	horde = Horde.new()
	horde.name = "Horde"
	add_child(horde)
	horde.setup(runner.director, Surface.PASSAGES)
	Horde.Infected.set_cold(1.0)
	horde.masking = {"gallery": 0.7, "yard": 0.5}
	if not flags.open:
		horde.sealed.append_array(["mess", "bunk"])
	var known := {}
	if runner.restoring:
		for e in flags.population:
			known[e.id] = e
	for i in LYING.size():
		var id: String = LYING[i]
		if runner.restoring and not known.has(id):
			continue                        # it was dead
		var at := level.spawn_point(id)
		var asleep := true
		var pos: Vector3 = at.pos
		if runner.restoring:
			asleep = known[id].asleep
			var was: Vector3 = known[id].pos
			if asleep or was.distance_to(Game.checkpoint.respawn.origin) > 8.0:
				pos = was
		var b := horde.add(id, pos, at.face, asleep, i, runner.main)
		b.deaf = asleep
		b.wash()
		if not asleep:
			b.grace(3.0)
	Game.player.at_ease = not flags.met
	if flags.met:
		BottleKit.install(runner, "bottle")
	_touch = _spot("[HOLD F] SHAKE THE SHOULDER", 0.8, Vector3(1.9, 0.9, 1.9), Transform3D(Basis.IDENTITY, level.spawn_point(LYING[0]).pos + Vector3.UP * 0.35), "found")


func on_save() -> void:
	flags.population = horde.save()


func on_restore_world(_cp: Dictionary) -> void:
	if flags.open:
		level.nav_unblock_door(QUARTERS_DOOR)


# ------------------------------------------------------------------ flow
func on_trigger(id: String) -> void:
	match id:
		"knocked":
			_answer_door()
		"found":
			_wake_first()
		"sent":
			Sfx.play("key_deny", -4.0, 0.0)
			Game.emit_noise((level.station("transmitter") as Node3D).global_position, 18.0, Game.player)


func on_stage_entered(stage: String) -> void:
	_stations(stage)
	match stage:
		OUTSIDE:
			Game.stats["takedowns"] = 0
			Game.say("No tracks but mine. The lights are on.", 4.0)
		LOOK:
			Game.say("Hello? ... Coats on the hooks. Nobody has gone out in this.", 5.0)
			refresh_objective()
		KNOCK:
			runner.queue(5.5, func():
				Game.say("That leaves the quarters. They must be in there, all of them.", 4.5), "hint_knock")
		SEND:
			runner.queue(1.0, func():
				Game.say("That was no fever. ... Somebody has to know about this. The transmitter, in the gallery.", 5.5), "hint_send")
			_wake_others()
		DOWN:
			Game.say("CHANNEL HELD BY RELAY NINE. RELEASE FROM SUBSTATION 9-B ONLY.", 5.0)
			runner.queue(5.5, func():
				Game.say("Held? By whom? ... Then I go down and let go of it myself. Freight Lift 2.", 5.0), "hint_lift")
		DONE:
			Sfx.play_3d("lift_call", _lift.global_position, 0.0, 0.0, 6.0)
			_hand_over()


func on_stage_resumed(stage: String) -> void:
	_stations(stage)
	if stage in [SEND, DOWN]:
		_wake_others()                      # those who had not got up yet


## What can be used in a stage.
func _stations(stage: String) -> void:
	_offer(_knock, stage == KNOCK)
	_offer(_touch, stage == QUARTERS)
	_offer(_lift, stage == DOWN)
	level.station("transmitter").active = stage == SEND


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


func process_active(delta: float) -> void:
	var p: Player = Game.player
	if p == null:
		return
	var r := Game.room_at(p.global_position + Vector3.UP * 0.5)
	if r != "" and r != _room:
		_room = r
		_enter(r)
	if runner.stage != OUTSIDE and not flags.shut and _room != "yard":
		_shut_storm_door(p)
	match runner.stage:
		QUARTERS:
			# A shot, or the knife: they do not wait to be touched.
			if horde.living().size() < LYING.size() or horde.living().any(func(b): return b.state != Horde.Infected.S.SLEEP):
				runner.fire("found")
		FIRST:
			_first_t += delta
			if not _alive(LYING[0]) or _first_t > FIRST_TIME:
				runner.fire("first_over")


func _alive(id: String) -> bool:
	return horde.by_id.has(id) and is_instance_valid(horde.by_id[id]) and not horde.by_id[id].is_dead()


func _enter(r: String) -> void:
	if runner.stage == OUTSIDE and r == "arrival":
		runner.fire("inside")
	elif runner.stage == LOOK and PLACES.has(r) and not (r in flags.seen):
		flags.seen.append(r)
		Game.say("The phones are off the hook. All of them. The relay hums on." if r == "radio" else "A pane is gone, and there is snow on the floor. Nobody has swept it up.", 5.0)
		runner.fire(r + "_seen")
		refresh_objective()
	elif runner.stage == QUARTERS and r == "mess":
		Game.say("Two on the floor. Cold as the concrete. ... Who turned the lock?", 5.0)
	elif runner.stage == QUARTERS and r == "bunk":
		Game.say("There is one by the bunk. Hey. Can you hear me?", 4.0)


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
	runner.queue(4.0, func():               # what Harald was saying first
		Game.say("The storm took the door, and the lock has dropped. I will need a key to get out that way.", 4.5), "hint_door")


## Three knocks. A while, and then the lock is turned from the other side.
func _answer_door() -> void:
	var d := level.door(QUARTERS_DOOR)
	var at := d.global_position + Vector3(0.0, 1.3, -0.7)
	for i in 3:
		runner.queue(0.35 * i, func(): Sfx.play_3d("impact_metal", at, -9.0, 0.03, 5.0, 0.75), "knock")
	runner.queue(5.0, func():
		flags.open = true
		d.set_locked(false)
		level.nav_unblock_door(QUARTERS_DOOR)
		level.rebake()
		horde.sealed.clear()
		Sfx.play_3d("bolt", at, 0.0, 0.0, 5.0, 0.8)
		runner.fire("unlocked"), "unlock")


# ------------------------------------------------------------------ those in the quarters
func _wake_first() -> void:
	flags.met = true
	Game.player.at_ease = false
	_first_t = 0.0
	BottleKit.install(runner, "bottle")
	if _alive(LYING[0]):
		Game.say("You are ice cold. You -", 2.0)
		horde.by_id[LYING[0]].rouse(Game.player.global_position, 6.0, 0.5)


## The others get up one after another. They have not seen anybody yet.
func _wake_others() -> void:
	for i in FOLLOW.size():
		var id: String = LYING[i + 1]
		runner.queue(FOLLOW[i], func():
			if _alive(id):
				horde.by_id[id].get_up(), "wake_" + id)


## What goes down in the lift with the player.
func _hand_over() -> void:
	var p: Player = Game.player
	for w in p.weapons:
		if w.id == "pistol":
			StoryMemory.remember(runner, horde)
			Game.carry = {"to": "story_sickbay", "rounds": w.ammo + w.reserve, "bottles": maxi(p.bottles, 0)}
