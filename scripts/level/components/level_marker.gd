class_name LevelMarker
extends Marker3D
## A named place in the level that code asks for by id (Level.marker):
## "player_start", "extraction", "core_center", "alarm/0" ... Move the node in
## the editor to move the place; its rotation is the facing where one is used.

@export var id := ""
## Anything else code needs to know about the place (Level.marker_info):
## plain values only.
@export var data := {}
