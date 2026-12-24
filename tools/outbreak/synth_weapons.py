# Sounds of the shotgun, the P-12N, the support gun and the arms lockers, and the star a bullet leaves in its
# glass. Original first-party work, no recordings, deterministic (seeded). Needs numpy, which
# Blender's Python has:
#
#   blender -b --factory-startup -P tools/outbreak/synth_weapons.py -- assets
#
# The guns are close signatures only: the game adds the room (shot_room_<class>) and the walls.
import math, os, sys, wave
import numpy as np

SR = 44100
OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
T = lambda sec: np.arange(int(sec * SR)) / SR


def band(x, lo, hi, order=4):
    """Zero-phase band-pass with soft edges."""
    n = len(x)
    F = np.fft.rfft(x, 2 * n)
    f = np.fft.rfftfreq(2 * n, 1 / SR) + 1e-9
    g = 1 / np.sqrt(1 + (lo / f) ** (2 * order)) / np.sqrt(1 + (f / hi) ** (2 * order))
    return np.fft.irfft(F * g)[:n]


def noise(rng, sec, lo, hi, tau, att=.0003, order=3):
    t = T(sec)
    x = band(rng.standard_normal(len(t)), lo, hi, order)
    return x / (np.abs(x).max() + 1e-9) * np.exp(-t / tau) * (1 - np.exp(-t / att))


def thump(sec, f0, f1, tauf, tau):
    t = T(sec)
    f = f1 + (f0 - f1) * np.exp(-t / tauf)
    return np.sin(2 * math.pi * np.cumsum(f) / SR) * np.exp(-t / tau) * (1 - np.exp(-t / .0008))


def ring(rng, sec, parts):
    t = T(sec)
    return sum(a * np.sin(2 * math.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / d) for f, a, d in parts)


def mix(sec, *layers):
    y = np.zeros(int(sec * SR))
    for x, g, at in layers:
        k = int(at * SR)
        m = min(len(x), len(y) - k)
        y[k:k + m] += x[:m] * g
    return y


def save(name, x, peak=.89, fade=.02):
    x = np.array(x, float)
    x -= x.mean()
    k = int(fade * SR)
    x[-k:] *= np.linspace(1, 0, k)
    x *= peak / np.abs(x).max()
    with wave.open(os.path.join(OUT, "audio", name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    rms = 20 * math.log10(np.sqrt((x ** 2).mean()) + 1e-9)
    F = np.abs(np.fft.rfft(x)) ** 2
    f = np.fft.rfftfreq(len(x), 1 / SR)
    print("%-22s %.2fs  peak %.2f  rms %.1f dB  centre %5.0f Hz" % (name, len(x) / SR, np.abs(x).max(), rms, (F * f).sum() / F.sum()))


def click(rng, f, tau=.012, weight=.5):
    """Steel on steel: a tick, a short ring and the weight behind it."""
    return mix(.16, (noise(rng, .03, 1500, 9000, .0022), .9, 0), (ring(rng, .16, [(f, .6, tau), (f * 1.62, .45, tau * .8), (f * 2.41, .3, tau * .6), (f * 3.7, .2, tau * .4)]), .55, 0),
               (thump(.1, 260, 110, .01, .018), weight, .0005))


def slide(rng, sec, lo, hi, up=True):
    """Something running in its rails."""
    t = T(sec)
    x = band(rng.standard_normal(len(t)), lo, hi, 2)
    e = np.sin(np.pi * np.clip(t / sec, 0, 1)) ** .8 * (.5 + .5 * (t / sec if up else 1 - t / sec))
    return x / np.abs(x).max() * e * (1 + .35 * np.sign(np.sin(2 * math.pi * 95 * t)))


for i in range(3):
    rng = np.random.default_rng(100 + i)
    # The shotgun: a wide, low blast with weight behind it; no whip-crack.
    b = mix(.85, (noise(rng, .06, 1100, 13000, .0060), 1.7, 0), (noise(rng, .25, 450, 4200 + 200 * i, .034), 2.0, .0005), (noise(rng, .5, 160, 1100, .070), 1.1, .0015),
            (thump(.6, 165 - 6 * i, 52, .028, .085), .95, .0008), (noise(rng, .8, 200, 3000, .17), .26, .012), (ring(rng, .3, [(620, 1, .05), (1130, .6, .035)]), .05, .002))
    b = np.tanh(b * 2.6)
    save("shotgun_close_%d" % i, b - .62 * band(b, 1, 115, 2), .89, .12)
    # The body of the P-12N, laid under the crack of the pistol, and its slide.
    b = mix(.5, (thump(.35, 230 + 12 * i, 74, .016, .045), .9, .0006), (noise(rng, .2, 500, 3600, .022), 1.3, .0004), (noise(rng, .35, 90, 700, .050), .7, .001),
            (click(rng, 2350 + 90 * i, .016, .3), .32, .034), (click(rng, 1720 + 70 * i, .020, .5), .38, .072))
    b = np.tanh(b * 1.9)
    save("pistol_night_body_%d" % i, b - .5 * band(b, 1, 115, 2), .84, .08)
    # Suppressed there is only the gas, and the slide close to the hand.
    b = mix(.34, (noise(rng, .16, 260, 2400, .017, .0012), 1.0, 0), (thump(.14, 170, 70, .012, .024), .6, .0005), (click(rng, 2350 + 90 * i, .018, .3), .55, .030), (click(rng, 1720 + 70 * i, .022, .5), .65, .068))
    save("pistol_night_supp_%d" % i, np.tanh(b * 1.3), .62, .05)
    # A shell pushed home past the catch.
    b = mix(.34, (slide(rng, .13, 500, 3800), .35, 0), (click(rng, 1350 + 80 * i, .014, .8), .9, .125), (click(rng, 2900 + 120 * i, .010, .2), .35, .155), (thump(.1, 180, 90, .01, .02), .5, .126))
    save("shotgun_shell_%d" % i, b, .7, .04)
rng = np.random.default_rng(7)
save("pistol_lock", mix(.3, (click(rng, 1650, .026, .8), 1, 0), (click(rng, 2780, .018, .2), .5, .018), (ring(rng, .28, [(3120, 1, .05), (4710, .5, .03)]), .10, .004)), .7)
save("shotgun_pump_back", mix(.36, (slide(rng, .13, 350, 4200), .55, 0), (click(rng, 980, .020, 1.1), 1.0, .115), (click(rng, 2100, .014, .4), .5, .128), (ring(rng, .2, [(1480, 1, .035), (2630, .6, .025)]), .13, .12)), .84)
save("shotgun_pump_fwd", mix(.42, (slide(rng, .11, 380, 4600, False), .5, 0), (click(rng, 760, .024, 1.4), 1.2, .098), (click(rng, 1540, .018, .7), .8, .112), (click(rng, 3050, .010, .2), .35, .121), (ring(rng, .25, [(1190, 1, .045), (2240, .6, .03)]), .14, .10)), .87)
# the keypad
t = T(.11)
save("key_beep", mix(.16, (np.sign(np.sin(2 * math.pi * 2180 * t)) * .25 * np.exp(-t / .05) + np.sin(2 * math.pi * 2180 * t) * np.exp(-t / .05), .6, .006), (click(rng, 3300, .005, .2), .5, 0)), .5)
beep = lambda f, s: band(np.sign(np.sin(2 * math.pi * f * T(s))), 200, 5200, 2) * np.minimum(1, np.minimum(T(s) / .003, (s - T(s)) / .006))
save("key_deny", mix(.46, (beep(415, .15), .7, 0), (beep(330, .22), .7, .20)), .6)
save("key_accept", mix(.52, (beep(1320, .09), .5, 0), (beep(1760, .09), .5, .12), (beep(2640, .16), .5, .24)), .55)
save("key_alarm", np.concatenate([mix(.42, (beep(610, .19), .8, 0), (beep(870, .19), .8, .20), (beep(613, .19), .3, .004)) for _ in range(6)]), .8)
# the door: three bolts drawn by a motor, then the weight on its hinges, and the stop
t = T(1.6)
hum = band(np.sign(np.sin(2 * math.pi * (52 + 10 * np.minimum(1, t / .3)) * t)) + .4 * rng.standard_normal(len(t)), 60, 900, 2)
creak = np.zeros(int(1.5 * SR))
ph = 0.
for k in range(len(creak)):
    s = k / len(creak)
    ph += (34 + 46 * math.sin(math.pi * s) ** 2) / SR
    if ph >= 1:
        ph -= 1
        creak[k] = rng.uniform(.4, 1) * math.sin(math.pi * s)
creak = np.convolve(creak, ring(rng, .05, [(410, 1, .010), (730, .8, .008), (1270, .5, .005), (2150, .3, .003)]))[:len(creak)]
air = band(rng.standard_normal(int(1.7 * SR)), 90, 700, 2)
save("locker_open", mix(2.6, (hum[:int(.34 * SR)] / np.abs(hum).max(), .28, .02), (click(rng, 520, .03, 1.6), 1.0, .32), (click(rng, 560, .03, 1.5), .9, .385), (click(rng, 495, .035, 1.7), 1.0, .45), (creak / np.abs(creak).max(), .20, .52),
                         (air / np.abs(air).max() * np.sin(np.linspace(0, math.pi, len(air))), .16, .48), (thump(.4, 95, 48, .03, .09), .8, 2.12), (click(rng, 340, .05, 1.0), .35, 2.12)), .82, .1)
for i in range(2):
    rng = np.random.default_rng(40 + i)
    crackle = np.zeros(int(.6 * SR))
    for d in np.sort(rng.exponential(.05, 22)):
        c = click(rng, rng.uniform(3800, 7600), .006, .03) * rng.uniform(.1, .5) * math.exp(-d / .12)
        k = int(min(d, .4) * SR)
        crackle[k:k + len(c)] += c[:len(crackle) - k]
    save("glass_hit_%d" % i, mix(.62, (thump(.25, 320, 120, .01, .035), 1.0, 0), (noise(rng, .08, 1800, 11000, .006), 1.0, 0), (ring(rng, .5, [(1870 + 90 * i, 1, .05), (3140, .8, .04), (4890, .6, .03), (7320, .4, .02)]), .24, 0), (crackle, .8, .006)), .85, .06)
rng = np.random.default_rng(60)
p = np.zeros(int(.5 * SR))
for d in np.sort(rng.uniform(0, .36, 46)):
    c = noise(rng, .03, 1800, 9000, .004) * rng.uniform(.1, 1) * math.sin(math.pi * (d + .02) / .42)
    p[int(d * SR):int(d * SR) + len(c)] += c
save("note_paper", mix(.5, (p, 1, 0), (noise(rng, .4, 900, 5000, .2, .06), .12, 0)), .5)

# ------------------------------------------------------------------ the support gun
for i in range(4):
    rng = np.random.default_rng(300 + i)
    # A full-power round every tenth of a second: a hard, short crack with a dry chest behind it.
    b = mix(.55, (noise(rng, .05, 1500, 14000, .0042), 2.0, 0), (noise(rng, .18, 520, 4600 + 180 * i, .021), 2.0, .0004), (noise(rng, .35, 170, 1300, .046), 1.25, .001),
            (thump(.4, 205 - 7 * i, 62, .018, .055), .95, .0006), (noise(rng, .5, 260, 3200, .10), .22, .010), (ring(rng, .25, [(870, 1, .035), (1490, .7, .028)]), .06, .002))
    b = np.tanh(b * 2.8)
    save("support_close_%d" % i, b - .60 * band(b, 1, 115, 2), .89, .10)
    # The bolt on its way back and forward, the link and the belt that it pulls in.
    b = mix(.17, (click(rng, 1120 + 60 * i, .014, .9), .9, .018), (click(rng, 2480 + 110 * i, .008, .2), .45, .034), (click(rng, 860 + 40 * i, .016, 1.0), 1.0, .066), (click(rng, 4100 + 200 * i, .006, .05), .30, .050))
    save("support_mech_%d" % i, b - .85 * band(b, 1, 520, 2), .7, .03)
rng = np.random.default_rng(320)
save("support_cover_open", mix(.55, (click(rng, 1480, .016, .6), .9, .02), (slide(rng, .16, 300, 3000), .28, .06), (click(rng, 640, .034, 1.1), .9, .24), (ring(rng, .3, [(940, 1, .06), (1610, .6, .045), (2850, .3, .03)]), .16, .24)), .74)
save("support_box_off", mix(.50, (click(rng, 1900, .012, .4), .8, .01), (slide(rng, .15, 250, 2600), .5, .05), (click(rng, 780, .022, .9), .7, .19), (ring(rng, .25, [(410, 1, .05), (690, .7, .04)]), .14, .19)), .72)
save("support_box_on", mix(.60, (thump(.2, 210, 85, .012, .040), .9, .02), (click(rng, 560, .034, 1.4), 1.0, .02), (ring(rng, .3, [(390, 1, .06), (655, .7, .05), (1210, .4, .03)]), .18, .02), (click(rng, 1650, .016, .6), .9, .21), (click(rng, 2700, .010, .2), .4, .235)), .84)
p = np.zeros(int(.8 * SR))
for d in np.concatenate([np.linspace(.02, .30, 9) + rng.uniform(-.008, .008, 9), np.sort(rng.uniform(.30, .62, 14))]):     # links over the edge of the tray
    c = click(rng, rng.uniform(2600, 5200), .007, .12) * rng.uniform(.35, 1)
    p[int(max(0, d) * SR):int(max(0, d) * SR) + len(c)] += c[:len(p) - int(max(0, d) * SR)]
save("support_belt", mix(.85, (p, .8, 0), (click(rng, 1300, .014, .6), .7, .60)), .68)
save("support_cover_close", mix(.50, (slide(rng, .07, 400, 3000), .25, 0), (click(rng, 520, .040, 1.8), 1.3, .07), (click(rng, 1210, .022, .8), .9, .074), (click(rng, 2300, .012, .3), .5, .11), (ring(rng, .3, [(830, 1, .05), (1490, .7, .04), (2620, .4, .03)]), .20, .07)), .88)
save("support_cock", mix(.70, (slide(rng, .20, 300, 3800), .6, 0), (click(rng, 700, .026, 1.3), 1.1, .20), (click(rng, 1580, .014, .5), .6, .215), (slide(rng, .12, 420, 4200, False), .4, .33), (click(rng, 1040, .020, .9), .8, .45)), .84)

# ------------------------------------------------------------------ a bullet in thick glass
import bpy
rng = np.random.default_rng(3)
N = 512
Y, X = np.mgrid[0:N, 0:N] / (N - 1) * 2 - 1
R, A = np.hypot(X, Y), np.arctan2(Y, X)
img = np.zeros((N, N))
for a in np.sort(rng.uniform(-math.pi, math.pi, 26)):                    # rays, each a little bent
    reach = rng.uniform(.35, .97)
    bend = rng.uniform(-.25, .25)
    d = np.abs(np.angle(np.exp(1j * (A - a - bend * R)))) * R
    img = np.maximum(img, np.clip(1 - d / (.010 * (1 - R / reach) + .0015), 0, 1) * (R < reach) * np.clip(1.25 - R / reach, 0, 1))
for r in (.17, .27, .42):                                                # broken rings between them
    w = r * (1 + .07 * np.sin(A * 5 + r * 40) + .05 * np.sin(A * 11 + r * 9))
    img = np.maximum(img, np.clip(1 - np.abs(R - w) / .007, 0, 1) * (np.sin(A * 7 + r * 60) > -.1) * .75)
grain = rng.random((N // 4, N // 4)).repeat(4, 0).repeat(4, 1)
crush = np.clip(1.25 - R / .15, 0, 1) * (.72 + .28 * grain)
haze = np.clip(1 - R / .62, 0, 1) ** 2 * .22
alpha = np.clip(np.maximum(np.maximum(img * .85, crush), haze), 0, 1) * np.clip((1 - R) / .08, 0, 1)
rgb = np.stack([.80 + .16 * grain * (R < .16)] * 3, -1) * [.93, 1, .98]
rgb[R < .035] = [.10, .10, .10]
px = np.concatenate([rgb, alpha[..., None]], -1)[::-1].astype(np.float32)
im = bpy.data.images.new("glass_hit_1", N, N, alpha=True)
im.pixels.foreach_set(px.ravel())
im.filepath_raw = os.path.join(OUT, "decals", "glass_hit_1.png")
im.file_format = "PNG"
im.save()
