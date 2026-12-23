# What the people of the surface station left behind: the mess, the bunk room, and the
# coats and gear of the arrival hall. Original first-party work, deterministic.
#
#   blender -b --factory-startup -P tools/surface/build_furniture.py
#
# Modelled in level space (Godot axes), one file per room, one object per material:
# a room's furniture is then a handful of draw calls. Colliders are in the room scenes.
import bpy, bmesh, math, os
import numpy as np

rng = np.random.default_rng(4)
PERM = rng.random((256, 256))


def noise(x, z):
    xi, zi = np.floor(x).astype(int), np.floor(z).astype(int)
    u, v = x - xi, z - zi
    u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    p = lambda a, b: PERM[a % 256, b % 256]
    return (p(xi, zi) * (1 - u) + p(xi + 1, zi) * u) * (1 - v) + (p(xi, zi + 1) * (1 - u) + p(xi + 1, zi + 1) * u) * v


fbm = lambda x, z: noise(x, z) * .55 + noise(x * 2.1 + 9, z * 2.1) * .3 + noise(x * 4.3, z * 4.3 + 5) * .15
sm = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))


class Kit:
    """One room's furniture. Every piece goes into the mesh of its material."""
    def __init__(self):
        self.m = {}
        self.at = (0, 0, 0, 0)

    def place(self, x=0, y=0, z=0, yaw=0):
        self.at = (x, y, z, math.radians(yaw))
        return self

    def add(self, mat, v, f):
        x0, y0, z0, a = self.at
        c, s = math.cos(a), math.sin(a)
        V, F = self.m.setdefault(mat, ([], []))
        o = len(V)
        V += [(x0 + x * c + z * s, y0 + y, z0 - x * s + z * c) for x, y, z in v]
        F += [tuple(int(i) + o for i in q) for q in f]

    def box(self, mat, a, b, r=.008, seg=2):
        a, b = np.minimum(a, b), np.maximum(a, b)
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1)
        for q in bm.verts:
            q.co = [(a[i] + b[i]) / 2 + q.co[i] * (b[i] - a[i]) for i in range(3)]
        r = min(r, .45 * float(min(b - a)))
        if r > .0005:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=r, segments=seg, profile=.5, affect="EDGES")
        bm.verts.index_update()
        self.add(mat, [tuple(q.co) for q in bm.verts], [[q.index for q in f.verts] for f in bm.faces])
        bm.free()

    def tube(self, mat, pts, r, n=10):
        """A pipe through the points, with the corners rounded."""
        P = [np.array(p, float) for p in pts]
        path = [P[0]]
        for a, b, c in zip(P, P[1:], P[2:]):
            k = min(.05, np.linalg.norm(b - a) / 2, np.linalg.norm(c - b) / 2)
            p, q = b + (a - b) / np.linalg.norm(a - b) * k, b + (c - b) / np.linalg.norm(c - b) * k
            path += [(1 - t) ** 2 * p + 2 * t * (1 - t) * b + t * t * q for t in (0, .25, .5, .75, 1)]
        path.append(P[-1])
        ring, v = None, []
        u = None
        for i, p in enumerate(path):
            d = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
            d /= np.linalg.norm(d)
            if u is None:
                u = np.cross(d, (0, 1, 0) if abs(d[1]) < .9 else (1, 0, 0))
            u = u - d * np.dot(u, d)
            u /= np.linalg.norm(u)
            w = np.cross(d, u)
            v += [p + (u * math.cos(t) + w * math.sin(t)) * r for t in np.linspace(0, 2 * math.pi, n, False)]
        k = len(path)
        f = [(j * n + i, (j + 1) * n + i, (j + 1) * n + (i + 1) % n, j * n + (i + 1) % n) for j in range(k - 1) for i in range(n)]
        self.add(mat, v, f + [tuple(range(n)), tuple(range(k * n - 1, (k - 1) * n - 1, -1))])

    def lathe(self, mat, prof, at=(0, 0, 0), n=18):
        """prof: (radius, height) from the bottom up."""
        v = [(at[0] + r * math.cos(t), at[1] + y, at[2] + r * math.sin(t)) for r, y in prof for t in np.linspace(0, 2 * math.pi, n, False)]
        k = len(prof)
        f = [(j * n + i, (j + 1) * n + i, (j + 1) * n + (i + 1) % n, j * n + (i + 1) % n) for j in range(k - 1) for i in range(n)]
        self.add(mat, v, f + [tuple(range(n)), tuple(range(k * n - 1, (k - 1) * n - 1, -1))])

    def grid(self, mat, P):
        r, c = P.shape[:2]
        i = np.arange(r * c).reshape(r, c)
        self.add(mat, P.reshape(-1, 3), np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 4))

    # -------------------------------------------------------------- pieces
    def mug(self, x, y, z, yaw=0, tipped=False):
        if tipped:
            self.tube("ceramic", [(x, y + .042, z), (x + .09, y + .042, z + .03)], .041, 14)
            return
        self.lathe("ceramic", [(.036, 0), (.041, .006), (.041, .092), (.037, .092), (.036, .012), (.001, .012)], (x, y, z))
        a = math.radians(yaw)
        P = lambda q, h: (x + q * math.cos(a), y + h, z + q * math.sin(a))
        self.tube("ceramic", [P(.038, .075), P(.068, .072), P(.068, .028), P(.038, .024)], .006, 6)

    def plate(self, x, y, z, r=.115):
        self.lathe("ceramic", [(r * .55, 0), (r * .62, .004), (r, .018), (r, .022), (r * .62, .009), (.001, .008)], (x, y, z), 24)

    def bottle(self, x, y, z, s=1.0):
        self.lathe("bottle", [(.034 * s, 0), (.037 * s, .008), (.037 * s, .17 * s), (.014 * s, .23 * s), (.013 * s, .28 * s), (.016 * s, .285 * s), (.016 * s, .3 * s)], (x, y, z), 14)

    def tray(self, x, y, z, w=.42, d=.31):
        self.box("dark", (x - w / 2, y, z - d / 2), (x + w / 2, y + .008, z + d / 2), .004)
        for a, b in (((-w / 2, -d / 2), (w / 2, -d / 2 + .012)), ((-w / 2, d / 2 - .012), (w / 2, d / 2)), ((-w / 2, -d / 2), (-w / 2 + .012, d / 2)), ((w / 2 - .012, -d / 2), (w / 2, d / 2))):
            self.box("dark", (x + a[0], y, z + a[1]), (x + b[0], y + .022, z + b[1]), .004)

    def paper(self, x, y, z, yaw=0, w=.21, d=.297):
        keep = self.at
        a = math.radians(yaw)
        U, V = np.meshgrid(np.linspace(-.5, .5, 5), np.linspace(-.5, .5, 5))
        X, Z = U * w, V * d
        lift = .002 + .02 * np.maximum(0, U * V * 4 - .3)
        self.grid("paper", np.stack([x + X * math.cos(a) + Z * math.sin(a), y + lift, z - X * math.sin(a) + Z * math.cos(a)], -1))
        self.at = keep

    def table(self, x, z, yaw=0):
        """A mess table, 2.0 x 0.8, on bent tube with a bench rail."""
        self.place(x, 0, z, yaw)
        self.box("laminate", (-1, .722, -.4), (1, .75, .4), .012, 3)
        self.box("dark", (-1.004, .728, -.404), (1.004, .744, .404), .004)
        for s in (-1, 1):
            self.tube("steel", [(s * .8, .72, -.33), (s * .8, .025, -.33), (s * .8, .025, .33), (s * .8, .72, .33)], .02)
            self.tube("steel", [(s * .8, .36, -.33), (s * .8, .36, .33)], .013, 8)
            for k in (-.33, .33):
                self.lathe("dark", [(.028, 0), (.028, .012), (.02, .016)], (s * .8, 0, k * .7), 10)
        self.tube("steel", [(-.8, .36, 0), (.8, .36, 0)], .013, 8)
        self.box("steel", (-.9, .69, -.34), (.9, .722, -.3), .004)
        self.box("steel", (-.9, .69, .3), (.9, .722, .34), .004)

    def bed(self, x, y, z, yaw, blanket="blanket", messy=.5, seed=0):
        """Mattress, pillow and blanket on a frame 2.0 x 0.95; the head at -z."""
        self.place(x, y, z, yaw)
        U, V = np.meshgrid(np.linspace(-1, 1, 22), np.linspace(-1, 1, 34))
        e = np.maximum(np.abs(U) ** 8, np.abs(V) ** 16)
        self.grid("linen", np.stack([U * .455, .13 * (1 - e) ** .4 - .015 * np.exp(-(U ** 2 * 3 + V ** 2 * 2)), V * .985], -1))
        self.box("linen", (-.455, -.01, -.985), (.455, .05, .985), .03, 3)
        T, F = np.meshgrid(np.linspace(0, 2 * math.pi, 26), np.linspace(-math.pi / 2, math.pi / 2, 12))      # pillow
        se = lambda c, p: np.sign(c) * np.abs(c) ** p
        w = .012 * (fbm(T * 2 + seed, F * 3) - .5) * 2
        self.grid("linen", np.stack([(.31 + w) * se(np.cos(F), .5) * se(np.cos(T), .55) + .03 * math.sin(seed), .185 + .058 * se(np.sin(F), .9) + w, -.74 + (.19 + w) * se(np.cos(F), .5) * se(np.sin(T), .55)], -1)[::-1])
        top = -.42 + .5 * messy * (.4 + .6 * noise(np.array([seed * 3.1]), np.array([1.7]))[0])                  # how far it is thrown back
        U, V = np.meshgrid(np.linspace(-1, 1, 30), np.linspace(0, 1, 42))
        hang = sm(.80, .92, np.abs(U))
        drop = .16 + .24 * messy * fbm(V * 4 + seed, U * 0 + 3)
        px = np.where(np.abs(U) < .86, U / .86 * .475, np.sign(U) * (.475 + .018 * np.sin(V * 40 + seed) * hang))
        rum = (fbm(U * 2.4 + seed, V * 5) - .45) * .12 * messy + .035 * messy * np.abs(np.sin(U * 5 + V * 9 + seed)) * sm(.35, 0, V)
        py = .155 + rum * (1 - hang) - hang * drop * np.clip((np.abs(U) - .86) / .14, 0, 1) - .03 * hang
        slant = .16 * messy * U * (1 - V)
        self.grid("%s" % blanket, np.stack([px, py, top + slant + V * (.99 - top - slant)], -1))
        fold = np.stack([U * .47, .172 + .02 * np.sin(np.clip(V, 0, 1) * math.pi) + rum * .6, top + .16 * messy * U * .9 - .02 + V * .17], -1)      # turned-down edge
        self.grid("linen", fold[::4, ::2])

    def bunk(self, x, z, yaw, seed):
        for k, y in enumerate((.40, 1.42)):
            self.bed(x, y, z, yaw, ("blanket", "blanket_red")[(seed + k) % 3 == 0], (.9, .35, .7, .15)[(seed + k) % 4], seed * 2.3 + k * 5.1)
            self.place(x, 0, z, yaw)
            for s in (-1, 1):
                self.box("steel", (s * .47 - .012, y - .05, -1.0), (s * .47 + .012, y + .0, 1.0), .003)
                self.box("steel", (-.47, y - .05, s * 1.0 - .012), (.47, y, s * 1.0 + .012), .003)
        for s in (-1, 1):
            for x1 in (-.47, .47):
                self.lathe("dark", [(.026, 0), (.026, .03), (.02, .034)], (x1, 0, s), 10)
            self.tube("steel", [(-.47, 0, s), (-.47, 1.86, s), (.47, 1.86, s), (.47, 0, s)], .019)
            for y in (.68, 1.64):
                self.tube("steel", [(-.47, y, s), (.47, y, s)], .012, 8)
        self.tube("steel", [(.48, 1.62, -.95), (.48, 1.68, -.8), (.48, 1.68, .1), (.48, 1.42, .2)], .013, 8)           # rail and ladder
        for y in (.32, .62, .92, 1.22):
            self.tube("steel", [(.5, y, .55), (.5, y, .85)], .012, 8)
        for k in (.55, .85):
            self.tube("steel", [(.5, .06, k), (.5, 1.42, k)], .014, 8)

    def parka(self, x, y, z, yaw, mat, seed=0):
        """A heavy coat on a hook; z points away from the wall."""
        self.place(x, y, z, yaw)
        T, V = np.meshgrid(np.linspace(0, 2 * math.pi, 40), np.linspace(0, 1, 30))
        w = .10 + .17 * sm(0, .16, V) + .05 * V
        d = .05 + .055 * sm(0, .2, V) + .03 * V
        fold = 1 + .10 * np.sin(T * 7 + seed + V * 2) * sm(.2, 1, V) + .08 * (fbm(T * 2 + seed, V * 6) - .5)
        self.grid(mat, np.stack([w * np.cos(T) * fold, -.02 - V * .92 - .02 * np.sin(T * 3 + seed) * V, .11 + d * np.sin(T) * fold], -1)[:, ::-1])
        for s in (-1, 1):
            T2, V2 = np.meshgrid(np.linspace(0, 2 * math.pi, 18), np.linspace(0, 1, 22))
            r = (.072 - .018 * V2) * (1 + .12 * np.sin(V2 * 26 + seed + np.cos(T2)))
            self.grid(mat, np.stack([s * (.23 + .09 * sm(0, .5, V2)) + r * np.cos(T2), -.16 - V2 * .62, .12 + .03 * V2 + r * np.sin(T2)], -1)[:, ::-1])
            self.box("dark", (s * .32 - .055, -.80, .1), (s * .32 + .055, -.765, .2), .015)
        T3, V3 = np.meshgrid(np.linspace(0, 2 * math.pi, 26), np.linspace(0, 2 * math.pi, 10))                            # the fur of the hood
        T4, V4 = np.meshgrid(np.linspace(0, 2 * math.pi, 22), np.linspace(0, 1, 10))
        q = np.sin(V4 * math.pi / 2) * (1 + .06 * np.sin(T4 * 5 + seed))
        self.grid(mat, np.stack([.135 * q * np.cos(T4), -.10 + .13 * q * np.sin(T4), .06 + .12 * V4 ** 3], -1))                  # the hood itself, hanging back
        r = .024 * (1 + .5 * fbm(T3 * 9 + seed, V3 * 2))
        self.grid("fur", np.stack([(.125 + r * np.cos(V3)) * np.cos(T3), -.09 + (.10 + r * np.cos(V3)) * np.sin(T3), .19 + r * np.sin(V3)], -1))
        self.box("steel", (-.006, -.88, .235), (.006, -.2, .243), .002)

    def boot(self, x, z, yaw, tipped=False):
        self.place(x, .05 if tipped else 0, z, yaw)
        self.box("dark", (-.05, 0, -.16), (.05, .035, .13), .015)
        self.box("boots", (-.047, .03, -.155), (.047, .11, .12), .035, 3)
        self.box("boots", (-.05, .06, -.0), (.05, .30, .125), .04, 3)
        self.box("fur", (-.052, .285, -.004), (.052, .33, .13), .02, 2)

    def save(self, name):
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o)
        for mat, (v, f) in self.m.items():
            me = bpy.data.meshes.new(mat)
            me.from_pydata([(x, -z, y) for x, y, z in v], [], f)
            me.validate()
            me.materials.append(bpy.data.materials.new(mat))
            ob = bpy.data.objects.new("fit_" + mat, me)
            me.name = "fit_" + mat
            bpy.context.scene.collection.objects.link(ob)
            bm = bmesh.new()
            bm.from_mesh(me)
            if mat not in ("paper",):
                bmesh.ops.recalc_face_normals(bm, faces=[q for q in bm.faces])
            for q in bm.faces:
                q.smooth = True
            for e in bm.edges:
                if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(50):
                    e.smooth = False
            bm.to_mesh(me)
            bm.free()
            w = ob.modifiers.new("w", "WEIGHTED_NORMAL")
            w.keep_sharp = True
        path = os.path.abspath("assets/models/%s.glb" % name)
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=True, export_texcoords=False, export_materials="EXPORT")
        print("%s: %s" % (name, ", ".join("%s %d" % (k, len(v[1])) for k, v in self.m.items())))


# ================================================================== the mess
k = Kit()
for i, (x, z) in enumerate(((-3.6, -3.2), (-3.6, -6.6), (-.6, -2.4))):
    k.table(x, z, (0, 1.5, -2)[i])
    for j in range(3):
        u, v = rng.uniform(-.8, .8), rng.choice([-.19, .19])
        k.tray(u, .75, v)
        k.plate(u - .08, .76, v + rng.uniform(-.02, .02))
        k.mug(u + .13, .76, v - .07, rng.uniform(0, 360))
        k.box("steel", (u + .05, .764, v - .02), (u + .064, .767, v + .15), .001, 1)
    k.mug(rng.uniform(-.5, .5), .75, 0, 0, True)
    k.bottle(rng.uniform(-.6, .6), .75, .02)
    k.paper(rng.uniform(-.6, .6), .752, .1, rng.uniform(-40, 40))
k.place()
# the counter: cupboards, a steel top with its sink, the hob
k.box("dark", (-3.36, 0, -9.78), (.96, .1, -9.26), .004)
for i in range(7):
    x0 = -3.4 + i * .628
    k.box("enamel", (x0 + .004, .1, -9.8), (x0 + .624, .86, -9.24), .004)
    k.box("enamel", (x0 + .014, .115, -9.24), (x0 + .614, .845, -9.218), .006)
    if i == 4:
        k.box("steel", (x0 + .07, .74, -9.2), (x0 + .56, .755, -9.185), .004)
        k.box("dark", (x0 + .08, .25, -9.219), (x0 + .55, .66, -9.212), .01)                                       # oven window
    else:
        k.tube("steel", [(x0 + .1, .78, -9.22), (x0 + .1, .78, -9.19), (x0 + .24, .78, -9.19), (x0 + .24, .78, -9.22)], .006, 6)
k.box("steel", (-3.44, .86, -9.82), (-2.95, .9, -9.16), .006)
k.box("steel", (-2.35, .86, -9.82), (1.04, .9, -9.16), .006)
k.box("steel", (-2.95, .86, -9.82), (-2.35, .9, -9.72), .003)
k.box("steel", (-2.95, .86, -9.26), (-2.35, .9, -9.16), .003)
k.box("steel", (-2.95, .70, -9.72), (-2.35, .71, -9.26), .002)
for a, b in (((-2.96, .7, -9.72), (-2.94, .895, -9.26)), ((-2.36, .7, -9.72), (-2.34, .895, -9.26)), ((-2.95, .7, -9.73), (-2.35, .895, -9.715)), ((-2.95, .7, -9.265), (-2.35, .895, -9.25))):
    k.box("steel", a, b, .003)
k.tube("steel", [(-2.65, .9, -9.77), (-2.65, 1.2, -9.77), (-2.65, 1.2, -9.56), (-2.65, 1.12, -9.55)], .013)
k.plate(-2.72, .712, -9.45); k.plate(-2.70, .728, -9.47); k.plate(-2.73, .744, -9.46); k.mug(-2.5, .712, -9.4, 40)
k.box("steel", (-3.44, .9, -9.83), (1.04, 1.32, -9.815), .003)                                                  # splashback
for x in (-.74, -.36):
    for z in (-9.62, -9.36):
        k.lathe("dark", [(.095, .9), (.1, .904), (.1, .912), (.001, .912)], (x, 0, z), 24)
k.lathe("steel", [(.13, .912), (.135, .92), (.135, 1.10), (.14, 1.104), (.128, 1.104), (.127, .93), (.001, .93)], (-.74, 0, -9.36), 28)
k.tube("dark", [(-.61, 1.06, -9.3), (-.45, 1.07, -9.2)], .011, 8)
k.lathe("steel", [(.085, .912), (.095, .93), (.09, 1.05), (.03, 1.09), (.016, 1.10), (.016, 1.115)], (-.36, 0, -9.62), 24)   # kettle
k.tube("dark", [(-.44, 1.05, -9.62), (-.42, 1.17, -9.62), (-.30, 1.17, -9.62), (-.28, 1.05, -9.62)], .009, 8)
k.tube("steel", [(-.28, .98, -9.6), (-.21, 1.06, -9.55)], .014, 8)
k.box("enamel", (.1, .9, -9.72), (.62, 1.2, -9.36), .012)                                                       # microwave
k.box("dark", (.13, .93, -9.362), (.48, 1.17, -9.352), .008)
k.box("dark", (.5, .93, -9.362), (.6, 1.17, -9.354), .004)
# wall cupboards, one door hanging open, and an open shelf with crockery
for i in range(3):
    x0 = -3.0 + i * .6
    k.box("enamel", (x0 + .004, 1.6, -9.84), (x0 + .596, 2.3, -9.52), .004)
    if i != 1:
        k.box("enamel", (x0 + .01, 1.61, -9.52), (x0 + .59, 2.29, -9.5), .006)
        k.box("steel", (x0 + .05, 1.68, -9.5), (x0 + .062, 1.82, -9.482), .003)
k.place(-1.81, 0, -9.52, 72)
k.box("enamel", (-.58, 1.61, 0), (0, 2.29, .02), .006)
k.place()
for y in (1.62, 1.98):
    k.box("steel", (-1.15, y, -9.84), (.6, y + .02, -9.56), .003)
    for x in (-1.12, .56):
        k.box("steel", (x, y - .1, -9.84), (x + .015, y, -9.62), .002)
    x = -1.05
    while x < .5:
        if rng.random() < .45:
            for j in range(rng.integers(2, 7)):
                k.plate(x + .08, y + .02 + j * .013, -9.7, .10)
            x += .27
        elif rng.random() < .75:
            k.mug(x, y + .02, -9.68 + rng.uniform(-.04, .04), rng.uniform(0, 360)); x += .13
        else:
            k.bottle(x, y + .02, -9.7, .8); x += .12
# refrigerator, open a hand's breadth, papers on it
k.box("enamel", (1.12, .04, -9.82), (1.8, 1.92, -9.2), .02, 3)
k.place(1.79, 0, -9.19, 9)
k.box("enamel", (-.665, .62, 0), (0, 1.9, .055), .018, 3)
k.box("steel", (-.63, .95, .058), (-.612, 1.45, .085), .005)
k.box("paper", (-.42, 1.3, .056), (-.21, 1.58, .058), 0)
k.box("paper", (-.25, 1.05, .056), (-.12, 1.22, .058), 0)
k.place()
k.box("enamel", (1.125, .05, -9.19), (1.79, .6, -9.135), .018, 3)
# what lies on the floor, the notice board
for i in range(9):
    k.paper(rng.uniform(-5, 1.2), .012, rng.uniform(-8.4, -.8), rng.uniform(0, 180))
k.place(-4.7, .013, -5.1, 20); k.tray(0, 0, 0)
k.place(); k.plate(-4.45, .013, -4.75); k.mug(-1.4, .013, -5.5, 0, True); k.bottle(.9, .013, -6.2)
k.box("wood", (-1.9, 1.2, -.185), (-.5, 2.05, -.16), .004)
for i in range(8):
    x, y = -1.8 + (i % 4) * .33 + rng.uniform(-.03, .03), 1.68 - (i // 4) * .4 + rng.uniform(-.03, .03)
    k.box("paper", (x, y, -.19), (x + .2, y + .27, -.187), 0)
k.save("surface_mess")

# ================================================================== the bunk room
k = Kit()
for i, (x, z, yaw) in enumerate(((-11.35, -1.35, 0), (-11.35, -4.2, 0), (-11.35, -7.05, 180), (-8.6, -9.3, 90))):
    k.bunk(x, z, yaw, i)
k.place()
for x, z, yaw in ((-10.55, -2.0, 70), (-10.62, -2.22, 95), (-10.5, -6.4, 100), (-7.4, -8.6, 10)):
    k.boot(x, z, yaw)
k.boot(-10.2, -6.0, 200, False)
k.place()
for i in range(6):
    k.paper(rng.uniform(-10.3, -7), .012, rng.uniform(-7.5, -1), rng.uniform(0, 180))
k.mug(-8.2, .765, -.85, 30); k.paper(-7.75, .765, -.8, 12); k.paper(-7.62, .768, -.74, -20); k.bottle(-8.28, .765, -.6)
k.box("wood", (-10.86, 0, -3.1), (-10.46, .42, -2.7), .01); k.mug(-10.7, .42, -2.9, 100); k.box("red_book", (-10.62, .42, -3.02), (-10.5, .45, -2.84), .003)
k.box("wood", (-6.19, 1.78, -9.0), (-6.16, 1.88, -7.9), .004)
for i, z in enumerate((-8.75, -8.2)):
    k.place()
    k.tube("steel", [(-6.19, 1.84, z), (-6.26, 1.84, z), (-6.28, 1.88, z)], .008, 6)
    k.parka(-6.2, 1.84, z, 270, ("parka", "blanket")[i], i * 2.2)
k.save("surface_bunk")

# ================================================================== arrival hall: coats, boots, the way out into the cold
k = Kit()
k.box("wood", (1.0, 1.76, .165), (2.65, 1.88, .19), .004)                                                       # rail on the north wall beside the yard door
for i, x in enumerate((1.2, 1.62, 2.4)):
    k.place()
    k.tube("steel", [(x, 1.82, .19), (x, 1.82, .26), (x, 1.86, .28)], .008, 6)
    k.parka(x, 1.82, .19, 0, ("parka", "parka", "blanket")[i], 1.3 + i * 1.7)
k.place()
k.box("wood", (1.0, .40, .2), (2.6, .44, .58), .008)                                                            # bench
for x in (1.12, 2.48):
    k.box("steel", (x - .02, 0, .24), (x + .02, .4, .54), .004)
for x, z, yaw in ((1.25, .42, 175), (1.42, .42, 186), (1.9, .40, 170), (2.2, .75, 120), (2.05, .44, 184)):
    k.boot(x, z, yaw)
k.place()
for x, tilt in ((.38, .05), (.52, .09)):                                                                         # two snow shovels against the wall
    k.tube("wood", [(x, .42, .55 - tilt), (x + .02, 1.5, .22)], .016, 8)
    k.tube("dark", [(x - .06, 1.5, .22), (x + .1, 1.5, .22)], .014, 8)
    U, V = np.meshgrid(np.linspace(-1, 1, 9), np.linspace(0, 1, 9))
    k.grid("steel", np.stack([x + U * .17, .02 + V * .44, .58 - tilt - V * .08 + .05 * U ** 2], -1))
U, V = np.meshgrid(np.linspace(0, 1, 60), np.linspace(0, 1, 16))                                                   # what has blown in under the roller door
h = (.30 * fbm(U * 5 + 2, V * 1.5) + .04) * sm(1, .0, V) ** 1.5 * sm(0, .12, U) * sm(1, .88, U)
k.grid("snow", np.stack([.75 + V * (.7 + 1.0 * fbm(U * 4 + 8, U * 0)), h - .004, 9.1 - U * 6.2], -1))
k.save("surface_gear")
