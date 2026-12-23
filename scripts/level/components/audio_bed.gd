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
## A second loop of another length over the first, so that the two together do not repeat
## within a visit. Same place and rules. Empty: none.
@export var detail := ""
@export_range(-60.0, 6.0, 0.5, "suffix:dB") var detail_db := -14.0
## The room falls quieter when its breaker is off.
@export var powered := false
## Small noises now and then, by name, separated by commas (RoomLife.KINDS). Empty: none.
@export var life := ""
@export_range(3.0, 120.0, 1.0, "suffix:s") var life_gap := 14.0
