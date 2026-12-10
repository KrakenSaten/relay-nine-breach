class_name M4Objects
extends RefCounted
## M4 interactive mission objects. Each lives in its own script under
## scripts/level/objects/ so that a saved scene can reference it (an inner
## class has no file to point at); the names here keep existing code working.

const HoldStation := preload("res://scripts/level/objects/hold_station.gd")
const BreakerLever := preload("res://scripts/level/objects/breaker_lever.gd")
const CapacitorStack := preload("res://scripts/level/objects/capacitor_stack.gd")
const BlastDoor := preload("res://scripts/level/objects/blast_door.gd")
const SteamValve := preload("res://scripts/level/objects/steam_valve.gd")
const AmmoCache := preload("res://scripts/level/objects/ammo_cache.gd")
