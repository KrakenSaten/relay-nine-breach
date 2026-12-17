extends Node3D
## SILENT OUTBREAK, the Six-Room Slice: what this mission adds to Substation
## 9-B (MissionDef.overlay). It joins the level before the level is built, so
## the level adopts its markers, spawn points and stations like its own; a
## marker here replaces the level's marker of the same id ("player_start").
## Nothing in Operation DEADBAND sees any of it.
##
## Rooms in play: Security Office 9-B, Pump Station 2 (floor and north
## gallery), Service Tunnel S-2, Service Corridor C, the crawlway and the
## loading dock with Freight Lift 2. The rest of the facility is sealed:
## audible, not reachable.
##
## Coordinates are the facility's (the overlay belongs to this level only).

const BONE := Color(0.86, 0.84, 0.78)
const AMBER := Color(1.0, 0.58, 0.2)

var _crate: Mesh
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 9091
	_crate = load("res://assets/models/meshes/props/props_crate_body.res") if ResourceLoader.exists("res://assets/models/meshes/props/props_crate_body.res") else null
	_markers()
	_spawn_points()
	_pickups()
	_bodies()
	_last_stand()
	_dressing()
	_lights()
	_beds()
	_blockers()


# ------------------------------------------------------------------ places
func _marker(id: String, at: Vector3, face_yaw := 0.0, data := {}) -> void:
	var m := LevelMarker.new()
	m.id = id
	m.data = data
	m.name = "M_" + id.replace("/", "_")
	add_child(m)
	m.global_transform = Transform3D(Basis(Vector3.UP, face_yaw), at)


func _markers() -> void:
	# The officer wakes between the desks, facing the door that is being battered.
	_marker("player_start", Vector3(-0.6, 0.05, -8.1), -PI / 2.0)
	_marker("so/respawn/gallery", Vector3(-16.5, 4.25, -28.6), PI / 2.0)
	_marker("so/respawn/tunnel", Vector3(-3.6, 0.05, -28.4), -PI / 2.0)
	_marker("so/respawn/dock", Vector3(1.0, 0.05, 2.0), -PI / 2.0)
	_marker("so/lift_light", Vector3(3.0, 3.6, 12.6))


## Where each of the infected is, which way it faces, and where it drifts.
func _sp(id: String, at: Vector3, face: Vector3, patrol: Array = []) -> void:
	var s := SpawnPoint.new()
	s.id = id
	s.name = "SP_" + id
	s.facing = face
	var pts: Array[Vector3] = []
	for p in patrol:
		pts.append(p)
	s.patrol = pts
	add_child(s)
	s.global_position = at


func _spawn_points() -> void:
	# Pump Station 2, lower floor: the feeder by the door, its back turned.
	_sp("so_feed", Vector3(-10.9, 0.0, -9.9), Vector3(-1, 0, -0.25))
	# A wanderer between the pumps and the stair.
	_sp("so_pump_w", Vector3(-20.0, 0.0, -20.5), Vector3(0, 0, 1), [Vector3(-20.5, 0, -14.0), Vector3(-19.0, 0, -21.5), Vector3(-17.8, 0, -24.0)])
	# The last stand on the north gallery: two of the bodies only sleep.
	_sp("so_gal_s1", Vector3(-19.6, 4.25, -28.55), Vector3(1, 0, 0.3))
	_sp("so_gal_s2", Vector3(-11.4, 4.25, -29.0), Vector3(-1, 0, 0.2))
	# Service Tunnel S-2: the proving ground, under a beacon, facing away.
	_sp("so_tunnel", Vector3(3.2, 0.0, -28.35), Vector3(1, 0, -0.1))
	# Service Corridor C.
	_sp("so_batter", Vector3(7.05, 0.0, -8.5), Vector3(-1, 0, 0))
	_sp("so_cor_w", Vector3(7.6, 0.0, -21.0), Vector3(0, 0, 1), [Vector3(7.6, 0, -24.5), Vector3(7.4, 0, -15.5)])
	_sp("so_cor_i", Vector3(7.9, 0.0, -13.0), Vector3(-0.3, 0, -1))
	_sp("so_cor_s", Vector3(8.55, 0.0, -5.6), Vector3(-1, 0, 0))
	# The loading dock.
	_sp("so_dock_w", Vector3(10.0, 0.0, 8.0), Vector3(-1, 0, 0), [Vector3(9.0, 0, 5.0), Vector3(12.2, 0, 9.8), Vector3(8.0, 0, 10.5)])
	_sp("so_dock_s", Vector3(8.0, 0.0, 4.3), Vector3(0, 0, -1))
	# Beyond the jammed shutter, in the Turbine Hall: the finale's crowd.
	_sp("so_hall_1", Vector3(13.0, 0.0, -5.0), Vector3(0, 0, 1))
	_sp("so_hall_2", Vector3(15.5, 0.0, -7.0), Vector3(-1, 0, 0))
	_sp("so_hall_3", Vector3(11.5, 0.0, -8.5), Vector3(1, 0, 0))


# ------------------------------------------------------------------ things to take
func _pickup(station_id: String, item: String, amount: int, at: Vector3, yaw: float, look: Node3D, box := Vector3(0.4, 0.3, 0.4)) -> OutbreakPickup:
	var p := OutbreakPickup.new()
	p.item = item
	p.amount = amount
	p.name = "Pickup_" + station_id
	p.set_meta(BakedLevel.LEVEL_REFS, ["station/" + station_id])
	add_child(p)
	p.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = box
	cs.shape = b
	cs.position.y = box.y * 0.5
	p.add_child(cs)
	p.add_child(look)
	return p


func _mesh(m: Mesh, mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	if mat:
		mi.material_override = mat
	return mi


func _bx(size: Vector3, col: Color, metal := 0.0, rough := 0.7, at := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := _mesh(b, MatLib.flat(col, metal, rough))
	mi.position = at + Vector3(0, size.y * 0.5, 0)
	return mi


func _pickups() -> void:
	# The duty pistol, in the hand of the response-team member who held the
	# gallery. What is left in it is all he did not fire.
	_pickup("so_pistol", "pistol", 3, Vector3(-15.0, 4.2, -29.05), 0.4, _pistol_look(), Vector3(0.4, 0.25, 0.35))
	# The medic's kit bag at the west end of the tunnel: a suppressor in its
	# pouch, a few loose rounds. He was carrying it to the gallery.
	var bag := Node3D.new()
	bag.add_child(_bx(Vector3(0.58, 0.24, 0.32), Color(0.09, 0.1, 0.08), 0.0, 0.9))
	bag.add_child(_bx(Vector3(0.46, 0.05, 0.28), Color(0.06, 0.07, 0.06), 0.0, 0.9, Vector3(0, 0.24, 0)))
	bag.add_child(_bx(Vector3(0.16, 0.12, 0.012), Color(0.62, 0.6, 0.55), 0.0, 0.8, Vector3(0.12, 0.06, 0.165)))
	bag.add_child(_bx(Vector3(0.05, 0.08, 0.013), Color(0.66, 0.08, 0.06), 0.0, 0.7, Vector3(0.12, 0.08, 0.168)))
	bag.add_child(_bx(Vector3(0.16, 0.035, 0.035), Color(0.04, 0.04, 0.045), 0.6, 0.4, Vector3(-0.05, 0.28, 0.02)))
	bag.add_child(_bx(Vector3(0.1, 0.06, 0.07), Color(0.55, 0.42, 0.18), 0.7, 0.4, Vector3(-0.2, 0.28, 0.04)))
	_pickup("so_kitbag", "suppressor", 4, Vector3(-4.2, 0.0, -28.95), 0.25, bag, Vector3(0.65, 0.4, 0.45))
	# A box of rounds on the dock's shelf, behind the foreman's thermos.
	var box := Node3D.new()
	box.add_child(_bx(Vector3(0.11, 0.045, 0.075), Color(0.22, 0.24, 0.17), 0.0, 0.85))
	box.add_child(_bx(Vector3(0.112, 0.012, 0.077), Color(0.62, 0.5, 0.2), 0.0, 0.7, Vector3(0, 0.03, 0)))
	_pickup("so_ammo_dock", "ammo", 3, Vector3(14.8, 0.9, 11.6), 0.6, box, Vector3(0.3, 0.2, 0.3))
	# The lift key, on a lanyard, by the technician who did not make it.
	var key := Node3D.new()
	key.add_child(_bx(Vector3(0.05, 0.004, 0.09), Color(0.8, 0.7, 0.35), 0.9, 0.3))
	key.add_child(_bx(Vector3(0.38, 0.003, 0.012), Color(0.75, 0.12, 0.08), 0.0, 0.8, Vector3(0.18, 0, 0.05)))
	_pickup("so_key", "key", 1, Vector3(7.55, 0.02, -3.0), 0.4, key, Vector3(0.45, 0.2, 0.35))
	# Bottles to throw.
	_pickup("so_bottle_a", "bottle", 1, Vector3(-7.0, 0.89, -12.5), 0.0, _bottle(), Vector3(0.2, 0.3, 0.2))
	_pickup("so_bottle_b", "bottle", 1, Vector3(-1.1, 0.0, -29.1), 0.0, _bottle(), Vector3(0.2, 0.3, 0.2))
	_pickup("so_bottle_c", "bottle", 1, Vector3(2.75, 0.67, 6.3), 0.0, _bottle(), Vector3(0.2, 0.3, 0.2))
	# Bandages.
	var med := Node3D.new()
	med.add_child(_bx(Vector3(0.26, 0.09, 0.18), Color(0.78, 0.76, 0.7), 0.0, 0.7))
	med.add_child(_bx(Vector3(0.06, 0.092, 0.02), Color(0.7, 0.08, 0.06), 0.0, 0.7))
	med.add_child(_bx(Vector3(0.02, 0.092, 0.06), Color(0.7, 0.08, 0.06), 0.0, 0.7))
	_pickup("so_meds_a", "meds", 1, Vector3(-2.5, 1.2, -6.0), 0.3, med, Vector3(0.35, 0.2, 0.3))
	var med2 := med.duplicate()
	_pickup("so_meds_b", "meds", 1, Vector3(15.2, 0.0, 11.9), -0.4, med2, Vector3(0.35, 0.2, 0.3))


## The P-12 on the floor beside his hand, on its side. Uses the weapon's own
## model when present.
func _pistol_look() -> Node3D:
	var n := Node3D.new()
	var path := "res://assets/models/pistol.glb"
	if ResourceLoader.exists(path):
		var g: Node3D = (load(path) as PackedScene).instantiate()
		n.add_child(g)
		MatLib.remap_scene(g)
		g.transform = Transform3D(Basis(Vector3.FORWARD, PI / 2.0) * Basis(Vector3.UP, 0.3), Vector3(0, 0.018, 0))
		for m in g.find_children("*", "Node3D", true, false):
			var nm := String(m.name).to_lower()
			if nm.begins_with("sock") or nm.contains("supp") or nm.contains("light") or nm.contains("laser"):
				(m as Node3D).visible = false
	else:
		n.add_child(_bx(Vector3(0.19, 0.03, 0.13), Color(0.05, 0.05, 0.055), 0.6, 0.45))
	return n


func _bottle() -> Node3D:
	var n := Node3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.014
	c.bottom_radius = 0.034
	c.height = 0.24
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.16, 0.3, 0.14, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.08
	var mi := _mesh(c, m)
	mi.position.y = 0.12
	n.add_child(mi)
	return n


# ------------------------------------------------------------------ the dead
func _corpse(at: Vector3, yaw: float, variant: Dictionary, pose := "lie", seed := 0) -> void:
	var c := OutbreakCorpse.new()
	c.variant = variant
	c.pose = pose
	c.seed = seed if seed != 0 else _rng.randi_range(1, 99999)
	c.name = "Corpse_%d" % get_child_count()
	add_child(c)
	c.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)


func _bodies() -> void:
	# What the feeder kneels over.
	_corpse(Vector3(-12.1, 0.0, -10.2), 1.2, {"outfit": "coverall", "hat": "none"}, "lie", 311)
	# The stair and the gallery: the response team's last stand.
	_corpse(Vector3(-22.9, 4.2, -26.85), 0.3, {"outfit": "hivis", "hat": "hardhat"}, "lie", 412)
	_corpse(Vector3(-17.4, 4.2, -28.4), -2.6, {"outfit": "coverall", "hat": "none", "ear_defenders": true}, "lie", 513)
	_corpse(Vector3(-13.3, 4.2, -28.35), 2.2, {"outfit": "coverall", "hat": "none", "tint": 0.4}, "lie", 614)
	_corpse(Vector3(-9.2, 4.2, -29.3), 0.0, {"outfit": "hivis", "hat": "hardhat_white"}, "sit", 715)
	_corpse(Vector3(-22.6, 0.0, -17.3), 2.9, {"outfit": "coverall", "hat": "hardhat"}, "lie", 816)
	# The response-team member who held the gallery, against the wall.
	_corpse(Vector3(-15.4, 4.2, -29.55), 0.0, {"outfit": "coverall", "hat": "none", "tint": 0.95, "responder": true}, "sit", 917)
	# The corridor's technician (the key) and one by the tunnel door.
	_corpse(Vector3(7.25, 0.0, -2.7), -1.9, {"outfit": "hivis", "hat": "hardhat"}, "lie", 1018)
	_corpse(Vector3(-4.8, 0.0, -28.3), 1.6, {"outfit": "coverall", "hat": "none"}, "sit", 1119)
	# The dock.
	_corpse(Vector3(3.6, 0.0, 9.3), 0.9, {"outfit": "coverall", "hat": "hardhat"}, "lie", 1220)
	_corpse(Vector3(9.6, 0.0, 1.7), -0.4, {"outfit": "labcoat", "hat": "none"}, "lie", 1321)


## The last stand: a barricade of crates at the top of the stair, a carpet
## of spent brass, a wrecked carbine. He was better armed than you, he was
## loud, and they kept coming.
func _last_stand() -> void:
	var y := 4.2
	# Against the north rail, leaving a way through along the railing.
	for c in [[Vector3(-21.3, y, -29.35), 0.06], [Vector3(-20.2, y, -29.4), -0.1], [Vector3(-21.0, y + 0.8, -29.35), 0.3]]:
		_prop_crate(c[0], c[1])
	# Spent brass: a few hundred casings in a fan around where he knelt.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.0055
	cyl.bottom_radius = 0.0055
	cyl.height = 0.039
	cyl.radial_segments = 6
	cyl.rings = 1
	cyl.material = MatLib.flat(Color(0.72, 0.52, 0.22), 1.0, 0.28)
	mm.mesh = cyl
	mm.instance_count = 260
	for i in mm.instance_count:
		var r := absf(_rng.randfn(0.0, 0.85)) + 0.1
		var a := _rng.randf_range(-2.4, 0.7)
		var p := Vector3(-16.0 + cos(a) * r * 1.6, y + 0.006, -28.75 + sin(a) * r * 0.55)
		p.z = clampf(p.z, -29.75, -27.95)
		var b := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, PI / 2.0)
		mm.set_instance_transform(i, Transform3D(b, p))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	# The carbine: on its side, bent, the magazine out beside it.
	var rifle_path := "res://assets/models/rifle.glb"
	if ResourceLoader.exists(rifle_path):
		var rf: Node3D = (load(rifle_path) as PackedScene).instantiate()
		add_child(rf)
		MatLib.remap_scene(rf)
		rf.global_transform = Transform3D(Basis(Vector3.UP, 2.4) * Basis(Vector3.FORWARD, PI / 2.0) * Basis(Vector3.UP, 0.12), Vector3(-16.9, y + 0.035, -28.45))
		var mag := rf.find_child("mag*", true, false)
		if mag:
			(mag as Node3D).visible = false
		for mi in rf.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for i in 3:
		var m := _bx(Vector3(0.03, 0.17, 0.065), Color(0.08, 0.08, 0.085), 0.6, 0.5)
		m.rotation = Vector3(PI / 2.0, _rng.randf() * TAU, 0)
		add_child(m)
		m.global_position = Vector3(-17.6 + i * 0.5, y + 0.02, -28.2 - i * 0.12)
	# A note, one line, under his hand.
	_note(Vector3(-15.0, y, -28.95), "Pages from a response-team notebook", "02:41  Held the gallery. Every shot brought more. Every shot. If you find this: don't shoot. Listen.")


func _prop_crate(at: Vector3, yaw: float) -> void:
	var body := StaticBody3D.new()
	body.set_meta("surface", "metal")
	add_child(body)
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	if _crate:
		body.add_child(_mesh(_crate))
	else:
		body.add_child(_bx(Vector3(1.2, 0.8, 0.8), Color(0.25, 0.27, 0.22), 0.3, 0.6))
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(1.21, 0.8, 0.81)
	cs.shape = b
	cs.position.y = 0.4
	body.add_child(cs)


## A readable: one sentence per artefact.
func _note(at: Vector3, title: String, text: String) -> void:
	var n := OutbreakNote.new()
	n.title = title
	n.text = text
	add_child(n)
	n.global_position = at
	n.add_child(_bx(Vector3(0.21, 0.004, 0.29), Color(0.82, 0.8, 0.72), 0.0, 0.95))
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(0.35, 0.12, 0.4)
	cs.shape = b
	n.add_child(cs)


# ------------------------------------------------------------------ dressing
func _dressing() -> void:
	# Blood: pools where the dead lie, drag marks toward the crawlway.
	_blood(Vector3(-11.9, 0.0, -9.9), 1.6, 0.0, false)
	_blood(Vector3(-15.8, 4.2, -28.9), 1.3, 0.4, false)
	_blood(Vector3(-19.8, 4.2, -28.5), 1.0, 1.0, false)
	_blood(Vector3(-22.8, 4.2, -26.9), 0.9, 0.2, false)
	_blood(Vector3(-10.0, 0.0, -4.4), 3.2, 0.0, true)       # dragged into the crawlway
	_blood(Vector3(7.3, 0.0, -3.2), 1.2, 0.9, false)
	_blood(Vector3(5.2, 0.0, -8.4), 1.6, PI / 2.0, true)     # smeared from the office door into the corridor... and back
	_blood(Vector3(3.7, 0.0, 9.6), 1.1, 0.3, false)
	_blood(Vector3(-4.6, 0.0, -28.4), 1.0, 0.0, false)
	# A failed barricade against the office door to the pump station: a desk
	# shoved aside, a chair on its side.
	var chair := load("res://assets/models/meshes/SchoolChair_01/SchoolChair_01_Mesh.res") if ResourceLoader.exists("res://assets/models/meshes/SchoolChair_01/SchoolChair_01_Mesh.res") else null
	if chair:
		var ch := _mesh(chair)
		add_child(ch)
		ch.global_transform = Transform3D(Basis(Vector3.FORWARD, PI / 2.0) * Basis(Vector3.UP, 0.7), Vector3(-4.3, 0.25, -7.6))


static var _blood_tex: Texture2D
static var _drag_tex: Texture2D


func _blood(at: Vector3, size: float, yaw: float, drag: bool) -> void:
	if _blood_tex == null:
		_blood_tex = _make_blood(false)
		_drag_tex = _make_blood(true)
	var d := Decal.new()
	d.texture_albedo = _drag_tex if drag else _blood_tex
	d.size = Vector3(size * (0.55 if drag else 1.0), 0.6, size * (1.0 if drag else 1.0))
	d.modulate = Color(0.5, 0.05, 0.03, 0.92)
	d.albedo_mix = 0.95
	d.cull_mask = 1
	d.upper_fade = 0.1
	d.lower_fade = 0.3
	add_child(d)
	d.global_transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * 0.1)


## Dark, dried blood: irregular pools with darker edges, or a drag smear.
static func _make_blood(drag: bool) -> ImageTexture:
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 13 if drag else 5
	noise.frequency = 0.022
	noise.fractal_octaves = 4
	var fine := FastNoiseLite.new()
	fine.seed = 77
	fine.frequency = 0.12
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var a := 0.0
			if drag:
				var streak := exp(-pow(u / (0.28 + 0.1 * noise.get_noise_2d(0.0, y)), 2.0))
				var along := clampf(1.0 - absf(v) * 0.95, 0.0, 1.0) * (0.55 + 0.45 * noise.get_noise_2d(x * 0.4, y * 3.0))
				a = streak * along + 0.25 * maxf(0.0, fine.get_noise_2d(x * 3.0, y * 0.3)) * streak
			else:
				var r := sqrt(u * u + v * v) + 0.32 * noise.get_noise_2d(x, y)
				a = smoothstep(0.78, 0.55, r)
				a += 0.4 * smoothstep(0.62, 0.57, r) * smoothstep(0.5, 0.6, r)   # darker rim
				# splatter
				if fine.get_noise_2d(x * 2.0, y * 2.0) > 0.62 and r < 1.1:
					a = maxf(a, 0.8)
			a = clampf(a, 0.0, 1.0)
			var dark := 0.55 + 0.45 * fine.get_noise_2d(x, y)
			img.set_pixel(x, y, Color(0.35 * dark + 0.12, 0.02, 0.015, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ light
## Darkness with a few pools of light: amber emergency beacons where the eye
## should go, nothing else. The flashlight is the hero light.
func _beacon(at: Vector3, energy: float, rng: float, col := AMBER, shadow := true) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.4
	l.shadow_enabled = shadow
	l.light_volumetric_fog_energy = 0.6
	l.light_specular = 0.35
	l.add_to_group("so_light")
	l.name = "Beacon_%d" % get_child_count()
	add_child(l)
	l.global_position = at
	# The housing: a small caged lamp, glowing.
	var h := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.07
	s.height = 0.1
	h.mesh = s
	h.material_override = MatLib.flat(col, 0.0, 0.4, col, 5.0)
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.add_child(h)


func _lights() -> void:
	# Office: one amber lamp over the pump-station door; the red lock lamp of
	# D2 does the rest.
	_beacon(Vector3(-5.6, 2.75, -5.6), 0.9, 6.5)
	# Pump Station 2: a beacon over the feeder, one on the gallery.
	_beacon(Vector3(-11.5, 3.6, -11.8), 1.5, 9.0)
	_beacon(Vector3(-17.5, 6.6, -29.5), 1.1, 7.5)
	_beacon(Vector3(-23.4, 3.0, -21.0), 0.5, 5.0, AMBER, false)
	# Tunnel: the proving ground's beacon.
	_beacon(Vector3(3.4, 3.3, -28.6), 1.3, 6.0)
	# Corridor: two weak pools, far apart.
	_beacon(Vector3(7.5, 3.6, -24.0), 0.7, 6.5)
	_beacon(Vector3(7.5, 3.6, -10.0), 0.9, 6.5)
	# Dock: over the corridor door, and the lift's panel.
	_beacon(Vector3(7.5, 4.8, 0.7), 1.0, 9.0)
	_beacon(Vector3(0.9, 2.6, 8.6), 0.6, 4.5, Color(1.0, 0.35, 0.12), false)


func _beds() -> void:
	var lvl := get_parent()
	if lvl and "ambience_loop" in lvl:
		lvl.set("ambience_loop", "so_amb_distant_infected")
		lvl.set("ambience_db", -14.0)
	for r in [["office", Vector3(0, 1.5, -8), -14.0], ["corridor", Vector3(7.5, 1.5, -15), -12.0], ["tunnel", Vector3(0, 1.5, -28.5), -13.0],
			["dock", Vector3(8, 2, 7), -11.0], ["crawl", Vector3(-5, 0.6, 1.5), -16.0]]:
		var b := AudioBed.new()
		b.room = r[0]
		b.stream = "so_amb_dead_facility"
		b.volume_db = r[2]
		add_child(b)
		b.global_position = r[1]
	var p := AudioBed.new()
	p.room = "pump"
	p.stream = "so_amb_pump_dark"
	p.volume_db = -9.0
	add_child(p)
	p.global_position = Vector3(-15, 2, -16)


## The slice stays six rooms: the jammed shutter between the dock and the
## Turbine Hall is blocked for the player too (it already was for units).
func _blockers() -> void:
	var b := StaticBody3D.new()
	b.name = "ShutterBlock"
	b.set_meta("surface", "metal")
	add_child(b)
	b.global_position = Vector3(13.25, 0.55, -0.35)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.7, 1.1, 0.3)
	cs.shape = bs
	b.add_child(cs)
	# Debris jammed under the shutter: what is visible of the block.
	for i in 3:
		var m := _bx(Vector3(0.8, 0.35 + 0.2 * i, 0.25), Color(0.18, 0.17, 0.15), 0.4, 0.8)
		m.rotation.y = _rng.randf_range(-0.3, 0.3)
		b.add_child(m)
		m.position = Vector3(-0.9 + i * 0.85, -0.55, 0.0)
