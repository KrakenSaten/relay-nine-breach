class_name MissionTrigger
extends Resource
## Something that can happen during a mission.

enum Kind {
	## A level station emits a signal ("lockdown_panel" emits "done").
	STATION_SIGNAL,
	## The living player stays inside a level area for `seconds`.
	AREA_HOLD,
	## Every listed roster unit that was spawned is dead (and at least one was).
	UNITS_DOWN,
	## `seconds` after the stage named in `stage` was entered.
	TIMER,
	## Fired by the mission's logic (MissionRunner.fire).
	SCRIPT,
}

@export var id := ""
@export var kind := Kind.STATION_SIGNAL
## STATION_SIGNAL: Level.station id, e.g. "console", "breakers/1".
@export var station := ""
## STATION_SIGNAL: the signal's name.
@export var signal_name := "done"
## AREA_HOLD: Level.area id.
@export var area := ""
## AREA_HOLD, TIMER: how long.
@export var seconds := 0.0
## AREA_HOLD: message while holding; "%.1f" receives the seconds left.
@export var hold_text := ""
## UNITS_DOWN: roster ids.
@export var units: Array[String] = []
## Only counts while this stage is the current one. Empty: any stage.
## Required for AREA_HOLD and TIMER.
@export var stage := ""
