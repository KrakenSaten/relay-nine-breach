# The weapons found in the field: the P-12N, a tuned night version of the P-12 sidearm, the
# HK-12 pump shotgun, and the belt-fed RN-60 support gun. Original first-party work, deterministic.
#
#   blender -b --factory-startup -P tools/outbreak/build_weapons.py -- assets/models
#
# Built from the parts of the M2 weapons (tools/m2/wpn_*.py), so grips, sockets and hand poses
# are the same: the P-12N replaces pistol.glb part for part, and the shotgun has the carbine's
# grip and trigger. Origin = bore axis at the rear of the receiver, +Y forward, Z up.
import math, os, sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "m2"))
import bpy
from mathutils import Matrix
import wpn_lib as L
from wpn_lib import MB, V, X, Y, Z, rrect, boolean, union_parts, finish, join, set_origin, empty, set_parent
from wpn_parts import picatinny, socket_screw, knurl_band
import wpn_specs as S
import wpn_poses as poses
import wpn_pistol as P
import wpn_rifle as R

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
L.MATS.update({
    "gun_slate": ((0.10, 0.108, 0.118), 0.9, 0.36, None, 0),
    "gun_bronze": ((0.56, 0.30, 0.11), 1.0, 0.24, None, 0),
    "gun_ink": ((0.55, 0.55, 0.52), 0.0, 0.6, None, 0),
    "shell_red": ((0.42, 0.018, 0.012), 0.0, 0.38, None, 0),
    "gun_olive": ((0.085, 0.10, 0.055), 0.0, 0.55, None, 0),
    "lamp_lens": ((0.75, 0.8, 0.85), 0.0, 0.08, None, 0),
})


def text(s, at, size, side, mat="gun_ink"):
    """Markings on a flank: side -1 = left, read from the left; +1 = right."""
    cu = bpy.data.curves.new("mark", "FONT")
    cu.body, cu.size, cu.extrude = s, size, .00006
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.resolution_u = 2
    o = bpy.data.objects.new("mark", cu)
    L.link(o)
    u = V((0, -side * -1.0, 0))
    M = Matrix((u, V((0, 0, 1)), u.cross(V((0, 0, 1))))).transposed().to_4x4()
    M.translation = V(at)
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    me.transform(M)
    bpy.data.objects.remove(o)
    r = bpy.data.objects.new("mark", me)
    L.link(r)
    me.materials.clear()
    me.materials.append(L.mat(mat))
    return r


# ================================================================== P-12N
def night_slide():
    m = MB()
    # a chamfered top with a flat for the sight plane, and a stepped lower flank
    m.prism([(-.0122, -.0105), (.0122, -.0105), (.0128, -.0085), (.0128, .0098), (.0098, .0178), (.0074, .0195),
             (-.0074, .0195), (-.0098, .0178), (-.0128, .0098), (-.0128, -.0085)], "Y", 0, P.SLIDE_L)
    sl = m.obj("slide", "gun_slate")
    c = MB()
    c.box_mm((-.004, .086, .001), (.02, .131, .03))                                   # ejection port
    c.cyl((0, P.SLIDE_L, 0), .0073, .012, "Y", n=24)
    c.cyl((0, P.SLIDE_L, -.0084), .0034, .010, "Y", n=12)
    c.cyl((0, .160, 0), .0078, .06, "Y", n=20)                                        # room round the barrel behind the windows
    rake = Matrix.Rotation(math.radians(-24), 3, "X")
    for i in range(3):                                                                # the windows
        c.box((0, .1415 + i * .0125, .0022), (.04, .0066, .0125), rot=rake)
    c.prism(rrect(.0085, .034, .003, 3, cx=0, cy=.1545), "Z", .010, .03)              # and one from above
    for sx in (-1, 1):
        for i in range(8):                                                            # deep raked serrations
            c.box((sx * .0136, .0085 + i * .0046, .002), (.0030, .0021, .034), rot=rake)
        for i in range(2):
            c.box((sx * .0136, .1755 + i * .0046, .002), (.0026, .0018, .034), rot=rake)
        c.box((sx * .0178, .1850, -.004), (.010, .040, .05), rot=Matrix.Rotation(math.radians(sx * 9), 3, "Z"))
        c.box((sx * .0136, .092, -.0070), (.0020, .150, .0011))                       # a line along the flank
    c.prism(rrect(.0150, .044, .003, 2, cx=0, cy=.046), "Z", .0186, .03)
    c.prism(rrect(.014, .017, .002, 2, cx=0, cy=.0015), "Y", -.01, .0008)
    boolean(sl, c)
    finish(sl, .0006, 2)
    parts = [sl]
    m = MB()
    m.prism(rrect(.0140, .0430, .0028, 2, cx=0, cy=.046), "Z", .0170, .0192)
    pl = m.obj("optic_plate", "gunmetal")
    c = MB()
    for i in range(6):
        c.box((0, .034 + i * .0048, .0193), (.0090, .0014, .0010))                    # anti-glare grooves
    boolean(pl, c)
    finish(pl, .0003, 1)
    parts.append(pl)
    for yy in (.0285, .0635):
        parts.append(socket_screw("plate_screw", (0, yy, .0188), (0, 0, 1), r=.0019, h=.0006, material="gun_bronze", hex_r=.0008))
    m = MB()
    m.prism(rrect(.017, .0050, .0015, 2, cx=.0765, cy=.0060), "X", .0124, .0136)
    ex = m.obj("extractor", "gun_bronze")
    finish(ex, .0003, 1)
    parts.append(ex)
    # tall sights that clear a suppressor
    m = MB()
    m.prism([(-.0105, .0180), (.0105, .0180), (.0105, .0250), (.0080, .0290), (-.0080, .0290), (-.0105, .0250)], "Y", .0055, .0170)
    rs = m.obj("rear_sight_p", "gunmetal")
    c = MB()
    c.prism(rrect(.0038, .010, .0012, 2, cx=0, cy=.0305), "Y", 0, .02)
    c.box((0, .0045, .0285), (.03, .003, .004), rot=Matrix.Rotation(math.radians(-30), 3, "X"))
    boolean(rs, c)
    finish(rs, .0003, 1)
    parts.append(rs)
    m = MB()
    m.prism([(-.0018, .0180), (.0018, .0180), (.0018, .0283), (.0012, .0290), (-.0012, .0290), (-.0018, .0283)], "Y", .1770, .1840)
    fs = m.obj("front_sight_p", "gunmetal")
    finish(fs, .0002, 1)
    parts.append(fs)
    for cx, cz, yy in ((-.0056, .0242, .0053), (.0056, .0242, .0053), (0, .0252, .1768)):
        m = MB()
        m.lathe([(0, -.0004), (.0014, -.0004), (.0014, .0004), (0, .0004)], "Y", 12, off=(cx, yy, cz))
        parts.append(m.obj("tritium_dot", "tritium"))
        m = MB()
        m.lathe([(.0014, -.0006), (.0021, -.0006), (.0021, .0003), (.0014, .0003), (.0014, -.0006)], "Y", 12, off=(cx, yy, cz), cap0=False, cap1=False)
        parts.append(m.obj("tritium_ring", "steel"))
    parts.append(text("P-12N", (-.01283, .066, .0030), .0092, -1))
    parts.append(text("NIGHT SERVICE  9 MM", (-.01283, .066, -.0036), .0030, -1))
    parts.append(text("RELAY NINE  No. 0911", (.01283, .064, -.0035), .0030, 1))
    return join(parts, "slide")


def night_barrel():
    m = MB()
    prof = [(0, .080), (.0067, .080), (.0067, .1885)]
    y = .1885
    while y < .2020:                                                                  # thread
        prof += [(.0061, y + .0002), (.0066, y + .0006)]
        y += .0010
    prof += [(.0058, .2030), (.0032, .2030), (.0026, .2020), (.0026, .185), (0, .185)]
    m.lathe(prof, "Y", 24)
    b = m.obj("barrel", "gun_bronze")
    u = MB()
    u.box_mm((-.0086, .086, -.004), (.0086, .130, .0098))
    union_parts(b, u)
    c = MB()
    c.box((0, .106, .0098), (.004, .006, .0016))
    for i in range(6):                                                                # flutes, seen through the windows
        a = math.tau * i / 6 + math.pi / 6
        c.cyl((.0079 * math.cos(a), .157, .0079 * math.sin(a)), .0021, .046, "Y", n=10)
    boolean(b, c)
    finish(b, .0003, 1)
    return b


def thread_cap():
    m = MB()
    knurl_band(m, (0, .1960, 0), (0, 1, 0), .0089, .0125, teeth=30, depth=.0006, grooves=2)
    o = m.obj("flash_hider", "gunmetal")
    c = MB()
    c.cyl((0, .2025, 0), .0046, .006, "Y", n=16)
    boolean(o, c)
    return o


def night_trigger():
    o = P._trigger()
    d = o.data
    d.materials.clear()
    d.materials.append(L.mat("gun_bronze"))
    c = MB()
    for t in (.40, .62, .82):                                                         # skeletonised
        c.cyl((0, .0838 - .0072 * t ** 1.5, -.0215 - .0236 * t), .0011, .02, "X", n=10)
    boolean(o, c)
    return o


def night_frame():
    fr = P._frame()
    parts = [fr]
    f, g = S.PG_FWD, S.PG_AXIS
    m = MB()
    for sx in (-1, 1):                                                                # stippled panels
        for i in range(13):
            for j in range(8):
                u, w = -.0105 + j * .003 + (i % 2) * .0015, .044 + i * .0036
                if (abs(u) > .0100) or (i in (0, 12) and abs(u) > .008):
                    continue
                cc = S.PG_TOP + g * w + f * u + X * sx * .0147
                m.lathe([(.00125, 0), (.00095, .0007), (0, .0009)], n=6, off=cc, axis_vec=X * sx, cap0=False)
    st = m.obj("stipple", "rubber")
    parts.append(st)
    for sx in (-1, 1):
        parts.append(socket_screw("frame_pin", (sx * .0121, .1180, -.0170), (sx, 0, 0), r=.0021, h=.0007, material="gun_bronze", hex_r=.0009))
        parts.append(socket_screw("frame_pin", (sx * .0121, .0330, -.0170), (sx, 0, 0), r=.0017, h=.0005, material="gunmetal", hex_r=.0007))
    # an extended release and the lamp on the rail
    m = MB()
    m.prism(rrect(.0085, .0072, .0022, 2, cx=.0475, cy=-.0335), "X", -.0176, -.0155)
    rel = m.obj("mag_catch", "gun_bronze")
    finish(rel, .0004, 1)
    parts.append(rel)
    m = MB()
    m.prism(rrect(.0250, .0190, .0050, 4, cx=0, cy=-.0455), "Y", .1270, .1700)
    lamp = m.obj("weapon_lamp", "gunmetal")
    u = MB()
    u.lathe([(0, .165), (.0118, .165), (.0128, .172), (.0128, .1870), (.0118, .1880), (0, .1880)], "Y", 28, off=(0, 0, -.0465))
    u.box_mm((-.0125, .134, -.0400), (.0125, .166, -.0345))
    union_parts(lamp, u)
    c = MB()
    c.lathe([(0, .1835), (.0104, .1835), (.0108, .195), (0, .195)], "Y", 28, off=(0, 0, -.0465))
    for i in range(5):                                                                # cooling fins
        c.tube([(.02 * math.cos(math.tau * k / 24), .02 * math.sin(math.tau * k / 24)) for k in range(24)],
               [(.0119 * math.cos(math.tau * k / 24), .0119 * math.sin(math.tau * k / 24)) for k in range(24)], "Y", .1725 + i * .0021, .1735 + i * .0021, off=(0, 0, -.0465))
    boolean(lamp, c)
    finish(lamp, .0005, 1)
    parts.append(lamp)
    for sx in (-1, 1):
        m = MB()
        m.prism(rrect(.0110, .0060, .002, 2, cx=.1300, cy=-.0440), "X", sx * .0122, sx * .0142)
        sw = m.obj("lamp_switch", "rubber")
        finish(sw, .0004, 1)
        parts.append(sw)
        parts.append(socket_screw("lamp_screw", (sx * .0124, .1520, -.0375), (sx, 0, 0), r=.0026, h=.0010, material="gun_bronze", hex_r=.0011))
    return join(parts, "frame")


def lamp_lens():
    m = MB()
    m.lathe([(0, .1842), (.0103, .1842), (.0100, .1850), (.0060, .1862), (0, .1866)], "Y", 28, off=(0, 0, -.0465))
    return m.obj("lamp_lens", "lamp_lens")


def night_mag():
    mg = P._mag()
    m = MB()                                                                          # extended floor plate
    rings = [[V((x, y + .002, z)) for x, y in rrect(2 * P.MAG_HW + w, 2 * P.MAG_HD + d, .0045, 3)]
             for z, w, d in ((-P.MAG_LEN + .003, .0040, .0060), (-P.MAG_LEN - .007, .0044, .0066), (-P.MAG_LEN - .0125, .0024, .0040))]
    m.loft(rings)
    b = m.obj("mag_base", "gun_bronze")
    c = MB()
    for i in range(2):
        c.box((0, -.0165, -P.MAG_LEN - .0030 - i * .0032), (.05, .0030, .0012))
    boolean(b, c)
    finish(b, .0008, 2)
    return join([mg, b], "mag")


def build_pistol():
    L.reset()
    root = empty("Pistol", loc=(0, 0, 0), size=.04)
    mg = night_mag()
    Mm = P.mag_matrix()
    mg.matrix_world = Mm @ mg.matrix_world
    for o in (night_slide(), night_frame(), night_barrel(), night_trigger(), mg, thread_cap(), lamp_lens()):
        print("  part %-14s %d" % (o.name, L.tris(o)))
        set_parent(o, root)
    empty("sock_muzzle", loc=(0, .2095, 0), parent=root)
    empty("sock_iron", loc=(0, 0, .0290), parent=root)
    empty("sock_eject", loc=(.020, .110, .010), parent=root)
    empty("sock_mag", M=Mm, parent=root)
    for n, M in poses.pistol_hand_sockets(Mm).items():
        empty(n, M=M, parent=root, size=.03)
    L.smart_uv([o for o in bpy.context.scene.objects if o.type == "MESH"])
    L.export_glb(os.path.join(OUT, "pistol_night.glb"))


# ================================================================== HK-12
TUBE_Z = -.0292
FORE_Z = -.0205            # the middle of the fore-end
FORE_Y = .345


def guard():
    """The trigger guard and the cross-bolt safety, shared by the two long guns."""
    parts = []
    m = MB()
    m.prism([(.046, -.0345), (.122, -.0345), (.121, -.050), (.112, -.0655), (.100, -.0690), (.056, -.0690), (.046, -.0640)], "X", -.0068, .0068)
    g = m.obj("guard", "polymer")
    c = MB()
    c.prism([(.050, -.0345), (.1165, -.0345), (.1155, -.0490), (.1080, -.0610), (.0985, -.0640), (.0585, -.0640), (.050, -.0600)], "X", -.02, .02)
    boolean(g, c)
    finish(g, .0010, 2)
    parts.append(g)
    m = MB()
    m.cyl((0, .1185, -.0400), .0042, .0190, "X", n=16)                                # cross-bolt safety
    sb = m.obj("safety", "gun_bronze")
    finish(sb, .0006, 1)
    parts.append(sb)
    return parts


def receiver():
    m = MB()
    m.prism([(-.006, -.0360), (.112, -.0360), (.192, -.0415), (.192, .0170), (.186, .0215), (.012, .0215), (-.006, .0150)], "X", -.0165, .0165)
    o = m.obj("receiver", "gun_slate")
    c = MB()
    c.prism(rrect(.066, .0190, .004, 3, cx=.148, cy=.0045), "X", .004, .03)           # ejection port
    c.box((0, .152, .0045), (.0290, .076, .0200))
    c.prism(rrect(.0215, .066, .006, 3, cx=0, cy=.150), "Z", -.06, -.0300)            # loading port
    c.prism(rrect(.150, .0045, .002, 2, cx=.094, cy=-.0255), "X", .0157, .03)
    c.prism(rrect(.052, .016, .003, 2, cx=.040, cy=.0010), "X", .0157, .03)
    boolean(o, c)
    finish(o, .0010, 2)
    parts = [o, picatinny("top_rail", .010, .182, .0212, material="gunmetal")]
    for y, z in ((.022, -.024), (.106, -.028), (.180, -.030)):
        for sx in (-1, 1):
            parts.append(socket_screw("rec_pin", (sx * .0164, y, z), (sx, 0, 0), r=.0030, h=.0009, material="gun_bronze" if y > .1 else "gunmetal"))
    parts += guard()
    # shell carrier on the left flank
    m = MB()
    m.prism(rrect(.132, .0300, .003, 2, cx=.106, cy=-.0025), "X", -.0190, -.0160)
    for i in range(6):
        m.prism(rrect(.0030, .0190, .001, 1, cx=.0465 + i * .0238, cy=-.0020), "X", -.0310, -.0180)
    ca = m.obj("carrier", "polymer")
    finish(ca, .0006, 1)
    parts.append(ca)
    for i in range(5):
        parts += shell((-.0295, .0584 + i * .0238, .0010), "Z", flip=True)
    parts.append(text("HK-12", (.01655, .040, .0030), .0105, 1))
    parts.append(text("12 GAUGE  2 3/4 IN.", (.01655, .040, -.0052), .0034, 1))
    return join(parts, "receiver")


def shell(at, axis="Y", flip=False):
    """A 12-gauge cartridge round its middle; brass to the rear (or up)."""
    s = 1 if flip else -1
    a = {"Y": Y, "Z": Z}[axis] * s
    m = MB()
    m.lathe([(.0112, .0290), (.0112, .0278), (.0103, .0274), (.0103, .0130), (0, .0130)], n=18, off=at, axis_vec=a, cap0=True)
    m.lathe([(0, .0290), (.0112, .0290)], n=18, off=at, axis_vec=a, cap0=False, cap1=False)
    b = m.obj("shell_brass", "copper")
    m = MB()
    m.lathe([(0, .0135), (.0100, .0135), (.0100, -.0270), (.0090, -.0288), (.0040, -.0276), (0, -.0270)], n=18, off=at, axis_vec=a)
    h = m.obj("shell_hull", "shell_red")
    return [b, h]


def barrel_group():
    m = MB()
    m.lathe([(0, .188), (.0128, .188), (.0128, .204), (.0112, .208), (.0112, .5560), (.0104, .5580), (.0092, .5580), (.0092, .520), (0, .520)], "Y", 28)
    m.lathe([(0, .188), (.0130, .188), (.0130, .5180), (.0142, .5190), (.0142, .5330), (.0120, .5360), (0, .5360)], "Y", 28, off=(0, 0, TUBE_Z))
    m.prism(rrect(.0200, .0440, .008, 3, cx=0, cy=-.0146), "Y", .4990, .5120)          # the ring that ties them
    o = m.obj("barrel", "gunmetal")
    finish(o, .0005, 1)
    # heat shield
    n = 14
    ring = lambda r: [(r * math.cos(math.radians(-22 + 224 * k / n)), r * math.sin(math.radians(-22 + 224 * k / n))) for k in range(n + 1)]
    m = MB()
    m.prism(ring(.0172) + ring(.0160)[::-1], "Y", .2060, .4900)
    sh = m.obj("heat_shield", "gun_slate")
    c = MB()
    for i in range(9):
        for ang in (90, 38, 142):
            a = math.radians(ang)
            d = V((math.cos(a), 0, math.sin(a)))
            u = V((0, 1, 0))
            c.prism(rrect(.0170, .0058, .0028, 3), a0=.012, a1=.022, off=(0, .2270 + i * .0300 + (.0 if ang == 90 else .015 if i < 8 else 0), 0), basis=(u, d.cross(u), d))
    boolean(sh, c)
    finish(sh, .0003, 1)
    # sights: ghost ring, and a post with a bronze blade
    m = MB()
    m.box_mm((-.0100, .016, .0300), (.0100, .036, .0350))
    m.box_mm((-.0100, .020, .0340), (-.0074, .032, .0560))
    m.box_mm((.0074, .020, .0340), (.0100, .032, .0560))
    m.tube([(.0062 * math.cos(math.tau * k / 24), .0062 * math.sin(math.tau * k / 24)) for k in range(24)],
           [(.0043 * math.cos(math.tau * k / 24), .0043 * math.sin(math.tau * k / 24)) for k in range(24)], "Y", .0245, .0275, off=(0, 0, .0480))
    m.box_mm((-.0018, .0245, .0345), (.0018, .0275, .0425))
    rs = m.obj("ghost_ring", "gunmetal")
    finish(rs, .0004, 1)
    m = MB()
    m.prism([(.522, .0095), (.552, .0095), (.548, .0300), (.540, .0400), (.534, .0400)], "X", -.0030, .0030)
    m.box_mm((-.0011, .5350, .0395), (.0011, .5400, .0480))
    m.box_mm((-.0078, .5330, .0370), (-.0060, .5430, .0520))
    m.box_mm((.0060, .5330, .0370), (.0078, .5430, .0520))
    m.box_mm((-.0078, .5330, .0350), (.0078, .5430, .0385))
    fs = m.obj("front_post", "gunmetal")
    finish(fs, .0004, 1)
    m = MB()
    m.lathe([(0, -.0004), (.0011, -.0004), (.0011, .0004), (0, .0004)], "Y", 10, off=(0, .5348, .0464))
    dot = m.obj("dot", "tritium")
    return join([o, sh, rs, fs, dot], "barrel")


def fore_end():
    y0, y1 = FORE_Y - .068, FORE_Y + .068
    pr = [(-.0150, .0215), (-.0235, .0140), (-.0235, -.0120), (-.0145, -.0265), (.0145, -.0265), (.0235, -.0120), (.0235, .0140), (.0150, .0215)]
    m = MB()
    rings = []
    for y, k in ((y0, .90), (y0 + .008, 1), (y1 - .012, 1), (y1, .86)):
        rings.append([V((x * k, y, FORE_Z + z * k)) for x, z in pr])
    m.loft(rings)
    o = m.obj("pump", "polymer")
    c = MB()
    c.cyl((0, FORE_Y, 0), .0185, .2, "Y", n=28)                                       # clears the heat shield
    for i in range(8):                                                                # grip ribs
        y = y0 + .0200 + i * .0125
        for s in (-1, 1):
            c.box((s * .0243, y, FORE_Z - .001), (.0034, .0052, .0290), rot=Matrix.Rotation(math.radians(12), 3, "X"))
        c.box((0, y, FORE_Z - .0273), (.0240, .0052, .0034))
    boolean(o, c)
    finish(o, .0012, 2)
    m = MB()
    for s in (-1, 1):
        m.box_mm((s * .0150 - .0012, .150, TUBE_Z - .0040), (s * .0150 + .0012, y0 + .02, TUBE_Z + .0040))    # action bars
    b = m.obj("bars", "steel")
    finish(b, .0004, 1)
    return join([o, b], "pump")


def bolt():
    m = MB()
    m.box_mm((-.0120, .112, -.0050), (.0128, .184, .0135))
    o = m.obj("bolt", "steel")
    c = MB()
    c.prism(rrect(.030, .004, .0015, 2, cx=.140, cy=.0090), "X", .0118, .02)
    boolean(o, c)
    finish(o, .0012, 2)
    return o


def stock():
    m = MB()
    side = [(.004, .0150), (-.030, .0135), (-.075, .0060), (-.236, .0010), (-.240, -.004), (-.240, -.1130), (-.232, -.1180), (-.214, -.1150),
            (-.110, -.0660), (-.055, -.0480), (-.020, -.0400), (.004, -.0360)]
    m.prism(side, "X", -.0165, .0165)
    o = m.obj("stock", "polymer")
    c = MB()
    for s in (-1, 1):
        c.prism([(-.090, -.0160), (-.206, -.0190), (-.206, -.0880), (-.120, -.0480), (-.090, -.0380)], "X", s * .0118, s * .03)
    boolean(o, c)
    finish(o, .0055, 3)
    m = MB()
    m.prism([(-.2385, .0015), (-.2570, -.0010), (-.2590, -.0560), (-.2570, -.1170), (-.2385, -.1165)], "X", -.0168, .0168)
    pad = m.obj("pad", "rubber")
    c = MB()
    for i in range(7):
        c.box((0, -.2590, -.0120 - i * .0150), (.05, .0050, .0036))
    boolean(pad, c)
    finish(pad, .0030, 2)
    m = MB()
    m.prism(rrect(.090, .0140, .005, 3, cx=-.120, cy=.0085), "X", -.0120, .0120)       # cheek piece
    ch = m.obj("cheek", "rubber")
    finish(ch, .0035, 2)
    return [o, pad, ch]


def build_shotgun():
    L.reset()
    root = empty("Shotgun", loc=(0, 0, 0), size=.05)
    tr = R._trigger()
    tr.data.materials.clear()
    tr.data.materials.append(L.mat("gun_bronze"))
    body = join(stock() + R._grip(), "stock")
    pump = fore_end()
    load = join(shell((0, 0, 0)), "shell_load")
    load.matrix_world = Matrix.Translation(V((0, .150, -.050)))
    for o in (receiver(), barrel_group(), pump, bolt(), tr, body, load):
        print("  part %-14s %d" % (o.name, L.tris(o)))
        set_parent(o, root)
    empty("sock_muzzle", loc=(0, .560, 0), parent=root)
    empty("sock_eject", loc=(.028, .148, .006), parent=root)
    empty("sock_iron", loc=(0, 0, .0480), parent=root)
    r = poses.rifle_hand_sockets()
    empty("sock_hand_R", M=r["sock_hand_R"], parent=root, size=.03)
    # the carbine's hold, moved from its handguard to the fore-end, which has the same width
    d = V((0, FORE_Y - S.HAND_L_Y, FORE_Z - .5 * (S.RAIL_Z0 + S.HG_BOTTOM) - .003))
    hold = Matrix.Translation(d) @ r["sock_hand_L"]
    empty("sock_hand_L", M=hold, parent=pump, size=.03)
    empty("sock_hand_L_load", M=Matrix.Translation(V((0, .150 - FORE_Y, -.034))) @ hold, parent=root, size=.03)
    L.smart_uv([o for o in bpy.context.scene.objects if o.type == "MESH"])
    L.export_glb(os.path.join(OUT, "shotgun.glb"))


# ================================================================== RN-60
# The support gun: belt-fed, open bolt, a cover that swings up on a hinge at its front.
HINGE = V((0, .2860, .0300))
PITCH = .0148                      # between two rounds of the belt
BELT = [(.0010, .0300), (-.0140, .0300), (-.0288, .0296), (-.0425, .0245), (-.0520, .0132), (-.0560, -.0010), (-.0568, -.0158), (-.0570, -.0306), (-.0570, -.0454)]
BELT_Y = .1500                     # the middle of a round
LMG_FORE = .3680


def ringed(r0, r1, a0, a1, y0, y1, n=18, off=(0, 0, 0)):
    """A curved plate: part of a tube round Y, from angle a0 to a1 (degrees)."""
    ring = lambda r: [(r * math.cos(math.radians(a0 + (a1 - a0) * k / n)), r * math.sin(math.radians(a0 + (a1 - a0) * k / n))) for k in range(n + 1)]
    m = MB()
    m.prism(ring(r1) + ring(r0)[::-1], "Y", y0, y1, off=off)
    return m


def lmg_receiver():
    m = MB()
    m.prism([(-.0215, -.0330), (-.0185, -.0360), (.0185, -.0360), (.0215, -.0330), (.0215, .0235), (-.0215, .0235)], "Y", -.0060, .3020)
    o = m.obj("receiver", "gun_slate")
    c = MB()
    c.box_mm((-.0165, .020, -.0200), (.0165, .280, .0300))                            # hollow under the cover
    c.prism(rrect(.074, .0150, .003, 3, cx=.150, cy=-.0110), "X", .010, .03)          # ejection port
    c.prism(rrect(.150, .0050, .0024, 3, cx=.172, cy=.0080), "X", .010, .03)          # slot of the cocking handle
    for s in (-1, 1):
        c.prism(rrect(.150, .0070, .003, 3, cx=.205, cy=-.0270), "X", s * .0204, s * .03)     # pressed grooves
        c.prism(rrect(.060, .0220, .004, 3, cx=.040, cy=-.0060), "X", s * .0206, s * .03)
    c.box_mm((-.03, .110, .0185), (-.0100, .190, .0300))                              # where the belt goes in
    boolean(o, c)
    finish(o, .0011, 2)
    parts = [o]
    m = MB()
    m.box_mm((-.0225, .1080, .0165), (.0150, .1920, .0195))                           # feed tray
    m.box_mm((-.0360, .1080, .0165), (-.0215, .1120, .0290))
    m.box_mm((-.0360, .1880, .0165), (-.0215, .1920, .0290))
    m.box_mm((-.0360, .1080, .0150), (-.0215, .1920, .0180))
    tr = m.obj("tray", "steel")
    finish(tr, .0006, 1)
    parts.append(tr)
    for s in (-1, 1):                                                                 # rivets
        for y, z in ((.012, .0165), (.070, .0165), (.090, -.0290), (.225, .0165), (.255, .0165), (.292, .0165), (.292, -.0180), (.292, -.0300), (.120, -.0310), (.012, -.0270)):
            m = MB()
            m.lathe([(.0027, 0), (.0025, .0009), (.0014, .0014), (0, .0015)], n=12, off=(s * .0214, y, z), axis_vec=X * s, cap0=False)
            parts.append(m.obj("rivet", "gunmetal"))
        parts.append(socket_screw("rec_pin", (s * .0214, .2700, -.0110), (s, 0, 0), r=.0042, h=.0011, material="gun_bronze"))
    m = MB()
    m.prism(rrect(.0440, .0620, .004, 3, cx=0, cy=-.0070), "Y", .2980, .3120)          # trunnion
    m.prism([(-.0195, -.0370), (.0195, -.0370), (.0195, .0200), (-.0195, .0200)], "Y", -.0120, -.0050)
    tn = m.obj("trunnion", "gunmetal")
    finish(tn, .0010, 2)
    parts.append(tn)
    # hinge lugs and the rear sight, a ghost ring between ears
    m = MB()
    for s in (-1, 1):
        m.box_mm((s * .0185 - .0030, .2780, .0200), (s * .0185 + .0030, .2940, .0360))
    m.cyl((0, HINGE.y, HINGE.z), .0030, .0440, "X", n=14)
    m.box_mm((-.0150, -.0040, .0200), (.0150, .0160, .0340))
    for s in (-1, 1):
        m.prism([(.0000, .0330), (.0140, .0330), (.0120, .0700), (.0060, .0720), (.0020, .0700)], "X", s * .0126 - .0016, s * .0126 + .0016)
    m.tube(L.circle2(.0068, 28), L.circle2(.0047, 28), "Y", .0045, .0078, off=(0, 0, .0620))
    m.box_mm((-.0020, .0045, .0335), (.0020, .0078, .0560))
    lg = m.obj("lugs", "gunmetal")
    finish(lg, .0005, 1)
    parts.append(lg)
    m = MB()
    knurl_band(m, (.0165, .0062, .0420), (1, 0, 0), .0050, .0060, teeth=20, depth=.0005, grooves=1)     # its drum
    parts.append(m.obj("drum", "gun_bronze"))
    parts += guard()
    # the bracket that takes the ammunition box
    m = MB()
    m.box_mm((-.0640, .1220, -.0400), (.0190, .2300, -.0360))
    m.box_mm((-.0800, .1660, -.0520), (-.0760, .1860, -.0360))
    m.box_mm((-.0800, .1660, -.0400), (-.0600, .1860, -.0360))
    b = m.obj("bracket", "gunmetal")
    c = MB()
    c.box_mm((-.0700, .1140, -.05), (-.0470, .1880, -.03))
    boolean(b, c)
    finish(b, .0007, 1)
    parts.append(b)
    parts.append(text("RN-60", (.02165, .245, -.0060), .0100, 1))
    parts.append(text("SUPPORT  7.62 MM", (.02165, .245, -.0145), .0034, 1))
    parts.append(text("RN-60", (-.02165, .048, -.0040), .0110, -1))
    parts.append(text("RELAY NINE  No. 0060", (-.02165, .245, -.0060), .0036, -1))
    return join(parts, "receiver")


def lmg_cover():
    prof = [(-.0215, .0240), (.0215, .0240), (.0215, .0360), (.0150, .0460), (-.0150, .0460), (-.0215, .0360)]
    m = MB()
    rings = []
    for y, k in ((.0240, .74), (.0400, .94), (.0560, 1), (.2560, 1), (.2700, .86), (.2800, .62)):
        rings.append([V((x, y, .0240 + (z - .0240) * k)) for x, z in prof])
    m.loft(rings)
    o = m.obj("feed_cover", "gun_slate")
    c = MB()
    c.box_mm((-.0165, .034, .0100), (.0165, .270, .0375))
    c.box_mm((-.03, .108, .0100), (-.0100, .192, .0375))                              # over the belt
    for i in range(3):                                                                # ribs pressed into the top
        c.prism(rrect(.0050, .150, .0024, 3, cx=-.0088 + i * .0088, cy=.155), "Z", .0448, .06)
    for s in (-1, 1):
        for i in range(6):
            c.box((s * .0190, .0420 + i * .0050, .0420), (.0100, .0020, .0140))        # finger grooves by the latch
    boolean(o, c)
    finish(o, .0010, 2)
    p = [o]
    m = MB()
    m.box_mm((-.0040, .060, .0300), (.0040, .250, .0370))                             # the feed lever inside
    for y in (.120, .176):
        m.box_mm((-.0150, y - .006, .0315), (.0120, y + .006, .0372))
    fl = m.obj("lever", "steel")
    finish(fl, .0008, 1)
    p.append(fl)
    m = MB()
    m.cyl((0, .0290, .0330), .0044, .0520, "X", n=16)                                 # latch
    la = m.obj("latch", "gun_bronze")
    finish(la, .0007, 1)
    p.append(la)
    m = MB()
    m.prism(rrect(.0180, .0520, .002, 2, cx=0, cy=.235), "Z", .0455, .0463)
    p.append(m.obj("plate", "gun_ink"))
    r = join(p, "feed_cover")
    set_origin(r, HINGE)
    return r


def lmg_barrel():
    m = MB()
    m.lathe([(0, .3000), (.0135, .3000), (.0135, .3280), (.0112, .3340), (.0108, .5300), (.0098, .5340), (.0092, .6900), (.0060, .6900), (.0044, .6880), (.0044, .640), (0, .640)], "Y", 30)
    o = m.obj("barrel", "gunmetal")
    c = MB()
    for i in range(6):                                                                # long flutes
        a = math.tau * (i + .5) / 6
        c.prism(rrect(.130, .0040, .0019, 3), a0=.0096, a1=.02, off=(0, .4320, 0), basis=(Y, V((-math.sin(a), 0, math.cos(a))), V((math.cos(a), 0, math.sin(a)))))
    boolean(o, c)
    finish(o, .0004, 1)
    return o


def lmg_front():
    p = []
    m = MB()                                                                          # gas block, tube and sight base
    m.prism(rrect(.0260, .0520, .007, 3, cx=0, cy=-.0130), "Y", .5240, .5520)
    m.lathe([(0, .300), (.0090, .300), (.0090, .5240), (0, .5240)], "Y", 22, off=(0, 0, -.0270))
    m.lathe([(0, .5520), (.0074, .5520), (.0074, .5640), (.0060, .5660), (0, .5660)], "Y", 18, off=(0, 0, -.0270))
    m.lathe([(.0092, .6060), (.0142, .6060), (.0142, .6280), (.0092, .6280)], "Y", 26, cap0=False, cap1=False)
    m.prism([(.6070, .0100), (.6270, .0100), (.6230, .0400), (.6140, .0520), (.6100, .0520)], "X", -.0036, .0036)
    m.box_mm((-.0011, .6100, .0510), (.0011, .6150, .0620))
    for s in (-1, 1):
        m.prism([(.6080, .0480), (.6200, .0480), (.6180, .0690), (.6100, .0690)], "X", s * .0088 - .0011, s * .0088 + .0011)
    m.box_mm((-.0099, .6080, .0470), (.0099, .6200, .0500))
    b = m.obj("block", "gunmetal")
    finish(b, .0006, 1)
    p.append(b)
    m = MB()
    m.lathe([(0, -.0004), (.0011, -.0004), (.0011, .0004), (0, .0004)], "Y", 10, off=(0, .6098, .0602))
    p.append(m.obj("dot", "tritium"))
    # a cone at the muzzle, slotted
    m = MB()
    m.lathe([(.0060, .6820), (.0125, .6820), (.0125, .6980), (.0108, .7020), (.0112, .7120), (.0158, .7520), (.0142, .7520), (.0080, .7060), (.0060, .7060)], "Y", 28, cap0=False, cap1=False)
    m.lathe([(.0060, .6820), (.0060, .7060)], "Y", 28, cap0=False, cap1=False)
    fl = m.obj("cone", "gunmetal")
    c = MB()
    for i in range(5):
        a = math.tau * i / 5 + math.pi / 2
        c.prism(rrect(.0260, .0036, .0016, 3), a0=.006, a1=.03, off=(0, .7300, 0), basis=(Y, V((-math.sin(a), 0, math.cos(a))), V((math.cos(a), 0, math.sin(a)))))
    boolean(fl, c)
    p.append(fl)
    # heat shield over the barrel, three rows of slots
    sh = ringed(.0178, .0192, -14, 194, .3120, .5200, 20).obj("heat_shield", "gun_slate")
    c = MB()
    for i in range(7):
        for k, ang in enumerate((90, 44, 136, 8, 172)):
            a = math.radians(ang)
            y = .3310 + i * .0280 + (.0140 if k in (1, 2) else 0)
            if y > .5080:
                continue
            c.prism(rrect(.0170, .0074, .0034, 4), a0=.012, a1=.026, off=(0, y, 0), basis=(Y, V((-math.sin(a), 0, math.cos(a))), V((math.cos(a), 0, math.sin(a)))))
    boolean(sh, c)
    finish(sh, .0003, 1)
    p.append(sh)
    # the lower handguard
    y0, y1 = .3130, .4640
    pr = [(-.0200, .0040), (-.0262, -.0060), (-.0262, -.0260), (-.0165, -.0410), (.0165, -.0410), (.0262, -.0260), (.0262, -.0060), (.0200, .0040)]
    m = MB()
    m.loft([[V((x * k, y, -.0180 + (z + .0180) * k)) for x, z in pr] for y, k in ((y0, .95), (y0 + .006, 1), (y1 - .014, 1), (y1, .80))])
    hg = m.obj("handguard", "polymer")
    c = MB()
    c.cyl((0, .39, 0), .0200, .3, "Y", n=30)
    for i in range(9):
        y = y0 + .0200 + i * .0136
        for s in (-1, 1):
            c.box((s * .0270, y, -.0160), (.0034, .0056, .0230), rot=Matrix.Rotation(math.radians(16), 3, "X"))
        c.box((0, y, -.0416), (.0260, .0056, .0030))
    boolean(hg, c)
    finish(hg, .0013, 2)
    p.append(hg)
    # carrying handle, laid over to the right
    m = MB()
    m.cyl_between((.0150, .4700, .0100), (.0400, .4700, .0230), .0034, 12)
    m.cyl_between((.0400, .4740, .0230), (.0400, .3600, .0230), .0034, 12)
    m.box_mm((.0100, .4600, .0020), (.0210, .4800, .0160))
    ha = m.obj("handle", "gunmetal")
    finish(ha, .0004, 1)
    p.append(ha)
    m = MB()
    m.lathe([(0, .3580), (.0070, .3580), (.0086, .3640), (.0078, .3850), (.0088, .4100), (.0078, .4350), (.0084, .4560), (.0060, .4620), (0, .4620)], "Y", 18, off=(.0400, 0, .0230))
    p.append(m.obj("handle_grip", "rubber"))
    # bipod, folded forward under the barrel
    m = MB()
    m.prism(rrect(.0420, .0150, .005, 3, cx=0, cy=-.0330), "Y", .5640, .5800)
    for s in (-1, 1):
        m.cyl_between((s * .0190, .5700, -.0330), (s * .0150, .7300, -.0290), .0056, 14)
        m.cyl_between((s * .0152, .7200, -.0292), (s * .0146, .7560, -.0284), .0042, 14)
        m.cyl((s * .0190, .5720, -.0330), .0080, .0100, "X", n=16)
    bp = m.obj("bipod", "gunmetal")
    finish(bp, .0005, 1)
    p.append(bp)
    for s in (-1, 1):
        m = MB()
        m.prism(rrect(.0200, .0140, .003, 2, cx=s * .0146, cy=-.0290), "Y", .7540, .7600)
        f = m.obj("foot", "rubber")
        finish(f, .0010, 1)
        p.append(f)
        m = MB()
        m.lathe([(.0056, .640), (.0068, .640), (.0068, .652), (.0056, .652)], "Y", 14, off=(s * .0169, 0, -.0312), cap0=False, cap1=False)
        p.append(m.obj("collar", "gun_bronze"))
    return join(p, "front")


def lmg_round(i):
    """One round of the belt with its link, round its own middle."""
    x, z = BELT[i]
    m = MB()
    m.lathe([(0, -.0350), (.0054, -.0350), (.0058, -.0344), (.0058, -.0326), (.0050, -.0320), (.0059, -.0306), (.0056, .0030), (.0040, .0085), (.0040, .0150), (0, .0150)], "Y", 14)
    b = m.obj("case", "gun_bronze")
    m = MB()
    m.lathe([(.0039, .0145), (.0039, .0200), (.0028, .0300), (.0010, .0355), (0, .0360)], "Y", 14, cap0=False)
    tip = m.obj("tip", "copper")
    m = MB()
    for y in (-.0190, -.0040):
        m.tube(L.circle2(.0068, 14), L.circle2(.0058, 14), "Y", y - .0035, y + .0035)
    j = BELT[min(i + 1, len(BELT) - 1)]
    d = V((j[0] - x, 0, j[1] - z)) if i + 1 < len(BELT) else V((0, 0, -PITCH))
    m.cyl_between(V((0, -.0115, 0)) + d * .30, V((0, -.0115, 0)) + d * .70, .0040, 8)
    k = m.obj("link", "gunmetal")
    o = join([b, tip, k], "belt_%d" % i)
    o.matrix_world = Matrix.Translation(V((x, BELT_Y, z)))
    return o


def lmg_box():
    x0, x1, y0, y1, z0, z1 = -.0950, .0230, .1200, .2320, -.1560, -.0420
    m = MB()
    m.box_mm((x0, y0, z0), (x1, y1, z1))
    o = m.obj("mag_box", "gun_olive")
    c = MB()
    c.box_mm((-.0700, .1120, z1 - .010), (-.0450, .1880, z1 + .01))                    # the belt leaves here
    for s, y in ((-1, y0), (1, y1)):
        c.prism(rrect(.080, .062, .006, 3, cx=(x0 + x1) / 2, cy=-.102), "Y", y - .0014 if s > 0 else y - .01, y + .01 if s > 0 else y + .0014)
    c.prism(rrect(.080, .062, .006, 3, cx=(y0 + y1) / 2, cy=-.102), "X", x0 - .01, x0 + .0014)
    boolean(o, c)
    finish(o, .0030, 3)
    p = [o]
    m = MB()
    m.box_mm((x0 - .0012, y0 - .0012, z1 - .0160), (x1 + .0012, y1 + .0012, z1 - .0110))
    m.box_mm((x0 - .0030, .1640, z1 - .0360), (x0, .1880, z1 - .0040))
    b = m.obj("band", "gunmetal")
    finish(b, .0006, 1)
    p.append(b)
    p.append(text("7.62 MM", (x0 + .0010, .176, -.0960), .0150, -1))
    p.append(text("100 LINKED", (x0 + .0010, .176, -.1140), .0088, -1))
    r = join(p, "mag")
    set_origin(r, V((-.036, .176, -.0420)))
    return r


def lmg_cocking():
    m = MB()
    m.box_mm((.0170, .2180, .0060), (.0290, .2420, .0100))
    m.cyl_between((.0270, .2300, .0080), (.0440, .2300, .0080), .0040, 14)
    a = m.obj("arm", "steel")
    finish(a, .0006, 1)
    m = MB()
    m.lathe([(0, .0400), (.0062, .0400), (.0072, .0430), (.0072, .0560), (.0056, .0590), (0, .0590)], "X", 16, off=(0, .2300, .0080))
    k = m.obj("knob", "gun_bronze")
    finish(k, .0004, 1)
    r = join([a, k], "charging_handle")
    set_origin(r, V((.0215, .2300, .0080)))
    return r


def lmg_bolt():
    m = MB()
    m.cyl((0, .1550, -.0060), .0120, .1100, "Y", n=24)
    m.box_mm((-.0060, .1050, .0040), (.0060, .1950, .0110))
    o = m.obj("bolt", "steel")
    finish(o, .0008, 1)
    return o


def build_support():
    L.reset()
    root = empty("SupportGun", loc=(0, 0, 0), size=.05)
    tr = R._trigger()
    tr.data.materials.clear()
    tr.data.materials.append(L.mat("gun_bronze"))
    box = lmg_box()
    for o in [lmg_receiver(), lmg_barrel(), lmg_front(), lmg_cover(), lmg_bolt(), lmg_cocking(), tr, join(stock() + R._grip(), "stock"), box] + [lmg_round(i) for i in range(len(BELT))]:
        print("  part %-14s %d" % (o.name, L.tris(o)))
        set_parent(o, root)
    empty("sock_muzzle", loc=(0, .7560, 0), parent=root)
    empty("sock_eject", loc=(.0260, .150, -.0110), parent=root)
    empty("sock_iron", loc=(0, 0, .0620), parent=root)
    r = poses.rifle_hand_sockets()
    empty("sock_hand_R", M=r["sock_hand_R"], parent=root, size=.03)
    hold = Matrix.Translation(V((0, LMG_FORE - S.HAND_L_Y, -.0410 - S.HG_BOTTOM))) @ r["sock_hand_L"]
    empty("sock_hand_L", M=hold, parent=root, size=.03)
    # under the box; it goes with it (Weapon._mag_hand_xf)
    empty("hand_L_box", M=Matrix.Translation(V((-.036, .176 - S.HAND_L_Y, -.1560 - S.HG_BOTTOM))) @ r["sock_hand_L"], parent=box, size=.03)
    L.smart_uv([o for o in bpy.context.scene.objects if o.type == "MESH"])
    L.export_glb(os.path.join(OUT, "support_gun.glb"))


ONLY = sys.argv[sys.argv.index("--") + 2:]        # pistol_night, shotgun, support_gun; none = all of them
for name, build in (("pistol_night", build_pistol), ("shotgun", build_shotgun), ("support_gun", build_support)):
    if not ONLY or name in ONLY:
        build()
if L.BOOL_LOG:
    print("boolean fallbacks:", L.BOOL_LOG)
