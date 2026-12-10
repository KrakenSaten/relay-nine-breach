class_name Legal
## Licence notices the game must carry: the Godot Engine licence, the notices
## of the third-party components compiled into the engine, and the credits for
## third-party game assets. The engine texts come from the running engine, so
## they always match the build that is actually shipped.
##
## Shown in-game (Settings -> Licences) and written next to the executable by
## tools/build_release.ps1 (via tools/dump_licences.gd).

const ASSETS_NOTICE := "res://legal/THIRD_PARTY_ASSETS.txt"


static func assets_text() -> String:
	if FileAccess.file_exists(ASSETS_NOTICE):
		return FileAccess.get_file_as_string(ASSETS_NOTICE)
	return "Third-party asset notice is missing from this build (%s)." % ASSETS_NOTICE


static func godot_text() -> String:
	var v := Engine.get_version_info()
	return "This game uses Godot Engine %s.%s.%s, available under the following licence:\n\n%s" % [v.major, v.minor, v.patch, Engine.get_license_text()]


## Copyright holders and licence of every third-party component in the engine.
static func components_text() -> String:
	var out := PackedStringArray()
	for info in Engine.get_copyright_info():
		out.append(str(info.name))
		for part in info.parts:
			for c in part.copyright:
				out.append("    (c) " + str(c))
			out.append("    Licence: " + str(part.license))
		out.append("")
	return "\n".join(out)


## Full text of every licence named by components_text().
static func licence_texts() -> String:
	var out := PackedStringArray()
	var all: Dictionary = Engine.get_license_info()
	var names := all.keys()
	names.sort()
	for n in names:
		out.append("---- %s ----\n\n%s\n" % [n, all[n]])
	return "\n".join(out)


static func full_text() -> String:
	return "\n".join([
		assets_text(),
		"=".repeat(72), "GODOT ENGINE", "=".repeat(72), "",
		godot_text(), "",
		"=".repeat(72), "THIRD-PARTY COMPONENTS INCLUDED IN GODOT ENGINE", "=".repeat(72), "",
		components_text(),
		"=".repeat(72), "LICENCE TEXTS", "=".repeat(72), "",
		licence_texts(),
	])
