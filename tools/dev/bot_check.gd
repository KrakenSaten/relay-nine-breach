extends Node
## Developer tool, not part of a build: starts the mission from the main menu
## and puts the Teslabot changes of M5.3C through their cases, printing what
## it finds and saving pictures. Started by the main menu when the game is
## run from the project with
##
##     -- --bot_check=<folder>
##
## A one-off functional check for a developer to read, not a regression test.

var dir := ""
var root: GameRoot
var p: Player
var fails := 0
var lines: PackedStringArray = []


func run(p_dir: String) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	dir = p_dir
	DirAccess.make_dir_recursive_absolute(dir)
	var keep := Settings.difficulty
	var menu: MainMenu = get_tree().current_scene
	await wait(4.0)
	menu._show("ops")
	await wait(0.8)
	await take("difficulty_select")
	Settings.difficulty = Difficulty.OPERATOR
	menu._refresh_difficulty()
	menu._launch(menu._mission)
	if not await _to_play():
		return
	_difficulty()
	await _cast()
	await _corrections()
	await _telegraph()
	await _rush()
	await _wreck()
	Settings.difficulty = keep
	Settings.mark()
	Settings.flush()
	say("RESULT %s (%d failed)" % ["PASS" if fails == 0 else "FAIL", fails])
	var f := FileAccess.open(dir.path_join("bot_check.txt"), FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	get_tree().quit(0 if fails == 0 else 1)


func say(t: String) -> void:
	print(t)
	lines.append(t)


func ok(name: String, cond: bool, detail := "") -> void:
	say(("PASS  " if cond else "FAIL  ") + name + ("   [" + detail + "]" if detail != "" else ""))
	if not cond:
		fails += 1


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func take(shot: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join(shot + ".png"))


func _to_play() -> bool:
	root = null
	for i in 600:
		await wait(0.1)
		root = get_tree().current_scene as GameRoot
		if root and root.menus and (root.menus.screen == "briefing" or Game.is_active()):
			break
	if root == null:
		say("FAIL  the game scene did not start")
		get_tree().quit(1)
		return false
	if not Game.is_active():
		await wait(1.0)
		root.menus.briefing.start_deploy()
		for i in 200:
			await wait(0.1)
			if Game.is_active() and not root.menus.briefing.visible:
				break
	await wait(1.5)
	p = root.player
	p.bot_input = {"god": true}
	Game.autotest = true                # the scripted operator takes no damage and no menu opens
	return true


## Units that are up and awake, nearest first.
func _awake() -> Array:
	var out := []
	for b in root.director.bots:
		if is_instance_valid(b) and b.state != Teslabot.S.DEAD and not b.is_dormant():
			out.append(b)
	out.sort_custom(func(a, b): return a.global_position.distance_to(p.global_position) < b.global_position.distance_to(p.global_position))
	return out


## Stand a unit in front of the operator, held still, facing them.
func _place(b: Teslabot, right: float, ahead: float) -> void:
	var t := p.global_transform
	var fwd := -t.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var pos: Vector3 = t.origin + fwd * ahead + t.basis.x * right
	b.debug_drive = true
	b.velocity = Vector3.ZERO
	b._stop()
	b.global_position = Vector3(pos.x, t.origin.y + 0.05, pos.z)
	b.debug_face = -fwd
	b._face_dir = -fwd
	b.look_at(b.global_position - fwd, Vector3.UP)


# ------------------------------------------------------------------ cases
func _difficulty() -> void:
	say("-- difficulty: what the three levels change")
	for i in Difficulty.LEVELS.size():
		var d: Dictionary = Difficulty.LEVELS[i]
		say("   %-9s charge %.2f s, aim frozen for the last %d %%, error x%.2f, %d fire at once, senses x%.2f, reload rush %.1f s, health floor %d, caches x%.2f" % [
			d.name, d.windup, int(d.commit * 100.0), d.err, d.shooters, d.sense, d.reload_push, int(d.health_floor), d.cache])
	var a: Dictionary = Difficulty.LEVELS[0]
	var c: Dictionary = Difficulty.LEVELS[2]
	ok("the levels differ in behaviour, not in the units' health", a.windup > c.windup and a.err > c.err and a.sense < c.sense and a.shooters <= c.shooters and not a.has("hp"))
	Settings.difficulty = Difficulty.OPERATOR
	p.health = 20.0
	var hurt: int = root.director.max_shooters()
	p.health = 100.0
	var well: int = root.director.max_shooters()
	Settings.difficulty = Difficulty.VETERAN
	p.health = 20.0
	var vet: int = root.director.max_shooters()
	p.health = 100.0
	Settings.difficulty = Difficulty.OPERATOR
	ok("a badly hurt operator faces one shooter fewer, except on VETERAN", hurt == well - 1 and vet == well, "OPERATOR %d -> %d, VETERAN %d" % [well, hurt, vet])


func _cast() -> void:
	say("-- the cast of this mission")
	var count := {}
	for id in root.mission.specs:
		var s: Dictionary = root.mission.specs[id]
		var k := BotProfile.pick(id, float(s.leash) > 0.0, bool(s.get("hunt", false)))
		count[k] = count.get(k, 0) + 1
	say("   roster: %s" % str(count))
	ok("every temperament is in the roster", count.size() == BotProfile.TYPES.size(), str(count.keys()))
	var same := true
	for id in root.mission.specs:
		var s: Dictionary = root.mission.specs[id]
		if BotProfile.pick(id, float(s.leash) > 0.0, bool(s.get("hunt", false))) != BotProfile.pick(id, float(s.leash) > 0.0, bool(s.get("hunt", false))):
			same = false
	ok("a unit's temperament follows from its id", same)
	# Four units side by side, one of each, to see them.
	var bots := _awake()
	if bots.size() < 4:
		say("   (fewer than four units awake: no line-up picture)")
		return
	var kinds := ["line", "aggressor", "marksman", "skirmisher"]
	for i in 4:
		var b: Teslabot = bots[i]
		b.set_persona(kinds[i])
		_place(b, -2.4 + i * 1.6, 4.2)
	await wait(1.6)
	await take("cast_line_aggressor_marksman_skirmisher")
	var cols := {}
	for i in 4:
		cols[(bots[i] as Teslabot).eye_mats[0].emission.to_html(false)] = true
	ok("the four show four optics colours", cols.size() == 4, str(cols.keys()))
	# The same four when something has their attention.
	for i in 4:
		(bots[i] as Teslabot).state = Teslabot.S.SUSPICIOUS
		(bots[i] as Teslabot).awareness = 0.6
	await wait(0.9)
	await take("cast_suspicious")
	for i in 4:
		(bots[i] as Teslabot).state = Teslabot.S.PATROL
		(bots[i] as Teslabot).awareness = 0.0


func _corrections() -> void:
	say("-- corrected behaviour")
	var bots := _awake()
	var b: Teslabot = bots[0]
	var other: Teslabot = bots[1]
	# A flanker keeps its job while the squad has contact.
	b.debug_drive = true
	b.state = Teslabot.S.COMBAT
	b.role = "flanker"
	b.target_visible = false
	b.last_seen_t = b._t - 6.0
	root.director.report_sighting(other, p.global_position)
	b._think_combat(p)
	ok("a flanker out of sight stays in the fight while a squadmate sees the target", b.state == Teslabot.S.COMBAT)
	root.director._shared_t = Game.now() - 30.0
	b.last_seen_t = b._t - 30.0
	b._think_combat(p)
	ok("and gives up when the whole squad has lost the target", b.state == Teslabot.S.SEARCH)
	# A room-entry plan does not outlive its state.
	b.state = Teslabot.S.SEARCH
	b._entry = {"door": 0, "phase": "stacked", "look": p.global_position, "stack": b.global_position, "inside": b.global_position}
	b._set_state(Teslabot.S.PATROL)
	ok("a room-entry plan is dropped when the unit goes back to its round", b._entry.is_empty())
	# Cover is given back when the job changes.
	b.state = Teslabot.S.COMBAT
	b.role = "cover"
	var c: Dictionary = root.director.find_cover(b, p.get_chest_point())
	if c.is_empty():
		say("   (no cover point near this unit: cover release not checked)")
	else:
		b._cover = c
		var owned := func() -> int:
			var n := 0
			for cp in root.director.cover_points:
				if cp.owner == b:
					n += 1
			return n
		var before: int = owned.call()
		b.set_role("flanker")
		ok("a unit that leaves cover gives the cover point back", before >= 1 and owned.call() == 0, "%d -> %d" % [before, owned.call()])
	b._set_state(Teslabot.S.PATROL)
	b.role = "assault"
	await ticks(2)


func _telegraph() -> void:
	say("-- the charge: aim follows, then commits")
	var bots := _awake()
	var b: Teslabot = bots[1]
	b.set_persona("line")
	_place(b, 0.6, 5.0)
	b.state = Teslabot.S.COMBAT
	b.target_visible = true
	await ticks(10)
	b._start_attack()
	var windup := b._windup()
	var commit_at := windup * (1.0 - float(Difficulty.cur().commit))
	var followed := 0.0
	var frozen := 0.0
	var last := b._aim_point
	var shot_taken := false
	var was_committed := false
	var t := 0.0
	p.bot_input["move"] = Vector2(1, 0)          # strafe through the charge
	while b._attack_t >= 0.0 and t < 2.0:
		await get_tree().physics_frame
		t += 1.0 / 120.0
		var moved := b._aim_point.distance_to(last)
		last = b._aim_point
		if b._attack_t >= 0.0:
			if b._committed and was_committed:
				frozen += moved
				if not shot_taken:
					shot_taken = true
					await take("charge_committed")
					last = b._aim_point
			elif not b._committed:
				followed += moved
			was_committed = b._committed
	p.bot_input.erase("move")
	ok("the aim follows a strafing target early in the charge", followed > 0.2, "%.2f m" % followed)
	ok("and stays put once the unit has committed", shot_taken and frozen < 0.001, "%.4f m over the last %.0f ms" % [frozen, (windup - commit_at) * 1000.0])
	b.state = Teslabot.S.PATROL
	b.target_visible = false
	await wait(0.5)


func _rush() -> void:
	say("-- overcharge rush")
	var bots := _awake()
	var b: Teslabot = bots[2]
	b.set_persona("aggressor")
	var id := "rush0"
	var n := 0
	while absi(hash(id + "rush")) % 100 >= 65:
		n += 1
		id = "rush%d" % n
	b.spawn_id = id
	b.leash = 0.0                       # a unit tied to a post cannot come over
	_place(b, -1.0, 9.0)
	b.debug_drive = false
	b.debug_face = Vector3.ZERO
	b.hp = Teslabot.MAX_HP * 0.2
	b.last_known = p.global_position
	b.last_seen_t = b._t
	b.awareness = 1.5
	b._enter_combat()
	var began := false
	var pictured := false
	var d0 := b.global_position.distance_to(p.global_position)
	for i in 900:
		await get_tree().physics_frame
		if b._rush_t >= 0.0:
			began = true
			if not pictured and b.global_position.distance_to(p.global_position) < 8.2:
				pictured = true
				await take("overcharge_rush")
		if b.state == Teslabot.S.DEAD:
			break
	var d1 := b.global_position.distance_to(p.global_position)
	ok("a nearly destroyed aggressor stops shooting and runs at the target", began, "from %.1f m" % d0)
	ok("and its capacitor goes when it arrives", b.state == Teslabot.S.DEAD and d1 < 3.5, "%.1f m from the operator" % d1)
	await wait(0.4)
	await take("overload")


func _wreck() -> void:
	say("-- wrecks")
	var bots := _awake()
	var b: Teslabot = bots[0]
	b.debug_drive = true
	_place(b, 1.2, 4.0)
	await ticks(6)
	b.take_damage(2000.0, "torso", b.global_position + Vector3.UP, Vector3(0, 0, -1), Vector3(0, 0, 1), null)
	ok("the unit is destroyed", b.state == Teslabot.S.DEAD)
	await wait(0.35)
	await take("destroyed_optics_fading")
	await wait(4.0)
	await take("wreck_smoking")
	var moving := b.is_physics_processing()
	# Simulated seconds, not wall-clock ones: a busy machine runs fewer ticks.
	for i in 900:
		await wait(0.1)
		if not b.is_physics_processing():
			break
	ok("a wreck stops simulating after its last sparks", moving and not b.is_physics_processing() and b._asleep, "after %.0f s" % b._death_t)
	var asleep := 0
	var dormant := 0
	for u in root.director.bots:
		if is_instance_valid(u) and u.dormant and not u._waking:
			dormant += 1
	say("   %d units powered down in their bays, looked at 8 times a second instead of 120" % dormant)
