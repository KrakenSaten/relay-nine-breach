extends RefCounted
## The story (StoryDef), driven by the autopilot (validation builds only).
## Needs no GPU and runs headless in CI:
##
##   --rv_story   walks the chain of chapters the way the game does it, one
##                scene load for each. The first three chapters are played through, the
##                third with a restart from its checkpoint at the core; of the last
##                the start is checked: what the player brought along, and what the
##                station remembers.

const Infected := preload("res://scripts/outbreak/infected.gd")
const BottlePickup := preload("res://scripts/outbreak/bottle_pickup.gd")
const FusePickup := preload("res://scripts/outbreak/fuse_pickup.gd")
const STORY := "res://scenes/story/story.tres"
const SAVE := "user://story_test.sav"
const PHASE := "rv_story_phase"

var ap
var main
var player: Player
var m: MissionRunner


func _init(autopilot) -> void:
	ap = autopilot
	main = ap.main
	player = ap.player
	m = main.mission


func req(name: String, ok: bool, detail := "") -> bool:
	return ap.require(name, ok, detail, false)


func story() -> void:
	match int(Game.get_meta(PHASE, 0)):
		0:
			_definition()
		1:
			await _arrival()
		2:
			await _sickbay()
		3:
			await _night()
		4:
			await _core()
		5:
			_surface()


## On to the next scene; the autopilot of that scene goes on with the test.
func _go(phase: int, change: Callable) -> void:
	Game.set_meta(PHASE, phase)
	Game.set_meta("rv_reload_pending", true)
	change.call()


func _definition() -> void:
	ap.L("STORY: the definition")
	var s := load(STORY) as StoryDef
	if not req("the story loads", s != null and s.chapters.size() == 4, "" if s == null else str(s.chapters.size())):
		return
	for c in s.chapters:
		var def := (load(c.mission) as MissionDef) if ResourceLoader.exists(c.mission) else null
		if req("chapter %s loads" % c.mission.get_file(), def != null):
			req("chapter '%s' has no problems" % def.id, def.problems().is_empty(), ", ".join(def.problems()))
	# This run writes a file of its own.
	StorySave.test_path = SAVE
	StorySave.clear()
	req("nothing is saved to begin with", StorySave.read().is_empty())
	Game.story = s
	Game.chapter = 0
	Game.selected_mission = s.chapters[0].mission
	_go(1, func(): main.get_tree().reload_current_scene())


func _opening(own: bool) -> void:
	var cards := StoryDef.opening(m.def)
	req("chapter %d opens with %s cards" % [Game.chapter + 1, "the story's" if own else "the mission's own"],
		not cards.is_empty() and (cards == Game.story.chapters[Game.chapter].cards) == own, "%d cards" % cards.size())


func _pistol() -> Weapon:
	for w in player.weapons:
		if w.id == "pistol":
			return w
	return null


func _walk_to(at: Vector3) -> void:
	player.global_position = main.director.snap(at) + Vector3.UP * 0.05
	await ap._wait(0.6)


## Hold the use key at a station until it is done.
func _hold(station: Node) -> void:
	for i in 60:
		if station.hold(player, 0.1) >= 1.0:
			break
	await ap._wait(0.2)


func _until(true_when: Callable, secs: float) -> void:
	var t := 0.0
	while t < secs and not true_when.call():
		await ap._wait(0.1)
		t += 0.1


func _arrival() -> void:
	ap.L("STORY: chapter 1")
	var problems: PackedStringArray = Game.get_meta("mission_problems", PackedStringArray())
	if not req("chapter 1 is the arrival, and fits its level", m.def.id == "story_arrival" and problems.is_empty(), "%s %s" % [m.def.id, "; ".join(problems)]):
		return
	_opening(true)
	await ap._wait(0.5)
	req("it begins out in the yard", Game.room_at(player.global_position + Vector3.UP * 0.5) == "yard" and m.stage == "outside", "%s, stage %s" % [player.global_position, m.stage])
	var horde = m.logic.horde
	var S := Infected.S
	req("four lie still behind a locked door, and nobody else is there", horde.living().size() == 4 and horde.living().all(func(b): return b.state == S.SLEEP and b.room() in ["mess", "bunk"])
		and m.level.door("S6").locked and player.get_tree().get_nodes_in_group("teslabot").is_empty(), str(horde.living().map(func(b): return [b.spawn_id, b.room(), b.state])))
	req("nothing points them out as enemies", player.at_ease)
	req("the chapter has its name", StoryDef.chapter_line() == "CHAPTER 1  ·  ARRIVAL", StoryDef.chapter_line())
	req("twelve rounds", _pistol().ammo + _pistol().reserve == 12, "%d + %d" % [_pistol().ammo, _pistol().reserve])
	req("the storm door can be opened", not m.level.door("S7").locked)
	req("the lift waits until the station has been looked at", not m.logic._lift.active and m.logic._lift.collision_layer == 0)
	await _walk_to(m.level.marker("player_start").origin)
	req("inside: look for the staff", m.stage == "look", m.stage)
	req("the storm has shut the door", m.level.door("S7").locked and not m.level.door("S7").is_open())
	await _walk_to(m.level.marker("respawn/power").origin)
	req("the radio room is seen", m.flags.seen == ["radio"] and m.stage == "look", "%s, stage %s" % [m.flags.seen, m.stage])
	await _walk_to(m.level.spawn_point("gallery/1").pos)
	req("the gallery is seen; the quarters are left", m.flags.seen == ["radio", "gallery"] and m.stage == "knock", "%s, stage %s" % [m.flags.seen, m.stage])
	# The knock, and the answer.
	await _hold(m.logic._knock)
	await _until(func(): return m.stage == "quarters", 9.0)
	req("the lock is turned from the inside", m.stage == "quarters" and not m.level.door("S6").locked, m.stage)
	req("nothing invisible is left in front of the door", m.logic._knock.collision_layer == 0)
	await _until(func(): return Game.checkpoint.get("stage", "") == "quarters", 4.0)
	req("a checkpoint is kept there", Game.checkpoint.get("stage", "") == "quarters" and Game.checkpoint.get("flags", {}).get("population", []).size() == 4)
	var first = horde.by_id["bunk/2"]
	await _walk_to(first.global_position + Vector3(1.2, 0.0, 0.0))
	Game.emit_noise(player.global_position, 12.0, player)
	await ap._wait(0.3)
	req("a quiet noise wakes none of them", m.stage == "quarters" and horde.living().all(func(b): return b.state == S.SLEEP))
	await _hold(m.logic._touch)
	await _until(func(): return first.state != S.SLEEP, 3.0)
	req("the one that is touched gets up", m.stage == "first" and first.state in [S.RISE, S.CHASE], "stage %s, state %s" % [m.stage, S.keys()[first.state]])
	req("now there are bottles to throw, and the player knows", player.bottles == 0 and not player.at_ease)
	first.take_damage(500.0, "head", first.eye_pos(), Vector3.FORWARD, Vector3.BACK, player)
	await _until(func(): return m.stage == "send", 3.0)
	req("the first one down: send the signal", first.is_dead() and m.stage == "send", m.stage)
	await _until(func(): return horde.living().all(func(b): return b.state != S.SLEEP), 14.0)
	req("the others get up one after another", horde.living().size() == 3 and horde.living().all(func(b): return b.state != S.SLEEP), str(horde.living().map(func(b): return S.keys()[b.state])))
	await _hold(m.level.station("transmitter"))
	req("no channel: the lift is the way", m.stage == "down" and m.logic._lift.active, m.stage)
	await _until(func(): return Game.checkpoint.get("stage", "") == "down", 4.0)
	req("the checkpoint does not cut the answer short", main.hud.msg_lbl.text.begins_with("CHANNEL HELD") and main.hud.note_lbl.text.begins_with("CHECKPOINT"), "'%s' / '%s'" % [main.hud.msg_lbl.text, main.hud.note_lbl.text])
	# What the station should remember: a bottle, a door, and who is dead.
	var lying := m.level.get_children().filter(func(n): return n.get_script() == BottlePickup)
	if req("bottles stand about", not lying.is_empty()):
		lying[0].interact(player)
	Game.set_meta("rv_story_bottle", m.flags.bottles_taken.duplicate())
	Game.set_meta("rv_story_body", first.global_position)
	if not m.level.door("S1").is_open():
		m.level.door("S1").interact(player)
	_pistol().ammo = 9
	_pistol().reserve = 0
	player.bottles = 1
	await _hold(m.logic._lift)
	await _until(func(): return Game.state == Game.State.COMPLETE, 2.0)
	req("the lift ends the chapter, and there is another", Game.state == Game.State.COMPLETE and main.more_story(), Game.State.keys()[Game.state])
	_go(2, main.next_chapter)


func _sickbay() -> void:
	ap.L("STORY: chapter 2")
	var problems: PackedStringArray = Game.get_meta("mission_problems", PackedStringArray())
	if not req("chapter 2 is the sick bay, and fits its level", Game.chapter == 1 and m.def.id == "story_sickbay" and problems.is_empty(), "%d %s %s" % [Game.chapter, m.def.id, "; ".join(problems)]):
		return
	_opening(true)
	var horde = m.logic.horde
	req("thirteen are on this floor, most of them asleep", horde.living().size() == 13 and horde.living().filter(func(b): return b.state == Infected.S.SLEEP).size() == 9, str(horde.living().size()))
	req("what was left came along: nine rounds and a bottle", _pistol().ammo + _pistol().reserve == 9 and player.bottles == 1, "%d + %d, %d bottles" % [_pistol().ammo, _pistol().reserve, player.bottles])
	await ap._wait(1.0)
	var fallen: Array = horde.living().filter(func(b): return b.global_position.y < -1.0).map(func(b): return b.spawn_id)
	req("nobody has fallen through the floor", fallen.is_empty(), str(fallen))
	# Every room can be walked to from the lift.
	var map: RID = player.get_world_3d().navigation_map
	var from: Vector3 = main.director.snap(player.global_position)
	for id in ["fuse_box", "doctor_log", "lift"]:
		var to: Vector3 = main.director.snap(m.level.station(id).global_position)
		var way := NavigationServer3D.map_get_path(map, from, to, true)
		req("there is a way from the lift to '%s'" % id, way.size() > 0 and way[-1].distance_to(to) < 1.0, "%d points" % way.size())
	req("the lift is dead", m.stage == "look" and not m.level.station("lift").active)
	m.level.station("doctor_log").interact(player)
	await _until(func(): return m.stage == "fuse", 2.0)
	req("the doctor's log says where the fuse is", m.stage == "fuse", m.stage)
	var fuse := m.level.get_children().filter(func(n): return n.get_script() == FusePickup)
	if not req("the fuse lies in the sick bay", fuse.size() == 1 and Game.room_at(fuse[0].global_position) == "ward"):
		return
	# As somebody does who goes straight in: the log has not been read when it is taken.
	m.level.station("doctor_log")._read = false
	m.enter_stage("look")
	fuse[0].interact(player)
	await ap._wait(0.2)
	req("with the fuse, the box in the plant can be used", m.stage == "plant" and m.level.station("fuse_box").active, m.stage)
	req("the sick bay is dark until then", not Game.rooms["ward"].lit)
	await _hold(m.level.station("fuse_box"))
	req("the fuse is in: light, and the lift answers", m.stage == "lift" and Game.rooms["ward"].lit and m.level.station("lift").active, m.stage)
	req("the bang rouses the plant and the passage, not the sick bay", horde.by_id["plant/1"]._know_t > 0.0 and horde.living().filter(func(b): return b.spawn_id.begins_with("ward/") and b.room() == "ward").all(func(b): return b._know_t <= 0.0))
	_pistol().ammo = 7
	_pistol().reserve = 0
	player.bottles = 2
	await _hold(m.level.station("lift"))
	await _until(func(): return Game.state == Game.State.COMPLETE, 2.0)
	req("the lift goes on, and there is another chapter", Game.state == Game.State.COMPLETE and main.more_story(), Game.State.keys()[Game.state])
	_go(3, main.next_chapter)


func _night() -> void:
	ap.L("STORY: chapter 3, down to the relay")
	var problems: PackedStringArray = Game.get_meta("mission_problems", PackedStringArray())
	if not req("chapter 3 is the way down, and fits its level", Game.chapter == 2 and m.def.id == "story_descent" and problems.is_empty(), "%d %s %s" % [Game.chapter, m.def.id, "; ".join(problems)]):
		return
	_opening(true)
	var horde = m.logic.horde
	var wing := ["servers", "control", "antechamber", "core"]
	req("the infected are outside the wing, and those inside were shot", horde.living().size() >= 10 and horde.living().all(func(b): return not (b.room() in wing))
		and horde.all.size() - horde.living().size() == 5, "%d living, %d dead" % [horde.living().size(), horde.all.size() - horde.living().size()])
	req("the wing is sealed", ["D4", "D5", "D6", "D7", "D11"].all(func(d): return m.level.door(d).locked))
	req("the only robot in sight is switched off", m.bots.keys() == ["d1"] and m.bots.d1.is_dormant(), str(m.bots.keys()))
	req("what was left came along: seven rounds and two bottles", _pistol().ammo + _pistol().reserve == 7 and player.bottles == 2, "%d + %d, %d bottles" % [_pistol().ammo, _pistol().reserve, player.bottles])
	req("the rifle is held by the lockdown", is_instance_valid(m.logic._rifle) and m.logic._rifle.locked)
	for i in 2:
		m.level.station("breakers/%d" % i).done.emit()
		await ap._wait(0.2)
	req("power: now the wing", m.stage == "wing" and m.level.station("lockdown_panel").active and not m.level.door("D2").locked, m.stage)
	req("the running machines cover quiet noises", not horde.masking.is_empty())
	req("the lift does not answer yet", not m.level.station("lift_panel").active)
	m.level.station("lockdown_panel").done.emit()
	await _until(func(): return m.bots.size() >= 4, 5.0)
	req("the wing opens, and three robots are in it", m.stage == "control" and m.bots.size() == 4 and not m.level.door("D4").locked and not m.level.door("D7").locked, "%s, %s" % [m.stage, m.bots.keys()])
	if is_instance_valid(m.logic._rifle):
		m.logic._rifle.interact(player)
	req("the rifle is taken", player.weapons.any(func(w): return w.id == "rifle" and w.ammo == 30 and w.reserve == 60))
	var cache = m.logic.ex.caches[2]
	var before: int = player.weapons[2].reserve
	cache.take(player)
	req("the case in relay control has rounds for the rifle, and none for the knife", player.weapons[2].id == "rifle" and player.weapons[2].reserve > before and player.weapons[0].reserve == 0, "%d, was %d" % [player.weapons[2].reserve, before])
	await ap._wait(1.5)
	req("both kinds are up in the same level", horde.living().size() >= 10 and m.alive("k1") and m.alive("s1") and m.alive("s2"))
	await _feud(horde)
	m.level.console.connected.emit()
	await ap._wait(0.2)
	m.level.console.done = true
	m.level.console.completed.emit()
	await ap._wait(0.2)
	req("the relay refuses: the core", m.stage == "core" and Game.state == Game.State.CORE, m.stage)
	await _until(func(): return Game.checkpoint.get("stage", "") == "core", 12.0)
	if not req("a checkpoint is kept there", Game.checkpoint.get("stage", "") == "core"):
		return
	# As if the game had been closed here: everything has to come back from the file,
	# in the middle of the alarm.
	req("the save names the place", StorySave.describe() == "CHAPTER 3  ·  NIGHT SHIFT  ·  RELAY CORE", StorySave.describe())
	Game.story = null
	Game.chapter = 0
	Game.selected_mission = ""
	Game.carry = {}
	Game.world = {}
	Game.checkpoint = {}
	if not req("the story is read back from disk", StorySave.resume() and Game.chapter == 2 and not Game.world.is_empty() and Game.checkpoint.get("pending", false)):
		return
	_moved()
	_damaged()
	_go(4, func(): main.get_tree().reload_current_scene())


## Floor three to five metres ahead of a robot with nothing in between, or INF.
func _in_sight(bot: Teslabot) -> Vector3:
	for far in [5.0, 4.0, 3.0]:
		for deg in [0.0, 20.0, -20.0, 40.0, -40.0]:
			var want: Vector3 = bot.global_position + bot.head_forward().rotated(Vector3.UP, deg_to_rad(deg)) * far
			var at: Vector3 = main.director.snap(want) + Vector3.UP * 0.05
			if at.distance_to(want) < 0.6 and bot._los(bot.eye_pos(), at + Vector3.UP * 1.6) and bot._los(bot.eye_pos(), at + Vector3.UP * 1.1):
				return at
	return Vector3.INF


## Robots and infected, put in front of one another, the player elsewhere.
func _feud(horde) -> void:
	var up: Array = horde.living().filter(func(b): return b.is_up())
	if not req("three are up to be set against the robots", up.size() >= 3, str(up.size())):
		return
	var kills: int = Game.stats.kills
	var s1: Teslabot = m.bots.s1
	var k1: Teslabot = m.bots.k1
	# The data centre is full of racks: a place the robot has in sight has to be looked for.
	var spot := Vector3.INF
	for i in 50:
		spot = _in_sight(s1)
		if spot != Vector3.INF:
			break
		await ap._wait(0.1)
	if not req("there is a place in front of the robot that it can see", spot != Vector3.INF):
		return
	up[0].place(spot, Vector3.ZERO)
	await _until(func(): return up[0].hp < 100.0, 15.0)
	req("a robot shoots one it can see", up[0].hp < 100.0, "%.0f, quarrels %d" % [up[0].hp, horde.quarrels])
	for i in [1, 2]:
		up[i].place(main.director.snap(k1.global_position + Vector3(1.6 if i == 1 else -1.6, 0.0, 0.8)) + Vector3.UP * 0.05, Vector3.ZERO)
	await _until(func(): return k1.hp < Teslabot.MAX_HP or k1.state == Teslabot.S.DEAD, 15.0)
	req("two of them claw at a robot beside them", k1.hp < Teslabot.MAX_HP, "%.0f" % k1.hp)
	req("none of it is counted as the player's", Game.stats.kills == kills, "%d, was %d" % [Game.stats.kills, kills])


## A save finds its chapter by the mission, whatever number it had.
func _moved() -> void:
	var good := FileAccess.get_file_as_bytes(SAVE)
	var number := Game.chapter
	# Written with a number that is wrong by now.
	var body := {"format": 1, "story": STORY, "chapter": 0, "mission": Game.story.chapters[number].mission, "difficulty": 1, "carry": {}, "world": {}, "checkpoint": {}}
	var raw := var_to_bytes(body)
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_buffer(StorySave.MAGIC.to_ascii_buffer())
	f.store_buffer(StorySave._hash(raw).to_ascii_buffer())
	f.store_buffer(raw)
	f.close()
	req("a chapter that has moved is found again", int(StorySave.read().get("chapter", -1)) == number, str(StorySave.read().get("chapter", -1)))
	var f2 := FileAccess.open(SAVE, FileAccess.WRITE)
	f2.store_buffer(good)
	f2.close()


## A file that has been damaged is no save, and does no harm.
func _damaged() -> void:
	var good := FileAccess.get_file_as_bytes(SAVE)
	var bad := good.duplicate()
	bad[bad.size() / 2] = bad[bad.size() / 2] ^ 0xFF
	for wrong in [bad, good.slice(0, 40), PackedByteArray([1, 2, 3])]:
		var f := FileAccess.open(SAVE, FileAccess.WRITE)
		f.store_buffer(wrong)
		f.close()
		req("a damaged save of %d bytes is not read" % wrong.size(), StorySave.read().is_empty() and StorySave.describe() == "")
	var f2 := FileAccess.open(SAVE, FileAccess.WRITE)
	f2.store_buffer(good)
	f2.close()


func _core() -> void:
	ap.L("STORY: chapter 3, from the checkpoint at the core")
	var horde = m.logic.horde
	req("the same chapter and stage", Game.chapter == 2 and m.def.id == "story_descent" and m.stage == "core", "%s %s" % [m.def.id, m.stage])
	req("the core stands open and D3 is shut", m.logic.ex.blast_door.is_open() and m.level.door("D3").locked)
	req("the wing is still open", not m.level.door("D4").locked and not m.level.door("D7").locked)
	req("the rifle is in its slot, with its rounds", player.weapons.size() == 3 and player.weapons[2].id == "rifle" and player.weapons[2].ammo == 30, str(player.weapons.map(func(w): return [w.id, w.ammo, w.reserve])))
	req("both kinds came back", horde.living().size() >= 10 and m.bots.size() >= 4 and horde.all.size() - horde.living().size() == 5, "%d infected, %d robots" % [horde.living().size(), m.bots.size()])
	# The first one with the knife: nobody is stuck here for want of a round.
	var stack: Node3D = m.level.station("capacitors/0")
	var knife = player.weapons[0]
	player.global_position = main.director.snap(stack.global_position + Vector3(1.6, 0.0, 0.0)) + Vector3.UP * 0.05
	player.rotation.y = PI * 0.5
	player._pitch = 0.0
	await ap._wait(0.4)
	for i in 14:
		if not stack.dead:
			knife._strike()
	req("a stack can be broken with the knife", stack.dead, "%.0f left, %.2f m away" % [stack.hp, player.global_position.distance_to(stack.global_position)])
	for i in 3:
		m.level.station("capacitors/%d" % i).destroy()
	await _until(func(): return m.level.station("lift_panel").active, 9.0)
	req("the core is out: dark, and the lift answers", m.stage == "extract" and m.level.station("lift_panel").active and not Game.rooms["hall"].lit and Game.rooms["dock"].lit, m.stage)
	req("nothing covers a noise any more", horde.masking.is_empty() and m.level.hushed)
	req("the door the relay had shut has let go", not m.level.door("D3").locked)
	await ap._wait(2.5)
	req("those near the wing are up", horde.living().all(func(b): return b.state != Infected.S.SLEEP or not (b.room() in m.logic.NEAR_WING)))
	await _until(func(): return m.alive("x2"), 5.0)
	req("one more robot comes looking", m.alive("x2"))
	var hall: Vector3 = main.director.snap(Vector3(22.0, 0.0, -24.0))
	player.global_position = hall + Vector3.UP * 0.05
	await ap._wait(0.6)
	req("Harald remembers those in the hall", m.flags.looked_back.size() >= 1, str(m.flags.looked_back))
	m.level.station("lift_panel").done.emit()
	await ap._wait(0.3)
	req("the lift is on its way", m.stage == "hold", m.stage)
	await ap._wait(2.0)
	req("nobody sleeps through that", horde.living().all(func(b): return b.state != Infected.S.SLEEP))
	m.logic._lift_t = 0.2
	await _until(func(): return m.stage == "board", 3.0)
	_pistol().ammo = 5
	_pistol().reserve = 3
	player.bottles = 2
	player.weapons[2].ammo = 21
	player.weapons[2].reserve = 30
	player.global_position = m.level.extraction_pos + Vector3.UP * 0.05
	await _until(func(): return Game.state == Game.State.COMPLETE, 6.0)
	req("the lift ends the chapter, and there is another", Game.state == Game.State.COMPLETE and main.more_story(), "%s, stage %s" % [Game.State.keys()[Game.state], m.stage])
	_go(5, main.next_chapter)


func _surface() -> void:
	ap.L("STORY: chapter 4")
	if not req("chapter 4 is Surface", Game.chapter == 3 and m.def.id == "silent_outbreak_surface", "%d %s" % [Game.chapter, m.def.id]):
		return
	_opening(true)
	req("it has its population", m.logic.horde.living().size() >= 10, str(m.logic.horde.living().size()))
	req("and the rifle, with what was left in it", player.weapons.any(func(w): return w.id == "rifle" and w.ammo == 21 and w.reserve == 30), str(player.weapons.map(func(w): return [w.id, w.ammo, w.reserve])))
	var horde = m.logic.horde
	var body = horde.by_id.get("bunk/2")
	req("the one killed on the way down lies where it fell", body != null and body.is_dead() and body.global_position.distance_to(Game.get_meta("rv_story_body")) < 1.0
		and horde.living().size() == horde.all.size() - 1, "%d of %d living" % [horde.living().size(), horde.all.size()])
	req("the three left alive are there still, and up", ["bunk/1", "mess/1", "mess/2"].all(func(id): return horde.by_id.has(id) and not horde.by_id[id].is_dead() and horde.by_id[id].state != Infected.S.SLEEP))
	req("the bottle that was taken is gone", Game.get_meta("rv_story_bottle") == m.flags.bottles_taken and m.level.get_children().filter(func(n): return n.get_script() == BottlePickup).size() == m.level.marker_series("bottle").size() - 1, str(m.flags.bottles_taken))
	req("the door left open stands open", m.level.door("S1").is_open())
	req("the ammunition and the bottles came along", _pistol().ammo == 5 and _pistol().reserve == 3 and player.bottles == 2, "%d + %d, %d bottles" % [_pistol().ammo, _pistol().reserve, player.bottles])
	req("it is the last chapter", not main.more_story())
	req("the start of the chapter is saved", StorySave.describe() == "CHAPTER 4  ·  THE WAY OUT", StorySave.describe())
	StorySave.clear()
	req("a finished story leaves no save", StorySave.read().is_empty() and not FileAccess.file_exists(SAVE))
	StorySave.test_path = ""
	Game.story = null
	Game.selected_mission = ""
	Game.world = {}
