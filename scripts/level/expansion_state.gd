class_name ExpansionState
extends RefCounted
## Mission objects of the M4 facility expansion and the few things done with
## them at run time. The mission reads these fields in every mode: the
## procedural Expansion fills them while it builds, a baked level fills them
## from its scenes.

var level: Level
# Mission objects (read by Mission)
var lockdown_panel: M4Objects.HoldStation
var lockdown_label: Label3D
var lockdown_screen: MeshInstance3D
var breakers: Array = []
var capacitors: Array = []
var blast_door: M4Objects.BlastDoor
var steam_valve: M4Objects.SteamValve
var lift_panel: M4Objects.HoldStation
var caches: Array = []   # M4Objects.AmmoCache, in mission order
var core_center := Vector3(22.0, 0.0, -52.0)
var core_glow: OmniLight3D
var core_array: Node3D
var emergency_lights: Array = []   # [OmniLight3D, MeshInstance3D]
var alarm_points: Array = [Vector3(20.0, 6.0, -14.0), Vector3(7.5, 3.0, -15.0), Vector3(15.0, 3.0, -32.0), Vector3(41.0, 7.0, -16.0), Vector3(-15.0, 6.0, -16.0), Vector3(8.0, 4.5, 7.0)]


func _init(lvl: Level) -> void:
	level = lvl


## Red emergency beacon: dark until Mission switches emergency lighting on.
## `mount`: distance from the beacon to the wall face behind it; a steel
## shelf bracket carries the beacon there (they used to hover off the walls).
func emergency(pos: Vector3, facing := Vector3.ZERO, shadow := false, mount := 0.0) -> void:
	var l: Light3D
	if facing != Vector3.ZERO:
		var sl := SpotLight3D.new()
		sl.spot_range = 9.0
		sl.spot_angle = 82.0
		sl.spot_attenuation = 1.2
		sl.spot_angle_attenuation = 0.6
		l = sl
	else:
		var ol := OmniLight3D.new()
		ol.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
		ol.omni_range = 9.0
		ol.omni_attenuation = 1.2
		l = ol
	l.light_color = Color(1.0, 0.1, 0.04)
	l.light_energy = 0.0
	l.shadow_enabled = shadow
	l.light_volumetric_fog_energy = 1.5
	l.visible = false
	level.add_child(l)
	l.position = pos
	if facing != Vector3.ZERO:
		l.look_at(pos + facing, Vector3.UP)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.07
	cm.bottom_radius = 0.09
	cm.height = 0.16
	mi.mesh = cm
	mi.material_override = MatLib.flat(Color(0.35, 0.05, 0.03), 0.0, 0.4)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	level.add_child(mi)
	mi.position = pos + Vector3(0, 0.1, 0)
	if facing != Vector3.ZERO and mount > 0.05:
		var steel := MatLib.flat(Color(0.13, 0.135, 0.14), 0.8, 0.45)
		var t := Vector3(-facing.z, 0, facing.x)
		var wall := pos - facing * mount
		level.box(wall - t * 0.06 + Vector3(0, -0.01, 0), pos + facing * 0.09 + t * 0.06 + Vector3(0, 0.02, 0), steel, "metal", false, null, false)
		level.box(wall - t * 0.07 + Vector3(0, -0.14, 0), wall + t * 0.07 + facing * 0.02 + Vector3(0, 0.02, 0), steel, "metal", false, null, false)
		level.box(wall + Vector3(0, -0.13, 0) - t * 0.008, pos + facing * 0.02 + Vector3(0, -0.01, 0) + t * 0.008, steel, "metal", false, null, false)
	emergency_lights.append([l, mi])


func set_lockdown_released() -> void:
	lockdown_label.text = "CONTROL WING\nLOCKDOWN RELEASED"
	lockdown_label.modulate = Color(0.6, 1.0, 0.7)
	lockdown_screen.material_override = MatLib.flat(Color(0.01, 0.05, 0.02), 0.0, 0.3, Color(0.2, 1.0, 0.4), 1.4)


func _on_steam() -> void:
	Game.obscure_room("pump", 22.0)
	steam_valve.cooldown = 45.0
	Sfx.play_3d("robot_hydraulic_hiss" if ResourceLoader.exists("res://assets/audio/robot_hydraulic_hiss_0.wav") else "door_breach", steam_valve.global_position + Vector3.UP * 1.4, 6.0, 0.0, 14.0)
	Game.emit_noise(steam_valve.global_position, 14.0, Game.player)
	Game.say("STEAM PURGE: pump hall visibility near zero for about 20 s", 3.0)
