class_name MissionWave
extends Resource
## Units that arrive when something happens.

enum Order {
	NONE,          ## stand or patrol as their spawn point says
	ALERT,         ## go to `order_at`
	HUNT,          ## search around `order_at`
	HUNT_HUNTERS,  ## as HUNT, but only the units marked `hunt` in the roster
}

## A trigger id, or "stage:<id>" for entering a stage.
@export var on := ""
@export var delay := 0.0
## Roster ids, spawned in this order.
@export var units: Array[String] = []
@export var order := Order.NONE
## A place (MissionRunner.place): "station:console", "marker:dispatch/dock", "player".
@export var order_at := ""
## Skip the wave unless Game.state is this when it is due; -1 = always.
@export var only_in_game_state := -1
## Skip the wave unless this stage is the current one when it is due. Empty = always.
@export var only_in_stage := ""
## Name in the validation log.
@export var label := ""
