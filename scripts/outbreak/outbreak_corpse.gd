class_name OutbreakCorpse
extends Node3D
## SILENT OUTBREAK: one of the dead. It lies or sits exactly as a Sleeper
## does (the same body, the same pose) but never breathes and never twitches.
## The player cannot tell them apart at a glance; a knife-check settles it.

@export var variant := {}
@export var pose := "lie"   # "lie" or "sit"
@export var seed := 1
var checked := false
var body: Node3D


func _ready() -> void:
	add_to_group("outbreak_corpse")
	body = Infected.make_body()
	body.name = "Body"
	add_child(body)
	body.setup(variant, seed)
	body.set_lod(2)


var _t := 0.0


func _physics_process(delta: float) -> void:
	body.drive(delta, Vector3.ZERO, "corpse_sit" if pose == "sit" else "corpse_lie")
	# The dead do not move: once settled into the pose, it costs nothing.
	_t += delta
	if _t > 1.5:
		set_physics_process(false)


func save_state() -> Dictionary:
	return {"checked": checked}


func load_state(s: Dictionary) -> void:
	checked = bool(s.get("checked", false))
