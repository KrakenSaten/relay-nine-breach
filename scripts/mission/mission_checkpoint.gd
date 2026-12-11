class_name MissionCheckpoint
extends Resource
## A point the player restarts from.

## Shown to the player ("CHECKPOINT - <NAME>") and stored in the save.
@export var name := ""
## A trigger id, or "stage:<id>".
@export var on := ""
@export var delay := 0.0
## Not saved unless this stage is the current one when it is due. Empty = always.
@export var only_in_stage := ""
## Where the restart puts the player: a level marker id (its rotation is the
## facing), or empty for where the player stands at the save.
@export var respawn_marker := ""
## Name in the validation log.
@export var label := ""
