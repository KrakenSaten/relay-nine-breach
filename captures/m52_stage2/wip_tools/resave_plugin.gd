@tool
extends EditorPlugin
## Temporary, never committed: opens every level and component scene in the
## editor and saves it, so the files are in the form the editor writes
## (resource ids on references) and a later save by a person changes only
## what that person changed.

const DIRS := ["res://scenes/components", "res://scenes/levels/substation_9b/rooms", "res://scenes/levels/substation_9b"]


func _enter_tree() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _run() -> void:
	await get_tree().create_timer(10.0).timeout
	var n := 0
	for dir in DIRS:
		var files := Array(DirAccess.get_files_at(dir))
		files.sort()
		for f in files:
			if not String(f).ends_with(".tscn"):
				continue
			EditorInterface.open_scene_from_path(dir.path_join(f))
			await _frames(40)
			EditorInterface.mark_scene_as_unsaved()
			var err := EditorInterface.save_scene()
			print("RESAVE ", dir.path_join(f), " ", err)
			n += 1
			await _frames(10)
	print("RESAVE DONE ", n)
	await _frames(20)
	get_tree().quit()
