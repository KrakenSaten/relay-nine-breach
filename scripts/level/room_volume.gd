class_name RoomVolume
extends Node3D
## Root of a room scene. Declares the room to the game (name and bounds, as
## used for lighting state, robot sight, audio and the tactical map) and holds
## the room's content in three groups:
##
##   Static     walls, floors, props and their colliders; source of the
##              navigation mesh
##   Dynamic    doors and interactable objects (kept out of the navigation mesh)
##   Fixtures   lights, signs, decals, probes and non-colliding dressing

@export var room_name := ""
## World-space bounds of the room.
@export var bounds := AABB()
## Position in the room list. Rooms can overlap at shared walls, and the first
## room in the list that contains a point wins, so the order is part of the level.
@export var order := 0
