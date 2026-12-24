extends RefCounted
## The story (StoryDef), driven by the autopilot (validation builds only).
## Needs no GPU and runs headless in CI:
##
##   --rv_story   walks the chain of chapters the way the game does it, one
##                scene load for each. ARRIVAL is played through; of the other
##                chapters the start is checked: the right mission, its opening,
##                its population, and what the player brought along.

const Infected := preload("res://scripts/outbreak/infected.gd")
const BottlePickup := preload("res://scripts/outbreak/bottle_pickup.gd")
const STORY := "res://scenes/story/story.tres"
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
			_night()
		3:
			_surface()


## On to the next scene; the autopilot of that scene goes on with the test.
func _go(phase: int, change: Callable) -> void:
	Game.set_meta(PHASE, phase)
	Game.set_meta("rv_reload_pending", true)
	change.call()


func _definition() -> void:
	ap.L("STORY: the definition")
	var s := load(STORY) as StoryDef
	if not req("the story loads", s != null and s.chapters.size() == 3, "" if s == null else str(s.chapters.size())):
		return
	for c in s.chapters:
		var def := (load(c.mission) as MissionDef) if ResourceLoader.exists(c.mission) else null
		if req("chapter %s loads" % c.mission.get_file(), def != null):
			req("chapter '%s' has no problems" % def.id, def.problems().is_empty(), ", ".join(def.problems()))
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


func _night() -> void:
	ap.L("STORY: chapter 2")
	if not req("chapter 2 is Night Shift", Game.chapter == 1 and m.def.id == "silent_outbreak_night_shift", "%d %s" % [Game.chapter, m.def.id]):
		return
	_opening(true)
	req("it has its population", m.logic.horde.living().size() >= 10, str(m.logic.horde.living().size()))
	req("what was left came along: nine rounds and a bottle", _pistol().ammo + _pistol().reserve == 9 and player.bottles == 1, "%d + %d" % [_pistol().ammo, _pistol().reserve])
	# What the lift takes up.
	_pistol().ammo = 5
	_pistol().reserve = 3
	player.bottles = 2
	m.logic._hand_over()
	req("there is another chapter", main.more_story())
	_go(3, main.next_chapter)


func _surface() -> void:
	ap.L("STORY: chapter 3")
	if not req("chapter 3 is Surface", Game.chapter == 2 and m.def.id == "silent_outbreak_surface", "%d %s" % [Game.chapter, m.def.id]):
		return
	_opening(true)
	req("it has its population", m.logic.horde.living().size() >= 10, str(m.logic.horde.living().size()))
	var horde = m.logic.horde
	var body = horde.by_id.get("bunk/2")
	req("the one killed on the way down lies where it fell", body != null and body.is_dead() and body.global_position.distance_to(Game.get_meta("rv_story_body")) < 1.0
		and horde.living().size() == horde.all.size() - 1, "%d of %d living" % [horde.living().size(), horde.all.size()])
	req("the three left alive are there still, and up", ["bunk/1", "mess/1", "mess/2"].all(func(id): return horde.by_id.has(id) and not horde.by_id[id].is_dead() and horde.by_id[id].state != Infected.S.SLEEP))
	req("the bottle that was taken is gone", Game.get_meta("rv_story_bottle") == m.flags.bottles_taken and m.level.get_children().filter(func(n): return n.get_script() == BottlePickup).size() == m.level.marker_series("bottle").size() - 1, str(m.flags.bottles_taken))
	req("the door left open stands open", m.level.door("S1").is_open())
	req("the ammunition and the bottles came along", _pistol().ammo == 5 and _pistol().reserve == 3 and player.bottles == 2, "%d + %d, %d bottles" % [_pistol().ammo, _pistol().reserve, player.bottles])
	req("it is the last chapter", not main.more_story())
	Game.story = null
	Game.selected_mission = ""
	Game.world = {}
