class_name RoomLife
extends Node
## The small noises of a building: a drop, steel giving a little, a relay, ice under the
## floor. Now and then one of the kinds a room names (AudioBed.life) is heard from
## somewhere in that room, never close to the listener.
##
## They are only for the ear. Nothing reacts to them, and none of them may sound like
## something that matters: no steps, no voices, no servos.

## [quieter/louder dB, unit size, "high" = up under the ceiling, "low" = at the floor]
const KINDS := {
	"drip": [-8.0, 4.0, "low"], "creak": [-7.0, 7.0, "high"], "relay": [-12.0, 4.0, ""], "pipe": [-9.0, 6.0, "high"],
	"vent": [-9.0, 5.0, "high"], "grit": [-9.0, 4.0, "low"], "disk": [-8.0, 3.0, ""], "ice": [-7.0, 9.0, "low"],
	"rumble": [-5.0, 14.0, "high"], "gust": [-8.0, 9.0, "high"]}
const NEAR := 4.5

var _table := {}          # room -> [kinds, seconds between]
var _t := 6.0
var _last := ""
var _rng := RandomNumberGenerator.new()      # its own: the game's random numbers stay as they are


func setup(table: Dictionary) -> void:
	_table = table
	_rng.randomize()


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 2.0
	var cam := get_viewport().get_camera_3d()
	if cam == null or Sfx.ducked():
		return                 # after a shot there is nothing small to be heard
	var room := Game.room_at(cam.global_position)
	if not _table.has(room):
		return
	var kinds: PackedStringArray = _table[room][0]
	var gap: float = _table[room][1]
	_t = gap * _rng.randf_range(0.45, 1.6)
	var kind := kinds[_rng.randi() % kinds.size()].strip_edges()
	if kind == _last and kinds.size() > 1:
		kind = kinds[(kinds.find(kind) + 1) % kinds.size()].strip_edges()
	_last = kind
	if not KINDS.has(kind):
		push_warning("RoomLife: unknown kind '%s' in %s" % [kind, room])
		return
	var k: Array = KINDS[kind]
	var box: AABB = (Game.rooms[room].aabb as AABB).grow(-0.6)
	var at := cam.global_position
	for i in 8:
		var h: float = {"high": _rng.randf_range(0.7, 0.95), "low": _rng.randf_range(0.18, 0.25)}.get(k[2], _rng.randf_range(0.25, 0.6))
		at = box.position + box.size * Vector3(_rng.randf(), h, _rng.randf())
		if at.distance_to(cam.global_position) > NEAR:
			break
	Sfx.play_ambient("life_" + kind, at, k[0] + _rng.randf_range(-5.0, 1.0), k[1], _rng.randf_range(0.88, 1.1))
