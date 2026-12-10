class_name AudioBed
extends Marker3D
## The looping ambience of one room, played from this node's position. The
## player is created at run time (each bed needs a private copy of its
## stream for the loop points). Heard from another room it is quieter and
## muffled; see Level._spawn_beds.

## Name of the room (a RoomVolume's room_name) the bed belongs to.
@export var room := ""
## File name in res://assets/audio/, without ".wav".
@export var stream := ""
@export_range(-60.0, 6.0, 0.5, "suffix:dB") var volume_db := -12.0
