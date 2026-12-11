extends SceneTree
## Part of the export audit (see export_audit.py, which runs this):
## writes, for every file of the project, the files it depends on.
##
##   godot --headless --path . --script res://tools/export_audit/dump_dependencies.gd -- <out.json>

const SKIP_TOP := ["captures", "dist", "dist_validation", "staging", "docs", "branding", "validation"]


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


func _init() -> void:
	var files: Array = []
	_walk("res://", files)
	var deps := {}
	for f in files:
		if f.ends_with(".import") or f.ends_with(".uid") or f.ends_with(".md"):
			continue
		if not ResourceLoader.exists(f):
			deps[f] = null       # not a resource: never exported by the resource filter
			continue
		var d: Array = []
		if true:
			for x in ResourceLoader.get_dependencies(f):
				var p: String = x
				if p.contains("::"):
					var parts := p.split("::")
					p = parts[2] if parts.size() > 2 and parts[2] != "" else ResourceUID.get_id_path(ResourceUID.text_to_id(parts[0]))
				elif p.begins_with("uid://"):
					p = ResourceUID.get_id_path(ResourceUID.text_to_id(p))
				d.append(p)
		deps[f] = d
	var fa := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	fa.store_string(JSON.stringify(deps))
	fa.close()
	print("dependencies of %d files written" % deps.size())
	quit()
