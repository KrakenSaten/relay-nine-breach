class_name Infected
extends CharacterBody3D
## SILENT OUTBREAK: one of the infected, the facility's own night shift.
##
## Hearing is the main sense, and it is imperfect: sounds reach it through
## the building (OutbreakAcoustics) and it learns where a sound came INTO its
## room, never where the player is. Sight is short and motion-based: a still
## player in the dark is nearly invisible; a moving one in light is not; the
## flashlight is seen before the player is. Touch always alerts.
##
## States: DORMANT (a Sleeper: lying or sitting among the dead), IDLE, FEED,
## ORIENT (the head snaps round), INVESTIGATE (walks to where the sound came
## in), SEARCH, PURSUE (it has seen the player), LUNGE, GRAB, STAGGER, BATTER
## (at a door it cannot pass), RISE (a Sleeper waking), DEAD.
##
## No telepathy: an infected that starts pursuing, or orients while stirred
## up, inhales (a readable tell, ~1 s) and then moans. The moan is a sound
## like any other: the others hear it through the building and come toward
## the one that moaned, not toward the player. Kill it during the inhale and
## the chain never starts.
##
## Meets the unit contract of MissionRunner (spawn_id, patrol_points,
## dormant, hunter, post, leash; setup_unit, face, alert_to, is_dormant,
## is_dead, grace, save_unit, load_unit) and the weapon's hit contract
## (hitboxes on layer 4 carrying meta "bot" and "zone"; take_damage).

enum S { DORMANT, IDLE, FEED, ORIENT, INVESTIGATE, SEARCH, PURSUE, LUNGE, GRAB, STAGGER, BATTER, RISE, DEAD }
const NAMES := ["dormant", "idle", "feed", "orient", "investigate", "search", "pursue", "lunge", "grab", "stagger", "batter", "rise", "dead"]

## Thresholds (loudness tiers) above which a sound is noticed, by state.
const HEAR := {S.DORMANT: 1.75, S.FEED: 1.15, S.IDLE: 0.5, S.ORIENT: 0.35, S.INVESTIGATE: 0.4, S.SEARCH: 0.3,
	S.BATTER: 0.85, S.PURSUE: 1.4}
const SHAMBLE := 0.75
const INVESTIGATE_SPEED := 1.05
const PURSUE_SPEED := 3.75
const LUNGE_REACH := 1.95
const GRAB_REACH := 1.45
const CALM_RATE := 0.021      # agitation lost per second at rest

# --- unit contract ---------------------------------------------------------
var spawn_id := ""
var patrol_points: Array[Vector3] = []
var dormant := false
var hunter := false
var post := Vector3.ZERO
var leash := 0.0
var variant := {}

var state: int = S.IDLE
## The body (InfectedBody, scripts/outbreak/infected_body.gd): the look and
## the procedural animation. Loaded by path, so the AI runs (with a plain
## stand-in) even where the body is missing.
var body: Node3D
const BODY_SCRIPT := "res://scripts/outbreak/infected_body.gd"
var agent: NavigationAgent3D
var health := 100.0
## How stirred up it is, 0..1: raised by what it notices, lowered by quiet.
var agitation := 0.0
## How sure it is that it sees the player, 0..1 (1 = pursuit).
var awareness := 0.0
## Its own hearing offset (tiers; ear defenders hear less).
var sensitivity := 0.0
var pose := ""                 # "lie", "sit", "feed" or "": how it rests
var killed_by := ""            # "takedown", "knife", "shot"

var _face := Vector3.FORWARD
var _goal := Vector3.ZERO
var _moving := false
var _speed := 0.0
var _t := 0.0                  # seconds in the current state
var _stim := Vector3.ZERO      # where the last thing it noticed seemed to be
var _stim_loud := 0.0
var _stim_kind := ""
var _inhale_t := -1.0
var _moan_cd := 0.0
var _vocal_t := 6.0
var _breath_t := 2.0
var _sense_t := 0.0
var _grace := 0.0
var _seen_t := 99.0            # seconds since it last saw the player
var _last_seen := Vector3.ZERO
var _search_left := 0.0
var _search_pick := 0.0
var _batter_door: Door = null
var _batter_at := Vector3.ZERO
var _strike_t := 1.0
var _wander_t := 0.0
var _wander_i := 0
var _lunge_hit := false
var _grab_bite := 0.0
var _struggle_t := 0.0
var _stagger_len := 0.9
var _door_cd := 0.0
var _heard_cd := {}
var _push := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _voice: AudioStreamPlayer3D
var _near: AudioStreamPlayer3D      # breath and feeding, audible only close
var _voice_db := 0.0
var _near_db := 0.0
var _obst_t := 0.0
var _lod := 0
var _lod_t := 0.0
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _sep := Vector3.ZERO
var _sep_n := 0
var _death_t := 0.0
var _rest_state: int = S.IDLE  # what it goes back to when nothing comes of a sound

## Units holding one of the few attack places (Difficulty "attackers").
static var attackers: Array = []
## The player's LISTEN stance, 0..1: distant and obstructed voices come forward.
static var listen_boost := 0.0


## Is this place inside a pool of light? The rooms have no power; the
## emergency beacons (group "so_light") light a little around them.
static func lit_at(p: Vector3) -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	for l in tree.get_nodes_in_group("so_light"):
		var light := l as OmniLight3D
		if light and light.visible and light.light_energy > 0.2 and light.global_position.distance_to(p) < light.omni_range * 0.42:
			return true
	return false


# ------------------------------------------------------------------ contract
func setup_unit(v: Dictionary) -> void:
	variant = v


func _ready() -> void:
	add_to_group("infected")
	collision_layer = 1 << 2
	collision_mask = 1 | (1 << 1) | (1 << 2)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.6
	agent.target_desired_distance = 0.7
	agent.radius = 0.4
	agent.height = 1.8
	agent.path_max_distance = 3.0
	add_child(agent)
	_rng.seed = hash(spawn_id) if spawn_id != "" else randi()
	sensitivity = _rng.randf_range(-0.12, 0.12) + (0.45 if variant.get("ear_defenders", false) else 0.0)
	body = make_body()
	body.name = "Body"
	add_child(body)
	body.setup(variant, int(_rng.seed % 100000))
	body.make_hitboxes(self)
	if body.has_signal("strike"):
		body.strike.connect(_on_strike)
	if body.has_signal("footstep"):
		body.footstep.connect(_on_footstep)
	_voice = _make_player(8.0, 46.0)
	_near = _make_player(1.6, 9.0)
	if OutbreakAcoustics.instance:
		OutbreakAcoustics.instance.register(self)
	pose = String(variant.get("pose", ""))
	var start := String(variant.get("state", ""))
	if dormant:
		state = S.DORMANT
		if pose == "":
			pose = "lie"
	elif start == "feed" or pose == "feed":
		pose = "feed"
		state = S.FEED
		_near.stream = _loop("so_feed_loop")
		_near.play(_rng.randf_range(0.0, 3.0))
	elif start == "batter":
		state = S.BATTER
		agitation = float(variant.get("agitation", 0.85))
		var acoustics := OutbreakAcoustics.instance
		if acoustics and variant.has("door"):
			_batter_door = acoustics.level.door(String(variant.door))
	_rest_state = state if state in [S.IDLE, S.FEED, S.DORMANT] else S.IDLE
	_vocal_t = _rng.randf_range(4.0, 22.0)
	_breath_t = _rng.randf_range(0.5, 4.0)
	_last_pos = global_position


func _make_player(unit: float, maxd: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = "Effects"
	p.unit_size = unit
	p.max_distance = maxd
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	# Dry: the reverb zones would make it wet-only (audit BR-04).
	p.area_mask = 0
	p.position = Vector3(0, 1.55, 0)
	p.attenuation_filter_cutoff_hz = 20500.0
	add_child(p)
	return p


func _loop(name: String) -> AudioStream:
	var s: AudioStream = Sfx.stream(name)
	if s == null:
		return null
	s = s.duplicate()
	if s is AudioStreamWAV:
		(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		(s as AudioStreamWAV).loop_end = int(s.get_length() * (s as AudioStreamWAV).mix_rate)
	return s


func _exit_tree() -> void:
	attackers.erase(self)
	if OutbreakAcoustics.instance:
		OutbreakAcoustics.instance.unregister(self)


func face(dir: Vector3) -> void:
	dir.y = 0.0
	if dir.length() < 0.01:
		return
	_face = dir.normalized()
	look_at(global_position + _face, Vector3.UP)
	if _batter_door:
		_batter_at = global_position


func is_dead() -> bool:
	return state == S.DEAD


func is_dormant() -> bool:
	return state == S.DORMANT


func grace(seconds: float) -> void:
	_grace = seconds


## Sent somewhere by the mission: it goes to look, stirred up.
func alert_to(pos: Vector3) -> void:
	if state == S.DEAD:
		return
	agitation = maxf(agitation, 0.7)
	_stim = pos
	_stim_loud = 2.5
	_stim_kind = "script"
	if state == S.DORMANT:
		_wake()
	else:
		_enter(S.INVESTIGATE)


func save_unit() -> Dictionary:
	return {"health": health, "rest": NAMES[_rest_state]}


func load_unit(d: Dictionary) -> void:
	health = float(d.get("health", health))
	# A restored unit is calm: the facility settled while the player was away.
	agitation = 0.0


func describe() -> String:
	return "%s %s ag=%.2f aw=%.2f" % [spawn_id, NAMES[state], agitation, awareness]


# ------------------------------------------------------------------ hearing
func _threshold() -> float:
	var base: float = HEAR.get(state, 9.0)
	return base - agitation * 0.35 + sensitivity - float(Difficulty.cur().get("hearing", 0.0))


## A sound reached it (OutbreakAcoustics): `loud` in tiers above its room's
## floor, `perceived` where it seems to come from.
func hear(loud: float, perceived: Vector3, kind: String, _src: Vector3, source: Node) -> void:
	if state in [S.DEAD, S.RISE, S.LUNGE, S.GRAB, S.STAGGER] or _grace > 0.0:
		return
	var from_infected := source is Infected
	if from_infected and kind != "voice" and agitation < 0.35:
		return   # the shuffling and battering of its own kind it ignores when calm
	if kind == "voice" and state == S.FEED and agitation < 0.3:
		return   # feeding, it ignores the others' moans unless already stirred up
	var thr := _threshold()
	if kind == "lift":
		thr = minf(thr, 1.5)
	if loud < thr:
		if loud > thr - 0.35 and state != S.DORMANT:
			agitation = minf(1.0, agitation + 0.03)
		return
	var margin := loud - thr
	if source == Game.player and OutbreakAcoustics.instance:
		var last: float = _heard_cd.get(kind, -99.0)
		if Game.now() - last > 4.0:
			_heard_cd[kind] = Game.now()
			OutbreakAcoustics.instance.report_heard(kind, source)
	var gain := 0.12 + 0.2 * margin
	if kind == "gunshot":
		gain += 0.35
	elif kind == "voice":
		gain *= 0.65   # each hop carries less
	elif kind == "lift":
		gain = 0.8
	match state:
		S.DORMANT:
			agitation = minf(1.0, agitation + gain)
			_stim = perceived
			_stim_loud = loud
			_stim_kind = kind
			_wake()
		S.PURSUE:
			# Tunnel vision: it follows its target, and a sound only updates
			# where it thinks the player went once it has lost sight of them.
			if source == Game.player and _seen_t > 1.0:
				_last_seen = perceived
		S.BATTER:
			agitation = minf(1.0, agitation + gain * 0.8)
			if kind == "lift":
				_stim = perceived
				_enter(S.INVESTIGATE)
		_:
			agitation = minf(1.0, agitation + gain)
			_stim = perceived
			_stim_loud = loud
			_stim_kind = kind
			if state in [S.INVESTIGATE, S.SEARCH] and margin < 0.6 and kind != "lift":
				# Already looking: go to the newer place without stopping.
				_enter(S.INVESTIGATE)
			else:
				_enter(S.ORIENT)


# ------------------------------------------------------------------ the voice
func _say(name: String, db: float, force := false) -> void:
	if _voice.playing and not force:
		return
	var s: AudioStream = Sfx.stream(name)
	if s == null:
		return
	_voice.stream = s
	_voice_db = db
	_voice.pitch_scale = 1.0 + _rng.randf_range(-0.07, 0.07) + float(variant.get("pitch", 0.0))
	_apply_obstruction()
	_voice.play()


func _apply_obstruction() -> void:
	var o := Vector2(0.0, 20500.0)
	if OutbreakAcoustics.instance:
		o = OutbreakAcoustics.instance.obstruction(global_position)
	# Listening brings back much of what the walls take.
	o.x *= 1.0 - 0.45 * listen_boost
	o.y = lerpf(o.y, 20500.0, 0.5 * listen_boost)
	var boost := 5.0 * listen_boost
	_voice.volume_db = _voice_db + o.x + boost
	_voice.attenuation_filter_cutoff_hz = o.y
	_near.volume_db = _near_db + o.x + boost * 1.4
	_near.attenuation_filter_cutoff_hz = o.y


## The tell: a long wet inhale before it calls the others.
func _start_inhale() -> void:
	if _moan_cd > 0.0 or _inhale_t >= 0.0 or state == S.DEAD:
		return
	_inhale_t = 0.95
	_say("so_inhale", -2.0, true)


func _moan() -> void:
	_inhale_t = -1.0
	_moan_cd = _rng.randf_range(9.0, 14.0)
	_say("so_moan", 4.0, true)
	var tier := (2.25 + 0.65 * agitation) * float(Difficulty.cur().get("chain", 1.0))
	Game.emit_sound(global_position + Vector3.UP * 1.6, tier, "voice", self)


# ------------------------------------------------------------------ states
func _enter(s: int) -> void:
	if state == S.DEAD:
		return
	var was := state
	state = s
	_t = 0.0
	if was == S.LUNGE or was == S.GRAB:
		attackers.erase(self)
	if was == S.FEED and s != S.FEED:
		_near.stop()
	match s:
		S.ORIENT:
			_stop()
			_orient_len = _rng.randf_range(0.55, 0.9)
			_say("so_orient", -6.0)
			if agitation > 0.6 and _stim_kind in ["gunshot", "impact", "voice", "struggle", "thrown"]:
				_start_inhale()
		S.INVESTIGATE:
			_go(_stim, INVESTIGATE_SPEED + agitation * 1.1)
		S.SEARCH:
			_search_left = _rng.randf_range(8.0, 14.0) * (0.6 + agitation)
			_search_pick = 0.0
		S.PURSUE:
			if was != S.PURSUE and was != S.LUNGE and was != S.GRAB and was != S.STAGGER:
				Game.stats["so_pursuits"] = int(Game.stats.get("so_pursuits", 0)) + 1
				_start_inhale()
			agitation = 1.0
		S.LUNGE:
			_lunge_hit = false
			_stop()
			_say("so_attack", 0.0, true)
		S.STAGGER:
			_stop()
		S.RISE:
			_stop()
			_say("so_wake", -4.0, true)
		S.IDLE:
			_stop()
			pose = ""


func _wake() -> void:
	if state != S.DORMANT:
		return
	dormant = false
	_enter(S.RISE)


func _process_state(dt: float) -> void:
	var p: Player = Game.player
	match state:
		S.DORMANT:
			pass
		S.IDLE:
			_idle_wander(dt)
		S.FEED:
			pass
		S.RISE:
			if _t > 2.3 or (_t > 1.2 and body.rise_done()):
				pose = ""
				_enter(S.ORIENT)
		S.ORIENT:
			if _t > _orient_len:
				var margin := _stim_loud - _threshold()
				if margin > 0.25 or agitation > 0.3 or _stim_kind in ["lift", "script", "voice"]:
					_enter(S.INVESTIGATE)
				else:
					_back_to_rest()
		S.INVESTIGATE:
			if _arrived(1.2) or _t > 40.0:
				if not _try_batter():
					_enter(S.SEARCH)
		S.SEARCH:
			_search_left -= dt
			_search_pick -= dt
			if _search_pick <= 0.0:
				_search_pick = _rng.randf_range(2.5, 4.5)
				var off := Vector3(_rng.randf_range(-4.0, 4.0), 0.0, _rng.randf_range(-4.0, 4.0))
				_go(_snap(_stim + off), SHAMBLE + agitation * 0.5)
			if _search_left <= 0.0:
				_back_to_rest()
		S.PURSUE:
			if p == null or not p.alive:
				_enter(S.SEARCH)
				return
			var d := _flat(p.global_position).distance_to(_flat(global_position))
			if _seen_t < 0.4:
				_last_seen = p.global_position
				var limit := int(Difficulty.cur().get("attackers", 2))
				if d < LUNGE_REACH and (attackers.has(self) or attackers.size() < limit):
					if not attackers.has(self):
						attackers.append(self)
					_enter(S.LUNGE)
					return
				if d < 2.3 and not attackers.has(self):
					# No place free: it crowds, close, and waits its turn.
					_stop()
					_face_to(p.global_position)
				else:
					_go(p.global_position, PURSUE_SPEED * (1.0 + float(variant.get("speed", 0.0))) * (0.92 + 0.1 * agitation))
			else:
				_go(_last_seen, PURSUE_SPEED * 0.85)
				if _seen_t > 3.0 or (_arrived(1.0) and _seen_t > 1.0):
					_stim = _last_seen
					_enter(S.SEARCH)
		S.LUNGE:
			if p == null:
				_enter(S.SEARCH)
				return
			if _t < 0.5:
				_face_to(p.global_position)
			elif _t < 0.85:
				var dir := (_flat(p.global_position) - _flat(global_position)).normalized()
				velocity.x = dir.x * 4.6
				velocity.z = dir.z * 4.6
			if _t >= 0.82 and not _lunge_hit:
				_lunge_hit = true
				var to := _flat(p.global_position) - _flat(global_position)
				var fwd := -global_transform.basis.z
				if p.alive and to.length() < GRAB_REACH and fwd.dot(to.normalized()) > 0.4:
					if p.tools and p.tools.call("begin_grab", self):
						_enter(S.GRAB)
						Game.stats["so_grabs"] = int(Game.stats.get("so_grabs", 0)) + 1
						return
					# The player is already held by another: this one bites.
					_say("so_attack", 2.0, true)
					p.take_damage(16.0 * float(Difficulty.cur().get("grab_damage", 1.0)), global_position + Vector3.UP * 1.5)
			if _t > 1.5:
				attackers.erase(self)
				_enter(S.PURSUE)
		S.GRAB:
			if p == null or not p.alive:
				_enter(S.SEARCH)
				return
			_stop()
			# Hold the player at arm's length, in front.
			var to := _flat(p.global_position) - _flat(global_position)
			_face_to(p.global_position)
			if to.length() > 0.62:
				global_position += to.normalized() * minf(to.length() - 0.6, 2.0 * dt)
			_struggle_t -= dt
			if _struggle_t <= 0.0:
				_struggle_t = 0.8
				Game.emit_sound(global_position + Vector3.UP, 2.9, "struggle", p)
				_say("so_pursuit", 0.0)
			var window: float = 1.35 * float(Difficulty.cur().get("grab_window", 1.0))
			_grab_bite += dt
			if _grab_bite >= window:
				_grab_bite = window - 1.2
				_say("so_attack", 2.0, true)
				p.take_damage(24.0 * float(Difficulty.cur().get("grab_damage", 1.0)), global_position + Vector3.UP * 1.5)
		S.STAGGER:
			if _t > _stagger_len:
				if p and p.alive and _flat(p.global_position).distance_to(_flat(global_position)) < 6.0:
					_enter(S.PURSUE)
				else:
					_enter(S.SEARCH)
		S.BATTER:
			_stop()
			if _batter_door:
				_face_to(_batter_door.global_position + _batter_door.global_transform.basis.x * (_batter_door.width * 0.5))
			else:
				_face_to(_stim)
			# Calmer, slower blows; stirred up, a frantic rhythm.
			if "batter_rate" in body:
				body.set("batter_rate", lerpf(0.4, 1.4, agitation))
			if not body.has_signal("strike"):
				_strike_t -= dt
				if _strike_t <= 0.0:
					_on_strike()
			if agitation < 0.22 and _t > 4.0:
				_back_to_rest()


func _back_to_rest() -> void:
	# It stays where it is (it does not walk home) unless it has a post.
	if leash > 0.0:
		_stim = post
		_go(post, SHAMBLE)
		state = S.IDLE
		_t = 0.0
		return
	_enter(S.IDLE)


func _idle_wander(dt: float) -> void:
	if patrol_points.is_empty() or leash > 0.0:
		if leash > 0.0 and _moving and _arrived(0.8):
			_stop()
		return
	_wander_t -= dt
	if _moving and _arrived(0.8):
		_stop()
		_wander_t = _rng.randf_range(5.0, 14.0)
	if not _moving and _wander_t <= 0.0:
		_wander_i = (_wander_i + 1 + _rng.randi_range(0, 1)) % patrol_points.size()
		_go(patrol_points[_wander_i], SHAMBLE * _rng.randf_range(0.8, 1.1))


## At the end of a walk toward a sound it could not reach: a locked door, or
## something it cannot get past, between it and the sound. Stirred up, it
## batters it.
func _try_batter() -> bool:
	if agitation < 0.42:
		return false
	if _flat(global_position).distance_to(_flat(_stim)) < 2.4:
		return false
	var acoustics := OutbreakAcoustics.instance
	if acoustics == null:
		return false
	var best: Door = null
	var bd := 3.2
	for id in acoustics.level.doors:
		var d: Door = acoustics.level.doors[id]
		if not d.locked:
			continue
		var c: Vector3 = d.global_position + d.global_transform.basis.x * (d.width * 0.5)
		var dist := _flat(c).distance_to(_flat(global_position))
		if dist < bd:
			bd = dist
			best = d
	_batter_door = best
	_enter(S.BATTER)
	return true


## Its feet: a dragging, heavy step, heard close (and through the walls
## less, like everything else). Only near the player.
func _on_footstep(_side: int, intensity: float) -> void:
	if _lod > 0 or state == S.DEAD:
		return
	var at := global_position + Vector3.UP * 0.05
	var o := Vector2(0.0, 20500.0)
	if OutbreakAcoustics.instance:
		o = OutbreakAcoustics.instance.obstruction(at)
	var metal := global_position.y > 3.0 or Game.room_at(at + Vector3.UP * 0.5) == "dock"
	Sfx.play_3d("step_metal" if metal else "step_concrete", at, -20.0 + 9.0 * intensity + o.x, 0.12, 3.0, 0.82)


func _on_strike() -> void:
	if state != S.BATTER:
		return
	_strike_t = lerpf(2.7, 0.75, agitation) * _rng.randf_range(0.85, 1.15)
	var at: Vector3 = global_position + Vector3.UP * 1.2 - global_transform.basis.z * 0.5
	if _batter_door:
		at = _batter_door.global_position + _batter_door.global_transform.basis.x * (_batter_door.width * 0.5) + Vector3.UP * 1.2
	var o := Vector2(0.0, 20500.0)
	if OutbreakAcoustics.instance:
		o = OutbreakAcoustics.instance.obstruction(at)
	Sfx.play_3d("so_batter", at, -1.0 + agitation * 4.0 + o.x * 0.6, 0.08, 6.0)
	Game.emit_sound(at, 2.3 + agitation * 0.5, "door", self)
	if _rng.randf() < 0.3:
		_say("so_pursuit", -4.0)


# ------------------------------------------------------------------ senses
func _see(p: Player, dt: float) -> void:
	if state in [S.DORMANT, S.RISE, S.GRAB, S.STAGGER, S.LUNGE] or p == null or not p.alive:
		return
	var eye: Vector3 = body.head_point()
	var tgt := p.camera.global_position - Vector3(0, 0.2, 0)
	var to := tgt - eye
	var d := to.length()
	if d > 24.0:
		awareness = maxf(0.0, awareness - 0.3 * dt)
		_seen_t += dt
		return
	var fwd := -global_transform.basis.z
	var flat_to := Vector3(to.x, 0.0, to.z).normalized()
	var cone := fwd.dot(flat_to)
	var moving := Vector2(p.velocity.x, p.velocity.z).length() > 1.0
	var lit := Game.is_lit(p.global_position) or lit_at(p.global_position + Vector3.UP)
	var light_on := p.tools != null and bool(p.tools.get("light_on"))
	var beam := false
	if light_on:
		var cam_fwd := -p.camera.global_transform.basis.z
		beam = cam_fwd.dot((eye - p.camera.global_position).normalized()) > 0.94
	var reach := 4.2 if moving else 1.8
	if lit:
		reach = 13.0 if moving else 5.5
	if light_on:
		reach = maxf(reach, 8.5 if moving else 5.0)
	if beam:
		reach = maxf(reach, 17.0)   # it sees the light before it sees you
	if p.is_crouched():
		reach *= 0.72
	reach *= 1.0 + 0.35 * agitation
	if variant.get("visor", false):
		reach *= 0.3
	# Steam in the room: almost nothing is seen through it.
	if Game.room_obscured(Game.room_at(eye)) or Game.room_obscured(Game.room_at(tgt)):
		reach *= 0.25
	var in_cone := cone > 0.3 or d < 1.2
	if state == S.PURSUE:
		in_cone = cone > -0.2 or d < 2.5
	if in_cone and d < reach and _clear(eye, tgt, p):
		var rate := 0.7 if d > reach * 0.5 else 1.8
		if state in [S.INVESTIGATE, S.SEARCH, S.ORIENT, S.BATTER]:
			rate *= 1.6
		if state == S.FEED:
			rate *= 0.5
		awareness = minf(1.0, awareness + rate * dt)
		_seen_t = 0.0
		_last_seen = p.global_position
		if awareness >= 1.0 and state != S.PURSUE:
			_enter(S.PURSUE)
		elif awareness > 0.35 and state in [S.IDLE, S.FEED, S.SEARCH, S.INVESTIGATE]:
			_stim = p.global_position
			_stim_loud = 1.0
			_stim_kind = "sight"
			if state != S.INVESTIGATE:
				_enter(S.ORIENT)
	else:
		awareness = maxf(0.0, awareness - 0.25 * dt)
		_seen_t += dt


func _touch(p: Player) -> void:
	if p == null or not p.alive or state in [S.DEAD, S.GRAB, S.LUNGE]:
		return
	var d := _flat(p.global_position).distance_to(_flat(global_position))
	if p.tools and p.tools.get("busy_with") == self:
		return   # this is the one being taken down or checked
	if state == S.DORMANT:
		var reach := 0.45 if p.is_crouched() else 0.85
		if d < reach:
			agitation = 0.8
			_stim = p.global_position
			_stim_kind = "touch"
			_wake()
		return
	if d < 0.7 and state != S.PURSUE and state != S.RISE:
		awareness = 1.0
		_seen_t = 0.0
		_last_seen = p.global_position
		_enter(S.PURSUE)


func _clear(a: Vector3, b: Vector3, p: Player) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	q.exclude = [get_rid(), p.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ------------------------------------------------------------------ the knife and the gun
## Can the player take it down from where they stand? From behind and
## unaware, or a body on the floor (a knife-check).
func can_takedown(p: Player) -> bool:
	if state in [S.DEAD, S.LUNGE, S.GRAB, S.PURSUE, S.RISE]:
		return false
	var to := _flat(p.global_position) - _flat(global_position)
	if to.length() > 1.55:
		return false
	if state == S.DORMANT or state == S.STAGGER:
		return true
	var fwd := -global_transform.basis.z
	return fwd.dot(to.normalized()) < -0.2 and awareness < 0.7


## A takedown: silent, and it takes time. Tier 1 where it happens.
func takedown(p: Player) -> void:
	if state == S.DEAD:
		return
	killed_by = "takedown"
	Game.emit_sound(global_position + Vector3.UP, 1.0, "struggle", p)
	Game.stats["so_takedowns"] = int(Game.stats.get("so_takedowns", 0)) + 1
	_die(-(_flat(p.global_position) - _flat(global_position)).normalized(), "takedown_victim")


## A knife strike from in front: it finishes a staggered or sleeping one,
## and staggers any other.
func knife_hit(p: Player, dir: Vector3) -> bool:
	if state == S.DEAD:
		return false
	Sfx.play_3d("so_knife_stab", global_position + Vector3.UP * 1.3, -4.0, 0.08, 3.0)
	_blood(global_position + Vector3.UP * 1.3, dir)
	if state in [S.STAGGER, S.DORMANT] or health <= 50.0:
		killed_by = "knife"
		Game.emit_sound(global_position + Vector3.UP, 1.6, "struggle", p)
		_die(dir, "dead")
		return true
	health -= 50.0
	Game.emit_sound(global_position + Vector3.UP, 2.0, "struggle", p)
	body.impulse("torso", dir, 1.0)
	agitation = 1.0
	_stagger(dir, 1.0)
	return false


## Pushed away: it staggers, and lets go of a grab.
func shove(dir: Vector3) -> void:
	if state == S.DEAD:
		return
	if state == S.DORMANT:
		_wake()
		return
	agitation = maxf(agitation, 0.8)
	_stagger(dir, 1.05)
	_push = dir.normalized() * 3.2


## The player broke free of its grab.
func release(staggered: bool) -> void:
	if state != S.GRAB:
		return
	attackers.erase(self)
	if staggered:
		_stagger((_flat(global_position) - _flat(Game.player.global_position)).normalized(), 1.1)
	else:
		_enter(S.PURSUE)


func _stagger(dir: Vector3, seconds: float) -> void:
	_stagger_len = seconds
	body.impulse("torso", dir, 1.2)
	_enter(S.STAGGER)
	_push = Vector3(dir.x, 0.0, dir.z).normalized() * 1.6


func take_damage(amount: float, zone: String, pos: Vector3, dir: Vector3, _normal: Vector3, attacker: Node) -> Dictionary:
	if state == S.DEAD:
		return {"kill": false, "zone": zone}
	_blood(pos, dir)
	Sfx.play_3d("so_knife_stab", pos, -8.0, 0.1, 3.0)
	if zone == "head":
		killed_by = "shot"
		Game.stats.head_hits += 1
		_die(dir, "dead")
		return {"kill": true, "zone": zone, "weak": true}
	health -= amount * (0.65 if zone.begins_with("arm") or zone.begins_with("leg") else 1.0)
	body.impulse(zone, dir, 1.0)
	if health <= 0.0:
		killed_by = "shot"
		_die(dir, "dead")
		return {"kill": true, "zone": zone}
	agitation = 1.0
	if attacker:
		_last_seen = (attacker as Node3D).global_position
		_stim = _last_seen
	if state == S.DORMANT:
		dormant = false
	_stagger(dir, 0.5 if zone.begins_with("arm") else (1.1 if zone.begins_with("leg") else 0.75))
	return {"kill": false, "zone": zone}


func _die(dir: Vector3, mode: String) -> void:
	_inhale_t = -1.0
	attackers.erase(self)
	if state == S.GRAB and Game.player and Game.player.tools:
		Game.player.tools.call("end_grab", self)
	state = S.DEAD
	_t = 0.0
	_death_t = 0.0
	_stop()
	body.impulse("torso", dir, 1.4)
	_dead_mode = mode
	body.set_hitboxes_enabled(false)
	collision_layer = 0
	collision_mask = 1
	_near.stop()
	if mode != "takedown_victim":
		_say("so_death", -3.0, true)
	else:
		_voice.stop()
	Game.stats.kills += 1
	if OutbreakAcoustics.instance:
		OutbreakAcoustics.instance.unregister(self)


var _dead_mode := "dead"
var _orient_len := 0.7


static var _blood_mat: StandardMaterial3D


func _blood(pos: Vector3, dir: Vector3) -> void:
	var cp := CPUParticles3D.new()
	cp.one_shot = true
	cp.emitting = false
	cp.amount = 18
	cp.lifetime = 0.55
	cp.explosiveness = 0.95
	cp.direction = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	cp.spread = 28.0
	cp.initial_velocity_min = 1.2
	cp.initial_velocity_max = 3.4
	cp.gravity = Vector3(0, -9.8, 0)
	cp.scale_amount_min = 0.5
	cp.scale_amount_max = 1.2
	var m := QuadMesh.new()
	m.size = Vector2(0.018, 0.018)
	if _blood_mat == null:
		_blood_mat = StandardMaterial3D.new()
		_blood_mat.albedo_color = Color(0.13, 0.015, 0.01)
		_blood_mat.roughness = 0.35
		_blood_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.material = _blood_mat
	cp.mesh = m
	get_tree().current_scene.add_child(cp)
	cp.global_position = pos
	cp.emitting = true
	get_tree().create_timer(1.5, false).timeout.connect(cp.queue_free)


# ------------------------------------------------------------------ movement
func _go(to: Vector3, speed: float) -> void:
	if not _moving or _goal.distance_squared_to(to) > 0.25:
		agent.target_position = to
		_goal = to
	_moving = true
	_speed = speed


func _stop() -> void:
	_moving = false
	_speed = 0.0


func _arrived(r: float) -> bool:
	if not _moving:
		return true
	return agent.is_navigation_finished() or _flat(global_position).distance_to(_flat(_goal)) < r


func _snap(p: Vector3) -> Vector3:
	var map := get_world_3d().navigation_map
	return NavigationServer3D.map_get_closest_point(map, p)


func _face_to(p: Vector3) -> void:
	var d := p - global_position
	d.y = 0.0
	if d.length() > 0.05:
		_face_want = d.normalized()


var _face_want := Vector3.ZERO


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _steer(dt: float) -> void:
	var desired := Vector3.ZERO
	if _moving and not agent.is_navigation_finished():
		var nxt := agent.get_next_path_position()
		var to := nxt - global_position
		to.y = 0.0
		if to.length() > 0.05:
			desired = to.normalized() * _speed
		if state in [S.INVESTIGATE, S.PURSUE, S.SEARCH] and agitation > 0.25:
			_open_doors()
	# Keep apart from the others (every 3rd tick).
	_sep_n -= 1
	if _sep_n <= 0:
		_sep_n = 3
		_sep = Vector3.ZERO
		for o in get_tree().get_nodes_in_group("infected"):
			if o == self or (o as Infected).state == S.DEAD:
				continue
			var off: Vector3 = global_position - (o as Node3D).global_position
			off.y = 0.0
			var l := off.length()
			if l < 1.1 and l > 0.01:
				_sep += off / l * (1.1 - l) * 1.6
	if state != S.LUNGE:
		desired += _sep
		var hv := Vector3(velocity.x, 0, velocity.z)
		hv = hv.move_toward(desired + _push, (7.0 if state == S.PURSUE else 4.0) * dt)
		velocity.x = hv.x
		velocity.z = hv.z
	_push = _push.move_toward(Vector3.ZERO, 6.0 * dt)
	# Facing: toward what it attends to, else toward its motion.
	var want := _face
	if _face_want != Vector3.ZERO:
		want = _face_want
	elif state == S.ORIENT:
		var d := _stim - global_position
		d.y = 0.0
		if d.length() > 0.1:
			want = d.normalized()
	else:
		var hv2 := Vector3(velocity.x, 0, velocity.z)
		if hv2.length() > 0.25:
			want = hv2.normalized()
	_face_want = Vector3.ZERO
	var rate := 7.0 if state in [S.ORIENT, S.PURSUE, S.LUNGE] else 2.2
	_face = _turn(_face, want, 1.0 - exp(-rate * dt))
	if _face.length() > 0.01:
		look_at(global_position + _face, Vector3.UP)
	# Stuck: a small side-step.
	if _moving and desired.length() > 0.4:
		_stuck_t += dt
		if _stuck_t > 0.8:
			if global_position.distance_to(_last_pos) < desired.length() * 0.15:
				var side := desired.normalized().cross(Vector3.UP) * (1.0 if _rng.randf() < 0.5 else -1.0)
				_push += side * 1.2
			_stuck_t = 0.0
			_last_pos = global_position
	else:
		_stuck_t = 0.0
		_last_pos = global_position


static func _turn(a: Vector3, b: Vector3, t: float) -> Vector3:
	if a.length() < 0.01:
		return b
	var ang := a.signed_angle_to(b, Vector3.UP)
	return a.rotated(Vector3.UP, ang * clampf(t, 0.0, 1.0)).normalized()


func _open_doors() -> void:
	if _door_cd > 0.0:
		return
	var acoustics := OutbreakAcoustics.instance
	if acoustics == null:
		return
	var path := agent.get_current_navigation_path()
	var i0 := agent.get_current_navigation_path_index()
	for id in acoustics.level.doors:
		var d: Door = acoustics.level.doors[id]
		if d.locked or d.is_open():
			continue
		var c: Vector3 = d.global_position + d.global_transform.basis.x * (d.width * 0.5)
		if _flat(c).distance_to(_flat(global_position)) > 2.2:
			continue
		var n: Vector3 = d.global_transform.basis.z
		var prev := global_position
		for k in range(i0, mini(i0 + 6, path.size())):
			var sa := (prev - c).dot(n)
			var sb := (path[k] - c).dot(n)
			if sa * sb < 0.0:
				var cross := prev.lerp(path[k], sa / (sa - sb))
				if _flat(cross).distance_to(_flat(c)) < 1.0:
					d.bot_open(self)
					Game.emit_sound(c + Vector3.UP, 1.8, "door", self)
					_door_cd = 1.5
					return
			prev = path[k]


# ------------------------------------------------------------------ every tick
func _physics_process(dt: float) -> void:
	var p: Player = Game.player
	if state == S.DEAD:
		_death_t += dt
		if not is_on_floor():
			velocity.y -= 12.0 * dt
		velocity.x = move_toward(velocity.x, 0.0, 6.0 * dt)
		velocity.z = move_toward(velocity.z, 0.0, 6.0 * dt)
		move_and_slide()
		body.drive(dt, Vector3.ZERO, _dead_mode)
		if _death_t > 0.7 and _death_t - dt <= 0.7 and _dead_mode != "takedown_victim":
			Sfx.play_3d("so_bodyfall", global_position + Vector3.UP * 0.3, -6.0, 0.08, 4.0)
		if _death_t > 4.0:
			set_physics_process(false)
		return
	if not Game.is_active() and state != S.DORMANT:
		body.drive(dt, Vector3.ZERO, _mode())
		return
	_t += dt
	_grace -= dt
	_moan_cd -= dt
	_door_cd -= dt
	# Distance-based level of detail: far and unseen thinks less often.
	var dp := 99.0 if p == null else global_position.distance_to(p.global_position)
	var want_lod := 0 if dp < 14.0 else (1 if dp < 30.0 else 2)
	if state in [S.PURSUE, S.LUNGE, S.GRAB, S.BATTER]:
		want_lod = mini(want_lod, 1)
	if want_lod != _lod:
		_lod = want_lod
		body.set_lod(_lod)
	# Calming down: faster when nothing is going on.
	var calm := CALM_RATE * float(Difficulty.cur().get("calm", 1.0))
	if state in [S.IDLE, S.FEED, S.BATTER]:
		calm *= 1.5
	if state != S.PURSUE:
		agitation = maxf(0.0, agitation - calm * dt)
	# The tell, then the call.
	if _inhale_t >= 0.0:
		_inhale_t -= dt
		if _inhale_t < 0.0:
			_moan()
	if state == S.DORMANT:
		_sense_t -= dt
		if _sense_t <= 0.0:
			_sense_t = 0.2
			_touch(p)
			_sleeper_breath()
		body.drive(dt, Vector3.ZERO, _mode())
		return
	_sense_t -= dt
	if _sense_t <= 0.0:
		var step := 0.1 if _lod == 0 else (0.2 if _lod == 1 else 0.4)
		_sense_t = step
		_see(p, step)
		_touch(p)
		_ambient_voice(step)
	_process_state(dt)
	_steer(dt)
	if not is_on_floor():
		velocity.y -= 12.0 * dt
	else:
		velocity.y = -0.5
	move_and_slide()
	body.drive(dt, velocity, _mode())
	_obst_t -= dt
	if _obst_t <= 0.0:
		_obst_t = 0.2
		if _voice.playing or _near.playing:
			_apply_obstruction()


func _mode() -> String:
	var moving := Vector2(velocity.x, velocity.z).length() > 0.25
	match state:
		S.DORMANT:
			return "dormant_sit" if pose == "sit" else "dormant_lie"
		S.IDLE:
			return "shamble" if moving else "idle"
		S.FEED:
			return "feed"
		S.ORIENT:
			return "orient"
		S.INVESTIGATE:
			return "investigate" if moving else "idle"
		S.SEARCH:
			return "search"
		S.PURSUE:
			return "pursue" if moving else "idle"
		S.LUNGE:
			return "lunge"
		S.GRAB:
			return "grab"
		S.STAGGER:
			return "stagger"
		S.BATTER:
			return "batter"
		S.RISE:
			return "rise"
	return _dead_mode


## Sparse sounds of the living: groans now and then (more when stirred up),
## a snarl in pursuit. Silence between them matters as much.
func _ambient_voice(step: float) -> void:
	_vocal_t -= step
	if _vocal_t > 0.0:
		return
	match state:
		S.PURSUE:
			_say("so_pursuit", 0.0)
			_vocal_t = _rng.randf_range(1.4, 3.2)
		S.INVESTIGATE, S.SEARCH:
			_say("so_groan", -6.0)
			_vocal_t = _rng.randf_range(6.0, 13.0) * (1.2 - agitation * 0.5)
		S.IDLE, S.BATTER:
			if _rng.randf() < 0.55:
				_say("so_groan", -9.0)
			_vocal_t = _rng.randf_range(10.0, 26.0)
		_:
			_vocal_t = _rng.randf_range(8.0, 18.0)
	_sleeper_breath()


## Close by, and only if the player is quiet enough to hear it: the breath
## of the living. It is what gives a Sleeper away.
func _sleeper_breath() -> void:
	if state == S.FEED:
		return
	_breath_t -= 0.2
	if _breath_t > 0.0 or _near.playing:
		return
	_breath_t = _rng.randf_range(2.6, 5.5)
	var s: AudioStream = Sfx.stream("so_breath_idle")
	if s == null:
		return
	_near.stream = s
	_near_db = -10.0 if state == S.DORMANT else -6.0
	_near.pitch_scale = 1.0 + _rng.randf_range(-0.05, 0.05)
	_apply_obstruction()
	_near.play()


## A new body: the real one, or the stand-in.
static func make_body() -> Node3D:
	if ResourceLoader.exists(BODY_SCRIPT):
		var sc: Script = load(BODY_SCRIPT)
		if sc and sc.can_instantiate():
			return sc.new()
	return StandIn.new()


static var _body_script: Script = null
static var _body_checked := false


static func set_flashlight(pos: Vector3, dir: Vector3, on: bool) -> void:
	if not _body_checked:
		_body_checked = true
		if ResourceLoader.exists(BODY_SCRIPT):
			_body_script = load(BODY_SCRIPT)
	if _body_script and _body_script.can_instantiate():
		_body_script.call("set_flashlight", pos, dir, on)


## A capsule with the body's interface, for when the body is missing.
class StandIn extends Node3D:
	signal strike
	signal lunge_hit
	var hitboxes: Array[Area3D] = []
	var batter_rate := 1.0
	var _mesh: MeshInstance3D
	var _mode := ""
	var _t := 0.0
	var _rise := 0.0

	func setup(_v: Dictionary, _seed: int) -> void:
		_mesh = MeshInstance3D.new()
		var c := CapsuleMesh.new()
		c.radius = 0.26
		c.height = 1.72
		_mesh.mesh = c
		_mesh.position.y = 0.86
		add_child(_mesh)

	func make_hitboxes(owner_unit: Object) -> void:
		for z in [["head", Vector3(0, 1.62, 0), Vector3(0.24, 0.26, 0.24)], ["torso", Vector3(0, 1.15, 0), Vector3(0.45, 0.6, 0.3)], ["leg_l", Vector3(0.12, 0.45, 0), Vector3(0.16, 0.9, 0.18)], ["leg_r", Vector3(-0.12, 0.45, 0), Vector3(0.16, 0.9, 0.18)]]:
			var a := Area3D.new()
			a.collision_layer = 1 << 3
			a.collision_mask = 0
			a.monitoring = false
			a.monitorable = true
			a.set_meta("bot", owner_unit)
			a.set_meta("zone", z[0])
			var cs := CollisionShape3D.new()
			var b := BoxShape3D.new()
			b.size = z[2]
			cs.shape = b
			a.add_child(cs)
			a.position = z[1]
			add_child(a)
			hitboxes.append(a)

	func set_hitboxes_enabled(on: bool) -> void:
		for a in hitboxes:
			a.collision_layer = (1 << 3) if on else 0

	func drive(dt: float, _vel: Vector3, mode: String) -> void:
		if mode != _mode:
			_mode = mode
			_t = 0.0
		_t += dt
		var lying := mode in ["dormant_lie", "corpse_lie", "dead", "takedown_victim"]
		_mesh.rotation.x = -PI / 2.0 if lying else 0.0
		_mesh.position.y = 0.3 if lying else 0.86
		if mode == "rise":
			_rise = minf(1.0, _rise + dt / 2.0)
		if mode == "batter" and fmod(_t, 1.3 / maxf(batter_rate, 0.2)) < dt:
			strike.emit()

	func look_at_point(_p: Vector3, _w: float) -> void:
		pass

	func impulse(_zone: String, _dir: Vector3, _s: float) -> void:
		pass

	func head_point() -> Vector3:
		return global_position + Vector3.UP * (0.35 if _mesh.rotation.x != 0.0 else 1.62)

	func chest_point() -> Vector3:
		return global_position + Vector3.UP * 1.2

	func set_lod(_l: int) -> void:
		pass

	func rise_done() -> bool:
		return _rise >= 1.0
