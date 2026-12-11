extends RefCounted
## Legacy tooling, like the rest of this folder: the places the Substation 9-B
## mission refers to by name, for the level built in code. A scene-based level
## has them as SpawnPoint and LevelMarker nodes, which is where they are
## edited; this table exists so that `--level=procedural` still gives the
## mission the same level, and it is what the conversion tool wrote those
## nodes from.
##
## These numbers were the coordinate literals of scripts/core/mission.gd and
## scripts/main.gd up to M5.2 stage 2.

## id: [post, patrol route, facing]
const SPAWN_POINTS := {
	# --- M1-M3 garrison
	"o1": [Vector3(-3, 0, -8), [Vector3(-3, 0, -8), Vector3(3.5, 0, -8), Vector3(3.5, 0, -11.3), Vector3(-4, 0, -11.3)], Vector3.ZERO],
	"o2": [Vector3(4.2, 0, -4.2), [], Vector3(-1, 0, -0.3)],
	"c1": [Vector3(7.5, 0, -22), [Vector3(7.5, 0, -27), Vector3(7.5, 0, -12)], Vector3.ZERO],
	"h1": [Vector3(13, 0, -11.5), [Vector3(13, 0, -11.5), Vector3(24.5, 0, -11.5), Vector3(24.5, 0, -4.5), Vector3(13, 0, -4.5)], Vector3.ZERO],
	"h2": [Vector3(25, 0, -18), [Vector3(25, 0, -18), Vector3(12.5, 0, -18.5), Vector3(12.5, 0, -23.5), Vector3(24, 0, -23.5)], Vector3.ZERO],
	"h3": [Vector3(28.6, 0, -9.2), [], Vector3(-1, 0, 0)],
	"h4": [Vector3(15.5, 0, -24), [Vector3(15.5, 0, -24), Vector3(22, 0, -24.5)], Vector3.ZERO],
	"s1": [Vector3(15.3, 0, -31), [Vector3(15.3, 0, -31), Vector3(15.3, 0, -36.6), Vector3(10, 0, -36.6), Vector3(10, 0, -27.5), Vector3(20, 0, -27.5)], Vector3.ZERO],
	"s2": [Vector3(19.8, 0, -34), [Vector3(19.8, 0, -34), Vector3(10.2, 0, -34)], Vector3.ZERO],
	"k1": [Vector3(29, 0, -35), [Vector3(29, 0, -35), Vector3(24, 0, -35), Vector3(24, 0, -28.5), Vector3(30, 0, -28.5)], Vector3.ZERO],
	# --- pump station (gallery sentry + floor patrol)
	"p1": [Vector3(-12.0, 4.2, -28.8), [], Vector3(0, 0, 1)],
	"p2": [Vector3(-20.0, 0, -12.0), [Vector3(-20.0, 0, -12.0), Vector3(-8.4, 0, -12.0), Vector3(-8.4, 0, -23.0), Vector3(-20.0, 0, -23.0)], Vector3.ZERO],
	# --- switchgear hall (defensive squad holding the breakers)
	"g1": [Vector3(41.0, 0, -5.2), [], Vector3(0, 0, -1)],
	"g2": [Vector3(38.5, 0, -12.5), [], Vector3(-1, 0, 0)],
	"g3": [Vector3(49.0, 4.2, -17.0), [], Vector3(-1, 0, -0.2)],
	# --- dormant units in hall charge bays 04 and 06
	"d1": [Vector3(30.55, 0, -6.0), [], Vector3(-1, 0, 0)],
	"d2": [Vector3(30.55, 0, -12.4), [], Vector3(-1, 0, 0)],
	# --- arriving later
	"u1": [Vector3(10.5, 0, -36.8), [], Vector3.ZERO],      # upload: server room
	"u2": [Vector3(35.0, 0, -27.8), [], Vector3.ZERO],      # upload: switchgear -> D11
	"u3": [Vector3(30.0, 0, -20.0), [], Vector3.ZERO],      # upload: hall -> D6
	"k2": [Vector3(17.0, 0, -51.0), [], Vector3(0, 0, 1)],  # core defence
	"k3": [Vector3(27.0, 0, -51.0), [], Vector3(-0.3, 0, 1)],
	"k4": [Vector3(22.0, 0, -57.2), [], Vector3(0, 0, 1)],
	"x1": [Vector3(44.0, 0, -17.0), [], Vector3.ZERO],      # extraction: search squad
	"x2": [Vector3(7.5, 0, -6.0), [], Vector3.ZERO],
	"x3": [Vector3(12.5, 0, 8.0), [], Vector3(-1, 0, 0)],   # dock guard
	"l1": [Vector3(7.5, 0, -9.0), [], Vector3.ZERO],        # lift: corridor assault
	"l2": [Vector3(7.5, 0, -16.0), [], Vector3.ZERO],
}

## [id, position, facing (zero: none), data]
const MARKERS := [
	# Red beacons of the M1-M3 rooms: facing off the wall, `mount` = distance
	# to the wall face behind; the two corridor ceiling beacons are omni.
	["beacon/0", Vector3(8.0, 5.2, 0.45), Vector3.BACK, {"mount": 0.3}],
	["beacon/1", Vector3(7.5, 3.25, -10.0), Vector3.ZERO, {"omni": true}],
	["beacon/2", Vector3(7.5, 3.25, -24.0), Vector3.ZERO, {"omni": true}],
	["beacon/3", Vector3(0.0, 3.3, -3.45), Vector3.FORWARD, {"mount": 0.3}],
	["beacon/4", Vector3(9.5, 6.0, -10.0), Vector3.RIGHT, {"mount": 0.35}],
	["beacon/5", Vector3(31.5, 6.0, -20.0), Vector3.LEFT, {}],
	["beacon/6", Vector3(20.0, 7.0, -25.6), Vector3.BACK, {"mount": 0.25}],
	["beacon/7", Vector3(15.0, 3.3, -26.5), Vector3.FORWARD, {"mount": 0.35}],
	["beacon/8", Vector3(27.0, 4.1, -26.5), Vector3.FORWARD, {"mount": 0.35}],
	# Where idle units are sent when the first main breaker closes, and where
	# the lift assault searches.
	["dispatch/switchgear", Vector3(40.0, 0, -16.0), Vector3.ZERO, {}],
	["dispatch/dock", Vector3(7.0, 0, 8.8), Vector3.ZERO, {}],
	# Restart positions; the rotation is the way the player faces.
	["respawn/relay_core", Vector3(25.0, 0.05, -29.0), Vector3(-4.0, 0, -3.0), {}],
	["respawn/extraction", Vector3(17.0, 0.05, -40.6), Vector3.ZERO, {}],
	# Freight Lift 2: its motor overhead, and where it lands.
	["lift/motor", Vector3(3.0, 4.5, 12.0), Vector3.ZERO, {}],
	["lift/arrive", Vector3(3.0, 1.5, 12.0), Vector3.ZERO, {}],
	# Bushings of the two energised transformers (ambient arcs).
	["arc/transformer/0", Vector3(39.6, 4.3, -27.6), Vector3.ZERO, {}],
	["arc/transformer/1", Vector3(44.2, 4.3, -27.6), Vector3.ZERO, {}],
	# What the game's effects need to know about the facility (GameRoot): the
	# volume in which debris particles collide with floors and props, and the
	# dust in the air of the large rooms (centre, size, particle count).
	["fx/debris_field", Vector3(13.0, 5.0, -24.0), Vector3.ZERO, {"size": Vector3(78.0, 14.0, 80.0)}],
	["dust/0", Vector3(20.5, 4.5, -14.0), Vector3.ZERO, {"size": Vector3(22.0, 8.5, 23.0), "amount": 260}],
	["dust/1", Vector3(8.0, 3.0, 7.0), Vector3.ZERO, {"size": Vector3(15.0, 5.5, 13.0), "amount": 140}],
	["dust/2", Vector3(-15.0, 4.5, -16.5), Vector3.ZERO, {"size": Vector3(17.0, 8.0, 25.0), "amount": 160}],
	["dust/3", Vector3(41.0, 5.0, -16.0), Vector3.ZERO, {"size": Vector3(17.0, 9.0, 27.0), "amount": 160}],
	["dust/4", Vector3(22.0, 6.0, -52.0), Vector3.ZERO, {"size": Vector3(19.0, 11.0, 19.0), "amount": 180}],
]


static func marker_transform(pos: Vector3, facing: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(facing.normalized()) if facing != Vector3.ZERO else Basis(), pos)


## Give a level built in code the named places a scene-based level reads from
## its nodes.
static func apply(level: Level) -> void:
	level.ambience_loop = "ambience_facility"
	level.ambience_db = -11.0
	for id in SPAWN_POINTS:
		var s: Array = SPAWN_POINTS[id]
		level.spawn_points[id] = {"pos": s[0], "face": s[2], "patrol": s[1].duplicate()}
	for m in MARKERS:
		level.markers[m[0]] = marker_transform(m[1], m[2])
		if not m[3].is_empty():
			level.marker_data[m[0]] = m[3].duplicate()
