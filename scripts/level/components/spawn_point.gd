class_name SpawnPoint
extends Marker3D
## A garrison post: where a unit stands and the route it walks. The node's
## position is the post; `patrol` holds the route corners in level space.
## Level.spawns lists these in scene order.

## Which part of the facility the post belongs to (a label for the roster).
@export var group := ""
@export var patrol: Array[Vector3] = []


func spec() -> Dictionary:
	return {"pos": global_position, "patrol": Array(patrol), "group": group}
