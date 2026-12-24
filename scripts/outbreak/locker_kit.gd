extends RefCounted
## What every mission with an arms locker does with it: hang up the note with the
## code, and put what is taken in the player's hands. The level holds the locker
## (station "locker") and the place of the note (marker "code_note").
##
## A gun from a locker is remembered in the mission's variables under its own id
## (MissionDef.variables), so that give_back() can hand it out again after a
## restart, before the checkpoint fills it.

const CodeNote := preload("res://scripts/outbreak/code_note.gd")
## In the order they can be found, which is the order of the weapon slots.
const GUNS := ["rifle", "support_gun", "shotgun"]
const TAKEN := {
	"shotgun": "HK-12 shotgun, six in the tube. It stops what is close, and wakes everything else.",
	"support_gun": "RN-60 support gun, a hundred on the belt. Short bursts, on one knee. It is heavy, and it is heard everywhere.",
}


## `where` ends the sentence "The locker is ...".
static func install(runner: MissionRunner, where: String) -> void:
	var level := runner.level
	var box := level.station("locker")
	if box == null:
		return                     # the level built in code (legacy tooling) has none
	box.taken.connect(func(what: String): _take(runner, box, what))
	if runner.restoring:
		var was: Dictionary = Game.checkpoint.get("components", {}).get("station/locker", {})
		box.code = was.get("code", box.code)
		box.known = was.get("known", false)
	var note := CodeNote.new()
	note.title = box.title()
	note.code = box.code
	note.known = box.known
	note.read.connect(func():
		box.known = true
		Game.say("%s, NEW CODE: %s. The locker is %s." % [box.title(), box.code, where], 5.0))
	level.add_child(note)
	note.global_transform = level.marker("code_note")


static func give_back(flags: Dictionary) -> void:
	for id in GUNS:
		if flags.get(id, false):
			Game.player.give(id)


static func _take(runner: MissionRunner, box: Node, what: String) -> void:
	var p: Player = Game.player
	var share: float = Difficulty.cur().cache
	match what:
		"shotgun", "support_gun":
			runner.flags[what] = true
			var gun := p.give(what)
			gun.ammo = gun.stats.mag
			gun.reserve = 0
			var slot := p.weapons.find(gun)
			p._request_switch(slot)
			Game.say("%s   %s" % [TAKEN[what], Settings.prompt("weapon_%d" % (slot + 1))], 5.5)
		"shells":
			_add([[p.give("shotgun"), box.shells * share, "SHELLS"]])
		"belts":
			_add([[p.give("support_gun"), box.belts * share, "7.62 MM, LINKED"]])
		"rounds":
			var into := []
			for w in p.weapons:
				if w.id == "pistol":
					into.append([w, box.rounds * share, "9 MM"])
				elif w.id == "rifle":
					into.append([w, box.rifle_rounds * share, "5.56 MM"])
			_add(into)
		"medkit":
			p.health = minf(100.0, p.health + box.heals)
			Sfx.play("foley_cloth", -2.0)
			Game.say("Wounds dressed.", 2.5)


## `what`: [weapon, rounds, label]. Says what there was room for, in one message.
static func _add(what: Array) -> void:
	var parts := PackedStringArray()
	for e in what:
		var gun: Weapon = e[0]
		var n := clampi(int(round(e[1])), 0, maxi(0, int(gun.def.reserve) - gun.reserve))
		gun.reserve += n
		gun.ammo_changed.emit()
		if n > 0:
			parts.append("+%d %s" % [n, e[2]])
	Sfx.play("mag_in", -4.0)
	Game.say("AMMUNITION   " + ("   ".join(parts) if not parts.is_empty() else "FULL"), 2.5)
