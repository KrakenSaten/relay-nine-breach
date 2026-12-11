extends RefCounted
## M5.2 stage 3: the mission runner on a level and a mission that are not
## Substation 9-B.
##
##   --rv_mission_fixture   with --mission=res://scenes/test/mission_fixture/fixture_mission.tres:
##                          one room, one door, one panel, one guard; a
##                          two-stage mission with no logic script, played to
##                          completion by the same MissionRunner as DEADBAND.
##   --rv_mission_def       the shipped mission definition is sound against
##                          its level, and a broken copy is reported.

var ap
var main
var m: MissionRunner


func _init(autopilot) -> void:
	ap = autopilot
	main = ap.main
	m = main.mission


func L(s: String) -> void:
	ap.L(s)


func req(name: String, ok: bool, detail := "") -> bool:
	return ap.require(name, ok, detail, false)


func _problems_of(d: MissionDef) -> PackedStringArray:
	var keep := m.def
	m.def = d
	var out := m.validate()
	m.def = keep
	return out


## What validate() must catch, each on a copy of the running definition.
func _broken_definitions() -> void:
	var d: MissionDef = m.def.duplicate(true)
	d.waves[0].units.assign(["nobody"])
	req("a wave naming a unit outside the roster is reported", not _problems_of(d).is_empty(), ", ".join(_problems_of(d)))
	d = m.def.duplicate(true)
	d.stages[0].next = "nowhere"
	req("a stage leading to a stage that does not exist is reported", not _problems_of(d).is_empty(), ", ".join(_problems_of(d)))
	d = m.def.duplicate(true)
	d.checkpoints[0].respawn_marker = "respawn/nowhere"
	req("a checkpoint at a marker the level does not have is reported", not _problems_of(d).is_empty(), ", ".join(_problems_of(d)))
	d = m.def.duplicate(true)
	d.triggers[0].station = "no_such_station"
	req("a trigger on a station the level does not have is reported", not _problems_of(d).is_empty(), ", ".join(_problems_of(d)))
	d = m.def.duplicate(true)
	d.roster[0].point = "no_such_post"
	req("a roster unit without a spawn point in the level is reported", not _problems_of(d).is_empty(), ", ".join(_problems_of(d)))


func definition() -> void:
	L("MISSION DEFINITION: %s (%s)" % [m.def.id, m.def.resource_path])
	var p := m.validate()
	req("the mission definition is sound against its level", p.is_empty(), ", ".join(p))
	req("roster: %d units, %d at the start" % [m.def.roster.size(), m.start_set.size()], m.specs.size() == m.def.roster.size())
	_broken_definitions()
	L("MISSION DEFINITION done")


func fixture() -> void:
	L("MISSION FIXTURE: %s on %s" % [m.def.id, m.def.level_scene])
	req("the fixture mission is the one running", m.def.id == "mission_fixture" and main.level.scene_file_path == m.def.level_scene, "%s on %s" % [m.def.id, main.level.scene_file_path])
	req("it has no logic script of its own (plain MissionScript)", m.logic.get_script() == MissionScript and m.def.logic == null)
	var p := m.validate()
	req("the fixture definition is sound against the fixture level", p.is_empty(), ", ".join(p))
	_broken_definitions()
	var panel: Node3D = main.level.station("panel")
	req("the level has the panel as a station, a door and the guard's spawn point", panel != null and main.level.door("D1") != null and not main.level.spawn_point("guard").is_empty())
	await ap._wait(0.5)
	req("stage 1 is 'reach' with its objective at the panel", m.stage == "reach" and Game.objective_text == "USE THE PANEL" and Game.objective_pos.distance_to(panel.global_position) < 0.01, "stage %s, '%s' at %s" % [m.stage, Game.objective_text, Game.objective_pos])
	req("no unit is in the level before the wave", m.bots.is_empty() and main.director.bots.is_empty())
	panel.done.emit()
	await ap._wait(0.1)
	req("using the panel enters stage 'clear'", m.stage == "clear" and Game.objective_text == "CLEAR THE BAY", "stage %s, '%s'" % [m.stage, Game.objective_text])
	await ap._wait(1.0)
	var post: Vector3 = main.level.spawn_point("guard").pos
	var guard: Teslabot = m.bots.get("guard")
	req("the wave spawned the guard at its spawn point", guard != null and is_instance_valid(guard) and Vector2(guard.global_position.x - post.x, guard.global_position.z - post.z).length() < 0.6, str(guard.global_position) if guard else "no guard")
	var cp: Dictionary = Game.checkpoint
	req("the checkpoint 'inside' was saved at its marker, in stage 'clear'", cp.get("name", "") == "inside" and cp.get("stage", "") == "clear" and (cp.respawn as Transform3D).origin.distance_to(main.level.marker("respawn/inside").origin) < 0.001, str(cp.get("name", "none")))
	req("the mission is still in play", Game.is_active() and m.stage == "clear")
	if guard:
		for i in 40:
			if guard.state == Teslabot.S.DEAD:
				break
			guard.explosion_damage(200.0, guard.global_position + Vector3(0.5, 0.5, 0.0))
			await ap._wait(0.05)
	await ap._wait(0.5)
	req("with the guard down the mission is complete: state COMPLETE, stage 'out', checkpoint cleared", Game.state == Game.State.COMPLETE and m.stage == "out" and Game.checkpoint.is_empty(), "state %s, stage %s" % [Game.State.keys()[Game.state], m.stage])
	L("MISSION FIXTURE done")
