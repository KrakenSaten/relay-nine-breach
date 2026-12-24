class_name PlacedSound
extends Marker3D
## One thing in a room that makes a sound of its own: a refrigerator, a radio left on, a
## wire against the mast. Only for the ear, like RoomLife: nothing reacts to it. The player
## is created at run time, and not in measured runs. Follows the ambience volume.

const OUTSIDE_DB := -14.0           # heard from another room
const OUTSIDE_CUTOFF := 700.0
const CUTOFF := 12000.0

## File name in res://assets/audio/, without ".wav" (and without the number of a variant).
@export var stream := ""
@export_range(-60.0, 6.0, 0.5, "suffix:dB") var volume_db := -10.0
## Heard at full strength within this distance.
@export_range(0.2, 20.0, 0.1, "suffix:m") var unit := 1.5
@export_range(2.0, 60.0, 1.0, "suffix:m") var reach := 12.0
## Seconds of silence between two times, about. 0: a loop that never stops.
@export_range(0.0, 120.0, 0.5, "suffix:s") var gap := 0.0

var _p: AudioStreamPlayer3D
var _room := ""
var _away := -1.0
var _t := 2.0
var _rng := RandomNumberGenerator.new()      # its own: the game's random numbers stay as they are


func _ready() -> void:
	if Game.autotest or stream == "":
		set_process(false)
		return
	_rng.randomize()
	if gap > 0.0:
		return
	_p = Sfx.loop_3d(stream, self, -60.0, unit, "Master")
	if _p == null:
		set_process(false)
		return
	_p.set_meta(Level.RUNTIME_ONLY, true)
	_p.max_distance = reach
	_p.area_mask = 0


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if gap > 0.0:
		_t -= delta
		if _t > 0.0:
			return
		_t = gap * _rng.randf_range(0.6, 1.7)
		if not Sfx.ducked() and cam.global_position.distance_to(global_position) < reach:
			Sfx.play_ambient(stream, global_position, volume_db + _rng.randf_range(-4.0, 0.0), unit, _rng.randf_range(0.94, 1.06))
		return
	if _room == "":
		_room = Game.room_at(global_position)
	var to := 0.0 if Game.room_at(cam.global_position) == _room else 1.0
	_away = to if _away < 0.0 else move_toward(_away, to, delta / 0.5)
	_p.volume_db = volume_db + OUTSIDE_DB * _away + Settings.ambience_db() + Sfx.duck_db()
	_p.attenuation_filter_cutoff_hz = CUTOFF * pow(OUTSIDE_CUTOFF / CUTOFF, _away)
