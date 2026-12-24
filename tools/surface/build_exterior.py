# What is seen from the surface station: the cliff, the mountains across the ice, the
# antenna hill with its radome and dishes, the deck under the windows, icicles, and the
# snow that has blown in. Original first-party work, deterministic.
#
#   blender -b --factory-startup -P tools/surface/build_exterior.py -- assets/models/surface_exterior.glb
#
# It also writes surface_grounds.glb beside it: what stands on the roof and in the yard,
# where the player walks (snow, fence, mast, the dish that turns, the snowcat).
#
# Everything is modelled in level space (Godot axes: x right, y up, z south), so the
# scene places the file at the origin. Materials are set in exterior.tscn.
import bpy, bmesh, sys, math
import numpy as np

OUT = sys.argv[sys.argv.index("--") + 1]
SEA = -30.0
rng = np.random.default_rng(9)
PERM = rng.random((256, 256))


def vnoise(x, z):
    xi, zi = np.floor(x).astype(int), np.floor(z).astype(int)
    u, v = x - xi, z - zi
    u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    p = lambda a, b: PERM[a % 256, b % 256]
    return (p(xi, zi) * (1 - u) + p(xi + 1, zi) * u) * (1 - v) + (p(xi, zi + 1) * (1 - u) + p(xi + 1, zi + 1) * u) * v


def fbm(x, z, o=5, ridge=False):
    s, a, t = 0.0, 0.5, 0.0
    for i in range(o):
        n = vnoise(x + i * 17.3, z + i * 9.1)
        s = s + a * ((1 - np.abs(2 * n - 1)) if ridge else n)
        t += a
        a *= 0.5
        x, z = x * 2.03, z * 2.03
    return s / t


def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Part:
    """Triangles and quads of one material, in Godot axes."""
    def __init__(self, name, smooth=False, bevel=0.0):
        self.name, self.smooth, self.bevel, self.v, self.f = name, smooth, bevel, [], []

    def add(self, v, f):
        o = len(self.v)
        self.v += [tuple(map(float, p)) for p in v]
        self.f += [tuple(int(i) + o for i in q) for q in f]

    def box(self, a, b, yaw=0.0, taper=0.0):
        a, b = np.array(a, float), np.array(b, float)
        c, h = (a + b) / 2, np.abs(b - a) / 2
        cs, sn = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
        v = []
        for sy in (-1, 1):
            k = 1 - taper * (sy > 0)
            for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                x, z = sx * h[0] * k, sz * h[2] * k
                v.append((c[0] + x * cs + z * sn, c[1] + sy * h[1], c[2] - x * sn + z * cs))
        self.add(v, [(0, 1, 2, 3), (7, 6, 5, 4), (4, 5, 1, 0), (5, 6, 2, 1), (6, 7, 3, 2), (7, 4, 0, 3)])

    def tube(self, a, b, r, n=6, r2=None):
        a, b = np.array(a, float), np.array(b, float)
        d = b - a
        L = np.linalg.norm(d)
        d = d / L
        u = np.cross(d, (0, 1, 0) if abs(d[1]) < 0.9 else (1, 0, 0))
        u /= np.linalg.norm(u)
        w = np.cross(d, u)
        r2 = r if r2 is None else r2
        v = [p + (u * math.cos(t) + w * math.sin(t)) * q for p, q in ((a, r), (b, r2)) for t in np.linspace(0, 2 * math.pi, n, False)]
        self.add(v, [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)] + [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))])

    def grid(self, P):
        """P: (rows, cols, 3), wound so that the normal of a flat xz grid points up."""
        r, c = P.shape[:2]
        i = np.arange(r * c).reshape(r, c)
        q = np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 4)
        self.add(P.reshape(-1, 3), q)

    def build(self):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata([(x, -z, y) for x, y, z in self.v], [], self.f)      # to Blender axes
        me.polygons.foreach_set("use_smooth", [self.smooth] * len(me.polygons))
        me.materials.append(bpy.data.materials.new(self.name))
        me.validate()
        if self.bevel:                                                   # edges that catch the light
            bm = bmesh.new()
            bm.from_mesh(me)
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
            sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(55) and e.calc_length() > self.bevel * 6]
            bmesh.ops.bevel(bm, geom=sharp, offset=self.bevel, segments=2, profile=.5, affect="EDGES", clamp_overlap=True)
            for q in bm.faces:
                q.smooth = True
            for e in bm.edges:
                e.smooth = not (len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(48))
            bm.to_mesh(me)
            bm.free()
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
terrain, mountains = Part("terrain", True), Part("mountains", True)
concrete, steel, radome = Part("concrete", False, .05), Part("steel"), Part("radome", True)
lit, beacon, snow, ice, drift = Part("lit"), Part("beacon"), Part("snowcaps"), Part("icicles", True), Part("drift", True)

# ------------------------------------------------------------------ the cliff
HILL = (-40.0, -45.0)          # the antenna hill, north-west of the windows
cx = [-150, -75, -58, -48, -32, -22, -15, 26, 36, 62, 150]
cz = [-22, -34, -58, -64, -61, -30, -23.4, -23.4, -34, -26, -8]


def ground(x, z):
    coast = np.interp(x, cx, cz) + (fbm(x * 0.09, z * 0.09, 4) - 0.5) * 9 * sm(20, 45, np.abs(x - 5))
    s = z - coast + (fbm(x * 0.35 + 40, z * 0.35, 4) - 0.5) * 3.0
    top = -1.0 + (fbm(x * 0.05, z * 0.05 + 7, 4) - 0.5) * 6
    d = np.hypot((x - HILL[0]) / 1.2, z - HILL[1])
    top = top + (3.0 - top) * sm(20, 8, d)
    top = top + sm(60, 150, np.abs(x)) * 14 * fbm(x * 0.02, z * 0.02 + 3, 4)
    near = sm(26, 17, np.abs(x - 5.5)) * sm(-29, -25, z) * sm(-4, -9, z)
    by = sm(-29, -23, x) * sm(36, 28, x) * sm(-10, -5, z)            # the yard and the halls stand on it here
    top = top + (np.minimum(top, -0.8) - top) * by
    top = top + sm(21, 40, z) * 17 * (.6 + .8 * fbm(x * 0.03 + 4, z * 0.03, 4))      # the hill behind the station
    top = top + (np.minimum(top, -4.5) - top) * near               # clear of the building and its deck
    k = sm(-1.0, 7.0, s)
    crag = (fbm(x * 0.28, z * 0.28 + 11, 5, True) - 0.55) * 9 * k * (1 - k) * 4
    return SEA - 1.5 + (top - SEA + 1.5) * k ** 0.62 + crag * (1 - 0.7 * near)


X, Z = np.meshgrid(np.arange(-150, 151, 1.25), np.arange(-92, 40, 1.25))
terrain.grid(np.stack([X, ground(X, Z), Z], -1))

# ------------------------------------------------------------------ mountains across the ice
A, R = np.meshgrid(np.radians(np.linspace(-180, 180, 900)), np.linspace(0, 1, 46))
rad = 430 + R * 620
mx, mz = np.sin(A) * rad, -np.cos(A) * rad
bend = 60 * (fbm(mx * 0.006 + 31, mz * 0.006 + 7, 3) - .5)                 # ridges that wander
ridge = fbm((mx + bend) * 0.0042 + 5, (mz - bend) * 0.0042 + 2, 7, True)
broad = fbm(mx * 0.0017 + 1, mz * 0.0017, 3)
hgt = (ridge ** 2.2 * 190 + broad * 60) * sm(0.0, 0.42, R) * (0.55 + 0.65 * broad)
mountains.grid(np.stack([mx, SEA - 2 + hgt, mz], -1)[::-1])


# ------------------------------------------------------------------ the antenna hill
def block(a, b, cap=True):
    concrete.box(a, b)
    concrete.box((a[0] - .3, b[1] - .45, a[2] - .3), (b[0] + .3, b[1] + .12, b[2] + .3))      # roof slab
    if cap:
        n = 14
        U, V = np.meshgrid(np.linspace(0, 1, n), np.linspace(0, 1, n))
        e = np.minimum(np.minimum(U, 1 - U), np.minimum(V, 1 - V))
        px, pz = a[0] - .2 + U * (b[0] - a[0] + .4), a[2] - .2 + V * (b[2] - a[2] + .4)
        snow.grid(np.stack([px, b[1] + .1 + sm(0, .12, e) * (.18 + .4 * fbm(px * .5, pz * .5, 3)), pz], -1))


def rail(pts, y, h=1.05):
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        L = math.hypot(x1 - x0, z1 - z0)
        n = max(1, round(L / 1.9))
        for i in range(n + 1):
            x, z = x0 + (x1 - x0) * i / n, z0 + (z1 - z0) * i / n
            steel.tube((x, y, z), (x, y + h, z), .03, 5)
        for k in (.5, 1.0):
            steel.tube((x0, y + h * k, z0), (x1, y + h * k, z1), .027, 5)


def windows(x0, x1, y, z, n, h=.8, on=1.0):
    w = (x1 - x0) / n
    for i in range(n):
        p = lit if rng.random() < on else steel
        p.box((x0 + i * w + .15, y, z - .04), (x0 + (i + 1) * w - .15, y + h, z + .03))


def lattice(base, h, w0, w1, bays, r=.05):
    b = np.array(base, float)
    c = lambda t: [b + (sx * (w0 + (w1 - w0) * t), h * t, sz * (w0 + (w1 - w0) * t)) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for i in range(bays):
        p, q = c(i / bays), c((i + 1) / bays)
        for k in range(4):
            steel.tube(p[k], q[k], r, 5)
            steel.tube(p[k], q[(k + 1) % 4], r * .6, 4)
            steel.tube(q[k], q[(k + 1) % 4], r * .6, 4)


def dish(at, r, yaw, pitch, back=True, mount=1.0):
    """A reflector looking along yaw (0 = north) and pitch."""
    a, e = math.radians(yaw), math.radians(pitch)
    f = np.array([-math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)])
    s = np.cross(f, (0, 1, 0)); s /= np.linalg.norm(s)
    u = np.cross(s, f)
    at = np.array(at, float)
    P = lambda q, t, o=0.0: at + (s * math.cos(t) + u * math.sin(t)) * q * r + f * (q * q * r * .32 + o)
    T = np.linspace(0, 2 * math.pi, 37)
    Q = np.linspace(.03, 1, 9)
    front = np.array([[P(q, t) for t in T] for q in Q])
    rear = np.array([[P(q, t, -.07) for t in T] for q in Q])
    radome.grid(front)
    radome.grid(rear[::-1])
    for t0, t1 in zip(T, T[1:]):
        steel.tube(P(1, t0, -.03), P(1, t1, -.03), .05 + r * .006, 4)
    focus = at + f * r * .8
    for t in (.5, 2.6, 4.71):
        steel.tube(P(.96, t), focus, .025 + r * .004, 4)
    steel.tube(focus - f * .1 * r, focus + f * .06 * r, .06 * r, 8)
    if back:
        hub = at - f * r * .42
        for t in T[:-1:3]:
            steel.tube(P(.97, t, -.08), hub, .02 + r * .005, 4)
            steel.tube(P(.5, t, -.08), hub, .015 + r * .004, 4)
        steel.tube(hub, at - f * .06, .1 * r, 8)
        steel.tube(hub, (hub[0], at[1] - r * mount, hub[2]), .11 * r, 8)
    else:
        steel.tube(at - f * .1, (at[0], at[1] - r * mount, at[2]), .09 * r + .03, 6)


hx, hz = HILL
y0 = 1.0
block((hx - 13, y0 - 14, hz - 6), (hx + 10, y0 + 5.2, hz + 7))            # lower tier
block((hx - 8, y0 + 5, hz - 4), (hx + 7, y0 + 9.2, hz + 5))              # middle tier
block((hx - 3.5, y0 + 9, hz - 3), (hx + 4.5, y0 + 12.6, hz + 3.2))       # tower
block((hx + 9.6, y0 - 24, hz - 1), (hx + 16, y0 + 2.6, hz + 9))           # annexe, lower on the slope
for i in range(7):                                                       # buttresses to the south and east
    concrete.box((hx - 12.4 + i * 3.5, y0 - 5, hz + 7), (hx - 11.8 + i * 3.5, y0 + 4.6, hz + 7.5))
windows(hx - 11, hx + 8, y0 + 2.2, hz + 7.03, 12, .75, .55)
windows(hx - 7, hx + 6, y0 + 6.7, hz + 5.03, 9, .8, .75)
windows(hx - 2.6, hx + 3.8, y0 + 10.5, hz + 3.23, 5, .9, 1.0)
windows(hx + 10.4, hx + 15.2, y0 + .3, hz + 9.03, 4, .7, .6)
for z in np.linspace(hz - 3.4, hz + 5.2, 5):                             # the side that looks at the gallery
    (lit if rng.random() < .7 else steel).box((hx + 9.98, y0 + 2.2, z), (hx + 10.05, y0 + 2.95, z + 1.2))
rail([(hx - 13, hz + 6.8), (hx + 9.8, hz + 6.8), (hx + 9.8, hz - 5.8)], y0 + 5.3)
rail([(hx - 8, hz + 4.8), (hx + 6.8, hz + 4.8), (hx + 6.8, hz - 3.8)], y0 + 9.3)
for i in range(15):                                                      # outside stair up the east face
    steel.box((hx + 10.4, y0 + 2.6 + i * .19, hz + 6 - i * .32), (hx + 11.6, y0 + 2.65 + i * .19, hz + 6.3 - i * .32))
rail([(hx + 11.6, hz + 6.2), (hx + 11.6, hz + 1.5)], y0 + 4.0)

dish((hx + .4, y0 + 17.6, hz), 5.6, -150, 34, mount=.9)                  # the great dish
lattice((hx + .4, y0 + 12.6, hz + .4), 2.6, 1.5, .8, 2, .08)
n = 26                                                                   # the radome, faceted by its seams
T, F = np.meshgrid(np.linspace(0, 2 * np.pi, n), np.linspace(0, 2.2, 13))
rc = np.array([hx - 9.6, y0 + 8.4, hz + 2.2])
radome.grid(np.stack([rc[0] + 3.5 * np.sin(F) * np.cos(T), rc[1] + 3.5 * np.cos(F), rc[2] + 3.5 * np.sin(F) * np.sin(T)], -1)[:, ::-1])
concrete.box((rc[0] - 2.9, y0 + 5, rc[2] - 2.9), (rc[0] + 2.9, y0 + 6.3, rc[2] + 2.9))
for a, r, w, p in (((hx + 8.3, y0 + 7.4, hz + 3.6), 1.5, -120, 20), ((hx + 8.6, y0 + 7.1, hz - 2.6), 1.2, -80, 28),
                   ((hx + 5.6, y0 + 10.9, hz + 3.6), 1.1, -160, 24), ((hx - 5.8, y0 + 11.2, hz + 3.2), 1.4, 160, 26), ((hx + 13, y0 + 4.4, hz + 4), 1.3, -110, 18)):
    dish(a, r, w, p, False, 1.25)
for x, z, h, w in ((hx - 6.5, hz - 2.4, 17, .5), (hx + 14.6, hz + 1, 13, .4)):
    base = y0 + (9.2 if x < hx else 2.6)
    lattice((x, base, z), h, w, .13, int(h / 1.3), .035)
    steel.tube((x, base + h, z), (x, base + h + 2.4, z), .03, 5)
    beacon.tube((x, base + h + .05, z), (x, base + h + .4, z), .13, 8)
    for k in (.55, .8):
        steel.tube((x - 1, base + h * k, z), (x + 1, base + h * k, z), .025, 4)
# A lone mast on the point to the north-east
mx0, mz0 = 47.0, -27.0
my0 = float(ground(np.array([mx0]), np.array([mz0]))[0]) - .6
concrete.box((mx0 - 1.6, my0 - 2, mz0 - 1.6), (mx0 + 1.6, my0 + 1.2, mz0 + 1.6))
lattice((mx0, my0 + 1.2, mz0), 27, .95, .16, 18, .045)
beacon.tube((mx0, my0 + 28.3, mz0), (mx0, my0 + 28.7, mz0), .16, 8)
dish((mx0 - .9, my0 + 15, mz0 + .6), 1.3, 20, 6, False, .3)

# ------------------------------------------------------------------ under and over the windows
DX0, DX1 = -14.6, 24.0
concrete.box((DX0, -1.1, -23.2), (DX1, -.55, -20.15))
concrete.box((DX0, -1.1, -23.2), (-12.15, -.55, -9.0))
for x in np.arange(DX0 + 2, DX1, 6.0):                                   # the struts that carry it
    concrete.box((x - .3, -1.9, -23.0), (x + .3, -1.1, -14))
    steel.tube((x, -1.5, -22.6), (x, -7.5, -17.0), .16, 8)
rail([(-14.45, -9.2), (-14.45, -23.05), (DX1 - .2, -23.05)], -.55, 1.1)
U, V = np.meshgrid(np.linspace(0, 1, 160), np.linspace(0, 1, 14))
px, pz = DX0 + .1 + U * (DX1 - DX0 - .2), -23.15 + V * 2.95
snow.grid(np.stack([px, -.56 + sm(0, .1, V) * (.05 + .34 * fbm(px * .35, pz * .6, 4)) + sm(.55, 1, V) * .42 * fbm(px * .22 + 9, pz * .2, 3), pz], -1))
U, V = np.meshgrid(np.linspace(0, 1, 12), np.linspace(0, 1, 50))
px, pz = -14.55 + U * 2.4, -20.3 + V * 11.2
snow.grid(np.stack([px, -.56 + sm(0, .1, U) * (.05 + .34 * fbm(px * .35, pz * .6, 4)) + sm(.5, 1, U) * .4 * fbm(px * .2 + 9, pz * .22, 3), pz], -1))
concrete.box((-13.4, 4.62, -21.5), (19.84, 5.0, -9.86))
concrete.box((19.84, 4.62, -21.5), (23.6, 5.0, -20.16))                   # the roof, out over the glass
for x0, x1, fixed, ax in ((-13.2, 23.4, -21.35, 0), (-21.2, -10.4, -13.25, 1)):
    x = x0
    while x < x1:
        L = .08 + .75 * rng.random() ** 2.6 * (1.4 if rng.random() < .3 else .7)
        a = (x, 4.64, fixed + rng.uniform(-.05, .05)) if ax == 0 else (fixed + rng.uniform(-.05, .05), 4.64, x)
        ice.tube(a, (a[0], a[1] - L, a[2]), .018 + L * .035, 6, .002)
        x += rng.uniform(.07, .5)

# ------------------------------------------------------------------ the snow that has blown in
U, V = np.meshgrid(np.linspace(-1, 1, 34), np.linspace(0, 1, 30))
px, pz = -7.0 + U * (1.15 + 1.5 * V ** .7), -19.82 + V * 5.0
h = sm(1, .15, np.abs(U)) * (sm(1, 0, V) ** 1.6 * .62 + .05 * (1 - V)) * (.75 + .5 * fbm(px * 1.3, pz * 1.1, 4)) - .012
drift.grid(np.stack([px, h, pz], -1))



def cap(x0, x1, y, z0, z1, amp=.22, base=.03, step=.4):
    """Snow on a flat roof."""
    nx, nz = max(6, int((x1 - x0) / step)), max(6, int((z1 - z0) / step))
    U, V = np.meshgrid(np.linspace(0, 1, nx), np.linspace(0, 1, nz))
    e = np.minimum(np.minimum(U, 1 - U) * (x1 - x0), np.minimum(V, 1 - V) * (z1 - z0))
    px, pz = x0 + U * (x1 - x0), z0 + V * (z1 - z0)
    snow.grid(np.stack([px, y + sm(0, .8, e) * (base + amp * fbm(px * .4, pz * .4, 4)), pz], -1))


cap(-.1, 14.1, 6.5, -.1, 12.1)                                           # arrival hall
cap(-12.1, -.42, 3.3, -9.8, .35)
cap(-.45, 1.9, 3.3, -9.8, -.17)                                           # quarters
cap(1.9, 5.1, 3.3, -9.8, -.2)                                            # link
cap(6.9, 15.1, 4.1, -9.8, -.2)                                           # radio room
cap(19.9, 23.3, 8.5, -20.1, -9.9)                                        # stair head
concrete.box((-20.4, -4, -.1), (-.1, -.03, 13.4))                        # the yard's slab

# ================================================================== where the player walks
OUTSIDE = (terrain, mountains, concrete, steel, radome, lit, beacon, snow, ice, drift)
roof_snow, yard_snow = Part("roof_snow", True), Part("yard_snow", True)
yard_steel, roof_steel, roof_radome, roof_beacon = Part("yard_steel"), Part("roof_steel", False, .012), Part("roof_radome", True), Part("roof_beacon")
dish_face, dish_frame = Part("dish_face", True), Part("dish_frame")
paint, dark, glass, lamps = Part("cat_paint", False, .022), Part("cat_dark", False, .008), Part("cat_glass"), Part("cat_lamps")
canvas, cat_snow = Part("cat_canvas", True), Part("cat_snow", True)
ROOF = 5.2


def edge(d, w):
    return sm(w, 0, d)


# Roof: trodden thin in the middle, drifted against the parapets, the pedestal and the stair head.
X, Z = np.meshgrid(np.linspace(-13.1, 19.84, 150), np.linspace(-21.2, -10.05, 56))
f1 = fbm(X * .45, Z * .45, 4)
h = .012 + .05 * f1 + .34 * edge(Z + 21.2, 1.7) * (.3 + f1) + .4 * edge(-10.05 - Z, 1.3) * (.2 + f1) * sm(18, 15, X) + .3 * edge(X + 13.1, 1.6) * (.4 + f1)
h += .30 * np.exp(-((X - .4) ** 2 / 1.1 + (Z + 15) ** 2 / .8))
roof_snow.grid(np.stack([X, ROOF - .01 + h, Z], -1))
for x, z, w, d, hh in ((9.0, -13.0, 1.8, 1.3, 1.30), (-5.4, -12.4, 2.2, 1.2, 1.15), (7.4, -19.0, 1.2, 1.2, .95), (2.0, -15.0, 1.9, 1.7, 1.9)):      # on top of the plant
    U, V = np.meshgrid(np.linspace(-1, 1, 14), np.linspace(-1, 1, 12))
    e = np.maximum(np.abs(U), np.abs(V))
    roof_snow.grid(np.stack([x + U * w / 2, ROOF + hh - .005 + sm(1, .55, e) * (.07 + .14 * fbm(U * 2 + x, V * 2 + z, 3)), z + V * d / 2], -1))
# Yard: the snow is ploughed between the door, the snowcat and the gate.
X, Z = np.meshgrid(np.linspace(-20.1, -.3, 100), np.linspace(.3, 13.1, 66))
f1 = fbm(X * .4 + 3, Z * .4, 4)
gate = sm(4.0, 5.4, Z) * sm(11.0, 9.6, Z)
h = .01 + .05 * f1 + .75 * edge(13.1 - Z, 2.6) * (.35 + f1) + .6 * edge(X + 20.1, 2.2) * (.35 + f1) * (1 - gate) + .5 * edge(Z - .3, 1.3) * (.2 + f1) * sm(-1.2, -3.5, X)
h += .85 * edge(-.3 - X, 1.9) * sm(3.0, 4.6, Z) * (.35 + f1)
yard_snow.grid(np.stack([X, -.01 + h, Z], -1))


def fence(part, pts, y=0.0, h=2.5, cell=.26):
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        L = math.hypot(x1 - x0, z1 - z0)
        P = lambda u, v: (x0 + (x1 - x0) * u / L, y + v, z0 + (z1 - z0) * u / L)
        n = max(1, round(L / 2.4))
        for i in range(n + 1):
            part.tube(P(L * i / n, 0), P(L * i / n, h + .12), .04, 6)
        for v in (.45, h):
            part.tube(P(0, v), P(L, v), .025, 5)
        u = -h
        while u < L:                                                     # the wire, both ways
            for s in (0, 1):
                a0, a1 = max(u, 0), min(u + h - .45, L)
                if a1 > a0:
                    va, vb = (a0 - u) + .45, (a1 - u) + .45
                    if s:
                        va, vb = h + .45 - va, h + .45 - vb
                    part.tube(P(a0, va), P(a1, vb), .006, 3)
            u += cell
        for v in (.12, .26):                                             # barbed wire on top
            part.tube(P(0, h + v), P(L, h + v), .008, 3)


fence(yard_steel, [(-.4, 13.2), (-20.2, 13.2), (-20.2, 10.2)])
fence(yard_steel, [(-20.2, 4.8), (-20.2, .2)])
for z0, z1 in ((4.8, 7.45), (7.55, 10.2)):                               # the gate
    fence(yard_steel, [(-20.2, z0), (-20.2, z1)], .1, 2.5, .26)
    yard_steel.tube((-20.2, .3, z0), (-20.2, 2.55, z1), .02, 5)
for z in (4.75, 10.25):
    yard_steel.box((-20.35, 0, z - .1), (-20.05, 3.2, z + .1))
# On the roof
swap = steel
steel = roof_steel
rail([(-13.2, -10.0), (-13.2, -21.35), (19.7, -21.35)], ROOF + .5, .75)
rail([(-13.2, -9.98), (19.8, -9.98)], ROOF + .5, .75)
lattice((14.5, ROOF, -18.2), 11, .55, .14, 10, .04)
roof_beacon.tube((14.5, ROOF + 11.1, -18.2), (14.5, ROOF + 11.5, -18.2), .13, 8)
for y, r in ((7.4, .02), (9.2, .02), (10.2, .02)):
    steel.tube((13.4, ROOF + y, -18.2), (15.6, ROOF + y, -18.2), r, 5)
for x, z, w, d, hh in ((9.0, -13.0, 1.8, 1.3, 1.25), (-5.4, -12.4, 2.2, 1.2, 1.1), (7.4, -19.0, 1.2, 1.2, .9)):      # air handling
    steel.box((x - w / 2, ROOF + .12, z - d / 2), (x + w / 2, ROOF + hh, z + d / 2))
    steel.box((x - w / 2 - .05, ROOF + hh, z - d / 2 - .05), (x + w / 2 + .05, ROOF + hh + .05, z + d / 2 + .05))
    for i in range(6):
        steel.box((x - w / 2 + .12, ROOF + .3 + i * .12, z + d / 2), (x + w / 2 - .12, ROOF + .34 + i * .12, z + d / 2 + .03))
for x in (-4.0, -3.4):                                                   # pipes along the roof
    steel.tube((x, ROOF + .25, -20.6), (x, ROOF + .25, -13.0), .09, 8)
for z in (-20.2, -17.6, -15.0):
    steel.box((-4.25, ROOF, z - .08), (-3.15, ROOF + .17, z + .08))
steel.tube((2, ROOF + 1.9, -15), (2, ROOF + 4.0, -15), .34, 14, .26)     # what carries the dish
for a in np.linspace(0, 2 * math.pi, 9)[:-1]:
    steel.tube((2 + .85 * math.cos(a), ROOF + 1.9, -15 + .85 * math.sin(a)), (2 + .3 * math.cos(a), ROOF + 2.9, -15 + .3 * math.sin(a)), .035, 5)
T, F = np.meshgrid(np.linspace(0, 2 * np.pi, 22), np.linspace(0, 2.1, 11))
rc = np.array([-9.4, ROOF + 2.1, -16.4])
roof_radome.grid(np.stack([rc[0] + 2.1 * np.sin(F) * np.cos(T), rc[1] + 2.1 * np.cos(F), rc[2] + 2.1 * np.sin(F) * np.sin(T)], -1)[:, ::-1])
roof_steel.box((rc[0] - 1.9, ROOF, rc[2] - 1.9), (rc[0] + 1.9, ROOF + 1.0, rc[2] + 1.9))
# The dish itself stands at the origin; the scene puts it on its bearing, and it turns there.
keep, radome, steel = radome, dish_face, dish_frame
dish((0, 1.15, -.5), 2.9, 0, 32, mount=.42)
steel.tube((0, -.1, 0), (0, .25, 0), .5, 16)
radome, steel = keep, swap


# The snowcat, nose to the gate (west)
def extrude(part, prof, z0, z1):
    n = len(prof)
    v = [(x, y, z) for z in (z0, z1) for x, y in prof]
    part.add(v, [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)])


CX, CZ = -12.5, 7.4
for z0, z1 in ((CZ - 1.35, CZ - .62), (CZ + .62, CZ + 1.35)):
    prof = [(CX + x, y) for x, y in ((-2.3, .62), (-1.9, .14), (-1.6, .03), (1.7, .03), (2.05, .14), (2.4, .62), (2.25, .86), (-2.1, .86))]
    extrude(dark, prof, z0, z1)
    for i in range(21):
        dark.box((CX - 1.95 + i * .195, -.0, z0 - .03), (CX - 1.90 + i * .195, .05, z1 + .03))
        dark.box((CX - 1.95 + i * .195, .85, z0 - .03), (CX - 1.90 + i * .195, .9, z1 + .03))
    out = z0 - .02 if z0 < CZ else z1 + .02
    for x in np.linspace(-1.6, 1.7, 5):
        dark.tube((CX + x, .42, out - .03), (CX + x, .42, out + .03), .27, 14)
        paint.tube((CX + x, .42, out - .045), (CX + x, .42, out + .045), .12, 10)
extrude(paint, [(CX + x, y) for x, y in ((-2.35, .95), (-2.45, 1.25), (-1.95, 1.42), (2.5, 1.42), (2.5, .95))], CZ - 1.3, CZ + 1.3)
extrude(paint, [(CX + x, y) for x, y in ((-1.9, 1.42), (-1.45, 2.55), (.35, 2.6), (.45, 1.42))], CZ - 1.12, CZ + 1.12)
extrude(dark, [(CX + x, y) for x, y in ((-1.62, 2.55), (-1.55, 2.66), (.45, 2.7), (.45, 2.6))], CZ - 1.18, CZ + 1.18)
extrude(glass, [(CX + x, y) for x, y in ((-1.86, 1.55), (-1.52, 2.42), (-1.48, 2.42), (-1.8, 1.55))], CZ - .98, CZ + .98)
for s in (-1, 1):
    z0, z1 = sorted((CZ + s * 1.115, CZ + s * 1.135))
    extrude(glass, [(CX + x, y) for x, y in ((-1.68, 1.62), (-1.36, 2.42), (-.62, 2.44), (-.62, 1.62))], z0, z1)
    extrude(glass, [(CX + x, y) for x, y in ((-.5, 1.62), (-.5, 2.44), (.24, 2.46), (.3, 1.62))], z0, z1)
    dark.box((CX - .72, 1.52, CZ + s * 1.13 - .02), (CX - .58, 1.57, CZ + s * 1.13 + .02))        # handle
    dark.box((CX - 1.3, .72, CZ + s * 1.42 - .1), (CX + .2, .77, CZ + s * 1.42 + .1))              # step
    dark.tube((CX - 1.7, 1.45, CZ + s * 1.2), (CX - 1.75, 2.05, CZ + s * 1.42), .02, 5)
    dark.box((CX - 1.79, 2.0, CZ + s * 1.42 - .11), (CX - 1.73, 2.3, CZ + s * 1.42 + .11))         # mirror
T, W = np.meshgrid(np.linspace(-1, 1, 30), np.linspace(0, 1, 34))          # canvas over the bed, on three hoops
prof = np.sign(T) * np.abs(np.sin(T * math.pi / 2)) ** .55
top = 1.42 + 1.02 * np.abs(np.cos(T * math.pi / 2)) ** .42
sag = -.045 * np.abs(np.sin(W * math.pi * 3)) * np.cos(T * 1.3)
canvas.grid(np.stack([CX + .56 + W * 1.88, top + sag + .012 * fbm(T * 5, W * 9, 3), CZ + prof * (1.14 + sag * .4)], -1))
for x in (.56, 2.44):                                                    # its ends
    n = 26
    a = np.linspace(-1, 1, n)
    v = [(CX + x, 1.42 + 1.0 * abs(math.cos(q * math.pi / 2)) ** .42, CZ + math.copysign(abs(math.sin(q * math.pi / 2)) ** .55, q) * 1.13) for q in a]
    canvas.add(v, [tuple(range(n)) if x > 1 else tuple(range(n - 1, -1, -1))])
U, V = np.meshgrid(np.linspace(-1, 1, 18), np.linspace(0, 1, 24))        # snow lying on it, on the roof and on the blade
cat_snow.grid(np.stack([CX + .7 + V * 1.6, 2.44 + (.10 * fbm(U * 3, V * 5, 3) + .05) * sm(1, .5, np.abs(U)) * sm(0, .1, V) * sm(1, .9, V) - .02, CZ + U * .72], -1))
cat_snow.grid(np.stack([CX - 1.2 + V * 1.55, 2.69 + (.09 * fbm(U * 3 + 5, V * 5, 3) + .03) * sm(1, .7, np.abs(U)) * sm(0, .1, V) * sm(1, .9, V) - .015, CZ + U * 1.1], -1))
cat_snow.grid(np.stack([CX - 2.42 + V * .5, 1.24 + V * .19 + (.07 * fbm(U * 4, V * 3, 3) + .02) * sm(1, .8, np.abs(U)) * sm(0, .2, V) * sm(1, .8, V) - .015, CZ + U * 1.22], -1))
for i in range(6):                                                       # radiator slats, in the nose
    dark.box((CX - 2.47 + i * .012, 1.0 + i * .035, CZ - .55), (CX - 2.40 + i * .012, 1.017 + i * .035, CZ + .55))
for s in (-1, 1):
    z = CZ + s * 1.125
    for x in (-.57, .40):                                                # the gaps round the doors
        dark.box((CX + x - .006, 1.45, z - .004), (CX + x + .006, 2.5, z + .004))
    dark.tube((CX - .48, 1.75, z + s * .05), (CX - .48, 2.25, z + s * .05), .013, 8)
    dark.box((CX - 2.2, 1.0, CZ + s * 1.3 - .012), (CX + 2.4, 1.05, CZ + s * 1.3 + .012))       # rubbing strake
    dark.box((CX - 2.25, .88, CZ + s * 1.33 - .06), (CX + 2.45, .93, CZ + s * 1.33 + .06))       # mudguard
    dark.tube((CX - 1.86, 1.5, CZ + s * .5), (CX - 1.56, 2.2, CZ + s * .15), .009, 6)           # wiper
    lamps.tube((CX + 2.49, 1.2, CZ + s * 1.1), (CX + 2.52, 1.2, CZ + s * 1.1), .055, 10)
dark.tube((CX - 1.0, 2.7, CZ - .9), (CX - .8, 4.1, CZ - .9), .008, 5)     # aerial
dark.box((CX - 1.56, 2.70, CZ - 1.0), (CX - 1.48, 2.74, CZ + 1.0))        # lamp bar
dark.box((CX + 2.5, .7, CZ - .15), (CX + 2.75, .8, CZ + .15))             # tow hitch
dark.tube((CX + .5, 1.42, CZ + .95), (CX + .5, 2.95, CZ + .95), .05, 8)     # exhaust
for k in (-.85, -.35, .35, .85):
    dark.tube((CX - 1.5, 2.78, CZ + k), (CX - 1.3, 2.78, CZ + k), .11, 12)
    lamps.tube((CX - 1.53, 2.78, CZ + k), (CX - 1.5, 2.78, CZ + k), .095, 12)
for k in (-.95, .95):
    lamps.tube((CX - 2.49, 1.2, CZ + k), (CX - 2.42, 1.2, CZ + k), .1, 12)
extrude(paint, [(CX + x, y) for x, y in ((-2.75, .12), (-2.95, .3), (-3.0, .6), (-2.88, .95), (-2.82, .93), (-2.92, .6), (-2.86, .33), (-2.68, .16))], CZ - 1.6, CZ + 1.6)      # blade
for k in (-.7, .7):
    dark.tube((CX - 2.85, .5, CZ + k), (CX - 2.1, .7, CZ + k), .06, 6)

INSIDE = (roof_snow, yard_snow, yard_steel, roof_steel, roof_radome, roof_beacon, dish_face, dish_frame, paint, dark, glass, lamps, canvas, cat_snow)
import os
for group, path in ((OUTSIDE, OUT), (INSIDE, os.path.join(os.path.dirname(OUT), "surface_grounds.glb"))):
    bpy.ops.object.select_all(action="DESELECT")
    for p in group:
        p.build().select_set(True)
        print("%-12s %6d faces" % (p.name, len(p.f)))
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_texcoords=False, export_materials="EXPORT", use_selection=True)
