extends RefCounted
## M5.2 stage 4: the GameRoot.
##
##   --rv_gameroot   what the root scene is, that its script knows no facility,
##                   and that three restarts in a row leave nothing behind: one
##                   ambience loop, the same number of nodes, no orphans, and
##                   a start-up that does not get slower.

const CYCLES := 3

var ap
var main


func _init(autopilot) -> void:
	ap = autopilot
	main = ap.main


func L(s: String) -> void:
	ap.L(s)


func req(name: String, ok: bool, detail := "") -> bool:
	return ap.require(name, ok, detail, false)


## 2D players on the sound service that are looping right now: the level's
## overall ambience is the only one the game starts.
func _ambience_loops() -> int:
	var n := 0
	for c in Sfx.get_children():
		if c is AudioStreamPlayer and c.playing and c.stream is AudioStreamWAV and (c.stream as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED:
			n += 1
	return n


func _snapshot() -> Dictionary:
	return {
		"ambience_loops": _ambience_loops(),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"load_ms": int(Game.get_meta("ready_ms", 0)) - int(Game.get_meta("load_started_ms", 0)),
		"units": main.director.bots.size(),
	}


func _static_checks() -> void:
	req("the root scene is scenes/game.tscn with a GameRoot", main is GameRoot and main.scene_file_path == "res://scenes/game.tscn", main.scene_file_path)
	req("the loading screen is gone once the game is ready", main.get_node_or_null("Loading") == null or main.get_node("Loading").is_queued_for_deletion())
	req("the environment comes from the scene", main.env == main.world_environment.environment and main.env != null)
	req("level effects come from the level: one debris field, a dust volume per 'dust' marker", main.find_children("*", "GPUParticlesCollisionHeightField3D", false, false).size() == 1)
	if not OS.has_feature("editor"):
		L("  (script source is not readable in an export: the source checks run from the editor only)")
		return
	# (An exported script does not carry its default values either.)
	req("the mission is named by the scene or the command line, not by the script", (main.get_script() as Script).get_property_default_value("mission_path") == "")
	var src := FileAccess.get_file_as_string("res://scripts/game_root.gd")
	var rx := RegEx.new()
	rx.compile("Vector[23]i?\\(\\s*-?[0-9.]")
	var coords := rx.search_all(src)
	req("game_root.gd contains no coordinate literal", not src.is_empty() and coords.is_empty(), "%d found" % coords.size())
	rx.compile("\"((?:[^\"\\\\]|\\\\.)*)\"")
	var names := {}
	for r in Game.rooms:
		names[String(r)] = true
	for d in main.level.doors:
		names[String(d)] = true
	var words := ["lockdown", "breaker", "capacitor", "console", "blast", "lift_panel", "steam", "relay", "substation"]
	var hits := PackedStringArray()
	for m in rx.search_all(src):
		var lit := m.get_string(1)
		if names.has(lit):
			hits.append(lit)
		for w in words:
			if lit.to_lower().contains(w) and not lit.begins_with("res://"):
				hits.append(lit)
	req("game_root.gd names no room, door or station (%d room and door names, %d station words checked)" % [names.size(), words.size()], hits.is_empty(), ", ".join(hits))


func gameroot() -> void:
	var n: int = Game.get_meta("rv_gr_cycle", 0)
	var snaps: Array = Game.get_meta("rv_gr_snaps", [])
	L("GAMEROOT cycle %d of %d" % [n, CYCLES])
	if n == 0:
		_static_checks()
	await ap._wait(2.5)     # let what the previous scene queued for deletion go
	var s := _snapshot()
	snaps.append(s)
	Game.set_meta("rv_gr_snaps", snaps)
	L("  %s" % str(s))
	if n < CYCLES:
		Game.set_meta("rv_gr_cycle", n + 1)
		L("  restart")
		main.menus._restart()
		Game.set_meta("rv_reload_pending", true)
		return
	var first: Dictionary = snaps[0]
	var last: Dictionary = snaps[-1]
	var loops := snaps.map(func(x): return x.ambience_loops)
	req("one ambience loop after every start (it used to stack on each restart)", loops.all(func(x): return x == 1), str(loops))
	var nodes := snaps.map(func(x): return x.nodes)
	req("the node count is the same after every restart", nodes.slice(1).all(func(x): return x == nodes[1]), str(nodes))
	req("restarts leave no orphan nodes behind", last.orphans <= first.orphans, str(snaps.map(func(x): return x.orphans)))
	var units := snaps.map(func(x): return x.units)
	req("the same units are present after every start", units.all(func(x): return x == units[0] and x > 0), str(units))
	var loads := snaps.map(func(x): return x.load_ms)
	ap.validation.metric("gameroot_load_ms", loads)
	ap.require("a restart does not start slower than the first start (x1.5)", loads.slice(1).all(func(x): return x <= first.load_ms * 1.5), str(loads), true)
	L("GAMEROOT done")
