extends "res://scripts/level/objects/hold_station.gd"
## Ammunition cache: hold F to top up rifle and pistol reserves from a
## limited stock. Never refills; takes only what the player can carry (the
## reserve limit is each weapon's starting reserve). Stock is recorded in
## checkpoints, so restarting cannot farm it.

@export var cache_name := "AMMO CACHE"
@export var rifle := 60
@export var pistol := 30
@export var rifle_max := 60
@export var pistol_max := 30
@export var readout: Label3D
@export var lamp: MeshInstance3D
@export var cans: Array[Node3D] = []
@export var glow: OmniLight3D

func _ready() -> void:
	super._ready()
	# The difficulty sets how much a cache holds (a checkpoint then restores
	# what was left of it).
	var k: float = Difficulty.cur().cache
	if not is_equal_approx(k, 1.0):
		rifle = int(round(rifle * k))
		pistol = int(round(pistol * k))
		rifle_max = int(round(rifle_max * k))
		pistol_max = int(round(pistol_max * k))
	once = false
	done.connect(func(): take(Game.player))
	refresh()


## Checkpoint state: the stock left. Restarting cannot refill a cache.
func save_state() -> Dictionary:
	return {"rifle": rifle, "pistol": pistol}


func load_state(s: Dictionary) -> void:
	rifle = s.get("rifle", rifle)
	pistol = s.get("pistol", pistol)
	refresh()

## Rounds the player could take right now (limited by stock and carry limit).
func wants(p: Node) -> Vector2i:
	if p == null or not is_instance_valid(p) or p.weapons.size() < 2:
		return Vector2i.ZERO
	return Vector2i(mini(rifle, _room_for(_gun(p, "rifle"))), mini(pistol, _room_for(_gun(p, "pistol"))))


## By name: the first slot is not the carbine in every mission.
func _gun(p: Node, id: String) -> Node:
	for w in p.weapons:
		if w.id == id:
			return w
	return null


func _room_for(gun: Node) -> int:
	return maxi(0, int(gun.def.reserve) - int(gun.reserve)) if gun else 0

func stock_text() -> String:
	if rifle_max <= 0:
		return "PISTOL %d" % pistol
	return "RIFLE %d  |  PISTOL %d" % [rifle, pistol]

func get_prompt(p: Node) -> String:
	if not active:
		return ""
	if rifle <= 0 and pistol <= 0:
		return cache_name + " - EMPTY"
	var w := wants(p)
	if w.x <= 0 and w.y <= 0:
		return cache_name + " - AMMUNITION FULL  (" + stock_text() + " LEFT)"
	return "[HOLD F] TAKE AMMUNITION  (" + stock_text() + ")"

func hold(p: Node, delta: float) -> float:
	var w := wants(p)
	if delta >= 0.0 and w.x <= 0 and w.y <= 0:
		_progress = 0.0
		return 0.0
	return super.hold(p, delta)

func take(p: Node) -> Vector2i:
	var w := wants(p)
	if w.x <= 0 and w.y <= 0:
		return w
	for give in [["rifle", w.x], ["pistol", w.y]]:
		var gun := _gun(p, give[0])
		if gun:
			gun.reserve += give[1]
			gun.ammo_changed.emit()
	rifle -= w.x
	pistol -= w.y
	refresh()
	var parts := []
	if w.x > 0:
		parts.append("+%d RIFLE" % w.x)
	if w.y > 0:
		parts.append("+%d PISTOL" % w.y)
	Game.say("AMMUNITION   " + "   ".join(parts) + ("   (cache empty)" if rifle <= 0 and pistol <= 0 else ""), 2.5)
	Sfx.play("mag_in", -4.0)
	Sfx.play_3d("foley_cloth", global_position + Vector3.UP * 0.8, -6.0, 0.1, 3.0)
	Fx.flash(global_position + Vector3.UP * 1.0, Color(0.55, 1.0, 0.6), 1.0, 2.5, 0.15)
	Game.emit_noise(global_position, 5.0, p)   # rummaging through a crate is quiet, not silent
	return w

## Visual state: readout, lamp colour, how many ammo cans remain on top.
func refresh() -> void:
	var total := rifle + pistol
	var full := maxi(1, rifle_max + pistol_max)
	if readout:
		readout.text = stock_text() if total > 0 else "EMPTY"
		readout.modulate = Color(0.85, 0.9, 0.85) if total > 0 else Color(0.75, 0.4, 0.35)
	if lamp:
		var c := Color(0.2, 1.0, 0.35) if total * 2 > full else (Color(1.0, 0.65, 0.1) if total > 0 else Color(1.0, 0.1, 0.05))
		lamp.material_override = MatLib.flat(c, 0.0, 0.4, c, 4.0 if total > 0 else 2.0)
	var show := ceili(float(cans.size()) * total / full)
	for i in cans.size():
		(cans[i] as Node3D).visible = i < show
	if glow:
		glow.visible = total > 0
