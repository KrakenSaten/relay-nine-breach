class_name BotProfile
## The personalities of the Teslabots. Every unit is the same machine; what
## differs is its temperament: how close it likes to fight, how it takes
## fire, how well it shoots, which job in the squad it gravitates to. A unit
## shows its temperament in the colour of its optics and the pitch of its
## voice, so a player can learn to read a squad before it moves.
##
## A unit's personality follows from its id in the mission roster, so a
## mission plays with the same cast every time.

const TYPES := {
	# The line unit: the behaviour every other one is measured against.
	"line": {
		"label": "LINE UNIT",
		"eye": Color(1.0, 0.18, 0.05),
		"pitch": 1.0,
		"speed": 1.0,           # multiplier on walk and run speed
		"band": 9.0,            # preferred fighting distance (m)
		"windup": 1.0,          # multipliers on charge time, aim error, time between shots
		"err": 1.0,
		"cooldown": 1.0,
		"pinned": 1.0,          # multiplier on suppression taken
		"sense": 1.0,
		"role": "",             # the squad job it takes when there is a choice
		"nerve": 0.0,           # share of health below which it falls back to cover
		"relocate": false,      # moves after every shot
		"rush": false,          # may make an overcharge rush when nearly destroyed
	},
	# Closes in, shrugs off fire, shoots often and not well. Dangerous when
	# nearly destroyed: it overcharges its capacitor and runs at the target.
	"aggressor": {
		"label": "AGGRESSOR",
		"eye": Color(1.0, 0.42, 0.04),
		"pitch": 0.9, "speed": 1.1, "band": 5.5, "windup": 0.92, "err": 1.3, "cooldown": 0.8,
		"pinned": 0.55, "sense": 1.0, "role": "assault", "nerve": 0.0, "relocate": false, "rush": true,
	},
	# Holds an angle from far back, charges slowly and hits. Dislikes being
	# shot at: it gets behind cover early.
	"marksman": {
		"label": "MARKSMAN",
		"eye": Color(0.75, 0.9, 1.0),
		"pitch": 1.12, "speed": 0.9, "band": 15.0, "windup": 1.2, "err": 0.6, "cooldown": 1.25,
		"pinned": 1.3, "sense": 1.2, "role": "cover", "nerve": 0.6, "relocate": false, "rush": false,
	},
	# Never where it was: goes for the flank and moves after every shot.
	"skirmisher": {
		"label": "SKIRMISHER",
		"eye": Color(0.72, 1.0, 0.18),
		"pitch": 1.05, "speed": 1.18, "band": 8.0, "windup": 1.0, "err": 1.15, "cooldown": 1.05,
		"pinned": 0.9, "sense": 1.0, "role": "flanker", "nerve": 0.35, "relocate": true, "rush": false,
	},
}


## The personality of the unit `id`. Posted units (they hold a point) lean
## toward marksmen, hunters toward aggressors and skirmishers.
static func pick(id: String, posted: bool, hunter: bool) -> String:
	var h := absi(hash(id)) % 100
	if posted:
		return "marksman" if h < 45 else "line"
	if hunter:
		if h < 40:
			return "aggressor"
		return "skirmisher" if h < 70 else "line"
	if h < 18:
		return "aggressor"
	if h < 33:
		return "skirmisher"
	if h < 45:
		return "marksman"
	return "line"
