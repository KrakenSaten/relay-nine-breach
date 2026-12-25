# Writes the scenes of the surface station: scenes/levels/surface_station/*.tscn, its
# room scenes and the mission's places. Python standard library only.
#
#   python -I tools/surface/build_level.py
#
# It gave the level its first shape. THE SCENES ARE THE SOURCE from then on: running
# this again replaces them, with every edit made in the Godot editor.
#
# Props are taken as Substation 9-B uses them (mesh files and materials), so both
# levels look like one facility.
import glob, json, math, os, re, struct, zlib

SUB = "scenes/levels/substation_9b/"
OUT = "scenes/levels/surface_station/"
MAT = "res://" + SUB + "materials/"
OWN = "res://" + OUT + "materials/"
M = dict(wall=MAT + "wall.tres", lower=MAT + "wall_lower.tres", block=MAT + "wall_block.tres", ceiling=MAT + "ceiling.tres",
         tiles=MAT + "ceiling_tiles.tres", floor=MAT + "floor.tres", painted=MAT + "floor_painted.tres", office=MAT + "office_floor.tres",
         rubber=MAT + "floor_rubber.tres", epoxy=MAT + "floor_epoxy.tres", diamond=MAT + "diamond.tres", hazard=MAT + "hazard_stripes.tres",
         trim=MAT + "flat_141617ff_0_80_0_40_000000ff_0_00.tres", steel=MAT + "flat_1c1d1fff_0_85_0_42_000000ff_0_00.tres",
         yellow=MAT + "flat_b38c0dff_0_40_0_50_000000ff_0_00.tres", grey=MAT + "flat_404040ff_0_80_0_50_000000ff_0_00.tres",
         paper=MAT + "flat_c7c7c2ff_0_00_0_85_000000ff_0_00.tres", plinth=MAT + "plinth.tres",
         glass=OWN + "window_glass.tres", snow=OWN + "snow.tres", outside=OWN + "concrete_outside.tres", blanket=OWN + "blanket.tres")


# ------------------------------------------------------------------ geometry
def xf(p, yaw=0.0, pitch=0.0):
    a, b = math.radians(yaw), math.radians(pitch)
    c, s, d, e = math.cos(a), math.sin(a), math.cos(b), math.sin(b)
    rows = (c, s * e, s * d, 0, d, -e, -s, c * e, c * d)          # turn about y after tilt about x
    return "Transform3D(%s)" % ", ".join("%g" % (round(v, 6) + 0.0) for v in rows + tuple(p))


def v3(p):
    return "Vector3(%s)" % ", ".join("%g" % round(v, 4) for v in p)


# ------------------------------------------------------------------ the props of Substation 9-B
def mesh_bounds():
    """'<file>_<mesh name>' -> (low, high), from the .glb files the .res meshes were taken from."""
    out = {}
    for f in glob.glob("assets/models/*.glb") + glob.glob("assets/models/ph/*.glb"):
        b = open(f, "rb").read()
        g = json.loads(b[20:20 + struct.unpack("<I", b[12:16])[0]])
        for m in g["meshes"]:
            A = [g["accessors"][p["attributes"]["POSITION"]] for p in m["primitives"]]
            key = re.sub(r"\W", "_", os.path.basename(f)[:-4] + "_" + m["name"])
            out[key] = tuple(tuple(fn(a[k][i] for a in A) for i in range(3)) for fn, k in ((min, "min"), (max, "max")))
    return out


def prop_library():
    lib = {}
    for f in sorted(glob.glob(SUB + "rooms/*.tscn")):
        t = open(f, encoding="utf-8").read()
        ext = {i: p for p, i in re.findall(r'path="([^"]*)" id="(.*?)"', t)}
        nodes = []
        for b in re.split(r"\n\n(?=\[node )", t)[1:]:
            head = b.split("\n")[0]
            if "instance=" in head or " type=" not in head:
                continue
            par = re.search(r'parent="(.*?)"', head)
            nodes.append((re.search(r'name="(.*?)"', head).group(1), par.group(1) if par else "", re.search(r'type="(.*?)"', head).group(1), b))
        for n, par, ty, b in nodes:
            if ty != "Node3D" or par not in ("Static", "Fixtures"):
                continue
            key = re.sub(r"_?\d+$", "", n) if not n.startswith(("cardboard", "SchoolChair", "utility", "power")) else n[:12]
            if key in lib:
                continue
            parts, plain = [], True
            for n2, par2, ty2, b2 in nodes:
                if not (par2 + "/").startswith(par + "/" + n + "/"):
                    continue
                x = re.search(r"transform = (Transform3D\(.*?\))", b2)
                if ty2 == "Node3D":
                    plain = plain and x is None
                if ty2 != "MeshInstance3D":
                    continue
                me = re.search(r'\nmesh = ExtResource\("(.*?)"\)', b2)
                if not me:
                    plain = False
                    continue
                mats = [(int(i), ext[e]) for i, e in re.findall(r'surface_material_override/(\d+) = ExtResource\("(.*?)"\)', b2)]
                keep = [l for l in b2.split("\n")[1:] if re.match(r"cast_shadow|visibility_range_end", l)]
                parts.append((n2, x.group(1) if x else None, ext[me.group(1)], mats, keep))
            if parts and plain:
                lib[key] = parts
    return lib


BOUNDS, LIB = mesh_bounds(), prop_library()


def prop_box(name):
    lo, hi = [1e9] * 3, [-1e9] * 3
    for _, x, me, _, _ in LIB[name]:
        a, b = BOUNDS[os.path.basename(me)[:-4]]
        o = [float(v) for v in x[12:-1].split(",")][9:] if x else (0, 0, 0)
        for i in range(3):
            lo[i], hi[i] = min(lo[i], a[i] + o[i]), max(hi[i], b[i] + o[i])
    return lo, hi


# ------------------------------------------------------------------ a scene file
class Scene:
    def __init__(self, root, script=None, props=()):
        self.ext, self.sub, self.nodes, self.names, self.edit = {}, {}, [], set(), []
        head = '[node name="%s" type="Node3D"]' % root
        self.nodes.append("\n".join([head] + (["script = " + self.res("Script", script)] if script else []) + list(props)))

    def res(self, ty, path):
        path = path if path.startswith("res://") else "res://" + path
        assert os.path.exists(path[6:]), path
        self.ext.setdefault(path, (ty, "%d" % (len(self.ext) + 1)))
        return 'ExtResource("%s")' % self.ext[path][1]

    def subres(self, ty, *lines):
        k = (ty,) + lines
        self.sub.setdefault(k, "%s_%d" % (ty, len(self.sub) + 1))
        return 'SubResource("%s")' % self.sub[k]

    def node(self, name, ty, parent, *lines, inst=None, groups=None, unique=True):
        base, i = name, 2
        while unique and (parent, name) in self.names:
            name, i = "%s_%d" % (base, i), i + 1
        self.names.add((parent, name))
        h = '[node name="%s"' % name + (' type="%s"' % ty if ty else "") + ' parent="%s"' % parent
        h += ' groups=["%s"]' % groups if groups else ""
        h += " instance=" + self.res("PackedScene", inst) if inst else ""
        self.nodes.append("\n".join([h + "]"] + [l for l in lines if l]))
        return name if parent == "." else parent + "/" + name

    def save(self, path):
        out = ["[gd_scene format=3]"]
        out.append("\n".join('[ext_resource type="%s" path="%s" id="%s"]' % (t, p, i) for p, (t, i) in self.ext.items()))
        for k, i in self.sub.items():
            out.append("\n".join(['[sub_resource type="%s" id="%s"]' % (k[0], i)] + list(k[1:])))
        out += self.nodes + ['[editable path="%s"]' % e for e in self.edit]
        open(OUT + path, "w", encoding="utf-8", newline="\n").write("\n\n".join(out) + "\n")


class Room(Scene):
    def __init__(self, name, bounds, order, reverb, probe=None):
        super().__init__(name, "scripts/level/room_volume.gd", ('room_name = "%s"' % name, "bounds = AABB(%s)" % ", ".join("%g" % v for v in bounds), "order = %d" % order))
        self.name, self.b = name, bounds
        self.node("Static", "Node3D", ".", groups="level_nav_source")
        self.node("Dynamic", "Node3D", ".")
        self.node("Fixtures", "Node3D", ".")
        x, y, z, w, h, d = bounds
        c = (x + w / 2, y + h / 2, z + d / 2)
        if reverb is None:                                         # out of doors: no room to answer, nothing to reflect
            return
        self.node("ReflectionProbe", "ReflectionProbe", "Fixtures", "transform = " + xf((c[0], 1.7, c[2])), "max_distance = 40.0", "size = " + v3((w, 2 * h, d)),
                  "origin_offset = Vector3(0, 0.3, 0)", "box_projection = true", "interior = true", "cull_mask = 1")
        z = self.node("Reverb_" + name, "Area3D", "Fixtures", "transform = " + xf(c), "collision_layer = 32", "collision_mask = 0", "monitoring = false",
                      "reverb_bus_enabled = true", "reverb_bus_amount = 1.0", "reverb_bus_uniformity = 0.6", 'metadata/reverb_bus = "%s"' % reverb)
        self.node("CollisionShape3D", "CollisionShape3D", z, "shape = " + self.subres("BoxShape3D", "size = " + v3((w, h, d))))

    def solid(self, at, size, surface, yaw=0, pitch=0, name="Collider", extra=""):
        n = self.node(name, "StaticBody3D", "Static", "transform = " + xf(at, yaw, pitch), "collision_mask = 0", 'metadata/surface = "%s"' % surface, extra)
        self.node("CollisionShape3D", "CollisionShape3D", n, "shape = " + self.subres("BoxShape3D", "size = " + v3(size)))

    def slab(self, at, size, mat, pitch):
        """A tilted box without a collider."""
        self.node("Box_" + mat, "MeshInstance3D", "Static", "transform = " + xf(at, 0, pitch), "material_override = " + self.res("Material", M[mat]), "mesh = " + self.subres("BoxMesh", "size = " + v3(size)))

    def box(self, a, b, mat, surface="concrete", collide=True, shadow=True, group="Static", no_mantle=False):
        at = [(p + q) / 2 for p, q in zip(a, b)]
        size = [abs(q - p) for p, q in zip(a, b)]
        n = self.node("Box_" + mat, "MeshInstance3D", group, "transform = " + xf(at), "material_override = " + self.res("Material", M[mat]),
                      "" if shadow else "cast_shadow = 0", "mesh = " + self.subres("BoxMesh", "size = " + v3(size)))
        if collide:
            self.solid(at, size, surface, name=n.split("/")[-1] + "_Collider", extra="metadata/no_mantle = true" if no_mantle else "")

    def wall(self, axis, at, a, b, h, openings=(), mat="wall", t=0.3, band=True, y0=0.0):
        """A wall along x (axis 'x', at z = at) or along z. openings: (centre, width, height)."""
        P = (lambda u, y, o: (u, y, at + o)) if axis == "x" else (lambda u, y, o: (at + o, y, u))
        cuts = sorted((c - w / 2, c + w / 2, top) for c, w, top in openings)
        u = a
        for c0, c1, top in cuts + [(b, b, 0)]:
            if c0 - u > 0.02:
                self.box(P(u, y0, -t / 2), P(c0, h, t / 2), mat)
                if band:
                    self.box(P(u - .002, y0, -t / 2 - .025), P(c0 + .002, 1.15, t / 2 + .025), "lower", collide=False)
                    self.box(P(u - .002, 1.15, -t / 2 - .045), P(c0 + .002, 1.21, t / 2 + .045), "trim", collide=False)
            if c1 > c0:
                self.box(P(c0, top, -t / 2), P(c1, h, t / 2), mat)
            u = c1

    def prop(self, name, at, yaw=0, group="Static", collide=None, surface="metal"):
        n = self.node(name, "Node3D", group, "transform = " + xf(at, yaw))
        for child, x, me, mats, keep in LIB[name]:
            self.node(child, "MeshInstance3D", n, "transform = " + x if x else "", *keep, "mesh = " + self.res("ArrayMesh", me),
                      *["surface_material_override/%d = %s" % (i, self.res("Material", m)) for i, m in mats])
        if collide if collide is not None else group == "Static":
            lo, hi = prop_box(name)
            c = [(p + q) / 2 for p, q in zip(lo, hi)]
            a = math.radians(yaw)
            w = (at[0] + c[0] * math.cos(a) + c[2] * math.sin(a), at[1] + c[1], at[2] - c[0] * math.sin(a) + c[2] * math.cos(a))
            self.solid(w, [q - p for p, q in zip(lo, hi)], surface, yaw, name=n.split("/")[-1] + "_Collider")

    def door(self, tag, axis, at, u, y=0, **kw):
        """A door in the middle of a 1.5 m opening at u, in a wall as in wall()."""
        frame, hinge, yaw = ((u, y, at), (u - .71, y, at), 0) if axis == "x" else ((at, y, u), (at, y, u + .71), 90)
        self.node("Door_" + tag, None, "Dynamic", "transform = " + xf(hinge, yaw), "width = 1.42", *["%s = %s" % (k, json.dumps(v)) for k, v in kw.items()],
                  'metadata/level_refs = ["level/doors/%s"]' % tag, inst="scenes/components/door.tscn")
        self.prop("door_frame", frame, yaw, "Fixtures")
        a, b = (u - .75, u + .75), .16
        P = (lambda p, h, o: (p, h, at + o)) if axis == "x" else (lambda p, h, o: (at + o, h, p))
        self.box(P(a[0], y + .004, -b), P(a[1], y + .012, b), "diamond", collide=False, shadow=False)

    def lamp(self, kind, at, room=None, yaw=0, light=None, **over):
        n = self.node({"troffer": "TrofferLight", "highbay": "HighbayLight", "globe": "GlobeLamp", "wall": "WallLamp"}[kind], None, "Fixtures", "transform = " + xf(at, yaw),
                      'room = "%s"' % (self.name if room is None else room), inst="scenes/components/%s.tscn" % dict(troffer="troffer_light", highbay="highbay_light", globe="globe_lamp", wall="wall_lamp")[kind])
        if over:
            self.node("OmniLight3D" if kind in ("globe", "wall") else "SpotLight3D", None, n, *["%s = %s" % kv for kv in over.items()])
            self.edit.append(n)

    def omni(self, at, color, energy, reach, name="FillLight", lit=False):
        self.node(name, "OmniLight3D", "Fixtures", "transform = " + xf(at), "light_color = Color(%s, 1)" % ", ".join("%g" % c for c in color), "light_energy = %g" % energy,
                  "distance_fade_enabled = true", "distance_fade_begin = 35.0", "distance_fade_length = 8.0", "omni_range = %g" % reach, "omni_attenuation = 1.4",
                  'metadata/room_lit = ["%s"]' % self.name if lit else "")

    def sign(self, text, at, yaw=0, size=48, px=0.004, color=(.86, .87, .84), group="Fixtures"):
        self.node("Sign_" + re.sub(r"\W+", "_", text)[:24].strip("_"), "Label3D", group, "transform = " + xf(at, yaw), "pixel_size = %g" % px, "shaded = true", "double_sided = false",
                  "modulate = Color(%s, 1)" % ", ".join("%g" % c for c in color), "text = " + json.dumps(text, ensure_ascii=False), "font_size = %d" % size, "outline_size = 0")

    def decal(self, name, at, size, yaw=0, wall=False, depth=.3, normal=False, fade=1.0, tint=None):
        """A decal on the floor, or with wall=True on the wall it faces away from (yaw as for a sign)."""
        self.node("Decal_" + name, "Decal", "Fixtures", "transform = " + xf(at, yaw, 90 if wall else 0), "size = " + v3((size[0], depth, size[1])), "texture_albedo = " + self.res("Texture2D", "assets/decals/%s.png" % name),
                  "texture_normal = " + self.res("Texture2D", "assets/decals/%s_normal.png" % name) if normal else "", "modulate = Color(%s, %g)" % (", ".join("%g" % c for c in tint or (1, 1, 1)), fade),
                  "upper_fade = 0.1", "lower_fade = 0.1", "distance_fade_enabled = true", "distance_fade_begin = 30.0", "distance_fade_length = 8.0", "cull_mask = 1")

    def fit(self, file, **mats):
        """The furniture of the room (tools/surface/build_furniture.py), one mesh per material."""
        n = self.node("Furniture", None, "Fixtures", inst="assets/models/%s.glb" % file)
        for part, mat in mats.items():
            self.node("fit_" + part, None, n, "cast_shadow = 0" if part in ("paper", "red_book") else "", "material_override = " + self.res("Material", OWN + mat + ".tres"))
        self.edit.append(n)

    def spot(self, at, yaw, pitch, color, energy, reach, angle, name="Flood", shadow=True, fog=1.0):
        self.node(name, "SpotLight3D", "Fixtures", "transform = " + xf(at, yaw, pitch), "light_color = Color(%s, 1)" % ", ".join("%g" % c for c in color), "light_energy = %g" % energy, "light_volumetric_fog_energy = %g" % fog,
                  "shadow_enabled = true" if shadow else "", "spot_range = %g" % reach, "spot_attenuation = 0.9", "spot_angle = %g" % angle, "spot_angle_attenuation = 0.7")

    def comp(self, name, scene, at, yaw=0, tag=None, group="Dynamic", **kw):
        n = self.node(name, None, group, "transform = " + xf(at, yaw), *["%s = %s" % (k, v if k == "lines" else json.dumps(v)) for k, v in kw.items()],
                      'metadata/level_refs = ["%s"]' % tag if tag else "", inst="scenes/components/%s.tscn" % scene)
        return n


def lines(*t):
    return "Array[String](%s)" % json.dumps(list(t), ensure_ascii=False)


# ================================================================== the rooms
# Arrival hall: the head of Freight Lift 2.
a = Room("arrival", (0, -1, 0, 14, 7.6, 12), 0, "Rev_Dock")
a.box((-.15, -.3, -.15), (15.15, 0, 12.15), "painted")
a.box((-.15, 6.2, -.15), (14.15, 6.5, 12.15), "ceiling", "metal")
a.wall("x", 0, -.15, 15.15, 6.2, [(3.5, 1.5, 2.2), (11, 1.5, 2.2)])
a.wall("x", 12, -.15, 14.15, 6.2)
a.wall("z", 0, .15, 11.85, 6.2, [(1.5, 1.5, 2.2)])
a.wall("z", 14, .15, 11.85, 6.2)
a.door("S1", "x", 0, 3.5)
a.door("S3", "x", 0, 11)
a.door("S7", "z", 0, 1.5, locked=True, lock_reason="YARD - STORM LOCK, KEY NEEDED")
a.prop("freight_lift", (7, 0, 10), 180, "Fixtures")
a.solid((7, 1.2, 10), (4.1, 2.4, 3.7), "metal", name="LiftCage", extra="metadata/no_mantle = true")      # its gate has closed behind the player
a.box((4.4, .002, 7.55), (9.6, .009, 7.7), "hazard", collide=False, shadow=False)
a.prop("rollup_door", (.15, 0, 6.2), 90, collide=True)
for z in (3, 6, 9):
    for x in (2.1, 6.1, 10.1, 12.0):
        a.prop("ibeam", (x, 5.95, z), 0, "Fixtures")
for z in (2.2, 5.0, 7.8):
    a.prop("wall_rib_4", (13.85, 0, z), 270, "Fixtures")
a.prop("pallet_boxes", (12.6, 0, 9.6), 90)
a.prop("pallet_boxes", (11.3, 0, 10.9), 4)
a.prop("pallet_stack", (2.2, 0, 10.9), 0)
a.prop("crate", (12.9, 0, 6.6), 90)
a.prop("crate", (12.8, 0, 5.3), 84)
a.prop("cardboard_bo", (12.8, .8, 6.5), 20, collide=False)
a.prop("hand_truck", (3.4, 0, 11.3), 180)
a.prop("barrel", (.6, 0, 11.3))
a.prop("barrel", (1.25, 0, 11.45))
a.prop("desk", (8.1, 0, 3.1), 180)
a.prop("office_chair", (8.2, 0, 2.2), 24)
for i in range(4):
    a.prop("locker", (6.0 + i * .52, 0, .42), 0)
a.prop("whiteboard", (13.8, 1.75, 1.3), 270, "Fixtures")
a.prop("wall_clock", (8.6, 2.6, .16), 0, "Fixtures")
a.prop("fire_hose_cabinet", (.15, 1.2, 9.9), 90, "Fixtures")
a.comp("TerminalDesk", "terminal_wall", (9.45, 1.35, .22), 180, title="ARRIVALS LOG", lines=lines(
    "SURFACE STATION, 21:50: Storm has closed the yard door. Nobody in, nobody out.",
    "22:31 - The lift came up from below with four of the night shift. They were ill.",
    "23:05 - They are shut in the mess. The yard key is with the driver, in the bunk room behind it.",
    "23:20 - Arms locker has a new code. It hangs on the refrigerator in the mess."))
a.comp("AmmoCache", "ammo_cache", (12.9, 0, 3.6), 270, "ex/caches/0", "Static", cache_name="PISTOL CASE", rifle=0, rifle_max=0, pistol=6, pistol_max=6)
n = a.node("ArmsLocker", "Node3D", "Dynamic", "transform = " + xf((12.95, 0, .37)), "script = " + a.res("Script", "scripts/outbreak/arms_locker.gd"), 'metadata/level_refs = ["station/locker"]')
for at, size in (((0, 1.03, -.195), (1.32, 2.06, .03)), ((-.645, 1.03, 0), (.03, 2.06, .40)), ((.505, 1.03, .015), (.31, 2.06, .39)), ((0, .05, 0), (1.32, .10, .40)), ((0, 2.03, 0), (1.32, .06, .40)),
                 ((-.145, .53, -.02), (.95, .02, .27)), ((-.145, .99, -.02), (.95, .02, .27))):
    a.solid((12.95 + at[0], at[1], .37 + at[2]), size, "metal", name="Locker", extra="metadata/no_mantle = true")
a.sign("ARMS", (12.95, 2.5, .17), 0, 40)
a.lamp("highbay", (4.4, 5.35, 3.6), light_energy=6.0, spot_range=9.0)
a.lamp("highbay", (9.8, 5.35, 7.4), light_energy=7.5, spot_range=9.0)
a.lamp("wall", (.42, 3.4, 10.4), "", 0, light_energy=.8)
a.sign("SURFACE STATION", (7, 4.7, .17), 0, 110, .005)
a.sign("OBSERVATION GALLERY", (3.5, 2.5, .17), 0, 34)
a.sign("RADIO ROOM  /  STATION POWER", (11, 2.5, .17), 0, 34)
a.sign("YARD", (.17, 2.5, 1.5), 90, 60, .004, (.9, .75, .2))
a.fit("surface_gear", wood="kit_wood", steel="kit_steel", parka="blanket_red", dark="kit_dark", fur="fur", blanket="canvas", boots="cat_dark", snow="snow")
a.solid((1.8, .22, .39), (1.6, .44, .4), "metal", name="Bench")
a.decal("snow_spill_1", (1.1, .05, 1.5), (2.4, 2.6), 90)
a.decal("snow_spill_1", (2.0, .05, 6.0), (6.4, 3.2), 90)
a.decal("frost_1", (.16, 2.2, 1.5), (3.0, 3.4), 90, True, .2, fade=.8)
a.decal("frost_1", (.16, 1.0, 9.6), (3.6, 2.4), 90, True, .2, fade=.7)
a.decal("footprints_dust_1", (2.4, .05, 2.6), (2, 2), 220)
a.decal("puddle_1", (3.0, .05, 4.4), (1.7, 1.5), 40)
a.decal("puddle_1", (2.7, .05, 7.7), (1.3, 1.6), 110)
a.decal("tire_marks_1", (6.8, .05, 5.0), (4.4, 4.4), 12)
a.decal("oil_stain_1", (11.4, .05, 8.0), (1.8, 1.8), 30)
a.decal("floor_scuffs_1", (9.6, .05, 2.2), (3, 3), 80)
a.decal("floor_scuffs_1", (4.0, .05, 1.6), (3, 3), 10)
a.decal("stencil_lift_2", (7, .05, 6.7), (2.4, 1.0))
for x, w in ((5.4, 1.6), (9.4, 1.2), (12.9, 1.5)):
    a.decal("grime_streak_1", (x, 4.4, .16), (w, 3.0), 0, True)
a.decal("grime_streak_2", (13.84, 4.2, 3.6), (1.6, 3.4), 270, True)
a.decal("cracks_1", (13.84, 2.3, 8.9), (1.8, 1.8), 270, True)
a.sign("FREIGHT LIFT 2", (7, 5.0, 8.05), 180, 60)

# Link: the short way to the gallery.
l = Room("link", (2, -1, -10, 3, 4.4, 10), 1, "Rev_Small")
l.box((1.85, -.3, -10.15), (5.15, 0, -.15), "rubber")
l.box((1.85, 3, -9.85), (5.15, 3.3, -.15), "ceiling", "metal")
l.wall("z", 2, -9.85, -.15, 3, [(-6.0, 1.5, 2.2)])
l.door("S6", "z", 2, -6.0, locked=True, lock_reason="QUARTERS - SEALED BY THE STATION ALARM")
l.sign("QUARTERS", (2.17, 2.42, -6.0), 90, 36)
l.wall("z", 5, -9.85, -.15, 3)
l.prop("pipe_bundle", (2.16, 2.15, -2.3), 90, "Fixtures")
l.prop("cable_tray", (4.55, 2.5, -3), 90, "Fixtures")
l.prop("cable_tray", (4.55, 2.5, -7), 90, "Fixtures")
l.prop("locker", (2.45, 0, -3.2), 90)
l.prop("locker", (2.45, 0, -3.72), 90)
l.prop("cardboard_bo", (4.7, 0, -7.6), 12, surface="concrete")
l.prop("cardboard_bo", (4.62, 0, -8.15), 70, surface="concrete")
l.lamp("globe", (3.5, 2.8, -2.6), light_energy=1.3, omni_range=5.0)
l.lamp("globe", (3.5, 2.8, -7.6), light_energy=1.0, omni_range=5.0, shadow_enabled="false")
l.decal("floor_scuffs_1", (3.5, .05, -4.6), (2.6, 3.2))
l.decal("grime_streak_2", (4.84, 1.9, -5.2), (1.4, 2.2), 270, True)
l.decal("cracks_1", (2.16, 1.8, -8.6), (1.4, 1.4), 90, True)
l.decal("frost_1", (3.5, .05, -9.3), (2.8, 1.8), 0, fade=.5)
l.sign("GALLERY  >", (4.83, 1.7, -2.0), 270, 40)

# Radio room, with the station's own power.
r = Room("radio", (7, -1, -10, 8, 5.2, 10), 2, "Rev_Servers")
r.box((6.85, -.3, -10.15), (15.15, 0, -.15), "epoxy")
r.box((6.85, 3.8, -9.85), (15.15, 4.1, -.15), "tiles")
r.wall("z", 7, -9.85, -.15, 3.8, mat="block")
r.wall("z", 15, -9.85, -.15, 3.8, mat="block")
r.door("S4", "x", -10, 11)
for i in range(4):
    r.prop("server_rack", (8.0 + i * .64, 0, -3.6), 0)
    r.prop("server_rack", (8.0 + i * .64, 0, -6.6), 180)
r.prop("instrument_rack", (14.5, 0, -3.0), 270)
r.prop("instrument_rack", (14.5, 0, -3.85), 270)
r.prop("relay_cabinet", (14.5, 0, -8.9), 270)
r.prop("relay_cabinet", (14.5, 0, -7.65), 270)
r.prop("metal_office_desk", (13.0, 0, -.95), 180)
r.prop("office_chair", (13.1, 0, -1.9), 200)
r.prop("worn_metal_rack", (7.5, 0, -1.6), 90)
r.prop("cable_tray", (9, 3.1, -5.1), 0, "Fixtures")
r.prop("cable_tray", (13, 3.1, -5.1), 0, "Fixtures")
r.comp("StationBreaker", "main_breaker", (14.85, 0, -5.8), 270, "station/generator", prompt="[HOLD F] CLOSE THE STATION BREAKER", hold_time=1.8, designation="S")
r.comp("TerminalDesk", "terminal_desk", (13.35, .98, -.85), 0, title="RADIO LOG", lines=lines(
    "RADIO, 23:40: The mast answers, but there is no power to key it.",
    "Breaker S is in this room. Then the transmitter in the gallery, by the windows.",
    "It turns the dish. The whole roof will hear it. So will they."))
r.lamp("troffer", (9.4, 3.72, -5.1), light_energy=4.5)
r.lamp("troffer", (12.8, 3.72, -5.1), light_energy=5.0)
r.lamp("troffer", (12.8, 3.72, -1.8), light_energy=4.0, shadow_enabled="false")
r.omni((9.0, 1.4, -5.1), (.3, .85, .6), .35, 3.0)
r.omni((13.9, 2.2, -5.8), (1, .35, .12), .5, 3.2, "BreakerLamp")
r.decal("floor_scuffs_1", (12.0, .05, -5.4), (3.2, 3.2), 30)
r.decal("oil_stain_2", (13.6, .05, -6.6), (1.3, 1.3), 80)
r.decal("grime_streak_1", (14.84, 2.7, -4.9), (1.3, 2.2), 270, True)
r.decal("grime_streak_2", (7.16, 2.6, -8.7), (1.6, 2.2), 90, True)
r.sign("STATION POWER", (14.83, 2.5, -5.8), 270, 40)

# The observation gallery, glazed to the north and the west.
g = Room("gallery", (-12, -1, -20, 32, 6, 10), 3, "Rev_Hall")
H, SILL, HEAD = 4.6, .7, 3.85
g.box((-12.15, -.3, -20.15), (20.15, 0, -10.15), "office")
g.box((-12.15, H, -20.15), (20.15, 4.9, -9.85), "tiles")
g.wall("x", -10, -12.15, 20.15, H, [(3.5, 2.2, 2.5), (11, 1.5, 2.2)])
g.wall("z", -12, -11.4, -10.15, H)


def glazing(axis, at, u0, n, w, broken=None):
    P = (lambda u, y, o: (u, y, at + o)) if axis == "x" else (lambda u, y, o: (at + o, y, u))
    u1 = u0 + n * w
    g.box(P(u0, 0, -.17), P(u1, SILL, .17), "wall", no_mantle=True)
    g.box(P(u0, SILL, -.2), P(u1, SILL + .05, .26), "steel", "metal", collide=False)
    g.box(P(u0, HEAD, -.17), P(u1, H, .17), "wall")
    g.box(P(u0, HEAD - .07, -.12), P(u1, HEAD, .12), "steel", "metal", collide=False)
    g.box(P(u0, 2.93, -.035), P(u1, 2.99, .035), "steel", "metal", collide=False)
    for i in range(n + 1):
        t = .17 if i % 4 == 0 else .05
        g.box(P(u0 + i * w - t, SILL, -.13 if i % 4 else -.17), P(u0 + i * w + t, HEAD, .13 if i % 4 else .17), "wall" if i % 4 == 0 else "steel", "metal")
    pane = g.subres("QuadMesh", "size = Vector2(%g, %g)" % (w, HEAD - SILL))
    for i in range(n):
        c = P(u0 + (i + .5) * w, (SILL + HEAD) / 2, 0)
        if i == broken:
            for y in (1.2, 1.7, 2.25):                               # safety bars where the pane is gone
                g.box(P(u0 + i * w, y - .025, -.03), P(u0 + (i + 1) * w, y + .025, .03), "yellow", "metal", no_mantle=True)
            continue
        g.node("Pane", "MeshInstance3D", "Fixtures", "transform = " + xf(c, 0 if axis == "x" else 90), "material_override = " + g.res("Material", M["glass"]), "cast_shadow = 0", "mesh = " + pane)
        g.solid(c, (w, HEAD - SILL, .05), "metal", 0 if axis == "x" else 90, name="Pane_Collider")


glazing("x", -20, -12, 16, 2.0, broken=2)
glazing("z", -12, -19.8, 4, 2.1)
for x in (-4, 4, 12):
    g.box((x - .28, 0, -14.78), (x + .28, H, -14.22), "wall")
    g.box((x - .31, 0, -14.81), (x + .31, 1.15, -14.19), "lower", collide=False)
    g.box((x - .33, 1.15, -14.83), (x + .33, 1.21, -14.17), "trim", collide=False)
for x in range(-10, 20, 4):
    g.prop("ibeam", (x, 4.38, -14.5), 0, "Fixtures")
for i, x in enumerate((2.0, 7.2, 12.4)):
    g.prop("control_desk", (x, 0, -18.0), 0)
    g.prop("office_chair", (x + (-.6, .5, .1)[i], 0, -16.7 + (.0, .3, .1)[i]), (200, 150, 95)[i])
g.box((-9.1, .74, -14.3), (-6.7, .8, -12.9), "plinth", "metal", collide=False)
g.box((-9.0, 0, -14.2), (-6.8, .74, -13.0), "steel", "metal")
g.box((-8.7, .8, -14.05), (-7.2, .806, -13.1), "paper", collide=False, shadow=False)
g.prop("mimic_panel", (-2.4, 2.1, -10.16), 180, "Fixtures")
g.prop("whiteboard", (7.4, 1.75, -10.16), 180, "Fixtures")
for i in range(3):
    g.prop("instrument_rack", (13.6 + i * .86, 0, -10.6), 180)
g.prop("relay_cabinet", (-7.4, 0, -10.6), 180)
g.prop("relay_cabinet", (-8.65, 0, -10.6), 180)
g.prop("SchoolChair_", (-10.2, 0, -16.2), 200)
g.prop("SchoolChair_", (-10.9, 0, -13.4), 120)
g.prop("crate", (18.6, 0, -18.9), 0)
g.prop("crate", (18.9, 0, -17.6), 90)
g.comp("Transmitter", "lift_panel", (-2.6, 0, -19.3), 0, "station/transmitter", prompt="[HOLD F] SEND THE DISTRESS SIGNAL", hold_time=3.0, active=False)
g.node("Label3D", None, "Dynamic/Transmitter", 'text = "TRANSMITTER"')
g.edit.append("Dynamic/Transmitter")
g.comp("TerminalDesk", "terminal_desk", (-7.6, 1.0, -13.4), 0, title="WATCH LOG", lines=lines(
    "WATCH, 00:15: Pane three went when Dahl was thrown through the chairs.",
    "The wind covers a step or two in here. It does not cover a shot.",
    "The dish ices up in this. If it stops, somebody has to free it by hand: roof stair, east end."))
g.door("S5", "z", 20, -11.2, locked=True, lock_reason="ROOF STAIR - HELD WHILE THE DISH IS PARKED")
for x in (-8, 0, 8, 16):
    g.lamp("troffer", (x, 4.52, -12.4), light_energy=5.0, shadow_enabled="true" if x in (0, 8) else "false")
for x in (-4, 4, 12):
    g.lamp("troffer", (x, 4.52, -16.8), light_energy=4.0, shadow_enabled="false")
g.lamp("wall", (19.6, 2.7, -14.6), "", 180, light_energy=.9, omni_range=6.0)
for x in (2.0, 7.2, 12.4):
    g.omni((x, 1.5, -17.2), (.35, .8, .9), .3, 2.6, "DeskGlow")
g.omni((-2.6, 1.7, -18.3), (1, .5, .2), .35, 2.4, "TransmitterGlow")
for x in (-9, -1, 7, 15):                                              # what the northern light gives the room
    g.node("SkyLight", "SpotLight3D", "Fixtures", "transform = " + xf((x, 5.4, -23.5), 180, -30), "light_color = Color(0.24, 1, 0.62, 1)", "light_energy = 1.1", "light_specular = 0.2",
           "light_volumetric_fog_energy = 0.4", "spot_range = 15.0", "spot_attenuation = 0.8", "spot_angle = 52.0", "spot_angle_attenuation = 0.5")
g.decal("snow_spill_1", (-7, .05, -16.9), (5.6, 6.0), 0, depth=.8)
g.decal("frost_1", (-7, .05, -16.2), (7.5, 5.5), 0, fade=.55)
for x, yaw in ((-10.6, 20), (-3.4, 80), (2.6, 200), (9.0, 140), (16.4, 10)):
    g.decal("frost_1", (x, .05, -19.2), (4.2, 2.0), 0, fade=.45)
for x in (-9.0, -4.0, 1.0):                                             # rime under the ceiling where the cold comes in
    g.decal("frost_1", (x, 4.2, -19.8), (4.0, 1.6), 0, True, .3, fade=.6)
for x, z, yaw in ((-1.0, -13.0, 10), (6.2, -15.2, 80), (13.0, -13.4, 40), (17.6, -15.6, 120)):
    g.decal("floor_scuffs_1", (x, .05, z), (3.4, 3.4), yaw)
g.decal("puddle_1", (-5.0, .05, -14.8), (1.8, 1.6), 60)
g.decal("puddle_1", (-8.9, .05, -15.4), (1.4, 1.2), 10)
for x, d in ((-5.6, 1), (1.2, 2), (9.6, 1), (17.6, 2)):
    g.decal("grime_streak_%d" % d, (x, 3.4, -10.17), (1.7, 2.6), 180, True)
g.decal("cracks_1", (18.4, 2.4, -10.17), (2, 2), 180, True)
g.sign("ROOF STAIR", (19.83, 2.5, -11.2), 270, 40)
g.sign("ARRIVAL HALL", (3.5, 2.75, -10.17), 180, 40)
g.sign("RADIO ROOM", (11, 2.5, -10.17), 180, 36)

# The roof stair: up to the north, back to the south, out to the west.
s = Room("stair", (20, -1, -20, 3.2, 9.5, 10), 4, "Rev_Small")
ROOF = 5.2
s.box((19.85, -.3, -20.15), (23.35, 0, -9.85), "floor")
s.box((19.85, 8.2, -20.15), (23.35, 8.5, -9.85), "ceiling", "metal")
s.wall("z", 20, -20.15, -9.85, 5.0, [(-11.2, 1.5, 2.2)])
s.wall("z", 20, -20.15, -9.85, 8.2, [(-11.2, 1.5, ROOF + 2.2)], y0=5.0, band=False)
s.box((19.85, 5.0, -11.95), (20.15, ROOF, -10.45), "outside")
s.wall("z", 23.2, -20.15, -9.85, 8.2)
s.wall("x", -20, 20.15, 23.05, 8.2)
s.wall("x", -10, 20.15, 23.05, 8.2)
RUN, RISE, N = 3.9, ROOF / 2, 14
tilt = math.degrees(math.atan2(RISE, RUN))
for x0, x1, z0, y0, way in ((21.65, 23.05, -12.6, 0, -1), (20.15, 21.55, -12.6 - RUN, RISE, 1)):
    for i in range(N):
        za, zb = z0 + way * i * RUN / N, z0 + way * (i + 1) * RUN / N
        top = y0 + (i + 1) * RISE / N
        s.box((x0, 0 if y0 == 0 else max(0, top - .42), min(za, zb)), (x1, top, max(za, zb)), "floor", collide=False, shadow=i % 3 == 0)
        edge = za - way * .002
        s.box((x0, top - .035, min(edge, edge + way * .055)), (x1, top + .006, max(edge, edge + way * .055)), "diamond", collide=False, shadow=False)
    n = (math.cos(math.radians(tilt)), -way * math.sin(math.radians(tilt)))
    s.solid(((x0 + x1) / 2, y0 + RISE / 2 - .1 * n[0], z0 + way * RUN / 2 - .1 * n[1]), (x1 - x0, .2, math.hypot(RUN, RISE)), "concrete", 0, -way * tilt, name="Flight", extra="metadata/no_mantle = true")
    s.slab((21.6, y0 + RISE / 2 + .95, z0 + way * RUN / 2), (.05, .06, math.hypot(RUN, RISE)), "yellow", -way * tilt)
    s.solid((21.6, y0 + RISE / 2 + .45, z0 + way * RUN / 2), (.08, 1.0, math.hypot(RUN, RISE)), "metal", 0, -way * tilt, name="Rail", extra="metadata/no_mantle = true")
    for i in range(4):
        z = z0 + way * RUN * (i + .5) / 4
        y = y0 + RISE * (i + .5) / 4
        s.box((21.58, y, z - .02), (21.62, y + .95, z + .02), "yellow", collide=False)
s.box((20.15, RISE - .2, -19.85), (23.05, RISE, -12.6 - RUN), "floor")
s.box((20.15, ROOF - .2, -12.6), (23.05, ROOF, -10.15), "floor")
s.box((21.62, ROOF + .95, -12.62), (23.05, ROOF + 1.01, -12.57), "yellow", "metal", collide=False)
s.box((21.62, ROOF + .45, -12.62), (23.05, ROOF + .5, -12.57), "yellow", "metal", collide=False)
s.solid((22.35, ROOF + .55, -12.6), (1.4, 1.1, .08), "metal", name="Rail", extra="metadata/no_mantle = true")
s.door("S9", "z", 20, -11.2, y=ROOF)
s.lamp("globe", (22.4, 4.9, -11.4), "", light_energy=2.6, omni_range=7.5)
s.lamp("globe", (21.6, 8.1, -15.0), "", light_energy=3.0, omni_range=9.0)
s.omni((21.6, 2.3, -11.2), (1, .74, .46), 2.4, 7.0)
s.omni((21.6, 4.6, -18.4), (1, .74, .46), 2.4, 7.0)
s.omni((21.4, 7.2, -12.2), (1, .74, .46), 2.4, 7.0)
s.decal("grime_streak_1", (23.04, 3.8, -13.2), (1.6, 3.2), 270, True)
s.decal("grime_streak_2", (20.16, 3.4, -17.6), (1.6, 3.0), 90, True)
s.decal("cracks_1", (21.6, 4.6, -19.84), (2, 2), 0, True)
s.decal("frost_1", (20.16, ROOF + 1.4, -11.2), (3.0, 3.2), 90, True, .2)
s.decal("snow_spill_1", (21.2, ROOF + .05, -11.2), (2.0, 2.4), 90)
s.sign("ROOF", (23.03, 2.0, -11.6), 270, 80)
s.sign("GALLERY", (20.17, 2.5, -11.2), 90, 36)

# The roof over the gallery: the dish, and the wind.
o = Room("roof", (-13.4, 5, -21.5, 33.3, 10, 11.55), 5, None)
o.box((-13.4, 5.0, -21.5), (19.85, ROOF, -9.85), "outside", "snow", shadow=False)
for a0, b0 in (((-13.4, -21.5), (19.85, -21.25)), ((-13.4, -21.25), (-13.15, -10.1)), ((-13.4, -10.1), (19.85, -9.85)), ((19.6, -21.25), (19.85, -20.15))):
    o.box((a0[0], ROOF, a0[1]), (b0[0], ROOF + .55, b0[1]), "outside", collide=False)
    o.solid(((a0[0] + b0[0]) / 2, ROOF + .75, (a0[1] + b0[1]) / 2), (b0[0] - a0[0], 1.5, b0[1] - a0[1]), "metal", name="Parapet", extra="metadata/no_mantle = true")
o.box((1.0, ROOF, -15.9), (3.0, ROOF + 1.9, -14.1), "outside")
for at, size in (((9.0, ROOF + .65, -13.0), (1.8, 1.3, 1.3)), ((-5.4, ROOF + .57, -12.4), (2.2, 1.14, 1.2)), ((7.4, ROOF + .47, -19.0), (1.2, .95, 1.2)), ((-9.4, ROOF + 1.6, -16.4), (3.8, 3.2, 3.8)),
                 ((14.5, ROOF + 1.5, -18.2), (1.1, 3.0, 1.1)), ((-3.7, ROOF + .18, -16.8), (1.0, .36, 7.6))):
    o.solid(at, size, "metal", name="Plant")
OUTPUT = "assets/models/surface_grounds.glb"


def grounds(room, parts):
    """The parts of surface_grounds.glb that belong to this room; the others are left out of the scene."""
    n = room.node("Kit", None, "Fixtures", inst=OUTPUT)
    for part in ("roof_snow", "yard_snow", "yard_steel", "roof_steel", "roof_radome", "roof_beacon", "dish_face", "dish_frame", "cat_paint", "cat_dark", "cat_glass", "cat_lamps", "cat_canvas", "cat_snow"):
        mat = parts.get(part)
        x = "transform = " + parts["at"] if mat and part.startswith("dish") else ""
        room.node(part, None, n, x, "material_override = " + room.res("Material", OWN + mat + ".tres") if mat else "visible = false")
    room.edit.append(n)


grounds(o, dict(roof_snow="snow", roof_steel="steel_outside", roof_radome="radome", roof_beacon="beacon", dish_face="radome", dish_frame="steel_outside", at=xf((2, ROOF + 4.0, -15), 40)))
o.comp("DishCrank", "steam_valve", (2, ROOF - .05, -14.1), 0, "station/crank", prompt="[HOLD F] FREE THE DISH", hold_time=5.0, active=False)
for x, z, yaw in ((17.6, -11.6, 88), (15.4, -11.9, 100), (13.3, -12.6, 112), (11.4, -13.9, 100), (4.4, -13.0, 84), (2.4, -12.6, 60)):
    o.decal("footprints_snow_1", (x, ROOF + .06, z), (2.2, 2.2), yaw, normal=True, depth=.5)
o.decal("frost_1", (2, ROOF + 1.0, -14.09), (2.2, 2.0), 0, True, .2)
o.spot((19.2, ROOF + 3.6, -13.6), 82, -20, (1, .82, .58), 7.0, 26.0, 40.0, fog=1.8)
o.prop("crate", (16.4, ROOF, -12.2), 20)
o.prop("barrel", (17.9, ROOF, -19.4))
o.prop("barrel", (17.2, ROOF, -19.9))
o.lamp("wall", (19.5, ROOF + 2.7, -13.0), "", 180, light_energy=1.4, omni_range=9.0)
o.omni((2.6, ROOF + 2.6, -13.2), (1, .5, .2), .6, 4.0, "CrankLamp")
o.omni((14.5, ROOF + 10.4, -17.6), (1, .12, .06), 1.2, 9.0, "MastLamp")
o.sign("ROOF STAIR", (19.83, ROOF + 2.5, -11.2), 270, 40)


def window(room, u, at, w=2.0, y0=1.05, y1=2.1):
    """A window in an opening of a wall along x that goes from the floor up to y1."""
    room.box((u - w / 2, 0, at - .15), (u + w / 2, y0, at + .15), "lower")
    room.box((u - w / 2, y0, at - .18), (u + w / 2, y0 + .04, at + .18), "steel", collide=False)
    for x in (u - w / 2 + .03, u, u + w / 2 - .03):
        room.box((x - .03, y0, at - .04), (x + .03, y1, at + .04), "steel", collide=False)
    c = (u, (y0 + y1) / 2, at)
    room.node("Pane", "MeshInstance3D", "Fixtures", "transform = " + xf(c), "material_override = " + room.res("Material", M["glass"]), "cast_shadow = 0", "mesh = " + room.subres("QuadMesh", "size = Vector2(%g, %g)" % (w, y1 - y0)))
    room.solid(c, (w, y1 - y0, .05), "metal", name="Pane_Collider")


# The mess: where the station shut its sick in.
m = Room("mess", (-6, -1, -10, 8, 4.4, 10), 6, "Rev_Small")
m.box((-6.15, -.3, -10.15), (1.85, 0, .15), "office")
m.box((-6.15, 3, -9.85), (1.85, 3.3, .15), "tiles")
m.wall("x", 0, -6.0, -.15, 3, [(-3.2, 2.0, 2.1)])
window(m, -3.2, 0)
m.fit("surface_mess", laminate="kit_laminate", dark="kit_dark", steel="kit_steel", ceramic="kit_ceramic", bottle="kit_bottle", paper="kit_paper", enamel="kit_enamel", wood="kit_wood")
for x, z, yaw in ((-3.6, -3.2, 0), (-3.6, -6.6, 1.5), (-.6, -2.4, -2)):    # long tables
    m.solid((x, .38, z), (2.0, .76, .8), "metal", yaw, name="Table")
for x, z, yaw in ((-4.1, -2.45, 175), (-3.1, -3.95, 8), (-4.2, -5.85, 200), (-2.95, -7.35, -14), (-.9, -1.9, 160), (.1, -3.25, 30), (-1.75, -4.9, 95)):
    m.prop("SchoolChair_", (x, 0, z), yaw)
m.solid((-1.2, .46, -9.49), (4.5, .92, .66), "metal", name="Counter")
m.solid((-1.2, 1.95, -9.68), (3.7, .75, .34), "metal", name="Cupboards")
m.solid((1.46, .97, -9.48), (.7, 1.92, .72), "metal", name="Refrigerator")
m.prop("worn_metal_rack", (-5.5, 0, -8.6), 90)
m.prop("cardboard_bo", (-5.2, 0, -1.0), 30, surface="concrete")
m.prop("cardboard_bo", (1.55, 0, -.5), 12, surface="concrete")
m.comp("TerminalDesk", "terminal_wall", (1.78, 1.35, -3.3), 270, title="MESS NOTICE", lines=lines(
    "Seven in here now. They stopped answering at one.",
    "Whoever opens this door: the driver was the last one in. Bunk room. The yard key is on the desk there.",
    "The snowcat needs most of a minute to warm up. It is not quiet."))
for x, z in ((-3.6, -3.4), (-3.6, -7.0), (.2, -5.2)):
    m.lamp("troffer", (x, 2.93, z), light_energy=3.2, shadow_enabled="true" if z == -3.4 else "false")
m.omni((-.9, 2.2, -8.7), (1, .72, .42), 1.6, 4.5, "KitchenLamp", lit=True)
m.spot((-3.2, 1.95, -.05), 0, -34, (.42, .62, .9), 2.6, 7.0, 40.0, "WindowLight", True, 2.0)
for x, z, yaw in ((-2.2, -5.0, 20), (-4.6, -4.6, 100), (.6, -6.6, 60)):
    m.decal("floor_scuffs_1", (x, .05, z), (3, 3), yaw)
m.decal("puddle_1", (-2.4, .05, -8.5), (1.5, 1.1), 0)
m.decal("grime_streak_1", (-5.83, 1.9, -7.4), (1.6, 2.2), 90, True)
m.decal("grime_streak_2", (1.84, 1.9, -8.2), (1.3, 2.2), 270, True)
m.decal("frost_1", (-3.2, 1.6, -.16), (3.0, 2.2), 180, True, .2, fade=.7)
m.sign("MESS", (1.83, 2.42, -6.0), 270, 36)
m.sign("BUNKS", (-5.83, 2.42, -5.0), 90, 36)
m.door("S8", "z", -6, -5.0)
m.wall("z", -6, -9.85, -.15, 3, [(-5.0, 1.5, 2.2)])

# The bunk room.
b = Room("bunk", (-12, -1, -10, 6, 4.4, 10), 7, "Rev_Small")
b.box((-12.15, -.3, -10.15), (-6.15, 0, .15), "office")
b.box((-12.15, 3, -9.85), (-6.15, 3.3, .15), "tiles")
b.wall("z", -12, -9.85, .15, 3)
b.wall("x", 0, -11.85, -6.0, 3, [(-9, 2.0, 2.1)])
window(b, -9, 0)
b.fit("surface_bunk", linen="linen", blanket_red="blanket_red", steel="kit_steel", blanket="blanket", dark="kit_dark", boots="cat_dark", fur="fur", paper="kit_paper", ceramic="kit_ceramic", bottle="kit_bottle",
      wood="kit_wood", red_book="blanket_red", parka="blanket_red")
for x, z in ((-11.35, -1.35), (-11.35, -4.2), (-11.35, -7.05), (-8.6, -9.3)):
    b.solid((x, .92, z), (.98, 1.85, 2.04) if z > -9 else (2.04, 1.85, .98), "metal", name="Bunk", extra="metadata/no_mantle = true")
b.solid((-10.66, .21, -2.9), (.4, .42, .4), "metal", name="Stool")
b.spot((-9, 1.95, -.05), 0, -34, (.42, .62, .9), 2.6, 7.0, 40.0, "WindowLight", True, 2.0)
b.omni((-7.6, 1.5, -1.0), (1, .7, .4), .9, 3.4, "DeskLamp", lit=True)
b.decal("floor_scuffs_1", (-9, .05, -4.8), (3, 3), 40)
b.decal("floor_scuffs_1", (-7.4, .05, -5.4), (2.6, 2.6), 100)
b.decal("frost_1", (-9, 1.6, -.16), (3.0, 2.2), 180, True, .2, fade=.8)
b.decal("frost_1", (-11.84, .9, -2.6), (2.6, 2.4), 90, True, .2, fade=.5)
b.decal("grime_streak_2", (-11.84, 1.9, -5.6), (1.4, 2.0), 90, True)
b.prop("desk", (-7.6, 0, -.75), 0)
b.prop("SchoolChair_", (-8.9, 0, -2.1), 65)
for i in range(4):
    b.prop("locker", (-6.45, 0, -1.9 - i * .52), 270)
b.prop("cardboard_bo", (-7.0, 0, -9.5), 40, surface="concrete")
b.comp("AmmoCache", "ammo_cache", (-6.75, 0, -7.4), 270, "ex/caches/1", "Static", cache_name="PISTOL CASE", rifle=0, rifle_max=0, pistol=8, pistol_max=8)
b.lamp("troffer", (-9.4, 2.93, -3.2), light_energy=2.8)
b.lamp("troffer", (-9.4, 2.93, -7.4), light_energy=2.4, shadow_enabled="false")

# The yard: the storm door, the snowcat, the gate.
y = Room("yard", (-20.4, -1, 0, 20.25, 10, 13.4), 8, None)
y.box((-20.4, -.3, -.1), (-.15, 0, 13.4), "outside", "snow", shadow=False)
y.wall("x", .27, -12.15, -.15, 3.45, [(-9, 2.0, 2.1), (-3.2, 2.0, 2.1)], mat="outside", t=.24, band=False)
for u in (-9, -3.2):
    y.box((u - 1, 0, .16), (u + 1, 1.05, .38), "outside")
y.wall("z", -.27, .15, 12.15, 6.5, [(1.5, 1.5, 2.2)], mat="outside", t=.24, band=False)
y.box((-12.4, 0, -.1), (-12.16, 3.45, .39), "outside")
y.box((-.42, 0, 12.0), (-.02, 3.2, 13.4), "outside")                   # between the hall and the fence
y.solid((-10.3, 1.6, 13.2), (20.2, 3.2, .16), "metal", name="Fence", extra="metadata/no_mantle = true")
y.solid((-20.2, 1.6, 6.6), (.16, 3.2, 13.4), "metal", name="Fence", extra="metadata/no_mantle = true")
y.solid((-16.3, 1.6, .06), (7.8, 3.2, .16), "metal", name="Fence", extra="metadata/no_mantle = true")
y.prop("rollup_door", (-.42, 0, 6.2), 270, "Fixtures")
grounds(y, dict(yard_snow="snow", yard_steel="steel_outside", cat_paint="cat_paint", cat_dark="cat_dark", cat_glass="cat_glass", cat_lamps="headlamp_off", cat_canvas="canvas", cat_snow="snow"))
y.solid((-12.5, 1.25, 7.4), (4.7, 2.5, 2.5), "metal", name="SnowcatHull", extra="metadata/no_mantle = true")
n = y.node("Snowcat", "StaticBody3D", "Dynamic", "transform = " + xf((-12.5, 0, 7.4)), "collision_mask = 0", "script = " + y.res("Script", "scripts/level/objects/hold_station.gd"),
           'prompt = "[HOLD F] START THE SNOWCAT"', "hold_time = 2.0", "active = false", 'metadata/level_refs = ["station/snowcat"]')
y.node("CollisionShape3D", "CollisionShape3D", n, "transform = " + xf((0, 1.35, 0)), "shape = " + y.subres("BoxShape3D", "size = Vector3(5, 2.7, 2.76)"))
y.box((-20.2, 0, 13.0), (-.4, .35, 13.38), "outside", collide=False)
y.prop("container_20ft", (-16.2, 0, 1.75), 90)
y.prop("barrel", (-7.0, 0, 12.2))
y.prop("barrel", (-6.35, 0, 12.35))
y.prop("barrel", (-6.7, 0, 11.6))
y.prop("pallet_stack", (-3.4, 0, 11.9), 8)
y.prop("crate", (-5.6, 0, 1.3), 4)
y.lamp("wall", (-.52, 2.75, 1.5), "", 270, light_energy=2.0, omni_range=9.0)      # the warm lamp over the steel door
y.omni((-1.5, 2.3, 1.6), (1, .62, .28), 2.2, 7.0, "DoorGlow")
y.lamp("wall", (-8.8, 2.9, .46), "", 0, light_energy=.8, omni_range=6.0)
for z in (-.95, .95):
    y.node("HeadLight", "SpotLight3D", "Fixtures", "transform = " + xf((-15.05, 1.25, 7.4 + z), 90, -7), "visible = false", "light_color = Color(1, 0.88, 0.68, 1)", "light_energy = 9.0", "light_volumetric_fog_energy = 2.5",
           "spot_range = 26.0", "spot_angle = 26.0")
for x, z, yaw in ((-1.6, 1.8, 95), (-3.6, 2.4, 112), (-5.4, 3.4, 124), (-7.3, 4.7, 118), (-9.2, 5.3, 92), (-4.2, 8.6, 20), (-5.2, 10.6, 30)):
    y.decal("footprints_snow_1", (x, .08, z), (2.2, 2.2), yaw, normal=True, depth=.6)
for x in (-17.4, -8.0, -5.2):                                           # the way the snowcat came in
    y.decal("cat_tracks_1", (x, .08, 7.4), (3.2, 2.9), 90, normal=True, depth=.6, fade=1.0 if x > -9 else .8)
for at, w, h, yaw in (((-6.0, 2.2, .395), 1.8, 2.6, 0), ((-11.0, 2.2, .395), 1.6, 2.6, 0), ((-.395, 4.4, 9.9), 2.0, 4.0, 270), ((-.395, 4.6, 3.0), 1.4, 3.4, 270)):
    y.decal("grime_streak_1", at, (w, h), yaw, True)
y.decal("frost_1", (-.395, .5, 3.0), (2.4, 1.6), 270, True, .2, fade=.7)
y.spot((-8.6, 3.55, .7), 150, -24, (1, .80, .54), 8.0, 20.0, 40.0, fog=1.8)
y.sign("SURFACE STATION", (-.41, 3.6, 1.6), 270, 44, .004)
y.sign("QUARTERS", (-6.1, 2.6, .41), 0, 40)

ROOMS = [a, l, r, g, s, o, m, b, y]
for room in ROOMS:
    room.save("rooms/%s.tscn" % room.name)

# ================================================================== outside
e = Scene("Exterior")
e.node("Kit", None, ".", inst="assets/models/surface_exterior.glb")
FAR = ("mountains", "terrain", "radome", "beacon", "lit")
for part, mat in dict(terrain="snow_ground", mountains="mountains", concrete="concrete_outside", steel="steel_outside", radome="radome", lit="window_lit", beacon="beacon",
                      snowcaps="snow", icicles="icicle", drift="snow").items():
    e.node(part, None, "Kit", "cast_shadow = 0" if part in FAR + ("icicles", "drift") else "", "material_override = " + e.res("Material", OWN + mat + ".tres"))
e.edit.append("Kit")
e.node("Sea", "MeshInstance3D", ".", "transform = " + xf((0, -30, -400)), "cast_shadow = 0", "material_override = " + e.res("Material", OWN + "sea_ice.tres"), "mesh = " + e.subres("PlaneMesh", "size = Vector2(2600, 1400)"))
e.node("Sky", "MeshInstance3D", ".", "cast_shadow = 0", "gi_mode = 0", "material_override = " + e.res("Material", OWN + "aurora_sky.tres"),
       "mesh = " + e.subres("SphereMesh", "radius = 3000.0", "height = 6000.0", "radial_segments = 32", "rings = 16"))
e.node("Moon", "DirectionalLight3D", ".", "transform = " + xf((-60, 40, -40), 218, -27), "light_color = Color(0.56, 0.72, 1, 1)", "light_energy = 0.55", "light_angular_distance = 0.6",
       "light_volumetric_fog_energy = 1.6", "shadow_enabled = true", "shadow_bias = 0.05", "directional_shadow_mode = 1", "directional_shadow_max_distance = 70.0")
for at, energy, reach in (((-26.5, 6.4, -34.5), 5.0, 17.0), ((-36, 11.5, -36), 4.0, 14.0), ((47, -4, -24), 2.0, 12.0)):      # lamps on the antenna hill and the mast
    e.node("Floodlight", "OmniLight3D", ".", "transform = " + xf(at), "light_color = Color(1, 0.72, 0.42, 1)", "light_energy = %g" % energy, "light_volumetric_fog_energy = 0.0", "omni_range = %g" % reach, "omni_attenuation = 1.2")
flake = e.subres("QuadMesh", "material = " + e.res("Material", OWN + "snowflake.tres"), "size = Vector2(0.028, 0.028)")


fade = e.subres("Gradient", "colors = PackedColorArray(1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0)", "offsets = PackedFloat32Array(0, 0.25, 0.7, 1)")
ramp = e.subres("GradientTexture1D", "gradient = " + fade)
veil = e.subres("QuadMesh", "material = " + e.res("Material", OWN + "spindrift.tres"), "size = Vector2(2.6, 0.7)")


def spindrift(name, at, box, amount, speed, life):
    """Loose snow that the wind drives along the ground."""
    pm = e.subres("ParticleProcessMaterial", "emission_shape = 3", "emission_box_extents = " + v3(box), "direction = Vector3(1, 0.02, 0)", "spread = 6.0", "initial_velocity_min = %g" % (speed * .7), "initial_velocity_max = %g" % (speed * 1.3),
                  "gravity = Vector3(0, 0, 0)", "scale_min = 0.6", "scale_max = 1.6", "color_ramp = " + ramp)
    e.node(name, "GPUParticles3D", ".", "transform = " + xf(at), "cast_shadow = 0", "amount = %d" % amount, "lifetime = %g" % life, "preprocess = %g" % life,
           "visibility_aabb = AABB(%g, -2, %g, %g, 5, %g)" % (-box[0] - 3, -box[2] - 3, 2 * box[0] + speed * life * 1.4 + 6, 2 * box[2] + 6), "process_material = " + pm, "draw_pass_1 = " + veil)


spindrift("SpindriftRoof", (-4, ROOF + .22, -15.6), (8.5, .1, 4.6), 70, 4.5, 2.4)
spindrift("SpindriftYard", (-15, .22, 7.0), (4.5, .1, 5.2), 50, 3.6, 2.2)


def flakes(name, at, box, amount, wind, speed, life):
    pm = e.subres("ParticleProcessMaterial", "emission_shape = 3", "emission_box_extents = " + v3(box), "direction = " + v3(wind), "spread = 9.0", "initial_velocity_min = %g" % (speed * .7),
                  "initial_velocity_max = %g" % (speed * 1.3), "gravity = Vector3(0, -0.35, 0)", "scale_min = 0.5", "scale_max = 1.5", "turbulence_enabled = true", "turbulence_noise_strength = 1.2",
                  "turbulence_noise_scale = 5.0", "turbulence_influence_min = 0.02", "turbulence_influence_max = 0.09")
    far = max(box) + speed * life
    e.node(name, "GPUParticles3D", ".", "transform = " + xf(at), "cast_shadow = 0", "amount = %d" % amount, "lifetime = %g" % life, "preprocess = %g" % life,
           "visibility_aabb = AABB(%g, %g, %g, %g, %g, %g)" % (-far, -box[1] - 6, -box[2] - 6, 2 * far, 2 * box[1] + 12, 2 * box[2] + 12), "process_material = " + pm, "draw_pass_1 = " + flake)


# The wind runs along the glass, so the snow does not drift through it into the room.
flakes("SnowNear", (-8, 3, -27), (24, 6, 4), 1400, (1, -.22, 0), 4.5, 5.0)
flakes("SnowFar", (-14, 2, -44), (40, 12, 12), 1600, (1, -.2, 0), 6.0, 6.0)
flakes("SnowRoof", (-2, 8.5, -15.5), (17, 3.2, 5), 700, (1, -.2, 0), 5.0, 3.2)
flakes("SnowYard", (-13, 3.2, 6.8), (7.5, 3.2, 6), 550, (1, -.25, 0), 3.2, 2.0)
flakes("SnowInside", (-7, 2.4, -19.6), (.8, .8, .1), 70, (.12, -.35, 1), 1.3, 3.2)
e.save("exterior.tscn")

# ================================================================== the level
L = Scene("Level", "scripts/level/baked_level.gd", ('nav_source_group = "level_nav_source"', 'ambience_loop = "wind_storm_loop"', "ambience_db = -15.0"))
L.node("NavRegion", "NavigationRegion3D", ".")
L.node("Dynamic", "Node3D", ".")
for room in ROOMS:
    L.node(room.name, None, ".", inst=OUT + "rooms/%s.tscn" % room.name)
L.node("Exterior", None, ".", inst=OUT + "exterior.tscn")
for grp in ("Markers", "Cover", "Spawns", "Ambience"):
    L.node(grp, "Node3D", ".")
marker, spawn, bed = (L.res("Script", "scripts/level/components/%s.gd" % n) for n in ("level_marker", "spawn_point", "audio_bed"))


def mark(name, i, at, yaw=0, data=None):
    L.node(name, "Marker3D", "Markers", "transform = " + xf(at, yaw), "script = " + marker, 'id = "%s"' % i, "data = " + data if data else "")


mark("PlayerStart", "player_start", (7, .05, 7.2))
mark("Extraction", "extraction", (-12.6, 0, 9.6))
mark("Suppressor", "suppressor", (8.35, .765, 3.15), 40)
mark("RespawnPower", "respawn/power", (12.2, .05, -2.6), 0)
mark("Key", "key", (-7.35, .765, -.8), 25)
mark("CodeNote", "code_note", (1.290, 1.42, -9.048), 9)
mark("Mast", "mast", (2, 9, -15))
mark("Dust0", "dust/0", (7, 3, 6), 0, '{\n"amount": 70,\n"size": Vector3(13, 5, 11)\n}')
mark("Dust1", "dust/1", (4, 2.3, -15), 0, '{\n"amount": 140,\n"size": Vector3(30, 4, 9)\n}')
# The night shift of the surface station. A sleeper lies until something wakes it.
for i, at, face, group in (("arrival/1", (3.2, 0, 6.8), (1, 0, 0), "sleeper"), ("arrival/2", (10.6, 0, 4.6), (0, 0, -1), "wanderer"), ("link/1", (3.4, 0, -6.4), (0, 0, -1), "wanderer"),
                           ("radio/1", (9.0, 0, -5.1), (1, 0, 0), "wanderer"), ("radio/2", (12.6, 0, -8.6), (-1, 0, 0), "sleeper"), ("gallery/1", (-9.6, 0, -17.8), (0, 0, -1), "wanderer"),
                           ("gallery/2", (-5.6, 0, -12.6), (0, 0, 1), "sleeper"), ("gallery/3", (4.7, 0, -16.2), (0, 0, -1), "wanderer"), ("gallery/4", (9.8, 0, -15.6), (1, 0, 0), "sleeper"),
                           ("gallery/5", (15.2, 0, -13.2), (-1, 0, 0), "wanderer"), ("gallery/6", (16.4, 0, -18.4), (0, 0, -1), "sleeper"),
                           ("roof/1", (11.6, ROOF, -15.4), (0, 0, 1), "wanderer"), ("roof/2", (-1.6, ROOF, -13.0), (-1, 0, 0), "wanderer"), ("roof/3", (-7.2, ROOF, -19.6), (0, 0, -1), "sleeper"),
                           ("mess/1", (-1.6, 0, -7.0), (0, 0, 1), "wanderer"), ("mess/2", (-5.2, 0, -4.6), (1, 0, 0), "sleeper"), ("mess/3", (.6, 0, -4.3), (0, 0, 1), "sleeper"), ("mess/4", (-2.0, 0, -1.2), (0, 0, 1), "wanderer"),
                           ("bunk/1", (-9.4, 0, -4.4), (0, 0, 1), "sleeper"), ("bunk/2", (-8.2, 0, -7.8), (-1, 0, 0), "wanderer"),
                           ("yard/1", (-6.6, 0, 6.0), (1, 0, 0), "wanderer"), ("yard/2", (-17.6, 0, 9.6), (0, 0, -1), "wanderer"), ("yard/3", (-11.6, 0, 3.6), (0, 0, 1), "wanderer"), ("yard/4", (-9.0, 0, 11.2), (-1, 0, 0), "sleeper")):
    L.node("Infected_" + i.replace("/", "_"), "Marker3D", "Spawns", "transform = " + xf(at), "script = " + spawn, 'id = "%s"' % i, "facing = " + v3(face), 'group = "%s"' % group)
for room, stream, at, db in (("arrival", "ambience_dock", (7, 3, 6), -14), ("link", "electric_buzz_loop", (3.5, 2.4, -5), -21), ("radio", "ambience_servers", (10, 1.5, -5), -17.5),
                             ("gallery", "wind_window_loop", (-6, 2, -18.8), -8), ("stair", "wind_window_loop", (21.6, 6, -18), -13),
                             ("roof", "wind_window_loop", (2, 7, -17), -3), ("yard", "wind_window_loop", (-12, 3, 4), -6), ("mess", "electric_buzz_loop", (-1, 2.6, -9), -22), ("bunk", "wind_window_loop", (-9, 1.8, -.4), -20)):
    L.node("Bed_" + room, "Marker3D", "Ambience", "transform = " + xf(at), "script = " + bed, 'room = "%s"' % room, 'stream = "%s"' % stream, "volume_db = %g" % db)
L.save("surface_station.tscn")
print("rooms:", ", ".join("%s %d nodes" % (r_.name, len(r_.nodes)) for r_ in ROOMS), "| props known:", len(LIB))
