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
##     DRIVE in the snowcat ends the mission;
##   * nobody starts on a piece of the navigation mesh that furniture has shut
##     off, and (Night Shift) one that chases the player reaches him behind the
##     open leaf of a door.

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
	_pockets(horde)
	await _bottles()
	await _quiet(horde)
	_loud(horde)
	if m.def.id == "silent_outbreak_surface":
		await _snowcat()
	else:
		await _behind_leaf(horde)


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


## The navigation mesh in pieces (polygons joined by an edge), and the piece each
## infected stands on. A small piece is a pocket that furniture shuts off: one
## that starts there can never leave it, and one outside can never get in.
func _pockets(horde) -> void:
	var nm: NavigationMesh = m.level.nav.navigation_mesh
	var verts := nm.get_vertices()
	var n := nm.get_polygon_count()
	var parent := range(n)
	var find := func(x: int) -> int:
		while parent[x] != x:
			parent[x] = parent[parent[x]]
			x = parent[x]
		return x
	var key := func(i: int) -> String:
		var v: Vector3 = verts[i]
		return "%d,%d,%d" % [roundi(v.x * 20.0), roundi(v.y * 5.0), roundi(v.z * 20.0)]
	var edges := {}
	for pi in n:
		var poly := nm.get_polygon(pi)
		for k in poly.size():
			var a: String = key.call(poly[k])
			var b: String = key.call(poly[(k + 1) % poly.size()])
			var e := a + "|" + b if a < b else b + "|" + a
			if edges.has(e):
				parent[find.call(pi)] = find.call(edges[e])
			else:
				edges[e] = pi
	var area := {}
	for pi in n:
		var poly := nm.get_polygon(pi)
		var r: int = find.call(pi)
		for k in range(1, poly.size() - 1):
			area[r] = area.get(r, 0.0) + 0.5 * ((verts[poly[k]] - verts[poly[0]]).cross(verts[poly[k + 1]] - verts[poly[0]])).length()
	var bad := []
	for b in horde.living():
		var at: Vector3 = b.global_position
		var on := -1
		for pi in n:
			var poly := nm.get_polygon(pi)
			var pts := PackedVector2Array()
			var y := 0.0
			for k in poly.size():
				pts.append(Vector2(verts[poly[k]].x, verts[poly[k]].z))
				y += verts[poly[k]].y / poly.size()
			if absf(y - at.y) < 0.6 and Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), pts):
				on = pi
				break
		if on < 0 or area[find.call(on)] < 20.0:
			bad.append("%s at %s: %s" % [b.spawn_id, at, "not on the mesh" if on < 0 else "a piece of %.1f m2" % area[find.call(on)]])
	req("every infected starts where the navigation leads out", bad.is_empty(), "; ".join(bad))


## Night Shift, the tunnel door: the player stands just beyond its open leaf,
## out of the navigation's sight. One that chases him gets to him and strikes.
func _behind_leaf(horde) -> void:
	var door: Door = m.level.door("D9b")
	if not req("the tunnel door is there", door != null):
		return
	var at := Vector3(-6.5, 0.05, -29.4)
	var opener := Node3D.new()
	m.level.add_child(opener)
	opener.global_position = Vector3(-6.0, 0.0, -27.5)
	door.set_locked(false)
	if not door.is_open():
		door.interact(opener)
	await ap._wait(1.5)
	opener.queue_free()
	var b = null
	for x in horde.living():
		if x.state != Infected.S.SLEEP and (b == null or x.global_position.distance_to(at) < b.global_position.distance_to(at)):
			b = x
	if not req("there is one up to chase", b != null):
		return
	for x in horde.living():
		if x != b:
			x.place(Vector3(80, -50, 80), Vector3.FORWARD)
			x.set_physics_process(false)
	b.place(horde.snap(Vector3(-5.3, 0.0, -27.9)), Vector3.FORWARD)
	player.global_position = at
	player.velocity = Vector3.ZERO
	var hit0 := float(Game.stats.get("god_absorbed", 0.0))
	for i in 24:
		b.rouse(player.global_position, 10.0, 0.0)
		await ap._wait(0.5)
		if float(Game.stats.get("god_absorbed", 0.0)) > hit0:
			break
	req("behind the open leaf of a door, the player is still within reach", float(Game.stats.get("god_absorbed", 0.0)) > hit0,
		"%s %.2f m away, state %s" % [b.spawn_id, Vector2(b.global_position.x - at.x, b.global_position.z - at.z).length(), Infected.S.keys()[b.state]])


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
