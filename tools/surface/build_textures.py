# Snow, rock, frost and tracks for the surface station. Original first-party work,
# deterministic; every tiling texture repeats without a seam.
#
#   blender -b --factory-startup -P tools/surface/build_textures.py
import bpy, os
import numpy as np

T, D = "assets/textures/", "assets/decals/"


def spectral(n, beta, lo=1, hi=None, stretch=(1, 1), seed=0):
    """Tiling noise with a power spectrum f^-beta between lo and hi waves; mean 0, deviation 1."""
    r = np.random.default_rng(seed)
    fy, fx = np.meshgrid(np.fft.fftfreq(n) * n, np.fft.rfftfreq(n) * n, indexing="ij")
    f = np.hypot(fx * stretch[0], fy * stretch[1])
    a = np.where((f >= lo) & (f <= (hi or n / 2)), np.maximum(f, 1e-6) ** -beta, 0)
    h = np.fft.irfft2(a * np.exp(2j * np.pi * r.random(f.shape)), (n, n))
    return (h - h.mean()) / h.std()


sm = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
unit = lambda h: (h - h.min()) / (h.max() - h.min())


def normal(h, k, wrap=True):
    d = (lambda ax: (np.roll(h, -1, ax) - np.roll(h, 1, ax)) / 2) if wrap else (lambda ax: np.gradient(h, axis=ax))
    v = np.stack([-d(1) * k, d(0) * k, np.ones_like(h)], -1)      # +y up in the picture (OpenGL, as Godot reads it)
    return v / np.linalg.norm(v, axis=-1, keepdims=True) * .5 + .5


def save(path, rgb, alpha=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    h, w = rgb.shape[:2]
    if rgb.ndim == 2:
        rgb = np.repeat(rgb[..., None], 3, -1)
    a = np.ones((h, w, 1)) if alpha is None else alpha[..., None]
    im = bpy.data.images.new("t", w, h, alpha=alpha is not None)
    im.alpha_mode = "CHANNEL_PACKED"
    im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(np.clip(np.concatenate([rgb, a], -1), 0, 1)[::-1].astype(np.float32).ravel())
    im.filepath_raw, im.file_format = os.path.abspath(path), "PNG"      # a bare path would be taken from the drive root
    im.save()
    print("%-44s %d x %d" % (path, w, h))


# ------------------------------------------------------------------ wind-packed snow (the wind along x)
n = 1024
w = spectral(n, 1.5, 2, 60, (2.6, 1), 1)
warp = (spectral(n, 2.2, 1, 12, seed=2) * 14).astype(int)
yy, xx = np.meshgrid(np.arange(n), np.arange(n), indexing="ij")
w = w[(yy + warp) % n, xx]
h = np.tanh(w * .9) * .7 + .5 * np.maximum(0, w - .4)                      # flat-topped ridges with a lip
h += .10 * spectral(n, 1.3, 20, 200, (1.6, 1), 3) + .025 * spectral(n, .3, 150, 512, seed=4)
save(T + "snow_wind/normal.png", normal(h, 2.6))
glint = np.random.default_rng(5).random((n, n))
save(T + "snow_wind/detail.png", np.stack([unit(h), glint, unit(spectral(n, 1.7, 1, 90, seed=6))], -1))

# ------------------------------------------------------------------ rock face, frost in its cracks
h = np.zeros((n, n))
for i, (lo, hi, a) in enumerate(((2, 6, 1), (6, 16, .62), (16, 45, .4), (45, 130, .24), (130, 400, .1))):
    h += a * (1 - np.abs(spectral(n, .6, lo, hi, (1, 1.7), 20 + i))) * (1 + .4 * spectral(n, 1.5, 1, 8, seed=30 + i))
h += .3 * np.sin((yy / n * 14 + spectral(n, 2, 1, 10, seed=40) * .5) * 2 * np.pi)      # its beds
u = unit(h)
save(T + "rock_frost/normal.png", normal(h, 4.5))
c = np.stack([.30 + .30 * u, .32 + .30 * u, .36 + .31 * u], -1) * (.8 + .4 * unit(spectral(n, 1.6, 1, 60, seed=41)))[..., None]
f = sm(.36, .22, u) * sm(-.2, 1, spectral(n, 1.4, 2, 40, seed=42))
save(T + "rock_frost/albedo.png", c * (1 - f[..., None]) + np.array([.82, .88, .94]) * f[..., None])

# ------------------------------------------------------------------ decals
m = 512
Y, X = np.meshgrid(np.linspace(-1, 1, m), np.linspace(-1, 1, m), indexing="ij")
R = np.hypot(X, Y)
fine, broad = spectral(m, .8, 12, 220, seed=50), spectral(m, 1.8, 1, 14, seed=51)
needles = sm(.55, 1, 1 - np.abs(spectral(m, .5, 40, 240, (1, 2.4), 52))) + sm(.6, 1, 1 - np.abs(spectral(m, .5, 40, 240, (2.4, 1), 53)))
a = sm(1, .05, R + .16 * broad) ** 1.6 * np.clip(.30 + .30 * needles + .05 * fine + .08 * broad, 0, 1)       # a haze, and crystals in it
save(D + "frost_1.png", np.stack([.74 + .1 * unit(fine), .84 + .08 * unit(fine), .9 + .06 * unit(fine)], -1), np.clip(a, 0, .9))
a = sm(.95, .1, np.hypot(X * (1.05 - .25 * Y), (Y + 1) * .62) + .16 * broad + .05 * fine)      # blown in under a door (the door at the top)
save(D + "snow_spill_1.png", np.stack([.80 + .05 * unit(fine), .86 + .05 * unit(fine), .93 + .04 * unit(fine)], -1), a)


def pressed(name, depth, sink):
    """Something pressed into the snow: a normal map, and the shade at the bottom."""
    k = depth * np.clip(1 + .12 * fine, .7, 1.3)
    rim = sm(0, .3, k) * sm(.9, .4, k)
    save(D + name + ".png", np.stack([.33 + .1 * rim, .43 + .1 * rim, .56 + .1 * rim], -1), np.clip(k * sink, 0, 1))
    save(D + name + "_normal.png", normal(-k * 6 + rim * 1.2, 1.0, False))


tr = np.zeros((m, m))
for x0 in (-.56, .56):                                                    # both tracks of the snowcat, running up the picture
    band = sm(.32, .29, np.abs(X - x0))
    tr = np.maximum(tr, band * (.35 + .65 * sm(-.15, .35, np.sin(Y * np.pi * 14))))
pressed("cat_tracks_1", tr * (.75 + .25 * unit(broad)), .62)
st = np.zeros((m, m))
r = np.random.default_rng(9)
for i in range(6):                                                        # a man's stride, up the picture
    cx, cy = (-.2 if i % 2 else .2) + r.uniform(-.05, .05), -.83 + i * .33 + r.uniform(-.03, .03)
    a0 = r.uniform(-.2, .2)
    u, v = (X - cx) * np.cos(a0) + (Y - cy) * np.sin(a0), -(X - cx) * np.sin(a0) + (Y - cy) * np.cos(a0)
    sole = sm(1.08, .86, np.hypot(u / .085, (v + .045) / .1)) + sm(1.08, .86, np.hypot(u / .068, (v - .085) / .062))
    drag = .4 * sm(1, .3, np.hypot(u / .07, (v + .19) / .09))
    st = np.maximum(st, np.clip(sole, 0, 1) * (.8 + .2 * np.sin(v * 150)) + drag * (1 - np.clip(sole, 0, 1)))
pressed("footprints_snow_1", st, .7)
