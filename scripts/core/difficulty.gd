class_name Difficulty
## The difficulty levels. A level changes how the Teslabots behave and how
## forgiving the mission is to the operator; it never changes how much damage
## a unit takes.
##
## The chosen level is a setting (Settings.difficulty) and is picked in the
## main menu's operations panel. A validation run always plays OPERATOR.

const RECRUIT := 0
const OPERATOR := 1
const VETERAN := 2

const LEVELS := [
	{
		"name": "RECRUIT",
		"summary": "Units are slower to notice you, announce their shots for longer and miss more. Two fire at once at most. They do not rush you while you reload.",
		"windup": 0.62,         # seconds from the start of a charge to the arc
		"track": 3.4,           # how fast the aim follows the target during the charge
		"commit": 0.3,          # last share of the charge in which the aim no longer follows
		"err": 1.4,             # multiplier on the aim error
		"cooldown": 1.35,       # multiplier on the time between a unit's shots
		"shooters": 2,          # units charging at once
		"spacing": 0.5,         # least time between two charges starting (s)
		"sense": 0.7,           # multiplier on how fast awareness builds
		"hearing": 0.85,        # multiplier on the radius noises are heard at
		"arc_damage": 24.0,
		"reload_push": 0.0,     # seconds units rush a reloading operator
		"hold": 0.8,            # multiplier on how long units keep fighting a target they cannot see
		"search": 0.75,         # multiplier on how long they search
		"flank": false,         # a free unit moves to flank when a squadmate is pinned
		"rush": false,          # badly damaged aggressors make an overcharge rush
		"mercy": true,          # one shooter fewer while the operator is badly hurt
		"health_floor": 60.0,   # least health after a restart from a checkpoint
		"regen_delay": 4.5,     # seconds without damage before health returns
		"ammo_floor": 1.35,     # multiplier on the mission's least ammunition after a restart
		"cache": 1.25,          # multiplier on the stock of ammunition caches
	},
	{
		"name": "OPERATOR",
		"summary": "The mission as designed. Units flank a pinned squadmate's attacker, rush a reload, and three may fire at once.",
		"windup": 0.48, "track": 4.6, "commit": 0.18, "err": 1.0, "cooldown": 1.0,
		"shooters": 3, "spacing": 0.32, "sense": 1.0, "hearing": 1.0, "arc_damage": 30.0,
		"reload_push": 2.6, "hold": 1.0, "search": 1.0, "flank": true, "rush": true, "mercy": true,
		"health_floor": 40.0, "regen_delay": 6.0, "ammo_floor": 1.0, "cache": 1.0,
	},
	{
		"name": "VETERAN",
		"summary": "Units notice sooner, hear further, charge faster and track you almost to the shot. They hold contact longer, search longer and give no respite when you are hurt. Less ammunition in the caches.",
		"windup": 0.4, "track": 5.8, "commit": 0.1, "err": 0.72, "cooldown": 0.85,
		"shooters": 3, "spacing": 0.24, "sense": 1.35, "hearing": 1.2, "arc_damage": 34.0,
		"reload_push": 3.4, "hold": 1.5, "search": 1.5, "flank": true, "rush": true, "mercy": false,
		"health_floor": 30.0, "regen_delay": 8.0, "ammo_floor": 0.8, "cache": 0.8,
	},
]


## The level in play.
static func index() -> int:
	return OPERATOR if Settings.sandboxed else clampi(Settings.difficulty, 0, LEVELS.size() - 1)


static func cur() -> Dictionary:
	return LEVELS[index()]


static func level_name() -> String:
	return cur().name
