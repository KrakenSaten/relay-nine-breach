class_name OutbreakPickup
extends StaticBody3D
## SILENT OUTBREAK: something the player can take: rounds, the suppressor,
## a bottle, a bandage pack, the lift key. Counts only: no inventory grid.
## Taking it makes a little noise (tier 1-2). A level station: the mission
## listens to `taken` (MissionDef trigger "station signal").

signal taken

## "pistol" (amount = rounds in it), "ammo", "suppressor", "bottle", "meds", "key"
@export var item := "ammo"
@export var amount := 1
@export var prompt_text := ""
@export var noise_tier := 1.4

var done := false


func _ready() -> void:
	collision_layer = 1 << 4
	collision_mask = 0


func get_prompt(_p: Node) -> String:
	if done:
		return ""
	if prompt_text != "":
		return prompt_text
	match item:
		"pistol":
			return "[F] TAKE THE PISTOL"
		"ammo":
			return "[F] TAKE %d ROUNDS" % amount
		"suppressor":
			return "[F] TAKE THE SUPPRESSOR AND ROUNDS"
		"bottle":
			return "[F] TAKE BOTTLE"
		"meds":
			return "[F] TAKE BANDAGES"
		"key":
			return "[F] TAKE THE LIFT KEY"
	return "[F] TAKE"


func interact(p: Node3D) -> void:
	if done:
		return
	var pl := p as Player
	if pl == null or pl.tools == null:
		return
	var kit: OutbreakKit = pl.tools
	match item:
		"pistol":
			var rounds0 := maxi(1, amount + int(Difficulty.cur().get("bonus_rounds", 0)) / 2)
			kit.take_pistol(rounds0)
			Game.say("P-12 DUTY PISTOL      %d ROUNDS LEFT IN IT" % rounds0, 4.0)
		"ammo":
			var w := pl.weapons[0]
			w.reserve += amount
			w.ammo_changed.emit()
			Game.say("+%d ROUNDS" % amount, 1.5)
		"suppressor":
			kit.suppressor_found = true
			var w2 := pl.weapons[0]
			var rounds := maxi(0, amount + int(Difficulty.cur().get("bonus_rounds", 0)))
			w2.reserve += rounds
			w2.ammo_changed.emit()
			if kit.pistol_found:
				Game.say("SUPPRESSOR  +%d ROUNDS      HOLD %s TO FIT IT" % [rounds, Settings.prompt("fire_mode")], 4.0)
			else:
				Game.say("A SUPPRESSOR AND %d ROUNDS  -  FOR A PISTOL YOU DO NOT HAVE YET" % rounds, 4.0)
		"bottle":
			kit.bottles += amount
			Game.say("BOTTLE      [G] THROW", 2.0)
		"meds":
			kit.meds += amount
			Game.say("BANDAGES      HOLD [B] TO USE", 2.5)
		"key":
			kit.key_found = true
			Game.say("FREIGHT LIFT 2 KEY", 2.0)
	kit.changed.emit()
	Sfx.play_local("so_pickup_ammo" if item in ["ammo", "suppressor", "pistol"] else "so_pickup_item", -4.0, 0.06)
	if item in ["pistol", "suppressor"]:
		Sfx.play_local("so_discovery", -8.0, 0.0)
	Game.emit_noise(global_position, 2.5, p, "handling", noise_tier)
	_set_done(true)
	taken.emit()


func _set_done(v: bool) -> void:
	done = v
	visible = not v
	collision_layer = 0 if v else 1 << 4


func save_state() -> Dictionary:
	return {"done": done}


func load_state(s: Dictionary) -> void:
	_set_done(bool(s.get("done", false)))
