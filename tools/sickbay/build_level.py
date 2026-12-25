# Writes the scenes of the sick bay, the floor between the surface station and Substation 9-B:
# scenes/levels/sickbay/*.tscn. Python standard library only.
#
#   python -I tools/sickbay/build_level.py
#
# It gave the level its first shape. THE SCENES ARE THE SOURCE from then on: running this
# again replaces them, with every edit made in the Godot editor.
#
# The building blocks (Scene, Room, the props of Substation 9-B) are those of
# tools/surface/build_level.py, taken from its first part.
import json, os

KIT = open("tools/surface/build_level.py", encoding="utf-8").read().split("# ================================================================== the rooms")[0]
exec(compile(KIT, "tools/surface/build_level.py", "exec"))
OUT = "scenes/levels/sickbay/"
os.makedirs(OUT + "rooms", exist_ok=True)
M.update(linen=OWN + "linen.tres", red=OWN + "blanket_red.tres", wood=OWN + "kit_wood.tres", enamel=OWN + "kit_enamel.tres", bed=OWN + "kit_steel.tres")
GEN = "assets/models/generated/%s.glb"


def item(room, name, at, yaw=0, size=None, surface="metal"):
    """A generated object (docs/SOURCES_MODELS_GENERATED.md). size: it is walked around."""
    n = room.node("Item_" + name, None, "Fixtures", "transform = " + xf((at[0], at[1] - .004, at[2]), yaw), inst=GEN % name)
    if size:
        room.solid((at[0], at[1] + size[1] / 2, at[2]), size, surface, yaw, name=n.split("/")[-1] + "_Collider")


SHELF = (.43, .92, 1.41)


def rack(room, at, yaw, load, collide=None):
    """A rack with things on it. load: (shelf 0..2, along -0.4..0.4, what, turn); a name of LIB or of a generated object."""
    room.prop("worn_metal_rack", at, yaw)
    r = math.radians(yaw)
    for shelf, u, what, turn in load:
        p = (at[0] + u * math.cos(r), at[1] + SHELF[shelf] + .004, at[2] - u * math.sin(r))
        if what in LIB:
            room.prop(what, p, yaw + turn, "Fixtures", collide=False)
        else:
            item(room, what, p, yaw + turn)


def cot(room, x, z, head=1, red=False, made=True):
    """A camp bed along z. head: which end the pillow is at. Low enough to be stepped onto, so it is walked around."""
    for dx in (-.4, .4):
        room.box((x + dx - .02, .30, z - .98), (x + dx + .02, .34, z + .98), "bed", "metal", collide=False)
        for dz in (-.85, .85):
            room.box((x + dx - .02, 0, z + dz - .02), (x + dx + .02, .30, z + dz + .02), "bed", "metal", collide=False, shadow=False)
    room.box((x - .39, .33, z - .96), (x + .39, .42, z + .96), "linen", collide=False)
    if made:
        room.box((x - .415, .36, z - .96 + (.0 if head > 0 else .55)), (x + .415, .455, z + .96 - (.55 if head > 0 else .0)), "red" if red else "blanket", collide=False)
    room.box((x - .24, .42, z + head * .78 - .15), (x + .24, .51, z + head * .78 + .15), "linen", collide=False)
    room.solid((x, .23, z), (.84, .46, 1.96), "concrete", name="Cot", extra="metadata/no_mantle = true")


def sheet(room, axis, at, a, b, top=2.1, foot=.35):
    """A bed sheet hung up as a screen: it stops the eye, and a body."""
    P = (lambda u, y, o: (u, y, at + o)) if axis == "x" else (lambda u, y, o: (at + o, y, u))
    room.box(P(a, foot, -.012), P(b, top, .012), "linen", surface="concrete", no_mantle=True)
    room.box(P(a - .05, top, -.02), P(b + .05, top + .035, .02), "bed", collide=False)
    for u in (a - .03, b + .03):
        room.box(P(u - .02, 0, -.02), P(u + .02, top + .03, .02), "bed", collide=False)


def quilt(room, axis, at, u, side, w=1.5, y0=.55, y1=2.15, red=False):
    """A blanket nailed to the wall to take the sound. side: which way it faces."""
    P = (lambda q, y, o: (q, y, at + side * o)) if axis == "x" else (lambda q, y, o: (at + side * o, y, q))
    room.box(P(u - w / 2, y0, .15), P(u + w / 2, y1, .20), "red" if red else "blanket", collide=False, shadow=False)


# ================================================================== the rooms
# x to the east, z to the south. The passage runs along z -3..0; the lift hall, the store and the
# plant lie south of it, the sick bay, the laboratory and the doctor north.
a = Room("lobby", (0, -1, 0, 12, 7.6, 10), 0, "Rev_Dock")
a.box((-.15, -.3, -.15), (12.15, 0, 10.15), "painted")
a.box((-.15, 6.2, -.15), (12.15, 6.5, 10.15), "ceiling", "metal")
a.wall("x", 0, -.15, 12.15, 6.2, [(6, 1.5, 2.2)])
a.wall("x", 10, -.15, 12.15, 6.2)
a.wall("z", 0, .15, 9.85, 6.2)
a.wall("z", 12, .15, 9.85, 6.2, [(4, 1.5, 2.2)])
a.door("L1", "x", 0, 6)
a.door("L8", "z", 12, 4)
a.prop("freight_lift", (6, 0, 8), 180, "Fixtures")
a.solid((6, 1.2, 8), (4.1, 2.4, 3.7), "metal", name="LiftCage", extra="metadata/no_mantle = true")
a.box((3.4, .002, 5.55), (8.6, .009, 5.7), "hazard", collide=False, shadow=False)
a.comp("LiftPanel", "lift_panel", (.15, 0, 4.6), 90, "station/lift", prompt="[HOLD F] TAKE THE LIFT ON DOWN", hold_time=1.5, active=False)
a.prop("pallet_stack", (10.6, 0, 8.9), 0)
a.prop("crate", (1.0, 0, 8.6), 90)
a.prop("cardboard_bo", (1.0, .8, 8.5), 20, collide=False)
a.prop("hand_truck", (11.3, 0, 7.0), 270)
a.prop("fire_hose_cabinet", (.15, 1.2, 2.2), 90, "Fixtures")
for z in (2.4, 5.2):
    for x in (2.1, 6.1, 9.9):
        a.prop("ibeam", (x, 5.95, z), 0, "Fixtures")
a.comp("TerminalDesk", "terminal_wall", (9.0, 1.35, .22), 180, title="LIFT LOG", lines=lines(
    "DAY 1, 22:40: Four up from 9-B with a fever. To the sick bay.",
    "DAY 1, 23:55: Seven more. The doctor wants quiet up here.",
    "DAY 2, 03:10: Lift fuse pulled, doctor's orders. Nobody rides until this is over."))
item(a, "extinguisher", (11.68, 0, 2.6), 270)
item(a, "storm_lantern", (1.05, .8, 9.0), 30)
a.lamp("highbay", (6.0, 5.35, 3.0), light_energy=5.0, spot_range=9.0)
a.lamp("wall", (.42, 3.0, 7.2), "", 0, light_energy=.8)
a.sign("LEVEL 1  ·  SICK BAY", (6, 4.4, .17), 0, 100, .005)
a.sign("FREIGHT LIFT 2", (6, 5.0, 6.05), 180, 60)
a.sign("STORE", (11.83, 2.5, 4), 270, 44)
a.sign("SPEAK QUIETLY", (6, 2.55, .17), 0, 40, .004, (.8, .2, .12))
a.decal("tire_marks_1", (6.4, .05, 3.6), (4.0, 4.0), 70)
a.decal("floor_scuffs_1", (6.0, .05, 1.6), (3, 3), 10)
a.decal("oil_stain_1", (9.6, .05, 6.4), (1.6, 1.6), 30)
a.decal("grime_streak_1", (2.2, 4.2, .16), (1.5, 3.0), 0, True)
a.decal("grime_streak_2", (.16, 4.0, 3.4), (1.5, 3.2), 90, True)
a.decal("cracks_1", (11.84, 2.6, 7.6), (1.8, 1.8), 270, True)
a.decal("stencil_lift_2", (6, .05, 4.9), (2.4, 1.0))
quilt(a, "x", 0, 3.6, 1)

# The passage. Blankets on its walls: whoever was still well tried to keep it quiet.
h = Room("hallway", (0, -1, -3, 28, 4.4, 3), 1, "Rev_Small")
h.box((-.15, -.3, -3.15), (28.15, 0, -.15), "office")
h.box((-.15, 3, -2.85), (28.15, 3.3, -.15), "tiles")
h.wall("z", 0, -2.85, -.15, 3.2)
h.wall("z", 28, -2.85, -.15, 3.2)
for u, side, at, red in ((2.6, 1, -3, False), (9.4, 1, -3, True), (12.4, 1, -3, False), (20.6, 1, -3, False), (3.0, -1, 0, False), (9.8, -1, 0, False), (18.9, -1, 0, True), (26.4, -1, 0, False)):
    quilt(h, "x", at, u, side, red=red)
quilt(h, "z", 28, -1.5, -1, 2.0)
h.prop("cable_tray", (4, 2.5, -.5), 0, "Fixtures")
h.prop("cable_tray", (12, 2.5, -.5), 0, "Fixtures")
h.prop("cable_tray", (20, 2.5, -.5), 0, "Fixtures")
h.prop("SchoolChair_", (8.0, 0, -2.45), 10)
h.prop("SchoolChair_", (13.6, 0, -2.4), 350)
h.prop("cardboard_bo", (1.0, 0, -.7), 20, surface="concrete")
h.prop("cardboard_bo", (27.3, 0, -2.3), 70, surface="concrete")
item(h, "dead_plant", (27.4, 0, -.6), 40)
item(h, "winter_boots", (4.6, 0, -2.62), 0)
for x, e_ in ((3.0, 1.0), (15.5, 1.1), (25.5, .9)):
    h.lamp("globe", (x, 2.8, -1.5), light_energy=e_, omni_range=5.0, shadow_enabled="true" if x == 15.5 else "false")
h.sign("SICK BAY", (6, 2.45, -2.83), 0, 44)
h.sign("LABORATORY", (16.5, 2.45, -2.83), 0, 40)
h.sign("DOCTOR", (24.5, 2.45, -2.83), 0, 40)
h.sign("LIFT", (6, 2.45, -.17), 180, 44)
h.sign("STORE", (15.5, 2.45, -.17), 180, 40)
h.sign("PLANT", (23.5, 2.45, -.17), 180, 40)
h.sign("DO NOT KNOCK", (6.0, 1.75, -2.82), 0, 30, .0035, (.8, .2, .12))
h.decal("floor_scuffs_1", (6.0, .05, -1.5), (2.6, 2.6), 30)
h.decal("floor_scuffs_1", (16.5, .05, -1.5), (2.6, 2.6), 80)
h.decal("blood_smear_1", (10.6, .05, -1.7), (1.0, 2.6), 90, fade=.75, tint=(.6, .45, .4))
h.decal("puddle_1", (21.6, .05, -1.2), (1.5, 1.2), 40)
h.decal("grime_streak_2", (27.84, 1.9, -.7), (1.0, 2.2), 270, True)

# The sick bay itself: ten camp beds, bed sheets hung up between them, one lamp.
w = Room("ward", (0, -1, -12, 12, 4.6, 9), 2, "Rev_Small")
w.box((-.15, -.3, -12.15), (12.15, 0, -3.15), "office")
w.box((-.15, 3.2, -11.85), (12.15, 3.5, -3.15), "tiles")
w.wall("x", -3, -.15, 12.15, 3.4, [(6, 1.5, 2.2)])
w.wall("x", -12, -.15, 12.15, 3.4)
w.wall("z", 0, -11.85, -3.15, 3.4)
w.wall("z", 12, -11.85, -3.15, 3.4, [(-8, 1.5, 2.2)])
w.door("L2", "x", -3, 6)
w.door("L7", "z", 12, -8)
for i, (x, z, head) in enumerate(((1.0, -4.5, 1), (3.0, -4.5, 1), (9.2, -4.5, 1), (11.0, -4.5, 1), (1.0, -10.6, -1), (3.0, -10.6, -1), (5.0, -10.6, -1), (8.8, -10.6, -1), (10.8, -10.6, -1))):
    cot(w, x, z, head, red=i in (2, 6), made=i not in (1, 7))
sheet(w, "z", 2.0, -5.5, -3.6)
sheet(w, "z", 10.1, -5.5, -3.6)
sheet(w, "z", 4.0, -11.6, -9.6)
sheet(w, "x", -7.6, 1.2, 3.4)
sheet(w, "x", -7.4, 7.6, 9.4)
w.prop("metal_office_desk", (7.0, 0, -11.35), 0)
item(w, "aid_kit", (6.4, .788, -11.4), 10)
item(w, "desk_lamp", (7.7, .788, -11.45), 330)
item(w, "kettle", (5.2, 0, -7.0), 60)
item(w, "record_player", (.45, 0, -7.4), 90)
w.prop("SchoolChair_", (7.0, 0, -10.3), 190)
w.prop("SchoolChair_", (4.1, 0, -4.2), 160)
w.comp("TerminalDesk", "terminal_wall", (9.8, 1.35, -11.78), 180, title="WARD LIST", lines=lines(
    "BED 1 TO 9: ASLEEP.", "They wake if you talk. They wake if you drop a spoon. Take your shoes off.", "The night nurse has not come out of the store."))
w.lamp("globe", (7.0, 2.9, -10.6), "", light_energy=.55, omni_range=4.0)
for u, red in ((2.4, False), (9.6, False)):
    quilt(w, "x", -3, u, -1, red=red)
quilt(w, "z", 0, -7.6, 1, 2.2, red=True)
w.sign("QUIET", (6, 2.45, -3.17), 180, 60, .004, (.8, .2, .12))
w.decal("blood_pool_1", (3.6, .05, -6.4), (1.3, 1.3), 40, fade=.8, tint=(.55, .42, .38))
w.decal("blood_smear_1", (6.2, .05, -4.6), (1.0, 2.4), 10, fade=.7, tint=(.55, .42, .38))
w.decal("blood_hand_1", (11.84, 1.3, -6.6), (.35, .35), 270, True, .2, fade=.8, tint=(.55, .42, .38))
w.decal("grime_streak_1", (3.6, 2.2, -11.84), (1.2, 2.0), 0, True)
w.decal("floor_scuffs_1", (6.0, .05, -7.8), (3.0, 3.0), 45)

# The laboratory: they looked for an answer in here, for two days.
b = Room("lab", (12, -1, -12, 9, 4.6, 9), 3, "Rev_Small")
b.box((12.15, -.3, -12.15), (21.15, 0, -3.15), "epoxy")
b.box((12.15, 3.2, -11.85), (21.15, 3.5, -3.15), "tiles")
b.wall("x", -3, 12.15, 21.15, 3.4, [(16.5, 1.5, 2.2)], mat="block")
b.wall("x", -12, 12.15, 21.15, 3.4, mat="block")
b.wall("z", 21, -11.85, -3.15, 3.4, mat="block")
b.door("L3", "x", -3, 16.5)
for x in (15.6, 19.3):        # 2026-12-25: clear of the swing of L7 (1.42 m)
    b.prop("metal_office_desk", (x, 0, -7.4), 0)
    b.prop("metal_office_desk", (x, 0, -8.36), 180)
item(b, "microscope", (15.1, .788, -7.4), 20)
item(b, "tape_recorder", (19.8, .788, -7.3), 340)
item(b, "crt_terminal", (18.9, .788, -8.4), 180)
item(b, "old_fridge", (12.75, 0, -4.2), 90, (.62, .86, .67))
item(b, "gas_cylinder", (20.55, 0, -11.4), 300, (.36, .95, .36))
b.prop("instrument_rack", (20.55, 0, -5.0), 270)
b.prop("instrument_rack", (20.55, 0, -5.85), 270)
rack(b, (13.4, 0, -11.45), 0, ((0, -.2, "cardboard_bo", 6), (0, .22, "cardboard_bo", 350), (1, 0, "microscope", 30), (2, .1, "cardboard_bo", 4)))
b.prop("whiteboard", (16.6, 1.75, -11.84), 0, "Fixtures")
b.prop("office_chair", (15.7, 0, -6.3), 200)
b.prop("office_chair", (19.1, 0, -9.5), 30)
b.comp("TerminalDesk", "terminal_wall", (19.0, 1.35, -11.78), 180, title="LAB NOTES", lines=lines(
    "SAMPLE 9: No growth.", "SAMPLE 14: No growth. It is not in the blood, and not in the water.", "SAMPLE 22: My own. No growth. I have a fever."))
b.lamp("troffer", (16.5, 3.18, -7.8), light_energy=1.6)
b.decal("puddle_1", (16.6, .05, -10.2), (1.6, 1.3), 20)
b.decal("cracks_1", (20.84, 1.9, -8.8), (1.5, 1.5), 270, True)
b.decal("floor_scuffs_1", (16.5, .05, -5.0), (3.0, 3.0), 0)
quilt(b, "x", -3, 14.0, -1)

# The doctor's office.
d = Room("doctor", (21, -1, -9, 7, 4.4, 6), 4, "Rev_Small")
d.box((21.15, -.3, -9.15), (28.15, 0, -3.15), "office")
d.box((21.15, 3, -8.85), (28.15, 3.3, -3.15), "tiles")
d.wall("x", -3, 21.15, 28.15, 3.4, [(24.5, 1.5, 2.2)])
d.wall("x", -9, 21.15, 28.15, 3.2)
d.wall("z", 28, -8.85, -3.15, 3.2)
d.door("L4", "x", -3, 24.5)
d.prop("metal_office_desk", (24.6, 0, -8.3), 0)
d.prop("office_chair", (24.4, 0, -7.2), 170)
item(d, "typewriter", (24.2, .788, -8.25), 10)
item(d, "field_phone", (25.3, .788, -8.3), 340)
item(d, "armchair", (27.2, 0, -7.9), 300, (.74, .6, .74), "concrete")
item(d, "toy_bear", (27.15, .42, -7.95), 300)
d.prop("locker", (21.45, 0, -7.4), 90)
d.prop("locker", (21.45, 0, -6.88), 90)
cot(d, 27.45, -4.6, 1)
d.comp("DoctorLog", "terminal_wall", (24.6, 1.35, -8.78), 180, "station/doctor_log", title="DOCTOR'S LOG", lines=lines(
    "DAY 1: Eleven now. High fever, a pulse I can hardly find, and still they breathe.",
    "DAY 2: Sound is what wakes them. We have hung up blankets and taken the phones off.",
    "I pulled the lift fuse. It is on the tray in the sick bay, by the far wall. It goes back in the box in the plant room. Go quietly."))
d.comp("AmmoCache", "ammo_cache", (22.0, 0, -4.2), 90, "ex/caches/0", "Static", cache_name="PISTOL CASE", rifle=0, rifle_max=0, pistol=6, pistol_max=6)
d.lamp("globe", (24.5, 2.8, -6.0), light_energy=1.1, omni_range=5.0)
d.decal("floor_scuffs_1", (24.5, .05, -5.4), (2.4, 2.4), 60)
d.decal("blood_smear_1", (26.4, .05, -6.0), (.8, 2.0), 60, fade=.7, tint=(.55, .42, .38))

# The store: a way round, past the lift hall.
s = Room("store", (12, -1, 0, 7, 4.4, 7), 5, "Rev_Small")
s.box((12.15, -.3, -.15), (18.85, 0, 7.15), "painted")
s.box((12.15, 3, .15), (18.85, 3.3, 7.15), "ceiling", "metal")
s.wall("x", 0, 12.15, 18.85, 3.2, [(15.5, 1.5, 2.2)], mat="block")
s.wall("x", 7, 12.15, 18.85, 3.2, mat="block")
s.door("L5", "x", 0, 15.5)
# The telephones of the whole station, taken down and put away.
rack(s, (18.4, 0, 1.6), 270, ((1, -.3, "field_phone", 8), (1, .02, "field_phone", 350), (1, .32, "field_phone", 14), (2, -.2, "field_phone", 4), (2, .16, "field_phone", 340), (0, .1, "cardboard_bo", 20)))
rack(s, (18.4, 0, 2.6), 270, ((0, -.18, "cardboard_bo", 5), (0, .24, "cardboard_bo", 12), (1, .1, "toolbox", 0), (2, -.1, "cardboard_bo", 355)))
rack(s, (14.6, 0, 6.6), 180, ((0, 0, "cardboard_bo", 10), (1, -.2, "storm_lantern", 30), (1, .2, "kettle", 80), (2, .1, "cardboard_bo", 2)))
rack(s, (15.6, 0, 6.6), 180, ((0, -.2, "cardboard_bo", 350), (1, .05, "aid_kit", 12), (2, -.15, "cardboard_bo", 8), (2, .26, "storm_lantern", 0)))
s.prop("pallet_boxes", (17.9, 0, 5.9), 90)
s.prop("crate", (12.9, 0, 6.2), 0)
s.prop("crate", (13.0, .8, 6.2), 8)
s.prop("cardboard_bo", (17.0, 0, 6.5), 30, surface="concrete")
item(s, "backpack", (12.6, 0, .75), 60)
item(s, "snow_shovel", (12.42, 0, 5.2), 0)
s.lamp("globe", (15.4, 2.8, 3.6), light_energy=.9, omni_range=5.0)
s.sign("LIFT", (12.17, 2.5, 4), 90, 40)
s.decal("puddle_1", (15.0, .05, 3.4), (1.7, 1.4), 70)
s.decal("blood_pool_2", (16.6, .05, 4.6), (1.2, 1.2), 10, fade=.85, tint=(.55, .42, .38))
s.decal("grime_streak_2", (15.6, 1.9, 6.84), (1.4, 2.2), 180, True)

# The plant: heating, and the supply of the lift.
p = Room("plant", (19, -1, 0, 9, 5.6, 9), 6, "Rev_Servers")
p.box((18.85, -.3, -.15), (28.15, 0, 9.15), "epoxy")
p.box((18.85, 4.2, -.15), (28.15, 4.5, 9.15), "ceiling", "metal")
p.wall("x", 0, 18.85, 28.15, 4.4, [(23.5, 1.5, 2.2)], mat="block")
p.wall("x", 9, 18.85, 28.15, 4.4, mat="block")
p.wall("z", 19, .15, 8.85, 4.4, mat="block")
p.wall("z", 28, .15, 8.85, 4.4, mat="block")
p.door("L6", "x", 0, 23.5)
p.prop("cooling_pump", (23.4, 0, 5.0), 0)
p.prop("relay_cabinet", (19.5, 0, 2.2), 90)
p.prop("relay_cabinet", (19.5, 0, 3.45), 90)
p.prop("pipe_manifold", (23.5, 1.6, 8.6), 180, "Fixtures")
p.solid((23.5, 1.4, 8.5), (8.0, 2.8, .7), "metal", name="Manifold", extra="metadata/no_mantle = true")
p.prop("barrel", (27.4, 0, 7.6))
p.prop("barrel", (26.8, 0, 7.75))
p.prop("metal_tool_chest", (19.45, 0, 6.6), 90)
item(p, "workbench", (27.45, 0, 1.6), 270, (1.04, .92, .7), "concrete")
item(p, "oil_can", (27.4, .92, 1.9), 200)
item(p, "work_lamp", (19.6, 0, 7.6), 60)
item(p, "fan_heater", (20.4, 0, .75), 0, (.45, .52, .42))
p.comp("FuseBox", "main_breaker", (27.85, 0, 4.4), 270, "station/fuse_box", designation="LIFT", prompt="[HOLD F] PUT THE FUSE BACK", hold_time=2.0, active=False)
p.lamp("highbay", (23.5, 3.75, 2.6), light_energy=3.2, spot_range=7.0)
p.lamp("wall", (27.58, 2.7, 4.4), "", 180, light_energy=.8)
p.sign("FREIGHT LIFT 2  ·  SUPPLY", (27.83, 2.35, 4.4), 270, 34)
p.decal("oil_stain_1", (22.0, .05, 3.4), (1.7, 1.7), 0)
p.decal("oil_stain_2", (25.4, .05, 6.6), (1.4, 1.4), 80)
p.decal("grime_streak_1", (19.16, 3.0, 5.4), (1.4, 2.6), 90, True)

ROOMS = [a, h, w, b, d, s, p]
for room in ROOMS:
    room.save("rooms/%s.tscn" % room.name)

# ================================================================== the level
L = Scene("Level", "scripts/level/baked_level.gd", ('nav_source_group = "level_nav_source"', 'ambience_loop = "ambience_facility"', "ambience_db = -24.0"))
L.node("NavRegion", "NavigationRegion3D", ".")
L.node("Dynamic", "Node3D", ".")
for room in ROOMS:
    L.node(room.name, None, ".", inst=OUT + "rooms/%s.tscn" % room.name)
for grp in ("Markers", "Cover", "Spawns", "Ambience"):
    L.node(grp, "Node3D", ".")
marker, spawn, bed = (L.res("Script", "scripts/level/components/%s.gd" % n) for n in ("level_marker", "spawn_point", "audio_bed"))


def mark(name, i, at, yaw=0, data=None):
    L.node(name, "Marker3D", "Markers", "transform = " + xf(at, yaw), "script = " + marker, 'id = "%s"' % i, "data = " + data if data else "")


mark("PlayerStart", "player_start", (6, .05, 5.0))
mark("Extraction", "extraction", (6, 0, 5.0))
mark("Fuse", "fuse", (7.05, .788, -11.3), 20)
mark("RespawnPassage", "respawn/passage", (24.5, .05, -5.0), 180)
for i, at in enumerate(((10.2, 0, .45), (13.9, 0, -2.6), (18.9, .788, -7.45), (22.0, 0, -8.5), (13.6, 0, .5), (27.4, .92, 1.25))):
    mark("Bottle%d" % i, "bottle/%d" % i, at)
mark("Dust0", "dust/0", (6, 1.7, -7.5), 0, '{\n"amount": 60,\n"size": Vector3(11, 2.8, 8)\n}')
# Who was brought here, and who looked after them. A sleeper lies until something wakes it.
POSTS = (("ward/1", (2.0, 0, -6.3), (1, 0, 0), "sleeper"), ("ward/2", (4.6, 0, -8.3), (0, 0, 1), "sleeper"), ("ward/3", (9.0, 0, -6.3), (-1, 0, 0), "sleeper"), ("ward/4", (10.9, 0, -8.4), (0, 0, 1), "sleeper"),
         ("ward/5", (2.2, 0, -8.9), (1, 0, 0), "sleeper"), ("ward/6", (8.4, 0, -8.6), (-1, 0, 0), "sleeper"), ("ward/7", (6.8, 0, -5.6), (0, 0, 1), "wanderer"),
         ("lab/1", (16.6, 0, -9.8), (0, 0, 1), "wanderer"), ("lab/2", (13.6, 0, -5.6), (0, 0, -1), "sleeper"), ("hallway/1", (19.0, 0, -1.6), (-1, 0, 0), "wanderer"),
         ("store/1", (16.4, 0, 3.8), (0, 0, -1), "sleeper"), ("plant/1", (25.6, 0, 2.9), (0, 0, 1), "sleeper"), ("plant/2", (21.0, 0, 7.0), (1, 0, 0), "wanderer"))
for i, at, face, group in POSTS:
    L.node("Infected_" + i.replace("/", "_"), "Marker3D", "Spawns", "transform = " + xf(at), "script = " + spawn, 'id = "%s"' % i, "facing = " + v3(face), 'group = "%s"' % group)
for room, stream, at, db, detail, ddb, life, gap in (
        ("lobby", "ambience_dock", (6, 3, 5), -17, "air_vent_loop", -19, "creak,drip,relay", 14), ("hallway", "electric_buzz_loop", (14, 2.6, -1.5), -22, "air_vent_loop", -18, "creak,vent,relay", 16),
        ("ward", "air_vent_loop", (6, 2.8, -7.5), -17, "", 0, "creak,drip,grit", 18), ("lab", "electric_buzz_loop", (16.5, 2.8, -7.5), -20, "fridge_loop", -24, "relay,vent,drip", 14),
        ("doctor", "air_office_loop", (24.5, 2.6, -6), -17, "", 0, "creak,relay", 18), ("store", "air_vent_loop", (15.5, 2.6, 3.5), -19, "", 0, "drip,creak,grit", 13),
        ("plant", "ambience_pump", (23.5, 2, 5), -16, "electric_buzz_loop", -22, "pipe,drip,relay", 10)):
    L.node("Bed_" + room, "Marker3D", "Ambience", "transform = " + xf(at), "script = " + bed, 'room = "%s"' % room, 'stream = "%s"' % stream, "volume_db = %g" % db,
           'detail = "%s"' % detail if detail else "", "detail_db = %g" % ddb if detail else "", 'life = "%s"' % life, "life_gap = %g" % gap)
L.save("sickbay.tscn")
print("rooms:", ", ".join("%s %d nodes" % (r_.name, len(r_.nodes)) for r_ in ROOMS), "| infected:", len(POSTS))
