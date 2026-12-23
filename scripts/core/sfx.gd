extends Node
## Pooled positional and UI audio. Sounds live in res://assets/audio/<name>.wav;
## a name with numbered variants (impact_metal_0..2, with or without a plain one beside
## them) is picked at random, never the same twice in a row.

const DIR := "res://assets/audio/"
const POOL_3D := 40
const POOL_2D := 12
const POOL_WEAPON := 40     # the player's gunfire layers (close, mechanics, room response)
const POOL_SLAP := 12       # positional early reflections from nearby walls

## A sound behind a wall: this much quieter, and dull above this frequency.
const WALL_DB := -3.5
const WALL_CUTOFF := 1300.0
const WALL_FILTER_DB := -36.0
const OPEN_CUTOFF := 6000.0
const OPEN_FILTER_DB := -18.0
## A shot in the open pushes the background down; it comes back at this rate (dB/s).
const DUCK_BACK := 6.0

var _cache := {}
var _last := {}            # name -> index played last: never the same variant twice in a row
var _duck := 0.0
var _duck_fx: AudioEffectAmplify
var _variants := {}
var _pool3d: Array[AudioStreamPlayer3D] = []
var _pool2d: Array[AudioStreamPlayer] = []
var _i3 := 0
var _i2 := 0
var _poolw: Array[AudioStreamPlayer] = []
var _pools: Array[AudioStreamPlayer3D] = []
var _iw := 0
var _is := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	for i in POOL_3D:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 6.0
		p.max_distance = 70.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.attenuation_filter_cutoff_hz = OPEN_CUTOFF
		p.attenuation_filter_db = OPEN_FILTER_DB
		p.panning_strength = 1.0
		p.area_mask = 1 << 5
		p.bus = "Effects"
		add_child(p)
		_pool3d.append(p)
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool2d.append(p)
	# Gunfire bypasses the generic room-reverb zones: the room response is an
	# authored layer chosen by room size (no doubled reverb).
	for i in POOL_WEAPON:
		var p := AudioStreamPlayer.new()
		p.bus = "Weapons"
		add_child(p)
		_poolw.append(p)
	for i in POOL_SLAP:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Weapons"
		p.area_mask = 0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		p.max_distance = 0.0
		p.panning_strength = 1.0
		p.attenuation_filter_db = 0.0
		add_child(p)
		_pools.append(p)


func stream(name: String) -> AudioStream:
	if not _variants.has(name):
		var list: Array[String] = []
		if ResourceLoader.exists(DIR + name + ".wav"):
			list.append(name)
		var i := 0
		while ResourceLoader.exists(DIR + "%s_%d.wav" % [name, i]):
			list.append("%s_%d" % [name, i])
			i += 1
		_variants[name] = list
	var vs: Array = _variants[name]
	if vs.is_empty():
		push_warning("Missing sound: " + name)
		return null
	var i := randi() % vs.size()
	if vs.size() > 1 and i == _last.get(name, -1):
		i = (i + 1) % vs.size()
	_last[name] = i
	var pick: String = vs[i]
	if not _cache.has(pick):
		_cache[pick] = load(DIR + pick + ".wav")
	return _cache[pick]


func play_3d(name: String, pos: Vector3, volume_db := 0.0, pitch_var := 0.06, unit := 6.0, pitch := 1.0) -> void:
	var s := stream(name)
	if s == null:
		return
	var p := _pool3d[_i3]
	_i3 = (_i3 + 1) % POOL_3D
	var wall := _behind_wall(pos)
	p.stream = s
	p.global_position = pos
	p.bus = "Effects"
	p.area_mask = 1 << 5
	p.volume_db = volume_db + (WALL_DB if wall else 0.0)
	p.attenuation_filter_cutoff_hz = WALL_CUTOFF if wall else OPEN_CUTOFF
	p.attenuation_filter_db = WALL_FILTER_DB if wall else OPEN_FILTER_DB
	p.unit_size = unit
	p.pitch_scale = pitch * (1.0 + randf_range(-pitch_var, pitch_var))
	p.play()


## Whether the level stands between the listener and a place further off. Two rays, so that
## a pillar or a crate does not count as a wall.
func _behind_wall(pos: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_squared_to(pos) < 9.0:
		return false
	var space := cam.get_world_3d().direct_space_state
	if space == null:
		return false
	var ear := cam.global_position
	var side := (pos - ear).cross(Vector3.UP).normalized() * 0.7
	for off: Vector3 in [Vector3.UP * 0.5, side + Vector3.UP * 0.9]:
		# Short of the source: what it stands on or hits is not in the way.
		var to := pos + off
		var q := PhysicsRayQueryParameters3D.create(ear, to - (to - ear).normalized() * 0.6, 1)
		if is_instance_valid(Game.player):
			q.exclude = [Game.player.get_rid()]
		if space.intersect_ray(q).is_empty():
			return false
	return true


## A small noise of the building (RoomLife): follows the ambience volume, and carries its
## own room.
func play_ambient(name: String, pos: Vector3, volume_db: float, unit: float, pitch := 1.0) -> void:
	var s := stream(name)
	if s == null:
		return
	var p := _pool3d[_i3]
	_i3 = (_i3 + 1) % POOL_3D
	p.stream = s
	p.global_position = pos
	p.bus = "Ambience"
	p.area_mask = 0
	p.volume_db = volume_db
	p.attenuation_filter_cutoff_hz = OPEN_CUTOFF
	p.attenuation_filter_db = OPEN_FILTER_DB
	p.unit_size = unit
	p.pitch_scale = pitch
	p.play()


## Pushes the background down by `db` for a moment (gunfire).
func duck_ambience(db: float) -> void:
	_duck = minf(_duck, -db)


## The dip right now, in dB (0 or less). The room beds of a level add it themselves.
func duck_db() -> float:
	return _duck


func ducked() -> bool:
	return _duck < -1.0


func _process(delta: float) -> void:
	if _duck_fx and not is_equal_approx(_duck_fx.volume_db, _duck):
		_duck_fx.volume_db = _duck
	if _duck < 0.0:
		_duck = minf(0.0, _duck + DUCK_BACK * delta)


func play(name: String, volume_db := 0.0, pitch_var := 0.04) -> void:
	var s := stream(name)
	if s == null:
		return
	var p := _pool2d[_i2]
	_i2 = (_i2 + 1) % POOL_2D
	p.stream = s
	p.bus = "Interface" if _is_interface(name) else "Effects"
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()


## Sounds of the interface itself (clicks, objective chimes, hit markers) go
## to the Interface bus; everything else that plays in 2D is an effect.
func _is_interface(name: String) -> bool:
	return name.begins_with("ui_") or name.begins_with("hitmarker")


## One layer of the player's own gunfire (2D, Weapons bus).
func weapon_layer(name: String, volume_db := 0.0, pitch_var := 0.03) -> void:
	var s := stream(name)
	if s == null:
		return
	var p := _poolw[_iw]
	_iw = (_iw + 1) % POOL_WEAPON
	p.stream = s
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()


## A positional early reflection (heard from the wall's direction).
func weapon_slap(name: String, pos: Vector3, volume_db: float) -> void:
	var s := stream(name)
	if s == null:
		return
	var p := _pools[_is]
	_is = (_is + 1) % POOL_SLAP
	p.stream = s
	p.global_position = pos
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-0.03, 0.03)
	p.play()


## Looping emitter attached to a node (ambience, robot hum).
func loop_3d(name: String, parent: Node3D, volume_db := -6.0, unit := 3.0, bus := "Effects") -> AudioStreamPlayer3D:
	var s := stream(name)
	if s == null:
		return null
	s = s.duplicate()
	if s is AudioStreamWAV:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(s.get_length() * s.mix_rate)
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = volume_db
	p.unit_size = unit
	p.max_distance = 30.0
	p.bus = bus
	p.autoplay = true
	p.area_mask = 1 << 5
	parent.add_child(p)
	return p


## A looping emitter that belongs to a level (an alarm, a motor). On the Effects bus, like
## the zones it may stand in: the effects volume then counts once, wherever it is.
func level_loop(name: String, parent: Node3D, volume_db := -6.0, unit := 3.0) -> AudioStreamPlayer3D:
	return loop_3d(name, parent, volume_db, unit)


func loop_2d(name: String, volume_db := -10.0, bus := "Ambience") -> AudioStreamPlayer:
	var s := stream(name)
	if s == null:
		return null
	s = s.duplicate()
	if s is AudioStreamWAV:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(s.get_length() * s.mix_rate)
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = volume_db
	p.bus = bus
	add_child(p)
	p.play()
	return p



# ---------------------------------------------------------------- M2 spatial audio
## Reverb buses used by per-room Area3D reverb zones (see LevelBuilder).
const REVERBS := {
	"Rev_Small": {"room": 0.38, "damp": 0.55, "wet": 0.22, "pre": 12.0, "spread": 0.8},
	"Rev_Hall": {"room": 0.92, "damp": 0.32, "wet": 0.34, "pre": 55.0, "spread": 1.0},
	"Rev_Servers": {"room": 0.45, "damp": 0.75, "wet": 0.18, "pre": 10.0, "spread": 0.7},
	"Rev_Dock": {"room": 0.75, "damp": 0.4, "wet": 0.28, "pre": 35.0, "spread": 1.0},
}


## In a reverb zone the engine sends a sound to the reverb only, unless the zone also names
## a bus: then the direct sound goes there and the room is added to it. Without that every
## step, blade and servo was heard as echo alone. The two levels share out what used to be
## one, so that the whole is about as loud as before and the direct sound leads.
const WORLD_DRY_DB := -2.0
const WORLD_WET_DB := -4.5


func open_zone(zone: Area3D) -> void:
	zone.audio_bus_override = true
	zone.audio_bus_name = "World"


## Bus layout: Master <- Effects <- (Weapons, World, the room reverbs), Ambience,
## Interface. The three groups are what the audio settings control; with
## every volume at 100 % nothing is attenuated by them.
func _setup_buses() -> void:
	for group in ["Effects", "Ambience", "Interface"]:
		if AudioServer.get_bus_index(group) == -1:
			AudioServer.add_bus()
			var gi := AudioServer.bus_count - 1
			AudioServer.set_bus_name(gi, group)
			AudioServer.set_bus_send(gi, "Master")
	var ab := AudioServer.get_bus_index("Ambience")
	if AudioServer.get_bus_effect_count(ab) == 0:
		_duck_fx = AudioEffectAmplify.new()
		AudioServer.add_bus_effect(ab, _duck_fx)
	# The direct sound of everything that plays inside a reverb zone (see open_zone).
	if AudioServer.get_bus_index("World") == -1:
		AudioServer.add_bus()
		var di := AudioServer.bus_count - 1
		AudioServer.set_bus_name(di, "World")
		AudioServer.set_bus_send(di, "Effects")
		AudioServer.set_bus_volume_db(di, WORLD_DRY_DB)
	if AudioServer.get_bus_index("Weapons") == -1:
		AudioServer.add_bus()
		var wi := AudioServer.bus_count - 1
		AudioServer.set_bus_name(wi, "Weapons")
		AudioServer.set_bus_send(wi, "Effects")
	for name in REVERBS:
		if AudioServer.get_bus_index(name) != -1:
			continue
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, name)
		AudioServer.set_bus_send(i, "Effects")
		AudioServer.set_bus_volume_db(i, WORLD_WET_DB)
		var r := AudioEffectReverb.new()
		var c: Dictionary = REVERBS[name]
		r.room_size = c.room
		r.damping = c.damp
		r.wet = c.wet
		r.dry = 0.0
		r.predelay_msec = c.pre
		r.spread = c.spread
		r.hipass = 0.15
		AudioServer.add_bus_effect(i, r)
	# Gentle master limiter: dense firefights must not clip.
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.5
		AudioServer.add_bus_effect(0, lim)
	Settings.apply_audio()


## A one-shot at the listener (player weapon, foley). Played as 3D so room
## reverb zones apply, with zero distance attenuation.
func play_local(name: String, volume_db := 0.0, pitch_var := 0.04) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		play(name, volume_db, pitch_var)
		return
	play_3d(name, cam.global_position + Vector3(0, -0.1, 0), volume_db + 2.0, pitch_var, 40.0)
