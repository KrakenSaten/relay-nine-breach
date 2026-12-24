extends RefCounted
## The story (StoryDef), driven by the autopilot (validation builds only).
## Needs no GPU and runs headless in CI:
##
##   --rv_story   walks the chain of chapters the way the game does it, one
##                scene load for each. ARRIVAL is played through; of the other
##                chapters the start is checked: the right mission, its opening,
##                its population, and what the player brought along.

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


func _arrival() -> void:
	ap.L("STORY: chapter 1")
	var problems: PackedStringArray = Game.get_meta("mission_problems", PackedStringArray())
	if not req("chapter 1 is the arrival, and fits its level", m.def.id == "story_arrival" and problems.is_empty(), "%s %s" % [m.def.id, "; ".join(problems)]):
		return
	_opening(true)
	await ap._wait(0.5)
	req("it begins out in the yard", Game.room_at(player.global_position + Vector3.UP * 0.5) == "yard" and m.stage == "outside", "%s, stage %s" % [player.global_position, m.stage])
	req("nobody is there", player.get_tree().get_nodes_in_group("infected").is_empty() and player.get_tree().get_nodes_in_group("teslabot").is_empty())
	req("twelve rounds", _pistol().ammo + _pistol().reserve == 12, "%d + %d" % [_pistol().ammo, _pistol().reserve])
	req("the storm door can be opened", not m.level.door("S7").locked)
	req("the lift waits until the station has been looked at", not m.logic._lift.active)
	await _walk_to(m.level.marker("player_start").origin)
	req("inside: look for the staff", m.stage == "look", m.stage)
	req("the storm has shut the door", m.level.door("S7").locked and not m.level.door("S7").is_open())
	await _walk_to(m.level.marker("respawn/power").origin)
	req("the radio room is seen", m.flags.seen == ["radio"] and m.stage == "look", "%s, stage %s" % [m.flags.seen, m.stage])
	await _walk_to(m.level.spawn_point("gallery/1").pos)
	req("the gallery is seen, and the lift can be used", m.flags.seen == ["radio", "gallery"] and m.stage == "down" and m.logic._lift.active, "%s, stage %s" % [m.flags.seen, m.stage])
	var t := 0.0
	while t < 5.0 and Game.state != Game.State.COMPLETE:
		m.logic._lift.hold(player, 0.1)
		await ap._wait(0.1)
		t += 0.1
	req("the lift ends the chapter, and there is another", Game.state == Game.State.COMPLETE and main.more_story(), Game.State.keys()[Game.state])
	_go(2, main.next_chapter)


func _night() -> void:
	ap.L("STORY: chapter 2")
	if not req("chapter 2 is Night Shift", Game.chapter == 1 and m.def.id == "silent_outbreak_night_shift", "%d %s" % [Game.chapter, m.def.id]):
		return
	_opening(true)
	req("it has its population", m.logic.horde.living().size() >= 10, str(m.logic.horde.living().size()))
	req("six rounds are left", _pistol().ammo + _pistol().reserve == 6, "%d + %d" % [_pistol().ammo, _pistol().reserve])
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
	_opening(false)
	req("it has its population", m.logic.horde.living().size() >= 10, str(m.logic.horde.living().size()))
	req("the ammunition and the bottles came along", _pistol().ammo == 5 and _pistol().reserve == 3 and player.bottles == 2, "%d + %d, %d bottles" % [_pistol().ammo, _pistol().reserve, player.bottles])
	req("it is the last chapter", not main.more_story())
	Game.story = null
	Game.selected_mission = ""
