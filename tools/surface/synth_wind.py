# Superseded: the game's files come from tools/audio/build_premium.py (group storm).
# The storm over the surface station: the bed heard everywhere, and the wind at the
# broken pane of the gallery. Pure Python standard library, deterministic; original
# first-party work, no recordings. Both files loop without a seam.
#
#   python -I tools/surface/synth_wind.py assets/audio
import math, random, struct, sys, wave
from multiprocessing import Pool

SR, SEC, FADE = 44100, 16.0, 2.0
OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/audio"


def swell(seed, slow, rough):
    """A slow, uneven curve 0..1 that is the same at both ends of the loop."""
    r = random.Random(seed)
    parts = [(k, r.uniform(0, 6.283), 1.0 / k ** rough) for k in range(1, slow)]
    top = sum(a for _, _, a in parts)
    return lambda t: 0.5 + 0.5 * sum(a * math.sin(6.28318 * k * t / SEC + p) for k, p, a in parts) / top * 1.6


def bands(seed, spec):
    """Noise through moving resonators. spec: (gust, low Hz, high Hz, width, gain)."""
    r, n, m = random.Random(seed), int((SEC + FADE) * SR), int(SEC * SR)
    out = [0.0] * n
    for gust, lo, hi, width, gain in spec:
        a = b = c1 = c2 = g = 0.0
        for i in range(n):
            if i % 64 == 0:
                u = min(1.0, max(0.0, gust(i / SR)))
                f = lo * (hi / lo) ** u
                q = math.exp(-math.pi * f * width / SR)
                c1, c2, g = 2 * q * math.cos(6.28318 * f / SR), q * q, gain * (1 - q) * (0.18 + 0.82 * u * u)
            y = g * r.uniform(-1, 1) + c1 * a - c2 * b
            b, a = a, y
            out[i] += y
    k = int(FADE * SR)
    for i in range(k):                                    # the end runs over into the beginning
        w = i / k
        out[i] = out[i] * math.sqrt(w) + out[m + i] * math.sqrt(1 - w)
    return out[:m]


def make(job):
    name, peak = job
    if name == "wind_storm_loop":
        x = bands(3, [(swell(1, 6, .8), 60, 150, 1.1, 1.0), (swell(2, 8, .7), 170, 420, .7, .55), (swell(5, 9, .6), 700, 1300, .9, .10)])
    else:
        x = bands(7, [(swell(11, 7, .6), 90, 210, .9, .6), (swell(12, 9, .5), 330, 760, .16, .34), (swell(13, 11, .5), 620, 1240, .07, .16), (swell(14, 9, .6), 1600, 3400, .8, .34)])
    top = max(abs(v) for v in x)
    with wave.open("%s/%s.wav" % (OUT, name), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(v / top * peak * 32767)) for v in x))
    rms = math.sqrt(sum(v * v for v in x) / len(x)) / top * peak
    return "%s: %.1f s, rms %.1f dB, seam %.4f" % (name, len(x) / SR, 20 * math.log10(rms), abs(x[0] - x[-1]) / top)


if __name__ == "__main__":
    with Pool(2) as p:
        print("\n".join(p.map(make, [("wind_storm_loop", .8), ("wind_window_loop", .8)])))
