class_name StorySave
extends RefCounted
## The story on disk: one file in the user folder, written at the start of every
## chapter and at every checkpoint, and gone when the story has been finished.
##
## It holds what Game keeps between scenes: the story and the chapter, what the
## player carries into it (Game.carry), how the levels were left (Game.world), and
## the last checkpoint. All of it is plain values; a file with anything else in it
## is not read. The contents are checked against a hash first, so a damaged file is
## the same as none.
##
## Validation runs never touch the player's file (Settings.sandboxed). A test may
## name a file of its own.

const PATH := "user://story.sav"
const MAGIC := "RELAY NINE STORY"
const FORMAT := 1
const HASH := 64                # characters of a SHA-256 in hexadecimal
const MAX_BYTES := 8 * 1024 * 1024

## Set by a test: that file is used, whatever the run.
static var test_path := ""


static func path() -> String:
	return test_path if test_path != "" else PATH


static func enabled() -> bool:
	return test_path != "" or not Settings.sandboxed


## Write the story as it stands. Never stops the game: false if it could not.
static func write() -> bool:
	if not enabled() or Game.story == null:
		return false
	var data := {"format": FORMAT, "story": Game.story.resource_path, "chapter": Game.chapter,
		"mission": Game.story.chapters[Game.chapter].mission, "difficulty": Settings.difficulty,
		"carry": Game.carry, "world": Game.world, "checkpoint": Game.checkpoint}
	var body := var_to_bytes(data)
	var p := path()
	var f := FileAccess.open(p + ".tmp", FileAccess.WRITE)
	if f == null:
		push_warning("The story could not be saved (error %d)." % FileAccess.get_open_error())
		return false
	f.store_buffer(MAGIC.to_ascii_buffer())
	f.store_buffer(_hash(body).to_ascii_buffer())
	f.store_buffer(body)
	f.close()
	# Through a temporary file: an interrupted save leaves the old one or the new one.
	if FileAccess.file_exists(p) and DirAccess.remove_absolute(p) != OK:
		return false
	return DirAccess.rename_absolute(p + ".tmp", p) == OK


static func _hash(body: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(body)
	return h.finish().hex_encode()


## What is saved, or {} if there is nothing that can be played on.
static func read() -> Dictionary:
	if not enabled():
		return {}
	for p in [path(), path() + ".tmp"]:
		var data := _read(p)
		if not data.is_empty():
			return data
	return {}


static func _read(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var raw := FileAccess.get_file_as_bytes(p)
	var head := MAGIC.length() + HASH
	if raw.size() <= head or raw.size() > MAX_BYTES or raw.slice(0, MAGIC.length()).get_string_from_ascii() != MAGIC:
		return {}
	var body := raw.slice(head)
	if raw.slice(MAGIC.length(), head).get_string_from_ascii() != _hash(body):
		return {}
	var data = bytes_to_var(body)            # objects are not allowed in it
	if not (data is Dictionary) or data.get("format") != FORMAT:
		return {}
	for key in ["carry", "world", "checkpoint"]:
		if not (data.get(key) is Dictionary):
			return {}
	if not (data.get("story") is String) or not (data.get("chapter") is int) or not ResourceLoader.exists(data.story):
		return {}
	var s := load(data.story) as StoryDef
	if s == null:
		return {}
	# The chapter is known by its mission: its number changes when one is put in before it.
	# A save from before that was written down (24 December 2026) had three chapters, and
	# the sick bay has come in after the first.
	if data.get("mission") is String:
		data.chapter = -1
		for i in s.chapters.size():
			if s.chapters[i].mission == data.mission:
				data.chapter = i
	elif data.chapter >= 1:
		data.chapter += 1
	return data if s.has_chapter(data.chapter) else {}


## "CHAPTER 2  ·  NIGHT SHIFT  ·  RELAY CORE", or "" if there is no story to go on with.
static func describe() -> String:
	var data := read()
	if data.is_empty():
		return ""
	var s: StoryDef = load(data.story)
	var line := "CHAPTER %d  ·  %s" % [data.chapter + 1, s.chapters[data.chapter].title.to_upper()]
	var at := String(data.checkpoint.get("name", ""))
	return line if at == "" else line + "  ·  " + at.to_upper()


## Put the saved story back in Game. The game scene, loaded next, goes on from there.
static func resume() -> bool:
	var data := read()
	if data.is_empty():
		return false
	Game.story = load(data.story)
	Game.chapter = data.chapter
	Game.selected_mission = Game.story.chapters[data.chapter].mission
	Game.carry = data.carry
	Game.world = data.world
	Game.checkpoint = data.checkpoint
	if not Game.checkpoint.is_empty():
		Game.checkpoint.pending = true
	Settings.difficulty = clampi(int(data.get("difficulty", Settings.difficulty)), 0, 2)
	Settings.mark()
	return true


static func clear() -> void:
	if not enabled():
		return
	for p in [path(), path() + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
