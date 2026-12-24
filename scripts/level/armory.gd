extends StaticBody3D
## Armory case at the insertion point: opens the attachment loadout screen.


## Off where the mission does not let the operator choose attachments.
@export var enabled := true


func get_prompt(_p: Node) -> String:
	if not enabled:
		return "ARMORY - EMPTY"
	return "[F] ARMORY - CONFIGURE WEAPON"


func interact(_p: Node) -> void:
	if not enabled:
		return
	Sfx.play("weapon_switch", -4.0)
	Game.request_loadout.emit()
