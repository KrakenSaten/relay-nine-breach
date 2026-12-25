extends RefCounted
## SILENT OUTBREAK, driven by the autopilot (validation builds only). Needs no
## GPU and runs headless in CI, once for each mission:
##
##   --mission=<the mission> --rv_outbreak
##
##   * the mission loads, fits its level, and its population stands on the floor;
##   * a loud noise rouses its own room and the rooms next to it, and no other;
##   * a quiet noise is gone to look at, and gives nobody away;
##   * the bottles: there, picked up, no more than three, aimed and thrown with
##     the key, broken where the aiming line ended, heard there and not at the
##     player, and kept by a checkpoint;
##   * every trigger on a station signal is connected, and on Surface holding
##     DRIVE in the snowcat ends the mission.

const Infected := preload("res://scripts/outbreak/infected.gd")
const Bottle := preload("res://scripts/outbreak/bottle.gd")
const BottlePickup := preload("res://scripts/outbreak/bottle_pickup.gd")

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


func outbreak() -> void:
	ap.L("SILENT OUTBREAK: %s" % m.def.id)
	var problems: PackedStringArray = Game.get_meta("mission_problems", PackedStringArray())
	req("the mission fits its level", problems.is_empty(), "; ".join(problems))
	var horde = m.logic.get("horde")
	if not req("the mission has a population", horde != null and horde.living().size() >= 10, "" if horde == null else str(horde.living().size())):
		return
	req("a knife and a pistol", player.weapons.size() >= 2 and player.weapons[0].id == "knife" and player.weapons[1].id == "pistol")
	await ap._wait(1.0)
	var fallen: Array = horde.living().filter(func(b): return b.global_position.y < -1.5).map(func(b): return b.spawn_id)
	req("nobody has fallen through the floor", fallen.is_empty(), str(fallen))
	_wired()
	await _bottles()
	await _quiet(horde)
	_loud(horde)
	if m.def.id == "silent_outbreak_surface":
		await _snowcat()


# ------------------------------------------------------------------ the stations
## Every trigger on a station signal is carried by a connection, also where
## two share one signal (the snowcat: "engine", then "boarded").
func _wired() -> void:
	var want := {}
	for t in m.def.triggers:
		if t.kind == MissionTrigger.Kind.STATION_SIGNAL:
			var key := [t.station, t.signal_name]   # station ids contain "/"
			if not want.has(key):
				want[key] = []
			want[key].append(t.id)
	for key in want:
		var st: Node = m.level.station(key[0])
		var carried := []
		if st != null:
			for c in st.get_signal_connection_list(key[1]):
				if c.callable.get_object() == m:
					for a in c.callable.get_bound_arguments():
						carried.append_array(a if a is Array else [a])
		req("signal '%s' of '%s' fires %s" % [key[1], key[0], want[key]], want[key].all(func(id): return id in carried), "carries %s" % [carried])


## The last step of the mission: get in, and the snowcat drives off.
func _snowcat() -> void:
	m.enter_stage("leave")
	await ap._wait(0.2)
	var cat = m.level.station("snowcat")
	var got := 0.0
	for i in 40:
		got = cat.hold(player, 0.1)
		if got >= 1.0:
			break
	await ap._wait(0.3)
	req("holding DRIVE in the snowcat ends the mission", Game.state == Game.State.COMPLETE and m.stage == "done", "held %.2f, stage %s, %s" % [got, m.stage, Game.State.keys()[Game.state]])


# ------------------------------------------------------------------ bottles
func _bottles() -> void:
	var prefix := "bottle" if m.def.id == "silent_outbreak_surface" else "night/bottle"
	var ids: Array = m.level.marker_series(prefix)
	var lying := m.level.get_children().filter(func(n): return n.get_script() == BottlePickup)
	req("every bottle of the level is there", ids.size() > Player.MAX_BOTTLES and lying.size() == ids.size(), "%d places, %d bottles" % [ids.size(), lying.size()])
	req("the player starts with none", player.bottles == 0, str(player.bottles))
	if lying.size() <= Player.MAX_BOTTLES:
		return
	for i in Player.MAX_BOTTLES + 1:
		lying[i].interact(player)
	req("three can be carried, the fourth stays", player.bottles == Player.MAX_BOTTLES and m.flags.bottles_taken.size() == Player.MAX_BOTTLES and not lying[Player.MAX_BOTTLES].is_queued_for_deletion(),
		"%d carried, %s" % [player.bottles, m.flags.bottles_taken])
	# Kept by a checkpoint.
	m.save_checkpoint("bottles", player.global_transform)
	var cp: Dictionary = Game.checkpoint
	req("a checkpoint keeps them", int(cp.get("player", {}).get("bottles", -9)) == Player.MAX_BOTTLES and cp.get("flags", {}).get("bottles_taken", []).size() == Player.MAX_BOTTLES)
	player.bottles = 0
	player.load_state(cp.get("player", {}))
	req("and gives them back", player.bottles == Player.MAX_BOTTLES, str(player.bottles))
	Game.checkpoint = {}
	# Aimed and thrown with the key.
	var heard := []
	var listen := func(pos: Vector3, radius: float, source: Node):
		if source != null and source.get_script() == Bottle:
			heard.append([pos, radius, source == player])
	Game.noise.connect(listen)
	player.bot_input["deploy"] = true
	await ap._wait(0.3)
	req("the ring shows where it would break", player._throw_aim and player._throw_ring != null and player._throw_ring.visible)
	var ring: Vector3 = player._throw_ring.global_position if player._throw_ring else Vector3.ZERO
	player.bot_input["deploy"] = false
	await ap._wait(0.5)
	player.bot_input.erase("deploy")
	req("letting go throws one", player.bottles == Player.MAX_BOTTLES - 1 and not player._throw_aim, str(player.bottles))
	var t := 0.0
	while heard.is_empty() and t < 5.0:
		await ap._wait(0.1)
		t += 0.1
	Game.noise.disconnect(listen)
	if req("it breaks, once", heard.size() == 1, str(heard.size())):
		req("where the ring was", (heard[0][0] as Vector3).distance_to(ring) < 0.5, "%.2f m off" % (heard[0][0] as Vector3).distance_to(ring))
		req("the noise is not loud enough for an alarm", heard[0][1] < m.logic.horde.LOUD, str(heard[0][1]))


# ------------------------------------------------------------------ sound
func _calm(b) -> bool:
	return b.state == Infected.S.WANDER and b._know_t <= 0.0 and b._rouse_t < 0.0


func _quiet(horde) -> void:
	var one = null
	for b in horde.living():
		if _calm(b) and not (b.room() in horde.sealed) and b.room() != horde.room_of(player.global_position):
			one = b
			break
	if not req("somebody is up and calm", one != null):
		return
	var at: Vector3 = horde.snap(one.global_position + Vector3(2.0, 0.0, 0.0))
	Game.emit_noise(at, Bottle.NOISE, null)
	req("a quiet noise beside it is gone to look at", one.state == Infected.S.INVESTIGATE, Infected.S.keys()[one.state])
	req("near where it was made", one.stimulus.distance_to(at) < 5.0, "%.1f m" % one.stimulus.distance_to(at))
	req("and does not give the player away", one._know_t <= 0.0, "%.1f s" % one._know_t)
	await ap._wait(0.5)


func _loud(horde) -> void:
	var here: String = ""
	var at := Vector3.ZERO
	for b in horde.living():
		if not (b.room() in horde.sealed):
			here = b.room()
			at = b.global_position
			break
	if not req("there is a room to be loud in", here != ""):
		return
	for b in horde.living():
		b._know_t = 0.0
	var rooms: Array = horde.neighbours(here).filter(func(r): return not (r in horde.sealed))
	rooms.append(here)
	var due: Array = horde.living().filter(func(b): return b.room() in rooms).map(func(b): return b.spawn_id)
	Game.emit_noise(at, horde.LOUD + 5.0, player)
	var came: Array = horde.living().filter(func(b): return b._know_t > 0.0).map(func(b): return b.spawn_id)
	req("a loud noise in '%s' rouses that room and the rooms next to it, and nobody else" % here, not due.is_empty() and came == due, "due %s, came %s" % [due, came])
