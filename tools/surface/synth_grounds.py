# Only the steps in snow are still used from here: the snowcat and the dish come from
# tools/audio/build_premium.py (group machines).
# Sounds of the roof and the yard: steps in snow, the snowcat, the dish freezing fast.
# Pure Python standard library, deterministic; original first-party work, no recordings.
#
#   python -I tools/surface/synth_grounds.py assets/audio
import math, random, struct, sys, wave
from multiprocessing import Pool

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/audio"


class Res:
    def __init__(self):
        self.a = self.b = 0.0

    def run(self, x, f, bw):
        r = math.exp(-math.pi * bw / SR)
        y = (1 - r) * x + 2 * r * math.cos(6.28318 * f / SR) * self.a - r * r * self.b
        self.b, self.a = self.a, y
        return y


def step(k):
    """Dry snow giving way: many small breaks, first under the heel, then the sole."""
    r = random.Random(40 + k)
    n = int(.36 * SR)
    lo, mid, hi = Res(), Res(), Res()
    out, grain = [], 0.0
    f = r.uniform(.92, 1.08)
    for i in range(n):
        t = i / SR
        load = math.exp(-((t - .06) / .035) ** 2) + .75 * math.exp(-((t - .17 - .01 * k) / .05) ** 2)
        if r.random() < load * 1400 / SR:
            grain = r.uniform(.5, 1.6)
        grain *= .985
        x = r.uniform(-1, 1) * (grain * .9 + load * .25)
        out.append(lo.run(x, 260 * f, 240) * 1.7 * load + mid.run(x, 1150 * f, 900) * 1.3 + hi.run(x, 3300 * f, 2600) * .55)
    return out


def soft(x):
    """Peaks rounded off, not flattened."""
    k = .55 / math.sqrt(sum(v * v for v in x) / len(x))
    return [math.tanh(v * k) for v in x]


def engine(sec, start=False, loop=True):
    """A diesel at a cold idle: uneven firing, block, exhaust, a rattling plate."""
    r = random.Random(77)
    n = int(sec * SR)
    beats = round(sec * 13.0) * 4                 # whole engine cycles in the loop
    block, pipe, plate, whine = Res(), Res(), Res(), Res()
    gain = [r.uniform(.8, 1.1) for _ in range(4)]
    out, ph, last, hit = [], 0.0, -1, 0.0
    warm = int(.5 * SR) if loop else 0
    for i in range(-warm, n):
        t = i / SR
        if start:                                 # the starter turns it over, then it catches
            u = min(1.0, max(0.0, (t - 1.5) / .9))
            rate = 9 + 3 * math.sin(t * 11) if t < 1.5 else 20 + 45 * math.sin(min(1.0, (t - 1.5) / 1.1) * 1.9)
            amp = .35 if t < 1.5 else .4 + .6 * u
            ph += rate / SR
        else:
            ph, amp = (i % n) / n * beats, 1.0
        k = int(math.floor(ph))
        if k != last:
            last, hit = k, gain[k % 4] * (1 + .12 * math.sin(k * 1.7))
        d = ph - math.floor(ph)
        x = hit * math.exp(-d * 7) * (1 + .5 * r.uniform(-1, 1))
        y = block.run(x, 62, 40) * 2.2 + pipe.run(x, 118, 60) * 1.2 + plate.run(x * r.uniform(-1, 1), 910, 160) * .6 + r.uniform(-1, 1) * .012
        if start and t < 1.5:
            y += whine.run(r.uniform(-1, 1), 640 + 60 * math.sin(t * 22), 30) * .9
        if start:
            y *= amp * min(1.0, max(0.0, (sec - t) / .8)) * min(1.0, max(0.0, t / .02))
        if i >= 0:
            out.append(y)
    return soft(out)


def jam():
    """Steel under load, slipping and catching, then a bang as it stops."""
    r = random.Random(5)
    n = int(3.0 * SR)
    modes = [(83, 9, 1.0), (131, 12, .8), (217, 14, .7), (349, 18, .5), (622, 26, .3), (1240, 60, .16)]
    rs = [Res() for _ in modes]
    out, ph, push = [], 0.0, 0.0
    for i in range(n):
        t = i / SR
        rate = 34 * math.exp(-t * .55) + 6 * math.sin(t * 5.3)
        ph += max(3.0, rate) / SR
        if ph >= 1:
            ph -= 1
            push = r.uniform(.6, 1.2) * (1 if t < 2.0 else 0)
        if i == int(2.05 * SR):
            push = 9.0
        push *= .9965
        x = push * r.uniform(-1, 1)
        bend = 1 + .05 * math.sin(t * 2.1)
        out.append(sum(q.run(x, f * bend, b) * g for q, (f, b, g) in zip(rs, modes)) * min(1, t / .05) * min(1, (3.0 - t) / .4))
    return soft(out)


def make(job):
    name, level = job                             # level: loudness (dB), as far as the peaks allow
    x = step(int(name[-1])) if name.startswith("step") else engine(4.0) if name == "snowcat_loop" else engine(4.6, True, False) if name == "snowcat_start" else jam()
    top = max(abs(v) for v in x)
    peak = min(.9, 10 ** (level / 20) * top / math.sqrt(sum(v * v for v in x) / len(x)))
    with wave.open("%s/%s.wav" % (OUT, name), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(v / top * peak * 32767)) for v in x))
    return "%-15s %.2f s  rms %.1f dB  ends %.3f %.3f" % (name, len(x) / SR, 20 * math.log10(math.sqrt(sum(v * v for v in x) / len(x)) / top * peak), x[0] / top, x[-1] / top)


if __name__ == "__main__":
    with Pool(4) as p:
        print("\n".join(p.map(make, [("step_snow_%d" % k, -26) for k in range(5)] + [("snowcat_loop", -15), ("snowcat_start", -15), ("dish_jam", -14)])))
