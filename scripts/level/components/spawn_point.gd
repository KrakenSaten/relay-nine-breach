class_name SpawnPoint
extends Marker3D
## Where a unit stands and the route it walks. The node's position is the
## post; `patrol` holds the route corners in level space.
##
## With an `id` it is a spawn point a mission's roster refers to
## (Level.spawn_point). Without one it is a post of the original garrison
## list (Level.spawns, in scene order), which nothing spawns from any more.

## The name a mission's roster uses for this place.
@export var id := ""
## The direction a unit posted here looks (level space, need not be unit
## length). Zero: toward the first corner of its route.
@export var facing := Vector3.ZERO

## Which part of the facility the post belongs to (a label for the roster).
@export var group := ""
@export var patrol: Array[Vector3] = []


func spec() -> Dictionary:
	return {"pos": global_position, "patrol": Array(patrol), "group": group}


## What Level.spawn_point returns for this node.
func point() -> Dictionary:
	return {"pos": global_position, "face": facing, "patrol": Array(patrol)}
