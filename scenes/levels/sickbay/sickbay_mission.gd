extends MissionScript
## THE SICK BAY: Freight Lift 2 stops half way down, on the floor where the first
## who fell ill were nursed. Those who were still well hung blankets on the walls
## and took off their shoes, because sound is what wakes them.
##
##   LOOK   the lift has no current: the doctor's log says why
##   FUSE   its fuse lies on the far side of the sick bay, among nine who sleep
##   PLANT  put it back, in the plant room. It goes in with a bang
##   LIFT   back to the lift, and on down
##
## The rules are those of NIGHT SHIFT (Horde). Most of them sleep here: the floor is
## meant to be crossed quietly, and it can be crossed without a shot.
##
## In the story it follows ARRIVAL and hands on to the way down: Game.carry is read
## here and written again.

const ID := "story_sickbay"
const LOOK := "look"
const FUSE := "fuse"
const PLANT := "plant"
const LIFT := "lift"
const DONE := "done"

const Horde := preload("res://scripts/outbreak/horde.gd")
const Grade := preload("res://scripts/outbreak/night_grade.gdshader")
const FusePickup := preload("res://scripts/outbreak/fuse_pickup.gd")
const BottleKit := preload("res://scripts/outbreak/bottle_kit.gd")
## On the battery supply until the fuse is in. After that everything is lit.
const LIT := ["lobby", "hallway", "doctor", "plant"]
## What a quiet noise is worth between walls hung with blankets.
const PADDED := {"hallway": 0.8, "ward": 0.85}

var horde: Horde
var _room := ""


func setup() -> void:
	StoryMemory.restore_level(runner)
	_lighting()
	# Vignette and grain, as in the other missions of the outbreak.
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
	horde = Horde.new()
	horde.name = "Horde"
	add_child(horde)
	horde.setup(runner.director, [])
	horde.masking = PADDED.duplicate()
	var bodies := StoryMemory.lay_bodies(runner, horde, runner.main)
	var posts := level.find_children("*", "Marker3D", true, false).filter(func(n): return n is SpawnPoint and n.id != "")
	horde.gore.dress(posts.map(func(p): return [p.global_position, p.group == "sleeper"]))
	var known := {}
	if runner.restoring:
		for e in flags.population:
			known[e.id] = e
	var back: Vector3 = Game.checkpoint.respawn.origin if runner.restoring else Vector3.ZERO
	for i in posts.size():
		var post: SpawnPoint = posts[i]
		if post.id in bodies:
			continue
		var pos := post.global_position
		var asleep := post.group == "sleeper"
		if runner.restoring:
			if not known.has(post.id):
				continue                    # it was dead
			asleep = known[post.id].asleep
			var was: Vector3 = known[post.id].pos
			if asleep or was.distance_to(back) > 10.0 or was.distance_to(back) > pos.distance_to(back):
				pos = was
		var b := horde.add(post.id, pos, post.facing, asleep, i % 4, runner.main)
		if runner.restoring:
			b.grace(3.0)
	if not runner.restoring:
		_equip()
	if not flags.fuse:
		var f := FusePickup.new()
		f.taken.connect(_take_fuse)
		level.add_child(f)
		f.global_transform = level.marker("fuse")
	BottleKit.install(runner, "bottle")


## Also by somebody who went straight in, without asking the doctor first.
func _take_fuse() -> void:
	if runner.stage == LOOK:
		runner.fire("log_read")
	runner.fire("fuse_taken")


## From ARRIVAL: what was left, but never less than six rounds.
func _equip() -> void:
	var from: Dictionary = Game.carry if Game.carry.get("to", "") == ID else {}
	var gun := _pistol()
	var rounds := maxi(int(runner.def.tunable("start_rounds", 6.0)), int(from.get("rounds", 0)))
	gun.ammo = mini(rounds, int(gun.stats.mag))
	gun.reserve = rounds - gun.ammo
	gun.ammo_changed.emit()
	if from.has("bottles"):
		Game.player.bottles = int(from.bottles)


func _pistol() -> Weapon:
	for w in Game.player.weapons:
		if w.id == "pistol":
			return w
	return null


func on_save() -> void:
	flags.population = horde.save()


func on_restore_world(_cp: Dictionary) -> void:
	_lighting()


# ------------------------------------------------------------------ flow
func on_trigger(id: String) -> void:
	match id:
		"fuse_taken":
			flags.fuse = true
			Sfx.play("suppressor_fit", -8.0, 0.0)
		"fuse_in":
			_current()


func on_stage_entered(stage: String) -> void:
	_stations(stage)
	match stage:
		LOOK:
			Game.stats["takedowns"] = 0
			Game.say("This is not the bottom. The panel is dead.", 4.0)
			runner.queue(5.0, func():
				Game.say("The sick bay. Blankets on the walls ... to keep what out? Or in?", 4.5), "hint_blankets")
		FUSE:
			Game.say("They nursed them here. Until there was nobody left to do it.", 4.5)
			runner.queue(5.5, func():
				Game.say("On my knees, then. Not a sound.", 3.5), "hint_quiet")
		PLANT:
			Game.say("I have it. The box is in the plant room, at the far end of the passage.", 4.5)
		LIFT:
			runner.queue(1.5, func():
				Game.say("That was heard. The lift. Now.", 3.5), "hint_lift")
		DONE:
			Sfx.play_3d("lift_call", level.station("lift").global_position + Vector3.UP, 0.0, 0.0, 6.0)
			StoryMemory.remember(runner, horde)
			var gun := _pistol()
			Game.carry = {"to": "silent_outbreak_night_shift", "rounds": gun.ammo + gun.reserve, "bottles": maxi(Game.player.bottles, 0)}


func on_stage_resumed(stage: String) -> void:
	_stations(stage)


## What can be used in a stage.
func _stations(stage: String) -> void:
	level.station("fuse_box").active = stage == PLANT
	level.station("lift").active = stage == LIFT


func process_active(_delta: float) -> void:
	if Game.player == null:
		return
	if runner.stage == LOOK and level.station("doctor_log")._read:
		runner.fire("log_read")
	var r := Game.room_at(Game.player.global_position + Vector3.UP * 0.5)
	if r == "" or r == _room:
		return
	_room = r
	if r == "ward" and runner.stage == LOOK and not flags.warned:
		flags.warned = true
		Game.say("They are all asleep. Let them be.", 3.5)
	elif r == "store" and not flags.phones:
		flags.phones = true
		Game.say("Telephones. Somebody has carried them all down here, so that none of them would ring.", 5.0)


## The fuse is in: a bang that carries through the plant and the passage, and light
## in every room.
func _current() -> void:
	flags.current = true
	var box := level.station("fuse_box")
	box.throw_now()
	Sfx.play_3d("breaker_close", box.global_position + Vector3.UP * 1.3, 2.0, 0.0, 9.0)
	Sfx.play("breaker_hum_rise", -6.0, 0.0)
	_lighting()
	Game.emit_noise(box.global_position, 40.0, Game.player)


func _lighting() -> void:
	var cut: Array = runner._cut_rooms()
	for r in Game.rooms:
		Game.set_room_lit(r, not (r in cut) and (flags.current or r in LIT))
	var e: Environment = runner.main.env
	if e == null:
		return
	e.ambient_light_energy = 0.30 if flags.current else 0.18
	e.ambient_light_color = Color(0.20, 0.23, 0.26) if flags.current else Color(0.15, 0.20, 0.27)
	e.volumetric_fog_density = 0.03
	e.volumetric_fog_albedo = Color(0.70, 0.75, 0.78)
	e.adjustment_saturation = 0.80
	e.adjustment_contrast = 1.10
