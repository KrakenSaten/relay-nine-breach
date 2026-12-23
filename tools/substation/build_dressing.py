# The dressing of Substation 9-B: what lies on its walls, under its ceilings and along its
# floors. Joints and tie holes in the concrete, dirt where wall meets floor, purlins and red
# sprinkler pipe, looms of cable, conduits, cabinets, pipes, a rail along the walls, worn
# paint. Original first-party work, deterministic.
#
#   blender -b --factory-startup -P tools/substation/build_dressing.py
#
# It reads the rooms (scan.py) and only uses what is free: nothing covers a sign, a lamp, a
# switch or a door. Nothing here has a collider, and all of it is either thin on a wall
# (under 0.25 m), above 2.4 m or flat on the floor, so cover, routes and lines of fire are
# those of the rooms. Run it again after moving anything that stands by a wall.
#
# Writes assets/models/dress_<room>.glb (one object per material, in level space) and
# scenes/levels/substation_9b/dressing.tscn.
import math, os, re, sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
import numpy as np
import scan as S

MAT = "scenes/levels/substation_9b/materials/"
OUT = S.LEVEL + "dressing.tscn"
MATERIALS = {
    "joint": "dress_joint", "steel": "flat_8c8f91ff_0_85_0_42_000000ff_0_00", "dark": "flat_212224ff_0_80_0_45_000000ff_0_00",
    "beam": "dress_beam", "red": "dress_red", "cable": "dress_cable", "cabinet": "dress_cabinet", "galv": "duct_steel",
    "yellow": "flat_d9a814ff_0_10_0_55_000000ff_0_00", "paper": "flat_c7c7c2ff_0_00_0_85_000000ff_0_00",
    "led": "flat_33ff66ff_0_00_0_40_26ff59ff_3_00", "amber": "flat_ff991aff_0_00_0_40_ff8c1aff_4_00",
    "grime": "dress_grime", "line": "dress_line", "copper": "dress_copper",
}
NO_SHADOW = ("joint", "grime", "line", "paper", "led", "amber", "yellow")
#         ceiling, panels, purlins, loom height, wall lamps, wall decals, what hangs on the walls
ROOMS = {
    "dock":        dict(h=6.0, purlin=2.0, loom=4.3, lamps=2, streaks=3, kit=["cabinet", "conduit", "extinguisher", "pipes", "conduit", "notice"]),
    "corridor":    dict(h=3.6, purlin=0, loom=2.95, lamps=2, streaks=5, kit=["conduit", "extinguisher", "cabinet", "conduit", "notice"]),
    "hall":        dict(h=9.0, purlin=2.4, loom=5.2, lamps=3, streaks=8, kit=["pipes", "cabinet", "conduit", "extinguisher", "cabinet", "pipes", "conduit"]),
    "servers":     dict(h=3.6, purlin=0, loom=3.0, lamps=0, streaks=2, kit=["cabinet", "conduit", "extinguisher", "conduit"]),
    "control":     dict(h=4.5, purlin=0, loom=0, lamps=0, streaks=1, kit=["notice", "cabinet", "extinguisher", "conduit"]),
    "pump":        dict(h=9.0, purlin=2.2, loom=5.0, lamps=3, streaks=8, kit=["pipes", "pipes", "cabinet", "conduit", "extinguisher"]),
    "tunnel":      dict(h=3.3, purlin=0, loom=2.7, lamps=1, streaks=3, kit=["conduit", "cabinet"]),
    "switchgear":  dict(h=10.0, purlin=2.4, loom=5.6, lamps=3, streaks=7, kit=["cabinet", "conduit", "cabinet", "conduit", "extinguisher", "pipes"]),
    "core":        dict(h=12.0, purlin=2.4, loom=6.0, lamps=3, streaks=7, kit=["cabinet", "pipes", "conduit", "cabinet", "conduit"]),
    "office":      dict(h=3.6, purlin=0, loom=0, lamps=0, streaks=2, kit=["notice", "conduit", "extinguisher"]),
    "antechamber": dict(h=4.0, purlin=1.5, loom=3.2, lamps=0, streaks=1, kit=["conduit", "cabinet"]),
    "passage":     dict(h=3.0, purlin=0, loom=0, lamps=0, streaks=1, kit=["conduit"]),
}
CELL = .1


class Kit:
    """The dressing of one room. Every piece goes into the mesh of its material."""
    def __init__(self):
        self.m = {}
        self.F = (np.eye(3), np.zeros(3))

    def frame(self, origin, u, n):
        """Local axes: x along the wall, y up, z out of it."""
        self.F = (np.stack([u, (0, 1, 0), n], 1).astype(float), np.array(origin, float))

    def add(self, mat, v, f, uv=None):
        V, F, U = self.m.setdefault(mat, ([], [], []))
        o = len(V)
        V += [tuple(self.F[0] @ np.array(p, float) + self.F[1]) for p in v]
        F += [tuple(int(i) + o for i in q) for q in f]
        U += uv if uv else [(0, 0)] * len(v)

    def box(self, mat, a, b, r=0.0):
        a, b = np.minimum(a, b), np.maximum(a, b)
        if r <= 0:
            v = [(x, y, z) for x in (a[0], b[0]) for y in (a[1], b[1]) for z in (a[2], b[2])]
            self.add(mat, v, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])
            return
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1)
        for q in bm.verts:
            q.co = [(a[i] + b[i]) / 2 + q.co[i] * (b[i] - a[i]) for i in range(3)]
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(r, .45 * float(min(b - a))), segments=2, profile=.5, affect="EDGES")
        bm.verts.index_update()
        self.add(mat, [tuple(q.co) for q in bm.verts], [[q.index for q in f.verts] for f in bm.faces])
        bm.free()

    def tube(self, mat, pts, r, n=8, bend=.06):
        P = [np.array(p, float) for p in pts]
        path = [P[0]]
        for a, b, c in zip(P, P[1:], P[2:]):
            k = min(bend, np.linalg.norm(b - a) / 2, np.linalg.norm(c - b) / 2)
            p, q = b + (a - b) / np.linalg.norm(a - b) * k, b + (c - b) / np.linalg.norm(c - b) * k
            path += [(1 - t) ** 2 * p + 2 * t * (1 - t) * b + t * t * q for t in ((0, .33, .67, 1) if bend > .02 else (0, 1))]
        path.append(P[-1])
        v, u = [], None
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

    def turn(self, mat, prof, at, axis="z", n=16):
        """prof: (radius, distance along the axis)."""
        ax = {"x": lambda a, b, h: (h, a, b), "y": lambda a, b, h: (a, h, b), "z": lambda a, b, h: (a, b, h)}[axis]
        v = [np.array(at, float) + ax(r * math.cos(t), r * math.sin(t), h) for r, h in prof for t in np.linspace(0, 2 * math.pi, n, False)]
        k = len(prof)
        f = [(j * n + i, (j + 1) * n + i, (j + 1) * n + (i + 1) % n, j * n + (i + 1) % n) for j in range(k - 1) for i in range(n)]
        self.add(mat, v, f + [tuple(range(n)), tuple(range(k * n - 1, (k - 1) * n - 1, -1))])

    def sheet(self, mat, p, uv):
        """One quad facing local +z, or up; p in order."""
        self.add(mat, p, [(0, 1, 2, 3)], uv)

    # -------------------------------------------------------------- what hangs on a wall
    # Each: x = the middle, h = the ceiling; stands on z = 0. SIZE has width, y from, y to.
    def cabinet(self, x, h, rng):
        w, y0, y1, d = .31, 1.32, 2.22, .19
        self.box("cabinet", (x - w, y0, 0), (x + w, y1, d), .012)
        self.box("joint", (x - w + .035, y0 + .035, d - .002), (x + w - .035, y1 - .035, d + .001))
        self.box("cabinet", (x - w + .042, y0 + .042, d - .004), (x + w - .042, y1 - .042, d + .008), .006)
        self.box("steel", (x + w - .11, y0 + .38, d), (x + w - .085, y0 + .52, d + .030), .005)
        for y in (y0 + .14, y1 - .14):
            self.turn("dark", [(.009, -.045), (.009, .045)], (x - w + .030, y, d + .004), "y", 8)
        t = .058
        self.add("yellow", [(x - t - .07, y1 - .24, d + .0095), (x + t - .07, y1 - .24, d + .0095), (x - .07, y1 - .24 + t * 1.73, d + .0095)], [(0, 1, 2)])
        self.add("joint", [(x - .078, y1 - .228, d + .0102), (x - .062, y1 - .228, d + .0102), (x - .070, y1 - .170, d + .0102)], [(0, 1, 2)])
        for i, m in enumerate(("led", "led", "amber") if rng.random() < .6 else ("led", "amber", "led")):
            self.turn("dark", [(.013, 0), (.013, .010)], (x + .06 + i * .055, y1 - .15, d + .007), "z", 10)
            self.turn(m, [(.008, 0), (.007, .0145), (.003, .016)], (x + .06 + i * .055, y1 - .15, d + .007), "z", 8)
        self.box("paper", (x - .16, y0 + .17, d + .0082), (x + .05, y0 + .32, d + .0090))
        for i in range(3):                                                    # its cables go up
            xx = x - .14 + i * .13
            self.turn("dark", [(.022, 0), (.022, .03)], (xx, y1, .085), "y", 10)
            self.tube("steel" if i < 2 else "cable", [(xx, y1, .085), (xx, y1 + .22, .085), (xx, y1 + .30, .035), (xx, h - .02, .035)], .014, 8)
        for y in np.arange(y1 + .55, h - .2, 1.3):
            self.box("dark", (x - .18, y, 0), (x + .16, y + .028, .055), .004)

    def conduit(self, x, h, rng):
        n = int(rng.integers(2, 5))
        base = 1.45 + rng.random() * .5
        w = .055 * n
        self.box("galv", (x - w - .03, base, 0), (x + w + .03, base + .24, .085), .008)
        self.box("steel", (x - w - .018, base + .012, .082), (x + w + .018, base + .228, .090), .004)
        for sx in (-1, 1):
            for y in (base + .03, base + .21):
                self.turn("dark", [(.007, 0), (.006, .004)], (x + sx * (w + .004), y, .089), "z", 6)
        for i in range(n):
            xx = x + (i - (n - 1) / 2) * .085
            r = (.012, .016, .021)[int(rng.integers(0, 3))]
            self.turn("dark", [(r + .010, 0), (r + .010, .026)], (xx, base + .24, .042), "y", 10)
            self.tube("steel", [(xx, base + .24, .042), (xx, h - .02, .042)], r, 8)
        for y in np.arange(base + .7, h - .2, 1.15):
            self.box("dark", (x - w - .02, y, 0), (x + w + .02, y + .026, .068), .004)
        if rng.random() < .6:                                                 # one goes down, to nothing visible
            self.tube("cable", [(x, base, .042), (x, .9, .042), (x, .06, .046)], .010, 6)

    def extinguisher(self, x, h, rng):
        self.box("red", (x - .16, 1.42, .003), (x + .16, 1.74, .009), .002)
        self.box("paper", (x - .125, 1.47, .0088), (x + .125, 1.505, .0098))
        self.turn("paper", [(.030, .0088), (.030, .0098)], (x - .03, 1.60, 0), "z", 14)
        self.box("paper", (x + .02, 1.55, .0088), (x + .055, 1.68, .0098))
        self.turn("red", [(.02, .42), (.070, .425), (.074, .45), (.074, .88), (.062, .935), (.030, .960), (.022, .975)], (x, 0, .115), "y", 18)
        self.turn("dark", [(.022, .975), (.022, 1.01), (.012, 1.015)], (x, 0, .115), "y", 10)
        self.box("dark", (x - .015, 1.005, .09), (x + .075, 1.022, .14), .004)
        self.box("steel", (x - .015, 1.040, .095), (x + .080, 1.050, .135), .003)
        self.tube("cable", [(x - .02, .995, .115), (x - .10, .98, .125), (x - .098, .60, .125)], .011, 7)
        self.box("dark", (x - .080, .62, .02), (x + .080, .655, .05), .004)
        self.box("dark", (x - .03, .55, .02), (x + .03, .95, .035), .004)

    def notice(self, x, h, rng):
        w = .42
        self.box("dark", (x - w, 1.32, 0), (x + w, 2.02, .022), .006)
        self.box("cabinet", (x - w + .025, 1.345, .020), (x + w - .025, 1.995, .0235))
        for i in range(7):
            a, b = .105 + .03 * rng.random(), .15 + .03 * rng.random()
            cx, cy, t = x - .28 + (i % 4) * .185 + rng.random() * .03, (1.82 if i < 4 else 1.52) + rng.random() * .03, (rng.random() - .5) * .16
            z = .0245 + i * .0004
            p = [(cx + sx * a / 2 * math.cos(t) - sy * b / 2 * math.sin(t), cy + sx * a / 2 * math.sin(t) + sy * b / 2 * math.cos(t), z + (.006 if sy < 0 and sx > 0 else 0)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            self.sheet("paper", p, None)
            self.turn("red" if i % 2 else "yellow", [(.007, 0), (.005, .008)], (cx, cy + b / 2 - .012, z), "z", 8)

    def pipes(self, x, h, rng):
        """Two risers with flanges, one with a valve."""
        for xx, r, m in ((x - .11, .062, "galv"), (x + .09, .045, "red" if rng.random() < .35 else "cabinet")):
            self.turn(m, [(r, .02), (r, h - .01)], (xx, 0, .105), "y", 14)
            for y in (.05, 2.55, h - .10):
                self.turn("steel", [(r + .034, y), (r + .034, y + .018), (r + .034, y + .022), (r + .034, y + .040)], (xx, 0, .105), "y", 16)
                for k in range(6):
                    a = k * math.pi / 3
                    self.turn("dark", [(.007, y - .010), (.007, y + .050)], (xx + (r + .020) * math.cos(a), 0, .105 + (r + .020) * math.sin(a)), "y", 6)
            for y in np.arange(1.5, h - .5, 1.9):
                self.box("dark", (xx - r - .02, y, 0), (xx + r + .02, y + .035, .115 + r), .005)
        y = 1.18
        self.turn("steel", [(.050, y - .09), (.066, y - .05), (.066, y + .05), (.050, y + .09)], (x + .09, 0, .105), "y", 14)
        self.turn("steel", [(.018, .14), (.018, .205)], (x + .09, y, 0), "z", 8)
        ring = [(x + .09 + .085 * math.cos(a), y + .085 * math.sin(a), .205) for a in np.linspace(0, 2 * math.pi, 19)]
        self.tube("red", ring, .009, 6, .01)
        for a in (0, math.pi / 3, 2 * math.pi / 3):
            c, s = .085 * math.cos(a), .085 * math.sin(a)
            self.tube("red", [(x + .09 - c, y - s, .205), (x + .09 + c, y + s, .205)], .006, 5)


SIZE = {"cabinet": (.42, 1.28, 9), "conduit": (.28, .05, 9), "extinguisher": (.24, .35, 1.8), "notice": (.48, 1.27, 2.08), "pipes": (.24, 0, 9)}


class Face:
    """One side of a wall, inside one room, with what is taken on it."""
    def __init__(self, room, origin, u, n, length, height):
        self.room, self.o, self.u, self.n, self.L, self.H = room, np.array(origin, float), np.array(u, float), np.array(n, float), length, height
        shape = (max(1, int(length / CELL)), max(1, int(height / CELL)))
        self.flat, self.deep = np.zeros(shape, bool), np.zeros(shape, bool)
        self.dado = False

    def block(self, mask, lo, hi, reach, pad):
        a, b = (lo - self.o) @ self.n, (hi - self.o) @ self.n
        if max(a, b) < .006 or min(a, b) > reach:
            return
        s, t = sorted(((lo - self.o) @ self.u, (hi - self.o) @ self.u))
        i0, i1 = int(np.floor((s - pad) / CELL)), int(np.ceil((t + pad) / CELL))
        j0, j1 = int(np.floor((lo[1] - self.o[1] - pad) / CELL)), int(np.ceil((hi[1] - self.o[1] + pad) / CELL))
        mask[max(0, i0):max(0, i1), max(0, j0):max(0, j1)] = True

    def free(self, mask, u0, u1, y0, y1):
        q = mask[max(0, int(u0 / CELL)):int(math.ceil(u1 / CELL)), max(0, int(y0 / CELL)):int(math.ceil(y1 / CELL))]
        return u0 >= 0 and u1 <= self.L and q.size > 0 and not q.any()

    def runs(self, mask, y0, y1, least):
        """Free stretches along the wall at a height."""
        busy = mask[:, max(0, int(y0 / CELL)):max(1, int(math.ceil(y1 / CELL)))].any(1)
        out, a = [], None
        for i, b in enumerate(list(busy) + [True]):
            if not b and a is None:
                a = i
            elif b and a is not None:
                s, t = a * CELL, min(self.L, i * CELL) if i < len(busy) else self.L
                if t - s >= least:
                    out.append((s, t))
                a = None
        return out


def faces(level):
    out = []
    for _, name, lo, hi in level["walls"]:
        d = hi - lo
        t = 0 if d[0] < d[2] else 2
        if d[t] > .5 or d[1] < 1.0 or d[2 - t] < .6:
            continue
        for s in (-1, 1):
            n = np.zeros(3)
            n[t] = s
            p = (lo + hi) / 2
            p[t] = hi[t] if s > 0 else lo[t]
            probe = p + n * .3
            probe[1] = 1.5
            room = next((r for r, (a, b) in level["rooms"].items() if r in ROOMS and (probe > a).all() and (probe < b).all()), None)
            if room is None:
                continue
            a, b = level["rooms"][room]
            u = np.cross((0, 1, 0), n)
            k = 2 - t
            e0, e1 = max(lo[k], a[k]), min(hi[k], b[k])
            if e1 - e0 < .6:
                continue
            o = p.copy()
            o[k] = e0 if u[k] > 0 else e1
            o[1] = lo[1]
            f = Face(room, o, u, n, e1 - e0, min(hi[1], ROOMS[room]["h"]) - lo[1])
            for r, nm, l2, h2 in level["things"]:
                if h2[1] < o[1] + .12 or l2[1] > o[1] + f.H - .03:
                    continue                           # floor plates; what lies on the ceiling
                if nm.startswith("Door"):
                    f.block(f.deep, l2 - (1.1, 0, 1.1), h2 + (1.1, 0, 1.1), .5, .1)
                f.block(f.flat, l2, h2, .10, .05)
                f.block(f.deep, l2, h2, .36, .10)
            for r, nm, l2, h2 in level["walls"]:
                f.block(f.flat, l2, h2, .10, 0)
                f.block(f.deep, l2, h2, .30, .06)
            f.dado = any((np.minimum(h2, hi + .05) - np.maximum(l2, lo - .05))[k] > .3 and abs((l2 + h2)[t] - (lo + hi)[t]) < .1 for r, nm, l2, h2 in level.get("dado", []))
            out.append(f)
    return out


def dress_wall(k, f, rng, spec):
    k.frame(f.o, f.u, f.n)
    low = 1.24 if f.dado and f.o[1] < .1 else 0.0
    ground = f.o[1] < .1
    # joints between the panels, and the holes of the shuttering
    if f.room not in ("office",) and f.H - low > .5:
        W = f.L / max(1, round(f.L / 2.4))
        rows = [low + i * 2.1 for i in range(1, int((f.H - low) / 2.1) + 1) if f.H - low - i * 2.1 > .4]
        for y in rows:
            for a, b in f.runs(f.flat, y - .02, y + .02, .3):
                k.box("joint", (a, y - .008, 0), (b, y + .008, .0035))
        flip = f.flat.T
        for i in range(1, round(f.L / W)):
            x, a = i * W, None
            col = flip[:, min(f.flat.shape[0] - 1, int(x / CELL))]
            for j in range(int(low / CELL), len(col) + 1):
                busy = j == len(col) or col[j]
                if not busy and a is None:
                    a = j * CELL
                elif busy and a is not None:
                    if j * CELL - a > .3:
                        k.box("joint", (x - .008, max(a, low), 0), (x + .008, min(j * CELL, f.H), .0035))
                    a = None
        edges = [low] + rows + [f.H]
        for y0, y1 in zip(edges, edges[1:]):
            if y1 - y0 < 1.0:
                continue
            for i in range(round(f.L / W)):
                for x in (i * W + W * .22, i * W + W * .78):
                    for y in (y0 + (y1 - y0) * .24, y0 + (y1 - y0) * .76):
                        if f.free(f.flat, x - .06, x + .06, y - .06, y + .06):
                            k.turn("joint", [(.026, 0), (.026, .0030), (.018, .0036)], (x, y, 0), "z", 10)
    # dirt: up from the floor, over the dado, down from the ceiling
    uv = lambda a, b, s: [(a / 3 + s, 1), (b / 3 + s, 1), (b / 3 + s, 0), (a / 3 + s, 0)]
    s = float(rng.random())
    face = .0275 if f.dado and ground else .003
    if ground:
        k.sheet("grime", [(0, 0, face), (f.L, 0, face), (f.L, .62, face), (0, .62, face)], uv(0, f.L, s))
        k.sheet("grime", [(f.L, .0135, face), (0, .0135, face), (0, .0135, .75), (f.L, .0135, .75)], uv(0, f.L, s + .4))
        if f.dado:
            k.sheet("grime", [(0, 1.21, .0045), (f.L, 1.21, .0045), (f.L, 1.75, .0045), (0, 1.75, .0045)], uv(0, f.L, s + .2))
    top = min(1.5, f.H * .3)
    if abs(f.o[1] + f.H - ROOMS[f.room]["h"]) < .1 and f.room not in ("office", "control"):
        k.sheet("grime", [(f.L, f.H, .0045), (0, f.H, .0045), (0, f.H - top, .0045), (f.L, f.H - top, .0045)], uv(0, f.L, s + .7))
        if spec["purlin"]:                                                    # an angle where the ceiling lands
            for a, b in f.runs(f.flat, f.H - .1, f.H, .4):
                k.box("beam", (a, f.H - .11, 0), (b, f.H, .012))
                k.box("beam", (a, f.H - .012, 0), (b, f.H, .11))
    # a rail that keeps the trolleys off the dado
    if f.dado and ground and f.room not in ("office", "control"):
        for a, b in f.runs(f.flat, .5, .72, .9):
            k.box("steel", (a + .03, .565, .050), (b - .03, .655, .062), .004)
            for y in (.565, .643):
                k.box("steel", (a + .03, y, .036), (b - .03, y + .012, .060))
            for x in np.arange(a + .14, b - .08, 1.2):
                k.box("dark", (x - .03, .585, .024), (x + .03, .635, .052))
                k.turn("dark", [(.011, .060), (.009, .067)], (x, .610, 0), "z", 6)
    # a loom of cable on hooks
    y = spec["loom"]
    if y and y < f.H - .3:
        for a, b in f.runs(f.deep, y - .28, y + .22, 2.4):
            n = max(1, round((b - a - .2) / 1.5))
            xs = np.linspace(a + .1, b - .1, n + 1)
            for x in xs:
                k.box("dark", (x - .016, y - .10, 0), (x + .016, y + .14, .012))
                k.tube("dark", [(x, y + .02, .006), (x, y - .02, .13), (x, y + .06, .15)], .008, 5, .02)
            for c in range(5):
                r = (.016, .013, .018, .011, .014)[c]
                z, yy, sag = .035 + (c % 3) * .036, y + (.034 if c > 2 else .0), .05 + .07 * rng.random()
                pts = []
                for p, q in zip(xs, xs[1:]):
                    for t in (0, .25, .5, .75):
                        pts.append((p + (q - p) * t, yy - sag * 4 * t * (1 - t) + (.006 * rng.random()), z + .008 * math.sin(p * 3 + c)))
                pts.append((xs[-1], yy, z))
                k.tube("cable" if c != 1 else "red", [(xs[0] - .02, yy, z)] + pts, r, 6, .01)
            f.block(f.deep, f.o + f.u * a + (0, y - .3, 0), f.o + f.u * b + f.n * .2 + (0, y + .25, 0), .3, 0)


def hang(k, fs, rng, spec, taken):
    """Cabinets, pipes and the rest, spread over the free parts of the walls."""
    todo = [f for f in fs if f.o[1] < .1]
    kit = spec["kit"]
    want = max(len(kit), int(sum(f.L for f in todo) / 6.0))
    for i in range(want):
        what = kit[i % len(kit)]
        half, y0, y1 = SIZE[what]
        best = None
        for _ in range(60):
            f = todo[int(rng.integers(0, len(todo)))]
            x = half + rng.random() * max(0, f.L - 2 * half)
            top = min(y1, f.H)
            if what in ("cabinet", "conduit", "pipes") and f.H < spec["h"] - .2:
                continue
            at = f.o + f.u * x
            # the loom may be crossed; nothing else
            if not f.free(f.deep if not spec["loom"] else f.solid, x - half, x + half, y0, top):
                continue
            d = min([np.linalg.norm(at - q) for q in taken] + [99])
            if best is None or d > best[0]:
                best = (d, f, x, at)
        if best is None or best[0] < 1.1:
            continue
        _, f, x, at = best
        k.frame(f.o + f.n * (.026 if f.dado and what in ("extinguisher",) else .0), f.u, f.n)
        getattr(k, what)(x, f.H, rng)
        lo, hi = f.o + f.u * (x - half), f.o + f.u * (x + half) + f.n * .25 + np.array((0, f.H, 0))
        for g in fs:
            for m in (g.deep, g.solid):
                g.block(m, np.minimum(lo, hi), np.maximum(lo, hi), .3, .05)
        taken.append(at)


def dress_ceiling(k, room, level, spec):
    """Purlins across, and a sprinkler pipe along, where nothing hangs."""
    k.F = (np.eye(3), np.zeros(3))
    a, b = level["rooms"][room]
    h = spec["h"]
    c = [q for q in level.get("ceiling", []) if q[0] == room]
    lo, hi = (c[0][2].copy(), c[0][3].copy()) if c else (a + .15, b - .15)
    lo[[0, 2]] += .16
    hi[[0, 2]] -= .16
    things = [(l2, h2) for r, nm, l2, h2 in level["things"] if h2[1] > h - .42 and l2[1] < h]
    across = 0 if hi[0] - lo[0] < hi[2] - lo[2] else 2                        # the purlins run along this axis
    along = 2 - across

    def segments(p, axis, half, y0):
        """Free parts of a line at p on the other axis."""
        cuts = [(l2[axis] - .06, h2[axis] + .06) for l2, h2 in things if l2[2 - axis] < p + half and h2[2 - axis] > p - half and l2[1] < h and h2[1] > y0]
        s, out = lo[axis], []
        for q, r in sorted(cuts):
            if q - s > .5:
                out.append((s, q))
            s = max(s, r)
        if hi[axis] - s > .5:
            out.append((s, hi[axis]))
        return out

    if spec["purlin"]:
        n = int((hi[along] - lo[along]) / spec["purlin"])
        for i in range(n + 1):
            p = lo[along] + .3 + i * (hi[along] - lo[along] - .6) / max(1, n)
            for s, t in segments(p, across, .06, h - .20):
                def bx(w0, w1, y0, y1):
                    q0, q1 = np.zeros(3), np.zeros(3)
                    q0[across], q1[across], q0[along], q1[along], q0[1], q1[1] = s, t, p + w0, p + w1, y0, y1
                    k.box("beam", q0, q1)
                bx(-.05, .05, h - .014, h)
                bx(-.005, .005, h - .17, h - .01)
                bx(-.05, .05, h - .184, h - .170)
    if room in ("office", "control", "passage"):
        return
    y = h - (.25 if spec["purlin"] else .12)
    for share in ((.30, .72) if hi[across] - lo[across] > 8 else (.27,)):
        p = lo[across] + (hi[across] - lo[across]) * share
        for s, t in segments(p, along, .08, y - .12):
            def pt(v, yy, w=0.0):
                q = np.zeros(3)
                q[along], q[across], q[1] = v, p + w, yy
                return q
            k.tube("red", [pt(s + .05, y), pt(t - .05, y)], .027, 10)
            for v in np.arange(s + .5, t - .2, 2.8):
                k.turn("dark", [(.040, -.02), (.040, .02)], pt(v + .6, y), "xyz"[along], 10)
                k.tube("dark", [pt(v + .6, y), pt(v + .6, h)], .006, 5)
                k.turn("copper", [(.014, 0), (.011, -.03), (.006, -.055), (.022, -.058), (.022, -.061)], pt(v, y - .025), "y", 10)


def lanes(k, room):
    """Worn paint on the floor: (material line) strips, and a hatched field to keep clear."""
    k.F = (np.eye(3), np.zeros(3))
    y = .0125
    def strip(a, b, w=.09):
        a, b = np.array(a, float), np.array(b, float)
        d = (b - a) / np.linalg.norm(b - a)
        s = np.array((-d[1], d[0])) * w / 2
        p = [a + s, b + s, b - s, a - s]
        v = [(q[0], y, q[1]) for q in p]
        n = np.cross(np.subtract(v[1], v[0]), np.subtract(v[2], v[0]))
        k.sheet("line", v if n[1] > 0 else v[::-1], None)
    def path(*p):
        for a, b in zip(p, p[1:]):
            strip(a, b)
    def hatch(x0, z0, x1, z1, step=.32):
        path((x0, z0), (x1, z0), (x1, z1), (x0, z1), (x0, z0))
        w, d = x1 - x0, z1 - z0
        for c in np.arange(step, w + d, step):
            a = (x0 + min(c, w), z0 + max(0, c - w))
            b = (x0 + max(0, c - d), z0 + min(c, d))
            strip(a, b, .07)
    if room == "dock":
        path((6.55, .3), (6.55, 4.6), (6.9, 5.2), (6.9, 9.2), (5.45, 9.2))
        path((9.45, 1.6), (9.45, 11.4), (5.45, 11.4))
        hatch(7.55, 12.35, 9.0, 13.32)
    elif room == "hall":
        path((9.5, -19.2), (24.6, -19.2))
        path((13.4, -4.4), (24.6, -4.4), (24.6, -19.2))
        path((13.4, -4.4), (13.4, -19.2))
        hatch(26.2, -13.2, 27.8, -11.6)
    elif room == "switchgear":
        path((33.6, -16.3), (43.4, -16.3), (43.4, -8.7), (33.6, -8.7), (33.6, -16.3))
        path((36.9, -24.2), (46.9, -24.2))
        hatch(40.2, -3.6, 41.8, -2.35)
    elif room == "pump":
        path((-23.3, -6.9), (-7.0, -6.9))
        path((-23.3, -9.1), (-7.0, -9.1))
    elif room == "core":
        n = 40
        for i in range(n):
            if i % 5 < 4:
                a, b = i * math.tau / n, (i + 1) * math.tau / n
                strip((22 + 6.4 * math.cos(a), -52 + 6.4 * math.sin(a)), (22 + 6.4 * math.cos(b), -52 + 6.4 * math.sin(b)), .10)


def core_cables(k, rng):
    """Bundles from the array out to the walls, over the floor."""
    k.F = (np.eye(3), np.zeros(3))
    # the directions pass between the capacitors and the barriers, not through them
    for a in (.35, 1.45, 2.95, 3.9, 5.0, 5.5):
        for c in range(4):
            pts, w = [], rng.random() * 6
            for t in np.linspace(0, 1, 9):
                r, b = 2.9 + t * 6.6, a + .10 * math.sin(t * 5 + a) + (c - 1.5) * .055 / (2.9 + t * 6.6) * 1.6 + .012 * math.sin(t * 9 + w)
                x, z = 22 + r * math.cos(b), -52 + r * math.sin(b)
                pts.append((min(31.7, max(12.3, x)), .034, min(-42.3, max(-61.7, z))))
            k.tube("cable" if c != 2 else "copper", pts, .024 if c % 2 else .031, 7, .05)


def lamp_places(fs, level, spec, rng):
    """Free places at 2.8 m, as far from the lamps there are as they come."""
    out = []
    lights = [p for r, p in level["lights"]]
    for _ in range(spec["lamps"]):
        best = None
        for f in fs:
            if f.o[1] > .1 or f.H < 3.2:
                continue
            for x in np.arange(.8, f.L - .7, .4):
                y = 2.62 if spec["h"] < 4 else 2.95
                if not f.free(f.deep, x - .2, x + .2, y - .25, y + .45):
                    continue
                at = f.o + f.u * x + f.n * .25 + (0, y, 0)
                d = min(np.linalg.norm(at - q) for q in lights)
                if best is None or d > best[0] + .01:
                    best = (d, at, f)
        if best and best[0] > (2.0 if spec["h"] < 4 else 3.0):
            out.append((best[1], best[2].n))
            lights.append(best[1])
            best[2].block(best[2].deep, best[1] - .3, best[1] + .3, .6, 0)
    return out


def export(k, name):
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    tris = 0
    for mat in sorted(k.m):
        v, f, uv = k.m[mat]
        me = bpy.data.meshes.new("dress_" + mat)
        me.from_pydata([(x, -z, y) for x, y, z in v], [], f)
        if mat == "grime":
            lay = me.uv_layers.new()
            for l in me.loops:
                lay.data[l.index].uv = uv[l.vertex_index]
        me.materials.append(bpy.data.materials.new(mat))
        ob = bpy.data.objects.new("dress_" + mat, me)
        bpy.context.scene.collection.objects.link(ob)
        bm = bmesh.new()
        bm.from_mesh(me)
        if mat not in ("grime", "line", "paper", "yellow", "joint"):
            bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        for q in bm.faces:
            q.smooth = len(q.verts) == 4 and mat not in ("grime", "line")
        for e in bm.edges:
            if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(38):
                e.smooth = False
        tris += sum(len(q.verts) - 2 for q in bm.faces)
        bm.to_mesh(me)
        bm.free()
    bpy.ops.export_scene.gltf(filepath=os.path.abspath("assets/models/%s.glb" % name), export_format="GLB", export_yup=True, export_apply=True, export_texcoords=True, export_materials="EXPORT")
    return tris


# ================================================================== the scene
def xf(at, yaw=0, pitch=0):
    a, p = math.radians(yaw), math.radians(pitch)
    R = np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]]) @ np.array([[1, 0, 0], [0, math.cos(p), -math.sin(p)], [0, math.sin(p), math.cos(p)]])
    return "Transform3D(%s)" % ", ".join("%g" % (round(float(v), 5) + 0.0) for v in list(R.reshape(-1)) + list(at))


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    level = S.scan(S.LEVEL + "substation_9b.tscn")
    everything = faces(level)
    res, nodes, report = {}, [], {}

    def ref(kind, path):
        if path not in res:
            res[path] = (kind, "d%d" % (len(res) + 1))
        return 'ExtResource("%s")' % res[path][1]

    for i, (room, spec) in enumerate(ROOMS.items()):
        rng = np.random.default_rng(900 + i)
        fs = [f for f in everything if f.room == room]
        for f in fs:
            f.solid = f.deep.copy()                    # what stood there before the loom
        k = Kit()
        lamps = lamp_places(fs, level, spec, rng)
        for f in fs:
            for at, n in lamps:
                f.block(f.solid, at - .3, at + .3, .6, 0)
        for f in fs:
            dress_wall(k, f, rng, spec)
        hang(k, fs, rng, spec, [p for p, _ in lamps])
        dress_ceiling(k, room, level, spec)
        lanes(k, room)
        if room == "core":
            core_cables(k, rng)
        report[room] = (len(fs), export(k, "dress_" + room), len(lamps))
        nodes.append('[node name="%s" parent="." instance=%s]\n' % (room, ref("PackedScene", "assets/models/dress_%s.glb" % room)))
        for mat in sorted(k.m):
            nodes.append('[node name="dress_%s" parent="%s"]\n%smaterial_override = %s\n' % (mat, room, "cast_shadow = 0\n" if mat in NO_SHADOW else "", ref("Material", MAT + MATERIALS[mat] + ".tres")))
        for j, (at, n) in enumerate(lamps):
            yaw = math.degrees(math.atan2(-n[2], n[0]))
            nodes.append('[node name="Lamp_%s_%d" parent="." instance=%s]\ntransform = %s\nroom = "%s"\n' % (room, j + 1, ref("PackedScene", "scenes/components/wall_lamp.tscn"), xf(at, yaw), room))
        # streaks down the walls, high up; a decal keeps to the walls (layer 1)
        done = 0
        for _ in range(200):
            if done >= spec["streaks"]:
                break
            f = fs[int(rng.integers(0, len(fs)))]
            w = 1.1 + rng.random() * 1.3
            if f.L < w + .4 or f.H < 2.4 or f.o[1] > .1:
                continue
            x, h = w / 2 + rng.random() * (f.L - w), 1.6 + rng.random() * min(2.2, f.H * .35)
            at = f.o + f.u * x + (0, f.H - h / 2 - .05, 0)
            yaw = math.degrees(math.atan2(f.n[0], f.n[2]))
            tex = "grime_streak_%d" % rng.integers(1, 3)
            nodes.append('[node name="Streak_%s_%d" type="Decal" parent="."]\ntransform = %s\nsize = Vector3(%.2f, 0.3, %.2f)\ntexture_albedo = %s\nmodulate = Color(0.85, 0.8, 0.75, %.2f)\nupper_fade = 0.1\nlower_fade = 0.1\ndistance_fade_enabled = true\ndistance_fade_begin = 24.0\ndistance_fade_length = 8.0\ncull_mask = 1\n' % (
                room, done + 1, xf(at, yaw, 90), w, h, ref("Texture2D", "assets/decals/%s.png" % tex), .55 + .3 * rng.random()))
            done += 1
    head = "[gd_scene format=3]\n\n" + "".join('[ext_resource type="%s" path="res://%s" id="%s"]\n' % (kind, p, i) for p, (kind, i) in res.items())
    text = head + '\n[node name="Dressing" type="Node3D"]\n\n' + "\n".join(nodes)
    with open(OUT, "w", encoding="utf-8", newline="") as h:
        h.write(text)
    for r, v in report.items():
        print("DRESS %-12s faces %3d  triangles %6d  lamps %d" % ((r,) + v))


main()
