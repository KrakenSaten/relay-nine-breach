"""SILENT OUTBREAK: the infected as distance fields, sampled with numpy.

Everything here is original first-party work made from code; there is no scan, no
imported mesh and no external texture behind it. build_infected.py turns the fields
into meshes, bakes them and exports the result.

Coordinates are Blender's: X right, Y forward, Z up, metres. The body stands with the
arms ARM_OUT away from its sides (the bind pose), so that arms and torso are apart.
"""
import numpy as np
from concurrent.futures import ThreadPoolExecutor

ARM_OUT = np.radians(40.0)
F = np.float32
WORKERS = 6


# ---------------------------------------------------------------- noise
def _hash(ix, iy, iz, seed):
    h = (ix.astype(np.uint32) * np.uint32(374761393) + iy.astype(np.uint32) * np.uint32(668265263)
         + iz.astype(np.uint32) * np.uint32(2147483647) + np.uint32(seed * 1274126177 & 0xffffffff))
    h = (h ^ (h >> np.uint32(13))) * np.uint32(1274126177)
    h = (h ^ (h >> np.uint32(16))) * np.uint32(2246822519)
    return ((h ^ (h >> np.uint32(13))) & np.uint32(0xffffff)).astype(F) / F(0xffffff)


def vnoise(p, scale=1.0, seed=0):
    """Smooth value noise, about -1..1. `scale`: cells per metre, one number or three."""
    q = p * np.asarray(scale, F) + F(1000.0)
    i = np.floor(q)
    f = q - i
    f = f * f * f * (f * (f * 6 - 15) + 10)
    i = i.astype(np.int32)
    out = 0
    for dx in (0, 1):
        wx = f[..., 0] if dx else 1 - f[..., 0]
        for dy in (0, 1):
            wy = f[..., 1] if dy else 1 - f[..., 1]
            for dz in (0, 1):
                wz = f[..., 2] if dz else 1 - f[..., 2]
                out = out + wx * wy * wz * _hash(i[..., 0] + dx, i[..., 1] + dy, i[..., 2] + dz, seed)
    return out * 2 - 1


def fbm(p, scale, octaves=4, seed=0, gain=0.5):
    out, a, tot = 0, 1.0, 0.0
    s = np.asarray(scale, F)
    for k in range(octaves):
        out = out + a * vnoise(p, s * (2.03 ** k), seed + 17 * k)
        tot += a
        a *= gain
    return out / tot


def ridged(p, scale, octaves=3, seed=0):
    """Thin raised lines: folds and veins. 0..1."""
    out, a, tot = 0, 1.0, 0.0
    s = np.asarray(scale, F)
    for k in range(octaves):
        out = out + a * (1 - np.abs(vnoise(p, s * (2.1 ** k), seed + 31 * k))) ** 3
        tot += a
        a *= 0.45
    return out / tot


# ---------------------------------------------------------------- fields
def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def gauss(x, m, s):
    return np.exp(-((x - m) / s) ** 2)


def mirror(p):
    q = p.copy()
    q[..., 0] = np.abs(q[..., 0])
    return q


def ell(p, c, r):
    q = p - np.asarray(c, F)
    r = np.asarray(r, F)
    k0 = np.linalg.norm(q / r, axis=-1)
    k1 = np.linalg.norm(q / (r * r), axis=-1)
    return np.where(k1 > 1e-6, k0 * (k0 - 1) / np.maximum(k1, 1e-6), -r.min())


def cone(p, a, b, ra, rb):
    """A capsule whose radius goes from ra to rb."""
    a, b = np.asarray(a, F), np.asarray(b, F)
    ab = b - a
    t = np.clip(((p - a) @ ab) / (ab @ ab), 0, 1)
    return np.linalg.norm(p - (a + t[..., None] * ab), axis=-1) - (ra + (rb - ra) * t)


def chain(p, pts, k=0.01):
    """Cones through (x, y, z, r) points."""
    d = None
    for u, v in zip(pts, pts[1:]):
        e = cone(p, u[:3], v[:3], u[3], v[3])
        d = e if d is None else smin(d, e, k)
    return d


def box(p, c, h, r=0.0):
    q = np.abs(p - np.asarray(c, F)) - (np.asarray(h, F) - r)
    return np.linalg.norm(np.maximum(q, 0), axis=-1) + np.minimum(q.max(-1), 0) - r


def smin(a, b, k):
    h = np.maximum(k - np.abs(a - b), 0) / k
    return np.minimum(a, b) - h * h * k * 0.25


def smax(a, b, k):
    return -smin(-a, -b, k)


def lerp(a, b, t):
    return a + (np.asarray(b, F) - a) * t[..., None]


# ---------------------------------------------------------------- frames
SHOULDER = (0.176, -0.006, 1.392)


def arm_space(p, s):
    """Bind-pose points -> the space where the arm hangs straight down."""
    c, n = np.cos(ARM_OUT), np.sin(ARM_OUT)
    q = p - np.asarray((s * SHOULDER[0], SHOULDER[1], SHOULDER[2]), F)
    x = q[..., 0] * c + s * q[..., 2] * n
    z = -s * q[..., 0] * n + q[..., 2] * c
    return np.stack([x * s, q[..., 1], z], -1)      # +x is away from the body on both sides


def arm_point(v, s):
    """The way back, for one point."""
    c, n = np.cos(ARM_OUT), np.sin(ARM_OUT)
    x, y, z = v[0] * s, v[1], v[2]
    return (s * SHOULDER[0] + x * c - s * z * n, SHOULDER[1] + y, SHOULDER[2] + s * x * n + z * c)


# ---------------------------------------------------------------- head
HC = np.asarray((0.0, 0.016, 1.628), F)      # centre of the skull
EYE = (0.0315, 0.0665, 0.004)
MOUTH_Z = -0.0635


def head_field(p, kind):
    """kind 0: gaunt and whole. kind 1: broader, the left cheek torn open."""
    q = p - HC
    m = mirror(q)
    x, y, z = q[..., 0], q[..., 1], q[..., 2]
    ax = m[..., 0]
    wide = 1.0 if kind == 0 else 1.07
    d = ell(q, (0, -0.014, 0.032), (0.0745 * wide, 0.096, 0.083))
    d = smin(d, ell(q, (0, 0.028, -0.012), (0.056 * wide, 0.063, 0.075)), 0.03)
    d = smin(d, ell(q, (0, 0.048, 0.043), (0.052, 0.040, 0.034)), 0.025)                       # forehead
    d = smin(d, cone(m, (0.0475 * wide, 0.004, -0.056), (0.017 * wide, 0.076, -0.100), 0.0125, 0.0125), 0.034)      # jaw
    d = smin(d, ell(q, (0, 0.083, -0.099), (0.020 * wide, 0.0135, 0.0135)), 0.016)            # chin
    d = smin(d, cone(m, (0.047 * wide, 0.062, -0.021), (0.066 * wide, 0.012, -0.012), 0.0115, 0.008), 0.017)        # cheekbone
    d = smin(d, ell(q, (0, 0.071, -0.052), (0.030, 0.0275, 0.027)), 0.022)                     # upper jaw
    d = smin(d, cone(m, (0.013, 0.090, 0.0225), (0.047, 0.071, 0.024), 0.0085, 0.0085), 0.013)   # brow
    # Hollows: temples, below the cheekbones, the sockets
    d = smax(d, -ell(m, (0.080 * wide, 0.052, 0.024), (0.018, 0.026, 0.024)), 0.022)
    d = smax(d, -ell(m, (0.0725 * wide, 0.048, -0.054), (0.0225, 0.030, 0.021)), 0.030)
    d = smax(d, -ell(m, (0.032, 0.0945, 0.0035), (0.0180, 0.0185, 0.0125)), 0.012)
    # Eyelids: a shell over the ball with an opening in it
    e = np.asarray(EYE, F)
    lid = np.linalg.norm(m - e, axis=-1) - 0.0150
    w = m - e
    slit = np.sqrt((w[..., 0] / 0.0128) ** 2 + ((w[..., 2] - 0.0006 + 0.10 * (w[..., 0] - 0.002)) / 0.0062) ** 2) - 1
    lid = smax(lid, -np.where(w[..., 1] > 0, slit * 0.0062, 1.0), 0.0022)
    lid = smax(lid, -(np.linalg.norm(w, axis=-1) - 0.0126), 0.001)
    d = smax(d, -(np.linalg.norm(w, axis=-1) - 0.0128), 0.001)
    d = smin(d, lid, 0.0045)
    d = smin(d, cone(m, (0.018, 0.0815, -0.0125), (0.044, 0.0755, -0.0135), 0.0030, 0.0025), 0.010)      # bag under the eye
    # Nose
    n = chain(q, [(0, 0.0865, 0.017, 0.0070), (0, 0.0965, -0.004, 0.0068), (0, 0.1055, -0.0235, 0.0082)], 0.008)
    n = smin(n, np.linalg.norm(m - np.asarray((0.0105, 0.0955, -0.0268), F), axis=-1) - 0.0066, 0.008)
    n = smax(n, -ell(m, (0.0062, 0.0985, -0.0345), (0.0036, 0.0062, 0.0062)), 0.003)
    d = smin(d, n, 0.0115)
    # The fold from nose to mouth
    d = d + 0.0024 * np.exp(-(cone(m, (0.0165, 0.094, -0.030), (0.0325, 0.077, -0.066), 0, 0) / 0.0036) ** 2) * (y > 0.03)
    # Mouth: lips drawn back from the teeth
    mz = MOUTH_Z - 0.010 * (ax / 0.03) ** 2
    lipu = chain(m, [(0, 0.0965, -0.0528, 0.0038), (0.013, 0.0932, -0.0528, 0.0036), (0.0275, 0.0795, -0.0635, 0.0024)], 0.004)
    lipl = chain(m, [(0, 0.0935, -0.0772, 0.0044), (0.013, 0.0905, -0.0762, 0.0040), (0.0275, 0.0795, -0.0665, 0.0024)], 0.004)
    d = smin(d, np.minimum(lipu, lipl), 0.0075)
    gap = np.sqrt((x / 0.0262) ** 2 + ((z - (MOUTH_Z - 0.001)) / 0.0098) ** 2) - 1
    hole = np.maximum(gap * 0.0098, 0.050 - y)
    d = smax(d, -hole, 0.0025)
    d = smax(d, -ell(q, (0, 0.056, -0.065), (0.0285, 0.0330, 0.0185)), 0.003)
    # Ears
    r = m - np.asarray((0.0715 * wide, -0.008, -0.006), F)
    er = np.stack([r[..., 0] - 0.30 * -r[..., 1] - 0.002, r[..., 1] * 0.97 + 0.2 * r[..., 2], r[..., 2]], -1)
    ear = ell(er, (0.004, 0, 0), (0.0055, 0.0155, 0.0275))
    ear = smax(ear, -ell(er, (0.0095, 0.0015, 0.003), (0.0055, 0.0095, 0.0190)), 0.004)
    ear = smin(ear, ell(er, (0.0055, -0.001, -0.0015), (0.003, 0.0052, 0.0125)), 0.004)
    d = smin(d, ear, 0.011)
    # Neck: a column, the two cords, the larynx, and the start of the chest
    neck = chain(p, [(0, -0.018, 1.575, 0.0465), (0, -0.015, 1.50, 0.0485), (0, -0.014, 1.43, 0.066)], 0.03)
    pm = mirror(p)
    neck = smin(neck, cone(pm, (0.050, -0.012, 1.567), (0.016, 0.040, 1.437), 0.0095, 0.0085), 0.012)
    neck = smin(neck, ell(p, (0, 0.0365, 1.498), (0.0105, 0.0105, 0.0170)), 0.014)
    neck = smax(neck, -ell(p, (0, 0.063, 1.442), (0.012, 0.016, 0.014)), 0.014)
    chest = ell(p, (0, 0.004, 1.37), (0.150, 0.082, 0.082))
    neck = smin(neck, chest, 0.045)
    neck = smin(neck, cone(pm, (0.014, 0.050, 1.424), (0.085, 0.030, 1.424), 0.0065, 0.005), 0.018)       # collarbones
    d = smin(d, neck, 0.024)
    # Skin: forehead lines, sagging, veins, pores
    face = ss(0.02, 0.07, y)
    d = d + 0.0011 * face * gauss(z, 0.052, 0.016) * np.sin(z * 640 + 2.2 * np.sin(x * 60)) * 0.55
    d = d + 0.0004 * ss(0.03, 0.055, ax) * gauss(z, 0.0, 0.018) * np.sin((z + 0.35 * ax) * 900) * face
    d = d - 0.0010 * (ridged(p + 0.004 * _warp(p, 60), 34, 2, 5 + kind) - 0.42)
    d = d - 0.0013 * fbm(p, 70, 3, 9 + kind)
    d = d - 0.00035 * vnoise(p, 520, 4)
    # Wounds
    w0 = wound_field(p, kind)
    d = d + 0.0060 * ss(0.0, 1.0, w0) * (0.75 + 0.45 * vnoise(p, 240, 3)) - 0.0012 * gauss(w0, -0.12, 0.13)
    if kind == 1:                                    # through the cheek, into the mouth
        d = smax(d, -(ell(q, (-0.0365, 0.0665, -0.0615), (0.0215, 0.026, 0.0125)) + 0.0032 * fbm(p, 150, 2, 6)), 0.003)
    return d


def _warp(p, s):
    return np.stack([vnoise(p, s, 101), vnoise(p, s, 102), vnoise(p, s, 103)], -1)


def wound_field(p, kind):
    """Above 0 inside an open wound of the head."""
    q = p - HC
    n = 0.42 * fbm(p, 95, 3, 21 + kind)
    if kind == 0:
        a = 1 - np.linalg.norm((q - np.asarray((0.052, 0.045, 0.047), F)) / np.asarray((0.025, 0.04, 0.0135), F), axis=-1)
        b = 1 - np.linalg.norm((q - np.asarray((-0.043, 0.03, -0.142), F)) / np.asarray((0.022, 0.034, 0.021), F), axis=-1)
        return np.maximum(a, b) + n
    a = 1 - np.linalg.norm((q - np.asarray((-0.043, 0.062, -0.058), F)) / np.asarray((0.030, 0.037, 0.0235), F), axis=-1)
    b = 1 - np.linalg.norm((q - np.asarray((0.03, 0.06, 0.066), F)) / np.asarray((0.013, 0.05, 0.022), F), axis=-1)
    return np.maximum(a, b) + n


def teeth_field(p, lower):
    q = p - HC
    s = -1.0 if lower else 1.0
    y0 = 0.0555 if lower else 0.0575
    # Along the arch
    r = np.sqrt((q[..., 0] / 0.0245) ** 2 + ((q[..., 1] - y0) / 0.0290) ** 2)
    ang = np.arctan2(q[..., 0] / 0.0245, (q[..., 1] - y0) / 0.0290)
    zc = MOUTH_Z + s * (0.0052 if not lower else 0.0066)
    k = np.floor(ang / 0.235 + 0.5)
    u = ang - k * 0.235
    lost = np.where(lower, np.isin(k, (3, -4)), np.isin(k, (-2, 5)))
    crook = 0.0010 * np.sin(k * 12.9 + s * 3)
    half = 0.0047
    t = np.stack([u * 0.0262, (r - 1) * 0.0265 + crook, q[..., 2] - zc - crook], -1)
    tooth = box(t, (0, 0, 0), (0.00285, 0.0021, half), 0.0013)
    tooth = np.where(lost | (np.abs(ang) > 1.45), 0.01, tooth)
    gum = np.maximum(box(np.stack([np.zeros_like(u), (r - 1) * 0.0265, q[..., 2] - zc - s * 0.0074], -1), (0, 0, 0), (0.01, 0.0040, 0.0046), 0.002), np.abs(ang) * 0.02 - 0.030)
    return np.minimum(tooth, gum), gum - tooth


def tongue_field(p):
    q = p - HC
    return ell(q, (0.002, 0.052, -0.0785), (0.0165, 0.030, 0.0068)) - 0.0006 * fbm(p, 300, 2, 3)


def hair_field(p, kind):
    """A shell on the scalp, combed into clumps."""
    q = p - HC
    wide = 1.0 if kind == 0 else 1.07
    skin = smin(ell(q, (0, -0.014, 0.032), (0.0745 * wide, 0.096, 0.083)), ell(q, (0, 0.048, 0.043), (0.052, 0.040, 0.034)), 0.025)
    skin = smin(skin, ell(q, (0, 0.028, -0.012), (0.056 * wide, 0.063, 0.075)), 0.03)
    x, y, z = q[..., 0], q[..., 1], q[..., 2]
    ax = np.abs(x)
    # Strands run from the crown outward and down
    a = np.arctan2(x, y + 0.03)
    rr = np.sqrt(x * x + (y + 0.03) ** 2)
    w = np.stack([a * 0.075, rr * 0.25 + 0.2 * z, 0.1 * z], -1) + 0.0035 * _warp(p, 45)
    clump = fbm(w, (340, 26, 26), 3, 40 + kind)
    line = 0.070 + 0.010 * ss(0.012, 0.034, ax) - 0.55 * np.maximum(0, ax - 0.046) + 0.0110 * vnoise(w, (330, 20, 20), 6)        # the hairline
    front = ss(0.028, 0.045, y)
    side = ss(-0.030, -0.016, y) * (1 - front)
    low = line * front + (0.016 + 0.0075 * vnoise(w, (300, 20, 20), 8)) * side + (-0.062 + 0.008 * vnoise(p, 160, 8)) * (1 - front - side)
    thick = 0.0070 + 0.0056 * clump + 0.0030 * vnoise(p, 38, 12)
    bald = ss(0.10, 0.38, fbm(p, 26, 2, 71 + kind))                            # patches gone
    thick = thick * (1 - 1.2 * bald)
    thick = thick * ss(-0.001, 0.014, z - low) - 0.0025
    return smax(skin - thick, low - 0.012 - z, 0.004)


def skin_color(p, kind, part="head"):
    """Linear base colour, roughness, blood."""
    n = len(p)
    c = np.tile(np.asarray((0.36, 0.325, 0.255), F), (n, 1))
    c = lerp(c, (0.25, 0.255, 0.205), ss(-0.35, 0.45, fbm(p, 14, 4, 3)))             # grey-green pallor
    c = lerp(c, (0.215, 0.125, 0.135), 0.75 * ss(0.05, 0.55, fbm(p, 20, 4, 13 + kind)))     # lividity
    v = ridged(p + 0.006 * _warp(p, 45), 27, 2, 7 + kind)
    c = lerp(c, (0.10, 0.095, 0.125), 0.60 * ss(0.62, 0.86, v))                      # veins
    c = c * (1 + 0.17 * fbm(p, 130, 3, 15))[:, None]
    c = lerp(c, (0.16, 0.075, 0.055), 0.5 * ss(0.38, 0.66, vnoise(p, 210, 22)))          # blemishes
    rough = 0.56 + 0.12 * fbm(p, 90, 3, 8)
    blood = np.zeros(n, F)
    if part == "head":
        q = p - HC
        m = mirror(q)
        x, y, z = q.T
        ax = m[:, 0]
        e = np.linalg.norm((m - np.asarray((0.0315, 0.080, 0.002), F)) / np.asarray((0.024, 0.03, 0.0185), F), axis=-1)
        c = lerp(c, (0.070, 0.030, 0.034), 0.90 * ss(1.35, 0.55, e))                  # sunken eyes
        c = lerp(c, (0.17, 0.035, 0.028), ss(0.0172, 0.0138, np.linalg.norm(m - np.asarray(EYE, F), axis=-1)) * (y > 0.05))
        lip = np.minimum(chain(m, [(0, 0.0965, -0.0528, 0.002), (0.013, 0.0932, -0.0528, 0.002), (0.0275, 0.0795, -0.0635, 0.001)]),
                         chain(m, [(0, 0.0935, -0.0772, 0.002), (0.013, 0.0905, -0.0762, 0.002), (0.0275, 0.0795, -0.0665, 0.001)]))
        c = lerp(c, (0.085, 0.034, 0.038), 0.85 * ss(0.0062, 0.0018, lip))
        inside = ss(0.004, -0.002, ell(q, (0, 0.056, -0.065), (0.030, 0.0345, 0.0195)))
        c = lerp(c, (0.055, 0.010, 0.009), inside)
        c = lerp(c, (0.06, 0.03, 0.03), 0.8 * gauss(ax, 0.006, 0.004) * gauss(z, -0.0325, 0.0035) * (y > 0.09))
        # Out of the mouth, down the chin and the throat
        run = ss(0.030, 0.012, ax + 0.010 * vnoise(p, (150, 150, 18), 5)) * ss(-0.058, -0.074, z) * ss(0.02, 0.05, y)
        run = np.maximum(run, ss(0.020, 0.006, np.abs(x + 0.004) + 0.016 * vnoise(p, (130, 130, 12), 6)) * ss(-0.10, -0.12, z) * ss(-0.32, -0.16, z) * ss(0.0, 0.03, y + 0.0))
        smear = ss(0.03, 0.42, fbm(p, 42, 4, 33 + kind) + 0.75 * np.exp(-(np.linalg.norm(q - np.asarray((0.012, 0.088, -0.066), F), axis=-1) / 0.036) ** 2) - 0.32)
        blood = np.maximum(run, smear * ss(0.0, 0.045, y))
        w = wound_field(p, kind)
        c = lerp(c, (0.115, 0.045, 0.052), ss(-0.42, -0.08, w))
        blood = np.maximum(blood, 0.85 * ss(-0.14, 0.02, w) * (1 - ss(0.12, 0.4, w)))
        drip = ss(0.010, 0.003, np.abs(x - (0.050 if kind == 0 else 0.032) + 0.007 * vnoise(p, (20, 20, 45), 9))) * ss(0.05, 0.035, z) * ss(-0.075, 0.0, z) * ss(0.0, 0.03, y)
        blood = np.maximum(blood, drip)
        flesh = ss(0.10, 0.36, w)
        c = lerp(c, (0.23, 0.028, 0.022), flesh)
        c = lerp(c, (0.42, 0.33, 0.21), flesh * ss(0.30, 0.62, vnoise(p, 330, 2)) * 0.6)
        rough = rough + (0.26 - rough) * flesh
    return c, rough, blood


def add_blood(c, rough, blood, p):
    """Dried at the rim, darker and wet where it is thick."""
    b = np.clip(blood * (0.82 + 0.4 * fbm(p, 120, 3, 50)), 0, 1)
    k = ss(0.14, 0.46, b)
    c = lerp(c, (0.072, 0.0085, 0.0055), 0.94 * k)
    c = lerp(c, (0.030, 0.0028, 0.002), 0.85 * ss(0.55, 0.95, b))
    return c, rough + (0.62 - rough) * k + (0.24 - 0.62) * ss(0.5, 0.92, b), k


# ---------------------------------------------------------------- body
def _folds(p, seed, along=(9, 9, 34)):
    q = p + 0.018 * _warp(p, 11)
    return ridged(q, along, 2, seed) - 0.4


def torso_core(p, grow=0.0):
    q = p
    d = ell(q, (0, -0.006, 1.285), (0.170, 0.112, 0.160))
    d = smin(d, ell(q, (0, -0.012, 1.405), (0.150, 0.078, 0.050)), 0.07)
    d = smin(d, ell(q, (0, 0.006, 1.10), (0.138, 0.102, 0.130)), 0.08)
    d = smin(d, ell(q, (0, 0.000, 0.965), (0.156, 0.112, 0.090)), 0.08)
    return d - grow


def coverall_field(p):
    d = torso_core(p, 0.011)
    pm = mirror(p)
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    ax = pm[..., 0]
    d = smin(d, cone(pm, (0.055, -0.020, 1.452), (0.165, -0.010, 1.405), 0.034, 0.048), 0.05)       # yoke
    legs = chain(pm, [(0.084, 0.0, 0.925, 0.093), (0.090, 0.004, 0.72, 0.079), (0.096, 0.008, 0.50, 0.064), (0.098, -0.006, 0.33, 0.064), (0.100, -0.012, 0.135, 0.057)], 0.03)
    legs = smin(legs, ell(pm, (0.080, -0.055, 0.93), (0.080, 0.070, 0.085)), 0.05)                 # seat
    knee = gauss(z, 0.50, 0.10)
    ankle = gauss(z, 0.165, 0.07)
    crotch = gauss(z, 0.86, 0.075) * ss(0.16, 0.02, ax)
    tilt = np.stack([x, y, z + 0.75 * (ax - 0.09) + 0.45 * y], -1)            # folds run aslant, not round
    legs = legs - 0.0145 * _folds(tilt, 3, (9, 9, 19)) * (0.25 + 1.0 * knee + 1.2 * ankle + 0.9 * crotch)
    d = smin(d, legs, 0.035)
    # Waist: blouses over the belt
    belt = 1.043
    waist = gauss(z, belt + 0.055, 0.05)
    d = d - 0.009 * waist - 0.0145 * _folds(p, 11, (15, 15, 17)) * (0.35 + 1.2 * waist + 0.5 * gauss(z, belt - 0.05, 0.04) + 0.5 * gauss(ax, 0.16, 0.05) * ss(1.2, 1.34, z))
    for s in (-1, 1):
        a = arm_space(p, s)
        arm = chain(a, [(0.0, 0, 0.0, 0.066), (0.010, 0, -0.10, 0.061), (0.014, -0.002, -0.285, 0.053), (0.014, 0.004, -0.40, 0.050)], 0.03)
        el = gauss(a[..., 2], -0.285, 0.075)
        cuff = gauss(a[..., 2], -0.392, 0.028)
        arm = arm - 0.0125 * _folds(np.stack([a[..., 0], a[..., 1], a[..., 2] + 0.8 * a[..., 1]], -1), 23 + s, (12, 12, 21)) * (0.45 + 1.0 * el + 0.5 * gauss(a[..., 2], -0.05, 0.06))
        arm = arm - 0.0045 * cuff
        hem = -0.405 + 0.020 * vnoise(a, (48, 48, 6), 14 + s) + (0.075 * ss(0.2, 0.8, vnoise(a, (17, 17, 4), 15 + s)) if s < 0 else 0)
        arm = smax(arm, hem - a[..., 2], 0.004)
        d = smin(d, arm, 0.040)
    # Tailoring, as height on the surface
    front = ss(0.02, 0.06, y)
    fly = front * ss(0.021, 0.017, np.abs(x - 0.004)) * ss(0.90, 0.92, z)
    d = d - 0.0022 * fly
    d = d + 0.0016 * front * gauss(np.abs(x - 0.004), 0.0145, 0.0011) * ss(0.90, 0.92, z)
    pocket = front * ss(0.052, 0.049, np.abs(ax - 0.085)) * ss(0.062, 0.059, np.abs(z - 1.262))
    flap = front * ss(0.055, 0.052, np.abs(ax - 0.085)) * ss(0.021, 0.018, np.abs(z - 1.312))
    d = d - 0.0032 * pocket - 0.0026 * flap
    thigh = ss(0.075, 0.095, ax) * ss(0.052, 0.048, np.abs(y - 0.012)) * ss(0.088, 0.084, np.abs(z - 0.70))
    d = d - 0.0060 * thigh - 0.0030 * ss(0.075, 0.095, ax) * ss(0.055, 0.051, np.abs(y - 0.012)) * ss(0.026, 0.022, np.abs(z - 0.765))
    d = d + 0.0018 * gauss(y, -0.002, 0.0016) * ss(0.05, 0.08, ax) * ss(0.95, 0.90, z)             # side seam
    pad = front * ss(0.052, 0.046, np.abs(ax - 0.096)) * ss(0.092, 0.086, np.abs(z - 0.49)) * 0.0035
    d = d - pad
    # Belt
    b = np.maximum(np.abs(z - belt) - 0.019, torso_core(p, 0.0215))
    b = smax(b, -(torso_core(p, 0.004)), 0.004)
    d = np.minimum(d, b)
    # Collar, open at the throat
    ring = np.sqrt((x / 0.078) ** 2 + ((y + 0.012) / 0.074) ** 2) - 1
    top = 1.500 - 0.030 * ss(-0.02, 0.06, y) + 0.006 * vnoise(p, 25, 3)
    col = np.maximum(np.abs(ring * 0.075 - 0.10 * (z - 1.46)) - 0.0042, np.maximum(z - top, 1.425 - z))
    col = smax(col, -(np.abs(x) - 0.62 * np.maximum(0, z - 1.385)) + 0.0 - 1.0 * (y < 0.01), 0.004)
    # The opening for neck and chest
    vee = np.maximum(np.abs(x) - (0.012 + 0.62 * np.maximum(0, z - 1.375)), np.maximum(1.372 - z, -y + 0.005))
    hole = np.minimum(vee, ell(p, (0, -0.012, 1.485), (0.070, 0.066, 0.060)))
    d = smax(d, -hole, 0.006)
    d = smin(d, col, 0.006)
    # Cut off above the boots
    d = smax(d, 0.150 + 0.010 * vnoise(p, 40, 5) - z, 0.006)
    # Tears
    t = tear_field(p)
    d = d + 0.0085 * ss(0.0, 0.25, t) - 0.0020 * gauss(t, -0.05, 0.07)
    # Weave and small creases
    return d - 0.0016 * fbm(p, 60, 3, 29) - 0.00025 * vnoise(p, 420, 31)


TEARS = [((0.070, 0.09, 1.135), (0.052, 0.07, 0.026)), ((-0.105, 0.07, 0.60), (0.028, 0.06, 0.060)), ((0.10, 0.06, 0.475), (0.036, 0.05, 0.026)),
         ((-0.12, -0.09, 1.30), (0.030, 0.06, 0.070)), ((0.09, -0.06, 0.30), (0.030, 0.05, 0.040))]


def tear_field(p):
    d = -9.0
    for c, r in TEARS:
        d = np.maximum(d, 1 - np.linalg.norm((p - np.asarray(c, F)) / np.asarray(r, F), axis=-1))
    for s, c, r in ((1, (0.03, 0.04, -0.13), (0.05, 0.04, 0.05)), (-1, (0.045, -0.01, -0.21), (0.03, 0.03, 0.06))):
        d = np.maximum(d, 1 - np.linalg.norm((arm_space(p, s) - np.asarray(c, F)) / np.asarray(r, F), axis=-1))
    return d + 0.55 * fbm(p, (46, 46, 60), 3, 61)


def coverall_color(p):
    n = len(p)
    x, y, z = p.T
    ax = np.abs(x)
    c = np.tile(np.asarray((0.205, 0.205, 0.205), F), (n, 1))             # tinted in the game
    c = c * (0.98 + 0.30 * fbm(p, 9, 4, 2) + 0.12 * fbm(p, (240, 240, 60), 2, 7))[:, None]
    f = _folds(np.stack([x, y, z + 0.75 * (ax - 0.09) + 0.45 * y], -1), 3, (9, 9, 19))
    c = c * (1 + 0.5 * np.clip(f, -0.3, 0.4))[:, None]                               # worn along the folds
    seam = gauss(y, -0.002, 0.006) * ss(0.05, 0.08, ax) * ss(0.95, 0.90, z)
    c = c * (1 - 0.25 * seam)[:, None]
    dirt = np.clip(0.55 * ss(0.55, 0.12, z) + 0.8 * gauss(z, 0.48, 0.09) * ss(0.0, 0.05, y) + 0.75 * ss(-0.15, 0.45, fbm(p, 6, 4, 44)) + 0.25 * ss(0.05, -0.1, y) * ss(1.15, 0.95, z), 0, 1)
    dirt = dirt * (0.65 + 0.6 * fbm(p, 24, 3, 45))
    c = lerp(c, (0.105, 0.078, 0.050), np.clip(dirt, 0, 0.88))
    tint = 1 - 0.75 * np.clip(dirt, 0, 1)
    rough = 0.90 + 0.05 * fbm(p, 40, 2, 5)
    belt = ss(0.021, 0.019, np.abs(z - 1.043)) * ss(-0.004, -0.001, torso_core(p, 0.0215)) * ss(0.30, 0.2, ax)
    belt = belt * (torso_core(p, 0.015) > 0)
    buckle = belt * (np.abs(x) < 0.027) * (y > 0)
    c = lerp(c, (0.028, 0.024, 0.020), belt)
    c = lerp(c, (0.30, 0.29, 0.27), buckle)
    tint = tint * (1 - belt)
    rough = rough + (0.5 - rough) * belt
    metal = buckle * 0.9
    # Blood: down the front from the mouth, on the sleeves, by the tears
    t = tear_field(p)
    front = ss(-0.02, 0.05, y)
    spill = front * ss(0.18, 0.02, ax + 0.07 * fbm(p, (16, 16, 5), 3, 8)) * ss(0.98, 1.38, z + 0.10 * vnoise(p, (30, 30, 3), 9))
    drops = ss(0.66, 0.80, vnoise(p + 0.01 * _warp(p, 40), (95, 95, 70), 66)) * front * ss(0.6, 1.3, z) * 0.8
    blood = np.maximum(np.maximum(1.05 * spill * (0.62 + 0.75 * fbm(p, 17, 4, 12)), drops), 0.95 * ss(-0.75, -0.05, t))
    for s in (-1, 1):
        a = arm_space(p, s)
        near = np.linalg.norm(a[:, :2], axis=-1) < 0.1
        blood = np.maximum(blood, near * ss(-0.24, -0.41, a[:, 2]) * (0.55 + 0.9 * fbm(p, 22, 4, 13)))
    c, rough, k = add_blood(c, rough, blood, p)
    tint = tint * (1 - k)
    skin = ss(0.02, 0.14, t)
    sc, sr, _ = skin_color(p, 0, "body")
    sc = lerp(sc, (0.20, 0.026, 0.020), 0.85 * ss(0.12, 0.5, t + 0.25 * vnoise(p, 120, 4)))
    c = c * (1 - skin[:, None]) + sc * skin[:, None]
    rough = rough * (1 - skin) + 0.36 * skin
    return c, rough, metal * (1 - k), tint * (1 - skin)


# ---------------------------------------------------------------- arms and hands
def hand_joints():
    """Fingers bent like claws; the palm faces the body (-x)."""
    out = []
    for i, (y, L, curl, fan) in enumerate(((0.0335, 0.078, 0.62, 0.16), (0.0120, 0.086, 0.50, 0.05), (-0.0100, 0.079, 0.68, -0.06), (-0.0305, 0.062, 0.85, -0.20))):
        x, z = 0.016, -0.600
        a = 0.10
        pts = [(x, y, z, 0.0098)]
        for k, (f, r) in enumerate(((0.46, 0.0086), (0.31, 0.0078), (0.25, 0.0058))):
            a += curl * (0.55, 1.0, 0.75)[k]
            x -= np.sin(a) * L * f
            z -= np.cos(a) * L * f
            y += fan * L * f
            pts.append((x, y, z, r))
        out.append(pts)
    out.append([(0.010, 0.030, -0.535, 0.0135), (0.000, 0.058, -0.572, 0.0108), (-0.013, 0.070, -0.602, 0.0092), (-0.030, 0.073, -0.622, 0.0066)])
    return out


def arm_field(p, s):
    a = arm_space(p, s)
    d = chain(a, [(0.014, 0.002, -0.30, 0.041), (0.016, 0.004, -0.36, 0.041), (0.016, 0.004, -0.45, 0.0315), (0.016, 0.003, -0.505, 0.0245)], 0.03)
    d = smin(d, cone(a, (0.018, 0.022, -0.31), (0.017, 0.016, -0.49), 0.018, 0.011), 0.02)                 # radius
    d = smin(d, cone(a, (0.022, -0.019, -0.31), (0.022, -0.016, -0.495), 0.015, 0.0100), 0.02)               # ulna
    d = smin(d, box(a, (0.015, 0.001, -0.565), (0.0135, 0.0385, 0.040), 0.0125), 0.022)                      # hand
    for i, pts in enumerate(hand_joints()):
        d = smin(d, chain(a, pts, 0.004), 0.009)
        for u in pts[:-1]:                                                                 # knuckles
            d = smin(d, np.linalg.norm(a - np.asarray((u[0] + 0.0025, u[1], u[2]), F), axis=-1) - u[3] * 0.98, 0.006)
        if i < 4:                                                                          # tendons
            d = smin(d, cone(a, (0.0265, pts[0][1] * 0.45, -0.520), (0.0255, pts[0][1], -0.598), 0.0036, 0.0040), 0.009)
        u, v = np.asarray(pts[-2][:3]), np.asarray(pts[-1][:3])
        t = (v - u) / np.linalg.norm(v - u)
        out = np.asarray((-t[2], 0, t[0])) * (1 if -t[2] > 0 else -1)
        nail = ell((a - np.asarray(v + out * 0.0038 + t * 0.0035, F)), (0, 0, 0), (0.0052, 0.0046, 0.0078))
        d = smin(d, nail, 0.0012)
    d = d - 0.0024 * (ridged(p + 0.006 * _warp(p, 40), (30, 30, 14), 2, 4) - 0.42) - 0.0010 * fbm(p, 90, 3, 6)
    w = arm_wound(a, s)
    return d + 0.0068 * ss(0, 0.6, w) * (0.7 + 0.5 * vnoise(p, 210, 3)) - 0.0012 * gauss(w, -0.1, 0.12)


def arm_wound(a, s):
    c, r = (((0.045, 0.0, -0.43), (0.03, 0.03, 0.036)) if s > 0 else ((0.0, 0.03, -0.475), (0.04, 0.026, 0.055)))
    return 1 - np.linalg.norm((a - np.asarray(c, F)) / np.asarray(r, F), axis=-1) + 0.4 * fbm(a, 80, 3, 71)


def arm_color(p, s):
    a = arm_space(p, s)
    c, rough, _ = skin_color(p, 1 if s > 0 else 0, "arm")
    c = lerp(c, (0.115, 0.080, 0.085), 0.65 * ss(-0.55, -0.66, a[:, 2]))                 # the fingers have gone dark
    blood = ss(-0.50, -0.63, a[:, 2]) * (0.72 + 0.8 * fbm(p, 38, 4, 81 + s)) * (1.0 if s > 0 else 0.75)
    w = arm_wound(a, s)
    blood = np.maximum(blood, 0.9 * ss(-0.3, 0.0, w) * (1 - ss(0.1, 0.4, w)))
    blood = np.maximum(blood, 0.8 * ss(0.25, 0.6, fbm(p, (30, 30, 12), 3, 90 + s)))
    flesh = ss(0.08, 0.34, w)
    c = lerp(c, (0.22, 0.026, 0.020), flesh)
    c = lerp(c, (0.42, 0.34, 0.22), flesh * ss(0.35, 0.6, vnoise(p, (260, 260, 90), 5)) * 0.6)
    rough = rough + (0.28 - rough) * flesh
    c, rough, _ = add_blood(c, rough, blood, p)
    return c, rough


# ---------------------------------------------------------------- boots, vest, helmet
def boot_field(p):
    q = mirror(p) - np.asarray((0.102, 0, 0), F)
    y, z = q[..., 1], q[..., 2]
    d = chain(q, [(0, -0.016, 0.235, 0.050), (0, -0.016, 0.13, 0.046), (0, -0.010, 0.082, 0.047)], 0.03)
    d = smin(d, chain(q, [(0, -0.030, 0.050, 0.040), (0.002, 0.045, 0.047, 0.039), (0.004, 0.118, 0.041, 0.040)], 0.03), 0.045)
    d = smin(d, ell(q, (0.003, 0.128, 0.044), (0.045, 0.050, 0.040)), 0.02)                  # toe cap
    d = smax(d, z - 0.225, 0.006)
    d = d - 0.0045 * gauss(z, 0.215, 0.010) - 0.0065 * _folds(p, 53, (14, 20, 30)) * gauss(z, 0.10, 0.05)
    d = d + 0.0016 * gauss(y, 0.082, 0.0018) * (z > 0.02)                               # cap seam
    lace = gauss(((z - 0.075) * 62) % 1.0, 0.5, 0.17) * ss(0.030, 0.026, np.abs(q[..., 0])) * ss(-0.012, 0.004, y) * ss(0.070, 0.082, z) * ss(0.21, 0.20, z)
    d = d - 0.0032 * lace
    # Sole
    sole = np.maximum(np.sqrt((q[..., 0] / 0.047) ** 2 + (np.maximum(np.abs(y - 0.048) - 0.070, 0) / 0.058) ** 2) * 0.047 - 0.047, np.abs(z - 0.0145) - 0.0125)
    sole = np.maximum(sole, -(np.maximum(np.abs(y - 0.012) - 0.017, z - 0.010)))
    sole = sole + 0.0022 * ss(0.2, 0.6, np.sin(y * 420)) * ss(0.018, 0.010, z)
    d = smax(d, 0.022 - z, 0.004)
    return np.minimum(d, sole)


def boot_color(p):
    n = len(p)
    z = p[:, 2]
    c = np.tile(np.asarray((0.052, 0.040, 0.031), F), (n, 1)) * (1 + 0.5 * fbm(p, 40, 4, 3))[:, None]
    c = lerp(c, (0.020, 0.019, 0.018), ss(0.030, 0.026, z))
    scuff = ss(0.15, 0.5, fbm(p, (60, 30, 90), 4, 14))
    c = lerp(c, (0.130, 0.105, 0.080), 0.55 * scuff)
    c = lerp(c, (0.125, 0.098, 0.068), ss(0.11, 0.02, z + 0.05 * fbm(p, 22, 3, 6)) * 0.65)
    rough = 0.55 + 0.25 * scuff + 0.15 * ss(0.10, 0.02, z)
    return add_blood(c, rough, 0.9 * ss(0.22, 0.6, fbm(p, 21, 4, 17)), p)[:2]


def vest_field(p):
    pm = mirror(p)
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    ax = pm[..., 0]
    base = smin(torso_core(p, 0.011), cone(pm, (0.055, -0.020, 1.452), (0.165, -0.010, 1.405), 0.034, 0.048), 0.05)
    for s in (-1, 1):                                                          # over the shoulders of the coverall
        base = smin(base, chain(arm_space(p, s), [(0.0, 0, 0.0, 0.066), (0.010, 0, -0.10, 0.061)]), 0.040)
    base = base - 0.014 - 0.009 * _folds(p, 77, (11, 11, 15)) - 0.006 * gauss(z, 1.06, 0.05)
    d = np.maximum(base, -(base + 0.0105))                                       # a shell
    d = smax(d, 1.030 + 0.012 * vnoise(p, 14, 6) - z, 0.004)
    d = smax(d, -(np.maximum(np.abs(x - 0.008) - (0.016 + 0.045 * ss(1.02, 1.4, z) + 0.012 * vnoise(p, 9, 4)), -y)), 0.004)            # open in front
    d = smax(d, -ell(p, (0, 0.03, 1.50), (0.105, 0.120, 0.115)), 0.004)
    for s in (-1, 1):
        a = arm_space(p, s)
        d = smax(d, -cone(a, (0.004, 0, -0.012), (0.06, 0, -0.42), 0.086, 0.12), 0.004)                # arm holes
    return d - 0.0022 * vest_bands(p)


def vest_bands(p):
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    ax = np.abs(x)
    low = z + 0.004 * vnoise(p, 9, 2)
    b = np.maximum(ss(0.0255, 0.0245, np.abs(low - 1.115)), ss(0.0255, 0.0245, np.abs(low - 1.215)))
    return np.maximum(b, ss(0.0255, 0.0245, np.abs(ax - 0.098)) * ss(1.235, 1.24, low))


def vest_color(p):
    n = len(p)
    y, z = p[:, 1], p[:, 2]
    c = np.tile(np.asarray((0.42, 0.42, 0.42), F), (n, 1)) * (1 + 0.22 * fbm(p, 12, 4, 21) + 0.10 * fbm(p, 300, 2, 3))[:, None]
    b = vest_bands(p)
    grid = 0.92 + 0.08 * np.sign(np.sin(p[:, 0] * 900) * np.sin(z * 900))
    dirt = np.clip(0.62 * ss(-0.15, 0.5, fbm(p, 7, 4, 23)) + 0.25 * ss(1.15, 1.03, z), 0, 0.85)
    c = c * (1 - b[:, None]) + np.asarray((0.50, 0.51, 0.48), F) * (b * grid)[:, None]
    c = lerp(c, (0.10, 0.074, 0.048), dirt * (1 - 0.35 * b))
    tint = (1 - b) * (1 - 0.7 * dirt)
    rough = 0.80 - 0.40 * b * (1 - dirt)
    blood = ss(0.16, 0.62, fbm(p, 13, 4, 28) + 0.20 * ss(1.15, 1.4, z) * ss(0, 0.06, y))
    c, rough, k = add_blood(c, rough, blood, p)
    return c, rough, tint * (1 - k)


def helmet_field(p):
    q = p - HC - np.asarray((0, -0.004, 0.028), F)
    ang = -0.10
    q = np.stack([q[..., 0], q[..., 1] * np.cos(ang) - q[..., 2] * np.sin(ang), q[..., 1] * np.sin(ang) + q[..., 2] * np.cos(ang)], -1)
    x, y, z = q[..., 0], q[..., 1], q[..., 2]
    d = ell(q, (0, 0, 0), (0.0985, 0.1200, 0.0960))
    rib = np.maximum(gauss(x, 0, 0.011), 0.8 * gauss(np.abs(x), 0.034, 0.007)) * ss(0.045, 0.065, z)
    d = d - 0.0062 * rib
    d = np.maximum(d, -(d + 0.0036))
    d = smax(d, 0.006 - z, 0.002)
    rim = np.sqrt((x / 0.0985) ** 2 + (y / 0.120) ** 2)
    peak = ss(0.02, 0.10, y) * 0.032 * ss(0.095, 0.04, np.abs(x))
    brim = np.maximum((rim - 1) * 0.108 - 0.0045 - peak, -((rim - 1) * 0.112 + 0.004))
    brim = np.maximum(brim, np.abs(z - 0.0075 + 0.20 * np.maximum(0, y - 0.122)) - 0.0021)
    return smin(d, brim, 0.005)


def helmet_color(p):
    n = len(p)
    c = np.tile(np.asarray((0.45, 0.45, 0.45), F), (n, 1))
    scr = ss(0.55, 0.8, ridged(p + 0.01 * _warp(p, 30), (40, 40, 90), 2, 3))
    dirt = np.clip(0.8 * ss(-0.05, 0.5, fbm(p, 14, 4, 5)), 0, 0.8)
    c = lerp(c * (1 + 0.1 * fbm(p, 60, 3, 2))[:, None], (0.62, 0.61, 0.57), 0.3 * scr)
    c = lerp(c, (0.10, 0.078, 0.055), dirt)
    rough = 0.38 + 0.4 * dirt + 0.12 * scr
    c, rough, k = add_blood(c, rough, 1.0 * ss(0.12, 0.55, fbm(p, 15, 4, 9)), p)
    return c, rough, (1 - 0.8 * dirt) * (1 - k)


# ---------------------------------------------------------------- meshing
def surface(field, lo, hi, h):
    """Surface nets: one vertex in each cell the surface passes through."""
    lo, hi = np.asarray(lo, float), np.asarray(hi, float)
    n = np.ceil((hi - lo) / h).astype(int) + 1
    ax = [(lo[k] + h * np.arange(n[k])).astype(F) for k in range(3)]
    vol = np.empty(n, F)

    # Blocks far from the surface get the value of their centre; the rest is sampled.
    B = 12
    nb = -(-n // B)
    ctr = [(lo[k] + h * (B * np.arange(nb[k]) + (B - 1) / 2)).astype(F) for k in range(3)]
    coarse = chunked(field, np.stack(np.meshgrid(*ctr, indexing="ij"), -1).reshape(-1, 3), 8000)
    vol[...] = np.repeat(np.repeat(np.repeat(coarse.reshape(nb), B, 0), B, 1), B, 2)[:n[0], :n[1], :n[2]]
    near = np.argwhere(np.abs(coarse.reshape(nb)) < h * B * 1.1 + 0.010) * B
    off = np.stack(np.meshgrid(*[np.arange(B)] * 3, indexing="ij"), -1).reshape(-1, 3)

    def blocks(k0):
        i = (near[k0:k0 + 24, None, :] + off[None]).reshape(-1, 3)
        i = i[(i < n).all(-1)]
        vol[tuple(i.T)] = field(np.stack([ax[k][i[:, k]] for k in range(3)], -1))
    with ThreadPoolExecutor(WORKERS) as ex:
        list(ex.map(blocks, range(0, len(near), 24)))
    ins = vol < 0
    c = [ins[i:n[0] - 1 + i, j:n[1] - 1 + j, k:n[2] - 1 + k] for i in (0, 1) for j in (0, 1) for k in (0, 1)]
    cnt = sum(v.astype(np.int8) for v in c)
    act = np.argwhere((cnt > 0) & (cnt < 8))
    idx = -np.ones(n - 1, np.int64)
    idx[tuple(act.T)] = np.arange(len(act))
    pos = np.zeros((len(act), 3))
    num = np.zeros(len(act))
    cor = np.array([(i, j, k) for i in (0, 1) for j in (0, 1) for k in (0, 1)])
    val = [vol[tuple((act + o).T)] for o in cor]
    for a in range(8):
        for b in range(a + 1, 8):
            if np.abs(cor[a] - cor[b]).sum() != 1:
                continue
            m = (val[a] < 0) != (val[b] < 0)
            t = val[a][m] / (val[a][m] - val[b][m])
            pos[m] += cor[a] + t[:, None] * (cor[b] - cor[a])
            num[m] += 1
    v = lo + h * (act + pos / num[:, None])
    faces = []
    for d in range(3):
        u, w = (d + 1) % 3, (d + 2) % 3
        s = [slice(None)] * 3
        s[d] = slice(0, n[d] - 1)
        s2 = list(s)
        s2[d] = slice(1, n[d])
        e = np.argwhere(ins[tuple(s)] != ins[tuple(s2)])
        e = e[(e[:, u] > 0) & (e[:, w] > 0) & (e[:, u] < n[u] - 1) & (e[:, w] < n[w] - 1)]
        first = ins[tuple(e.T)]
        q = []
        for du, dw in ((0, 0), (1, 0), (1, 1), (0, 1)):
            o = e.copy()
            o[:, u] -= du
            o[:, w] -= dw
            q.append(idx[tuple(o.T)])
        q = np.stack(q, -1)
        q[~first] = q[~first][:, ::-1]
        faces.append(q)
    return v.astype(F), np.concatenate(faces)


def chunked(fn, p, n=60000):
    """Call fn on the points in pieces, on all cores."""
    parts = [p[i:i + n] for i in range(0, len(p), n)]
    with ThreadPoolExecutor(WORKERS) as ex:
        res = list(ex.map(fn, parts))
    if isinstance(res[0], tuple):
        return tuple(np.concatenate([r[k] for r in res]) for k in range(len(res[0])))
    return np.concatenate(res)
