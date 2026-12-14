extends SceneTree
## Part of the export audit (see export_audit.py, which runs this):
## writes, for every file of the project, the files it depends on.
##
##   godot --headless --path . --script res://tools/export_audit/dump_dependencies.gd -- <out.json>
##
## Two kinds of edge are recorded:
##   * what Godot reports (ResourceLoader.get_dependencies): external
##     resources of text and binary resources alike, by path or by uid://;
##   * resource paths held as plain strings in text resources (.tscn, .tres):
##     an @export_file property such as GameRoot.mission_path or
##     MissionDef.level_scene names a file the game loads by that string, and
##     Godot does not report it as a dependency. Without these edges the whole
##     level looked unreachable (M6.0, audit BR-13).
## A uid:// that cannot be resolved (no UID cache: the project was never
## imported) is counted under "__meta__", so the audit can refuse to judge.

const SKIP_TOP := ["captures", "dist", "dist_validation", "staging", "docs", "branding", "validation"]
const TEXT_RESOURCES := ["tscn", "tres"]


func _walk(dir: String, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		out.append(dir.path_join(f))
	for s in d.get_directories():
		if s.begins_with(".") or (dir == "res://" and s in SKIP_TOP):
			continue
		_walk(dir.path_join(s), out)


## uid://... -> res://..., or "" when the UID is unknown.
func _uid_path(uid: String) -> String:
	var id := ResourceUID.text_to_id(uid)
	if id == ResourceUID.INVALID_ID or not ResourceUID.has_id(id):
		return ""
	return ResourceUID.get_id_path(id)


func _init() -> void:
	var files: Array = []
	_walk("res://", files)
	var deps := {}
	var unresolved: Array = []
	var string_edges := 0
	var rx := RegEx.new()
	rx.compile("\"((?:res|uid)://[^\"]+)\"")
	for f in files:
		if f.ends_with(".import") or f.ends_with(".uid") or f.ends_with(".md"):
			continue
		if not ResourceLoader.exists(f):
			deps[f] = null       # not a resource: never exported by the resource filter
			continue
		var d: Array = []
		for x in ResourceLoader.get_dependencies(f):
			var p: String = x
			if p.contains("::"):
				var parts := p.split("::")
				p = parts[2] if parts.size() > 2 and parts[2] != "" else _uid_path(parts[0])
				if p == "":
					unresolved.append("%s -> %s" % [f, parts[0]])
					continue
			elif p.begins_with("uid://"):
				var q := _uid_path(p)
				if q == "":
					unresolved.append("%s -> %s" % [f, p])
					continue
				p = q
			d.append(p)
		if f.get_extension() in TEXT_RESOURCES:
			for m in rx.search_all(FileAccess.get_file_as_string(f)):
				var s: String = m.get_string(1)
				if s.begins_with("uid://"):
					s = _uid_path(s)
					if s == "":
						continue   # an unknown uid in a string is not a dependency Godot would load
				s = s.get_slice("::", 0)
				if s != f and not s in d and (FileAccess.file_exists(s) or ResourceLoader.exists(s)):
					d.append(s)
					string_edges += 1
		deps[f] = d
	deps["__meta__"] = {
		"uid_cache": FileAccess.file_exists("res://.godot/uid_cache.bin"),
		"unresolved_uids": unresolved.size(),
		"unresolved_samples": unresolved.slice(0, 10),
		"string_edges": string_edges,
	}
	var fa := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	fa.store_string(JSON.stringify(deps))
	fa.close()
	print("dependencies of %d files written (%d string-path edges, %d unresolved uid references)" % [deps.size() - 1, string_edges, unresolved.size()])
	quit()
