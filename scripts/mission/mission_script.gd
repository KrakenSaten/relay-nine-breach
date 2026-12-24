class_name MissionScript
extends Node
## What one mission does that the definition cannot say: its set pieces. The
## runner calls these at fixed points; a mission overrides the ones it needs
## and leaves the rest. A script lives beside its MissionDef, belongs to one
## level, and may know that level's stations and markers by name. It holds no
## coordinates: places come from the level (runner.place, level.marker).
##
## The script is a child of the runner, so it is paused, freed and reloaded
## with the mission.

var runner: MissionRunner

var level: Level:
	get:
		return runner.level
var flags: Dictionary:
	get:
		return runner.flags


## Once, when the level exists and before anything is restored or spawned.
func setup() -> void:
	pass


## Once, when the navigation is baked and the player exists, at the start and
## after a restart from a checkpoint alike (runner.restoring tells which): the
## place for a population the roster does not describe.
func on_spawn() -> void:
	pass


## A checkpoint is about to be written: put what must be kept into `flags`.
func on_save() -> void:
	pass


## A trigger is about to fire; false drops it.
func accept_trigger(_id: String) -> bool:
	return true


## A trigger fired. Runs before the waves, checkpoints and stage change that
## follow it.
func on_trigger(_id: String) -> void:
	pass


## A goal of the current stage was met and others remain.
func on_progress(_stage: String) -> void:
	pass


## The stage was entered (after its objective was shown, before its waves).
func on_stage_entered(_stage: String) -> void:
	pass


## Write the objective of the current stage; called for stages whose
## definition has no objective text.
func refresh_objective(_quiet := false) -> void:
	pass


## Every frame, also while the game is not in play (briefing, menus).
func process_always(_delta: float) -> void:
	pass


## Every frame of play.
func process_active(_delta: float) -> void:
	pass


## Restart from a checkpoint, before the navigation bake: the level's objects
## have restored themselves and runner.flags is the saved state. Put back
## what belongs to no single object.
func on_restore_world(_cp: Dictionary) -> void:
	pass


## Restart from a checkpoint, once the player exists.
func on_resume(_cp: Dictionary) -> void:
	pass


## Restart from a checkpoint: the stage it was saved in is current again.
func on_stage_resumed(_stage: String) -> void:
	pass
