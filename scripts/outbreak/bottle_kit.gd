extends RefCounted
## What both missions of SILENT OUTBREAK do with the bottles: stand them where
## the level says (markers "<prefix>/<n>"), and remember which are gone. How many the
## player carries is the player's own (Player.save_state).

## The hint is given once, not in every chapter of a story.
static var _told := false

const BottlePickup := preload("res://scripts/outbreak/bottle_pickup.gd")


static func install(runner: MissionRunner, prefix: String) -> void:
	var p: Player = Game.player
	if p.bottles < 0:
		p.bottles = 0              # from here on the player can carry them
	var gone: Array = runner.flags.get("bottles_taken", [])
	runner.flags["bottles_taken"] = gone
	for id in runner.level.marker_series(prefix):
		if id in gone:
			continue
		var b := BottlePickup.new()
		b.taken.connect(func(): _taken(runner, id))
		runner.level.add_child(b)
		b.global_transform = runner.level.marker(id)


static func _taken(runner: MissionRunner, id: String) -> void:
	var gone: Array = runner.flags.bottles_taken
	gone.append(id)
	if gone.size() == 1 and not _told:
		_told = true
		Game.say("An empty bottle. They go to a sound, not to whoever made it. Hold %s to aim, let go to throw." % Settings.prompt("deploy"), 6.0)
