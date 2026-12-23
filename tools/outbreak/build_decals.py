# SILENT OUTBREAK asset builder: blood on floors and walls. Run headless from the project folder:
#   blender -b --factory-startup -P tools/outbreak/build_decals.py -- <out_dir>
# Original first-party work: numpy only (Blender is used for its numpy and its PNG writer).
import bpy, sys, os
import numpy as np
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sculpt as S

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "assets/decals"
F = np.float32


def grid(n, m=None):
    m = m or n
    y, x = np.meshgrid(np.linspace(1, -1, m, dtype=F), np.linspace(-1, 1, n, dtype=F), indexing="ij")
    return x, y, np.stack([x, y, np.zeros_like(x)], -1)


def save(name, amount, p, seed, dry=0.0):
    """amount: 0 none, 0.5 the edge, 1 thick. Colour goes from a dried rim to nearly black."""
    a = S.ss(0.44, 0.56, amount)
    n = S.fbm(p, 9, 4, seed + 70)
    c = np.tile(np.asarray((0.30, 0.030, 0.020), F), a.shape + (1,))
    c = S.lerp(c, (0.155, 0.012, 0.010), S.ss(0.52, 0.80, amount + 0.10 * n))
    c = S.lerp(c, (0.23, 0.075, 0.045), dry * S.ss(-0.3, 0.6, n))
    a = a * (1 - 0.45 * dry * S.ss(0.0, 0.6, S.fbm(p, 24, 3, seed + 5))) * (0.80 + 0.20 * S.ss(0.5, 0.75, amount))
    img = np.concatenate([np.clip(c, 0, 1), np.clip(a, 0, 1)[..., None]], -1)[::-1]
    im = bpy.data.images.new(name, img.shape[1], img.shape[0], alpha=True)
    im.colorspace_settings.name = 'Non-Color'
    im.alpha_mode = 'CHANNEL_PACKED'
    im.pixels.foreach_set(img.astype(F).ravel())
    im.filepath_raw = os.path.abspath(os.path.join(OUT, name + ".png"))
    im.file_format = 'PNG'
    im.save()
    e = np.concatenate([a[0], a[-1], a[:, 0], a[:, -1]]).max()
    print(name, img.shape, "covered %.2f" % a.mean(), "edge alpha %.2f" % e, flush=True)
    assert e < 0.02, "the decal is cut off at its border"


def drops(x, y, rng, n, spread, size, stretch=0.0):
    out = np.zeros_like(x)
    for _ in range(n):
        a, r = rng.uniform(0, 2 * np.pi), spread[0] + (spread[1] - spread[0]) * rng.random() ** 0.8
        cx, cy, s = r * np.cos(a), r * np.sin(a), size[0] + (size[1] - size[0]) * rng.random() ** 2.5
        u, v = (x - cx) * np.cos(a) + (y - cy) * np.sin(a), -(x - cx) * np.sin(a) + (y - cy) * np.cos(a)
        out = np.maximum(out, 1 - 0.5 * np.sqrt((u / (1 + stretch * rng.random())) ** 2 + v ** 2) / s)
    return out


def splat(name, seed, n=512):
    rng = np.random.default_rng(seed)
    x, y, p = grid(n)
    q = p + 0.05 * S._warp(p + seed, 5)
    a, r = np.arctan2(q[..., 1], q[..., 0]), np.hypot(q[..., 0], q[..., 1])
    ray = np.zeros_like(x)
    for _ in range(26):
        t, w, l = rng.uniform(-np.pi, np.pi), rng.uniform(0.02, 0.07), rng.uniform(0.25, 0.80) * rng.uniform(0.6, 1)
        d = np.abs((a - t + np.pi) % (2 * np.pi) - np.pi)
        ray = np.maximum(ray, l * np.exp(-(d / w) ** 2))
    body = 0.24 + 0.05 * S.fbm(p, 4, 3, seed) + ray * 0.75
    m = np.clip(0.5 + (body - r) * 3.2, 0, 1)
    m = np.maximum(m, drops(x, y, rng, 120, (0.30, 0.90), (0.004, 0.032), 1.6))
    save(name, m * S.ss(0.98, 0.93, np.hypot(x, y)), p, seed)


def pool(name, seed, n=512):
    rng = np.random.default_rng(seed)
    x, y, p = grid(n)
    r = np.hypot(x * 0.96, y * 1.10)
    m = np.clip(0.5 + (0.70 + 0.17 * S.fbm(p, 2.3, 4, seed) - r) * 3.6, 0, 1)
    m = np.maximum(m, drops(x, y, rng, 16, (0.6, 0.88), (0.006, 0.024)))
    save(name, m * S.ss(0.98, 0.93, np.maximum(np.abs(x), np.abs(y))), p, seed)


def smear(name, seed, n=1024, m=384):
    """Something was dragged: streaks along x, thinning out."""
    x, y, p = grid(n, m)
    q = p * np.asarray((1, m / n, 1), F)
    w = y + 0.12 * S.vnoise(p, (1.3, 0.1, 1), seed)
    streak = S.fbm(np.stack([x, w, x * 0], -1), (1.6, 26, 1), 3, seed + 1)
    along = S.ss(-0.96, -0.80, x) * (1 - 0.75 * S.ss(-0.4, 0.92, x))
    wide = 1 - S.ss(0.42, 0.80, np.abs(w) + 0.08 * streak)
    a = np.clip(0.30 + 0.55 * along + 0.42 * streak, 0, 1) * wide * S.ss(0.95, 0.80, x) * S.ss(-0.98, -0.90, x)
    save(name, a, q * 2, seed, 0.6)


def hand(name, seed, n=512):
    """A palm and fingers that slid down."""
    x, y, p = grid(n)
    q = np.stack([x, y, x * 0], -1) + 0.012 * S._warp(p, 9)
    d = S.box(q, (0.0, 0.05, 0), (0.21, 0.20, 1), 0.12)
    for bx, by, tx, ty, r in ((-0.17, 0.25, -0.30, 0.62, 0.052), (-0.055, 0.27, -0.09, 0.76, 0.056), (0.065, 0.27, 0.10, 0.73, 0.054), (0.175, 0.22, 0.27, 0.58, 0.046), (-0.20, 0.0, -0.46, 0.21, 0.060)):
        d = np.minimum(d, S.cone(q, (bx, by, 0), (tx, ty, 0), r, r * 0.92))
    press = 0.5 - d * 5 + 0.22 * S.fbm(p, 11, 4, seed) - 0.16 * np.exp(-((y - 0.02) / 0.10) ** 2) * np.exp(-(x / 0.13) ** 2)
    slide = np.zeros_like(x)
    for cx, w, top, end in ((-0.10, 0.06, 0.0, -0.75), (0.02, 0.07, 0.0, -0.88), (0.13, 0.05, 0.0, -0.62), (-0.32, 0.035, 0.12, -0.35)):
        c = cx + 0.03 * S.vnoise(p, (0.1, 2.5, 1), seed + int(cx * 100))
        slide = np.maximum(slide, np.exp(-((x - c) / w) ** 2) * S.ss(top, top - 0.1, y) * S.ss(end, end + 0.5, y))
    streak = S.fbm(p, (30, 2.2, 1), 3, seed + 9)
    m = np.maximum(np.clip(press, 0, 0.78), slide * (0.62 + 0.35 * streak))
    save(name, np.clip(m, 0, 1) * S.ss(0.97, 0.90, np.maximum(np.abs(x), np.abs(y))), p, seed, 0.35)


def spray(name, seed, n=512):
    """Thrown against a wall, then running down."""
    rng = np.random.default_rng(seed)
    x, y, p = grid(n)
    m = drops(x, y - 0.25, rng, 170, (0.02, 0.62), (0.005, 0.045), 1.2)
    for _ in range(15):
        cx, top, l, w = rng.normal(0, 0.24), rng.uniform(0.0, 0.5), rng.uniform(0.2, 1.0), rng.uniform(0.010, 0.022)
        end = max(top - l, -0.90)
        c = cx + 0.015 * S.vnoise(p, (0.1, 4, 1), seed + 1)
        d = np.sqrt((x - c) ** 2 + np.maximum(0, np.maximum(y - top, end - y)) ** 2)
        m = np.maximum(m, np.clip(1 - 0.5 * d / (w * (1 + 0.5 * np.exp(-((y - end) / 0.03) ** 2))), 0, 1))
    save(name, m * S.ss(0.98, 0.93, np.maximum(np.abs(x), np.abs(y))), p, seed)


os.makedirs(OUT, exist_ok=True)
splat("blood_splat_1", 3), splat("blood_splat_2", 11), splat("blood_splat_3", 29)
pool("blood_pool_1", 5), pool("blood_pool_2", 23)
smear("blood_smear_1", 7), hand("blood_hand_1", 13), spray("blood_spray_1", 17), spray("blood_spray_2", 41)
