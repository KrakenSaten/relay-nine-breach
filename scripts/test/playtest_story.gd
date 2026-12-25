extends RefCounted
## PLAYTEST of The Story by a bot that plays it like a person would (test harness,
## not part of the game). Unlike story_tests.gd nothing is teleported and no signal is
## emitted by hand: the bot follows the objective marker on the navigation mesh with
## the real movement input, opens doors, looks at stations and holds F, picks up
## what lies at the marker, and fights what comes at it with the weapon it has.
##
##   godot [--headless --fixed-fps 60] --path . -- --autotest --rv_playstory --shots=<dir>
##       [--pt_chapter_s=900]  longest a chapter may take, in game seconds
##       [--pt_from=<n>]       start at chapter n (1-4), without what earlier ones carry
##       [--pt_god=0]          play without god mode (the bot will die)
##       [--pt_shots]          a capture at the start, at every stage and at the end
##                             (needs a renderer)
##       [--pt_snowcat]        only the last step: the snowcat, from YARD to the end
##       [--pt_keep_save]      write the story save at the start of the chapter, and
##                             leave it (for a look at the main menu's Continue)
##   Diagnostics at the start of the chapter, instead of playing it:
##       [--pt_islands]        the pieces of the navigation mesh no way leads out of,
##                             and which infected stand on a small one
##       [--pt_probe=ax,az,bx,bz;...]   closest mesh points, the path between, and
##                             what a capsule of the infected's size hits on the way
##       [--pt_colliders=x0,z0,x1,z1]   every collider in that floor area, with extents
##       [--pt_chase=sx,sz,px,pz[,door,ox,oz]]   one infected at s chases the player at
##                             p (the door opened from o first): does it strike?
##
## Every place where the bot cannot get on (stuck, no prompt at the marker, no
## path, a stage that does not move) is written as a FINDING. Where the bot has to
## help itself (a nudge after being stuck), the log says so; that is a finding too.
## The bot aims perfectly, does not sneak and fights everything: its times and the
## damage it would have taken say something about the flow, not about difficulty.
## A developer tool, not a regression test: it is in no validation set, and a run
## that ends with findings is something to read, not a failure of the build.
## Saves go to user://playtest_story.sav, never to the player's story.sav.
## Introduced with the playtest of 2026-12-25.

const Infected := preload("res://scripts/outbreak/infected.gd")
const STORY := "res://scenes/story/story.tres"
const SAVE := "user://playtest_story.sav"
const PHASE := "pt_phase"

var ap
var main
var player: Player
var m: MissionRunner
var god := true
var chapter_limit := 900.0
var shots := false
var _t0 := 0.0
var _stage_t := 0.0
var _last_stage := ""
var _last_obj := ""
var _stuck_total := 0
var _nudges := 0
var _shots_fired := 0
var _kills0 := 0


func _init(autopilot) -> void:
	ap = autopilot
	main = ap.main
	player = ap.player
	m = main.mission
	for a in OS.get_cmdline_user_args():
		if a == "--pt_god=0":
			god = false
		elif a.begins_with("--pt_chapter_s="):
			chapter_limit = float(a.get_slice("=", 1))
		elif a == "--pt_shots":
			shots = true


func L(s: String) -> void:
	ap.L("[%6.1f] %s" % [Game.now(), s])


func finding(s: String) -> void:
	var list: Array = Game.get_meta("pt_findings", [])
	list.append("ch%d %s/%s @%s: %s" % [Game.chapter + 1, m.def.id, m.stage, _v(player.global_position), s])
	Game.set_meta("pt_findings", list)
	L("FINDING: " + s)


func _v(p: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]


func run() -> void:
	var phase := int(Game.get_meta(PHASE, 0))
	if phase == 0:
		var s := load(STORY) as StoryDef
		StorySave.test_path = SAVE
		StorySave.clear()
		Game.story = s
		Game.chapter = 0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--pt_from="):
				Game.chapter = int(a.get_slice("=", 1)) - 1
		Game.selected_mission = s.chapters[Game.chapter].mission
		Game.set_meta("pt_findings", [])
		Game.set_meta("pt_summary", [])
		_go(1)
		return
	StorySave.test_path = SAVE
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pt_probe="):
			await ap._wait(2.0)
			var map: RID = player.get_world_3d().navigation_map
			for pair in a.get_slice("=", 1).split(";"):
				var v := pair.split(",")
				var from := Vector3(float(v[0]), 0.0, float(v[1]))
				var to := Vector3(float(v[2]), 0.0, float(v[3]))
				var cf := NavigationServer3D.map_get_closest_point(map, from)
				var ct := NavigationServer3D.map_get_closest_point(map, to)
				var path := NavigationServer3D.map_get_path(map, cf, to, true)
				L("PROBE %s -> %s: closest(from) %s %.2f m off, closest(to) %s %.2f m off, path %d pts ends %s (%.2f m from target)" % [_v(from), _v(to), _v(cf), Vector2(cf.x-from.x, cf.z-from.z).length(), _v(ct), Vector2(ct.x-to.x, ct.z-to.z).length(), path.size(), _v(path[-1]) if path.size() else "-", Vector2(path[-1].x-to.x, path[-1].z-to.z).length() if path.size() else -1.0])
				var q := PhysicsShapeQueryParameters3D.new()
				var cap := CapsuleShape3D.new()
				cap.radius = 0.32
				cap.height = 1.8
				q.shape = cap
				q.collision_mask = 1
				var hits := []
				for k in 21:
					var at: Vector3 = from.lerp(to, k / 20.0) + Vector3.UP * 0.95
					q.transform = Transform3D(Basis(), at)
					for h in player.get_world_3d().direct_space_state.intersect_shape(q, 4):
						var n: String = str(h.collider.get_path()).get_file()
						if not (n in hits) and h.collider != player:
							hits.append(n)
				L("   capsule sweep blocked by: %s" % [hits])
			return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pt_chase="):
			await _chase_probe(a.substr(len("--pt_chase=")))
			return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pt_colliders="):
			await ap._wait(1.0)
			var r := Array(a.get_slice("=", 1).split(",")).map(func(x): return float(x))
			var q := PhysicsShapeQueryParameters3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(r[2] - r[0], 0.9, r[3] - r[1])
			q.shape = box
			q.collision_mask = 0xFFFFFFFF
			q.collide_with_areas = false
			q.transform = Transform3D(Basis(), Vector3((r[0] + r[2]) * 0.5, 0.55, (r[1] + r[3]) * 0.5))
			for h in player.get_world_3d().direct_space_state.intersect_shape(q, 64):
				var c: CollisionObject3D = h.collider
				var bb := AABB()
				var first := true
				for o in c.get_shape_owners():
					var t: Transform3D = c.global_transform * c.shape_owner_get_transform(o)
					for k in c.shape_owner_get_shape_count(o):
						var sh: Shape3D = c.shape_owner_get_shape(o, k)
						var lb: AABB = sh.get_debug_mesh().get_aabb()
						var wb: AABB = t * lb
						bb = wb if first else bb.merge(wb)
						first = false
				L("COLLIDER %-34s layer %d  x %.2f..%.2f  z %.2f..%.2f  y %.2f..%.2f" % [str(c.get_path()).get_file(), c.collision_layer, bb.position.x, bb.end.x, bb.position.z, bb.end.z, bb.position.y, bb.end.y])
			return
	if "--pt_leaves" in OS.get_cmdline_user_args():
		await ap._wait(1.0)
		await _leaves()
		return
	if "--pt_islands" in OS.get_cmdline_user_args():
		await ap._wait(2.0)
		_islands()
		return
	if "--pt_snowcat" in OS.get_cmdline_user_args():
		await _snowcat()
		return
	await _play_chapter()


## --pt_chase=sx,sz,px,pz[,door,ox,oz]: an infected at s chases the player
## standing at p; the door, if given, was opened from o. Does it get to him?
func _chase_probe(spec: String) -> void:
	var count := 1
	var raw: Array = []                  # "@x:z@x:z": exact places, not snapped to the mesh
	if spec.contains("@"):
		for pl in spec.get_slice("@", 1).split("|"):
			raw.append(Vector3(float(pl.get_slice(":", 0)), 0.0, float(pl.get_slice(":", 1))))
		spec = spec.get_slice("@", 0).trim_suffix(",")
	var parts := Array(spec.split(","))
	if String(parts[-1]).begins_with("n="):
		count = int(String(parts.pop_back()).get_slice("=", 1))
	var v := PackedStringArray(parts)
	var s: Vector3 = main.director.snap(Vector3(float(v[0]), 0.0, float(v[1])))
	var at := Vector3(float(v[2]), 0.05, float(v[3]))
	await ap._wait(1.0)
	var h = _horde()
	player.bot_input = {"god": true}
	player.global_position = at
	player.velocity = Vector3.ZERO
	if v.size() >= 7:
		var d = m.level.door(v[4])
		d.set_locked(false)
		var opener := Node3D.new()
		m.level.add_child(opener)
		opener.global_position = Vector3(float(v[5]), 0.0, float(v[6]))
		if d.is_open():
			d.interact(opener)
			await ap._wait(1.5)
		d.interact(opener)
		await ap._wait(1.5)
		opener.queue_free()
		L("door %s opened from %s: target %.2f" % [v[4], _v(Vector3(float(v[5]), 0.0, float(v[6]))), d.target])
	var pool: Array = h.living().duplicate()
	pool.sort_custom(func(x, y): return x.global_position.distance_to(s) < y.global_position.distance_to(s))
	var chosen: Array = pool.slice(0, count)
	var b = chosen[0]
	for x in h.living():
		if not (x in chosen):
			x.place(Vector3(80, -50, 80), Vector3.FORWARD)   # out of the way
			x.set_physics_process(false)
	for x in chosen:
		if x.state == Infected.S.SLEEP:
			x.get_up()
	await ap._wait(2.5)
	for k in chosen.size():
		var off := Vector3(0.0, 0.0, 0.8 * k) if k % 2 == 1 else Vector3(0.0, 0.0, -0.8 * k)
		if k < raw.size():
			chosen[k].place(raw[k], (at - raw[k]).normalized())
		else:
			chosen[k].place(main.director.snap(s + off), (at - s).normalized())
	player.global_position = at
	var hit0 := float(Game.stats.get("god_absorbed", 0.0))
	var closest := INF
	for i in 30:
		for x in chosen:
			x.rouse(player.global_position, 10.0, 0.0)
		await ap._wait(0.5)
		var flat := Vector2(b.global_position.x - player.global_position.x, b.global_position.z - player.global_position.z).length()
		closest = minf(closest, flat)
		if i % 4 == 0 and chosen.size() > 1:
			L("  t=%.1f %s" % [i * 0.5, " | ".join(chosen.map(func(x): return "%s %s at %s %.2f m vel %.2f" % [x.spawn_id, Infected.S.keys()[x.state], _v(x.global_position), Vector2(x.global_position.x - player.global_position.x, x.global_position.z - player.global_position.z).length(), Vector3(x.velocity.x, 0, x.velocity.z).length()]))])
		if v.size() >= 7 and i % 2 == 0:
			var dd = m.level.door(v[4])
			var cols := []
			for ci in b.get_slide_collision_count():
				cols.append(str(b.get_slide_collision(ci).get_collider().get_path()).get_file())
			L("    door %s target %.2f angle %.2f | %s at %s next %s | hits %s" % [v[4], dd.target, dd.open_angle, b.spawn_id, _v(b.global_position), _v(b.agent.get_next_path_position()), cols])
		if i % 4 == 0 and chosen.size() <= 1:
			var q := PhysicsRayQueryParameters3D.create(b.global_position + Vector3.UP * 1.25, player.get_chest_point(), 1)
			q.exclude = [b.get_rid()]
			var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
			L("  t=%.1f %s state %s at %s, %.2f m, vel %.2f | reaches %s (ray hits %s) may_attack %s cd %.2f know %.1f sees %s dy %.2f" % [i * 0.5, b.spawn_id, Infected.S.keys()[b.state], _v(b.global_position), flat, Vector3(b.velocity.x, 0, b.velocity.z).length(),
				b._reaches(player), str(hit.collider.get_path()).get_file() + "@%.2f" % (b.global_position + Vector3.UP * 1.25).distance_to(hit.position) if hit else "-", h.may_attack(b), b._attack_cd, b._know_t, b._sees_now, player.global_position.y - b.global_position.y])
	var hits := float(Game.stats.get("god_absorbed", 0.0)) - hit0
	ap.require("the infected gets to the player and strikes", hits > 0.0, "closest %.2f m, damage %.0f" % [closest, hits], false)


## Every door opened fully to each side in turn: how much room is left round the
## tip of its leaf, and what is there. A leaf that comes to rest a hand from a
## rack or a desk shuts the way past it, and the navigation does not know.
func _leaves() -> void:
	var doors: Array = m.level.doors.values()
	for side: float in [1.0, -1.0]:
		for d in doors:
			var a: float = d._swing(side)
			d.target = a
			d.open_angle = a
			d.body.rotation.y = a
		for i in 4:
			await player.get_tree().physics_frame
		for d in doors:
			var cs: CollisionShape3D = null
			for c in d.body.get_children():
				if c is CollisionShape3D:
					cs = c
			if cs == null or not (cs.shape is BoxShape3D):
				continue
			var half: Vector3 = (cs.shape as BoxShape3D).size * 0.5
			var t: Transform3D = cs.global_transform
			var e1: Vector3 = t * Vector3(half.x, 0, 0)
			var e2: Vector3 = t * Vector3(-half.x, 0, 0)
			var hinge: Vector3 = d.global_position
			var tip: Vector3 = e1 if e1.distance_to(hinge) > e2.distance_to(hinge) else e2
			tip.y = d.global_position.y + 1.0
			var q := PhysicsShapeQueryParameters3D.new()
			var sph := SphereShape3D.new()
			q.shape = sph
			q.collision_mask = 1
			q.exclude = [d.body.get_rid()]
			var free := 1.5
			var what := "-"
			var r := 0.05
			while r <= 1.5:
				sph.radius = r
				q.transform = Transform3D(Basis(), tip)
				var hits := player.get_world_3d().direct_space_state.intersect_shape(q, 4)
				if not hits.is_empty():
					free = r
					what = str((hits[0].collider as Node).get_path()).get_file()
					break
				r += 0.05
			L("LEAF %-8s side %+d  %.0f deg  tip %s  free %.2f m  (%s)%s" % [d.name, int(side), rad_to_deg(absf(d.target)), _v(tip), free, what, "   <-- PINCH" if free < 0.7 else ""])
	for d in doors:
		d.target = 0.0


## The pieces of the navigation mesh that no way leads out of: polygons joined
## by a shared edge form one piece; every piece but the largest is listed with
## its room, size and where it is. A piece inside a room means furniture has
## shut it off; a piece that is a whole room is usually a locked door.
func _islands() -> void:
	var nm: NavigationMesh = m.level.nav.navigation_mesh
	var verts := nm.get_vertices()
	var n := nm.get_polygon_count()
	var parent := range(n)
	var find := func(x: int) -> int:
		while parent[x] != x:
			parent[x] = parent[parent[x]]
			x = parent[x]
		return x
	var edge_owner := {}
	# Vertices are welded by position (rounded to 5 cm), so touching polygons join.
	var key := func(i: int) -> String:
		var v: Vector3 = verts[i]
		return "%d,%d,%d" % [roundi(v.x * 20.0), roundi(v.y * 5.0), roundi(v.z * 20.0)]
	for pi in n:
		var poly := nm.get_polygon(pi)
		for k in poly.size():
			var a: String = key.call(poly[k])
			var b: String = key.call(poly[(k + 1) % poly.size()])
			var e := a + "|" + b if a < b else b + "|" + a
			if edge_owner.has(e):
				var ra: int = find.call(pi)
				var rb: int = find.call(edge_owner[e])
				if ra != rb:
					parent[ra] = rb
			else:
				edge_owner[e] = pi
	var groups := {}
	for pi in n:
		var r: int = find.call(pi)
		if not groups.has(r):
			groups[r] = {"area": 0.0, "lo": Vector3.INF, "hi": -Vector3.INF, "polys": 0}
		var g: Dictionary = groups[r]
		var poly := nm.get_polygon(pi)
		var c := Vector3.ZERO
		for k in poly.size():
			var v: Vector3 = verts[poly[k]]
			c += v
			g.lo = Vector3(minf(g.lo.x, v.x), minf(g.lo.y, v.y), minf(g.lo.z, v.z))
			g.hi = Vector3(maxf(g.hi.x, v.x), maxf(g.hi.y, v.y), maxf(g.hi.z, v.z))
		for k in range(1, poly.size() - 1):
			g.area += 0.5 * ((verts[poly[k]] - verts[poly[0]]).cross(verts[poly[k + 1]] - verts[poly[0]])).length()
		g.polys += 1
	var list := groups.values()
	list.sort_custom(func(a, b): return a.area > b.area)
	L("ISLANDS %s: %d polygons, %d pieces; the largest %.1f m2" % [m.def.id, n, list.size(), list[0].area])
	for g in list.slice(1):
		var mid: Vector3 = (g.lo + g.hi) * 0.5
		L("  piece %6.1f m2  %3d polys  room '%s'  x %.1f..%.1f  z %.1f..%.1f  y %.1f" % [g.area, g.polys, Game.room_at(mid + Vector3.UP * 0.5), g.lo.x, g.hi.x, g.lo.z, g.hi.z, g.lo.y])
	# Which piece each infected stands on at the start.
	var root_area := {}
	for r in groups:
		root_area[r] = groups[r].area
	var h = _horde()
	if h == null:
		return
	for b in h.all:
		var at: Vector3 = b.global_position
		var found := -1
		var best := INF
		for pi in n:
			var poly := nm.get_polygon(pi)
			var cy := 0.0
			var pts := PackedVector2Array()
			for k in poly.size():
				var v: Vector3 = verts[poly[k]]
				pts.append(Vector2(v.x, v.z))
				cy += v.y
			cy /= poly.size()
			if absf(cy - at.y) < 1.0 and Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), pts) and absf(cy - at.y) < best:
				best = absf(cy - at.y)
				found = pi
		var area: float = root_area[find.call(found)] if found >= 0 else -1.0
		if area < 60.0:
			L("  INFECTED %s at %s (room %s) stands on a piece of %.1f m2%s" % [b.spawn_id, _v(at), b.room(), area, " (not on the mesh)" if found < 0 else ""])


## The last step of the story on its own: the snowcat, from YARD to the end.
func _snowcat() -> void:
	player.bot_input = {"god": true}
	await ap._wait(1.0)
	var cat = m.level.station("snowcat")
	L("SNOWCAT: stage %s, active %s, prompt '%s'" % [m.stage, cat.active, cat.get_prompt(player)])
	m.enter_stage("yard")
	await ap._wait(0.3)
	L("yard: active %s, prompt '%s', _done %s, _progress %.2f" % [cat.active, cat.get_prompt(player), cat._done, cat._progress])
	for i in 40:
		if cat.hold(player, 0.1) >= 1.0:
			break
	await ap._wait(0.5)
	L("after start: stage %s" % m.stage)
	var t := 0.0
	while m.stage == "warm" and t < 90.0:
		await ap._wait(1.0)
		t += 1.0
	L("after %.0f s: stage %s, active %s, prompt '%s', _done %s, _progress %.2f, hold_time %.2f" % [t, m.stage, cat.active, cat.get_prompt(player), cat._done, cat._progress, cat.hold_time])
	var got := 0.0
	for i in 40:
		got = cat.hold(player, 0.1)
		if got >= 1.0:
			break
	await ap._wait(0.5)
	L("after DRIVE held: returned %.2f, stage %s, state %s" % [got, m.stage, Game.State.keys()[Game.state]])
	ap.require("the snowcat ends the story", Game.state == Game.State.COMPLETE, "stage %s" % m.stage, false)


func _go(phase: int, next := false) -> void:
	Game.set_meta(PHASE, phase)
	Game.set_meta("rv_reload_pending", true)
	if next:
		main.next_chapter()
	else:
		main.get_tree().reload_current_scene()


# ------------------------------------------------------------------ chapter
func _play_chapter() -> void:
	player.bot_input = {"god": god}
	_t0 = Game.now()
	_kills0 = int(Game.stats.get("kills", 0))
	L("=== CHAPTER %d: %s (%s), god=%s" % [Game.chapter + 1, m.def.id, Game.story.chapters[Game.chapter].title, god])
	L("weapons: %s, bottles %d" % [_arms(), player.bottles])
	player.damaged.connect(func(amount: float, _from: Vector3): _hits.append([Game.now(), amount]))
	await ap._wait(1.5)
	if "--pt_keep_save" in OS.get_cmdline_user_args():
		StorySave.write()
		L("saved: '%s'" % StorySave.describe())
	var nmap: RID = player.get_world_3d().navigation_map
	L(_nav_state())
	L("NAV map iteration %d, regions %d, active %s; path start->objective %d points" % [NavigationServer3D.map_get_iteration_id(nmap),
		NavigationServer3D.map_get_regions(nmap).size(), NavigationServer3D.map_is_active(nmap), _path(Game.objective_pos).size()])
	await _shot("start")
	var fail_t := 0.0
	while Game.now() - _t0 < chapter_limit:
		if Game.state == Game.State.COMPLETE:
			break
		if not player.alive:
			finding("the player died (god=%s); the bot restarts from the checkpoint" % god)
			_summary("DIED")
			_stop()
			return
		_watch_stage()
		_sample_fps()
		await _step()
	_stop()
	var secs := Game.now() - _t0
	if Game.state != Game.State.COMPLETE:
		finding("the chapter was not finished within %.0f s (stage '%s', objective '%s')" % [chapter_limit, m.stage, Game.objective_text])
		_summary("NOT FINISHED")
		_end()
		return
	_summary("DONE")
	await _shot("complete")
	if main.more_story():
		_go(int(Game.get_meta(PHASE, 1)) + 1, true)
	else:
		L("=== THE STORY IS FINISHED")
		_end()


var _fps: Array[float] = []
var _fps_t := 0

func _sample_fps() -> void:
	var now := Time.get_ticks_msec()
	if now - _fps_t >= 1000:
		_fps_t = now
		_fps.append(Performance.get_monitor(Performance.TIME_FPS))


var _hits: Array = []

## The most damage taken in any 10 s: above 100, a player without god mode is dead
## (regeneration only starts after a pause).
func _worst_window() -> float:
	var worst := 0.0
	for i in _hits.size():
		var sum := 0.0
		for j in range(i, _hits.size()):
			if _hits[j][0] - _hits[i][0] > 10.0:
				break
			sum += _hits[j][1]
		worst = maxf(worst, sum)
	return worst


func _fps_text() -> String:
	if _fps.size() < 3:
		return "fps n/a"
	var f := _fps.slice(2)
	f.sort()
	var sum := 0.0
	for x in f:
		sum += x
	return "fps avg %.0f min %.0f p5 %.0f" % [sum / f.size(), f[0], f[int(f.size() * 0.05)]]


func _summary(result: String) -> void:
	var line := "ch%d %-24s %-12s %5.0f s  kills %d  shots %d  stuck %d  nudges %d  damage absorbed %.0f (worst 10 s: %.0f)  left: %s bottles %d  %s" % [
		Game.chapter + 1, m.def.id, result, Game.now() - _t0, int(Game.stats.get("kills", 0)) - _kills0, _shots_fired,
		_stuck_total, _nudges, float(Game.stats.get("god_absorbed", 0.0)), _worst_window(), _arms(), player.bottles, _fps_text()]
	var list: Array = Game.get_meta("pt_summary", [])
	list.append(line)
	Game.set_meta("pt_summary", list)
	L("SUMMARY " + line)


func _end() -> void:
	L("======== PLAYTEST SUMMARY ========")
	for s in Game.get_meta("pt_summary", []):
		L("  " + s)
	var f: Array = Game.get_meta("pt_findings", [])
	L("======== FINDINGS (%d) ========" % f.size())
	for s in f:
		L("  - " + s)
	ap.require("the bot played the story to its end", Game.state == Game.State.COMPLETE and not main.more_story(), "%d findings" % f.size(), false)
	if not "--pt_keep_save" in OS.get_cmdline_user_args():
		StorySave.clear()
	StorySave.test_path = ""


func _arms() -> String:
	return ", ".join(player.weapons.map(func(w): return "%s %d+%d" % [w.id, w.ammo, w.reserve]))


func _watch_stage() -> void:
	if m.stage != _last_stage:
		L("STAGE -> %s after %.1f s in '%s'" % [m.stage, Game.now() - _stage_t, _last_stage])
		_last_stage = m.stage
		_stage_t = Game.now()
		_shot("stage_" + m.stage)
	if Game.objective_text != _last_obj:
		_last_obj = Game.objective_text
		L("OBJECTIVE '%s' at %s" % [_last_obj, _v(Game.objective_pos)])


func _shot(tag: String) -> void:
	if shots:
		await ap.shot("pt_ch%d_%s_%s" % [Game.chapter + 1, m.def.id, tag])


func _stop() -> void:
	player.bot_input = {"god": god}


# ------------------------------------------------------------------ one decision
var _target_stage := ""
var _beat := 0.0
var _tried_here := 0.0
var _stage_stall_warned := ""

func _step() -> void:
	await player.get_tree().physics_frame
	# Enemies first.
	var foe = _threat()
	if foe != null:
		await _fight(foe)
		return
	if await _loot():
		return
	var goal: Vector3 = Game.objective_pos
	if Game.now() - _stage_t > 150.0 and _stage_stall_warned != m.stage:
		_stage_stall_warned = m.stage
		finding("stage '%s' has not moved for 150 s (objective '%s')" % [m.stage, Game.objective_text])
	if goal == Vector3.ZERO:
		# Waiting stages (a lift coming, an engine warming): stand and watch.
		await _idle(0.5)
		return
	var flat := Vector2(goal.x - player.global_position.x, goal.z - player.global_position.z).length()
	if Game.now() - _beat > 10.0:
		_beat = Game.now()
		L("... %s, stage %s, %.1f m from the marker; %s" % [_v(player.global_position), m.stage, flat, _nav_state()])
	if flat > 1.6:
		var path := _path(goal)
		var at_end := path.size() > 0 and Vector2(path[-1].x - player.global_position.x, path[-1].z - player.global_position.z).length() < 0.9
		if not at_end:
			await _walk(goal, 1.4)
			return
		# The navigation ends short of the marker (a vehicle, a console on a wall):
		# use what is in reach from here, or step straight toward it.
		if flat < 4.5 and await _use_here(goal):
			return
		await _walk_straight(goal, 1.5, 1.4)
		if flat >= 4.5:
			return
	# At the marker: find something to use.
	if await _use_here(goal):
		return
	# Nothing to use: something to break (the capacitors), a door to go through,
	# or a place to stand in.
	if await _break_here(goal):
		return
	if await _through_door(goal):
		return
	if await _explore(goal):
		return
	await _idle(0.5)
	_tried_here += 0.5
	if _tried_here > 20.0:
		_tried_here = 0.0
		finding("at the objective marker for 20 s and nothing to use: '%s'" % Game.objective_text)


func _idle(secs: float) -> void:
	player.bot_input = {"god": god}
	await ap._wait(secs)


func _nav_state() -> String:
	var nr: NavigationRegion3D = m.level.nav
	var nm := nr.navigation_mesh
	var nmap: RID = player.get_world_3d().navigation_map
	return "NAVSTATE polys %d verts %d baking %s region-enabled %s map-iter %d snap(player) %s (player %s)" % [
		nm.get_polygon_count() if nm else -1, nm.get_vertices().size() if nm else -1, nr.is_baking(), nr.enabled,
		NavigationServer3D.map_get_iteration_id(nmap), _v(main.director.snap(player.global_position)), _v(player.global_position)]


# ------------------------------------------------------------------ walking
func _path(to: Vector3) -> PackedVector3Array:
	var map: RID = player.get_world_3d().navigation_map
	return NavigationServer3D.map_get_path(map, main.director.snap(player.global_position), main.director.snap(to), true)


## Walk toward `to` with the movement input, at most ~6 s per call, so that
## threats and stage changes are seen in between.
func _walk(to: Vector3, arrive: float) -> void:
	var path := _path(to)
	if path.size() < 2:
		if path.is_empty() or path[-1].distance_to(main.director.snap(to)) > 2.0:
			if not Game.has_meta("pt_nopath_" + m.stage):
				Game.set_meta("pt_nopath_" + m.stage, true)
				finding("no navigation path to the objective %s" % _v(to))
		# Straight at it, then.
		path = PackedVector3Array([player.global_position, to])
	elif path[-1].distance_to(main.director.snap(to)) > 2.5 and not Game.has_meta("pt_short_" + m.stage):
		Game.set_meta("pt_short_" + m.stage, true)
		finding("the path to the objective ends %.1f m short of it (%s)" % [path[-1].distance_to(main.director.snap(to)), _v(to)])
	var i := 1
	var t := 0.0
	var check_pos := player.global_position
	var check_t := 0.0
	var stuck := 0
	var stage := m.stage
	while t < 6.0 and i < path.size():
		if m.stage != stage or Game.state == Game.State.COMPLETE or _threat() != null:
			break
		var wp: Vector3 = path[i]
		var d := wp - player.global_position
		d.y = 0.0
		if d.length() < 0.45 or (i == path.size() - 1 and Vector2(to.x - player.global_position.x, to.z - player.global_position.z).length() < arrive):
			i += 1
			if i >= path.size():
				break
			continue
		var yaw := atan2(-d.x, -d.z)
		player.rotation.y = lerp_angle(player.rotation.y, yaw, 0.35)
		player._pitch = lerpf(player._pitch, -0.05, 0.2)
		var near_end := Vector2(to.x - player.global_position.x, to.z - player.global_position.z).length() < 4.0
		player.bot_input = {"god": god, "move": Vector2(0, -1), "sprint": not near_end and _quiet_ok()}
		await player.get_tree().physics_frame
		var dt := player.get_physics_process_delta_time()
		t += dt
		check_t += dt
		if check_t > 0.8:
			if player.global_position.distance_to(check_pos) < 0.35:
				stuck += 1
				await _unstick(stuck, wp)
				if stuck >= 4:
					_nudges += 1
					finding("stuck walking to %s; nudged %.1f m forward along the path" % [_v(to), player.global_position.distance_to(wp)])
					player.global_position = wp + Vector3.UP * 0.1
					player.velocity = Vector3.ZERO
					stuck = 0
			else:
				stuck = 0
			check_pos = player.global_position
			check_t = 0.0
	player.bot_input = {"god": god}


## In the story the infected hear: sprint only while nobody is near.
func _quiet_ok() -> bool:
	var h = _horde()
	if h == null:
		return true
	for b in h.living():
		if b.state == Infected.S.SLEEP and b.global_position.distance_to(player.global_position) < 14.0:
			return false
	return true


## What is in front of the player at knee, waist and chest height, toward `to`.
func _blocker(to: Vector3) -> String:
	var dir := to - player.global_position
	dir.y = 0.0
	dir = dir.normalized()
	var out := []
	for h: float in [0.06, 0.15, 0.3, 0.9, 1.5]:
		var a := player.global_position + Vector3.UP * h
		var q := PhysicsRayQueryParameters3D.create(a, a + dir * 1.2, 0xFFFFFFFF)
		q.exclude = [player.get_rid()]
		var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			out.append("%.1fm: free" % h)
		else:
			var c: Node = hit.collider
			var path := str(c.get_path()).replace("/root/", "")
			if path.length() > 90:
				path = "..." + path.right(90)
			out.append("%.1fm: %s layer %d at %.2f m" % [h, path, c.get("collision_layer"), a.distance_to(hit.position)])
	# The floor just ahead: a step or a hole the capsule cannot take.
	var ahead := player.global_position + dir * 0.6 + Vector3.UP * 1.0
	var fq := PhysicsRayQueryParameters3D.create(ahead, ahead + Vector3.DOWN * 3.0, 1)
	fq.exclude = [player.get_rid()]
	var fh := player.get_world_3d().direct_space_state.intersect_ray(fq)
	if not fh.is_empty():
		out.append("floor 0.6 m ahead at %+.2f m (%s)" % [(fh.position as Vector3).y - player.global_position.y, str(fh.collider.get_path()).get_file()])
	out.append("on floor %s, velocity %.2f" % [player.is_on_floor(), Vector3(player.velocity.x, 0, player.velocity.z).length()])
	return "; ".join(out)


## Everything within a hand of the player's body, on any layer.
func _touching() -> String:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.8
	q.shape = cap
	q.collision_mask = 0xFFFFFFFF
	q.transform = Transform3D(Basis(), player.global_position + Vector3.UP * 0.9)
	q.exclude = [player.get_rid()]
	var out := []
	for h in player.get_world_3d().direct_space_state.intersect_shape(q, 12):
		var c: Object = h.collider
		var nm := str(c.get_path()).get_file() if c is Node else str(c)
		if c is Node and (c as Node).get_parent() != null:
			nm = (c as Node).get_parent().name + "/" + nm
		var extra := ""
		if c is Teslabot:
			extra = " (robot %s, %s)" % [c.spawn_id, Teslabot.S.keys()[c.state]]
		out.append("%s layer %s%s at %s" % [nm, c.get("collision_layer"), extra, _v((c as Node3D).global_position) if c is Node3D else "?"])
	return ", ".join(out)


## Not moving: a closed door in the way, a corner, something low.
var _blocked_logged := {}

func _unstick(n: int, wp: Vector3) -> void:
	_stuck_total += 1
	var cell := "%d,%d" % [roundi(player.global_position.x), roundi(player.global_position.z)]
	_blocked_logged[cell] = int(_blocked_logged.get(cell, 0)) + 1
	if _blocked_logged[cell] == 3:
		finding("stuck again and again here, walking to %s. In front: %s. Touching: %s" % [_v(wp), _blocker(wp), _touching()])
	var door := _door_near(2.6)
	if door != null and door.is_open() and n >= 2 and _blocker(wp).contains(str(door.name)):
		L("open leaf of %s in the way (target %.2f rad, player on the %s side, leaf at %.2f rad): closing and opening it again" % [
			door.name, door.target, "+Z" if door.to_local(player.global_position).z > 0.0 else "-Z", door.open_angle])
		if not Game.has_meta("pt_leaf_" + str(door.name)):
			Game.set_meta("pt_leaf_" + str(door.name), true)
			finding("the open leaf of %s stands in the way of the path; it had to be closed and opened again" % door.name)
		await _aim_and_tap(_door_center(door) + Vector3.UP * 1.1)
		await ap._wait(1.2)
		await _aim_and_tap(_door_center(door) + Vector3.UP * 1.1)
		await ap._wait(1.0)
		return
	if door != null and not door.is_open():
		if door.locked:
			L("stuck at a LOCKED door %s ('%s')" % [door.name, door.get_prompt(player)])
		else:
			L("door %s in the way: opening it" % door.name)
			await _aim_and_tap(_door_center(door) + Vector3.UP * 1.1)
			await ap._wait(0.6)
			return
	match n:
		1:
			player.bot_input = {"god": god, "move": Vector2(0.8 if randf() < 0.5 else -0.8, -0.4)}
			await ap._wait(0.4)
		2:
			player.bot_input = {"god": god, "move": Vector2(0, 1)}
			await ap._wait(0.35)
			player.bot_input = {"god": god, "move": Vector2(0, -1), "jump": true}
			await ap._wait(0.4)
		_:
			player.bot_input = {"god": god, "crouch_set": true, "move": Vector2(0, -1)}
			await ap._wait(0.6)
			player.bot_input = {"god": god, "crouch_set": false}
			await ap._wait(0.2)


func _door_near(r: float) -> Node:
	var best: Node = null
	var bd := r
	for d in m.level.doors.values():
		var dist: float = _door_center(d).distance_to(player.global_position)
		if dist < bd:
			bd = dist
			best = d
	return best


func _aim(at: Vector3) -> void:
	var cam := player.camera.global_position
	var d := at - cam
	player.rotation.y = atan2(-d.x, -d.z)
	player._pitch = asin(clampf(d.normalized().y, -1, 1))
	player._recoil_pitch = 0.0


func _aim_and_tap(at: Vector3) -> void:
	_aim(at)
	await player.get_tree().physics_frame
	player.bot_input = {"god": god, "interact_tap": true}
	await player.get_tree().physics_frame
	player.bot_input = {"god": god}


# ------------------------------------------------------------------ using things
## Look around at the marker for a prompt, and use it. True if something was used.
func _use_here(goal: Vector3) -> bool:
	var aims: Array[Vector3] = [goal, goal + Vector3.UP * 0.5, goal - Vector3.UP * 0.5, goal - Vector3.UP * 1.0]
	for st in _stations_near(goal, 3.0):
		aims.push_front((st as Node3D).global_position + Vector3.UP * 0.2)
		aims.push_front((st as Node3D).global_position)
	for a in aims:
		_aim(a)
		await player.get_tree().physics_frame
		await player.get_tree().physics_frame
		var f = player._focus
		if f == null or not is_instance_valid(f):
			continue
		var prompt: String = f.get_prompt(player)
		if prompt == "" or (f is Node3D and _is_door(f)):
			continue
		var bkey := "%s|%s" % [m.stage, f.get_instance_id()]
		if int(_useless.get(bkey, 0)) >= 2:
			continue
		L("USE '%s' (%s)" % [prompt, f.name])
		var stage := m.stage
		var obj := Game.objective_text
		var counts := true
		if f.has_method("hold"):
			var t := 0.0
			while t < 25.0 and is_instance_valid(f) and m.stage == stage and Game.objective_text == obj and _threat() == null:
				player.bot_input = {"god": god, "interact": true}
				_aim(a)
				await player.get_tree().physics_frame
				t += player.get_physics_process_delta_time()
				if player._focus != f and is_instance_valid(f):
					break
				if is_instance_valid(f) and f.get_prompt(player) != prompt:
					break
			player.bot_input = {"god": god}
			counts = t >= 3.0 and _threat() == null
			if t >= 25.0 and not prompt.contains("EMPTY"):
				finding("held F on '%s' for 25 s and nothing happened" % prompt)
		else:
			player.bot_input = {"god": god, "interact_tap": true}
			await player.get_tree().physics_frame
			player.bot_input = {"god": god}
		await ap._wait(0.4)
		if counts and m.stage == stage and Game.objective_text == obj:
			_useless[bkey] = int(_useless.get(bkey, 0)) + 1
			if _useless[bkey] == 2:
				L("'%s' does nothing here; looking past it" % prompt)
		_tried_here = 0.0
		return true
	if not _useless.is_empty():
		for st in _stations_near(goal, 3.0):
			if "active" in st and st.active and (st as Node3D).global_position.distance_to(goal) < 1.2 and int(_useless.get("%s|%s" % [m.stage, st.get_instance_id()], 0)) < 2 and not Game.has_meta("pt_hidden_" + m.stage):
				Game.set_meta("pt_hidden_" + m.stage, true)
				finding("'%s' at the marker cannot be looked at: the ray hits something else first (%s)" % [st.get_prompt(player), _ray_hit_at((st as Node3D).global_position)])
	return false


var _useless := {}

func _ray_hit_at(at: Vector3) -> String:
	_aim(at)
	var a := player.camera.global_position
	var q := PhysicsRayQueryParameters3D.create(a, a + (at - a).normalized() * 2.4, 1 | (1 << 4))
	q.collide_with_areas = true
	q.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return "nothing within 2.4 m, %.1f m away" % a.distance_to(at)
	return "%s at %.2f m" % [str(hit.collider.get_path()).get_file(), a.distance_to(hit.position)]


func _is_door(n: Node) -> bool:
	return m.level.doors.values().has(n)


func _stations_near(at: Vector3, r: float) -> Array:
	var out := []
	for n in m.level.find_children("*", "StaticBody3D", true, false):
		if n.has_method("get_prompt") and (n as Node3D).global_position.distance_to(at) < r:
			out.append(n)
	for n in m.level.find_children("*", "Area3D", true, false):
		if n.has_method("get_prompt") and (n as Node3D).global_position.distance_to(at) < r:
			out.append(n)
	return out


## What a player picks up on the way: weapons, ammunition, bottles, within a few metres.
const LOOT_WORDS := ["TAKE", "PICK UP", "RIFLE", "SHOTGUN", "AMMO", "ROUNDS", "BOTTLE", "SUPPRESSOR", "MEDKIT", "MAGAZINE"]
var _looted := {}

func _loot() -> bool:
	var best: Node3D = null
	var bd := 7.0
	for st in _stations_near(player.global_position, 7.0):
		if _is_door(st) or int(_looted.get(st, 0)) >= 2:
			continue
		if "active" in st and not st.active:
			continue
		var pr: String = st.get_prompt(player)
		if pr == "" or pr.contains("EMPTY") or pr.contains("HELD") or pr.contains("FULL"):
			continue
		if not LOOT_WORDS.any(func(w): return pr.contains(w)):
			continue
		if pr.contains("LIFT"):
			continue
		var d := (st as Node3D).global_position.distance_to(player.global_position)
		if d < bd:
			bd = d
			best = st
	if best == null:
		return false
	_looted[best] = int(_looted.get(best, 0)) + 1
	L("loot: '%s' %.1f m away" % [best.get_prompt(player), bd])
	if bd > 1.4:
		await _walk(best.global_position, 1.2)
	await _use_here(best.global_position)
	L("  now: %s, bottles %d" % [_arms(), player.bottles])
	return true


## Nothing at the marker: look around the room for something that offers a prompt,
## as a person would who has walked in and sees it.
var _explored := {}

func _explore(goal: Vector3) -> bool:
	var cands := []
	for st in _stations_near(goal, 10.0):
		if _is_door(st) or _explored.get(st, 0) >= 2:
			continue
		if "active" in st and not st.active:
			continue
		if st.get_prompt(player) == "":
			continue
		cands.append(st)
	if cands.is_empty():
		return false
	cands.sort_custom(func(a, b): return a.global_position.distance_to(goal) < b.global_position.distance_to(goal))
	var st: Node3D = cands[0]
	_explored[st] = _explored.get(st, 0) + 1
	var gap := st.global_position.distance_to(goal)
	if gap > 3.0 and not Game.has_meta("pt_far_" + m.stage):
		Game.set_meta("pt_far_" + m.stage, true)
		L("NOTE: what is to be used ('%s') is %.1f m from the objective marker" % [st.get_prompt(player), gap])
	L("explore: to '%s' at %s" % [st.get_prompt(player), _v(st.global_position)])
	await _walk(st.global_position, 1.3)
	if Vector2(st.global_position.x - player.global_position.x, st.global_position.z - player.global_position.z).length() > 2.2:
		return true
	if not await _use_here(st.global_position):
		finding("next to '%s' but the prompt does not show when looking at it" % st.get_prompt(player))
	return true


## A door at the marker: open it if it is shut, and go through to the other side.
var _door_tries := {}

func _through_door(goal: Vector3) -> bool:
	var door: Node3D = null
	var bd := 3.0
	for d in m.level.doors.values():
		var dist: float = _door_center(d).distance_to(goal)
		if dist < bd:
			bd = dist
			door = d
	if door == null:
		return false
	var key := "%s/%s" % [m.stage, door.name]
	_door_tries[key] = int(_door_tries.get(key, 0)) + 1
	if _door_tries[key] > 4:
		return false
	if door.locked:
		finding("the objective marker is at door %s, and it is locked ('%s')" % [door.name, door.get_prompt(player)])
		return false
	var c := _door_center(door)
	var n: Vector3 = door.global_transform.basis.z
	n = Vector3(n.x, 0, n.z).normalized()
	var side := -1.0 if door.to_local(player.global_position).z > 0.0 else 1.0
	# Stand square in front of it first.
	await _walk_straight(c - n * side * 1.3, 3.0, 0.3)
	if not door.is_open():
		await _aim_and_tap(c + Vector3.UP * 1.1)
		await ap._wait(0.8)
		L("door %s at the marker: opened=%s ('%s')" % [door.name, door.is_open(), door.get_prompt(player)])
	await _walk_straight(c + n * side * 2.5, 5.0, 0.4)
	return true


func _door_center(d: Node3D) -> Vector3:
	return d.global_position + d.global_transform.basis.x * (float(d.get("width")) * 0.5)


## Straight at a point with the movement keys, no navigation (a door the
## navigation is closed through for the infected, a lift car).
func _walk_straight(to: Vector3, secs: float, arrive: float) -> void:
	var t := 0.0
	while t < secs:
		var d := to - player.global_position
		d.y = 0.0
		if d.length() < arrive:
			break
		player.rotation.y = atan2(-d.x, -d.z)
		player.bot_input = {"god": god, "move": Vector2(0, -1)}
		await player.get_tree().physics_frame
		t += player.get_physics_process_delta_time()
	player.bot_input = {"god": god}


## Something at the marker that takes damage and is not dead yet (the capacitor stacks).
func _break_here(goal: Vector3) -> bool:
	for n in _stations_near(goal, 3.0):
		if "dead" in n and not n.dead and n.has_method("destroy"):
			L("BREAK %s" % n.name)
			_best_weapon(false)
			var t := 0.0
			while not n.dead and t < 20.0 and _threat() == null:
				if player.weapon().id == "knife" and (n as Node3D).global_position.distance_to(player.global_position) > 1.5:
					await _walk((n as Node3D).global_position, 1.3)
					t += 1.0
					continue
				_aim((n as Node3D).global_position + Vector3.UP * 0.6)
				await _shoot_once()
				t += 0.25
			if not n.dead:
				finding("could not break %s in 20 s" % n.name)
			return true
	return false


# ------------------------------------------------------------------ fighting
func _horde():
	return m.logic.get("horde") if m.logic else null


## The nearest enemy that is coming for the player and can be seen.
var _ignore := {}
var _fights := {}

func _threat() -> Node:
	var best: Node = null
	var bd := 16.0
	var eye := player.camera.global_position
	var h = _horde()
	if h != null:
		for b in h.living():
			if b.state in [Infected.S.CHASE] or (b.state in [Infected.S.INVESTIGATE, Infected.S.SEARCH] and b.global_position.distance_to(player.global_position) < 5.0):
				var d: float = b.global_position.distance_to(player.global_position)
				if d < bd and Game.now() > float(_ignore.get(b, 0.0)) and _los(eye, b.eye_pos()):
					bd = d
					best = b
	var armed := player.weapons.any(func(w): return w.id != "knife" and w.ammo + w.reserve > 0)
	for bot in main.director.bots:
		if not armed:
			break                       # a knife against a robot: better to get on with it
		if is_instance_valid(bot) and bot.state != Teslabot.S.DEAD and not bot.is_dormant() and bot.state == Teslabot.S.COMBAT:
			var d: float = bot.global_position.distance_to(player.global_position)
			if d < 30.0 and Game.now() > float(_ignore.get(bot, 0.0)) and _los(eye, bot.eye_pos()):
				if best == null or d < bd:
					bd = d
					best = bot
	return best


func _los(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	q.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or (hit.position as Vector3).distance_to(b) < 0.6


func _alive(foe: Node) -> bool:
	if not is_instance_valid(foe):
		return false
	if foe is Teslabot:
		return foe.state != Teslabot.S.DEAD
	return not foe.is_dead()


func _fight(foe: Node) -> void:
	var is_bot := foe is Teslabot
	L("FIGHT %s %s at %.1f m" % ["robot" if is_bot else "infected", foe.name, foe.global_position.distance_to(player.global_position)])
	var t := 0.0
	await player.get_tree().physics_frame      # every decision costs at least a frame
	while _alive(foe) and t < 12.0:
		var dist: float = foe.global_position.distance_to(player.global_position)
		var close := dist < 1.9 and not is_bot
		_best_weapon(close)
		var aim_at: Vector3 = foe.eye_pos() if not is_bot else foe.global_position + Vector3.UP * 1.2
		_aim(aim_at)
		if not _los(player.camera.global_position, aim_at) and not close:
			_ignore[foe] = Game.now() + 2.0
			break
		if player.weapon().id == "knife" and dist > 1.7 and not is_bot:
			# Dry, or the knife is out: walk up to it.
			player.bot_input = {"god": god, "move": Vector2(0, -1)}
			await player.get_tree().physics_frame
			await player.get_tree().physics_frame
			t += 0.04
			continue
		await _shoot_once()
		t += 0.25
	if not _alive(foe):
		L("  down after %.1f s" % t)
	else:
		_fights[foe] = int(_fights.get(foe, 0)) + 1
		if not is_bot and (foe.state != Infected.S.CHASE or _fights[foe] >= 3):
			_ignore[foe] = Game.now() + 30.0
		if _fights[foe] == 2 and not is_bot:
			L("  between: " + _blocker(foe.global_position))
			finding("infected %s (%s, state %s) stays %.1f m away at %s and does not come closer or die; nav target %s" % [
				foe.get("spawn_id"), foe.room(), Infected.S.keys()[foe.state], foe.global_position.distance_to(player.global_position),
				_v(foe.global_position), _v(foe.agent.target_position) if foe.get("agent") != null else "?"])
			if foe.get("agent") != null:
				var nxt: Vector3 = foe.agent.get_next_path_position()
				var onmesh: Vector3 = main.director.snap(foe.global_position)
				L("  infected velocity %.2f, navigation finished %s, target reachable %s, distance to target %.2f" % [
					Vector3(foe.velocity.x, 0, foe.velocity.z).length(), foe.agent.is_navigation_finished(), foe.agent.is_target_reachable(), foe.agent.distance_to_target()])
				L("  stun %.2f at_door %s door_work %.2f attack_t %.2f push %s has_move %s speed %.2f next %s (%.2f m) off-mesh %.2f m, path %d pts idx %d, know %.1f sees %s" % [
					foe._stun, foe._at_door, foe._door_work, foe._attack_t, _v(foe._push), foe._has_move, foe._speed, _v(nxt), Vector2(nxt.x - foe.global_position.x, nxt.z - foe.global_position.z).length(),
					Vector2(onmesh.x - foe.global_position.x, onmesh.z - foe.global_position.z).length(), foe.agent.get_current_navigation_path().size(), foe.agent.get_current_navigation_path_index(), foe._know_t, foe._sees_now])


## Rifle against robots or far away, pistol otherwise, the knife when close or dry.
func _best_weapon(close: bool) -> void:
	var want := -1
	if close:
		want = _index("knife")
	else:
		for id in ["rifle", "shotgun", "smg", "pistol"]:
			var i := _index(id)
			if i >= 0 and player.weapons[i].ammo + player.weapons[i].reserve > 0:
				want = i
				break
		if want < 0:
			want = _index("knife")
	if want >= 0 and want != player.current:
		player._request_switch(want)


func _index(id: String) -> int:
	for i in player.weapons.size():
		if player.weapons[i].id == id:
			return i
	return -1


func _shoot_once() -> void:
	var w: Weapon = player.weapon()
	if w.id != "knife" and w.ammo == 0 and w.reserve > 0 and not w.is_reloading():
		w.start_reload()
	player.bot_input = {"god": god, "fire": true}
	await player.get_tree().physics_frame
	await player.get_tree().physics_frame
	player.bot_input = {"god": god}
	if w.id != "knife":
		_shots_fired += 1
	await ap._wait(0.2)
