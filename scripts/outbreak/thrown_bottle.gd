class_name ThrownBottle
extends RigidBody3D
## SILENT OUTBREAK: a glass bottle thrown to make a noise somewhere else. It
## smashes where it first lands: tier 3 there, of kind "thrown". A bad throw
## lands in the wrong place.

var thrower: Node = null
var _done := false
var _life := 0.0

static var _glass: StandardMaterial3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	mass = 0.4
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 2
	var cs := CollisionShape3D.new()
	var sh := CapsuleShape3D.new()
	sh.radius = 0.035
	sh.height = 0.24
	cs.shape = sh
	add_child(cs)
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.albedo_color = Color(0.16, 0.3, 0.14, 0.72)
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.roughness = 0.08
		_glass.metallic_specular = 0.9
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.014
	cyl.bottom_radius = 0.034
	cyl.height = 0.24
	cyl.radial_segments = 12
	mi.mesh = cyl
	mi.material_override = _glass
	add_child(mi)
	body_entered.connect(_on_hit)


func _physics_process(delta: float) -> void:
	_life += delta
	if _life > 6.0 and not _done:
		_smash(global_position)


func _on_hit(_b: Node) -> void:
	if _done or _life < 0.05:
		return
	_smash(global_position)


func _smash(at: Vector3) -> void:
	_done = true
	Sfx.play_3d("so_bottle_break", at, 2.0, 0.08, 10.0)
	Game.emit_sound(at, 3.0, "thrown", thrower)
	# Shards.
	var cp := CPUParticles3D.new()
	cp.one_shot = true
	cp.amount = 22
	cp.lifetime = 0.9
	cp.explosiveness = 1.0
	cp.direction = Vector3.UP
	cp.spread = 80.0
	cp.initial_velocity_min = 1.0
	cp.initial_velocity_max = 3.0
	cp.gravity = Vector3(0, -9.8, 0)
	var m := BoxMesh.new()
	m.size = Vector3(0.012, 0.003, 0.018)
	m.material = _glass
	cp.mesh = m
	get_tree().current_scene.add_child(cp)
	cp.global_position = at + Vector3.UP * 0.05
	cp.emitting = true
	get_tree().create_timer(2.0, false).timeout.connect(cp.queue_free)
	queue_free()
