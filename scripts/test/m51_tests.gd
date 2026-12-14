extends RefCounted
## M5.1 regression tests, driven by the autopilot (validation builds only).
##   --rv_stability       spring maths and robot animation at hostile time steps
##   --rv_slowframes      live combat with every frame held past the engine's 66.7 ms cap
##   --rv_mouse           mouse look ignores the window's content-scale factor
##   --rv_legal           licence notices are packaged and shown in the menu
##   --rv_selftest=<x>    proves the harness itself can fail:
##                          pass        -> PASS, exit 0
##                          fail        -> FAIL, exit 1
##                          env         -> INVALID, exit 2
##                          incomplete  -> process ends early, exit 3, result.json stays INCOMPLETE
##                          skip        -> SKIPPED, exit 4 (a skipped run is never a pass)
## None of these depend on frame rate, so their checks are recorded as
## timing-independent: they fail the run even on a degraded machine.

var ap
var main
var player: Player


func _init(autopilot) -> void:
	ap = autopilot
	main = ap.main
	player = ap.player


func L(s: String) -> void:
	ap.L(s)


func req(name: String, ok: bool, detail := "") -> bool:
	return ap.require(name, ok, detail, false)


# ------------------------------------------------------------------ stability
## The integrator BotAnim used up to 0.4.5 (semi-implicit Euler). Kept here
## only as the reference that shows the test has teeth.
static func _legacy_critical(x: float, v: float, target: float, omega: float, dt: float) -> Vector2:
	var f := omega * omega * (target - x) - 2.0 * omega * v
	v += f * dt
	x += v * dt
	return Vector2(x, v)


func stability() -> void:
	L("STABILITY TEST: springs and robot animation at slow-frame time steps")
	# Time steps a slow machine actually produces: the engine caps a frame at
	# 66.7 ms, and thinned-out (off-screen) robots accumulate two of those.
	var steps := [1.0 / 120.0, 1.0 / 60.0, 1.0 / 15.0, 2.0 / 15.0, 0.25, 1.0, 5.0]
	var omegas := [3.5, 6.0, 8.0, 11.0, 13.0, 16.0, 40.0]
	# 1) Reference: the previous integrator diverges inside the real range.
	var lx := 0.0
	var lv := 0.0
	for i in 400:
		var r := _legacy_critical(lx, lv, 1.0, 13.0, 1.0 / 15.0)
		lx = r.x
		lv = r.y
	req("reference: previous integrator diverges at omega 13, dt 66.7 ms (test can detect the defect)", not is_finite(lx) or absf(lx) > 1.0e6, "x after 400 steps = %s" % lx)
	# 2) Critically damped spring: finite, no overshoot from rest, converges.
	var worst_over := 0.0
	var worst_err := 0.0
	var finite := true
	for w in omegas:
		for dt in steps:
			var x := 0.0
			var v := 0.0
			var n := int(ceilf(20.0 / (w * dt))) + 1   # 20 time constants
			for i in n:
				var r := SpringMath.critical(x, v, 1.0, w, dt)
				x = r.x
				v = r.y
				finite = finite and is_finite(x) and is_finite(v)
				worst_over = maxf(worst_over, x - 1.0)
			worst_err = maxf(worst_err, absf(x - 1.0))
	req("critically damped spring stays finite for every omega x dt", finite)
	req("critically damped spring never overshoots from rest", worst_over < 1.0e-6, "max overshoot %.9f" % worst_over)
	req("critically damped spring converges within 20 time constants", worst_err < 1.0e-4, "max error %.9f" % worst_err)
	# 3) Matches the analytic solution independent of step size (0.5 s in 1 or 60 steps).
	var one := SpringMath.critical(0.0, 2.0, 1.0, 8.0, 0.5)
	var x60 := 0.0
	var v60 := 2.0
	for i in 60:
		var r := SpringMath.critical(x60, v60, 1.0, 8.0, 0.5 / 60.0)
		x60 = r.x
		v60 = r.y
	req("critically damped spring is step-size independent", absf(one.x - x60) < 1.0e-5 and absf(one.y - v60) < 1.0e-4, "dx %.9f dv %.9f" % [absf(one.x - x60), absf(one.y - v60)])
	# 4) Under-damped impulse spring: bounded by its initial energy, decays.
	var bounded := true
	var decayed := true
	for dt in steps:
		var k := SpringMath.underdamped_coeffs(BotAnim.IMPULSE_OMEGA, BotAnim.IMPULSE_ZETA, dt)
		var a := Vector3.ZERO
		var av := Vector3(9.0, -5.0, 7.0)
		var limit := av.length() / BotAnim.IMPULSE_OMEGA + 1.0e-4   # peak of an undamped spring
		var n := int(ceilf(3.0 / dt)) + 1
		for i in n:
			var na := a * k.x + av * k.y
			av = a * k.z + av * k.w
			a = na
			bounded = bounded and SpringMath.is_finite_v3(a) and a.length() <= limit
		decayed = decayed and a.length() < 1.0e-3
	req("impulse spring stays finite and within its energy bound for every dt", bounded)
	req("impulse spring has decayed after 3 s for every dt", decayed)
	var k1 := SpringMath.underdamped_coeffs(16.0, 0.55, 0.3)
	var a60 := Vector3.ZERO
	var v60b := Vector3(4.0, 0.0, 0.0)
	var k60 := SpringMath.underdamped_coeffs(16.0, 0.55, 0.3 / 60.0)
	for i in 60:
		var na := a60 * k60.x + v60b * k60.y
		v60b = a60 * k60.z + v60b * k60.w
		a60 = na
	req("impulse spring is step-size independent", absf((Vector3(4, 0, 0) * k1.y).x - a60.x) < 1.0e-5, "dx %.9f" % absf((Vector3(4, 0, 0) * k1.y).x - a60.x))
	# 4b) A robot's turn toward a fixed direction must finish. Left to
	# Vector3.slerp alone the remaining angle halves for ever, and once the
	# cross product is a subnormal number the engine can no longer normalise
	# the rotation axis and logs an error on every physics tick.
	var turn_done := true
	var turn_unit := true
	for to in [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(-1, 0, -0.3).normalized(), Vector3(-0.3, 0, 1).normalized()]:
		for from in [Vector3(0, 0, -1), Vector3(-0.6, 0, 0.8), Vector3(0.3, 0, 0.954).normalized(), Vector3(1, 0, 0.14).normalized()]:
			for tick in [1.0 / 120.0, 1.0 / 60.0, 1.0 / 15.0]:
				var f: Vector3 = from
				for i in int(6.0 / tick):
					f = Teslabot.turn_toward(f, to, 1.0 - exp(-4.0 * tick))
					turn_unit = turn_unit and absf(f.length() - 1.0) < 1.0e-4
				turn_done = turn_done and f == to
	req("a robot's turn reaches its target direction exactly within 6 s", turn_done)
	req("a robot's facing stays unit length through the turn", turn_unit)
	# 5) Live robots: drive the real animation at hostile steps, then inspect bones.
	await ap._wait(1.0)
	var bots: Array = main.director.bots.filter(func(b): return b.state != Teslabot.S.DEAD and not b.is_dormant())
	var seq := [1.0 / 15.0, 2.0 / 15.0, 0.25, 1.0, 1.0 / 15.0, 5.0]
	var bad_bones := 0
	var resets := 0
	for b in bots:
		b.set_process(false)
		b.set_physics_process(false)
		b.anim.stagger(Vector3(0.3, 0.0, 1.0))
		b.anim.hit("head", Vector3(1, 0, 0), 2.0)
		for i in 300:
			# aiming + attacking selects the stiffest springs (omega 11 and 13)
			b.anim.update(seq[i % seq.size()], 0.3, sin(i * 0.7), 0.4 * cos(i * 0.3), true, true, 0.3, 0.2)
		resets += b.anim.resets
		for n in b.bones:
			var node: Node3D = b.bones[n]
			if is_instance_valid(node) and not node.global_transform.is_finite():
				bad_bones += 1
		if not SpringMath.is_finite_v3(b.head_forward()):
			bad_bones += 1
	req("robots animated for 300 slow-frame steps have only finite bone transforms", bots.size() > 0 and bad_bones == 0, "%d robots, %d non-finite bones" % [bots.size(), bad_bones])
	req("no robot needed its non-finite recovery path during normal animation", resets == 0, "%d resets" % resets)
	# 6) Recovery: poison one robot's spring state and inputs; one update must heal it.
	if bots.size() > 0:
		var b: Teslabot = bots[0]
		b.anim._sp["head_yaw"][0] = NAN
		b.anim._sp["arm_pitch"][1] = INF
		b.anim.impulse("torso", Vector3(NAN, 0, 0))
		b.anim.update(1.0 / 60.0, 0.0, NAN, INF, true, true, 0.0, 0.0)
		b.anim.update(1.0 / 60.0, 0.0, 0.2, 0.1, true, false, 0.0, 0.0)
		var healed := true
		for n in b.bones:
			var node: Node3D = b.bones[n]
			if is_instance_valid(node) and not node.global_transform.is_finite():
				healed = false
		req("a robot with poisoned (NaN/inf) animation state recovers on the next update", healed and b.anim.resets >= 1, "resets=%d" % b.anim.resets)
	for b in bots:
		b.set_process(true)
		b.set_physics_process(true)
	# 7) Let the renderer consume those transforms; the engine must stay quiet.
	await ap._wait(2.0)
	var tap = ap.validation.d.tap
	req("renderer reported no non-finite transforms", tap.nonfinite == 0, "%d errors" % tap.nonfinite)
	L("STABILITY TEST done")


# ------------------------------------------------------------------ slow frames, live
## Reproduces the 0.4.5 failure on any machine: every frame is held past the
## engine's 66.7 ms cap while robots fight the (invulnerable) player and are
## repeatedly staggered, then normal pacing returns. The renderer must not be handed a single non-finite
## transform, during the slow spell or after it.
func slowframes() -> void:
	var hold: int = ap.slow_ms if ap.slow_ms > 0 else 150
	L("SLOW-FRAME TEST: %d ms added to every frame during live combat (god mode)" % hold)
	await ap._wait(2.0)
	ap.teleport(Vector3(13.2, 0.05, -2.6), Vector3(22, 2.5, -14))   # exposed in the turbine hall
	await ap._wait(1.0)
	ap.slow_ms = hold
	var frames0: int = ap.validation.d.frames
	var slow0: int = ap.validation.d.slow_frames
	var real0: float = ap.validation.d.real_s
	var windups := 0
	var in_combat := 0
	var was_attacking := {}
	var t := 0.0
	var hits := 0
	var next_hit := 1.0
	while t < 40.0:
		await ap._wait(0.2)
		t += 0.2
		ap._look(Vector3(22, 2.5, -14))
		if t >= next_hit:
			# Hit reactions drive the stiff under-damped joint springs: this is
			# what diverged in 0.4.5 (a staggered robot animated with a long step).
			next_hit += 3.0
			for b in ap._bots():
				b.anim.stagger(Vector3(0.4, 0.0, 1.0))
				b.anim.hit("arm_R", Vector3(1, 0, 0), 1.5)
				hits += 1
		in_combat = 0
		for b in ap._bots():
			if b.state == Teslabot.S.COMBAT:
				in_combat += 1
			var att: bool = b._attack_t >= 0.0
			if att and not was_attacking.get(b, false):
				windups += 1
			was_attacking[b] = att
	# Pacing of the slow spell alone (the run-wide figures include start-up).
	var spell_frames: int = ap.validation.d.frames - frames0
	var spell_share := float(ap.validation.d.slow_frames - slow0) / maxf(1.0, float(spell_frames))
	var spell_fps := float(spell_frames) / maxf(0.001, ap.validation.d.real_s - real0)
	L("  slow spell: %.0f game-seconds, real %.1f FPS average, %.0f %% of frames past the engine cap, %d attack wind-ups seen, %d hit reactions applied, %d units in combat at the end" % [t, spell_fps, spell_share * 100.0, windups, hits, in_combat])
	ap.slow_ms = 0
	await ap._wait(3.0)
	var tap = ap.validation.d.tap
	var bad := 0
	var resets := 0
	for b in main.director.bots:
		resets += b.anim.resets
		for n in b.bones:
			var node: Node3D = b.bones[n]
			if is_instance_valid(node) and not node.global_transform.is_finite():
				bad += 1
	# Preconditions: if these do not hold the run proves nothing (INVALID, not PASS).
	ap.require("precondition: frames really were slower than the engine cap", spell_share > 0.9, "%.0f %% of spell frames" % (spell_share * 100.0), true)
	ap.require("precondition: robots attacked during the slow spell (stiffest springs exercised)", windups >= 3, "%d wind-ups" % windups, true)
	ap.require("precondition: robots took hit reactions during the slow spell", hits >= 20, "%d hit reactions" % hits, true)
	req("renderer reported no non-finite transforms during or after the slow spell", tap.nonfinite == 0, "%d errors" % tap.nonfinite)
	req("every robot bone transform is finite after pacing recovers", bad == 0, "%d non-finite bones" % bad)
	req("no robot needed its non-finite recovery path", resets == 0, "%d resets" % resets)
	L("SLOW-FRAME TEST done")


# ------------------------------------------------------------------ mouse look
func mouse() -> void:
	L("MOUSE TEST: look input must not depend on the window's content scale")
	var win := DisplayServer.window_get_size()
	var base := Vector2(ProjectSettings.get_setting("display/window/size/viewport_width"), ProjectSettings.get_setting("display/window/size/viewport_height"))
	L("  window %dx%d, design canvas %dx%d (the engine scales InputEventMouseMotion.relative by their ratio)" % [win.x, win.y, int(base.x), int(base.y)])
	# The engine delivers both fields; build an event the way a 2x-scaled window would.
	var e := InputEventMouseMotion.new()
	e.screen_relative = Vector2(100.0, -40.0)   # physical mouse travel
	e.relative = Vector2(200.0, -80.0)          # the same travel after content scaling
	var d := Player.look_delta(e)
	req("look input uses unscaled mouse travel (screen_relative)", d.is_equal_approx(Vector2(100.0, -40.0)), "got %s" % d)
	var sens := 0.002
	player._pitch = 0.0
	player._recoil_pitch = 0.0
	var yaw0 := player.rotation.y
	player.apply_look(d, sens)
	var dyaw := wrapf(yaw0 - player.rotation.y, -PI, PI)
	req("100 px of mouse travel turns 100 x sensitivity radians", is_equal_approx(dyaw, 100.0 * sens) and is_equal_approx(player._pitch, 40.0 * sens), "yaw %.4f pitch %.4f" % [dyaw, player._pitch])
	player.apply_look(Vector2(0, -100000.0), sens)
	req("pitch stays clamped below vertical", player._pitch <= deg_to_rad(88.0) + 1.0e-6, "pitch %.3f" % player._pitch)
	L("MOUSE TEST done")


# ------------------------------------------------------------------ licence notices
func legal() -> void:
	L("LEGAL TEST: the build carries its licence notices")
	var assets := Legal.assets_text()
	req("third-party asset notice is packaged (%s)" % Legal.ASSETS_NOTICE, FileAccess.file_exists(Legal.ASSETS_NOTICE) and "polyhaven.com" in assets and "opengameart.org" in assets, "%d characters" % assets.length())
	req("Godot Engine licence text is available", "Permission is hereby granted" in Legal.godot_text())
	req("engine third-party component notices are available", Legal.components_text().length() > 2000 and Legal.licence_texts().length() > 5000, "%d + %d characters" % [Legal.components_text().length(), Legal.licence_texts().length()])
	main.menus.open("licences")
	await ap._wait(0.6)
	var boxes: Array = main.menus.content.find_children("*", "RichTextLabel", true, false)
	req("Settings -> Licences screen shows the notices", main.menus.screen == "licences" and boxes.size() == 1 and boxes[0].text.length() > 8000)
	await ap.shot("legal_licences_screen")
	main.menus.hide_all()
	L("LEGAL TEST done")


# ------------------------------------------------------------------ harness self-test
## Returns true when the run must end without a verdict.
func selftest() -> bool:
	var kind := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rv_selftest="):
			kind = a.get_slice("=", 1)
	L("HARNESS SELF-TEST '%s'" % kind)
	await ap._wait(0.5)
	match kind:
		"pass":
			req("self-test: a condition that holds", true)
		"fail":
			req("self-test: a deliberately unmet required condition", false, "expected: this run must exit 1")
		"env":
			ap.validation.d.force_degraded = true
			ap.require("self-test: a timing-dependent condition unmet on a degraded machine", false, "expected: this run must exit 2", true)
		"incomplete":
			L("self-test: ending the process before a verdict; result.json must stay INCOMPLETE")
			ap._finished = true
			ap.get_tree().quit(3)
			return true
		"skip":
			# A held condition plus a skip: the verdict must still be SKIPPED,
			# never PASS, because the mode did not do what it is for.
			req("self-test: a condition that holds in a run that is then skipped", true)
			ap.validation.skip("self-test: deliberately skipped; this run must exit 4")
		_:
			req("self-test: unknown kind '%s'" % kind, false)
	return false
