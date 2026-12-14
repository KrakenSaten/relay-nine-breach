extends RefCounted
## M6.0 engineering-foundation tests, driven by the autopilot (validation
## builds only). Both are GPU-independent and run headless in CI.
##
##   --rv_cpfidelity   with --mission=res://scenes/test/mission_fixture/fixture_checkpoint_mission.tres:
##                     what a restart from a checkpoint restores (audit BR-43),
##                     twice in a row from the same checkpoint:
##                       * the stage clock continues from the checkpoint, and a
##                         TIMER trigger that fired before it does not fire
##                         again (no duplicated wave);
##                       * a door leaf left open is open again;
##                       * the operator's health and ammunition, the units, the
##                         run statistics;
##                       * the mission definition is validated when it loads;
##                       * the local-telemetry hooks of the mission runner
##                         (attempt start, stages, checkpoint, death, restart,
##                         completion), recorded into a test folder that is
##                         deleted afterwards. Test data, not gameplay data.
##   --rv_telemetry    the local telemetry store on synthetic events only:
##                     off by default, recording, serialisation, limits,
##                     export, corruption recovery, failure safety, deletion,
##                     and that a record holds no identifying text.

var ap
var main
var player: Player
var m: MissionRunner

const FIDELITY_DIR := "user://telemetry_test_cpfidelity"
const STORE_DIR := "user://telemetry_test_store"


func _init(autopilot) -> void:
	ap = autopilot
	main = ap.main
	player = ap.player
	m = main.mission


func L(s: String) -> void:
	ap.L(s)


## A check whose outcome cannot depend on frame rate.
func req(name: String, ok: bool, detail := "") -> bool:
	return ap.require(name, ok, detail, false)


## A check that measures time.
func treq(name: String, ok: bool, detail := "") -> bool:
	return ap.require(name, ok, detail, true)


func _alive(spawn_id: String) -> int:
	return main.director.bots.filter(func(b): return is_instance_valid(b) and b.spawn_id == spawn_id and b.state != Teslabot.S.DEAD).size()


func _ammo() -> Array:
	return player.weapons.map(func(w): return [w.ammo, w.reserve])


func _counted(stats: Dictionary) -> Array:
	return [int(stats.get("shots", 0)), int(stats.get("hits", 0)), int(stats.get("kills", 0)), int(round(float(stats.get("damage_taken", 0.0))))]


# ================================================================== checkpoint fidelity
func cp_fidelity() -> void:
	var st: Dictionary = Game.checkpoint.get("rv_fid", {})
	match int(st.get("phase", 0)):
		0:
			await _fidelity_save()
		1:
			await _fidelity_first_restore(st)
		_:
			await _fidelity_second_restore(st)


func _fidelity_save() -> void:
	L("CHECKPOINT FIDELITY phase A: open D1, set the operator, enter 'clear', let the early timer fire, save, die")
	req("the checkpoint-fidelity fixture is running", m.def.id == "mission_fixture_checkpoint", m.def.id)
	_validated_at_load()
	# Telemetry into a test folder. The attempt began before the test could
	# switch recording on, so it is opened here the way begin() opens it.
	Game.telemetry.dir = FIDELITY_DIR
	Game.telemetry.delete_all()
	Game.telemetry.enabled = true
	m._telemetry_begin("")
	await ap._wait(0.3)
	var d1: Door = main.level.door("D1")
	d1.interact(player)
	await ap._wait(1.5)
	req("door D1 stands open", d1.is_open() and absf(d1.open_angle - d1.target) < 0.001, "target %.3f angle %.3f" % [d1.target, d1.open_angle])
	player.bot_input.god = false
	player.take_damage(23.0, player.global_position + Vector3.FORWARD)
	player.bot_input.god = true
	player.weapons[0].ammo = 17
	player.weapons[0].reserve = 90
	player.weapons[1].ammo = 5
	player.weapons[1].reserve = 21
	main.level.station("panel").done.emit()
	var t := 0.0
	while Game.checkpoint.get("name", "") != "inside" and t < 8.0:
		await ap._wait(0.1)
		t += 0.1
	if not req("phase A: checkpoint 'inside' saved in stage 'clear'", Game.checkpoint.get("name", "") == "inside" and m.stage == "clear", "%s / %s" % [Game.checkpoint.get("name", "none"), m.stage]):
		return
	var cp: Dictionary = Game.checkpoint
	req("phase A: the early timer fired before the save and spawned its wave once", _alive("sentry") == 1 and Array(cp.get("timed", [])).has("timer_early"), "sentries %d, timed %s" % [_alive("sentry"), cp.get("timed", "not saved")])
	req("phase A: the checkpoint holds the stage clock", cp.has("stage_t") and float(cp.stage_t) >= 1.4, str(cp.get("stage_t", "not saved")))
	var saved_door: Dictionary = cp.get("components", {}).get("door/D1", {})
	req("phase A: the checkpoint holds door D1's leaf position", absf(float(saved_door.get("open", 0.0)) - d1.target) < 0.001, str(saved_door))
	cp["rv_fid"] = {
		"phase": 1, "stage_t": float(cp.stage_t), "door": d1.target, "health": player.health,
		"ammo": [[17, 90], [5, 21]], "units": cp.bots.size(), "stats": _counted(cp.stats),
	}
	L("  saved: stage clock %.2f s, door D1 %.3f rad, health %.0f, ammunition %s, %d units" % [cp.stage_t, d1.target, player.health, _ammo(), cp.bots.size()])
	ap._write_log_named("rv_cpfidelity_phaseA.txt")
	player.bot_input.god = false
	player.take_damage(9999.0, player.global_position + Vector3.FORWARD)
	await ap._wait(2.5)
	main.menus._restart_checkpoint()
	Game.set_meta("rv_reload_pending", true)


## What every restore of this checkpoint must give back.
func _restored(st: Dictionary, which: String) -> void:
	_validated_at_load()
	req("%s: stage 'clear'" % which, m.stage == "clear", m.stage)
	treq("%s: the stage clock continues from the checkpoint (%.2f s), not from zero" % [which, st.stage_t], m._stage_t >= st.stage_t - 0.001 and m._stage_t < st.stage_t + 0.75, "%.2f s" % m._stage_t)
	req("%s: the early timer is known to have fired; the late one is still due" % which, m._timed.has("timer_early") and not m._timed.has("timer_late"), str(m._timed.keys()))
	req("%s: units as saved, no wave ran again (1 guard, 1 sentry)" % which, _alive("guard") == 1 and _alive("sentry") == 1 and main.director.bots.size() == int(st.units), "guard %d sentry %d total %d (saved %d)" % [_alive("guard"), _alive("sentry"), main.director.bots.size(), st.units])
	var d1: Door = main.level.door("D1")
	req("%s: door D1 stands open as saved" % which, absf(d1.target - st.door) < 0.001 and absf(d1.open_angle - st.door) < 0.001 and absf(d1.body.rotation.y - st.door) < 0.001, "target %.3f angle %.3f leaf %.3f (saved %.3f)" % [d1.target, d1.open_angle, d1.body.rotation.y, st.door])
	req("%s: health as saved (%.0f, above the difficulty floor)" % [which, st.health], is_equal_approx(player.health, float(st.health)), "%.1f" % player.health)
	req("%s: ammunition as saved" % which, _ammo() == st.ammo, "%s (saved %s)" % [_ammo(), st.ammo])
	req("%s: run statistics as saved" % which, _counted(Game.stats) == st.stats, "%s (saved %s)" % [_counted(Game.stats), st.stats])


func _fidelity_first_restore(st: Dictionary) -> void:
	L("CHECKPOINT FIDELITY phase B: first restore")
	var since := Time.get_ticks_msec()
	_restored(st, "first restore")
	# The late timer is due at 5.0 s of stage clock: 5.0 s minus what had run
	# before the save, counted from the restore.
	var fired := {}
	m.trigger_fired.connect(func(id: String):
		if id == "timer_late" and not fired.has("ms"):
			fired.ms = Time.get_ticks_msec()
			fired.clock = m._stage_t)
	var t := 0.0
	while not fired.has("ms") and t < 8.0:
		await ap._wait(0.05)
		t += 0.05
	var due := 5.0 - float(st.stage_t)
	var after := (float(fired.get("ms", 0)) - since) / 1000.0
	req("first restore: the late timer fired, once", fired.has("ms"), "not within 8 s")
	treq("first restore: it fired at its stage time (5.0 s on the stage clock)", absf(float(fired.get("clock", -1.0)) - 5.0) < 0.1, "%.2f s" % float(fired.get("clock", -1.0)))
	treq("first restore: it fired %.1f s after the restore, not 5.0 s" % due, absf(after - due) < 0.6, "%.2f s after the restore" % after)
	req("first restore: still one sentry after the late timer", _alive("sentry") == 1, str(_alive("sentry")))
	# The second restore comes from the pause menu, without dying.
	Game.checkpoint.rv_fid.phase = 2
	ap._write_log_named("rv_cpfidelity_phaseB.txt")
	main.menus._restart_checkpoint()
	Game.set_meta("rv_reload_pending", true)


func _fidelity_second_restore(st: Dictionary) -> void:
	L("CHECKPOINT FIDELITY phase C: second restore from the same checkpoint, then complete the mission")
	_restored(st, "second restore")
	var guard: Teslabot = m.bots.get("guard")
	for i in 40:
		if guard == null or guard.state == Teslabot.S.DEAD:
			break
		guard.explosion_damage(200.0, guard.global_position + Vector3(0.5, 0.5, 0.0))
		await ap._wait(0.05)
	await ap._wait(0.5)
	req("second restore: the mission can still be completed (state COMPLETE, stage 'out')", Game.state == Game.State.COMPLETE and m.stage == "out", "state %s stage %s" % [Game.State.keys()[Game.state], m.stage])
	_telemetry_hooks()


func _validated_at_load() -> void:
	var p = Game.get_meta("mission_problems", null)
	req("the mission definition was validated when it loaded, and is sound", p is PackedStringArray and (p as PackedStringArray).is_empty(), str(p))


## The three attempts the game's own hooks recorded during the run.
func _telemetry_hooks() -> void:
	var recs: Array = Game.telemetry.load_data().records
	L("  telemetry (test folder, test data): %s" % JSON.stringify(recs))
	if req("telemetry hooks: three attempts recorded", recs.size() == 3, "%d" % recs.size()):
		var a: Dictionary = recs[0]
		var b: Dictionary = recs[1]
		var c: Dictionary = recs[2]
		req("telemetry hooks: attempt 1 started with the mission, saved 'inside', reached 'clear', ended in death", a.start == "mission" and a.outcome == "died" and a.checkpoints == ["inside"] and a.stage_reached == "clear" and int(a.damage_taken) >= 23, JSON.stringify(a))
		req("telemetry hooks: attempt 2 is a checkpoint restoration ended by a restart", b.start == "checkpoint:inside" and b.outcome == "restarted" and int(b.attempt) == 2, JSON.stringify(b))
		req("telemetry hooks: attempt 3 is a checkpoint restoration that completed the mission", c.start == "checkpoint:inside" and c.outcome == "completed" and c.stage_reached == "out" and int(c.attempt) == 3, JSON.stringify(c))
		req("telemetry hooks: one run, this mission, OPERATOR", recs.all(func(r): return int(r.run) == int(a.run) and r.mission == "mission_fixture_checkpoint" and r.difficulty == "OPERATOR"))
	Game.telemetry.delete_all()
	Game.telemetry.enabled = false
	Game.telemetry.dir = Telemetry.DEFAULT_DIR
	req("telemetry hooks: the test folder was deleted", not DirAccess.dir_exists_absolute(FIDELITY_DIR))
	L("CHECKPOINT FIDELITY done")


# ================================================================== telemetry store
func telemetry() -> void:
	L("TELEMETRY: the local store, on synthetic events only (no gameplay data is involved)")
	req("a validation run never records: the setting is off and the game's recorder is disabled", not Settings.telemetry_enabled and not Game.telemetry.enabled)
	var t := Telemetry.new()
	t.dir = STORE_DIR
	t.delete_all()
	var zero := {"shots": 0, "hits": 0, "kills": 0, "damage_taken": 0.0}
	# 1. Off: nothing at all.
	t.begin_attempt("mission_x", "OPERATOR", "9.9.9", "", zero, 100.0)
	t.stage("infiltrate", 100.0)
	var wrote := t.end_attempt("died", {"shots": 5, "hits": 1, "kills": 0, "damage_taken": 10.0}, 110.0)
	req("off: nothing recorded, no file, no folder", not wrote and not FileAccess.file_exists(t.path()) and not DirAccess.dir_exists_absolute(STORE_DIR))
	# 2. On: two attempts of one run.
	t.enabled = true
	t.begin_attempt("mission_x", "VETERAN", "9.9.9", "", zero, 100.0)
	t.stage("infiltrate", 100.0)
	t.stage("upload", 160.4)
	t.checkpoint("objectives")
	var ok1 := t.end_attempt("died", {"shots": 40, "hits": 12, "kills": 2, "damage_taken": 133.6}, 191.2)
	t.begin_attempt("mission_x", "VETERAN", "9.9.9", "objectives", {"shots": 30, "hits": 10, "kills": 1, "damage_taken": 50.0}, 300.0)
	t.stage("upload", 300.0)
	var ok2 := t.end_attempt("completed", {"shots": 70, "hits": 30, "kills": 6, "damage_taken": 80.0}, 420.0)
	var data := t.load_data()
	req("on: both attempts written", ok1 and ok2 and data.records.size() == 2, "%s %s %d" % [ok1, ok2, data.records.size()])
	if data.records.size() == 2:
		var a: Dictionary = data.records[0]
		var b: Dictionary = data.records[1]
		req("record 1: run 1, attempt 1, started with the mission, died after 91 s in 'upload'", int(a.run) == 1 and int(a.attempt) == 1 and a.start == "mission" and a.outcome == "died" and int(a.duration_s) == 91 and a.stage_reached == "upload", JSON.stringify(a))
		# Numbers come back from JSON as floats; compare them as numbers.
		var stages_ok: bool = a.stages.size() == 2 and a.stages[0][0] == "infiltrate" and int(a.stages[0][1]) == 0 and a.stages[1][0] == "upload" and int(a.stages[1][1]) == 60
		req("record 1: stage times, checkpoint and counts", stages_ok and a.checkpoints == ["objectives"] and int(a.shots) == 40 and int(a.hits) == 12 and int(a.kills) == 2 and int(a.damage_taken) == 134, JSON.stringify(a))
		req("record 2: same run, attempt 2, a checkpoint restoration, completed; counts are this attempt's only", int(b.run) == 1 and int(b.attempt) == 2 and b.start == "checkpoint:objectives" and b.outcome == "completed" and int(b.duration_s) == 120 and int(b.shots) == 40 and int(b.hits) == 20 and int(b.kills) == 5 and int(b.damage_taken) == 30, JSON.stringify(b))
		var keys_ok := true
		for r in data.records:
			var ks: Array = r.keys()
			ks.sort()
			var want: Array = Telemetry.FIELDS.duplicate()
			want.sort()
			keys_ok = keys_ok and ks == want
		req("every record has exactly the schema-1 fields", keys_ok)
	req("the file is versioned (format and schema 1)", data.format == Telemetry.FORMAT and int(data.schema) == 1)
	# 3. Read back by another recorder: same records; the next run gets the next number.
	var t2 := Telemetry.new()
	t2.dir = STORE_DIR
	req("serialisation: a new reader gets the same records", JSON.stringify(t2.load_data().records) == JSON.stringify(data.records))
	t2.enabled = true
	t2.begin_attempt("mission_x", "RECRUIT", "9.9.9", "", zero, 0.0)
	t2.end_attempt("abandoned", zero, 12.0)
	var last: Dictionary = t2.load_data().records[-1]
	req("a new play-through is run 2; leaving the mission is 'abandoned'", int(last.run) == 2 and last.outcome == "abandoned", JSON.stringify(last))
	# 4. Nothing that identifies the player, the machine or a moment.
	var text := FileAccess.get_file_as_string(t.path()).to_lower()
	var leaks: Array = []
	for v in [OS.get_environment("USERNAME"), OS.get_environment("USER"), OS.get_environment("COMPUTERNAME"), OS.get_environment("HOSTNAME")]:
		if v.length() >= 3 and text.contains(v.to_lower()):
			leaks.append("an account or computer name")
	for s in ["res://", "user://", ":\\", ":/", "/home/", "/users/"]:
		if text.contains(s):
			leaks.append("a path (%s)" % s)
	var rx := RegEx.new()
	rx.compile("\\d{4}-\\d{2}-\\d{2}|\\d{2}:\\d{2}:\\d{2}")
	if rx.search(text):
		leaks.append("a date or clock time")
	req("the file holds no account or computer name, no path, no date or clock time", leaks.is_empty(), ", ".join(leaks))
	# 5. Limits.
	for i in Telemetry.MAX_RECORDS + 25:
		t.begin_attempt("mission_x", "OPERATOR", "9.9.9", "", zero, 0.0)
		t.stage("infiltrate", 0.0)
		t.end_attempt("abandoned", {"shots": i, "hits": 0, "kills": 0, "damage_taken": 0.0}, 30.0)
	data = t.load_data()
	req("limit: at most %d attempts are kept" % Telemetry.MAX_RECORDS, data.records.size() == Telemetry.MAX_RECORDS, "%d" % data.records.size())
	req("limit: the oldest are dropped first", int(data.records[0].run) > 3 and int(data.records[-1].shots) == Telemetry.MAX_RECORDS + 24, "first run %d" % int(data.records[0].run))
	req("limit: the file stays under %d bytes" % Telemetry.MAX_BYTES, t.stored_bytes() > 0 and t.stored_bytes() <= Telemetry.MAX_BYTES, "%d bytes" % t.stored_bytes())
	# 6. Export.
	var exported := t.export_copy("9.9.9")
	var ex = JSON.parse_string(FileAccess.get_file_as_string(STORE_DIR.path_join(Telemetry.EXPORT_FILE)))
	req("export: a readable copy with every stored attempt", exported != "" and ex is Dictionary and ex.get("format") == Telemetry.FORMAT and ex.get("records", []).size() == Telemetry.MAX_RECORDS and ex.has("fields"), exported.get_file())
	# 7. Damaged data.
	_put(t.path(), "{ this is not json")
	var bad := t.load_data()
	req("damaged file: read as empty, set aside, reported", bad.records.is_empty() and FileAccess.file_exists(STORE_DIR.path_join(Telemetry.UNREADABLE)) and t.last_error != "", t.last_error)
	t.begin_attempt("mission_x", "OPERATOR", "9.9.9", "", zero, 0.0)
	req("damaged file: recording goes on in a new file", t.end_attempt("died", zero, 5.0) and t.load_data().records.size() == 1)
	_put(t.path(), JSON.stringify({"format": Telemetry.FORMAT, "schema": 99, "next_run": 1, "records": []}))
	req("unknown schema: set aside, not misread", t.load_data().records.is_empty() and FileAccess.file_exists(STORE_DIR.path_join(Telemetry.UNREADABLE)))
	t.begin_attempt("mission_x", "OPERATOR", "9.9.9", "", zero, 0.0)
	t.end_attempt("died", zero, 5.0)
	DirAccess.rename_absolute(t.path(), t.path() + ".tmp")
	req("interrupted save: the complete temporary copy is used", t.load_data().records.size() == 1)
	# 8. A store that cannot be written never stops the game.
	_put(STORE_DIR.path_join("blocked"), "a file where a folder should be")
	var blocked := Telemetry.new()
	blocked.dir = STORE_DIR.path_join("blocked")
	blocked.enabled = true
	blocked.begin_attempt("mission_x", "OPERATOR", "9.9.9", "", zero, 0.0)
	var wrote_blocked := blocked.end_attempt("died", zero, 5.0)
	req("unwritable folder: the attempt is dropped and reported, nothing else happens", not wrote_blocked and blocked.last_error != "", blocked.last_error)
	DirAccess.remove_absolute(STORE_DIR.path_join("blocked"))
	# 9. Deletion.
	var gone := t.delete_all()
	req("delete: every telemetry file is gone, and the folder with them", gone and not DirAccess.dir_exists_absolute(STORE_DIR))
	L("TELEMETRY done")


func _put(p: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(p.get_base_dir())
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f:
		f.store_string(text)
		f.close()
