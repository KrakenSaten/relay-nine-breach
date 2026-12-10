extends SceneTree
## Makes the importer write every mesh of the level's model files to its own
## resource file (assets/models/meshes/<model>/<mesh>.res) and every material
## to assets/models/materials/<model>/<material>.tres, instead of keeping them
## inside the imported scene.
##
## Why: a scene saved from nodes duplicated out of an imported .glb cannot
## reference a mesh that lives inside that import; Godot embeds a full copy of
## the mesh in the saved scene instead (measured: two props -> 538 KB). With
## the mesh in its own file, both the imported model and the level scenes
## reference that one file. The materials have to follow: a mesh file would
## otherwise carry its own copy of each material it uses (measured: 121
## material objects for 28 distinct materials), where the model had one each.
## Both folders are written by the importer and are not stored in Git.
##
##   godot --headless --path . --script tools/glb_external_resources.gd
##   godot --headless --path . --import
##
## Idempotent. Rerun after adding a model or a mesh to one of the files below.

const MODELS := [
	"res://assets/models/props.glb",
	"res://assets/models/env_kit.glb",
	"res://assets/models/dock_kit.glb",
	"res://assets/models/control_kit.glb",
	"res://assets/models/m4_kit.glb",
	"res://assets/models/teslabot.glb",
]
const PH_DIR := "res://assets/models/ph"
const OUT := "res://assets/models/meshes"
const MATERIALS := "res://assets/models/materials"


func _init() -> void:
	var models: Array = MODELS.duplicate()
	for f in DirAccess.get_files_at(PH_DIR):
		if f.ends_with(".glb"):
			models.append(PH_DIR.path_join(f))
	var changed := 0
	var total := 0
	for path in models:
		var scene := load(path) as PackedScene
		if scene == null:
			printerr("cannot load " + path)
			quit(1)
			return
		var root := scene.instantiate()
		var names := {}
		var nodes: Array = root.find_children("*", "MeshInstance3D", true, false)
		if root is MeshInstance3D:
			nodes.append(root)
		for mi in nodes:
			if mi.mesh and mi.mesh.resource_name != "":
				names[mi.mesh.resource_name] = true
		root.free()
		var cfg := ConfigFile.new()
		cfg.load(path + ".import")
		var sub: Dictionary = cfg.get_value("params", "_subresources", {})
		var meshes: Dictionary = sub.get("meshes", {})
		var dir := OUT.path_join(path.get_file().get_basename())
		var before := var_to_str(meshes)
		var used := {}
		var sorted := names.keys()
		sorted.sort()
		for n in sorted:
			var file: String = String(n).validate_filename().replace(" ", "_")
			if used.has(file):
				printerr("%s: two meshes map to the file name '%s'" % [path, file])
				quit(1)
				return
			used[file] = true
			var entry: Dictionary = meshes.get(n, {})
			entry["save_to_file/enabled"] = true
			entry["save_to_file/path"] = dir.path_join(file + ".res")
			meshes[n] = entry
		total += sorted.size()
		var mat_dir := MATERIALS.path_join(path.get_file().get_basename())
		var mats_set: bool = cfg.get_value("params", "materials/extract", 0) == 1 and cfg.get_value("params", "materials/extract_path", "") == mat_dir
		if var_to_str(meshes) != before or not mats_set:
			sub["meshes"] = meshes
			cfg.set_value("params", "_subresources", sub)
			cfg.set_value("params", "materials/extract", 1)          # extract once, as .tres
			cfg.set_value("params", "materials/extract_format", 0)
			cfg.set_value("params", "materials/extract_path", mat_dir)
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(mat_dir))
			cfg.save(path + ".import")
			changed += 1
		print("%-58s %3d meshes" % [path.trim_prefix("res://"), sorted.size()])
	print("%d models, %d meshes, %d import files updated%s" % [models.size(), total, changed, "; now run --import" if changed > 0 else ""])
	quit(0)
