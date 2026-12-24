class_name StoryMemory
extends RefCounted
## What a level looks like when the story comes back to it: who is dead and where
## they lie, where the others were last, which bottles and ammunition are gone, how
## the doors stand and which rooms are dark.
##
## A chapter writes it when it ends (remember) and nothing changes it before the
## next one ends, so a chapter that is started over finds the level as it did the
## first time. It is kept for each level scene in Game.world, and only while a story
## is being played: a mission on its own begins with the level as it is made.


static func recall(runner: MissionRunner) -> Dictionary:
	return Game.world.get(runner.def.level_scene, {}) if Game.story else {}


static func remember(runner: MissionRunner, horde: Node) -> void:
	if Game.story == null:
		return
	var before := recall(runner)
	var now := {"dead": [], "living": [], "taken": [], "doors": {}, "caches": {}, "cut": runner._cut_rooms()}
	var met := {}
	for b in horde.all:
		if not is_instance_valid(b):
			continue
		met[b.spawn_id] = true
		now["dead" if b.is_dead() else "living"].append({"id": b.spawn_id, "pos": b.global_position, "face": b.facing(), "look": b.look()})
	# Those this chapter had no part for are where they were.
	for state in ["dead", "living"]:
		for e in before.get(state, []):
			if not met.has(e.id):
				now[state].append(e)
	for id in before.get("taken", []) + runner.flags.get("bottles_taken", []):
		if not (id in now.taken):
			now.taken.append(id)
	for id in runner.level.doors:
		now.doors[id] = runner.level.doors[id].target
	var all := runner.level.components()
	for id in all:
		if "pistol_max" in all[id]:
			now.caches[id] = all[id].save_state()
	Game.world[runner.def.level_scene] = now


## Everything but the population. For the mission's setup(): a checkpoint is
## applied after it, and knows better.
static func restore_level(runner: MissionRunner) -> void:
	var was := recall(runner)
	if was.is_empty():
		return
	runner.flags["bottles_taken"] = was.taken.duplicate()
	for id in was.doors:
		var d: Door = runner.level.doors.get(id)
		if d and not d.locked:             # what this chapter keeps locked is its own affair
			d.load_state({"open": was.doors[id]})
	runner.level.load_components(was.caches)
	for b in runner._room_breakers():
		if b.room in was.cut:
			b.restore_dead()
			Game.set_room_lit(b.room, false)


## The bodies. Returns who they were: nobody of that name gets up again.
static func lay_bodies(runner: MissionRunner, horde: Node, parent: Node) -> Array:
	var out := []
	for e in recall(runner).get("dead", []):
		horde.add_body(e.id, e.pos, e.face, int(e.look), parent)
		out.append(e.id)
	return out


## The living of the last visit, by id.
static func living(runner: MissionRunner) -> Dictionary:
	var out := {}
	for e in recall(runner).get("living", []):
		out[e.id] = e
	return out
