extends Node
## Developer tool: prints the Substation 9-B layout (rooms, doors, stations,
## markers, spawn points, lights) for level design work. Never exported.
func _ready() -> void:
	await get_tree().process_frame

	var lvl: Level = (load("res://scenes/levels/substation_9b/substation_9b.tscn") as PackedScene).instantiate()
	add_child(lvl)
	lvl.build()
	for r in Game.rooms:
		var a: AABB = Game.rooms[r].aabb
		print("ROOM %s pos=%s end=%s lights=%d" % [r, a.position.snapped(Vector3.ONE*0.01), a.end.snapped(Vector3.ONE*0.01), Game.rooms[r].lights.size()])
	for id in lvl.doors:
		var d: Door = lvl.doors[id]
		print("DOOR %s at %s yaw=%.2f locked=%s w=%.2f" % [id, d.global_position.snapped(Vector3.ONE*0.01), d.rotation.y, d.locked, d.width])
	for id in lvl.stations:
		var s = lvl.stations[id]
		print("STATION %s %s %s" % [id, s.get_class(), (s.global_position.snapped(Vector3.ONE*0.01) if s is Node3D else "")])
	for id in lvl.markers:
		print("MARKER %s %s %s" % [id, lvl.markers[id].origin.snapped(Vector3.ONE*0.01), lvl.marker_data.get(id, {})])
	for id in lvl.spawn_points:
		var sp: Dictionary = lvl.spawn_points[id]
		print("SPAWN %s %s patrol=%d" % [id, sp.pos.snapped(Vector3.ONE*0.01), sp.patrol.size()])
	for id in lvl.areas:
		print("AREA %s %s" % [id, lvl.areas[id].global_position.snapped(Vector3.ONE*0.01)])
	print("PLAYER_START ", lvl.player_start.origin, " EXTRACT ", lvl.extraction_pos)
	for n in lvl.find_children("*", "Node3D", true, false):
		var sc: String = n.scene_file_path
		if sc.begins_with("res://scenes/components/"):
			print("COMP %s %s %s room=%s" % [sc.get_file(), n.name, n.global_position.snapped(Vector3.ONE*0.01), Game.room_at(n.global_position + Vector3.UP*0.5)])
	var lights := {}
	for l in lvl.find_children("*", "Light3D", true, false):
		var r: String = Game.room_at(l.global_position)
		lights[r] = lights.get(r, 0) + 1
	print("LIGHTS ", lights)
	get_tree().quit(0)
