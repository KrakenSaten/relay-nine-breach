extends RefCounted
## Verdict bookkeeping for the automated harness (validation builds only).
##
## Every run ends in exactly one verdict, written to <shots>/result.json and
## returned as the process exit code:
##
##   0  PASS        every recorded check held
##   0  NO_CHECKS   capture-only mode: it ran to the end but asserts nothing
##   1  FAIL        the application is wrong (a check failed on a healthy
##                  machine, a check that does not depend on timing failed, or
##                  the engine reported non-finite transforms / script errors)
##   2  INVALID     the machine could not run the test meaningfully: frames
##                  were so slow that timing-dependent checks or measurements
##                  mean nothing, or the test declared its reference unusable
##                  here (invalidate()). Not a pass and not evidence of a defect.
##   3  INCOMPLETE  the run did not reach its end (crash, kill, watchdog).
##                  result.json is written as INCOMPLETE at start and only
##                  replaced by finish(), so a run that dies cannot look green.
##   4  SKIPPED     the mode needs something this process does not have (a
##                  rendering device, for captures and frame-time
##                  measurements) and judged nothing. Not a pass: a skipped
##                  run is evidence of nothing.
##
## Captures taken along the way by a logic test (the scripted mission, the
## checkpoint tests) are evidence for a person to look at, not checks. In a
## process without a rendering device (--headless: the dummy renderer, which
## never emits RenderingServer.frame_post_draw) they are not taken; result.json
## lists each one under "captures_skipped", so a PASS of a logic test never
## claims that its pictures exist.
##
## State lives in a Dictionary stored on the Game autoload, so it survives the
## scene reloads that the checkpoint tests perform.

const EXIT_PASS := 0
const EXIT_FAIL := 1
const EXIT_INVALID := 2
const EXIT_INCOMPLETE := 3
const EXIT_SKIPPED := 4

## A frame longer than this is one where the engine had to drop simulation
## time (physics is capped at 8 steps of 1/120 s per frame = 66.7 ms).
const SLOW_FRAME_S := 0.068
## Environment is "degraded" when more than this share of frames was slow, or
## the average real frame rate was below MIN_AVG_FPS. Screenshots, scene loads
## and teleports cause isolated slow frames on a healthy machine; a healthy
## scripted run stays well under 5 %.
const MAX_SLOW_SHARE := 0.20
const MIN_AVG_FPS := 20.0
const META := "validation_state"

var d: Dictionary


class ErrorTap extends Logger:
	## Counts engine and script errors raised while a validation run is active.
	var mutex := Mutex.new()
	var nonfinite := 0
	var script_errors := 0
	var other_errors := 0
	var samples: PackedStringArray = []
	## Script errors have a list of their own: harmless messages must not crowd them out.
	var script_samples: PackedStringArray = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array) -> void:
		if error_type == Logger.ERROR_TYPE_WARNING and not ("cannot be normalized" in code or "cannot be normalized" in rationale):
			return
		mutex.lock()
		var text := rationale if rationale != "" else code
		if "is_finite" in code or "is_finite" in rationale or "cannot be normalized" in text or "cannot be normalized" in code:
			nonfinite += 1
		elif error_type == Logger.ERROR_TYPE_SCRIPT:
			script_errors += 1
			if script_samples.size() < 8:
				script_samples.append("%s (%s:%d in %s)" % [text, file.get_file(), line, function])
		else:
			other_errors += 1
		if samples.size() < 12:
			samples.append("%s (%s:%d in %s)" % [text, file.get_file(), line, function])
		mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass


static func attach(mode: String, out_dir: String):
	var v = new()
	if Game.has_meta(META):
		v.d = Game.get_meta(META)
		return v
	var tap := ErrorTap.new()
	OS.add_logger(tap)
	v.d = {
		"mode": mode, "out_dir": out_dir, "perf_mode": false, "checks": [],
		"frames": 0, "slow_frames": 0, "real_s": 0.0, "worst_ms": 0.0,
		"force_degraded": false, "tap": tap, "started_ms": Time.get_ticks_msec(),
		"invalid": [], "metrics": {}, "skipped": [], "captures_skipped": [],
	}
	Game.set_meta(META, v.d)
	v._write("INCOMPLETE", EXIT_INCOMPLETE, "run started; no verdict yet")
	return v


## True when this process draws frames: a real rendering driver behind a real
## display server. False under --headless, where the dummy renderer draws
## nothing, a viewport texture holds no picture and
## RenderingServer.frame_post_draw is never emitted.
static func rendering_available() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_driver_name() not in ["", "dummy"]


## What this process renders with, for messages: "headless (dummy)" or the driver.
static func rendering_description() -> String:
	return "%s (%s)" % [DisplayServer.get_name(), RenderingServer.get_current_rendering_driver_name()]


## The mode cannot run here at all (for example golden captures without a
## rendering device). The run ends SKIPPED unless something makes it a FAIL.
func skip(reason: String) -> void:
	d.skipped.append(reason)


## A capture a logic test asked for was not taken. Recorded, never judged.
func capture_skipped(capture_name: String, reason: String) -> void:
	d.captures_skipped.append({"name": capture_name, "reason": reason})


## Record a required condition. `timing_sensitive` = false marks checks whose
## outcome cannot depend on frame rate (pure maths, state inspection): those
## fail the run even on a degraded machine.
func check(name: String, ok: bool, detail := "", timing_sensitive := true) -> bool:
	d.checks.append({"name": name, "ok": ok, "detail": detail, "timing_sensitive": timing_sensitive})
	return ok


## Declare that this machine or setup cannot judge the test (for example a
## reference image recorded on a different graphics adapter). The run ends
## INVALID unless something already makes it a FAIL.
func invalidate(reason: String) -> void:
	d.invalid.append(reason)


## Attach measurements to result.json (not checks; they decide nothing).
func metric(name: String, value) -> void:
	d.metrics[name] = value


## Legacy tests report by writing PASS / OK / FAIL into log lines. Any line
## carrying an upper-case FAIL or FAILED token counts as a failed check.
func note_log(line: String) -> void:
	for token in ["FAIL", "FAILED"]:
		var i := line.find(token)
		while i >= 0:
			var before := line.substr(i - 1, 1) if i > 0 else " "
			var after := line.substr(i + token.length(), 1)
			if not _is_word_char(before) and not _is_word_char(after):
				check("log: " + line.strip_edges().left(160), false, "FAIL token in harness log")
				return
			i = line.find(token, i + 1)


static func _is_word_char(c: String) -> bool:
	return c != "" and (c.is_valid_identifier() or c.is_valid_int())


## Call once per rendered frame with the real (wall clock) frame time.
func frame(real_dt: float) -> void:
	d.frames += 1
	d.real_s += real_dt
	d.worst_ms = maxf(d.worst_ms, real_dt * 1000.0)
	if real_dt > SLOW_FRAME_S:
		d.slow_frames += 1


func slow_share() -> float:
	return float(d.slow_frames) / maxf(1.0, float(d.frames))


func avg_fps() -> float:
	return float(d.frames) / maxf(0.001, d.real_s)


func degraded() -> bool:
	if d.force_degraded:
		return true
	if d.frames < 120:
		return false   # too short to judge
	return slow_share() > MAX_SLOW_SHARE or avg_fps() < MIN_AVG_FPS


func environment() -> Dictionary:
	return {
		"degraded": degraded(),
		"frames": d.frames,
		"slow_frames": d.slow_frames,
		"slow_share": snappedf(slow_share(), 0.0001),
		"avg_real_fps": snappedf(avg_fps(), 0.1),
		"worst_frame_ms": snappedf(d.worst_ms, 0.1),
		"thresholds": {"slow_frame_ms": SLOW_FRAME_S * 1000.0, "max_slow_share": MAX_SLOW_SHARE, "min_avg_fps": MIN_AVG_FPS},
		"adapter": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_driver_name(),
		"display": DisplayServer.get_name(),
		"rendering_available": rendering_available(),
		"window": "%dx%d" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
		"texture_mem_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, 0.1),
		"video_mem_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"version": str(ProjectSettings.get_setting("application/config/version")),
		"export_build": OS.has_feature("template"),
		"level_mode": str(Game.get_meta("level_mode", "")),
		"level_ready_ms": snappedf(float(Game.get_meta("level_build_ms", 0.0)), 0.1),
	}


## Decide the verdict, write result.json and return the process exit code.
func finish() -> int:
	var tap: ErrorTap = d.tap
	var env := environment()
	var failed: Array = d.checks.filter(func(c): return not c.ok)
	var hard: Array = failed.filter(func(c): return not c.timing_sensitive)
	var verdict := "PASS"
	var code := EXIT_PASS
	var reason := "%d checks held" % d.checks.size()
	if tap.nonfinite > 0 or tap.script_errors > 0:
		verdict = "FAIL"
		code = EXIT_FAIL
		reason = "engine reported %d non-finite value errors and %d script errors" % [tap.nonfinite, tap.script_errors]
	elif not hard.is_empty():
		verdict = "FAIL"
		code = EXIT_FAIL
		reason = "%d timing-independent check(s) failed" % hard.size()
	elif not failed.is_empty() and not env.degraded:
		verdict = "FAIL"
		code = EXIT_FAIL
		reason = "%d check(s) failed on a healthy machine" % failed.size()
	elif not d.skipped.is_empty():
		verdict = "SKIPPED"
		code = EXIT_SKIPPED
		reason = "not run: " + "; ".join(PackedStringArray(d.skipped))
	elif not d.invalid.is_empty():
		verdict = "INVALID"
		code = EXIT_INVALID
		reason = "; ".join(PackedStringArray(d.invalid))
	elif not failed.is_empty():
		verdict = "INVALID"
		code = EXIT_INVALID
		reason = "%d timing-dependent check(s) failed while the machine was degraded (%s); rerun on a healthy machine" % [failed.size(), _degraded_why(env)]
	elif d.perf_mode and env.degraded:
		verdict = "INVALID"
		code = EXIT_INVALID
		reason = "performance measurement on a degraded machine (%s) is not representative" % _degraded_why(env)
	elif d.checks.is_empty():
		verdict = "NO_CHECKS"
		reason = "mode ran to the end but records no checks (capture or measurement only)"
	elif env.degraded:
		reason += "; machine was degraded (%s), timing-related observations are not representative" % _degraded_why(env)
	if not d.captures_skipped.is_empty() and code != EXIT_SKIPPED:
		reason += "; %d capture(s) not taken (%s)" % [d.captures_skipped.size(), d.captures_skipped[0].reason]
	_write(verdict, code, reason)
	return code


func _degraded_why(env: Dictionary) -> String:
	if d.force_degraded:
		return "forced by the harness self-test"
	return "%.0f %% of frames slower than %.0f ms, %.1f real FPS" % [env.slow_share * 100.0, SLOW_FRAME_S * 1000.0, env.avg_real_fps]


## End the run early without a verdict (watchdog, unknown mode).
func abort(reason: String) -> int:
	_write("INCOMPLETE", EXIT_INCOMPLETE, reason)
	return EXIT_INCOMPLETE


func summary_lines(verdict: String, code: int, reason: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var failed: Array = d.checks.filter(func(c): return not c.ok)
	out.append("VALIDATION RESULT: %s (exit %d) mode=%s - %s" % [verdict, code, d.mode, reason])
	out.append("VALIDATION checks: %d recorded, %d failed" % [d.checks.size(), failed.size()])
	for c in failed:
		out.append("  FAILED CHECK: %s%s" % [c.name, ("  [" + c.detail + "]") if c.detail != "" else ""])
	if not d.captures_skipped.is_empty():
		out.append("VALIDATION captures not taken: %d (%s)" % [d.captures_skipped.size(), d.captures_skipped[0].reason])
	return out


func _write(verdict: String, code: int, reason: String) -> void:
	var tap: ErrorTap = d.tap
	var res := {
		"verdict": verdict, "exit_code": code, "reason": reason, "mode": d.mode,
		"checks_total": d.checks.size(),
		"checks_failed": d.checks.filter(func(c): return not c.ok).size(),
		"checks": d.checks,
		"engine_errors": {"non_finite": tap.nonfinite, "script": tap.script_errors, "other": tap.other_errors, "samples": tap.samples, "script_samples": tap.script_samples},
		"skipped": d.skipped,
		"captures_skipped": d.captures_skipped,
		"environment": environment(),
		"metrics": d.metrics,
		"wall_seconds": snappedf((Time.get_ticks_msec() - d.started_ms) / 1000.0, 0.1),
	}
	d["last"] = [verdict, code, reason]
	var f := FileAccess.open(String(d.out_dir).path_join("result.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(res, "  "))
		f.close()
