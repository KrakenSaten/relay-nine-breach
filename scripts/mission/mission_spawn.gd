class_name MissionSpawn
extends Resource
## One unit of the mission's roster. Where it stands, which way it faces and
## the route it walks belong to the level (a SpawnPoint); how it behaves in
## this mission is here.

@export var id := ""
## Level.spawn_point id; empty means the same as `id`.
@export var point := ""
## Present when the mission starts.
@export var at_start := false
## Holds its post: returns to it and does not roam further than this (m). 0 = roams.
@export var leash := 0.0
## Powered down until woken.
@export var dormant := false
## Goes looking for the player: after a restart from a checkpoint, and when a
## wave orders its hunters out.
@export var hunt := false
## The kind of unit: a script whose new() is the unit (it meets the unit
## contract described in MissionRunner.spawn). None = a Teslabot.
@export var unit: Script
## Per-unit data for that kind (look, temperament, a state to start in).
@export var variant := {}
