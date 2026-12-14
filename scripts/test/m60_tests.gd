extends RefCounted
## M6.0 engineering-foundation tests, driven by the autopilot (validation
## builds only). GPU-independent; they run headless in CI.
##
##   --rv_telemetry    the local telemetry store on synthetic events only:
##                     off by default, recording, serialisation, limits,
##                     export, corruption recovery, failure safety, deletion,
##                     and that a record holds no identifying text.

var ap
var main
var player: Player
var m: MissionRunner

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
