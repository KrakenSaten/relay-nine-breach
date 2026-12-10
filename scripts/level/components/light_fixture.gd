class_name LightFixture
extends Node3D
## A lamp: the light and the fixture that carries it, as one object. Move or
## turn the fixture to re-aim it; select the light inside to change its colour,
## energy or range.
##
## `room` names the room whose power the fixture hangs on. When that room's
## breaker is cut, every part in the group SWITCHED goes dark with it (the
## light itself and the glowing parts of the housing).

const SWITCHED := "room_switched"

## Room (a RoomVolume's room_name) whose breaker switches this fixture. Empty: always on.
@export var room := ""


func switched_parts() -> Array:
	var out: Array = []
	for n in find_children("*", "", true, false):
		if n.is_in_group(SWITCHED):
			out.append(n)
	return out
