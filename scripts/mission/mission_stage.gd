class_name MissionStage
extends Resource
## One stage of a mission: what the player is told, and what ends it.

@export var id := ""
## Game.State to switch to on entering the stage; -1 leaves it alone.
@export var game_state := -1
## Objective text. Empty when the mission's logic writes it (a count, a timer).
@export var objective := ""
## Where the objective marker sits: a place (see MissionRunner.place) such as
## "station:console", "marker:extraction", "area:extraction".
@export var objective_at := ""
## Added to that place (the marker floats above a panel, say).
@export var objective_offset := Vector3.ZERO
## Show the objective when the stage is entered. Off when the mission's logic
## shows something else first and the stage objective later.
@export var objective_on_entry := true
## Trigger ids; the stage is complete when each has fired while it was the
## current stage.
@export var goals: Array[String] = []
## The stage that follows.
@export var next := ""
## Entering this stage completes the mission.
@export var ends_mission := false
