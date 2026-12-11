# Level components

Reusable objects of the level. A room scene holds instances of these; see
`docs/LEVEL_EDITING.md` for how to use them.

| Scene | What it is | Set on the instance |
|---|---|---|
| `door.tscn` | Hinged steel door (hinge at the origin, leaf along +X) | `locked`, `lock_reason` |
| `terminal_wall.tscn`, `terminal_desk.tscn` | Readable log terminal, wall-mounted or on a desk stand | `title`, `lines` |
| `room_breaker.tscn` | Wall panel that cuts a room's lights | `room` |
| `main_breaker.tscn` | Main breaker lever (hold to close) | `designation`, `prompt`, `hold_time` |
| `lockdown_panel.tscn`, `lift_panel.tscn` | Hold-to-use panels | `prompt`, `hold_time`, `active` |
| `ammo_cache.tscn` | Ammunition cache with a limited stock | `cache_name`, `rifle`, `pistol`, `rifle_max`, `pistol_max` |
| `capacitor_stack.tscn` | Destructible capacitor stack | `hp` |
| `blast_door.tscn` | Sliding blast door, opened by the mission | `slide` |
| `steam_valve.tscn` | Steam purge valve | `room`, `center`, `volume` (the fog volume it fills) |
| `relay_console.tscn` | The uplink console | `powered`, `unpowered_text` |
| `armory_case.tscn` | Loadout case at the insertion point | nothing |
| `highbay_light.tscn` | High-bay lamp with a spot light | `room`; the light inside |
| `troffer_light.tscn` | Ceiling panel lamp with a spot light | `room`; the light inside |
| `globe_lamp.tscn` | Bulkhead globe lamp with an omni light | `room`; the light inside |
| `wall_lamp.tscn` | Globe lamp on a wall bracket | `room`; the light and the bracket inside |

Each scene was written from the first object of its kind that the original
level code built, with its script properties reset to their defaults. Objects
that keep state across a checkpoint implement `save_state()` and
`load_state()` in their script (doors, hold panels, breakers, the console,
the blast door, capacitor stacks, ammunition caches); `Level.save_components()`
collects them.

Do not store packed arrays (`PackedStringArray` and the like) in a component
script's exported or stored variables: an export loses them. Use typed arrays.
