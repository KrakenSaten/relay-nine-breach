# The dirt of Substation 9-B, as textures that repeat: original first-party work, deterministic.
#
#   blender -b --factory-startup -P tools/substation/build_textures.py
#
#   grime_macro   patches of damp and dust over 9 m, the detail layer of the walls, floors and
#                 ceilings: breaks up the repeat of their own textures
#   edge_grime    dirt along an edge, dense at the top row, gone at the bottom one
#   paint_worn    floor paint with what boots and wheels have left of it
import os, struct, zlib
import numpy as np


def noise(h, w, cells_y, cells_x, seed):
    """Smooth noise that repeats both ways."""
    g = np.random.default_rng(seed).random((cells_y, cells_x))
    y, x = np.arange(h) * cells_y / h, np.arange(w) * cells_x / w
    yi, xi = y.astype(int), x.astype(int)
    v, u = y - yi, x - xi
    v, u = (v * v * (3 - 2 * v))[:, None], (u * u * (3 - 2 * u))[None]
    p = lambda a, b: g[np.ix_((yi + a) % cells_y, (xi + b) % cells_x)]
    return (p(0, 0) * (1 - u) + p(0, 1) * u) * (1 - v) + (p(1, 0) * (1 - u) + p(1, 1) * u) * v


def fbm(h, w, cy, cx, seed, octaves=5):
    t, a, s = 0, .5, 0
    for i in range(octaves):
        t = t + noise(h, w, cy * 2 ** i, cx * 2 ** i, seed + i) * a
        s += a
        a *= .55
    return t / s


step = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))


def save(name, rgb, alpha):
    img = np.clip(np.dstack([rgb, alpha]) * 255 + .5, 0, 255).astype(np.uint8)
    h, w = img.shape[:2]
    raw = b"".join(b"\0" + img[y].tobytes() for y in range(h))
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    os.makedirs("assets/textures/" + name, exist_ok=True)
    with open("assets/textures/%s/albedo.png" % name, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


tint = lambda a, b, t: np.array(a)[None, None] * (1 - t[..., None]) + np.array(b)[None, None] * t[..., None]

n = 1024
big, mid, fine = fbm(n, n, 3, 3, 1), fbm(n, n, 7, 7, 20), fbm(n, n, 40, 40, 40, 3)
a = step(.46, .74, big * .65 + mid * .35) * (.55 + .45 * fine) * .80
a = np.maximum(a, step(.60, .70, mid) * step(.45, .60, fine) * .45)
save("grime_macro", tint((.36, .33, .29), (.22, .20, .17), mid), a)

h, w = 256, 1024
v = 1 - np.arange(h)[:, None] / (h - 1)                      # 1 at the edge
reach = .35 + .65 * fbm(h, w, 1, 9, 60, 4)[:1]               # how far it climbs, along the edge
body = np.clip(1 - (1 - v) / reach, 0, 1) ** 1.6
drips = step(.50, .75, noise(1, w, 1, 90, 71)) * np.clip(1 - (1 - v) / (.3 + .7 * noise(1, w, 1, 60, 72)), 0, 1) * .5
a = np.clip(body * (.55 + .6 * fbm(h, w, 6, 24, 80)) + drips * (.5 + .5 * fbm(h, w, 3, 60, 90)), 0, 1)
a[-6:] *= np.linspace(1, 0, 6)[:, None]
save("edge_grime", tint((.060, .052, .043), (.115, .095, .072), fbm(h, w, 4, 16, 95)), a * .88)

n = 512
wear = fbm(n, n, 5, 5, 110) * .6 + fbm(n, n, 34, 34, 120, 3) * .4
a = step(.40, .52, wear) * (.75 + .25 * fbm(n, n, 60, 60, 130, 2))
save("paint_worn", tint((.80, .60, .12), (.52, .40, .12), fbm(n, n, 9, 9, 140)), a * .92)
