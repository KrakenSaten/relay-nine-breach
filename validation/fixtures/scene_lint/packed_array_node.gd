extends Node3D
## Test fixture for the scene lint (tools/validate.ps1, run detect-scene-lint):
## a node script that stores a packed array, which the lint must refuse.
## Not used by the game.

@export var names: PackedStringArray = []
