# Second sound pass over the whole game: suppressed shots, the knife, bodies, the voices of
# the infected, the rooms' air and their small noises, the storm, the snowcat. Deterministic.
# First-party synthesis; where a line says rec("..."), a recording that is already in the
# game (CC0, docs/SOURCES_AUDIO_*.md) lies in the mix. Needs numpy: run with Blender's Python.
#
#   python -I tools/outbreak/synth_audio.py <raw>          the dry voices, into a scratch folder
#   blender -b --factory-startup -P tools/audio/build_premium.py -- assets/audio <raw> [group ...]
#
# Groups: guns knife bodies voices rooms storm machines variants
import math, os, sys, wave
import numpy as np

A = sys.argv[sys.argv.index("--") + 1:]
OUT, RAW, ONLY = A[0], A[1], A[2:]
SR = 48000
LR = 32000                      # loops: nothing in them reaches above 15 kHz
TAU = 2 * math.pi


# ------------------------------------------------------------------ tools
def T(sec, sr=SR):
    return np.arange(int(sec * sr)) / sr


def rec(name, folder=None, sr=SR):
    with wave.open(os.path.join(folder or OUT, name + ".wav")) as w:
        r, c = w.getframerate(), w.getnchannels()
        x = np.frombuffer(w.readframes(w.getnframes()), "<i2").reshape(-1, c).mean(1) / 32768
    if r != sr:                                   # band-limited resampling
        n = int(len(x) * sr / r)
        F = np.fft.rfft(x)
        G = np.zeros(n // 2 + 1, complex)
        k = min(len(F), len(G))
        G[:k] = F[:k]
        x = np.fft.irfft(G, n) * n / len(x)
    return x


def band(x, lo, hi, order=3, sr=SR):
    n = len(x)
    F = np.fft.rfft(x, 2 * n)
    f = np.fft.rfftfreq(2 * n, 1 / sr) + 1e-9
    return np.fft.irfft(F / np.sqrt(1 + (lo / f) ** (2 * order)) / np.sqrt(1 + (f / hi) ** (2 * order)))[:n]


def unit(x):
    return x / (np.abs(x).max() + 1e-12)


def noise(rng, sec, lo, hi, tau, att=.0004):
    t = T(sec)
    return unit(band(rng.standard_normal(len(t)), lo, hi)) * np.exp(-t / tau) * (1 - np.exp(-t / att))


def thump(sec, f0, f1, tauf, tau, att=.0009):
    t = T(sec)
    return np.sin(TAU * np.cumsum(f1 + (f0 - f1) * np.exp(-t / tauf)) / SR) * np.exp(-t / tau) * (1 - np.exp(-t / att))


def ring(rng, sec, parts):
    t = T(sec)
    return sum(a * np.sin(TAU * f * t + rng.uniform(0, 6.28)) * np.exp(-t / d) for f, a, d in parts)


def env(sec, pts):
    """Smooth curve through (time share, value)."""
    t = np.linspace(0, 1, int(sec * SR))
    xs, ys = zip(*pts)
    k = np.clip(np.searchsorted(xs, t, "right") - 1, 0, len(xs) - 2)
    a, b = np.array(xs)[k], np.array(xs)[k + 1]
    u = np.clip((t - a) / (b - a), 0, 1)
    u = u * u * (3 - 2 * u)
    return np.array(ys)[k] * (1 - u) + np.array(ys)[k + 1] * u


def sweep(rng, sec, centre, width, amp):
    """Noise whose centre moves: centre in Hz, width in octaves, all curves over the length."""
    n = int(sec * SR)
    w = rng.standard_normal(n)
    out = np.zeros(n)
    c = np.log2(centre)
    for fb in 2 ** np.arange(6.5, 14, .33):
        out += band(w, fb * .89, fb * 1.12, 2) * np.exp(-((np.log2(fb) - c) / width) ** 2)
    return unit(out * amp)


def mix(sec, *layers):
    y = np.zeros(int(sec * SR))
    for x, g, at in layers:
        k = int(at * SR)
        m = min(len(x), len(y) - k)
        if m > 0:
            y[k:k + m] += x[:m] * g
    return y


def close_room(rng, x, wet=.12, sec=.18):
    """A few early reflections and a short dark tail, so that nothing sounds pasted on."""
    h = np.zeros(int(sec * SR))
    h[0] = 1
    for d in rng.uniform(.004, .045, 7):
        h[int(d * SR)] += wet * rng.uniform(.4, 1) * rng.choice((-1, 1))
    tail = band(rng.standard_normal(len(h)), 180, 3800, 2) * np.exp(-T(sec) / (sec / 5))
    h[1:] += (tail / np.sqrt((tail ** 2).sum()) * wet * 1.4)[1:]
    n = len(x) + len(h)
    return np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(h, n), n)


def loud(x, sr=SR):
    """The loudest 50 ms, in dB."""
    k = int(.05 * sr)
    p = np.cumsum(np.concatenate([[0], x ** 2]))
    return 10 * math.log10((p[k:] - p[:-k]).max() / k + 1e-12)


# Chosen by ear from a generative model since (docs/SOURCES_AUDIO_GENERATED.md): not written over here.
GENERATED = ("infected_moan_", "infected_attack_", "life_creak_", "air_vent_loop", "pistol_hush_",
             "robot_step_heavy", "robot_servo", "robot_death", "robot_alert", "tesla_shot",
             "door_open", "blast_door_open", "glass_hit", "locker_open", "mag_in",
             "shell_hull", "knife_draw", "step_metal", "step_concrete", "snowcat_start",
             "shotgun_close", "infected_death")


def save(name, x, level, top=.89, fade=.03, sr=SR):
    """level: the loudest 50 ms (dB); peaks above `top` are rounded off."""
    if name.startswith(GENERATED):
        return
    x = np.atleast_2d(np.array(x, float))
    if fade:                                      # a loop keeps every sample where it is
        x = np.stack([band(c, 18, 40000, 2, sr) for c in x])
        k = int(fade * sr)
        x[:, -k:] *= np.cos(np.linspace(0, math.pi / 2, k)) ** 2
        x[:, :24] *= np.linspace(0, 1, 24)
    for _ in range(4):
        x = x * 10 ** ((level - loud(x.mean(0), sr)) / 20)
        x = np.where(np.abs(x) > top * .7, np.sign(x) * top * (.7 + .3 * np.tanh((np.abs(x) / top - .7) / .3)), x)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(len(x)); w.setsampwidth(2); w.setframerate(sr)
        w.writeframes((np.clip(x.T, -.99, .99) * 32767).astype("<i2").tobytes())
    print("BUILT", name)


def tick(rng, f, tau=.010, weight=.4):
    """Steel on steel."""
    return mix(.16, (noise(rng, .03, 1800, 13000, .0018), .8, 0), (ring(rng, .16, [(f, .6, tau), (f * 1.58, .5, tau * .8), (f * 2.33, .35, tau * .6), (f * 3.9, .25, tau * .4)]), .5, 0), (thump(.1, 260, 110, .01, .016), weight, .0004))


def grains(rng, sec, count, lo, hi, tau, amp):
    """Many small breaks: grit, thread, fibres. amp: curve over the length."""
    y = np.zeros(int(sec * SR) + 4800)
    for at in rng.uniform(0, 1, count):
        k = int(at * sec * SR)
        g = noise(rng, .02, lo * rng.uniform(.7, 1.3), hi, tau * rng.uniform(.5, 1.6), .0001)
        y[k:k + len(g)] += g * rng.uniform(.2, 1) ** 1.5 * amp[min(k, len(amp) - 1)]
    return y[:int(sec * SR + .5)]


def wet(rng, sec, count, amp):
    """Something soft and wet: bubbles that open, and the skin between them."""
    y = np.zeros(int(sec * SR) + 9600)
    for at in rng.uniform(0, 1, count) ** 1.4:
        d = rng.uniform(.003, .011)
        t = T(d * 3)
        f = rng.uniform(190, 900)
        b = np.sin(TAU * np.cumsum(f * (1 + rng.uniform(-.2, .5) * t / d)) / SR) * np.exp(-t / d) * (1 - np.exp(-t / .001))
        k = int(at * sec * SR)
        y[k:k + len(b)] += b * rng.uniform(.15, 1) * amp[min(k, len(amp) - 1)]
    n = int(sec * SR)
    skin = unit(band(rng.standard_normal(n), 500, 5200, 2)) * np.abs(band(rng.standard_normal(n), 5, 60, 2))
    return .45 * unit(y[:n]) + 1.0 * unit(skin) * amp


# ------------------------------------------------------------------ guns
def guns():
    for i in range(5):
        rng = np.random.default_rng(1000 + i)
        # Suppressed carbine: no blast. The gas leaves in two breaths, the can rings, the
        # bullet still cracks far ahead, and the bolt is the loudest thing near the ear.
        gas = noise(rng, .30, 650, 11000, .0075, .0007) + .42 * noise(rng, .30, 900, 7500, .046, .004)
        can = ring(rng, .12, [(790 + 14 * i, 1, .011), (1560 + 21 * i, .7, .008), (2380, .45, .006), (4120, .2, .004)])
        crack = noise(rng, .05, 3200, 15000, .0030, .0001)
        b = mix(.50, (rec("rifle_supp_close_%d" % (i % 4)), .80, 0), (band(rec("rifle_shot_suppressed_%d" % (i % 3)), 900, 14000), .50, 0), (gas, .95, 0), (can, .13, .001),
                (thump(.2, 215 - 5 * i, 82, .014, .032), .34, .0006), (crack, .34, .0045), (band(rng.standard_normal(int(.4 * SR)), 2200, 9000) * np.exp(-T(.4) / .09), .010, .02))
        save("rifle_hush_%d" % i, close_room(rng, np.tanh(b * 1.5), .06), -15.0, .80, .06)
        # Suppressed pistol, subsonic: a short cough, no crack, the slide clearly heard.
        gas = noise(rng, .25, 420, 9000, .0085, .0011) + .36 * noise(rng, .25, 800, 6000, .036, .005)
        can = ring(rng, .1, [(980 + 18 * i, 1, .009), (1930, .6, .006), (3050, .35, .004)])
        slide = mix(.2, (tick(rng, 2700 + 90 * i, .010, .2), .30, .021), (tick(rng, 2050 + 60 * i, .013, .4), .42, .061))
        b = mix(.42, (band(rec("pistol_shot_suppressed_%d" % (0, 2, 0, 2, 0)[i]), 500, 15000), .75, 0), (gas, .80, 0), (can, .12, .001), (thump(.16, 190 - 4 * i, 78, .011, .024), .30, .0008), (slide, .55, 0))
        save("pistol_hush_%d" % i, close_room(rng, np.tanh(b * 1.4), .06), -16.5, .74, .05)
    for i in range(3):
        rng = np.random.default_rng(1100 + i)
        # What an open shot does to the chest. Lies under the first rounds of a burst.
        save("shot_punch_%d" % i, np.tanh(mix(.34, (thump(.32, 118 - 5 * i, 43, .022, .070, .0016), 1.0, 0), (noise(rng, .2, 60, 260, .030, .001), .5, 0)) * 1.5), -9.0, .8, .08)
        # A plastic hull with a brass foot, on concrete.
        y = np.zeros(int(.62 * SR))
        at, g = .004, 1.0
        for _ in range(6):
            c = mix(.09, (thump(.08, 640 * rng.uniform(.85, 1.2), 420, .006, .011, .0003), .7, 0), (noise(rng, .05, 900, 6000, .005), .5, 0), (ring(rng, .08, [(3350 * rng.uniform(.95, 1.05), 1, .012), (5900, .5, .008)]), .28 * rng.uniform(.3, 1), 0))
            k = int(at * SR)
            m = min(len(c), len(y) - k)
            y[k:k + m] += c[:m] * g
            at += .13 * g ** .7 * rng.uniform(.8, 1.15)
            g *= .62
        save("shell_hull_%d" % i, y, -21.0, .5)
    # Two more answers of every room: the recorded pair with the ears changed and a slightly other size.
    for cls in ("duct", "small", "medium", "large", "huge"):
        for sup in ("", "supp_"):
            for v in (0, 1):
                with wave.open(os.path.join(OUT, "shot_room_%s%s_%d.wav" % (sup, cls, v))) as w:
                    x = np.frombuffer(w.readframes(w.getnframes()), "<i2").reshape(-1, 2).T[::-1] / 32768
                k = (.957, 1.046)[v]
                g = np.arange(int(x.shape[1] / k)) * k
                y = np.stack([np.interp(g, np.arange(x.shape[1]), c) for c in x])
                y = y[:, :x.shape[1]]
                y[:, -480:] *= np.linspace(1, 0, 480)
                y = y / np.abs(y).max() * np.abs(x).max()
                with wave.open(os.path.join(OUT, "shot_room_%s%s_%d.wav" % (sup, cls, v + 2)), "wb") as w:
                    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
                    w.writeframes((y.T * 32767).astype("<i2").tobytes())
                print("BUILT", "room", sup, cls)
    # The suppressor going on: five turns of a fine thread, each a little tighter, and the lock.
    rng = np.random.default_rng(1200)
    lay = [(tick(rng, 1900, .016, .7), .55, .02)]
    for k in range(5):
        d = .17 - .012 * k
        a = env(d, [(0, 0), (.35, 1), (.8, .7), (1, 0)])
        lay += [(sweep(rng, d, np.linspace(2300 + 160 * k, 3300 + 200 * k, int(d * SR)), .55, a), .30 + .05 * k, .14 + .19 * k), (grains(rng, d, 26, 3500, 13000, .0012, a), .22, .14 + .19 * k)]
    lay += [(tick(rng, 1340, .024, 1.0), 1.0, 1.10), (tick(rng, 2900, .012, .2), .5, 1.118), (ring(rng, .4, [(2210, 1, .09), (3570, .6, .06), (5480, .35, .04)]), .05, 1.10), (rec("foley_cloth_0"), .8, .0)]
    save("suppressor_fit", close_room(rng, mix(1.5, *lay), .08), -17.0, .7, .08)


# ------------------------------------------------------------------ knife
def knife():
    steel = [(3140, 1, .16), (4870, .8, .12), (6930, .55, .09), (9280, .35, .06), (11900, .2, .04)]
    for i in range(3):
        rng = np.random.default_rng(2000 + i)
        # Out of the sheath: the edge along the throat, then the blade free in the air.
        d = .22 + .02 * i
        a = env(d, [(0, 0), (.15, .5), (.8, 1), (1, .3)])
        scrape = sweep(rng, d, np.linspace(2600, 6400, int(d * SR)), .75, a) + .5 * grains(rng, d, 60, 4000, 15000, .0010, a)
        save("knife_draw_%d" % i, close_room(rng, mix(.80, (rec("foley_cloth_%d" % i), 1.6, 0), (thump(.06, 420, 260, .006, .010), .30, .035), (tick(rng, 1500, .008, .4), .28, .035), (scrape, .60, .06),
             (ring(rng, .5, steel), .055, .06 + d * .9), (sweep(rng, .16, np.linspace(1500, 700, int(.16 * SR)), .8, env(.16, [(0, 0), (.4, 1), (1, 0)])), .16, .06 + d * .8)), .08), -19.0, .6, .12)
    for i in range(2):
        rng = np.random.default_rng(2020 + i)
        a = env(.17, [(0, .3), (.3, 1), (1, .2)])
        save("knife_stow_%d" % i, close_room(rng, mix(.60, (rec("foley_cloth_%d" % (i + 1)), 1.8, .02), (sweep(rng, .17, np.linspace(5200, 2100, int(.17 * SR)), .8, a), .45, .10), (thump(.08, 300, 170, .008, .016), .7, .26), (tick(rng, 1250, .010, .6), .45, .262)), .08), -21.0, .55, .1)
    for i in range(4):
        rng = np.random.default_rng(2040 + i)
        # A stab: sleeve, air pushed aside, and the thin note of the edge as it passes.
        d = .25
        p = .42 + .03 * i
        a = env(d, [(0, 0), (p * .55, .25), (p, 1), (p + .18, .35), (1, 0)])
        c = 2 ** env(d, [(0, 8.8), (p, 11.5 + .12 * i), (1, 9.4)])
        body = sweep(rng, d, c, 1.05, a)
        edge = np.sin(TAU * np.cumsum(5200 * (1 + .10 * a) + 240 * i) / SR) * a ** 3 * (1 + .5 * unit(band(rng.standard_normal(len(a)), 20, 400)))
        low = unit(band(rng.standard_normal(len(a)), 90, 420)) * a ** 2
        save("knife_swing_%d" % i, mix(.36, (body, 1, 0), (edge, .035, 0), (low, .45, 0), (rec("foley_cloth_%d" % (i % 4)), 1.5, 0)), -17.0, .6, .06)
    for i in range(3):
        rng = np.random.default_rng(2060 + i)
        # The same arm, held back: cloth and hardly any air.
        d = .30
        a = env(d, [(0, 0), (.5, 1), (1, 0)])
        save("knife_swing_quiet_%d" % i, mix(.44, (sweep(rng, d, 2 ** env(d, [(0, 8.4), (.5, 9.9), (1, 8.6)]), .9, a), .55, .02), (rec("foley_cloth_%d" % i), 3.2, 0), (rec("cloth_raise"), 1.0, .05)), -24.0, .4, .08)
    for i in range(4):
        rng = np.random.default_rng(2080 + i)
        # In: the fist behind the blade, the coat giving way, what is under it.
        a = env(.20, [(0, 1), (.4, .5), (1, 0)])
        b = mix(.46, (thump(.2, 205 - 9 * i, 74, .013, .036, .0006), 1.0, 0), (noise(rng, .09, 240, 1700, .014), .75, 0), (grains(rng, .10, 50, 2200, 12000, .0014, env(.10, [(0, 1), (1, .1)])), .42, .001),
                (wet(rng, .20, 20, a), .42, .010), (wet(rng, .15, 12, env(.15, [(0, 0), (.4, 1), (1, 0)])), .24, .17), (noise(rng, .06, 3500, 14000, .006), .22, 0))
        save("knife_hit_%d" % i, close_room(rng, np.tanh(b * 1.5), .08), -13.0, .8, .06)
    for i in range(4):
        rng = np.random.default_rng(2100 + i)
        # From behind. A hand over the mouth, the blade, a breath that is stopped, the blade
        # out again. No voice: it is meant to be close and quiet.
        a = env(.24, [(0, 1), (.4, .6), (1, 0)])
        stab = mix(.4, (thump(.2, 170 - 6 * i, 66, .014, .040, .001), 1.0, 0), (noise(rng, .08, 220, 1500, .014), .6, 0), (grains(rng, .09, 36, 2200, 10000, .0014, env(.09, [(0, 1), (1, .1)])), .34, .001), (wet(rng, .24, 22, a), .45, .012))
        g = env(.34, [(0, 0), (.18, 1), (.42, .75), (.55, .12), (.75, .22), (1, 0)])
        n = rng.standard_normal(len(g))
        breath = unit(unit(band(n, 430, 620, 2)) + .8 * unit(band(n, 980, 1300, 2)) + .3 * unit(band(n, 1500, 2600, 2))) * g
        out = mix(.3, (wet(rng, .16, 12, env(.16, [(0, 0), (.5, 1), (1, 0)])), .55, 0), (sweep(rng, .14, np.linspace(2400, 5200, int(.14 * SR)), .6, env(.14, [(0, 0), (.6, 1), (1, 0)])), .16, .04), (ring(rng, .22, steel), .014, .13))
        save("knife_kill_%d" % i, close_room(rng, np.tanh(mix(1.15, (rec("foley_cloth_%d" % i), 2.2, 0), (stab, 1.0, .055), (breath, .26, .03), (out, .60, .40 + .03 * i), (rec("foley_cloth_%d" % ((i + 2) % 4)), 1.8, .56)) * 1.3), .08), -15.5, .75, .15)
    for i in range(3):
        rng = np.random.default_rng(2120 + i)
        # Into concrete: the point skids and grit falls. Into steel: it rings.
        a = env(.12, [(0, 1), (1, 0)])
        save("knife_stone_%d" % i, close_room(rng, mix(.55, (tick(rng, 2500 + 230 * i, .012, .3), .9, 0), (thump(.09, 330, 150, .008, .014), .35, 0), (grains(rng, .12, 70, 2500, 14000, .0012, a), .5, .004), (ring(rng, .3, steel), .040, .002), (grains(rng, .38, 26, 3000, 12000, .0010, env(.38, [(0, .6), (1, 0)])), .16, .10)), .10), -18.0, .7, .08)
        save("knife_steel_%d" % i, close_room(rng, mix(.75, (tick(rng, 1700 + 190 * i, .030, .9), .9, 0), (ring(rng, .7, [(880 + 45 * i, .8, .09), (1490, .7, .12), (2630 + 60 * i, .6, .10), (4410, .4, .07), (7130, .25, .05)]), .22, 0), (ring(rng, .4, steel), .05, .001), (sweep(rng, .10, np.linspace(4200, 6800, int(.10 * SR)), .5, env(.10, [(0, 1), (1, 0)])), .22, .004)), .10), -17.0, .7, .12)


# ------------------------------------------------------------------ bodies
def bodies():
    for i in range(5):
        rng = np.random.default_rng(3000 + i)
        # A bullet arriving: a slap and a drop, short, so that a burst stays readable.
        b = mix(.32, (thump(.14, 260 - 12 * i, 92, .009, .024, .0003), 1.0, 0), (noise(rng, .06, 700, 6500, .0065, .0002), .95, 0), (noise(rng, .10, 200, 1200, .018), .5, .001), (wet(rng, .14, 14, env(.14, [(0, 1), (1, 0)])), .34, .008), (grains(rng, .20, 18, 1500, 8000, .0020, env(.20, [(0, 0), (.4, 1), (1, 0)])), .15, .06))
        save("flesh_hit_%d" % i, close_room(rng, np.tanh(b * 1.7), .07), -13.0, .82, .05)
    for i in range(3):
        rng = np.random.default_rng(3020 + i)
        # Nails through the operator's jacket, close to the ear.
        d = .17
        a = env(d, [(0, 0), (.2, 1), (.7, .6), (1, 0)])
        b = mix(.45, (thump(.2, 150, 62, .014, .045), .9, 0), (noise(rng, .08, 300, 2200, .016), .6, 0), (sweep(rng, d, np.linspace(3400, 1500, int(d * SR)), .8, a), .50, .01), (grains(rng, d, 90, 1800, 11000, .0016, a), .55, .01), (rec("foley_cloth_%d" % i), 2.0, .02))
        save("claw_hit_%d" % i, close_room(rng, np.tanh(b * 1.4), .06), -13.5, .8, .06)
        # A body going down by itself: knees, hip and shoulder, an arm.
        b = mix(1.2, (thump(.25, 130, 58, .014, .045), .55, 0), (noise(rng, .15, 180, 1600, .030), .40, 0), (thump(.35, 112 - 5 * i, 44, .018, .075), 1.0, .19 + .03 * i), (noise(rng, .25, 150, 2400, .045), .75, .19 + .03 * i),
                (rec("foley_cloth_%d" % i), 3.2, .17), (thump(.15, 210, 95, .010, .026), .42, .43 + .04 * i), (noise(rng, .08, 500, 5000, .012), .22, .43 + .04 * i), (grains(rng, .4, 26, 1800, 9000, .0016, env(.4, [(0, 1), (1, 0)])), .10, .30), (rec("foley_cloth_3"), 2.0, .55))
        save("body_fall_%d" % i, close_room(rng, np.tanh(b * 1.3), .10), -13.0, .8, .15)
        # The same body let down by hand.
        b = mix(1.0, (rec("foley_cloth_%d" % i), 3.0, 0), (thump(.2, 96, 52, .02, .05, .006), .32, .24), (noise(rng, .2, 140, 900, .05, .008), .25, .23), (rec("foley_cloth_%d" % ((i + 1) % 4)), 2.6, .32), (rec("cloth_raise"), .7, .42))
        save("body_lower_%d" % i, b, -22.0, .5, .15)


# ------------------------------------------------------------------ the infected
def voices():
    """The dry voices get a throat: breath and rasp that open with the voice, and their level."""
    for kind, count, level in (("moan", 10, -14.0), ("alert", 5, -10.0), ("attack", 5, -11.0), ("hurt", 4, -13.0), ("death", 4, -13.0)):
        for i in range(count):
            rng = np.random.default_rng(4000 + 20 * len(kind) + i)
            x = unit(rec("infected_%s_%d" % (kind, i), RAW))
            x = x[:len(x) // 480 * 480]
            n = len(x)
            e = np.sqrt(np.maximum(band(x ** 2, .01, 24, 2), 0))
            e /= e.max()
            pulse = np.maximum(band(x, 60, 420, 2), 0)
            pulse = np.minimum(1.5, pulse / (np.sqrt(np.maximum(band(pulse ** 2, .01, 14, 2), 1e-9)) + .02))
            air = unit(band(rng.standard_normal(n), 1700, 11500, 2)) * e ** .8 * (.30 + .70 * pulse)
            spit = grains(rng, n / SR, int(34 * n / SR), 1800, 9000, .0022, e) * (kind != "moan" or i % 2)
            rasp = unit(band(np.tanh(6 * x) - np.tanh(2 * x), 1300, 7000, 2)) * e
            y = band(x, 78, 9000, 2) + (.17 if kind == "moan" else .24) * air + (.10 if kind == "moan" else .20) * rasp + .10 * spit
            save("infected_%s_%d" % (kind, i), y, level, .85, .10)


# ------------------------------------------------------------------ loops
class Loop:
    """A stereo bed that closes on itself. Everything in it is periodic in its length."""
    def __init__(self, sec, seed):
        self.n, self.sec, self.rng = int(sec * LR), sec, np.random.default_rng(seed)
        self.t = np.arange(self.n) / LR
        self.y = np.zeros((2, self.n))

    def swell(self, slow, depth, power=.7):
        """A slow curve around 1; the same at both ends."""
        r = self.rng
        s = sum(np.sin(TAU * k * self.t / self.sec + r.uniform(0, 6.28)) / k ** power for k in range(1, slow))
        return np.clip(1 + depth * s / np.abs(s).max(), 0, 2)

    def air(self, lo, hi, gain, mod=1.0, order=2, tilt=0.0):
        """Noise. Low down both ears hear the same, high up each its own: a real room."""
        f = np.fft.rfftfreq(self.n, 1 / LR) + 1e-9
        a = 1 / np.sqrt(1 + (lo / f) ** (2 * order)) / np.sqrt(1 + (f / hi) ** (2 * order)) * (f / math.sqrt(lo * hi)) ** tilt
        g = lambda: np.fft.rfft(self.rng.standard_normal(self.n))
        c = 1 / (1 + (f / 420) ** 2)                       # coherence
        m, l, r = g(), g(), g()
        k = [np.fft.irfft(a * (np.sqrt(c) * m + np.sqrt(1 - c) * q), self.n) for q in (l, r)]
        s = math.sqrt((k[0] ** 2).mean())
        self.y += np.stack(k) / s * gain * mod
        return self

    def tone(self, f, gain, mod=1.0, pan=0.0):
        f = round(f * self.sec) / self.sec
        s = np.sin(TAU * f * self.t + self.rng.uniform(0, 6.28)) * gain * mod * 1.414
        self.y += np.stack([s * (1 - pan), s * (1 + pan)])
        return self

    def whistle(self, f0, f1, width, gain, slow=7):
        """Wind that finds a gap: a narrow band that wanders."""
        r = self.rng
        s = self.swell(slow, 1.0, .5) / 2
        f = f0 * (f1 / f0) ** s
        ph = np.cumsum(f) / LR
        ph += (round(ph[-1]) - ph[-1]) * np.arange(self.n) / self.n
        fr = np.fft.fftfreq(self.n, 1 / LR)
        z = np.fft.ifft(np.fft.fft(r.standard_normal(self.n) + 1j * r.standard_normal(self.n)) * np.exp(-(fr / (width * 3)) ** 2))
        x = (z * np.exp(1j * TAU * ph)).real
        p = r.uniform(-.35, .35)
        x = x / math.sqrt((x ** 2).mean()) * gain * (s ** 2.2) * 2
        self.y += np.stack([x * (1 - p), x * (1 + p)])
        return self

    def drop(self, x, at, gain, pan=0.0):
        """One event, laid over the end into the beginning if need be."""
        k = (int(at * LR) + np.arange(len(x))) % self.n
        np.add.at(self.y[0], k, x * gain * (1 - pan))
        np.add.at(self.y[1], k, x * gain * (1 + pan))
        return self

    def save(self, name, rms):
        if name.startswith(GENERATED):
            return
        y = self.y - self.y.mean(1, keepdims=True)
        y *= 10 ** (rms / 20) / math.sqrt((y ** 2).mean())
        with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
            w.setnchannels(2); w.setsampwidth(2); w.setframerate(LR)
            w.writeframes((np.clip(y.T, -.95, .95) * 32767).astype("<i2").tobytes())
        print("BUILT", name, "peak %.2f" % np.abs(y).max())


def low(x):
    """48 kHz piece for a 32 kHz loop."""
    x = band(x, 5, 14000, 6)
    return np.interp(np.arange(int(len(x) * LR / SR)) * SR / LR, np.arange(len(x)), x)


def water(rng, f):
    """One drop into standing water, or onto stone."""
    t = T(.16)
    d = np.sin(TAU * np.cumsum(f * (1 + 5 * np.maximum(0, t - .012))) / SR) * np.exp(-t / .022) * (1 - np.exp(-t / .0015))
    return mix(.2, (noise(rng, .02, 2500, 12000, .0022), .60, 0), (d, .8, .006), (d, .25, .034))


def rooms():
    """Air of the rooms, lengths that never meet those of the existing beds, and small noises."""
    a = Loop(17, 5001)                                       # a duct: air, a slow fan, sheet metal
    m = a.swell(8, .16)
    a.air(90, 420, 1.0, m).air(500, 2600, .42, m).air(3000, 11000, .11, m).tone(47.5, .30).tone(95, .16, a.swell(12, .3)).tone(142.5, .07).air(210, 236, .22, a.swell(20, .7), 4)
    a.save("air_vent_loop", -31)
    a = Loop(23, 5002)                                       # a hall: size, and a transformer somewhere in it
    a.air(38, 170, 1.0, a.swell(6, .22)).air(260, 1500, .30, a.swell(9, .3)).air(2500, 9000, .07)
    for f, g in ((100, .42), (200, .22), (300, .13), (400, .06), (600, .035), (700, .02)):
        a.tone(f, g, a.swell(9, .22), a.rng.uniform(-.2, .2)).tone(f + 2 / 23, g * .5)
    a.save("air_hall_loop", -31)
    a = Loop(19, 5003)                                       # water running somewhere below, and dripping
    a.air(60, 260, .8, a.swell(7, .2)).air(420, 1900, .55, a.swell(14, .30)).air(2200, 8000, .20, a.swell(18, .35))
    for _ in range(210):
        t = T(.05)
        f = a.rng.uniform(420, 1700)
        a.drop(low(np.sin(TAU * f * t * (1 + 6 * t)) * np.exp(-t / a.rng.uniform(.005, .014))), a.rng.uniform(0, 19), .30 * a.rng.uniform(.1, 1), a.rng.uniform(-.6, .6))
    for _ in range(13):
        a.drop(low(close_room(a.rng, water(a.rng, a.rng.uniform(700, 1500)), .35, .9)), a.rng.uniform(0, 19), 1.5 * a.rng.uniform(.3, 1), a.rng.uniform(-.7, .7))
    a.save("air_wet_loop", -31)
    a = Loop(21, 5004)                                       # racks: many small fans, no two alike
    a.air(150, 900, .7, a.swell(6, .08)).air(1200, 6500, .55, a.swell(6, .06)).air(6500, 13000, .13)
    for _ in range(22):
        f = a.rng.choice((186, 233, 310, 412, 620, 930, 1240)) * a.rng.uniform(.97, 1.03)
        a.tone(f, .11 * (400 / max(400, f)) ** .8, a.swell(10, .4), a.rng.uniform(-.7, .7))
    for _ in range(44):
        a.drop(low(tick(a.rng, a.rng.uniform(1700, 2600), .003, .15)), a.rng.choice((3.1, 8.4, 14.0, 17.7)) + a.rng.uniform(0, 1.1), .16 * a.rng.uniform(.3, 1), a.rng.choice((-.6, .1, .5)))
    a.save("air_racks_loop", -31)
    a = Loop(27, 5005)                                       # the core: iron under load, a note that is never quite still
    a.air(34, 120, .9, a.swell(5, .25))
    for f, g in ((50, .55), (100, .60), (150, .22), (200, .26), (300, .15), (450, .08), (600, .06), (850, .035), (1250, .02)):
        a.tone(f, g, a.swell(7, .35), a.rng.uniform(-.25, .25)).tone(f * 1.0032, g * .45, a.swell(11, .5))
    a.air(1800, 7000, .10, a.swell(16, .8))
    for _ in range(60):
        a.drop(low(noise(a.rng, .03, 2500, 14000, .0022)), a.rng.choice((4.2, 5.0, 13.6, 21.9)) + a.rng.exponential(.35), .5 * a.rng.uniform(.05, 1) ** 2, a.rng.uniform(-.8, .8))
    a.save("air_core_loop", -31)
    a = Loop(13, 5006)                                       # an office at night: tubes in the ceiling, a grille
    a.air(110, 700, .8, a.swell(6, .12)).air(900, 5200, .25)
    for f, g in ((100, .20), (200, .12), (300, .11), (500, .07), (700, .05), (1100, .025), (1900, .012)):
        a.tone(f, g, a.swell(14, .25), a.rng.uniform(-.4, .4))
    a.save("air_office_loop", -31)

    hall = lambda rng, x, wet=.45, sec=1.6: close_room(rng, x, wet, sec)
    for i in range(4):
        rng = np.random.default_rng(5100 + i)
        save("life_drip_%d" % i, hall(rng, mix(.7, (water(rng, 620 + 210 * i), 1, 0), (water(rng, 900 + 130 * i), .35, .31 + .04 * i)), .30, 1.1), -22, .6, .3)
        # Steel giving a little: stick and slip through a beam's own notes.
        d = 1.0 + .22 * i
        ph, y = 0., np.zeros(int(d * SR))
        for k in range(len(y)):
            s = k / len(y)
            ph += (16 + (30 + 9 * i) * math.sin(math.pi * s) ** 2) / SR
            if ph >= 1:
                ph -= 1
                y[k] = rng.uniform(.3, 1) * math.sin(math.pi * s) ** 1.5
        h = ring(rng, .22, [(148 + 21 * i, 1, .040), (263 + 17 * i, .9, .034), (447, .7, .026), (811 + 40 * i, .45, .016), (1490, .25, .010), (2700, .12, .006)])
        save("life_creak_%d" % i, hall(rng, np.convolve(y, h)[:len(y)], .40), -21, .6, .4)
    for i in range(3):
        rng = np.random.default_rng(5140 + i)
        save("life_relay_%d" % i, hall(rng, mix(.5, (tick(rng, 1450 + 260 * i, .008, .3), 1, 0), (tick(rng, 2300, .006, .3), .5, .017), (tick(rng, 1250 + 200 * i, .009, .3), .7 * (i != 1), .21 + .06 * i)), .25, .8), -22, .6, .2)
        k = [(tick(rng, 420 + 60 * i, .030, 1.5), 1, 0), (ring(rng, .6, [(196 + 22 * i, 1, .11), (402, .7, .08), (690, .5, .06), (1180, .3, .04)]), .30, 0)]
        k += [(tick(rng, 440 + 60 * i, .026, 1.2), .5, .30 + .1 * i), (tick(rng, 410 + 60 * i, .026, 1.2), .3, .52 + .15 * i)][:i]
        save("life_pipe_%d" % i, hall(rng, mix(1.1, *k), .42), -20, .7, .4)
        # A loose louvre in the draught.
        lay, at = [], 0.
        while at < .8:
            lay.append((tick(rng, rng.uniform(560, 900), .014, .5), rng.uniform(.15, 1) * math.sin(math.pi * min(1, at / .8 + .1)), at))
            at += rng.uniform(.035, .11)
        save("life_vent_%d" % i, hall(rng, mix(1.0, (band(rng.standard_normal(int(.95 * SR)), 180, 1500, 2) * env(.95, [(0, 0), (.4, 1), (1, 0)]), .10, 0), *lay), .30, .9), -24, .5, .3)
        # Dust and grit letting go of a wall.
        save("life_grit_%d" % i, hall(rng, grains(rng, 1.3, 120, 1500, 10000, .0022, env(1.3, [(0, 0), (.08, 1), (.3, .4), (1, 0)])), .22, .8), -26, .5, .3)
        # A disk waking in its rack.
        s = env(1.5, [(0, 0), (.4, 1), (.85, .9), (1, 0)])
        save("life_disk_%d" % i, mix(1.6, (np.sin(TAU * np.cumsum(120 + 300 * env(1.5, [(0, 0), (.5, 1), (1, 1)])) / SR) * s, .20, 0), (band(rng.standard_normal(len(s)), 900, 5000) * s, .10, 0), *[(tick(rng, rng.uniform(1700, 2500), .003, .2), .35 * rng.uniform(.3, 1), at) for at in rng.uniform(.5, 1.4, 12)]), -27, .4, .1)
        # Ice under the building, and frost in its joints.
        crack = np.zeros(int(1.0 * SR))
        for at in np.sort(rng.exponential(.10, 16)):
            c = tick(rng, rng.uniform(900, 3000), .008, .5) * rng.uniform(.1, .8) * math.exp(-at / .25)
            q = int(min(at, .8) * SR)
            crack[q:q + len(c)] += c[:len(crack) - q]
        save("life_ice_%d" % i, hall(rng, mix(1.6, (crack, 1, 0), (thump(.9, 230, 92, .16, .24), .35, .01), (thump(.7, 540, 260, .10, .12), .14, .015)), .40), -20, .7, .5)
    for i in range(2):
        rng = np.random.default_rng(5180 + i)
        e = env(3.6, [(0, 0), (.3, 1), (.55, .7), (1, 0)])           # weight moving, far off
        save("life_rumble_%d" % i, np.tanh(3 * unit(band(rng.standard_normal(len(e)), 34, 130, 2)) * e) + .10 * unit(band(rng.standard_normal(len(e)), 200, 900, 2)) * e ** 2, -23, .5, .5)
    for i in range(3):
        rng = np.random.default_rng(5190 + i)
        d = 2.8 + .5 * i
        e = env(d, [(0, 0), (.35, 1), (.6, .55), (1, 0)])
        save("life_gust_%d" % i, sweep(rng, d, 2 ** env(d, [(0, 8.2), (.38, 10.2 + .2 * i), (1, 8.4)]), .9, e) + .5 * sweep(rng, d, 2 ** env(d, [(0, 11.5), (.4, 12.6), (1, 11.6)]), .7, e ** 2), -22, .6, .5)


# ------------------------------------------------------------------ the storm
def storm():
    a = Loop(25, 6001)                                       # everywhere on the surface level: the building in the wind
    a.air(32, 120, 1.0, a.swell(7, .75)).air(130, 420, .60, a.swell(9, .75)).air(600, 1900, .13, a.swell(11, .85)).whistle(210, 390, 9, .10)
    a.save("wind_storm_loop", -20)
    a = Loop(22, 6002)                                       # at the broken pane: the gap sings, snow ticks on the glass
    a.air(60, 240, .75, a.swell(8, .6)).air(320, 1300, .52, a.swell(10, .7)).air(2600, 9500, .22, a.swell(12, .85))
    a.whistle(520, 980, 14, .26).whistle(880, 1720, 22, .13, 9).whistle(270, 430, 10, .16, 6)
    for _ in range(330):
        a.drop(low(noise(a.rng, .012, 3500, 14000, .0009)), a.rng.uniform(0, 22), .55 * a.rng.uniform(.05, 1) ** 2, a.rng.uniform(-.8, .8))
    a.save("wind_window_loop", -20)
    a = Loop(26, 6003)                                       # outside: full width, snow running over the crust
    a.air(45, 200, .95, a.swell(8, .7)).air(240, 1100, .70, a.swell(11, .75)).air(1300, 4200, .34, a.swell(13, .85)).air(4500, 13000, .24, a.swell(15, .95)).whistle(330, 610, 20, .10)
    a.save("wind_open_loop", -20)
    a = Loop(24, 6004)                                       # behind a wall and a blanket
    a.air(34, 150, 1.0, a.swell(7, .7)).air(160, 460, .30, a.swell(9, .8)).whistle(180, 300, 7, .10).air(900, 3500, .030)
    a.save("wind_inside_loop", -20)


# ------------------------------------------------------------------ machines of the surface
def diesel(rng, phase, load):
    """Six-in-line: phase in firings; load 0..1 along the time."""
    n = len(phase)
    k = np.floor(phase).astype(int)
    d = phase - k
    g = np.array([1, .86, 1.08, .93, 1.04, .90])[k % 6]
    hit = np.exp(-d * 5.0) * (1 - np.exp(-d * 60)) * g
    burn = hit * (1 + .6 * unit(band(rng.standard_normal(n), 60, 1800, 2)))
    y = .9 * band(burn, 38, 230, 2) + .75 * unit(band(burn * rng.standard_normal(n), 180, 1500, 2)) * .35
    knock = np.exp(-d * 34) * g * rng.standard_normal(n)
    y += .16 * unit(band(knock, 1400, 5200, 2)) + .05 * unit(band(knock, 5200, 12000, 2))
    y += .05 * np.sin(TAU * np.cumsum(np.gradient(phase) * SR * 7.2) / SR) * load + .035 * unit(band(rng.standard_normal(n), 2500, 9000, 2)) * load
    return y


def machines():
    rng = np.random.default_rng(7001)
    sec = 5.0
    n = int(sec * SR)
    beats = 210                                              # 42 firings a second, whole engine cycles
    wob = .35 * np.sin(TAU * 3 * np.arange(3 * n) / n) + .2 * np.sin(TAU * 7 * np.arange(3 * n) / n + 1)
    x = diesel(rng, np.arange(3 * n) * beats / n + wob, np.full(3 * n, .6))
    k = int(.4 * SR)                                         # the noise in it does not repeat: cross the ends
    y = x[n:2 * n].copy()
    w = np.sin(np.linspace(0, math.pi / 2, k)) ** 2
    y[:k] = y[:k] * w + x[2 * n:2 * n + k] * (1 - w)
    y = unit(np.tanh(1.4 * unit(y)))
    save("snowcat_loop", y, -15.5, .85, 0)
    # Three tries of the starter, a cough, and it runs up.
    sec = 4.6
    t = T(sec)
    crank = np.clip((1.55 - t) / .06, 0, 1)
    rate = np.where(t < 1.55, 11 + 3.5 * np.sin(TAU * 2.6 * t), 14 + 46 * np.clip((t - 1.55) / .7, 0, 1) ** .6 - 18 * np.clip((t - 2.7) / 1.0, 0, 1))
    ph = np.cumsum(rate) / SR
    run = np.clip((t - 1.5) / .12, 0, 1)
    y = diesel(rng, ph, run) * (.18 + .82 * run)
    motor = np.sin(TAU * np.cumsum(560 + 70 * np.sin(TAU * 2.6 * t)) / SR) + .6 * np.sin(TAU * np.cumsum(1690 + 210 * np.sin(TAU * 2.6 * t)) / SR) + .5 * unit(band(rng.standard_normal(len(t)), 900, 4200))
    y = unit(y) + crank * .11 * motor * (.75 + .25 * np.sin(TAU * 11 * t))
    y = mix(sec, (y, 1, 0), (tick(rng, 700, .03, 1.5), .6, .01), (tick(rng, 1200, .02, .8), .4, 1.56))
    save("snowcat_start", np.tanh(1.3 * y), -13.0, .85, .7)
    # The dish: bearings full of ice. It groans, screams once, and stops against something.
    sec = 3.0
    t = T(sec)
    ph, imp = 0., np.zeros(len(t))
    rate = 13 + 46 * np.exp(-t * .7) + 7 * np.sin(t * 5.1)
    for q in range(len(t)):
        ph += rate[q] / SR
        if ph >= 1:
            ph -= 1
            imp[q] = rng.uniform(.5, 1.2) * (t[q] < 2.05)
    h = ring(rng, .5, [(86, 1, .10), (133, .9, .08), (219, .8, .07), (352, .7, .05), (631, .5, .035), (1120, .35, .022), (1960, .22, .014), (3300, .12, .009)])
    groan = np.convolve(imp, h)[:len(t)]
    f = 1180 + 330 * np.sin(t * 4.2) + 60 * unit(band(rng.standard_normal(len(t)), 2, 30, 2))
    scream = sum(np.sin(TAU * k * np.cumsum(f) / SR) / k ** 1.3 for k in (1, 2, 3, 5)) * np.clip((t - .5) / .4, 0, 1) * np.clip((2.02 - t) / .15, 0, 1) * (.5 + .5 * unit(band(rng.standard_normal(len(t)), 8, 70, 2)))
    y = mix(sec, (unit(groan), 1, 0), (scream, .11, 0), (grains(rng, 2.0, 200, 1500, 9000, .003, env(2.0, [(0, .3), (.8, 1), (1, .2)])), .22, .02), (thump(.6, 120, 46, .03, .14), 1.5, 2.06), (tick(rng, 380, .06, 1.6), 1.1, 2.06), (ring(rng, .9, [(91, 1, .3), (187, .8, .25), (402, .5, .18), (880, .3, .1)]), .30, 2.06))
    save("dish_jam", close_room(rng, np.tanh(1.5 * y), .25, .9), -9.0, .85, .3)


# ------------------------------------------------------------------ variants
def variants():
    """Sounds that come many times a minute and had one recording: three more of each, a
    little larger or smaller, brighter or darker, with their inner parts moved."""
    for name in ("robot_hit", "robot_weakpoint", "robot_zap", "robot_death", "ricochet", "player_hurt", "tesla_shot"):
        x = rec(name)
        for i, (k, tilt, late) in enumerate(((.93, -.12, .004), (1.06, .10, .0), (.985, .22, .007))):
            g = np.arange(int(len(x) / k)) * k
            y = np.interp(g, np.arange(len(x)), x)
            hi = band(y, 2200, 24000, 2)
            y = (y - hi) + (1 + tilt) * np.concatenate([np.zeros(int(late * SR)), hi])[:len(y)]
            save("%s_%d" % (name, i), y, loud(x), max(.3, np.abs(x).max()), .04)


for g in ONLY or ["guns", "knife", "bodies", "voices", "rooms", "storm", "machines", "variants"]:
    globals()[g]()
