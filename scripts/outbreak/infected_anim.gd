extends RefCounted
## Moves the infected's joints: gait, reaching arms, blows, flinches, lying
## down, getting up, falling. All procedural; the model has no animation clips.
##
## The joints are plain nodes, because hit areas hang on them; the model is one skin
## on a skeleton, and every tick the bones are set from the joints. The model was made
## with its arms ARM_OUT from its sides; the joints have them hanging at zero.
##
## Joint angles are in Godot's axes with the model facing -Z: +x raises a limb
## forward, -x bends a knee and leans the torso forward, z tilts to the side.

const JOINTS := ["pelvis", "torso", "head", "shoulder_L", "shoulder_R", "elbow_L", "elbow_R", "hip_L", "hip_R", "knee_L", "knee_R", "ankle_L", "ankle_R"]
const PARENT := {"torso": "pelvis", "head": "torso", "shoulder_L": "torso", "shoulder_R": "torso", "elbow_L": "shoulder_L", "elbow_R": "shoulder_R",
	"hip_L": "pelvis", "hip_R": "pelvis", "knee_L": "hip_L", "knee_R": "hip_R", "ankle_L": "knee_L", "ankle_R": "knee_R"}
const ARM_OUT := deg_to_rad(40.0)      # as in tools/outbreak/sculpt.py

var _body: Node3D
var _model: Node3D
var _j := {}
var _cur := {}            # joint -> angles shown now
var _pelvis_y := 0.95
var _phase := 0.0
var _t := 0.0
var _down := 0.0          # 0 standing .. 1 on the floor
var _down_to := 0.0
var _down_speed := 1.0
var _down_v := 0.0
var _side := 1.0          # which way it lies: 1 on its back, -1 on its face
var _dead := false
var _jolt := Vector3.ZERO
var _chase := 0.0
var _limp := 0.7          # reach of the bad leg, as a share of the good one's
var _limp_left := false
var _tilt := 0.0
var _arm := [0.0, 0.0]    # how each arm is carried
var _splay := 0.0
var _skel: Skeleton3D
var _bone := {}           # joint -> bone index
var _hang := {}           # joint -> from the bind pose to arms hanging; identity but for the arms
var _rest := {}           # joint -> its bone's own rotation in the bind pose (the exporter's axes)
var _jaw := -1
var _jaw_rest := Quaternion.IDENTITY
var _jaw_open := 0.1


## The joint nodes, laid out from the skeleton's rest pose.
func build_joints(model: Node3D, skel: Skeleton3D) -> Dictionary:
	_skel = skel
	_jaw = skel.find_bone("jaw")
	for n in JOINTS:
		var side := 0.0
		if n.begins_with("shoulder") or n.begins_with("elbow"):
			side = 1.0 if n.ends_with("L") else -1.0
		_hang[n] = Quaternion(Vector3.BACK, ARM_OUT * side)
		_bone[n] = skel.find_bone(n)
		var node := Node3D.new()
		node.name = n
		var bind := skel.get_bone_global_rest(_bone[n])
		_rest[n] = bind.basis.get_rotation_quaternion()
		var at := bind.origin
		if PARENT.has(n):
			var up: String = PARENT[n]
			(_j[up] as Node3D).add_child(node)
			at = (_hang[up] as Quaternion) * (at - skel.get_bone_global_rest(_bone[up]).origin)
		else:
			model.add_child(node)
		node.position = at
		_j[n] = node
	_jaw_rest = skel.get_bone_global_rest(_jaw).basis.get_rotation_quaternion()
	return _j


## From a joint's own space to the bind pose of the skin.
func bind_of(joint: String) -> Transform3D:
	return Transform3D(Basis((_hang[joint] as Quaternion).inverse()), _skel.get_bone_global_rest(_bone[joint]).origin)


func _pose_bones() -> void:
	for n in JOINTS:
		var q: Quaternion = (_j[n] as Node3D).quaternion * (_hang[n] as Quaternion) * (_rest[n] as Quaternion)
		if PARENT.has(n):
			q = ((_hang[PARENT[n]] as Quaternion) * (_rest[PARENT[n]] as Quaternion)).inverse() * q
		_skel.set_bone_pose_rotation(_bone[n], q)
	_skel.set_bone_pose_position(_bone.pelvis, (_j.pelvis as Node3D).position)
	_skel.set_bone_pose_rotation(_jaw, (_rest.head as Quaternion).inverse() * Quaternion(Vector3.RIGHT, -_jaw_open) * _jaw_rest)


func setup(body: Node3D, model: Node3D) -> void:
	_body = body
	_model = model
	for n in JOINTS:
		_cur[n] = Vector3.ZERO
	_pelvis_y = (_j.pelvis as Node3D).position.y
	_phase = randf() * TAU
	_t = randf() * 20.0
	_limp = randf_range(0.45, 0.95)
	_limp_left = randf() < 0.5
	_tilt = randf_range(-0.28, 0.28)
	_arm = [randf_range(-0.15, 0.35), randf_range(-0.15, 0.35)]
	_side = 1.0 if randf() < 0.6 else -1.0
	_splay = randf_range(0.25, 0.8)


func lie_down(now: bool) -> void:
	if now:
		_down = 1.0
		_down_to = 1.0
	else:
		_down_to = 0.0
		_down_speed = 1.0 / 1.6


## `dir`: the way it was struck, in its own space.
func fall(dir: Vector3, gently: bool) -> void:
	_dead = true
	if _down < 0.5:
		_side = 1.0 if dir.z > 0.0 else -1.0     # struck from the front it goes over backward
	_down_to = 1.0
	_down_v = 0.0 if gently else 0.9
	_splay = randf_range(0.3, 1.0)


func jolt(dir: Vector3, strength: float) -> void:
	_jolt = Vector3(dir.z, 0.0, -dir.x) * clampf(strength, 0.3, 1.6) * 0.45


func update(dt: float, speed: float, chasing: bool, attack_t: float, stun: float) -> void:
	_t += dt
	_chase = move_toward(_chase, 1.0 if chasing and not _dead else 0.0, dt * 2.5)
	_jolt = _jolt.lerp(Vector3.ZERO, 1.0 - exp(-6.0 * dt))
	if _dead and _down < 1.0:
		_down_v += 5.5 * dt                       # falls, does not float
		_down = minf(1.0, _down + _down_v * dt)
	else:
		_down = move_toward(_down, _down_to, _down_speed * dt)
	var up := 1.0 - _down
	# Gait: a step is as long as the pace asks for; the bad leg takes a shorter one.
	var moving := clampf(speed / 0.5, 0.0, 1.0) * up
	var step := lerpf(0.42, 0.78, clampf(speed / 3.5, 0.0, 1.0))
	var before := _phase
	_phase += speed / (2.0 * step) * TAU * dt
	if moving > 0.3 and int(before / PI) != int(_phase / PI):
		_body.on_step(posmod(int(_phase / PI), 2) == 0, _limp_left)
	var amp := clampf(0.2 + speed * 0.13, 0.0, 0.62) * moving
	var good := sin(_phase) * amp
	var bad := -sin(_phase) * amp * _limp
	var good_knee := -maxf(0.0, cos(_phase)) * amp * 1.5 - 0.08
	var bad_knee := -maxf(0.0, -cos(_phase)) * amp * 1.0 - 0.14
	var hip := {"L": bad if _limp_left else good, "R": good if _limp_left else bad}
	var knee := {"L": bad_knee if _limp_left else good_knee, "R": good_knee if _limp_left else bad_knee}
	var sway := sin(_phase) * 0.07 * moving + sin(_t * 0.9) * 0.025
	var breath := sin(_t * 1.7) * 0.02
	# The blow: arms up and back, then down through the target.
	var raise := 0.0
	var lunge := 0.0
	if attack_t >= 0.0:
		raise = smoothstep(0.0, 0.4, attack_t) * (1.0 - smoothstep(0.5, 0.64, attack_t))
		lunge = smoothstep(0.48, 0.62, attack_t) * (1.0 - smoothstep(0.75, 1.1, attack_t))
	var reel := clampf(stun * 1.6, 0.0, 1.0)
	var to := {}
	to.pelvis = Vector3(-0.05 * _chase, sway * 0.5, -sway * 0.4)
	to.torso = Vector3(-0.12 - 0.2 * _chase - 0.3 * lunge + 0.18 * raise + 0.35 * reel + breath, -sway * 0.8, sway + _tilt * 0.3)
	to.head = Vector3(0.05 + 0.22 * _chase + 0.2 * lunge - 0.2 * reel, sin(_t * 0.53) * 0.25 * (1.0 - _chase), _tilt + sin(_t * 0.7) * 0.06)
	for i in 2:
		var s := "L" if i == 0 else "R"
		var out := -1.0 if i == 0 else 1.0
		var swing: float = -float(hip[s]) * 0.7 * (1.0 - _chase)
		var reach: float = lerpf(0.12 + _arm[i] * 0.5 + swing, 1.12 + 0.14 * sin(_t * 2.3 + i * 1.7) + _arm[i] * 0.4, _chase)
		to["shoulder_" + s] = Vector3(reach + 1.0 * raise - 0.35 * lunge - 0.6 * reel, 0.0, out * (0.08 + 0.2 * raise + 0.35 * reel))
		to["elbow_" + s] = Vector3(0.22 + _arm[i] * 0.6 + 0.2 * _chase + 0.5 * raise - 0.2 * lunge, 0.0, 0.0)
		to["hip_" + s] = Vector3(hip[s] + 0.05 * _chase, 0.0, out * 0.02)
		to["knee_" + s] = Vector3(knee[s], 0.0, 0.0)
		to["ankle_" + s] = Vector3(-(float(hip[s]) + float(knee[s])) * 0.55, 0.0, 0.0)
	if _down > 0.0:
		_lying(to)
	var k := 1.0 - exp(-14.0 * dt)
	for n in JOINTS:
		var want: Vector3 = to[n]
		if n == "torso" or n == "head":
			want += _jolt
		_cur[n] = (_cur[n] as Vector3).lerp(want, k)
		var node: Node3D = _j[n]
		if node:
			node.rotation = _cur[n]
	var pel: Node3D = _j.pelvis
	pel.position.y = _pelvis_y - (0.02 + 0.05 * amp + absf(sin(_phase)) * 0.03 * moving + 0.03 * _chase) * up
	# On the floor: the whole body turns about its feet, and the knees give on the way.
	var e := _down * _down * (3.0 - 2.0 * _down)
	_model.rotation.x = e * PI * 0.5 * _side
	_model.position.y = 0.13 * e
	_model.position.z = -0.9 * e * _side       # it ends up over the place where it stood
	pel.position.y -= sin(_down * PI) * 0.28
	# The jaw hangs; it works while it hunts, and opens wide for the blow.
	var jaw := 0.10 + 0.04 * sin(_t * 1.1)
	if _dead:
		jaw = 0.30
	else:
		jaw += _chase * (0.10 + 0.09 * absf(sin(_t * 5.3)) * absf(sin(_t * 1.9))) + 0.34 * raise + 0.10 * lunge + 0.25 * reel
	_jaw_open = lerpf(_jaw_open, jaw, k)
	_pose_bones()


func _lying(to: Dictionary) -> void:
	var d := _down
	var fold := sin(d * PI)                    # knees and waist give on the way down or up
	var limp := {
		"pelvis": Vector3.ZERO,
		"torso": Vector3(-0.35 * fold, 0.0, _tilt * 0.4),
		"head": Vector3(-0.25 * _side * d, _tilt * 2.2, _tilt),
		"shoulder_L": Vector3(0.1, 0.0, -_splay),
		"shoulder_R": Vector3(0.1, 0.0, _splay * 0.6),
		"elbow_L": Vector3(0.15, 0.0, 0.0),
		"elbow_R": Vector3(0.5 if _side < 0.0 else 0.1, 0.0, 0.0),
		"hip_L": Vector3(0.7 * fold, 0.0, -0.12),
		"hip_R": Vector3(0.5 * fold + (0.25 if _side > 0.0 else 0.0) * d, 0.0, 0.16),
		"knee_L": Vector3(-1.2 * fold, 0.0, 0.0),
		"knee_R": Vector3(-1.0 * fold - 0.45 * d, 0.0, 0.0),
		"ankle_L": Vector3(-0.5 * d, 0.0, -0.2),
		"ankle_R": Vector3(-0.4 * d, 0.0, 0.3),
	}
	var w := smoothstep(0.0, 0.45, d)
	for n in JOINTS:
		to[n] = (to[n] as Vector3).lerp(limp[n], w)
