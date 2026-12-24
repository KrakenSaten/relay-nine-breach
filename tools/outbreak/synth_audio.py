# SILENT OUTBREAK sounds: the dry voices of the infected and their steps. The knife, the
# suppressor and the finish of these voices are in tools/audio/build_premium.py.
# Pure Python standard library, deterministic (seeded); original first-party work,
# no recordings. Run: python -I tools/outbreak/synth_audio.py <scratch folder>
#
# The voices are a source-filter model: a rough, unsteady glottal pulse plus breath
# noise, through three moving formants and a little throat distortion.
import math, os, random, struct, sys, wave
from multiprocessing import Pool

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/audio"


def curve(pts, t):
    if t <= pts[0][0]:
        return pts[0][1]
    for (a, va), (b, vb) in zip(pts, pts[1:]):
        if t <= b:
            k = (t - a) / (b - a)
            k = k * k * (3 - 2 * k)
            return va + (vb - va) * k
    return pts[-1][1]


class Res:
    """Two-pole resonator with a movable centre."""
    def __init__(self):
        self.a = self.b = 0.0

    def run(self, x, f, bw):
        r = math.exp(-math.pi * bw / SR)
        c = 2 * r * math.cos(2 * math.pi * f / SR)
        y = (1 - r) * x + c * self.a - r * r * self.b
        self.b, self.a = self.a, y
        return y


def voice(sec, pitch, amp, f1, f2, f3, breath, rough, seed, drive=2.2, fry=0.0):
    rnd = random.Random(seed)
    n = int(sec * SR)
    ph = 0.0
    jit = jt = 0.0
    r1, r2, r3 = Res(), Res(), Res()
    out, lp, shim = [], 0.0, 1.0
    drop = 0
    for i in range(n):
        t = i / n
        if i % 180 == 0:
            jt = rnd.uniform(-1, 1)
        jit += (jt - jit) * 0.004
        f = curve(pitch, t) * (1 + rough * jit)
        ph += f / SR
        if ph >= 1:
            ph -= 1
            shim = 1 + rnd.uniform(-rough, rough) * 1.6
            drop = 1 if rnd.random() < fry else 0      # missing pulses: creak
        # Glottal pulse: slow opening, abrupt closing
        g = (ph / 0.6) ** 2 * (3 - 2 * ph / 0.6) if ph < 0.6 else (max(0.0, 1 - (ph - 0.6) / 0.12) if ph < 0.72 else 0.0)
        g = (g - 0.42) * shim * (0.25 if drop else 1.0)
        w = rnd.uniform(-1, 1)
        lp += (w - lp) * 0.35
        b = curve(breath, t)
        x = g * (1 - b) + lp * b * (0.5 + 0.9 * g if b < 0.8 else 1.0)
        y = 1.0 * r1.run(x, curve(f1, t), 90) + 0.75 * r2.run(x, curve(f2, t), 130) + 0.35 * r3.run(x, curve(f3, t), 220) + 0.03 * x
        out.append(math.tanh(y * drive * 6) * curve(amp, t))
    return out


def room(x, wet=0.16, tail=0.35):
    """A short, dark early reflection pattern, so the voice is not heard in a void."""
    x = x + [0.0] * int(tail * SR)
    y = x[:]
    for d, g in ((0.011, 0.5), (0.019, 0.42), (0.031, 0.33), (0.047, 0.25), (0.071, 0.18), (0.103, 0.12)):
        k = int(d * SR)
        s = 0.0
        for i in range(k, len(x)):
            s += (x[i - k] - s) * 0.3
            y[i] += s * g * wet * 3
    return y


def noise_burst(sec, fc_pts, q, env, seed):
    rnd = random.Random(seed)
    n = int(sec * SR)
    r = Res()
    return [r.run(rnd.uniform(-1, 1), curve(fc_pts, i / n), curve(q, i / n)) * curve(env, i / n) for i in range(n)]


def mix(*tr):
    n = max(int(o * SR) + len(t) for t, _, o in tr)
    y = [0.0] * n
    for t, g, o in tr:
        k = int(o * SR)
        m = max(1e-9, max(abs(v) for v in t))
        for i, v in enumerate(t):
            y[i + k] += v / m * g
    return y


def ring(sec, partials, seed):
    rnd = random.Random(seed)
    n = int(sec * SR)
    p = [(f, a, d, rnd.uniform(0, math.tau)) for f, a, d in partials]
    return [sum(a * math.sin(math.tau * f * i / SR + ph) * math.exp(-i / SR / d) for f, a, d, ph in p) for i in range(n)]


def write(name, x, peak=0.85):
    dc = sum(x) / len(x)
    x = [v - dc for v in x]
    m = max(1e-9, max(abs(v) for v in x))
    n = int(0.012 * SR)
    f = int(0.004 * SR)
    for i in range(n):
        x[-1 - i] *= i / n
    for i in range(f):
        x[i] *= i / f
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(v / m * peak * 32767)) for v in x))


def moan(i):
    rnd = random.Random(100 + i)
    p = rnd.uniform(68, 92)
    s = rnd.uniform(1.7, 2.6)
    o = rnd.uniform(380, 520)
    write("infected_moan_%d" % i, room(voice(s, [(0, p * 0.9), (0.3, p * 1.12), (0.7, p), (1, p * 0.72)], [(0, 0), (0.18, 0.8), (0.5, 1), (0.8, 0.55), (1, 0)],
          [(0, 300), (0.4, o), (1, 320)], [(0, 850), (0.45, 1050), (1, 760)], [(0, 2300), (1, 2150)], [(0, 0.5), (0.3, 0.25), (1, 0.6)], 0.16, 100 + i, 2.0, 0.22)), 0.8)


def alert(i):
    p = (128, 150, 112)[i]
    write("infected_alert_%d" % i, room(voice(1.25, [(0, p * 0.7), (0.22, p * 1.75), (0.6, p * 1.45), (1, p * 0.8)], [(0, 0), (0.07, 0.9), (0.45, 1), (0.8, 0.6), (1, 0)],
          [(0, 420), (0.25, 780), (1, 480)], [(0, 1100), (0.3, 1420), (1, 1000)], [(0, 2500), (1, 2400)], [(0, 0.35), (0.4, 0.3), (1, 0.6)], 0.24, 200 + i, 3.4, 0.12)), 0.9)


def attack(i):
    p = (140, 118, 160)[i]
    write("infected_attack_%d" % i, room(voice(0.72, [(0, p), (0.3, p * 1.6), (1, p * 0.9)], [(0, 0), (0.08, 1), (0.5, 0.95), (1, 0)],
          [(0, 520), (0.3, 860), (1, 560)], [(0, 1200), (0.4, 1550), (1, 1150)], [(0, 2600), (1, 2500)], [(0, 0.45), (0.5, 0.35), (1, 0.7)], 0.3, 300 + i, 4.0, 0.1)), 0.9)


def hurt(i):
    p = (120, 104)[i]
    write("infected_hurt_%d" % i, room(voice(0.45, [(0, p * 1.5), (1, p * 0.8)], [(0, 0), (0.06, 1), (0.4, 0.7), (1, 0)],
          [(0, 700), (1, 430)], [(0, 1350), (1, 950)], [(0, 2500), (1, 2300)], [(0, 0.4), (1, 0.7)], 0.26, 400 + i, 3.0, 0.15)), 0.8)


def death(i):
    p = (96, 82)[i]
    v = voice(1.5, [(0, p * 1.3), (0.2, p), (1, p * 0.45)], [(0, 0), (0.05, 0.9), (0.35, 0.6), (0.7, 0.3), (1, 0)],
              [(0, 560), (1, 300)], [(0, 1100), (1, 720)], [(0, 2300), (1, 2000)], [(0, 0.45), (0.5, 0.65), (1, 0.95)], 0.22, 500 + i, 2.2, 0.35)
    thud = noise_burst(0.35, [(0, 130), (1, 70)], [(0, 90), (1, 60)], [(0, 0), (0.02, 1), (0.3, 0.3), (1, 0)], 510 + i)
    write("infected_death_%d" % i, room(mix((v, 0.8, 0), (thud, 0.9, 0.62))), 0.85)


def shuffle(i):
    """A dragged boot."""
    a = noise_burst(0.42, [(0, 420 + 60 * i), (0.6, 620), (1, 380)], [(0, 500), (1, 600)], [(0, 0), (0.25, 0.7), (0.6, 1), (1, 0)], 950 + i)
    b = noise_burst(0.1, [(0, 180), (1, 100)], [(0, 120), (1, 90)], [(0, 0), (0.08, 1), (1, 0)], 960 + i)
    write("infected_step_%d" % i, mix((a, 0.45, 0), (b, 0.8, 0.3)), 0.6)


def layered(sec, p, amp, f1, f2, breath, rough, seed, drive):
    """Two throats in one: the voice, and an octave under it a slow, breaking creak."""
    a = voice(sec, [(x, v * p) for x, v in ((0, .85), (.25, 1.2), (.65, 1.0), (1, .62))], amp, f1, f2, [(0, 2350), (1, 2100)], breath, rough, seed, drive, 0.12)
    b = voice(sec, [(0, p * .52), (.4, p * .46), (1, p * .33)], [(x, v * .9) for x, v in amp], [(x, v * .72) for x, v in f1], [(x, v * .8) for x, v in f2], [(0, 1900), (1, 1700)], [(0, .2), (1, .45)], 0.34, seed + 1, 3.0, 0.4)
    wet = noise_burst(sec, [(0, 1400), (.5, 2300), (1, 1100)], [(0, 300), (1, 260)], [(x, v * (.4 + .6 * (i % 2))) for i, (x, v) in enumerate(amp)], seed + 2)
    return mix((a, 0.75, 0), (b, 0.8, 0.02), (wet, 0.10, 0.03))


def moan_deep(i):
    rnd = random.Random(1300 + i)
    s, o = rnd.uniform(2.2, 3.2), rnd.uniform(340, 470)
    write("infected_moan_%d" % (6 + i), room(layered(s, rnd.uniform(74, 98), [(0, 0), (0.2, 0.7), (0.45, 1), (0.6, 0.55), (0.75, 0.8), (1, 0)], [(0, 280), (0.45, o), (1, 300)], [(0, 820), (0.5, 1080), (1, 720)],
          [(0, 0.55), (0.3, 0.25), (1, 0.7)], 0.2, 1300 + i * 7, 2.4), 0.2, 0.5), 0.82)


def alert_deep(i):
    write("infected_alert_%d" % (3 + i), room(layered(1.5, (132, 118)[i], [(0, 0), (0.06, 1), (0.4, 0.9), (0.7, 0.7), (1, 0)], [(0, 440), (0.25, 820), (1, 430)], [(0, 1120), (0.3, 1480), (1, 960)],
          [(0, 0.3), (0.5, 0.35), (1, 0.7)], 0.28, 1400 + i * 7, 4.2), 0.2, 0.5), 0.92)


def attack_deep(i):
    write("infected_attack_%d" % (3 + i), room(layered(0.8, (150, 126)[i], [(0, 0), (0.07, 1), (0.55, 0.9), (1, 0)], [(0, 540), (0.3, 900), (1, 520)], [(0, 1220), (0.4, 1600), (1, 1100)],
          [(0, 0.4), (0.5, 0.3), (1, 0.7)], 0.32, 1500 + i * 7, 4.6)), 0.92)


def hurt_deep(i):
    write("infected_hurt_%d" % (2 + i), room(layered(0.55, (128, 110)[i], [(0, 0), (0.05, 1), (0.4, 0.6), (1, 0)], [(0, 720), (1, 400)], [(0, 1380), (1, 900)], [(0, 0.4), (1, 0.75)], 0.28, 1600 + i * 7, 3.4)), 0.84)


def death_deep(i):
    v = layered(1.9, (102, 88)[i], [(0, 0), (0.04, 1), (0.3, 0.6), (0.5, 0.35), (0.62, 0.45), (1, 0)], [(0, 580), (1, 270)], [(0, 1120), (1, 680)], [(0, 0.45), (0.5, 0.7), (1, 0.97)], 0.26, 1700 + i * 7, 2.6)
    thud = noise_burst(0.4, [(0, 120), (1, 62)], [(0, 90), (1, 60)], [(0, 0), (0.02, 1), (0.3, 0.3), (1, 0)], 1710 + i)
    write("infected_death_%d" % (2 + i), room(mix((v, 0.8, 0), (thud, 1.0, 0.70), (thud, 0.4, 0.93)), 0.2, 0.5), 0.88)


DEEP = [(moan_deep, 4), (alert_deep, 2), (attack_deep, 2), (hurt_deep, 2), (death_deep, 2)]
JOBS = [(moan, 6), (alert, 3), (attack, 3), (hurt, 2), (death, 2), (shuffle, 4)]
JOBS = DEEP if "--deep" in sys.argv else JOBS + DEEP


def run(job):
    job[0](job[1])


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    with Pool(max(1, min(6, (os.cpu_count() or 2) // 2))) as p:
        p.map(run, [(f, i) for f, n in JOBS for i in range(n)])
    print("written:", sum(n for _, n in JOBS))
