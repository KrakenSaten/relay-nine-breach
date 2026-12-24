extends Node3D
## An arms locker: a steel case behind 30 mm of glass, with a keypad. What is in
## it can be seen from the start; the code hangs somewhere else in the level.
##
## The keys are pressed one by one, by hand, in the room, while everything goes on.
## Three wrong codes set off its buzzer, which the room hears.
##
## The model is tools/outbreak/build_locker.py. The steel that stops bullets and
## bodies is in the room's scene; the door, the keys and the goods are made here.

signal opened
signal taken(what: String)

const GLASS := preload("res://scenes/levels/surface_station/materials/locker_glass.tres")
const GLASS_EDGE := preload("res://scenes/levels/surface_station/materials/locker_glass_edge.tres")
const CRACK := preload("res://assets/decals/glass_hit_1.png")
const Part := preload("res://scripts/outbreak/locker_part.gd")
const HAND := 1 << 4               # the interaction layer
const SOLID := 1
const TRIES := 3
const LOCK_TIME := 15.0
const MAX_CRACKS := 12
## The two lockers there are. "goods": what can be taken (a node goods_<what> of the
## case, or the gun itself), with the middle and size of what the hand finds;
## "feeds": what is of no use before the gun is taken.
const KINDS := {
	"light": {
		"title": "ARMS LOCKER", "case": "res://assets/models/arms_locker.glb",
		"gun": "shotgun", "model": "res://assets/models/shotgun.glb",
		"feeds": "shells", "feeds_wait": "12-GAUGE SHELLS - TAKE THE SHOTGUN FIRST",
		"door": 0.94, "middle": -0.15,
		"goods": {
			"shotgun": [Vector3(-0.15, 1.46, -0.03), Vector3(0.86, 0.26, 0.2)],
			"shells": [Vector3(-0.3, 0.2, -0.02), Vector3(0.52, 0.2, 0.24)],
			"rounds": [Vector3(-0.29, 0.62, -0.02), Vector3(0.58, 0.18, 0.24)],
			"medkit": [Vector3(0.18, 0.64, -0.005), Vector3(0.26, 0.2, 0.2)],
		},
	},
	"heavy": {
		"title": "HEAVY WEAPONS", "case": "res://assets/models/arms_locker_heavy.glb",
		"gun": "support_gun", "model": "res://assets/models/support_gun.glb",
		"feeds": "belts", "feeds_wait": "BELTED 7.62 MM - TAKE THE SUPPORT GUN FIRST",
		"door": 1.08, "middle": -0.225,
		"goods": {
			"support_gun": [Vector3(-0.23, 1.40, -0.01), Vector3(1.0, 0.36, 0.26)],
			"belts": [Vector3(-0.38, 0.24, -0.02), Vector3(0.72, 0.28, 0.24)],
			"rounds": [Vector3(-0.49, 0.62, -0.02), Vector3(0.54, 0.18, 0.24)],
			"medkit": [Vector3(0.18, 0.64, -0.005), Vector3(0.26, 0.2, 0.2)],
		},
	},
}
const LABELS := {
	"shotgun": "[F] TAKE THE HK-12 SHOTGUN", "shells": "[F] TAKE THE SHELLS",
	"support_gun": "[F] TAKE THE RN-60 SUPPORT GUN", "belts": "[F] TAKE THE BELTS",
	"rounds": "[F] TAKE THE ROUNDS", "medkit": "[F] USE THE FIRST-AID CASE",
}

@export_enum("light", "heavy") var kind := "light"
@export var shells := 14
@export var belts := 100
@export var rounds := 18
@export var rifle_rounds := 60
@export var heals := 60.0
## How far the door turns (degrees): less where something stands beside it.
@export var swing := 108.0

var code := ""
## The player has read the note: the prompt then says the code.
var known := false
var open := false
var gone: Array = []

var _typed := ""
var _wrong := 0
var _locked_t := 0.0
var _shown := -1
var _parts := {}                   # what -> [model node, body]
var _door: Node3D                  # turns; carries the door, the glass and its marks
var _door_body                     # LockerPart
var _screen: Label3D
var _lamp: MeshInstance3D
var _cracks: Array[Node3D] = []


func _ready() -> void:
	if code == "":
		code = "%04d" % randi_range(1000, 9999)
	var k: Dictionary = KINDS[kind]
	var m := (load(k.case) as PackedScene).instantiate()
	add_child(m)
	MatLib.remap_scene(m)
	_make_door(m)
	_make_keys(m)
	var gun := (load(k.model) as PackedScene).instantiate() as Node3D
	MatLib.remap_scene(gun)
	m.find_child("sock_long_gun", true, false).add_child(gun)
	var loose := gun.find_child("shell_load", true, false) as Node3D
	if loose:
		loose.visible = false
	for what in k.goods:
		var node: Node3D = gun if what == k.gun else m.find_child("goods_" + what, true, false)
		_parts[what] = [node, Part.make(self, k.goods[what][0], k.goods[what][1], HAND, _label.bind(what), _take.bind(what))]
	_glow(Vector3(k.middle, 1.78, 0.1), 1.1, 2.4)
	_glow(Vector3(k.middle, 0.78, 0.13), 0.7, 1.3)      # the ammunition shelves, below the first
	_glow(Vector3(0.506, 1.5, 0.46), 0.3, 0.6)       # the keypad
	_show()


## What it says on the case.
func title() -> String:
	return KINDS[kind].title


## The strips in the corners of the case.
func _glow(at: Vector3, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(0.82, 0.92, 1.0)
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.2
	l.position = at
	add_child(l)


func _make_door(m: Node) -> void:
	_door = Node3D.new()
	add_child(_door)
	for n in ["door", "glass", "glass_edge", "glass_mark"]:
		var part := m.find_child(n, true, false) as Node3D
		if n == "door":
			_door.transform = Transform3D(Basis.IDENTITY, part.position)
		part.get_parent().remove_child(part)
		part.owner = null
		_door.add_child(part)
		part.transform = Transform3D.IDENTITY
		if n.begins_with("glass") and n != "glass_mark":
			(part as MeshInstance3D).material_override = GLASS if n == "glass" else GLASS_EDGE
			(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_door_body = Part.make(_door, Vector3(_width() * 0.5, 1.045, 0.0), Vector3(_width(), 1.77, 0.045), SOLID, _door_says, func(_p): _refuse())
	_door_body.struck = _struck


func _width() -> float:
	return KINDS[kind].door


func _make_keys(m: Node) -> void:
	for k in ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "clear", "enter"]:
		var key := m.find_child("key_" + k, true, false) as Node3D
		var at := key.position + Vector3(0, 0, 0.012)
		Part.make(self, at, Vector3(0.062, 0.092, 0.03), HAND, _key_says.bind(k), func(_p): _press(k, key))
	_lamp = m.find_child("lamp", true, false) as MeshInstance3D
	_screen = Label3D.new()
	_screen.font_size = 64
	_screen.pixel_size = 0.0009
	_screen.outline_size = 0
	_screen.modulate = Color(0.45, 1.0, 0.8)
	_screen.position = Vector3(0.506, 1.570, 0.2265)
	add_child(_screen)


# ------------------------------------------------------------------ the keypad
func _key_says(k: String) -> String:
	if open:
		return ""
	if _locked_t > 0.0:
		return "KEYPAD LOCKED"
	var hint := "   (CODE %s)" % code if known else "   (CODE NEEDED)"
	return "[F] %s%s" % [{"clear": "CLEAR", "enter": "OK"}.get(k, "PRESS " + k), hint]


func _door_says() -> String:
	if open:
		return ""
	return title() + (" - ENTER %s ON THE KEYPAD" % code if known else " - FOUR-DIGIT CODE NEEDED")


func _refuse() -> void:
	if not open:
		Sfx.play_3d("door_locked", _door_body.global_position, -8.0, 0.05, 3.0)


func _press(k: String, key: Node3D) -> void:
	if open or _locked_t > 0.0:
		return
	var rest: Vector3 = key.get_meta("rest", key.position)
	key.set_meta("rest", rest)
	var tw := create_tween()
	tw.tween_property(key, "position", rest + Vector3(0, 0, -0.006), 0.05)
	tw.tween_property(key, "position", rest, 0.09)
	Sfx.play_3d("key_beep", key.global_position, -9.0, 0.0, 2.5, 1.0 + (int(k) - 5) * 0.012 if k.is_valid_int() else 0.86)
	Game.emit_noise(global_position, 2.5, Game.player)
	match k:
		"clear":
			_typed = ""
		"enter":
			_check()
			return
		_:
			_typed += k
	_show()
	if _typed.length() >= 4:
		_check()


func _check() -> void:
	if _typed == code:
		_open()
		return
	_typed = ""
	_wrong += 1
	if _wrong >= TRIES:
		_wrong = 0
		_locked_t = LOCK_TIME
		Sfx.play_3d("key_alarm", _screen.global_position, 0.0, 0.0, 7.0)
		Game.emit_noise(global_position, 16.0, Game.player)
		Game.say("Wrong code. The locker's buzzer goes off.", 3.0)
	else:
		Sfx.play_3d("key_deny", _screen.global_position, -5.0, 0.0, 3.0)
	_show()


func _process(delta: float) -> void:
	if _locked_t <= 0.0:
		return
	_locked_t -= delta
	if ceili(_locked_t) != _shown:
		_shown = ceili(_locked_t)
		_show()


func _show() -> void:
	var c := Color(1.0, 0.62, 0.12)
	if open:
		_screen.text = "OPEN"
		c = Color(0.15, 1.0, 0.35)
	elif _locked_t > 0.0:
		_screen.text = "WAIT %d" % ceili(_locked_t)
		c = Color(1.0, 0.08, 0.04)
	else:
		_screen.text = " ".join(_typed.rpad(4, "_").split(""))
	_lamp.material_override = MatLib.flat(c, 0.0, 0.4, c, 4.0)


# ------------------------------------------------------------------ the door
func _open() -> void:
	open = true
	_typed = ""
	_show()
	Sfx.play_3d("key_accept", _screen.global_position, -4.0, 0.0, 3.0)
	Sfx.play_3d("locker_open", _door_body.global_position, -1.0, 0.0, 5.0)
	Game.emit_noise(global_position, 6.0, Game.player)
	var tw := create_tween()
	tw.tween_interval(0.45)            # the bolts first
	tw.tween_property(_door, "rotation:y", deg_to_rad(-swing), 1.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_clear_way()
	opened.emit()


## An open door is no obstacle: nobody is pushed or shut in by it.
func _clear_way() -> void:
	_door_body.collision_layer = 0


## A bullet in the glass: a star, and no hole.
func _struck(pos: Vector3, normal: Vector3) -> void:
	Sfx.play_3d("glass_hit", pos, -1.0, 0.06, 6.0)
	var at := _door.global_transform.affine_inverse() * pos
	if at.x < 0.05 or at.x > _width() - 0.05 or at.y < 0.21 or at.y > 1.88:
		Fx.impact(pos, normal, "metal")        # the frame
		return
	var q := QuadMesh.new()
	q.size = Vector2.ONE * randf_range(0.13, 0.2)
	q.material = _crack_material()
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_door.add_child(mi)
	mi.position = Vector3(at.x, at.y, 0.0035)
	mi.rotation.z = randf() * TAU
	_cracks.append(mi)
	if _cracks.size() > MAX_CRACKS:
		_cracks.pop_front().queue_free()


static var _crack_mat: StandardMaterial3D


static func _crack_material() -> StandardMaterial3D:
	if _crack_mat == null:
		_crack_mat = StandardMaterial3D.new()
		_crack_mat.albedo_texture = CRACK
		_crack_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_crack_mat.roughness = 0.25
		_crack_mat.render_priority = 2
	return _crack_mat


# ------------------------------------------------------------------ the goods
func _label(what: String) -> String:
	if not open or what in gone:
		return ""
	if what == "medkit" and Game.player and Game.player.health >= 99.5:
		return "FIRST-AID CASE - NOT HURT"
	var k: Dictionary = KINDS[kind]
	if what == k.feeds and not (k.gun in gone):
		return k.feeds_wait
	return LABELS[what]


func _take(_p: Node, what: String) -> void:
	if not _label(what).begins_with("["):
		return
	_remove(what)
	taken.emit(what)


func _remove(what: String) -> void:
	gone.append(what)
	for n in _parts[what]:
		n.queue_free()


# ------------------------------------------------------------------ checkpoints
func save_state() -> Dictionary:
	return {"code": code, "known": known, "open": open, "gone": gone.duplicate()}


func load_state(s: Dictionary) -> void:
	code = s.get("code", code)
	known = s.get("known", known)
	for what in s.get("gone", []):
		if not (what in gone):
			_remove(what)
	if s.get("open", false) and not open:
		open = true
		_door.rotation.y = deg_to_rad(-swing)
		_clear_way()
	_show()
