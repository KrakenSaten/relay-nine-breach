class_name Telemetry
extends RefCounted
## Local gameplay telemetry (M6.0, audit BR-07): an opt-in record of how each
## mission attempt went, kept on this computer, for tuning the game.
##
## Rules (docs/TELEMETRY.md):
##   * Off by default. Nothing is recorded, and no file is written, unless
##     the player turns it on (Settings, DATA).
##   * Local only: one file under the game's user folder (user://telemetry/).
##     This code has no network access; the game sends nothing anywhere.
##   * Nothing that identifies a person or a machine: no names, no device or
##     account identifiers, no paths, no dates or clock times. Attempts are
##     numbered; durations are whole seconds of mission time.
##   * Bounded: at most MAX_RECORDS attempts and MAX_BYTES on disk; the
##     oldest attempts are dropped first.
##   * The player can export a readable copy and delete everything from the
##     same settings page.
##   * A telemetry problem never stops the game: file errors are swallowed
##     (reported once with push_warning); a damaged or unknown file is set
##     aside and a new one started.
##
## One record per attempt. An attempt starts when the mission starts or the
## player restarts from a checkpoint, and ends when the mission is completed,
## the operator dies, the player restarts from a checkpoint, or leaves the
## mission (main menu, restart, quit). Attempts of one play-through share a
## run number.

const FORMAT := "relay-nine-breach.telemetry"
const SCHEMA := 1
const MAX_RECORDS := 200
const MAX_BYTES := 262144
const DEFAULT_DIR := "user://telemetry"
const FILE := "attempts.json"
const UNREADABLE := "attempts.unreadable.json"
const EXPORT_FILE := "telemetry_export.json"
const OUTCOMES := ["completed", "died", "restarted", "abandoned"]
## The fields of a record (schema 1). Nothing else is ever written.
const FIELDS := ["run", "attempt", "mission", "difficulty", "game_version", "start", "outcome",
	"duration_s", "stage_reached", "stages", "checkpoints", "shots", "hits", "kills", "damage_taken"]
const MAX_STAGES := 32
const MAX_CHECKPOINTS := 16

## Recording on or off. Settings sets it from the player's choice.
var enabled := false
## Where the file lives. Tests use their own folder.
var dir := DEFAULT_DIR
## The last file problem, for the settings page and the tests ("" = none).
var last_error := ""

var _open := {}           # the attempt in progress; empty when none
var _run := 0             # run number of the play-through in progress; 0 = none
var _attempt_no := 0
var _t0 := 0.0            # mission clock at the attempt's start
var _base := {}           # run statistics at the attempt's start
var _warned := false


# ------------------------------------------------------------------ recording
## An attempt starts: the mission (from_checkpoint "") or a restart from the
## named checkpoint. `stats` is Game.stats, `clock` Game.now().
func begin_attempt(mission: String, difficulty: String, game_version: String, from_checkpoint: String, stats: Dictionary, clock: float) -> void:
	_open = {}
	if not enabled:
		return
	if from_checkpoint == "" or _run == 0:
		_run = int(load_data().get("next_run", 1))
		_attempt_no = 0
	_attempt_no += 1
	_t0 = clock
	_base = stats.duplicate()
	_open = {
		"run": _run, "attempt": _attempt_no, "mission": mission, "difficulty": difficulty,
		"game_version": game_version,
		"start": "mission" if from_checkpoint == "" else "checkpoint:" + from_checkpoint,
		"stages": [], "checkpoints": [],
	}


func has_open_attempt() -> bool:
	return not _open.is_empty()


## The mission entered a stage (or resumed in one).
func stage(stage_id: String, clock: float) -> void:
	if _open.is_empty() or _open.stages.size() >= MAX_STAGES:
		return
	_open.stages.append([stage_id, _seconds(clock - _t0)])


## A checkpoint was saved during the attempt.
func checkpoint(cp_name: String) -> void:
	if _open.is_empty() or _open.checkpoints.size() >= MAX_CHECKPOINTS:
		return
	_open.checkpoints.append(cp_name)


## The attempt ended. Writes its record; true if it was written.
func end_attempt(outcome: String, stats: Dictionary, clock: float) -> bool:
	if _open.is_empty():
		return false
	var rec := _open
	_open = {}
	if not enabled:
		return false
	rec.outcome = outcome if outcome in OUTCOMES else "abandoned"
	rec.duration_s = _seconds(clock - _t0)
	rec.stage_reached = rec.stages[-1][0] if not rec.stages.is_empty() else ""
	for k in ["shots", "hits", "kills"]:
		rec[k] = maxi(0, int(stats.get(k, 0)) - int(_base.get(k, 0)))
	rec.damage_taken = maxi(0, roundi(float(stats.get("damage_taken", 0.0)) - float(_base.get("damage_taken", 0.0))))
	if rec.outcome in ["completed", "abandoned"]:
		_run = 0   # the play-through is over; the next start is a new run
	return _append(rec)


# ------------------------------------------------------------------ storage
func path() -> String:
	return dir.path_join(FILE)


## The stored data: {format, schema, next_run, records}. Never fails: a
## missing file is empty data; a damaged one is set aside (last_error says
## so) and empty data returned.
func load_data() -> Dictionary:
	var empty := {"format": FORMAT, "schema": SCHEMA, "next_run": 1, "records": []}
	var p := path()
	if not FileAccess.file_exists(p) and FileAccess.file_exists(p + ".tmp"):
		p += ".tmp"   # a save was interrupted after its temporary copy was complete
	if not FileAccess.file_exists(p):
		return empty
	var text := FileAccess.get_file_as_string(p)
	var data = JSON.parse_string(text) if text != "" else null
	if not (data is Dictionary) or data.get("format") != FORMAT or typeof(data.get("schema")) not in [TYPE_INT, TYPE_FLOAT] \
			or int(data.schema) != SCHEMA or not (data.get("records") is Array):
		_set_aside(p)
		return empty
	var records: Array = []
	for r in data.records:
		if r is Dictionary:
			records.append(r)
	return {"format": FORMAT, "schema": SCHEMA, "next_run": maxi(1, int(data.get("next_run", 1))), "records": records}


func record_count() -> int:
	return load_data().records.size()


## Bytes on disk (0 when nothing is stored).
func stored_bytes() -> int:
	var f := FileAccess.open(path(), FileAccess.READ)
	if f == null:
		return 0
	var n := f.get_length()
	f.close()
	return n


func _append(rec: Dictionary) -> bool:
	var data := load_data()
	data.records.append(rec)
	data.next_run = maxi(int(data.next_run), int(rec.run) + 1)
	while data.records.size() > MAX_RECORDS:
		data.records.pop_front()
	var text := JSON.stringify(data)
	while text.to_utf8_buffer().size() > MAX_BYTES and data.records.size() > 1:
		data.records.pop_front()
		text = JSON.stringify(data)
	return _write(path(), text)


## Write through a temporary file, so an interrupted save never leaves half
## a file behind.
func _write(p: String, text: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(p.get_base_dir()) != OK and not DirAccess.dir_exists_absolute(p.get_base_dir()):
		return _fail("cannot create %s" % p.get_base_dir())
	var tmp := p + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return _fail("cannot write %s (error %d)" % [tmp, FileAccess.get_open_error()])
	f.store_string(text)
	f.close()
	if FileAccess.file_exists(p) and DirAccess.remove_absolute(p) != OK:
		return _fail("cannot replace %s" % p)
	if DirAccess.rename_absolute(tmp, p) != OK:
		return _fail("cannot rename %s" % tmp)
	last_error = ""
	return true


func _set_aside(p: String) -> void:
	var aside := dir.path_join(UNREADABLE)
	if FileAccess.file_exists(aside):
		DirAccess.remove_absolute(aside)
	if DirAccess.rename_absolute(p, aside) != OK:
		DirAccess.remove_absolute(p)
	_fail("the telemetry file could not be read; it was set aside as %s and a new one started" % UNREADABLE)


func _fail(why: String) -> bool:
	last_error = why
	if not _warned:
		_warned = true
		push_warning("Local telemetry: " + why + " (the game is not affected)")
	return false


# ------------------------------------------------------------------ the player's controls
## A readable copy of everything stored, beside the data. Returns the file's
## full path, or "" if it could not be written.
func export_copy(game_version: String) -> String:
	var data := load_data()
	var out := {
		"format": FORMAT, "schema": SCHEMA, "exported_from": "Relay Nine: BREACH " + game_version,
		"about": "Local gameplay telemetry. One record per mission attempt. Mission-time durations in seconds; no dates, names, paths or device identifiers. See docs/TELEMETRY.md.",
		"fields": FIELDS, "records": data.records,
	}
	var p := dir.path_join(EXPORT_FILE)
	if not _write(p, JSON.stringify(out, "  ")):
		return ""
	return ProjectSettings.globalize_path(p)


## Delete everything telemetry has stored (data, export, set-aside copy) and
## forget the attempt in progress. True when nothing is left.
func delete_all() -> bool:
	_open = {}
	_run = 0
	_attempt_no = 0
	var ok := true
	for name in [FILE, FILE + ".tmp", UNREADABLE, EXPORT_FILE, EXPORT_FILE + ".tmp"]:
		var p := dir.path_join(name)
		if FileAccess.file_exists(p) and DirAccess.remove_absolute(p) != OK:
			ok = false
	if DirAccess.dir_exists_absolute(dir):
		DirAccess.remove_absolute(dir)   # only if empty; anything else in it is not ours
	if not ok:
		_fail("some telemetry files could not be deleted")
	return ok


static func _seconds(s: float) -> int:
	return maxi(0, roundi(s))
