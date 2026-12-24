"""One boot pressed into snow, left and right, with and without a dragged toe, and the snow a boot leaves on a floor.
Blender -b --factory-startup -P tools/surface/build_footprints.py      (writes assets/decals/boot_*.png)
The picture is 0.30 x 0.60 m and the toe points up. scripts/fx/footprints.gd lays them where someone steps."""
import os
import bpy
import numpy as np

D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "decals", "")
W, H = 256, 512
Y, X = np.meshgrid((np.arange(H) + .5) / H * .60 - .30, (np.arange(W) + .5) / W * .30 - .15, indexing="ij")   # metres, +y down
sm = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))


def noise(cell, seed):
    """Smooth noise about 0, one lump per `cell` metres."""
    r = np.random.default_rng(seed)
    f = np.hypot(np.fft.fftfreq(H, .6 / H)[:, None], np.fft.rfftfreq(W, .3 / W)[None])
    h = np.fft.irfft2(np.exp(-(f * cell) ** 2) * np.exp(2j * np.pi * r.random(f.shape)), (H, W))
    return (h - h.mean()) / h.std()


def save(name, rgb, alpha=None):
    im = bpy.data.images.new("t", W, H, alpha=alpha is not None)
    im.alpha_mode = "CHANNEL_PACKED"
    im.colorspace_settings.name = "Non-Color"
    a = np.ones((H, W, 1)) if alpha is None else alpha[..., None]
    im.pixels.foreach_set(np.clip(np.concatenate([rgb, a], -1), 0, 1)[::-1].astype(np.float32).ravel())
    im.filepath_raw = D + name + ".png"
    im.file_format = "PNG"
    im.save()


def outline(x, y):
    """Distance to the edge of a left sole in metres, negative inside."""
    t = np.clip((y + .150) / .300, 0, 1)                                       # 0 toe, 1 heel
    half = np.interp(t, [0, .06, .15, .3, .45, .6, .75, .9, .97, 1], [.012, .032, .046, .052, .046, .037, .037, .038, .028, .010])
    mid = np.interp(t, [0, .3, .6, 1], [.010, .002, -.003, 0])                  # the toe turns in
    return np.maximum(np.abs(x - mid) - half, np.abs(y) - .150)


def tread(x, y):
    """1 where a lug pressed deepest."""
    bars = sm(-.2, .35, np.sin((y + np.abs(x) * .7) * 2 * np.pi / .026))
    arch = sm(.028, .040, y) * sm(.078, .066, y)
    return bars * sm(.0035, .006, np.abs(x)) * (1 - arch)


def boot(name, side, drag, seed):
    fine, lump, crumb = noise(.006, seed), noise(.03, seed + 1), noise(.012, seed + 2)
    x, y = X * side + .003 * lump * .5, Y + .02
    e = outline(x, y) + .0016 * lump + .0008 * fine
    inside = sm(.004, -.006, e)
    deep = inside * (.62 + .38 * tread(x, y)) + inside * sm(-.11, -.15, y) * .15
    if drag:                                                                   # the foot is not lifted: a furrow behind the heel
        furrow = sm(.034, .012, np.abs(x + .004 * lump)) * sm(.10, .14, Y) * sm(.30, .17, Y)
        deep = np.maximum(deep, furrow * (.55 + .1 * crumb))
    edge = np.maximum(0, 1 - np.abs(e - .010) / .012) ** 1.3 * (1 - inside)     # snow pushed up around it
    bank = edge * np.clip(.7 + .45 * crumb, 0, 1.3) + sm(1.7, 2.5, crumb) * sm(.05, .015, e) * (1 - inside) * .7
    h = -deep * .022 + bank * .008 + .0007 * fine * np.clip(deep + bank, 0, 1)   # metres
    g = .6 / H
    dx, dy = np.gradient(h, g, axis=1), np.gradient(h, g, axis=0)
    n = np.stack([-dx, dy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    d, b = np.clip(deep, 0, 1)[..., None], np.clip(bank, 0, 1)[..., None]
    rgb = np.array([.50, .59, .71]) * (1 - d) + np.array([.27, .36, .50]) * d
    rgb = rgb * (1 - b) + np.array([.66, .74, .84]) * b
    fade = sm(.149, .125, np.abs(X)) * sm(.299, .27, np.abs(Y))
    save(name, rgb, np.clip(np.maximum(deep * 1.05, bank * .8), 0, .96) * fade)
    save(name + "_normal", n * .5 + .5)


def tracked(name, side, seed):
    """Snow falling out of the sole on a dry floor."""
    fine, lump = noise(.005, seed), noise(.022, seed + 1)
    x, y = X * side, Y + .02
    inside = sm(.002, -.004, outline(x, y) + .002 * lump)
    a = inside * (1 - tread(x, y)) * sm(-.5, .9, lump + .5 * fine) + inside * sm(1.3, 2.2, fine) * .6
    save(name, np.stack([.72 + .05 * fine, .78 + .05 * fine, .85 + .04 * fine], -1), np.clip(a, 0, .9))


for s, i in ((1, "l"), (-1, "r")):
    boot("boot_%s" % i, s, False, 10 + s)
    boot("boot_drag_%s" % i, s, True, 20 + s)
    tracked("boot_snow_%s" % i, s, 30 + s)
