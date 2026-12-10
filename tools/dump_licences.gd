extends SceneTree
## Writes the licence notices that must accompany a distributed build.
##   godot --headless --path . --script tools/dump_licences.gd -- <output dir>
## Used by tools/build_release.ps1. Exits 1 if anything could not be written.


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("usage: --script tools/dump_licences.gd -- <output dir>")
		quit(1)
		return
	var dir: String = args[0]
	DirAccess.make_dir_recursive_absolute(dir)
	var legal = load("res://scripts/core/legal.gd")
	var files := {
		"THIRD_PARTY_ASSETS.txt": legal.assets_text(),
		"GODOT_LICENSE.txt": legal.godot_text(),
		"GODOT_THIRD_PARTY_NOTICES.txt": legal.components_text() + "\n" + legal.licence_texts(),
	}
	var ok := true
	for name in files:
		var text: String = files[name]
		var f := FileAccess.open(dir.path_join(name), FileAccess.WRITE)
		if f == null or text.length() < 200:
			printerr("could not write a complete %s" % name)
			ok = false
			continue
		f.store_string(text)
		f.close()
		print("wrote %s (%d characters)" % [name, text.length()])
	quit(0 if ok else 1)
