# The arms lockers: a steel case with a door of thick glass, a keypad, and what lies behind it.
# arms_locker.glb stands in the surface station; arms_locker_heavy.glb, wider and with belts of
# ammunition, in the dock of Substation 9-B. Original first-party work, deterministic.
#
#   blender -b --factory-startup -P tools/outbreak/build_locker.py -- assets/models
#
# Stands on the floor with its back at y = +0.21 and its front toward -Y (Godot +Z). The door
# turns about its own origin (the hinge), each key moves about its own; the gun itself is not in
# here, the level places the weapon's own model on the pegs.
import math, os, sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "m2"))
import bpy
from mathutils import Matrix
import wpn_lib as L
from wpn_lib import MB, V, X, Y, Z, rrect, boolean, finish, join, set_origin, empty, set_parent

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
flat = lambda c, m=0, r=.6, e=None, s=0: (c, m, r, e, s)
L.MATS.update({
    "painted_dark": flat((.05, .055, .06), .4, .5), "galvanized": flat((.4, .41, .42), .9, .42), "locker_foam": flat((.012, .012, .013), 0, .95),
    "locker_glass": flat((.6, .8, .75), 0, .03), "locker_glass_edge": flat((.05, .28, .20), 0, .1), "lamp_cool": flat((.9, .95, 1), 0, .3, (.85, .92, 1), 5),
    "gun_ink": flat((.55, .55, .52)), "gun_bronze": flat((.56, .30, .11), 1, .24), "shell_red": flat((.42, .018, .012), 0, .38), "hazard": flat((.6, .4, .03)),
    "cardboard": flat((.32, .22, .12), 0, .9), "med_green": flat((.02, .20, .09), 0, .45), "board_white": flat((.7, .7, .68), 0, .4),
    "locker_screen": flat((.01, .02, .02), 0, .15, (.25, .65, .55), .6), "gun_olive": flat((.085, .10, .055), 0, .55), "gunmetal": L.MATS["gunmetal"]})
W0, W1, H, D0, D1 = -.66, .66, 2.06, -.21, .21
HX, DX1 = -.625, .315             # the door: hinge side, lock side
DZ0, DZ1 = .16, 1.93
CX = -.155                        # the middle of the door
HEAVY = False


def box(name, mat, a, b, r=.003, seg=2):
    m = MB()
    m.box_mm([min(p, q) for p, q in zip(a, b)], [max(p, q) for p, q in zip(a, b)])
    o = m.obj(name, mat)
    finish(o, r, seg)
    return o


def text(s, at, size, mat="gun_ink", depth=.0006):
    """Lettering on the front."""
    cu = bpy.data.curves.new("t", "FONT")
    cu.body, cu.size, cu.extrude, cu.align_x, cu.align_y, cu.resolution_u = s, size, depth, "CENTER", "CENTER", 3
    o = bpy.data.objects.new("t", cu)
    L.link(o)
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(o)
    me.transform(Matrix.Translation(V(at)) @ Matrix.Rotation(math.pi / 2, 4, "X"))
    r = bpy.data.objects.new("t", me)
    L.link(r)
    me.materials.clear()
    me.materials.append(L.mat(mat))
    return r


def bolt_head(at, r=.009, mat="galvanized"):
    m = MB()
    m.lathe([(r, 0), (r, .004), (r * .75, .006), (0, .006)], n=6, off=at, axis_vec=-Y, cap0=False)
    return m.obj("bolt", mat)


def body():
    p = []
    p.append(box("b", "painted_dark", (W0, D1 - .012, .06), (W1, D1, H)))
    for x0, x1 in ((W0, W0 + .03), (.33, .352), (W1 - .03, W1)):
        p.append(box("b", "painted_dark", (x0, D0 + .03, .06), (x1, D1, H), .004))
    for z0, z1 in ((.06, .10), (H - .06, H)):
        p.append(box("b", "painted_dark", (W0, D0 + .03, z0), (W1, D1, z1), .004))
    p.append(box("b", "locker_foam", (W0 + .03, D0 + .06, 0), (W1 - .03, D1, .06), .002))                 # plinth
    # the frame round the door, and the panel beside it
    for a, b in (((W0, DZ1), (.352, H)), ((W0, .06), (.352, DZ0)), ((W0, DZ0), (HX - .006, DZ1)), ((DX1 + .006, DZ0), (.352, DZ1))):
        p.append(box("b", "painted_dark", (a[0], D0, a[1]), (b[0], D0 + .035, b[1]), .004))
    p.append(box("b", "painted_dark", (.352, D0, .06), (W1, D0 + .035, H), .005))
    p.append(box("b", "galvanized", (.380, D0 - .010, 1.02), (.632, D0 + .002, 1.66), .006, 3))           # keypad plate
    p.append(box("b", "locker_foam", (.398, D0 - .013, 1.515), (.614, D0 - .009, 1.625), .002))
    for x in (.394, .618):
        for z in (1.036, 1.644):
            p.append(bolt_head((x, D0 - .010, z), .006, "gunmetal"))
    for z in (.30, .42, .54):                                                                             # vents
        for i in range(3):
            p.append(box("b", "locker_foam", (.42, D0 - .001, z + i * .03), (.60, D0 + .004, z + i * .03 + .012), .001, 1))
    p.append(box("b", "hazard", (W0 + .02, D0 - .002, H - .035), (W1 - .02, D0 + .002, H - .020), .0005, 1))
    p.append(text("HEAVY WEAPONS" if HEAVY else "ARMS LOCKER", (CX, D0 - .0005, 1.985), .052))
    p.append(text("ALARM RESPONSE" if HEAVY else "SHIFT LEAD ONLY", (.506, D0 - .0005, 1.80), .021))
    p.append(text("CODE CHANGED WEEKLY", (.506, D0 - .0005, 1.765), .013))
    # inside: a pegged back, two shelves, foam
    p.append(box("b", "galvanized", (HX, D1 - .020, .10), (.33, D1 - .012, H - .06), .001, 1))
    for i in range(int((.33 - HX - .06) / .065) + 1):
        for j in range(12):
            m = MB()
            m.prism(L.circle2(.006, 6), a0=0, a1=.001, off=(HX + .05 + i * .065, D1 - .0205, 1.18 + j * .062), basis=(X, Z, -Y))
            p.append(m.obj("hole", "locker_foam"))
    for z in (.52, .98):
        p.append(box("b", "galvanized", (HX, D0 + .06, z), (.33, D1 - .012, z + .016), .002))
        p.append(box("b", "locker_foam", (HX + .01, D0 + .07, z + .016), (.32, D1 - .02, z + .030), .003))
        p.append(box("b", "galvanized", (HX, D0 + .058, z - .012), (.33, D0 + .064, z + .038), .001, 1))
    p.append(box("b", "locker_foam", (HX + .01, D0 + .07, .10), (.32, D1 - .02, .118), .003))
    for x in (-.40, .10):                                                                                 # pegs for the long gun
        p.append(box("b", "rubber", (x - .012, .02, 1.405), (x + .012, D1 - .02, 1.425), .004))
        p.append(box("b", "rubber", (x - .012, .02, 1.405), (x + .012, .036, 1.450), .004))
    # hinges, on the outside
    for z in (.36, 1.05, 1.74):
        m = MB()
        m.lathe([(0, z - .06), (.013, z - .06), (.013, z + .06), (0, z + .06)], "Z", 16, off=(HX, D0 - .010, 0))
        h = m.obj("b", "galvanized")
        finish(h, .002, 1)
        p.append(h)
    return join(p, "case")


def lights():
    p = [box("s", "lamp_cool", (HX + .03, D0 + .055, H - .072), (.30, D0 + .075, H - .062), .002)]
    for z in (.505, .965):
        p.append(box("s", "lamp_cool", (HX + .03, D0 + .070, z), (.30, D0 + .080, z + .006), .001, 1))
    return join(p, "strips")


def door():
    p = []
    b = .058
    y0, y1 = D0 - .018, D0 + .022
    for a, c in (((HX, DZ0), (HX + b, DZ1)), ((DX1 - b, DZ0), (DX1, DZ1)), ((HX, DZ0), (DX1, DZ0 + b)), ((HX, DZ1 - b), (DX1, DZ1))):
        p.append(box("d", "painted_dark", (a[0], y0, a[1]), (c[0], y1, c[1]), .005, 3))
    for z in [DZ0 + .029 + i * (DZ1 - DZ0 - .058) / 9 for i in range(10)]:
        for x in (HX + b / 2, DX1 - b / 2):
            p.append(bolt_head((x, y0, z)))
    for i in range(1, 5):
        for z in (DZ0 + b / 2, DZ1 - b / 2):
            p.append(bolt_head((HX + b / 2 + i * (DX1 - HX - b) / 5, y0, z)))
    for z in (.45, 1.045, 1.64):                                                                          # the bolts of the lock, seen when it is open
        m = MB()
        m.cyl((DX1 + .006, D0 + .010, z), .009, .026, "X", n=16)
        p.append(m.obj("d", "gun_bronze"))
    # a pull handle
    for z in (.92, 1.17):
        p.append(box("d", "galvanized", (DX1 - .040, y0 - .045, z - .010), (DX1 - .018, y0, z + .010), .003))
    m = MB()
    m.lathe([(0, .895), (.012, .895), (.012, 1.195), (0, 1.195)], "Z", 18, off=(DX1 - .029, y0 - .045, 0))
    h = m.obj("d", "galvanized")
    finish(h, .003, 2)
    p.append(h)
    d = join(p, "door")
    g0, g1 = (HX + b - .008, D0 - .012, DZ0 + b - .008), (DX1 - b + .008, D0 + .018, DZ1 - b + .008)       # 30 mm of it
    m = MB()
    m.box_mm(g0, g1)
    gl = m.obj("glass", "locker_glass")
    e = []
    w = .014                                                                                              # the green of the edge, a rim behind the frame
    for a, c in (((g0[0], g0[2]), (g0[0] + w, g1[2])), ((g1[0] - w, g0[2]), (g1[0], g1[2])), ((g0[0], g0[2]), (g1[0], g0[2] + w)), ((g0[0], g1[2] - w), (g1[0], g1[2]))):
        e.append(box("e", "locker_glass_edge", (a[0], D0 - .010, a[1]), (c[0], D0 + .016, c[1]), .004, 2))
    ed = join(e, "glass_edge")
    st = join([text("BALLISTIC GLASS  30 MM", (CX, D0 - .0125, DZ0 + b + .035), .014)], "glass_mark")
    for o in (d, gl, ed, st):
        set_origin(o, V((HX, D0 - .010, 0)))
    return [d, gl, ed, st]


def keys():
    out = []
    grid = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "E"]
    for i, k in enumerate(grid):
        x, z = .506 + (i % 3 - 1) * .066, 1.448 - (i // 3) * .098
        name = {"C": "key_clear", "E": "key_enter"}.get(k, "key_" + k)
        b = box("k", "rubber" if k.isdigit() else "painted_dark", (x - .027, D0 - .022, z - .036), (x + .027, D0 - .008, z + .036), .005, 3)
        t = text({"C": "CLR", "E": "OK"}.get(k, k), (x, D0 - .0222, z), .040 if k.isdigit() else .019)
        o = join([b, t], name)
        set_origin(o, V((x, D0 - .010, z)))
        out.append(o)
    s = box("screen", "locker_screen", (.406, D0 - .0145, 1.523), (.606, D0 - .012, 1.617), .001, 1)
    out.append(s)
    m = MB()
    m.lathe([(.008, 0), (.008, .004), (.005, .007), (0, .008)], n=16, off=(.506, D0 - .010, 1.640), axis_vec=-Y, cap0=False)
    out.append(m.obj("lamp", "locker_screen"))
    return out


def cartridge(x, y, z):
    p = []
    for mat, prof in (("copper", [(0, 0), (.0112, 0), (.0112, .0012), (.0103, .0016), (.0103, .016), (0, .016)]), ("shell_red", [(0, .0155), (.0100, .0155), (.0100, .056), (.009, .058), (0, .057)])):
        m = MB()
        m.lathe(prof, "Z", 16, off=(x, y, z))
        p.append(m.obj("c", mat))
    return p


def loose_belt(x, y, z, n, turn=0.0):
    """Rounds in their links, lying on a shelf in a slack line."""
    out = []
    for i in range(n):
        a = math.sin(i * .55) * .35
        q = []
        for mat, prof in (("gun_bronze", [(0, -.035), (.0056, -.035), (.0056, .003), (.004, .0085), (.004, .015), (0, .015)]), ("copper", [(.0039, .0145), (.0039, .020), (.0028, .030), (0, .036)])):
            m = MB()
            m.lathe(prof, "Y", 12, cap0=False, cap1=False)
            q.append(m.obj("c", mat))
        for b in (-.019, -.004):
            m = MB()
            m.tube(L.circle2(.0068, 12), L.circle2(.0057, 12), "Y", b - .0035, b + .0035)
            q.append(m.obj("c", "gunmetal"))
        r = join(q, "c")
        r.data.transform(Matrix.Translation(V((x + i * .0145, y + math.sin(i * .55) * .012, z + .0068))) @ Matrix.Rotation(turn + a * .3, 4, "Z"))
        out.append(r)
    return out


def ammo_can(x, y, z, r):
    """The box that hangs under the support gun."""
    o = box("c", "gun_olive", (-.059, -.056, 0), (.059, .056, .114), .003, 3)
    q = [o, box("c", "gunmetal", (-.0602, -.0572, .098), (.0602, .0572, .103), .0006, 1), box("c", "gunmetal", (-.012, -.0600, .078), (.012, -.0560, .110), .0006, 1),
         box("c", "rubber", (-.030, -.008, .114), (.030, .008, .121), .003, 2), text("7.62 MM", (0, -.0564, .056), .016), text("100 LINKED", (0, -.0564, .038), .0095)]
    k = join(q, "c")
    k.data.transform(Matrix.Translation(V((x, y, z))) @ Matrix.Rotation(math.radians(r), 4, "Z"))
    return k


def goods_heavy():
    p = [ammo_can(-.66, .02, .118, 2), ammo_can(-.52, .03, .118, -3), ammo_can(-.585, .02, .2395, 4)] + loose_belt(-.42, -.03, .118, 26)
    belts = join(p, "goods_belts")
    p = []
    for x, z, r, s in ((-.68, .550, 4, "5.56 MM  30"), (-.55, .550, -2, "5.56 MM  30"), (-.615, .598, 6, "9 MM  50"), (-.42, .550, 1, "9 MM  50"), (-.30, .550, -5, "9 MM  50")):
        o = box("c", "painted_dark", (-.056, -.042, 0), (.056, .042, .046), .003)
        q = join([o, box("c", "cardboard", (-.0565, -.0425, .010), (.0565, .0425, .030), .001, 1), text(s, (0, -.0430, .020), .012, "locker_foam")], "c")
        q.data.transform(Matrix.Translation(V((x, .02, z))) @ Matrix.Rotation(math.radians(r), 4, "Z"))
        p.append(q)
    rounds = join(p, "goods_rounds")
    a = box("c", "med_green", (.060, -.075, .551), (.300, .085, .705), .012, 3)
    q = [a, box("c", "galvanized", (.062, -.077, .640), (.298, .087, .646), .001, 1), box("c", "rubber", (.140, -.020, .705), (.220, .000, .722), .005, 2),
         box("c", "board_white", (.165, -.0765, .598), (.195, -.0745, .634), .0005, 1), box("c", "board_white", (.150, -.0765, .609), (.210, -.0745, .623), .0005, 1)]
    med = join(q, "goods_medkit")
    # what stays: a spare barrel in its rest, a mitten for changing it, oil
    q = []
    for x in (-.60, -.10):
        q.append(box("c", "locker_foam", (x - .015, -.05, 1.010), (x + .015, .05, 1.045), .004))
    m = MB()
    m.lathe([(0, -.70), (.0135, -.70), (.0135, -.672), (.0110, -.666), (.0105, -.47), (.0092, -.46), (.0092, -.31), (0, -.31)], "X", 24, off=(0, 0, 1.054))
    o = m.obj("c", "gunmetal")
    finish(o, .0006, 1)
    m = MB()
    m.lathe([(0, -.31), (.0092, -.31), (.0092, -.02), (.0125, -.02), (.0125, .010), (0, .010)], "X", 24, off=(0, 0, 1.054))
    o2 = m.obj("c", "gunmetal")
    finish(o2, .0006, 1)
    q += [o, o2, box("c", "rubber", (.06, -.05, 1.010), (.19, .06, 1.034), .010, 3)]
    for i in range(2):
        m = MB()
        m.lathe([(0, 1.010), (.017, 1.010), (.017, 1.075), (.008, 1.085), (.008, 1.098), (0, 1.098)], "Z", 16, off=(.235 + i * .05, .03, 0))
        o = m.obj("c", ("gun_bronze", "galvanized")[i])
        finish(o, .002, 1)
        q.append(o)
    return [belts, rounds, med, join(q, "goods_kept")]


def goods():
    # shells on the lowest floor: three cartons, one open, and some standing
    p = []
    for i, (x, z, r) in enumerate(((-.50, .118, 0), (-.365, .118, 3), (-.43, .185, -4))):
        o = box("c", "shell_red", (-.060, -.055, 0), (.060, .055, .065), .002)
        l = box("c", "cardboard", (-.0605, -.0555, .012), (.0605, .0555, .034), .001, 1)
        t = text("12 GA", (0, -.0560, .023), .018, "locker_foam")
        q = join([o, l, t], "c")
        q.data.transform(Matrix.Translation(V((x, .02, z))) @ Matrix.Rotation(math.radians(r), 4, "Z"))
        p.append(q)
    for i in range(12):
        p += cartridge(-.225 + (i % 6) * .032, -.02 + (i // 6) * .034, .118)
    shells = join(p, "goods_shells")
    # pistol rounds and magazines on the middle shelf
    p = []
    for x, z, r in ((-.52, .550, 4), (-.39, .550, -2), (-.455, .598, 7), (-.27, .550, 1)):
        o = box("c", "painted_dark", (-.052, -.042, 0), (.052, .042, .046), .003)
        l = box("c", "cardboard", (-.0525, -.0425, .010), (.0525, .0425, .030), .001, 1)
        t = text("9 MM  50", (0, -.0430, .020), .013, "locker_foam")
        q = join([o, l, t], "c")
        q.data.transform(Matrix.Translation(V((x, .02, z))) @ Matrix.Rotation(math.radians(r), 4, "Z"))
        p.append(q)
    import wpn_pistol as P
    for i in range(3):
        mg = P._mag()
        mg.data.transform(Matrix.Translation(V((-.13 + i * .055, .02, .550 + P.MAG_LEN + .002))) @ Matrix.Rotation(math.radians(8 * (i - 1)), 4, "Z"))
        p.append(mg)
    rounds = join(p, "goods_rounds")
    # a first-aid case on the same shelf
    a = box("c", "med_green", (.060, -.075, .551), (.300, .085, .705), .012, 3)
    q = [a, box("c", "galvanized", (.062, -.077, .640), (.298, .087, .646), .001, 1), box("c", "rubber", (.140, -.020, .705), (.220, .000, .722), .005, 2)]
    q += [box("c", "board_white", (.165, -.0765, .598), (.195, -.0745, .634), .0005, 1), box("c", "board_white", (.150, -.0765, .609), (.210, -.0745, .623), .0005, 1)]
    med = join(q, "goods_medkit")
    # on the upper shelf: what stays, cleaning gear and a radio
    q = [box("c", "locker_foam", (-.58, -.06, 1.010), (-.34, .09, 1.065), .006), box("c", "galvanized", (-.55, -.045, 1.060), (-.37, .075, 1.069), .002),
         box("c", "gunmetal", (.17, -.03, 1.010), (.235, .02, 1.165), .006), box("c", "rubber", (.180, -.012, 1.165), (.192, .000, 1.300), .004)]
    for i in range(4):
        m = MB()
        m.lathe([(0, 1.010), (.017, 1.010), (.017, 1.075), (.008, 1.085), (.008, 1.098), (0, 1.098)], "Z", 16, off=(-.25 + i * .05, .03, 0))
        o = m.obj("c", ("gun_bronze", "galvanized", "med_green", "galvanized")[i])
        finish(o, .002, 1)
        q.append(o)
    return [shells, rounds, med, join(q, "goods_kept")]


def build(name, heavy):
    global W0, HX, CX, HEAVY
    HEAVY = heavy
    W0, HX = (-.80, -.765) if heavy else (-.66, -.625)
    CX = (HX + DX1) / 2
    L.reset()
    root = empty("ArmsLocker", loc=(0, 0, 0), size=.05)
    for o in [body(), lights()] + door() + keys() + (goods_heavy() if heavy else goods()):
        set_parent(o, root)
    empty("sock_long_gun", M=Matrix.Translation(V((.015 if heavy else .0, .055, 1.470))) @ Matrix.Rotation(math.pi / 2, 4, "Z"), parent=root)
    L.smart_uv([o for o in bpy.context.scene.objects if o.type == "MESH"])
    L.export_glb(os.path.join(OUT, name + ".glb"))


build("arms_locker", False)
build("arms_locker_heavy", True)
