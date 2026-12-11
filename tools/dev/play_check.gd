extends Node
## Developer tool, not part of a build: starts the mission from the main menu
## and walks the operator through the cases M5.3B changed, printing what it
## measures and saving pictures. Started by the main menu when the game is
## run from the project with
##
##     -- --play_check=<folder>
##
## It drives the real player with scripted input on a small rig of boxes it
## puts on the dock floor. It is a one-off functional check for a developer to
## read, not a regression test: nothing is compared with stored references.

var dir := ""
var root: GameRoot
var p: Player
var fails := 0
var lines: PackedStringArray = []
var _samples: Array = []
var _sampling := false
var _last_cam := Vector3.ZERO
var _last_us := 0


func run(p_dir: String) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000            # sample the camera after the player has placed it
	dir = p_dir
	DirAccess.make_dir_recursive_absolute(dir)
	var menu: MainMenu = get_tree().current_scene
	await wait(2.0)
	menu._launch(menu._mission)
	if not await _to_play():
		return
	await _loadout()
	await _clamp_and_crosshair()
	await _judder()
	await _steps_and_ledges()
	await _feedback_pictures()
	await _pause_clock()
	await _checkpoint()
	say("RESULT %s (%d failed)" % ["PASS" if fails == 0 else "FAIL", fails])
	var f := FileAccess.open(dir.path_join("play_check.txt"), FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	get_tree().quit(0 if fails == 0 else 1)


# ------------------------------------------------------------------ helpers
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


## Wait for the briefing, deploy, wait for play.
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
	return true


## Camera travel of each frame divided by the time the engine gives that
## frame: what the picture shows as speed.
func _process(delta: float) -> void:
	if not _sampling or p == null or not is_instance_valid(p):
		return
	var cam := p.camera.global_position
	if _last_us != 0 and delta > 0.0:
		_samples.append(cam.distance_to(_last_cam) / delta)
	_last_cam = cam
	_last_us = 1


# ------------------------------------------------------------------ cases
func _loadout() -> void:
	say("-- loadout: attachments on the rifle over ten changes")
	var rifle: Weapon = p.weapons[0]
	var count := func() -> int: return rifle.model.find_children("*", "MeshInstance3D", true, false).size()
	var base: Dictionary = p.loadout.duplicate()
	p.set_loadout(base)
	await ticks(3)
	var first: int = count.call()
	for i in 10:
		p.set_loadout(base)                 # the same parts again: the case that doubled them
		await ticks(2)
	var same: int = count.call()
	var alt := base.duplicate()
	alt["optic"] = WeaponDefs.SLOTS["optic"][2]
	alt["muzzle"] = WeaponDefs.SLOTS["muzzle"][1]
	for i in 5:
		p.set_loadout(alt)
		await ticks(2)
		p.set_loadout(base)
		await ticks(2)
	var back: int = count.call()
	ok("mesh count constant when the same loadout is applied again", same == first, "%d -> %d" % [first, same])
	ok("mesh count back to the start after swapping parts and back", back == first, "%d -> %d" % [first, back])
	var optics := 0
	for n in rifle.model.find_children("*", "Node3D", true, false):
		if String(n.name).contains("att_" + String(base["optic"])):
			optics += 1
	ok("one optic on the rail", optics == 1, str(optics))


func _clamp_and_crosshair() -> void:
	say("-- pitch limit and crosshair")
	p._pitch = deg_to_rad(80.0)
	for i in 60:
		p.apply_recoil(1.5, 0.0)
	await ticks(2)
	ok("recoil cannot push the view past vertical", p._pitch <= Player.PITCH_LIMIT + 0.0001, "%.2f deg" % rad_to_deg(p._pitch))
	p._pitch = 0.0
	p._recoil_pitch = 0.0
	await wait(0.6)
	var w := p.weapon()
	var spread: float = w.current_spread()
	var want: float = tan(deg_to_rad(spread * 0.5)) / tan(deg_to_rad(p.camera.fov * 0.5)) * root.hud.cross.size.x * 0.5 + 2.0
	ok("crosshair gap is the spread cone on screen", absf(root.hud._cross_px - want) < 1.5,
		"spread %.2f deg, fov %.1f: gap %.1f px, expected %.1f; before M5.3B it was %.1f" % [spread, p.camera.fov, root.hud._cross_px, want,
		tan(deg_to_rad(spread * 0.5)) / tan(deg_to_rad(p.camera.fov * 0.5)) * root.hud.cross.size.y * 0.5 + 6.0])


## Camera travel per displayed frame while walking, with the view drawn as the
## last tick left it and with it placed between ticks.
func _judder() -> void:
	say("-- camera smoothness while walking (frame rate uncapped, physics 120 Hz)")
	var start := p.global_transform
	var res := {}
	for mode in [false, true]:
		p.global_transform = start
		p.velocity = Vector3.ZERO
		p.smooth_view = mode
		var bob := Settings.view_bob
		Settings.view_bob = false           # measure the body's motion, not the stride
		await ticks(6)
		p.bot_input["move"] = Vector2(0, -1)
		await wait(0.25)                    # up to speed
		_samples.clear()
		_last_us = 0
		_sampling = true
		await wait(0.5)
		_sampling = false
		p.bot_input.erase("move")
		Settings.view_bob = bob
		await wait(0.4)
		var n := _samples.size()
		var mean := 0.0
		for s in _samples:
			mean += s
		mean /= maxf(n, 1)
		var dev := 0.0
		var worst := 0.0
		for s in _samples:
			dev += (s - mean) * (s - mean)
			worst = maxf(worst, absf(s - mean))
		dev = sqrt(dev / maxf(n, 1))
		res[mode] = [n, mean, dev, worst]
		say("   %s: %d frames (%.0f fps), camera speed %.2f m/s, deviation %.3f m/s (%.1f %%), worst frame %.2f m/s off" % [
			"between ticks (now)" if mode else "at the last tick (before)", n, n / 0.5, mean, dev, dev / maxf(mean, 0.001) * 100.0, worst])
	p.smooth_view = true
	p.global_transform = start
	ok("the view moves more evenly than the ticks", res[true][2] < res[false][2] * 0.5, "deviation %.3f -> %.3f m/s" % [res[false][2], res[true][2]])


func _box(at: Vector3, size: Vector3, col: Color) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = MatLib.flat(col, 0.0, 0.8)
	b.add_child(mi)
	root.add_child(b)
	b.global_position = at + Vector3(0, size.y * 0.5, 0)
	return b


func _steps_and_ledges() -> void:
	say("-- steps and ledges (a rig of boxes on the dock floor)")
	var start := p.global_transform
	var fwd := -start.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := start.basis.x
	var o := start.origin
	var y0 := o.y
	var rig: Array = []
	# A 0.3 m step, then a 1.0 m crate, then a wall too high to climb.
	var basis := Basis.looking_at(fwd, Vector3.UP)
	for spec in [[1.6, 1.0, 0.3, Color(0.35, 0.36, 0.38)], [2.6, 1.3, 1.0, Color(0.28, 0.32, 0.3)], [3.9, 0.3, 3.2, Color(0.22, 0.22, 0.24)]]:
		var depth: float = spec[1]
		var b := _box(o + fwd * (float(spec[0]) + depth * 0.5), Vector3(2.4, spec[2], depth), spec[3])
		b.global_transform.basis = basis
		rig.append(b)
	await ticks(4)
	# Walk into the step: no jump.
	p.bot_input["move"] = Vector2(0, -1)
	var up_at := -1.0
	for i in 140:
		await get_tree().physics_frame
		if up_at < 0.0 and p.global_position.y > y0 + 0.25:
			up_at = (p.global_position - o).dot(fwd)
			await take("step_up")
		if (p.global_position - o).dot(fwd) > 2.15:
			break
	p.bot_input.erase("move")
	await ticks(20)
	ok("a 0.30 m step is walked up without a jump", absf(p.global_position.y - (y0 + 0.3)) < 0.03 and p.is_on_floor(), "feet at +%.2f m" % (p.global_position.y - y0))
	# Against the crate (0.7 m above the step): walking alone does not climb it.
	p.bot_input["move"] = Vector2(0, -1)
	await ticks(60)
	ok("a 0.70 m obstacle is not stepped", p.global_position.y < y0 + 0.35, "feet at +%.2f m" % (p.global_position.y - y0))
	# Jump while pushing into it: the operator climbs onto it.
	p.bot_input["jump"] = true
	await ticks(3)
	var began := p.is_mantling()
	for i in 24:
		await get_tree().physics_frame
	await take("mantle_mid")
	p.bot_input["jump"] = false
	for i in 200:
		await get_tree().physics_frame
		if not p.is_mantling():
			break
	p.bot_input.erase("move")
	await ticks(30)
	ok("jump at a 0.70 m ledge climbs onto it", began and absf(p.global_position.y - (y0 + 1.0)) < 0.04 and p.is_on_floor(), "feet at +%.2f m" % (p.global_position.y - y0))
	await take("mantle_top")
	# The wall beyond is 2.2 m above the crate: not climbable, a jump is a jump.
	p.bot_input["move"] = Vector2(0, -1)
	await ticks(50)
	p.bot_input["jump"] = true
	await ticks(3)
	var no := not p.is_mantling()
	p.bot_input["jump"] = false
	await ticks(110)
	p.bot_input.erase("move")
	ok("a wall higher than the reach is not climbed", no and p.global_position.y < y0 + 1.1, "feet at +%.2f m" % (p.global_position.y - y0))
	for b in rig:
		b.queue_free()
	p.global_transform = start
	p.velocity = Vector3.ZERO
	await ticks(10)


func _feedback_pictures() -> void:
	say("-- pictures: viewmodel light, sights, damage direction")
	var cam := p.camera
	await wait(0.5)
	p._vm_light.visible = false
	await wait(0.2)
	await take("viewmodel_light_before")
	p._vm_light.visible = true
	await wait(0.2)
	await take("viewmodel_light_after")
	# The same under the red emergency lighting of the mission.
	if root.mission.logic.has_method("_emergency_lighting"):
		root.mission.logic._emergency_lighting(true)
		await wait(1.0)
		p._vm_light.visible = false
		await wait(0.2)
		await take("viewmodel_emergency_before")
		p._vm_light.visible = true
		await wait(0.2)
		await take("viewmodel_emergency_after")
		root.mission.logic._emergency_lighting(false)
	# Half way up to the sights.
	p.bot_input["aim"] = true
	await ticks(int(p.weapon().stats.ads_time * 120.0 * 0.5))
	await take("ads_half")
	await wait(0.4)
	await take("ads_full")
	p.bot_input["aim"] = false
	await wait(0.4)
	# Hits from the left and from behind.
	var at := cam.global_position
	var b := cam.global_transform.basis
	root.hud._on_damaged(26.0, at - b.x * 6.0 - b.z * 1.0)
	root.hud._on_damaged(12.0, at + b.z * 5.0 + b.x * 1.5)
	await wait(0.25)
	await take("damage_direction")
	await wait(2.4)


func _pause_clock() -> void:
	say("-- pause: the simulation clock and the mission time")
	var t0 := Game.now()
	var e0 := Game.elapsed()
	get_tree().paused = true
	await wait(2.0)
	var t1 := Game.now()
	var e1 := Game.elapsed()
	get_tree().paused = false
	await wait(0.5)
	ok("two seconds of pause do not move the units' clock", absf(t1 - t0) < 0.02, "%.3f s" % (t1 - t0))
	ok("nor the mission time", absf(e1 - e0) < 0.02, "%.3f s" % (e1 - e0))
	ok("the clock runs again afterwards", Game.now() - t1 > 0.3, "%.3f s" % (Game.now() - t1))


func _checkpoint() -> void:
	say("-- checkpoint: operator and room power")
	var breaker: Node = null
	for b in _breakers():
		if not b.dead:
			breaker = b
			break
	var room := ""
	if breaker:
		room = breaker.room
		breaker._kill(false)
	p.bot_input.erase("god")
	p.health = 62.0
	p.shields_left = 0
	p.nv_battery = 0.4
	p._last_damage_t = p._time
	await ticks(3)
	root.mission.save_checkpoint("dev check", p.global_transform)
	ok("a checkpoint was taken", Game.checkpoint.get("name", "") == "dev check")
	# Change everything, then restart from the checkpoint.
	p.health = 100.0
	p.shields_left = 3
	p.nv_battery = 1.0
	root.menus._restart_checkpoint()
	await wait(0.3)
	if not await _to_play():
		return
	await wait(1.0)
	ok("health returns as saved", absf(p.health - 62.0) < 6.0, "%.0f" % p.health)
	ok("a spent shield stays spent", p.shields_left == 0, str(p.shields_left))
	ok("the goggles' battery returns as saved", absf(p.nv_battery - 0.4) < 0.1, "%.2f" % p.nv_battery)
	if room != "":
		var dead := false
		for b in _breakers():
			if b.room == room and b.dead:
				dead = true
		ok("the room whose breaker was cut is still dark", Game.rooms.has(room) and not Game.rooms[room].lit and dead, room)
	else:
		say("   (no room breaker in this level: room power not checked)")
	# A checkpoint taken near death is still playable.
	p.health = 9.0
	p._last_damage_t = p._time
	root.mission.save_checkpoint("dev check 2", p.global_transform)
	root.menus._restart_checkpoint()
	await wait(0.3)
	if not await _to_play():
		return
	ok("health never returns below the floor", p.health >= Player.RESTORE_MIN_HEALTH - 0.5 and p.health < 60.0, "%.0f" % p.health)


func _breakers() -> Array:
	var out := []
	for b in root.level.find_children("*", "StaticBody3D", true, false):
		if b.has_method("restore_dead"):
			out.append(b)
	return out
