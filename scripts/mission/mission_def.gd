class_name MissionDef
extends Resource
## A mission as data: which level it plays in, its stages, what completes
## them, who is in the facility and who arrives later, and where a restart
## puts the player. MissionRunner executes any MissionDef; nothing in here
## is code, and nothing in here is a coordinate: places are named level
## markers, spawn points and stations (see Level).
##
## What a mission does that no other mission does (a scripted sequence, a
## lighting change, a countdown with its own wording) lives in `logic`, a
## script extending MissionScript.

## Shown by tools and logs; not the briefing text.
@export var id := ""
@export var title := ""
## The level scene this mission is played in.
@export_file("*.tscn") var level_scene := ""
## A script extending MissionScript, or none.
@export var logic: Script
## The stage a new mission starts in.
@export var first_stage := ""
@export var stages: Array[MissionStage] = []
## Things that can happen. Stages complete on them; waves and checkpoints
## follow them. Entering stage X also fires the built-in trigger "stage:X".
@export var triggers: Array[MissionTrigger] = []
## Every unit the mission can field.
@export var roster: Array[MissionSpawn] = []
@export var waves: Array[MissionWave] = []
@export var checkpoints: Array[MissionCheckpoint] = []
## Mission variables at the start ("flags"): saved with every checkpoint.
@export var variables := {}
## Named numbers the mission's logic reads (seconds, counts).
@export var tunables := {}
## A restart from a checkpoint restores the ammunition carried at the save,
## but never less than this per weapon slot (magazine + reserve).
@export var restore_min_ammo: Array[int] = []

@export_group("Operation")
## The rules this mission plays by: "deadband" (tactical infiltration
## against the Teslabots) or "outbreak" (SILENT OUTBREAK: survival against
## the infected). Game.mode while it runs.
@export var mode := "deadband"
## The operation card in the main menu. Empty fields fall back to
## Operation DEADBAND's briefing texts.
@export var card_note := ""
@export_multiline var card_summary := ""
@export var card_objective := ""
## The card's start button; empty = "BEGIN BRIEFING".
@export var begin_label := ""
## Opens the tactical briefing before play. Without one the mission starts
## behind its title card (`title_card`: lines of text).
@export var has_briefing := true
@export var title_card: Array[String] = []
## What the player carries. Empty = the operator's kit (carbine and
## sidearm, shield, night vision). Keys: "weapons" (WeaponDefs ids, in
## slot order), "loadout" (attachments), "overrides" (weapon id ->
## definition keys to replace), "ammo" (weapon id -> [magazine, reserve]),
## "tools" ("outbreak" = knife, flashlight, listen, throw, heal),
## "health_segment" (natural recovery refills only the current segment).
@export var kit := {}
## A scene added to the level before it is built: this mission's dressing,
## markers, spawn points, pickups and room beds (a marker it holds replaces
## the level's marker of the same id). None = the level as it is.
@export var overlay: PackedScene
## End-of-mission texts (keys win_kicker, win_title, win_text, fail_kicker,
## fail_title, fail_text); empty = Operation DEADBAND's.
@export var end_texts := {}


func stage(stage_id: String) -> MissionStage:
	for s in stages:
		if s.id == stage_id:
			return s
	return null


func trigger(trigger_id: String) -> MissionTrigger:
	for t in triggers:
		if t.id == trigger_id:
			return t
	return null


func tunable(key: String, fallback := 0.0) -> float:
	return float(tunables.get(key, fallback))


## Problems a designer should hear about before playing: references to things
## the definition does not contain. Places are checked against the level by
## MissionRunner.validate().
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	var stage_ids := {}
	for s in stages:
		if s.id == "" or stage_ids.has(s.id):
			out.append("stage id '%s' is empty or used twice" % s.id)
		stage_ids[s.id] = true
	var trigger_ids := {}
	for t in triggers:
		if t.id == "" or trigger_ids.has(t.id) or t.id.begins_with("stage:"):
			out.append("trigger id '%s' is empty, used twice or starts with 'stage:'" % t.id)
		trigger_ids[t.id] = true
	if not stage_ids.has(first_stage):
		out.append("first_stage '%s' is not a stage" % first_stage)
	var roster_ids := {}
	for r in roster:
		if r.id == "" or roster_ids.has(r.id):
			out.append("roster id '%s' is empty or used twice" % r.id)
		roster_ids[r.id] = true
	var known := func(on: String) -> bool:
		return trigger_ids.has(on) or (on.begins_with("stage:") and stage_ids.has(on.substr(6)))
	for s in stages:
		if s.next != "" and not stage_ids.has(s.next):
			out.append("stage '%s': next stage '%s' does not exist" % [s.id, s.next])
		for g in s.goals:
			if not trigger_ids.has(g):
				out.append("stage '%s': goal '%s' is not a trigger" % [s.id, g])
		if s.goals.is_empty() and not s.ends_mission:
			out.append("stage '%s' has no goal and does not end the mission" % s.id)
	for t in triggers:
		if t.stage != "" and not stage_ids.has(t.stage):
			out.append("trigger '%s': stage '%s' does not exist" % [t.id, t.stage])
		if t.kind == MissionTrigger.Kind.UNITS_DOWN:
			for u in t.units:
				if not roster_ids.has(u):
					out.append("trigger '%s': unit '%s' is not in the roster" % [t.id, u])
	for w in waves:
		if not known.call(w.on):
			out.append("a wave follows '%s', which is neither a trigger nor a stage" % w.on)
		for u in w.units:
			if not roster_ids.has(u):
				out.append("wave on '%s': unit '%s' is not in the roster" % [w.on, u])
	for c in checkpoints:
		if not known.call(c.on):
			out.append("checkpoint '%s' follows '%s', which is neither a trigger nor a stage" % [c.name, c.on])
	return out
