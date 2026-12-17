extends RefCounted
## SILENT OUTBREAK tests, driven by the autopilot (validation builds only).
## All GPU-independent; run with
##   --mission=res://scenes/levels/silent_outbreak/silent_outbreak_mission.tres
##
##   --so_acoustics  sound through the building (concept Phase 2 acceptance):
##                     * the portal graph derived from the level matches the
##                       room graph of Appendix B;
##                     * an unsuppressed shot in the pump station reaches the
##                       tunnel and the corridor through open doorways, and
##                       not the Turbine Hall behind two closed doors;
##                     * a listener behind a closed door hears it from the
##                       door, not from the source;
##                     * the moan of an infected stops at a closed door;
##                     * a round striking metal makes its own noise where it
##                       lands; fitting the suppressor lowers a shot's tier;
##                     * a takedown from behind emits only tier 1;
##                     * live: a shot in the pump station stirs the feeder and
##                       leaves the dock and the Turbine Hall asleep.
##   --so_route      the slice is completed with zero shots fired: the
##                   objective chain from the office to the lift, by the
##                   player's own actions (pickups, the lift panel, boarding).
##   --so_tour       a scripted play-through with real movement (evidence and
##                   an integration check, not a balance test): listen at the
##                   door, sneak behind the feeder and take it down, climb to
##                   the gallery, knife-check a body, take the duty pistol;
##                   the medic's bag in the tunnel, fit the suppressor, a
##                   suppressed head shot there, a
##                   bottle thrown to pull the corridor, the key, the lift,
##                   the crawlway, the lift. --so_record keeps the HUD.
##   --so_checkpoint the last-stand checkpoint: take down the feeder, take the
##                   pistol (checkpoint), die, restart from it: the stage, the
##                   pistol and rounds, the pistol gone from the floor, the feeder still
##                   dead, the infected calm, no script errors.
##   --so_perf       frame times on fixed views with the infected live and the
##                   flashlight on, then during the lift finale (every
##                   infected awake and converging). Run per preset with
##                   --quality=2 (High) or 3 (Ultra).
##   --so_look --views="name@x,y,z@tx,ty,tz|..."  captures (evidence, no
##                   checks): the infected stay; --so_light switches the
##                   flashlight on, --so_hud keeps the interface,
##                   --so_settle=<s> waits before the first view.

var ap
var main
var player: Player
var m: MissionRunner
var kit: OutbreakKit
var _sounds: Array = []


func _init(autopilot) -> void:
	ap = autopilot
	main = ap.main
	player = ap.player
	m = main.mission
	kit = player.tools as OutbreakKit
	Game.sound.connect(func(pos, tier, kind, source): _sounds.append({"pos": pos, "tier": tier, "kind": kind, "source": source}))


func L(s: String) -> void:
	ap.L(s)


func req(name: String, ok: bool, detail := "") -> bool:
	return ap.require(name, ok, detail, false)


func _unit(id: String) -> Infected:
	return m.bots.get(id) as Infected


func _door_open(id: String, open: bool) -> void:
	var d: Door = main.level.door(id)
	d.target = 1.5 if open else 0.0
	d.open_angle = d.target
	d.body.rotation.y = d.target


# ================================================================== acoustics
func acoustics() -> void:
	var ac: OutbreakAcoustics = OutbreakAcoustics.instance
	req("SILENT OUTBREAK is running (mode outbreak, acoustics, kit)", Game.mode == "outbreak" and ac != null and kit != null, Game.mode)
	if ac == null or kit == null:
		return
	# --- The graph (Appendix B) ---
	var want := {"D1": ["corridor", "dock"], "D2": ["corridor", "office"], "D3": ["corridor", "hall"], "D4": ["hall", "servers"],
		"D5": ["control", "servers"], "D6": ["control", "hall"], "D7": ["corridor", "servers"], "D8": ["office", "pump"],
		"D9": ["corridor", "tunnel"], "D9b": ["pump", "tunnel"], "D10": ["hall", "switchgear"], "D11": ["control", "switchgear"]}
	var got := {}
	for p in ac.portals:
		var pair := [String(p.a), String(p.b)]
		pair.sort()
		got[String(p.id)] = pair
	var bad: Array = []
	for id in want:
		var w: Array = want[id]
		w.sort()
		if got.get(id, []) != w:
			bad.append("%s %s (want %s)" % [id, got.get(id, "missing"), w])
	req("the portal graph derived from the doors matches Appendix B (12 doors)", bad.is_empty(), ", ".join(bad))
	req("the passages without a door are in the graph (crawlway both ends, shutter)", got.has("pump-crawl") and got.has("crawl-dock") and got.has("passage-dock"), str(got.keys()))
	# --- A shot in the pump station ---
	_door_open("D8", false)
	_door_open("D9b", true)
	_door_open("D9", true)
	var shot := Vector3(-15.0, 1.2, -16.0)
	var tunnel := ac.hear_at(shot, 4.0, Vector3(0.0, 0.0, -28.5))
	var corridor := ac.hear_at(shot, 4.0, Vector3(7.5, 0.0, -24.0))
	var office := ac.hear_at(shot, 4.0, Vector3(-2.0, 0.0, -8.0))
	var hall := ac.hear_at(shot, 4.0, Vector3(14.0, 0.0, -14.0))
	L("  shot in the pump station: tunnel %.2f, corridor %.2f, office %.2f (%s), hall %.2f (%s)" % [tunnel.loudness, corridor.loudness, office.loudness, office.via, hall.loudness, hall.via])
	req("a shot in the pump station is heard clearly in the tunnel through the open door", tunnel.loudness > 1.2, "%.2f" % tunnel.loudness)
	req("...and in the corridor beyond, through two open doors (above an idle listener's 0.5)", corridor.loudness > 0.5, "%.2f" % corridor.loudness)
	req("...but not in the Turbine Hall behind closed D3 (below an idle listener's 0.5)", hall.loudness < 0.5, "%.2f" % hall.loudness)
	req("a listener in the office behind closed D8 hears it from the door, not the source", office.via == "D8" and Vector2(office.perceived.x, office.perceived.z).distance_to(Vector2(-6.0, -7.0)) < 1.0, "%s at %s" % [office.via, office.perceived])
	_door_open("D9b", false)
	var tunnel_closed := ac.hear_at(shot, 4.0, Vector3(0.0, 0.0, -28.5))
	req("closing the door between costs the sound a lot (open vs closed D9b)", tunnel.loudness - tunnel_closed.loudness > 1.0, "%.2f -> %.2f" % [tunnel.loudness, tunnel_closed.loudness])
	# --- The moan chain stops at a closed door ---
	var moan_at := Vector3(7.5, 1.6, -22.0)
	_door_open("D9", false)
	var through_closed := ac.hear_at(moan_at, 2.9, Vector3(-2.0, 0.0, -28.5))
	_door_open("D9", true)
	var through_open := ac.hear_at(moan_at, 2.9, Vector3(-2.0, 0.0, -28.5))
	req("a moan (tier 2.9) carries through an open doorway to an idle listener", through_open.loudness > 0.5, "%.2f" % through_open.loudness)
	req("...and stops at the same door closed", through_closed.loudness < 0.5, "%.2f" % through_closed.loudness)
	# --- The pistol: tier before and after the suppressor; impacts ---
	var w := player.weapons[0]
	player.global_position = Vector3(-12.0, 0.05, -21.0)
	player.rotation = Vector3(0, PI, 0)   # facing +Z: the pump housings
	await ap._wait(0.3)
	kit.pistol_found = true
	if kit.knife_out:
		kit._apply_draw(false)
	await ap._wait(0.6)
	w.ammo = 3
	_sounds.clear()
	w._shoot()
	var loud := _sounds.filter(func(e): return e.kind == "gunshot")
	var imp := _sounds.filter(func(e): return e.kind == "impact")
	req("an unsuppressed shot is tier 4 at the shooter", loud.size() == 1 and absf(float(loud[0].tier) - 4.0) < 0.01, str(loud.map(func(e): return e.tier)))
	req("the round makes its own noise where it lands (on metal: about tier 2.7)", imp.size() == 1 and float(imp[0].tier) > 2.5 and (imp[0].pos as Vector3).distance_to(player.global_position) > 1.0, str(imp.map(func(e): return [e.tier, e.pos])))
	kit.suppressor_found = true
	kit._fit_suppressor()
	_sounds.clear()
	w._shoot()
	loud = _sounds.filter(func(e): return e.kind == "gunshot")
	req("with the suppressor fitted the shot is tier 2 (quiet, not silent)", loud.size() == 1 and float(loud[0].tier) < 2.5 and float(loud[0].tier) > 1.5, str(loud.map(func(e): return e.tier)))
	req("the suppressor is on the pistol (stats and loadout)", bool(w.stats.suppressed) and player.loadout.get("muzzle", "") == "pistol_suppressor", str(player.loadout))
	# --- A takedown from behind ---
	var t: Infected = _unit("so_tunnel")
	if req("the tunnel's infected is there and unaware", t != null and t.state == Infected.S.IDLE, t.describe() if t else "missing"):
		var behind := t.global_position + t.global_transform.basis.z * 1.0
		player.global_position = behind + Vector3(0, 0.05, 0)
		player.look_at(Vector3(t.global_position.x, player.global_position.y, t.global_position.z), Vector3.UP)
		await ap._wait(0.25)
		req("from behind, the knife can take it down", t.can_takedown(player), t.describe())
		_sounds.clear()
		kit._begin_takedown(t)
		await ap._wait(1.6)
		var mine := _sounds.filter(func(e): return e.source == player)
		var top := 0.0
		for e in mine:
			top = maxf(top, float(e.tier))
		req("the takedown killed it", t.state == Infected.S.DEAD and t.killed_by == "takedown", t.describe())
		req("a takedown from behind emits at most tier 1", top <= 1.01 and not mine.is_empty(), str(mine.map(func(e): return [e.kind, e.tier])))
	# --- Live: a shot in the pump station ---
	var feed: Infected = _unit("so_feed")
	var dock_s: Infected = _unit("so_dock_s")
	var sleepers: Array = ["so_hall_1", "so_hall_2", "so_hall_3"].map(func(id): return _unit(id))
	for id in ["D8", "D9b", "D9", "D1"]:
		_door_open(id, false)
	player.global_position = Vector3(-21.0, 0.05, -26.0)
	await ap._wait(0.4)
	player.loadout["muzzle"] = "none"
	player.set_loadout(player.loadout)
	kit.suppressor_fitted = false
	Game.emit_noise(Vector3(-20.0, 1.2, -25.0), 32.0, player, "gunshot", 4.0)
	await ap._wait(0.3)
	req("the shot stirs the feeder in the same room (it orients or goes to look)", feed != null and feed.state in [Infected.S.ORIENT, Infected.S.INVESTIGATE] and feed.agitation > 0.3, feed.describe() if feed else "missing")
	req("the dock's Sleeper, four rooms away, sleeps on", dock_s != null and dock_s.state == Infected.S.DORMANT, dock_s.describe() if dock_s else "missing")
	req("the Turbine Hall's Sleepers sleep on", sleepers.all(func(u): return u != null and u.state == Infected.S.DORMANT), str(sleepers.map(func(u): return u.describe() if u else "missing")))
	# A bottle smashing across the room: it goes there, not to the player.
	await ap._wait(6.0)
	# Only the feeder now: the shot may have woken the gallery, and a moan
	# would (rightly) draw it elsewhere.
	for u in player.get_tree().get_nodes_in_group("infected"):
		if u != feed:
			u.queue_free()
	await ap._wait(0.2)
	feed.agitation = 0.0
	feed._enter(Infected.S.IDLE)
	await ap._wait(0.5)
	var lure := Vector3(-8.0, 0.1, -24.0)
	Game.emit_sound(lure, 3.0, "thrown", player)
	await ap._wait(1.6)
	req("a thrown bottle draws the feeder to where it smashed, not to the player", feed._stim.distance_to(lure) < 3.0 and feed.state in [Infected.S.INVESTIGATE, Infected.S.ORIENT], "%s goes to %s (player at %s)" % [feed.describe(), feed._stim, player.global_position])


# ================================================================== the route
func route() -> void:
	req("SILENT OUTBREAK is running", Game.mode == "outbreak" and kit != null, Game.mode)
	if kit == null:
		return
	var shots0 := int(Game.stats.shots)
	player.bot_input = {"god": true}
	req("the player starts in the security office, sealed in (D2 locked)", Game.room_at(player.global_position + Vector3.UP) == "office" and main.level.door("D2").locked, Game.room_at(player.global_position))
	req("the kit: a knife and a flashlight, no firearm, no rounds", kit.knife_out and not kit.pistol_found and player.weapons[0].ammo == 0 and player.weapons[0].reserve == 0, "pistol %s, %d / %d" % [kit.pistol_found, player.weapons[0].ammo, player.weapons[0].reserve])
	kit._apply_draw(false)
	req("...and the pistol cannot be drawn before it is found", kit.knife_out, str(kit.knife_out))
	req("stage 'awaken'", m.stage == "awaken", m.stage)
	# Out through the pump station.
	main.level.door("D8").interact(player)
	await ap._wait(1.0)
	player.global_position = Vector3(-8.0, 0.05, -6.5)
	await ap._wait(0.6)
	req("entering the pump station moves on to 'search'", m.stage == "search", m.stage)
	# The gallery: the duty pistol of the man who held it.
	player.global_position = Vector3(-15.6, 4.25, -28.6)
	await ap._wait(0.3)
	var gun: OutbreakPickup = main.level.station("so_pistol")
	gun.interact(player)
	await ap._wait(0.8)
	req("the pistol is found: in hand, a few rounds in it, no reserve; stage 'key'", kit.pistol_found and not kit.knife_out and player.weapons[0].ammo > 0 and player.weapons[0].ammo <= 4 and player.weapons[0].reserve == 0 and m.stage == "key", "%s, %d / %d, %s" % [kit.pistol_found, player.weapons[0].ammo, player.weapons[0].reserve, m.stage])
	req("a checkpoint at the last stand", Game.checkpoint.get("name", "") == "the last stand", str(Game.checkpoint.get("name", "")))
	# The tunnel: the medic's bag.
	player.global_position = Vector3(-3.6, 0.05, -28.4)
	await ap._wait(0.3)
	var bag: OutbreakPickup = main.level.station("so_kitbag")
	bag.interact(player)
	await ap._wait(0.8)
	req("the medic's bag gives the suppressor and rounds", kit.suppressor_found and player.weapons[0].reserve > 0, "found %s, reserve %d" % [kit.suppressor_found, player.weapons[0].reserve])
	req("a checkpoint at the medic", Game.checkpoint.get("name", "") == "the medic", str(Game.checkpoint.get("name", "")))
	# The key in Service Corridor C.
	player.global_position = Vector3(7.3, 0.05, -1.6)
	await ap._wait(0.3)
	var key: OutbreakPickup = main.level.station("so_key")
	key.interact(player)
	await ap._wait(0.8)
	req("the key is taken; stage 'call'; the lift panel no longer refuses", kit.key_found and m.stage == "call" and not main.level.station("lift_panel").blocked, m.stage)
	# Call the lift.
	player.global_position = Vector3(1.4, 0.05, 8.6)
	await ap._wait(0.3)
	var panel = main.level.station("lift_panel")
	var t := 0.0
	while m.stage == "call" and t < 4.0:
		panel.hold(player, 0.1)
		await ap._wait(0.1)
		t += 0.1
	req("the lift is called (stage 'lift')", m.stage == "lift", m.stage)
	m.logic._lift_t = 1.0
	t = 0.0
	while m.stage == "lift" and t < 6.0:
		await ap._wait(0.2)
		t += 0.2
	req("the lift arrives (stage 'board')", m.stage == "board", m.stage)
	player.global_position = Vector3(3.0, 0.1, 11.8)
	t = 0.0
	while m.stage != "done" and t < 6.0:
		await ap._wait(0.2)
		t += 0.2
	req("boarding the lift ends the mission", m.stage == "done", m.stage)
	req("completed with zero shots fired", int(Game.stats.shots) == shots0, "%d shots" % (int(Game.stats.shots) - shots0))


# ================================================================== captures
func _v3(t: String) -> Vector3:
	var c := t.split(",")
	return Vector3(float(c[0]), float(c[1]), float(c[2]))


func look() -> void:
	var args := OS.get_cmdline_user_args()
	main.hud.visible = "--so_hud" in args
	var hx: Node = main.get_node_or_null("ModeHud")
	if hx:
		hx.visible = "--so_hud" in args
	if "--so_light" in args and kit and not kit.light_on:
		kit.toggle_light()
	var settle := 3.0
	var spec := ""
	for a in args:
		if a.begins_with("--views="):
			spec = a.substr(8)
		elif a.begins_with("--so_settle="):
			settle = float(a.get_slice("=", 1))
	# Nothing notices the camera: the scene as it stands.
	player.bot_input = {"god": true}
	for u in player.get_tree().get_nodes_in_group("infected"):
		(u as Infected).grace(9999.0)
	await ap._wait(settle)
	for item in spec.split("|", false):
		var parts := item.split("@")
		ap.teleport(_v3(parts[1]), _v3(parts[2]))
		if parts[0].begins_with("crouch_"):
			player.bot_input.crouch_set = true
		await ap._wait(1.4)
		await ap.shot(parts[0])
		player.bot_input.crouch_set = false
		L("  shot %s" % parts[0])


# ================================================================== the tour
var _tour_log: Array = []


func _face(p: Vector3) -> void:
	var d := p - player.global_position
	player.rotation.y = atan2(-d.x, -d.z)


func _aim(p: Vector3) -> void:
	ap._look(p)


## Walk to `to` with real movement along the navigation mesh: turn toward
## the next corner, push forward. Crouched if asked. False if it did not get
## there in time.
func _walk(to: Vector3, crouch := false, sprint := false, timeout := 30.0, direct := false) -> bool:
	player.bot_input["crouch_set"] = crouch
	var map := player.get_world_3d().navigation_map
	var path := PackedVector3Array() if direct else NavigationServer3D.map_get_path(map, player.global_position, to, true)
	var i := 1
	var t := 0.0
	var stuck_t := 0.0
	var last := player.global_position
	while t < timeout:
		var goal: Vector3 = path[i] if i < path.size() else to
		var d := Vector3(goal.x - player.global_position.x, 0.0, goal.z - player.global_position.z)
		if d.length() < 0.4:
			if i >= path.size():
				break
			i += 1
			continue
		var want := atan2(-d.x, -d.z)
		player.rotation.y = lerp_angle(player.rotation.y, want, 0.3)
		player.bot_input["move"] = Vector2(0, -1)
		player.bot_input["sprint"] = sprint
		await ap._wait(0.033)
		await _react()
		t += 0.033
		stuck_t += 0.033
		if stuck_t > 1.5:
			if player.global_position.distance_to(last) < 0.3:
				player.bot_input["jump"] = true
				await ap._wait(0.1)
				player.bot_input["jump"] = false
			stuck_t = 0.0
			last = player.global_position
	player.bot_input["move"] = Vector2.ZERO
	player.bot_input["sprint"] = false
	if t >= timeout:
		_note("walk to %s timed out at %s" % [to, player.global_position])
	return t < timeout


## What a player would do when it goes wrong: break a grab with the knife,
## and strike whatever is on top of them.
func _react() -> void:
	if kit.grabbed_by != null:
		_note("grabbed by %s: knife" % (kit.grabbed_by as Infected).spawn_id)
		player.bot_input["move"] = Vector2.ZERO
		await ap._wait(0.5)
		kit._break_grab(true)
		await ap._wait(0.4)
	var near := kit._front_infected(1.8)
	if near and near.state in [Infected.S.PURSUE, Infected.S.STAGGER, Infected.S.LUNGE]:
		if not kit.knife_out:
			kit._apply_draw(true)
			await ap._wait(0.3)
		_aim(near.body.head_point())
		kit._strike()
		await ap._wait(0.45)


func _path(points: Array, crouch := false, sprint := false) -> void:
	for p in points:
		await _walk(p, crouch, sprint)


func _note(s: String) -> void:
	L("  TOUR " + s)
	_tour_log.append(s)


func tour() -> void:
	if kit == null:
		req("SILENT OUTBREAK is running", false)
		return
	player.bot_input = {"god": true, "move": Vector2.ZERO}
	if not "--so_record" in OS.get_cmdline_user_args():
		main.hud.visible = false
	var shots0 := int(Game.stats.shots)
	# 1. Awakening: the battering; the flashlight; listen at the pump door.
	_aim(Vector3(6.0, 1.4, -8.5))
	await ap._wait(4.0)
	kit.toggle_light()
	_aim(Vector3(-6.0, 1.3, -7.0))
	await ap._wait(1.0)
	await _walk(Vector3(-4.9, 0.0, -7.0), true)
	_note("listening at D8")
	player.bot_input["loadout"] = true
	await ap._wait(3.0)
	player.bot_input["loadout"] = false
	main.level.door("D8").interact(player)
	await ap._wait(1.2)
	# 2. First contact: crouch in, behind the feeder.
	var feed: Infected = _unit("so_feed")
	await _path([Vector3(-7.4, 0, -7.0), Vector3(-8.6, 0, -8.2)], true)
	if feed and feed.state != Infected.S.DEAD:
		var behind := feed.global_position + feed.global_transform.basis.z * 0.95
		await _walk(behind, true, false, 12.0)
		_aim(feed.body.head_point())
		await ap._wait(0.4)
		if feed.can_takedown(player):
			_note("takedown on the feeder")
			kit._begin_takedown(feed)
			await ap._wait(1.8)
		else:
			_note("feeder could not be taken down: " + feed.describe())
	# 3. To the stair and the gallery, past the wanderer: in the dark.
	kit.toggle_light()
	await _path([Vector3(-12.5, 0, -12.5), Vector3(-15.0, 0, -12.0), Vector3(-21.5, 0, -13.0), Vector3(-22.9, 0, -17.5)], true)
	await _path([Vector3(-23.1, 0, -19.0), Vector3(-23.1, 2.0, -24.0), Vector3(-23.0, 4.2, -26.9), Vector3(-22.6, 4.2, -28.6)], true)
	kit.toggle_light()
	# A knife-check on the first body that is not a corpse.
	var s1: Infected = _unit("so_gal_s1")
	if s1 and s1.state == Infected.S.DORMANT:
		await _walk(s1.global_position + Vector3(-0.9, 0, 0.25), true, false, 8.0)
		_aim(s1.global_position + Vector3.UP * 0.2)
		await ap._wait(1.0)
		if s1.can_takedown(player):
			_note("knife-check: a Sleeper")
			kit._begin_takedown(s1)
			await ap._wait(1.8)
	await _path([Vector3(-18.0, 4.2, -28.2), Vector3(-15.2, 4.2, -28.5)], true)
	var gun: OutbreakPickup = main.level.station("so_pistol")
	_aim(gun.global_position)
	await ap._wait(0.6)
	gun.interact(player)
	_note("the duty pistol: %d rounds" % player.weapons[0].ammo)
	await ap._wait(1.0)
	kit._apply_draw(true)
	req("tour: the pistol is found on the gallery", kit.pistol_found)
	# 4. Down, to the tunnel: the proving ground.
	await _path([Vector3(-22.6, 4.2, -28.6), Vector3(-23.0, 4.2, -26.9), Vector3(-23.1, 2.0, -24.0), Vector3(-23.1, 0, -19.0), Vector3(-20.0, 0, -24.5), Vector3(-10.0, 0, -27.0), Vector3(-7.0, 0, -28.5)], true)
	var d9b: Door = main.level.door("D9b")
	if not d9b.is_open():
		d9b.interact(player)
	await ap._wait(1.2)
	await _walk(Vector3(-3.7, 0, -28.4), true)
	var bag: OutbreakPickup = main.level.station("so_kitbag")
	_aim(bag.global_position)
	await ap._wait(0.6)
	bag.interact(player)
	_note("the medic's bag")
	await ap._wait(1.0)
	player.bot_input["fire_mode"] = true
	await ap._wait(2.6)
	player.bot_input["fire_mode"] = false
	if not kit.suppressor_fitted:
		_note("fit refused; pursued: %s" % kit._pursued())
	req("tour: the suppressor is fitted", kit.suppressor_fitted)
	var tun: Infected = _unit("so_tunnel")
	if tun and tun.state != Infected.S.DEAD:
		_aim(tun.body.head_point())
		player.bot_input["aim"] = true
		await ap._wait(0.8)
		_aim(tun.body.head_point())
		player.bot_input["fire"] = true
		await ap._wait(0.05)
		player.bot_input["fire"] = false
		await ap._wait(0.6)
		player.bot_input["aim"] = false
		_note("suppressed shot in the tunnel: " + tun.describe())
	# 5. The corridor: a bottle to pull them north, then the key.
	await _path([Vector3(1.0, 0, -28.5), Vector3(4.6, 0, -28.5)], true)
	var d9: Door = main.level.door("D9")
	if not d9.is_open():
		d9.interact(player)
	await ap._wait(1.5)
	await ap._wait(2.0)
	kit._apply_draw(true)
	await _path([Vector3(7.5, 0, -27.0), Vector3(7.5, 0, -18.0)], true)
	await _path([Vector3(7.5, 0, -12.0), Vector3(7.6, 0, -9.6)], true)
	var bat: Infected = _unit("so_batter")
	if bat and bat.state != Infected.S.DEAD and bat.can_takedown(player):
		_aim(bat.body.head_point())
		_note("takedown on the batterer")
		kit._begin_takedown(bat)
		await ap._wait(1.8)
	await _path([Vector3(7.6, 0, -5.5), Vector3(7.5, 0, -3.6)], true)
	var key: OutbreakPickup = main.level.station("so_key")
	_aim(key.global_position)
	await ap._wait(0.5)
	key.interact(player)
	_note("the key")
	# 6. The dock and the lift.
	var d1: Door = main.level.door("D1")
	if not d1.is_open():
		d1.interact(player)
	await ap._wait(1.2)
	await _path([Vector3(7.5, 0, 1.5), Vector3(3.0, 0, 6.5), Vector3(1.4, 0, 8.6)], false)
	var panel = main.level.station("lift_panel")
	_aim(panel.global_position + Vector3.UP * 1.0)
	player.bot_input["interact"] = true
	var t := 0.0
	while m.stage == "call" and t < 4.0:
		await ap._wait(0.1)
		t += 0.1
	player.bot_input["interact"] = false
	_note("lift called: stage %s" % m.stage)
	# Hide in the crawlway while the lift comes down.
	await _walk(Vector3(1.5, 0, 2.0), true)
	await _walk(Vector3(-1.5, 0, 2.0), true, false, 8.0, true)
	_aim(Vector3(3.0, 1.0, 2.0))
	var wait := 0.0
	while m.stage == "lift" and wait < 70.0:
		await ap._wait(0.5)
		wait += 0.5
	_note("lift arrived; %d infected awake" % player.get_tree().get_nodes_in_group("infected").filter(func(u): return (u as Infected).state not in [Infected.S.DEAD, Infected.S.DORMANT]).size())
	await _walk(Vector3(1.2, 0, 2.0), true, false, 8.0, true)
	await _path([Vector3(2.5, 0, 6.0), Vector3(3.0, 0, 11.8)], false, true)
	t = 0.0
	while m.stage != "done" and t < 6.0:
		await ap._wait(0.2)
		t += 0.2
	req("tour: the lift is boarded and the mission ends", m.stage == "done", m.stage)
	L("  TOUR shots fired: %d (suppressed) ; takedowns %d" % [int(Game.stats.shots) - shots0, int(Game.stats.get("so_takedowns", 0))])


# ================================================================== performance
func _frames(secs: float) -> Dictionary:
	var ts: Array[float] = []
	var t0 := Time.get_ticks_usec()
	var last := t0
	while (Time.get_ticks_usec() - t0) / 1000000.0 < secs:
		await player.get_tree().process_frame
		var now := Time.get_ticks_usec()
		ts.append((now - last) / 1000.0)
		last = now
	ts.remove_at(0)
	var sorted := ts.duplicate()
	sorted.sort()
	var sum := 0.0
	for x in ts:
		sum += x
	var avg := sum / maxf(1.0, ts.size())
	var p99: float = sorted[int(sorted.size() * 0.99)] if sorted.size() > 10 else avg
	return {"fps": 1000.0 / avg, "ms": avg, "p99_ms": p99, "worst_ms": sorted[-1] if not sorted.is_empty() else 0.0}


func perf() -> void:
	L("SILENT OUTBREAK PERF: preset %s, %s, window %s" % [Settings.PRESETS[Settings.quality], RenderingServer.get_video_adapter_name(), DisplayServer.window_get_size()])
	if kit and not kit.light_on:
		kit.toggle_light()
	for u in player.get_tree().get_nodes_in_group("infected"):
		(u as Infected).grace(9999.0)
	await ap._wait(4.0)
	var views := [["office", Vector3(-0.6, 0.05, -8.1), Vector3(6, 1.4, -8.5)],
		["pump_floor", Vector3(-7.4, 0.05, -7.4), Vector3(-16, 1.0, -18)],
		["gallery", Vector3(-22.6, 4.25, -28.6), Vector3(-14, 4.5, -29.0)],
		["tunnel", Vector3(-5.0, 0.05, -28.5), Vector3(3, 1.2, -28.4)],
		["corridor", Vector3(7.5, 0.05, -27.0), Vector3(7.5, 1.2, -8.0)],
		["dock", Vector3(1.5, 0.05, 8.0), Vector3(10, 1.2, 4)]]
	var rows := {}
	for v in views:
		ap.teleport(v[1], v[2])
		await ap._wait(4.0)   # global illumination settles after a jump
		var r := await _frames(5.0)
		rows[v[0]] = r
		L("  PERF %-12s %6.1f fps  %5.2f ms  p99 %5.2f ms  worst %5.2f ms" % [v[0], r.fps, r.ms, r.p99_ms, r.worst_ms])
	# The finale: the lift called, everything awake and coming to the dock.
	for u in player.get_tree().get_nodes_in_group("infected"):
		(u as Infected).grace(0.0)
	player.bot_input = {"god": true}
	m.set_stage("lift")
	m.logic._lift_called()
	ap.teleport(Vector3(1.0, 0.05, 2.0), Vector3(8, 1.2, 4))
	await ap._wait(6.0)
	ap.hitch_log = true
	var awake := player.get_tree().get_nodes_in_group("infected").filter(func(u): return (u as Infected).state not in [Infected.S.DORMANT, Infected.S.DEAD]).size()
	var fin := await _frames(10.0)
	ap.hitch_log = false
	rows["finale"] = fin
	L("  PERF %-12s %6.1f fps  %5.2f ms  p99 %5.2f ms  worst %5.2f ms  (%d infected awake)" % ["finale", fin.fps, fin.ms, fin.p99_ms, fin.worst_ms, awake])
	ap.validation.metric("so_perf", rows)


# ================================================================== checkpoint
func checkpoint() -> void:
	var st: Dictionary = Game.checkpoint.get("so_cp", {})
	if st.is_empty():
		player.bot_input = {"god": true}
		var feed: Infected = _unit("so_feed")
		player.global_position = feed.global_position + feed.global_transform.basis.z * 0.9
		await ap._wait(0.3)
		kit._begin_takedown(feed)
		await ap._wait(1.6)
		req("phase A: the feeder is down", feed.is_dead(), feed.describe())
		player.global_position = Vector3(-15.6, 4.25, -28.6)
		await ap._wait(0.3)
		kit.bottles = 1
		(main.level.station("so_pistol") as OutbreakPickup).interact(player)
		var t := 0.0
		while Game.checkpoint.get("name", "") != "the last stand" and t < 5.0:
			await ap._wait(0.1)
			t += 0.1
		if not req("phase A: checkpoint 'the last stand' saved", Game.checkpoint.get("name", "") == "the last stand", str(Game.checkpoint.get("name", ""))):
			return
		var ammo := [player.weapons[0].ammo, player.weapons[0].reserve]
		Game.checkpoint["so_cp"] = {"ammo": ammo, "units": Game.checkpoint.bots.size()}
		L("  saved: ammo %s, %d units alive" % [ammo, Game.checkpoint.bots.size()])
		player.bot_input = {"god": false}
		player.take_damage(9999.0, player.global_position + Vector3.FORWARD)
		await ap._wait(2.0)
		main.menus._restart_checkpoint()
		Game.set_meta("rv_reload_pending", true)
		return
	L("phase B: restored from the last stand")
	await ap._wait(1.0)
	req("restored: stage 'key'", m.stage == "key", m.stage)
	req("restored: the pistol found, no suppressor yet; the bottle kept", kit.pistol_found and not kit.suppressor_found and kit.bottles == 1, str(kit.save_state()))
	req("restored: rounds as saved", [player.weapons[0].ammo, player.weapons[0].reserve] == st.ammo, "%s (saved %s)" % [[player.weapons[0].ammo, player.weapons[0].reserve], st.ammo])
	req("restored: the pistol is gone from the gallery", (main.level.station("so_pistol") as OutbreakPickup).done)
	req("restored: the feeder stays dead (not respawned)", not m.bots.has("so_feed") or m.bots["so_feed"] == null or not is_instance_valid(m.bots["so_feed"]) or (m.bots["so_feed"] as Infected).is_dead(), str(m.bots.keys()))
	var alive := player.get_tree().get_nodes_in_group("infected").filter(func(u): return not (u as Infected).is_dead()).size()
	req("restored: the living infected as saved", alive == int(st.units), "%d (saved %d)" % [alive, st.units])
	req("restored: the player is on the gallery", player.global_position.y > 3.5, str(player.global_position))
	Game.checkpoint.erase("so_cp")
