class_name OutbreakAcoustics
extends Node
## SILENT OUTBREAK: sound travels through the building, not through the air.
##
## The level is a graph of rooms joined by portals: doorways (carrying their
## door's state), open passages and ducts. A sound (Game.sound: position,
## loudness tier 0..4, kind) loses loudness with the distance it travels and
## at every portal it crosses: a little through an open doorway, a lot through
## a closed door, more through a locked one; through a bare wall only the
## loudest sounds pass, faintly. The loudest path wins.
##
## What an infected learns is where the sound ENTERED its room (the doorway,
## or the wall facing the source), with a scatter that grows with the loss.
## Only a listener in the same room with a line of sight gets the true place.
##
## Perception parity: the same graph muffles what the player hears of the
## infected (obstruction()).
##
## Tiers: 0 silent, 1 soft (crouched steps, a takedown), 2 audible (walking,
## a suppressed shot, a door), 3 loud (sprinting, a round on metal, a thrown
## bottle, a moan), 4 alarming (an unsuppressed shot, the lift).

signal heard(listener: Node, loudness: float, kind: String)

## Loss in tiers at a portal, by its state.
const LOSS_OPEN := 0.3
const LOSS_CLOSED := 1.55
const LOSS_LOCKED := 2.05
const LOSS_WALL := 2.35
const LOSS_DUCT := 0.45
## Loudness lost with distance: K * log2(1 + d / 2) tiers over d metres.
const DIST_K := 0.62
## Rooms whose walls touch (within this gap) pass the loudest sounds through.
const WALL_GAP := 1.2

static var instance: OutbreakAcoustics

var level: Level
## Portals: {a, b, pos, kind ("door", "open", "duct"), door (Door or null), id}
var portals: Array = []
## room -> Array of portal indices
var adj := {}
## room -> ambient noise floor (tiers): a sound is heard only above it.
var floors := {}
## room -> fading memory of the noise made in it (0..)
var memory := {}
## The infected listening. Each has hear(loudness, perceived_pos, kind, source_pos, source).
var listeners: Array = []
## The last propagation, for the developer view and the tests.
var last_event := {}


func _enter_tree() -> void:
	instance = self


func _exit_tree() -> void:
	if instance == self:
		instance = null


## Build the graph from the level: every hinged door joins the two rooms
## found either side of it; `passages` adds openings that have no door:
## [{a, b, pos (optional), kind}].
func setup(lvl: Level, passages: Array, room_floors := {}) -> void:
	level = lvl
	portals.clear()
	adj.clear()
	for r in Game.rooms:
		adj[r] = []
		floors[r] = float(room_floors.get(r, 0.0))
		memory[r] = 0.0
	for id in lvl.doors:
		var d: Door = lvl.doors[id]
		var center: Vector3 = d.global_position + d.global_transform.basis.x * (d.width * 0.5)
		var n: Vector3 = d.global_transform.basis.z
		n.y = 0.0
		n = n.normalized()
		var ra := Game.room_at(center + n * 1.2 + Vector3.UP)
		var rb := Game.room_at(center - n * 1.2 + Vector3.UP)
		if ra == "" or rb == "" or ra == rb:
			continue
		_add_portal(ra, rb, center + Vector3.UP * 0.9, "door", d, String(id))
	for p in passages:
		var a: String = p.a
		var b: String = p.b
		if not Game.rooms.has(a) or not Game.rooms.has(b):
			continue
		var pos: Vector3 = p.get("pos", Vector3.INF)
		if pos == Vector3.INF:
			var ia: AABB = Game.rooms[a].aabb.grow(0.2)
			var ib: AABB = Game.rooms[b].aabb.grow(0.2)
			var inter := ia.intersection(ib)
			pos = inter.get_center()
			pos.y = 0.9
		_add_portal(a, b, pos, String(p.get("kind", "open")), null, "%s-%s" % [a, b])
	Game.sound.connect(_on_sound)


func _add_portal(a: String, b: String, pos: Vector3, kind: String, door: Door, id: String) -> void:
	var i := portals.size()
	portals.append({"a": a, "b": b, "pos": pos, "kind": kind, "door": door, "id": id})
	adj[a].append(i)
	adj[b].append(i)


func register(u: Node) -> void:
	if not listeners.has(u):
		listeners.append(u)


func unregister(u: Node) -> void:
	listeners.erase(u)


## Loss at a portal as it stands now (a door half open passes most of it).
func portal_loss(i: int) -> float:
	var p: Dictionary = portals[i]
	match p.kind:
		"duct":
			return LOSS_DUCT
		"open":
			return LOSS_OPEN
	var d: Door = p.door
	if d == null or not is_instance_valid(d):
		return LOSS_OPEN
	if d.locked:
		return LOSS_LOCKED
	var open := clampf(absf(d.open_angle) / 0.6, 0.0, 1.0)
	return lerpf(LOSS_CLOSED, LOSS_OPEN, open)


static func distance_loss(d: float) -> float:
	return DIST_K * log(1.0 + maxf(d, 0.0) / 2.0) / log(2.0)


## From a sound at `pos` in room `src`: for every room the loudest way in.
## room -> {loss (portal losses summed), dist (metres along the way),
## entry (where it comes in: the source itself, or a portal), via (portal
## index or -1), hops}. A small Dijkstra over the rooms (13 rooms, ~16
## portals: negligible).
func propagate(pos: Vector3, src: String) -> Dictionary:
	var best := {}
	if src == "" or not adj.has(src):
		return best
	best[src] = {"loss": 0.0, "dist": 0.0, "entry": pos, "via": -1, "hops": 0, "score": 0.0}
	var open: Array = [src]
	while not open.is_empty():
		# The room with the lowest cost so far.
		var bi := 0
		for k in range(1, open.size()):
			if best[open[k]].score < best[open[bi]].score:
				bi = k
		var r: String = open[bi]
		open.remove_at(bi)
		var cur: Dictionary = best[r]
		for i in adj[r]:
			var p: Dictionary = portals[i]
			var other: String = p.b if p.a == r else p.a
			var dist: float = cur.dist + (cur.entry as Vector3).distance_to(p.pos)
			var loss: float = cur.loss + portal_loss(i)
			var score := loss + distance_loss(dist)
			if not best.has(other) or score < best[other].score - 0.001:
				best[other] = {"loss": loss, "dist": dist, "entry": p.pos, "via": i, "hops": cur.hops + 1, "score": score}
				if not open.has(other):
					open.append(other)
	return best


## How loud a sound of `tier` made at `pos` is at `at`, and where it seems to
## come from there. Returns {loudness, perceived (Vector3), loss, same_room,
## via (portal id or "" or "wall")}.
func hear_at(pos: Vector3, tier: float, at: Vector3, prop := {}, src := "") -> Dictionary:
	if src == "":
		src = Game.room_at(pos + Vector3.UP * 0.5)
	var dst := Game.room_at(at + Vector3.UP * 0.5)
	if prop.is_empty():
		prop = propagate(pos, src)
	var out := {"loudness": -10.0, "perceived": pos, "loss": 99.0, "same_room": src == dst and src != "", "via": ""}
	if src == "" or dst == "":
		# Outside the room graph: straight distance, as through open air.
		out.loudness = tier - distance_loss(pos.distance_to(at)) - (0.0 if src == dst else LOSS_WALL)
		out.loss = 0.0
		return out
	if src == dst:
		out.loudness = tier - distance_loss(pos.distance_to(at))
		out.loss = 0.0
		return out
	if prop.has(dst):
		var e: Dictionary = prop[dst]
		var d: float = e.dist + (e.entry as Vector3).distance_to(at)
		out.loudness = tier - e.loss - distance_loss(d)
		out.perceived = e.entry
		out.loss = e.loss
		out.via = String(portals[e.via].id) if e.via >= 0 else ""
	# Through the wall, if the two rooms touch and that is louder.
	var ra: AABB = Game.rooms[src].aabb
	var rb: AABB = Game.rooms[dst].aabb
	if ra.grow(WALL_GAP).intersects(rb):
		var wall := tier - LOSS_WALL - distance_loss(pos.distance_to(at))
		if wall > out.loudness:
			# It seems to come from the wall of the listener's room nearest the source.
			var q := Vector3(clampf(pos.x, rb.position.x + 0.6, rb.end.x - 0.6), at.y, clampf(pos.z, rb.position.z + 0.6, rb.end.z - 0.6))
			out.loudness = wall
			out.perceived = q
			out.loss = LOSS_WALL
			out.via = "wall"
	return out


func _on_sound(pos: Vector3, tier: float, kind: String, source: Node) -> void:
	if tier <= 0.05:
		return
	var src := Game.room_at(pos + Vector3.UP * 0.5)
	if src != "" and memory.has(src):
		memory[src] = minf(memory[src] + maxf(0.0, tier - 1.5), 6.0)
	var prop := propagate(pos, src)
	last_event = {"pos": pos, "tier": tier, "kind": kind, "src": src, "prop": prop, "t": Game.now()}
	var dif: Dictionary = Difficulty.cur()
	for u in listeners.duplicate():
		if not is_instance_valid(u) or u == source:
			continue
		var at: Vector3 = (u as Node3D).global_position
		var h := hear_at(pos, tier, at, prop, src)
		var room_floor: float = floors.get(Game.room_at(at + Vector3.UP * 0.5), 0.0)
		var loud: float = h.loudness - room_floor
		if kind == "lift":
			# The lift is the one sound the whole facility answers.
			loud = maxf(loud, 2.2)
		if loud < -0.6:
			continue
		var perceived: Vector3 = h.perceived
		if not h.same_room or not _clear(at + Vector3.UP * 1.5, pos + Vector3.UP * 0.3):
			var spread: float = (0.4 + 0.9 * float(h.loss) + 0.25 * maxf(0.0, 2.0 - loud)) * float(dif.get("scatter", 1.0))
			perceived += Vector3(randf_range(-spread, spread), 0.0, randf_range(-spread, spread))
		else:
			perceived += Vector3(randf_range(-0.4, 0.4), 0.0, randf_range(-0.4, 0.4))
		u.call("hear", loud, perceived, kind, pos, source)


func _clear(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return get_viewport().get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## An infected noticed a sound the player made: kept for the debrief.
func report_heard(kind: String, source: Node) -> void:
	if source == null or source != Game.player:
		return
	var by: Dictionary = Game.stats.get("so_heard_by", {})
	by[kind] = int(by.get(kind, 0)) + 1
	Game.stats["so_heard_by"] = by


## Perception parity: how much of a sound made at `pos` reaches the player,
## as [volume change dB, low-pass cutoff Hz]. Same room: nothing lost.
func obstruction(pos: Vector3) -> Vector2:
	var p: Player = Game.player
	if p == null:
		return Vector2(0.0, 20500.0)
	var src := Game.room_at(pos + Vector3.UP * 0.5)
	var dst := Game.room_at(p.global_position + Vector3.UP * 0.5)
	if src == dst:
		return Vector2(0.0, 20500.0)
	var h := hear_at(pos, 4.0, p.global_position, {}, src)
	var loss: float = minf(float(h.loss), LOSS_WALL + 0.5)
	return Vector2(-loss * 5.5, 20500.0 * pow(0.22, loss))


## The facility forgets slowly.
func _process(delta: float) -> void:
	var k := delta / 60.0
	for r in memory:
		memory[r] = maxf(0.0, memory[r] - k * (0.6 + memory[r] * 0.2))


## A developer's summary of the graph (tests and the debug view).
func describe() -> PackedStringArray:
	var out := PackedStringArray()
	for p in portals:
		out.append("%s: %s <-> %s (%s)" % [p.id, p.a, p.b, p.kind])
	return out
