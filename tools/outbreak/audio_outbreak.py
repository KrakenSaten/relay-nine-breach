"""SILENT OUTBREAK audio for Relay Nine: BREACH - infected voices, survival foley, ambience beds.

    python -I tools/outbreak/audio_outbreak.py            # everything: so_*.wav, docs, preview mp3
    python -I tools/outbreak/audio_outbreak.py so_moan    # only the named families (no doc / preview)

Writes assets/audio/so_*.wav, docs/SOURCES_AUDIO_OUTBREAK.md and staging/outbreak_audio_preview.mp3.
numpy + the ffmpeg binary (decoding CC0 recordings from staging/audio/raw/<id>/, mp3 encoding).
Deterministic: every random stream is a seeded numpy Generator.  Voices are source-filter (formant)
synthesis; see voice() and the 'Voice synthesis' section of the generated doc.
"""
import json, math, os, re, subprocess, sys, wave

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
RAW, OUT = os.path.join(ROOT, "staging", "audio", "raw"), os.path.join(ROOT, "assets", "audio")
DOC = os.path.join(ROOT, "docs", "SOURCES_AUDIO_OUTBREAK.md")
PREVIEW = os.path.join(ROOT, "staging", "outbreak_audio_preview.mp3")
SR = 48000
def N(s): return int(round(s * SR))
def db(v): return 10.0 ** (v / 20.0)
def todb(v): return 20.0 * math.log10(max(float(v), 1e-12))
def tt(n): return np.arange(n) / SR
def RNG(s): return np.random.default_rng(s)
def rms(x): return float(np.sqrt(np.mean(np.square(x)))) + 1e-12
def unit(x): return x / max(float(np.abs(x).max()), 1e-12)
def family(name): return re.sub(r"_\d+$", "", name)
def mono_mix(x): return x.mean(0) if x.ndim == 2 else x

# ---- provenance + recordings ----------------------------------------------------------------------
PROV, CUR, _DEC = {}, [None], {}
KR, RD1 = ("oga_kenney_rpg", "x/RPGsounds_Kenney/OGG/"), ("oga_100_sfx_rubberduck", "x/100-CC0-SFX_0/")
RD2, RMW = ("oga_100_sfx2_rubberduck", "x/sfx_100_v2/sfx100v2_"), ("oga_100_metal_wood_rubberduck", "x/100-CC0-wood-metal-SFX/")
R75, CLANG = ("oga_75_breaking_rubberduck", "x/sfx_breaking_and_falling/bfh1_"), ("oga_metal_clangs_bart", "x/clangs/clang - Marker #")
DOOR = ("oga_door_set_qubodup", "x/qubodup-DoorSet/qubodup-DoorSet/flac/qubodup-")
WS, JIG = ("oga_workshop_bart", "x/workshop/workshop/workshop - "), ("oga_door_lock_cough_e", "x/DoorLockSounds/DoorLockSounds/")
FANT = ("oga_fantozzi_steps", "x/Fantozzi-footsteps/Fantozzi-footsteps/flac/Fantozzi-")
CLK = ("oga_10_clicks_switches", "x/10_clicks_and_switches/10 Clicks and Switches/click.")
MIMP, THIM = ("oga_metal_impact_bmaczero", ""), ("oga_metal_steps_thimras", "x/metal_steps_48k24b/metal_steps_")
def load(src, rel, t0=0.0, dur=None, speed=1.0):
    """Decode part of a CC0 recording to 48 kHz mono float (speed != 1: varispeed); records provenance."""
    path = os.path.join(RAW, src, *rel.split("/"))
    if not os.path.isfile(path):
        raise FileNotFoundError(path)
    if CUR[0] and (src, rel) not in PROV[CUR[0]]["sources"]:
        PROV[CUR[0]]["sources"].append((src, rel))
    key = (path, t0, dur, speed)
    if key not in _DEC:
        cmd = ["ffmpeg", "-v", "error"] + (["-ss", "%.4f" % t0] if t0 else []) + (["-t", "%.4f" % dur] if dur else [])
        r = subprocess.run(cmd + ["-i", path, "-ac", "1", "-ar", str(int(round(SR / speed))), "-f", "f32le", "pipe:1"], capture_output=True, check=True)
        _DEC[key] = np.frombuffer(r.stdout[: len(r.stdout) // 4 * 4], dtype=np.float32).astype(np.float64)
    return _DEC[key].copy()
def rec(pair, name, t0=0.0, dur=None, speed=1.0, hpf=None, lpf=None, snapdb=-24.0, length=None):
    """Recording layer: onset-trimmed, band-limited, unit peak, short fades."""
    x = load(pair[0], pair[1] + name, t0, dur, speed)
    if snapdb is not None:
        x = x[max(0, int(np.argmax(np.abs(x) > np.abs(x).max() * db(snapdb))) - N(0.002)):]
    x = x[: N(length)] if length else x
    x = hp(x, hpf) if hpf else x
    x = lp4(x, lpf) if lpf else x
    return unit(fade(x, 0.001, min(0.03, len(x) / SR * 0.3)))

# ---- DSP (RBJ biquads evaluated in the frequency domain; circ=True: steady-state periodic) ---------
def _H(kind, f, q, g, w):
    w0 = 2 * math.pi * min(max(f, 5.0), SR * 0.49) / SR
    cs, sn = math.cos(w0), math.sin(w0)
    al, A = sn / (2 * q), 10 ** (g / 40)
    if kind == "lp":
        b, a = ((1 - cs) / 2, 1 - cs, (1 - cs) / 2), (1 + al, -2 * cs, 1 - al)
    elif kind == "hp":
        b, a = ((1 + cs) / 2, -(1 + cs), (1 + cs) / 2), (1 + al, -2 * cs, 1 - al)
    elif kind == "bp":
        b, a = (al, 0.0, -al), (1 + al, -2 * cs, 1 - al)
    elif kind == "pk":
        b, a = (1 + al * A, -2 * cs, 1 - al * A), (1 + al / A, -2 * cs, 1 - al / A)
    else:  # high shelf
        s2 = 2 * math.sqrt(A) * al
        b = (A * ((A + 1) + (A - 1) * cs + s2), -2 * A * ((A - 1) + (A + 1) * cs), A * ((A + 1) + (A - 1) * cs - s2))
        a = ((A + 1) - (A - 1) * cs + s2, 2 * ((A - 1) - (A + 1) * cs), (A + 1) - (A - 1) * cs - s2)
    z = np.exp(-1j * w)
    return (b[0] + b[1] * z + b[2] * z * z) / (a[0] + a[1] * z + a[2] * z * z)
def filt(x, *specs, circ=False):
    n = x.shape[-1]
    nfft = n if circ else 1 << int(math.ceil(math.log2(n + N(0.35))))
    X = np.fft.rfft(x, nfft)
    w = 2 * math.pi * np.arange(X.shape[-1]) / nfft
    for s in specs:
        X = X * _H(s[0], s[1], s[2] if len(s) > 2 else 0.7071, s[3] if len(s) > 3 else 0.0, w)
    return np.fft.irfft(X, nfft)[..., :n]
def hp(x, f, circ=False): return filt(x, ("hp", f), circ=circ)
def lp(x, f, circ=False): return filt(x, ("lp", f), circ=circ)
def lp4(x, f, circ=False): return filt(x, ("lp", f, 0.5412), ("lp", f, 1.3066), circ=circ)
def band(x, lo, hi, circ=False): return filt(x, ("hp", lo, 0.5412), ("hp", lo, 1.3066), ("lp", hi, 0.5412), ("lp", hi, 1.3066), circ=circ)
def fftconv(a, b): return np.fft.irfft(np.fft.rfft(a, 1 << int(math.ceil(math.log2(a.shape[-1] + b.shape[-1])))) * np.fft.rfft(b, 1 << int(math.ceil(math.log2(a.shape[-1] + b.shape[-1])))))[..., :a.shape[-1] + b.shape[-1] - 1]
def cconv(x, ir): return np.fft.irfft(np.fft.rfft(x, x.shape[-1]) * np.fft.rfft(ir[..., :x.shape[-1]], x.shape[-1]), x.shape[-1])
def fade(x, fin=0.0, fout=0.0):
    y = np.array(x, dtype=np.float64, copy=True)
    a, b = min(N(fin), y.shape[-1]), min(N(fout), y.shape[-1])
    if a > 0:
        y[..., :a] *= np.linspace(0.0, 1.0, a, endpoint=False)
    if b > 0:
        y[..., -b:] *= 0.5 * (1 + np.cos(np.linspace(0.0, math.pi, b)))
    return y
def smooth(rng, n, rate):
    """Smooth random modulator: unit-variance points every 1/rate s, smoothstep-interpolated."""
    p = rng.standard_normal(int(n / SR * rate) + 3)
    idx = np.arange(n) * rate / SR
    i0 = idx.astype(int)
    s = (idx - i0) ** 2 * (3 - 2 * (idx - i0))
    return p[i0] * (1 - s) + p[i0 + 1] * s
def ctr(t, p):
    """Contour at times t: scalar, or [(t_sec, value), ...] linearly interpolated."""
    if np.isscalar(p):
        return np.full(len(t), float(p))
    ts, vs = zip(*sorted(p, key=lambda q: q[0]))
    return np.interp(t, ts, vs)
def C(n, p): return ctr(tt(n), p)
def segs(lst, base=0.0):
    """Contour points from segments (t0, t1, peak, attack_frac, release_frac)."""
    pts = [(0.0, base)]
    for t0, t1, pk, a, r in lst:
        d = max(t1 - t0, 1e-3)
        pts += [(t0, base), (t0 + a * d, pk), (t1 - r * d + 1e-5, pk), (t1 + 2e-5, base)]
    return pts + [(1e3, base)]
def place(dst, src, t, g=1.0, circ=False):
    """Mix src into dst at time t (circ=True wraps the tail around the loop)."""
    i, m, L = N(t), src.shape[-1], dst.shape[-1]
    if circ:
        dst[..., (i + np.arange(min(m, L))) % L] += g * src[..., :min(m, L)]
    elif min(m, L - i) > 0:
        dst[..., i:i + min(m, L - i)] += g * src[..., :min(m, L - i)]
    return dst
def pan(x, p, itd=0.0003):
    """Mono loop -> stereo: equal-power gains plus a small circular interaural delay (coherent bass)."""
    a, d = (p + 1) * math.pi / 4, N(abs(p) * itd)
    l, r = math.cos(a) * x, math.sin(a) * x
    return np.stack([np.roll(l, d), r] if p > 0 else [l, np.roll(r, d)])
def make_ir(seed, rt, dur, pre=0.012, er=10, er_span=0.07):
    """Stereo room IR: early taps + noise tail with frequency-dependent decay.  The tail below ~250 Hz
    is the same noise in both channels (coherent bass, see tools/m2/audio_m44.py)."""
    r, n = RNG(seed), N(dur)
    t, low, out = tt(n), r.standard_normal(n), np.zeros((2, n))
    for ch in range(2):
        z, y = r.standard_normal(n), np.zeros(n)
        for lo, hi, fac in ((20, 250, 1.15), (250, 1000, 1.0), (1000, 4000, 0.72), (4000, 16000, 0.4)):
            y += band(low if lo < 200 else z, lo, hi) * np.exp(-6.91 * t / (rt * fac))
        y *= 1 - np.exp(-t / 0.012)
        y[: N(pre)] = 0
        y /= np.abs(y).max()
        for _ in range(er):
            y[N(pre + r.uniform(0, er_span))] += r.uniform(0.25, 0.7) * r.choice([-1, 1])
        out[ch] = y
    return out / math.sqrt(float(np.sum(out[0] ** 2)))
def limit(x, ceil_db=-1.0, rel_db_s=300.0, att_db_ms=10.0):
    """Gain-riding peak limiter with look-ahead attack ramps and linear-in-dB release (no waveshaping)."""
    a = np.abs(np.atleast_2d(x)).max(0)
    need = np.maximum(0.0, 20 * np.log10(np.maximum(a, 1e-9)) - ceil_db)
    i, rs, ra = np.arange(len(a), dtype=np.float64), rel_db_s / SR, att_db_ms * 1000 / SR
    g = np.maximum.accumulate(need + i * rs) - i * rs
    g = (np.maximum.accumulate((g - i * ra)[::-1])[::-1]) + i * ra
    return x * 10 ** (-g / 20)

# ---- sound primitives -----------------------------------------------------------------------------
def modal(n, modes, att=0.0003, rng=None):
    """Sum of decaying partials [(f, decay_s, amp)]."""
    t = tt(n)
    ph = rng.uniform(0, 2 * math.pi, len(modes)) if rng is not None else np.zeros(len(modes))
    return sum(a * np.sin(2 * math.pi * f * t + p) * np.exp(-t / d) for (f, d, a), p in zip(modes, ph)) * (1 - np.exp(-t / att))
def thump(n, f0, f1, tauf, decay, att=0.0008):
    t = tt(n)
    return np.sin(2 * math.pi * np.cumsum(f1 + (f0 - f1) * np.exp(-t / tauf)) / SR) * np.exp(-t / decay) * (1 - np.exp(-t / att))
def nburst(n, rng, lo, hi, decay, att=0.0003):
    return band(rng.standard_normal(n), lo, hi) * np.exp(-tt(n) / decay) * (1 - np.exp(-tt(n) / att))
def clicktrain(n, rng, rate, f1=1900.0, f2=3900.0):
    """Wet mouth clicks / saliva crackle: Poisson impulses (rate contour, 1/s) through resonances."""
    hit, x = rng.random(n) < C(n, rate) / SR, np.zeros(n)
    k = int(hit.sum())
    x[hit] = rng.choice([-1.0, 1.0], k) * rng.uniform(0.25, 1.0, k)
    return filt(x, ("bp", f1, 2.5)) + 0.6 * filt(x, ("bp", f2, 3.0)) + 0.2 * hp(x, 2500)
def bubble(f, rise, m):
    d = 0.043 * f + 0.0014 * f ** 1.5  # Minnaert bubble, van den Doel damping, rising chirp
    t = tt(m)
    return np.sin(2 * math.pi * f * (t + rise * d * t * t / 2)) * np.exp(-d * t), d
def bubbles(n, rng, rate, rmin=1.0, rmax=5.0, rise=0.1):
    """Poisson bubbles (rate contour, 1/s), radius log-uniform in [rmin, rmax] mm, f = 3/r kHz."""
    out = np.zeros(n)
    for i in np.flatnonzero(rng.random(n) < C(n, rate) / SR):
        r = math.exp(rng.uniform(math.log(rmin), math.log(rmax)))
        f = 3000.0 / r
        m = min(N(6.0 / (0.043 * f + 0.0014 * f ** 1.5)), n - i)
        out[i:i + m] += rng.uniform(0.3, 1.0) * r ** 0.5 * bubble(f, rise, m)[0]
    return out
def gliding_band(n, rng, centre, width):
    """Noise through a moving log-Gaussian band; centre(frame_times) -> Hz."""
    return stft_filter(rng.standard_normal(n), lambda tc, f: np.exp(-0.5 * (np.log(np.maximum(f, 1) / centre(tc)[:, None]) / width) ** 2))
def swish(dur, rng, f_lo, f_hi, peak, width=0.35, sigma=0.045):
    """Air swish: moving band (f_lo -> f_hi -> f_lo), bell-shaped amplitude."""
    y = gliding_band(N(dur), rng, lambda tc: f_lo + (f_hi - f_lo) * np.exp(-0.5 * ((tc - peak) / (sigma * 1.6)) ** 2), width)
    return y * np.exp(-0.5 * ((tt(N(dur)) - peak) / sigma) ** 2)
def friction(dur, rng, lo, hi, grain):
    """Cloth / bandage rub: band noise with a fast irregular grain envelope."""
    n = N(dur)
    g = np.maximum(0, smooth(rng, n, grain)) ** 2
    return band(rng.standard_normal(n), lo, hi) * g * np.sin(np.linspace(0, math.pi, n)) ** 0.7
def sparse(rng, n, rate):
    return np.where(rng.random(n) < rate / SR, rng.uniform(-1, 1, n), 0.0)

# ---- voice synthesis ------------------------------------------------------------------------------
VOW = {  # F1..F5 (Hz), adult male reference
    "uh": (620, 1180, 2390, 3300, 4100), "ah": (740, 1100, 2450, 3350, 4150), "oh": (540, 850, 2400, 3250, 4100),
    "oo": (330, 800, 2250, 3200, 4050), "er": (480, 1330, 1700, 3200, 4100), "eh": (560, 1650, 2500, 3400, 4200),
    "ih": (420, 1900, 2600, 3450, 4250), "mm": (270, 1050, 2300, 3200, 4000)}
BW = np.array([85.0, 105.0, 160.0, 240.0, 300.0])
SPK = [  # infected individuals: f0 (Hz), formant scale, breathiness, jitter, bandwidth scale, fry f0
    dict(f0=88, fs=1.00, br=0.55, jit=0.025, bw=1.10, fry=36), dict(f0=72, fs=0.93, br=0.45, jit=0.030, bw=1.20, fry=31),
    dict(f0=104, fs=1.06, br=0.65, jit=0.020, bw=1.00, fry=42), dict(f0=80, fs=0.97, br=0.50, jit=0.035, bw=1.30, fry=34),
    dict(f0=128, fs=1.13, br=0.70, jit=0.022, bw=1.05, fry=48), dict(f0=66, fs=0.90, br=0.40, jit=0.040, bw=1.25, fry=29)]
PLAYER = dict(f0=112, fs=1.0, br=0.35, jit=0.012, bw=1.0, fry=44)
def glottal(f0, oq, jit, shim, sub, rng):
    """Rosenberg glottal flow built one period at a time (jitter, shimmer, alternating-period doubling);
    returns (flow derivative = excitation incl. lip radiation, flow)."""
    n, t, k = len(f0), 0.0, 0
    flow = np.zeros(n + 4 * SR // 20)
    while t < n:
        i = int(t)
        T = SR / f0[i] * (1 + jit[i] * rng.standard_normal())
        T = max(T * (1 + 0.35 * sub[i]) if k % 2 else T, 24.0)
        a = max(0.05, 1 + shim[i] * rng.standard_normal()) * (1 - 0.55 * sub[i] * (k % 2))
        To = max(6.0, oq[i] * T)
        Tp, m = 0.64 * To, np.arange(int(To))
        flow[i:i + len(m)] += a * np.where(m < Tp, 0.5 * (1 - np.cos(np.pi * m / Tp)), np.cos(0.5 * np.pi * (m - Tp) / (To - Tp)))
        t, k = t + T, k + 1
    return np.diff(flow[:n], prepend=0.0), flow[:n]
def minphase(mag):
    nf = 2 * (mag.shape[1] - 1)
    c = np.fft.irfft(np.log(np.maximum(mag, 1e-7)), nf, axis=1)
    w = np.zeros(nf)
    w[0], w[1:nf // 2], w[nf // 2] = 1, 2, 1
    return np.exp(np.fft.rfft(c * w, nf, axis=1))
def stft_filter(x, magfn, W=1024, H=256, NF=4096):
    """Time-varying minimum-phase filter: Hann frames (sum 2 at hop W/4), linear convolution per frame
    (zero-padded to NF), overlap-add.  magfn(frame_times, freqs) -> |H| (frames x bins)."""
    n = len(x)
    nfr = n // H + W // H + 1
    xp = np.concatenate([np.zeros(W), x, np.zeros(nfr * H + NF)])
    X = np.fft.rfft(xp[np.arange(nfr)[:, None] * H + np.arange(W)] * (0.5 - 0.5 * np.cos(2 * np.pi * np.arange(W) / W)), NF, axis=1)
    tc = np.clip((np.arange(nfr) * H + W / 2 - W) / SR, 0, n / SR)
    Y = np.fft.irfft(X * minphase(magfn(tc, np.fft.rfftfreq(NF, 1 / SR))), NF, axis=1)
    y = np.zeros(len(xp) + NF)
    for i in range(nfr):
        y[i * H:i * H + NF] += Y[i]
    return y[W:W + n] / 2.0
def formant_mag(spk, vow, op, rng, bwmul):
    """Cascade of five 2-pole formant resonators (vowel targets interpolated in time, slow +-2.5 %
    wobble), higher-pole correction, lip-closure low-pass from the mouth-opening contour."""
    vow = [(0.0, vow)] if isinstance(vow, str) else vow
    ts, Fm = [p[0] for p in vow], np.array([VOW[p[1]] for p in vow], dtype=float)
    wob = [rng.standard_normal(64) for _ in range(5)]
    def mag(tc, f):
        m = np.ones((len(tc), len(f)))
        for i in range(5):
            Fi = (np.interp(tc, ts, Fm[:, i]) * spk["fs"] * (1 + 0.025 * np.interp(tc * 6, np.arange(64), wob[i])))[:, None]
            m *= Fi ** 2 / np.sqrt((Fi ** 2 - f ** 2) ** 2 + (f * BW[i] * spk["bw"] * bwmul) ** 2)
        return m * np.sqrt(1 + (f / 2500) ** 2) / np.sqrt(1 + (f / (600 + 5000 * ctr(tc, op) ** 2)[:, None]) ** 2)
    return mag
def voice(dur, spk, seed, f0=1.0, V=0.0, B=0.0, R=0.0, fry=0.0, ing=0.0, vow="uh", op=0.6, amp=1.0, oq=0.58, tilt=-3.0,
          hf=1.0, jm=1.0, clicks=0.0, bub=0.0, gurgle=0.0, sub=0.0, drive=0.0, catches=(), fric=0.35):
    """One vocalisation.  Contours (scalar or [(t, v)]): f0 (x speaker f0), V voicing, B breath, R rasp,
    fry (0..1 blend to vocal fry), ing (inhalation colour), op (mouth opening), amp, oq (open quotient),
    sub (period doubling), gurgle (throat flutter), clicks / bub (wet clicks / bubbles per s)."""
    n, rng = N(dur), RNG(seed)
    f0c = C(n, f0) * spk["f0"] * 2 ** (smooth(rng, n, 2.5) * (0.35 + 12 * spk["jit"]) / 12)
    frc = np.clip(C(n, fry), 0, 1)
    f0c = np.exp(np.log(f0c) * (1 - frc) + np.log(spk["fry"] * (1 + 0.25 * smooth(rng, n, 9))) * frc)
    Rc, Vc, Bc, ingc = C(n, R), C(n, V), C(n, B), C(n, ing)
    exc, flow = glottal(f0c, C(n, oq) * (1 - frc) + 0.3 * frc, spk["jit"] * jm + 0.12 * frc + 0.025 * Rc,
                        0.12 + 0.3 * frc + 0.15 * Rc, np.clip(C(n, sub), 0, 1), rng)
    exc = filt(exc, ("hs", 1500, 0.7071, tilt))
    exc /= rms(exc[Vc > 0.05]) if (Vc > 0.05).any() else rms(exc)
    asp = hp(rng.standard_normal(n), 450) * (0.15 + flow / (flow.max() + 1e-9))  # pitch-synchronous aspiration
    t1, t2 = band(rng.standard_normal(n), 180, 6500), band(rng.standard_normal(n), 900, 9500)
    turb = t1 / rms(t1) * (1 - ingc) + t2 / rms(t2) * ingc
    am = (0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(f0c * 0.5 * (1 + 0.15 * smooth(rng, n, 30))) / SR)) ** 3
    rs = band(rng.standard_normal(n), 500, 4500) * am  # false-fold rasp at f0/2
    src = exc * Vc + asp / rms(asp) * Vc * spk["br"] * 0.5 + turb * Bc * 0.8 + rs / rms(rs) * Rc * 0.7
    for tc in catches:  # glottal stop release
        if N(tc) < n - 10:
            src[N(tc):N(tc) + 3] += np.array([4.0, -2.5, 1.0]) * rng.choice([-1, 1])
    g = C(n, gurgle)
    src *= C(n, amp) * (1 + 0.12 * smooth(rng, n, 6)) * (1 - 0.6 * g * (0.5 + 0.5 * np.tanh(2 * smooth(rng, n, 28))))
    y = stft_filter(src, formant_mag(spk, vow, op, rng, 1 + 0.6 * spk["br"]))
    y /= rms(y) + 1e-9
    fl = flow / (flow.max() + 1e-9)
    y += band(rng.standard_normal(n), 2000, 8500) * (0.2 + fl) * Vc * spk["br"] * 0.12 * hf * C(n, amp)  # breathy HF bypass
    y += band(rng.standard_normal(n), 1800, 9000) * Bc * (0.3 + 0.7 * ingc) * fric * C(n, amp)
    if not np.isscalar(clicks) or clicks:
        y += clicktrain(n, rng, clicks, 1700 * spk["fs"], 3600 * spk["fs"]) * 0.9
    if not np.isscalar(bub) or bub:
        y += lp(bubbles(n, rng, bub, 1.2, 5.0, 0.12), 1800) * 1.2
    y = np.tanh(drive * unit(y)) / math.tanh(drive) if drive else y
    return unit(hp(y, 55))

# ---- infected vocal families ----------------------------------------------------------------------
def v_breath_idle(k):
    r, spk = RNG(100 + k), SPK[k % 6]
    dur = r.uniform(2.6, 3.9)
    t, c, cat, B, I, V, F = r.uniform(0.05, 0.25), 0, [], [], [], [], []
    catch_at = int(r.integers(0, 2))
    while t < dur - 0.8:
        li, le = r.uniform(0.45, 0.8), r.uniform(0.6, 1.05)
        if c == catch_at:  # ragged: the inhale catches in the throat and restarts
            m = t + li * r.uniform(0.45, 0.7)
            B.append((t, m, r.uniform(0.6, 0.9), 0.5, 0.03))
            I.append((t, m, 1, 0.1, 0.03))
            cat.append(m)
            t = m + r.uniform(0.06, 0.13)
            B.append((t, t + li * 0.5, 0.8, 0.2, 0.3))
            I.append((t, t + li * 0.5, 1, 0.1, 0.1))
            t += li * 0.5
        else:
            B.append((t, t + li, r.uniform(0.6, 0.9), 0.4, 0.25))
            I.append((t, t + li, 1, 0.1, 0.1))
            t += li
        t += r.uniform(0.02, 0.1)
        e = min(t + le, dur - 0.05)
        B.append((t, e, r.uniform(0.7, 1.0), 0.12, 0.6))
        if r.random() < 0.65:  # weakly voiced, creaky exhale
            V.append((t, e, r.uniform(0.08, 0.2), 0.2, 0.5))
            F.append((t, e, r.uniform(0.6, 1.0), 0.1, 0.1))
        t, c = e + r.uniform(0.15, 0.5), c + 1
    return voice(dur, spk, 1100 + k, f0=0.9, V=segs(V), B=segs(B), ing=segs(I), fry=segs(F), vow=[(0, "oh"), (dur / 2, "uh"), (dur, "er")],
                 op=r.uniform(0.35, 0.5), clicks=1.2, gurgle=0.15, catches=cat, R=0.04)
def v_groan(k, seed=0):
    r, spk = RNG(200 + k + seed), SPK[k % 6]
    dur = r.uniform(1.2, 2.6)
    on, end = r.uniform(0.08, 0.2), dur - r.uniform(0.1, 0.25)
    L, pk = end - on, r.uniform(1.0, 1.25)
    f0 = [(0, 0.9), (on + 0.1, pk), (on + L * r.uniform(0.3, 0.5), pk * r.uniform(0.85, 1.0)), (end, 0.75)]
    V = [(0, 0), (on, 0), (on + 0.07, 1), (on + L * 0.45, r.uniform(0.55, 0.85)), (on + L * 0.55, r.uniform(0.85, 1)), (end - 0.1, 0.6), (end, 0), (dur, 0)]
    fry = [(0, 0.2), (on + 0.2, r.uniform(0, 0.3)), (end - L * 0.35, r.uniform(0.1, 0.4)), (end, 1)]
    B = [(0, 0), (0.02, 0.5), (on, 0.4), (on + 0.1, 0.15), (end, 0.2), (end + 0.05, 0.45), (dur, 0)]
    vw = [["mm", "uh", "oh", "mm"], ["uh", "oh", "uh"], ["mm", "er", "uh"], ["oh", "uh", "mm"]][k % 4]
    vow = [(on + L * i / (len(vw) - 1), v) for i, v in enumerate(vw)]
    return filt(voice(dur, spk, 2100 + k + seed, f0=f0, V=V, B=B, R=r.uniform(0.12, 0.35), fry=fry, vow=vow, op=r.uniform(0.25, 0.55),
                      clicks=1.5, gurgle=r.uniform(0.15, 0.4), sub=r.uniform(0.0, 0.3), oq=0.6), ("hp", 80, 0.6))
def v_orient(k):
    r, spk = RNG(300 + k), SPK[(k * 2 + 1) % 6]
    dur, ti = r.uniform(0.32, 0.55), 0.015
    tc = ti + r.uniform(0.13, 0.2)
    B = segs([(ti, tc, 1.0, 0.25, 0.02), (tc + r.uniform(0.05, 0.1), dur - 0.02, r.uniform(0.2, 0.35), 0.2, 0.7)])
    V = segs([(ti + 0.03, tc, r.uniform(0.12, 0.25), 0.6, 0.02), (tc + 0.008, tc + r.uniform(0.05, 0.08), r.uniform(0.4, 0.6), 0.1, 0.4)])
    return voice(dur, spk, 3100 + k, f0=[(0, 1.8), (tc, 2.6), (tc + 0.01, 1.0), (dur, 0.8)], V=V, B=B, ing=segs([(ti, tc, 1, 0.05, 0.02)]),
                 fry=segs([(tc, dur, 1, 0.01, 0.01)]), vow=[(0, "uh"), (tc, "ih"), (tc + 0.02, "uh")], op=0.6, clicks=3, R=0.2, catches=[tc])
def v_inhale(k):
    """THE TELL: one template for every infected (only small per-variant scaling) so it reads."""
    r = RNG(400 + k)
    spk = dict(SPK[0], f0=90 * (1 + 0.05 * (k - 1.5) / 1.5), fs=1 + 0.03 * (k - 1.5) / 1.5, jit=0.03)
    dur = 0.84 + 0.04 * k + r.uniform(0, 0.02)
    te = dur * 0.9
    y = voice(dur, spk, 4100 + k, f0=[(0, 1.9), (te, 3.1)], ing=1.0,
              B=[(0, 0), (0.04, 0.35), (te * 0.5, 0.6), (te - 0.03, 1.0), (te, 1.0), (te + 0.012, 0), (dur, 0)],
              V=[(0, 0), (te * 0.25, 0), (te * 0.55, 0.15), (te - 0.02, 0.5), (te, 0.5), (te + 0.01, 0), (dur, 0)], tilt=4.0,
              R=[(0, 0.1), (te, 0.5), (te + 0.01, 0)], vow=[(0, "oh"), (te * 0.35, "uh"), (te * 0.75, "eh"), (te, "ih")],
              op=[(0, 0.45), (te, 0.8)], clicks=[(0, 2), (te * 0.6, 8), (te, 35), (te + 0.02, 0)],
              bub=[(0, 0), (te * 0.6, 0), (te, 25), (te + 0.02, 0)], gurgle=0.35, catches=[te + 0.004], fric=0.8)
    n = len(y)  # narrowing constriction: a noise band gliding 0.9 -> 3.2 kHz, the readable upward sweep
    g = gliding_band(n, r, lambda tc: 900 * (3200 / 900) ** np.clip(tc / te, 0, 1), 0.22)
    g *= np.clip(tt(n) / te, 0, 1) ** 1.5 * (tt(n) < te + 0.004)
    return filt(unit(y) + 0.7 * unit(g), ("hp", 320, 0.7071), ("pk", 2600, 1.0, 2.0))  # squeezed throat: weak fundamental
def v_moan(k, seed=0):
    r, spk = RNG(500 + k + seed), SPK[k % 6]
    dur = r.uniform(1.4, 2.2)
    on, pkT, end = 0.06, r.uniform(0.38, 0.5) * dur, dur - r.uniform(0.08, 0.15)
    top = r.uniform(1.8, 2.15)
    cr = pkT + r.uniform(0.05, 0.15)  # a brief upward voice break near the peak
    f0 = [(0, 0.95), (on + 0.12, 1.2), (pkT, top), (cr, top * 1.02), (cr + 0.01, top * 1.28), (cr + 0.08, top * 1.25),
          (cr + 0.09, top * 0.98), (dur * 0.75, top * 0.72), (end, 0.85), (dur, 0.8)]
    return filt(voice(dur, spk, 5100 + k + seed, f0=f0, V=[(0, 0), (on, 0), (on + 0.1, 0.9), (pkT, 1), (dur * 0.75, 0.85), (end, 0), (dur, 0)],
                      B=[(0, 0.5), (on, 0.6), (on + 0.1, 0.25), (end, 0.3), (dur, 0)], R=[(0, 0.15), (pkT, 0.45), (end, 0.3)],
                      fry=[(0, 0), (dur * 0.8, 0), (end, 0.9)], vow=[(0, "uh"), (pkT * 0.6, "oh"), (pkT, "ah"), (dur * 0.75, "ah"), (end, "uh")],
                      op=[(0, 0.55), (pkT, 0.95), (end, 0.6)], oq=0.45, tilt=2.0, drive=1.5, sub=[(0, 0), (pkT, 0.08), (end, 0.04)], jm=0.6,
                      gurgle=0.15, clicks=1.0, amp=[(0, 0.4), (pkT, 1.0), (end, 0.7)]), ("pk", 2900, 0.8, 4.0))  # carrying presence
def v_pursuit(k):
    r, spk = RNG(600 + k), SPK[k % 6]
    dur = r.uniform(0.6, 1.4)
    nb = 2 + int(dur > 0.9) + int(r.random() < 0.4)
    t, V, Rr, B, I, f0, vow = 0.03, [], [], [], [], [(0, 1.3)], [(0, "ah")]
    for b in range(nb):
        bl = min(r.uniform(0.12, 0.3), max(0.08, dur - t - 0.05))
        V.append((t, t + bl, r.uniform(0.75, 1.0), 0.08, 0.35))
        Rr.append((t, t + bl, r.uniform(0.5, 0.9), 0.08, 0.35))
        f0 += [(t, r.uniform(1.3, 1.6)), (t + bl * 0.3, r.uniform(1.6, 2.1)), (t + bl, r.uniform(1.1, 1.4))]
        vow.append((t + bl * 0.5, ["ah", "eh", "uh"][b % 3]))
        g = r.uniform(0.07, 0.14)
        B.append((t + bl + 0.01, t + bl + g, 0.8, 0.3, 0.05))
        I.append((t + bl + 0.01, t + bl + g, 1, 0.1, 0.05))
        t += bl + g
        if t > dur - 0.15:
            break
    return voice(dur, spk, 6100 + k, f0=f0, V=segs(V), R=segs(Rr), B=segs(B, 0.15), ing=segs(I), vow=vow, op=0.7, oq=0.42,
                 sub=0.4, drive=2.5, gurgle=0.2, clicks=3, tilt=1.0)
def v_attack(k):
    r, spk = RNG(700 + k), SPK[(k + 2) % 6]
    dur = r.uniform(0.42, 0.78)
    b0, b1 = 0.06, dur * r.uniform(0.5, 0.62)
    return voice(dur, spk, 7100 + k, f0=[(0, 1.6), (b0, 2.0), (b0 + 0.08, r.uniform(2.3, 2.7)), (b1, 1.6), (dur, 1.0)],
                 V=[(0, 0), (b0, 0), (b0 + 0.015, 1), (b1, 0.9), (dur - 0.03, 0.15), (dur, 0)], B=segs([(0.0, b0, 0.9, 0.3, 0.1)], 0.2),
                 ing=segs([(0.0, b0, 1, 0.1, 0.1)]), R=[(0, 0.3), (b0, 0.9), (dur, 0.6)], fry=[(0, 0), (b1, 0), (dur, 0.8)],
                 vow=[(0, "uh"), (b0 + 0.04, "ah"), (b1, "ah"), (dur, "uh")], op=0.95, oq=0.38, tilt=3.0, drive=2.2, sub=0.45, clicks=4,
                 amp=[(0, 0.3), (b0, 1.0), (dur, 0.5)])
def v_death(k):
    r, spk = RNG(800 + k), SPK[(k + 1) % 6]
    dur = r.uniform(0.85, 1.5)
    h = r.uniform(0.35, 0.5) * dur
    return voice(dur, spk, 8100 + k, f0=[(0, 0.9), (dur, 0.55)], fry=[(0, 0.7), (dur * 0.3, 1.0)],
                 B=[(0, 0), (0.03, 1.0), (h, 0.7), (h + 0.04, 0.2), (h + 0.1, 0.6), (dur * 0.9, 0.08), (dur, 0)],
                 V=[(0, 0), (0.05, 0.45), (h, 0.3), (h + 0.04, 0.0), (h + 0.1, 0.25), (dur * 0.8, 0), (dur, 0)],
                 vow=[(0, "uh"), (dur / 2, "oh"), (dur, "mm")], op=[(0, 0.6), (dur, 0.15)], gurgle=0.5, clicks=3,
                 bub=[(0, 0), (0.08, 35), (dur * 0.6, 15), (dur * 0.8, 0)], catches=[h + 0.02], R=0.15)
def v_wake(k):
    r, spk = RNG(900 + k), SPK[(k * 3) % 6]
    dur = r.uniform(1.3, 2.0)
    tc = r.uniform(0.22, 0.32)
    g0, end = tc + r.uniform(0.14, 0.24), dur - 0.12
    return voice(dur, spk, 9100 + k, f0=[(0, 1.7), (tc, 2.2), (g0, 0.85), (g0 + 0.15, 1.05), (end, 0.75)],
                 B=segs([(0.02, tc, 1.0, 0.3, 0.02), (tc + 0.06, tc + 0.13, 0.6, 0.2, 0.2), (g0 - 0.04, g0 + 0.15, 0.4, 0.3, 0.5), (end, dur, 0.4, 0.1, 0.8)]),
                 ing=segs([(0.02, tc, 1, 0.1, 0.02), (tc + 0.06, tc + 0.13, 1, 0.1, 0.1)]),
                 V=[(0, 0), (0.1, 0.1), (tc, 0.2), (tc + 0.01, 0), (g0, 0), (g0 + 0.08, 0.9), (end - 0.2, 0.7), (end, 0), (dur, 0)],
                 fry=[(0, 0.5), (g0, 0.3), (g0 + 0.2, 0.1), (end - 0.3, 0.4), (end, 1)], vow=[(0, "uh"), (tc, "ih"), (g0, "mm"), (g0 + 0.3, "uh"), (end, "oh")],
                 op=[(0, 0.6), (g0, 0.3), (g0 + 0.3, 0.5), (end, 0.35)], catches=[tc], clicks=2, gurgle=0.3, R=0.2, sub=0.2)

# ---- player voice ---------------------------------------------------------------------------------
def p_breath(k, hard):
    r = RNG(1000 + 10 * hard + k)
    dur = r.uniform(2.1, 2.9)
    t, B, I, V = r.uniform(0.04, 0.15), [], [], []
    while t < dur - 0.4:
        li = r.uniform(0.3, 0.42) if hard else r.uniform(0.7, 1.0)
        le = r.uniform(0.35, 0.5) if hard else r.uniform(1.0, 1.35)
        B.append((t, t + li, r.uniform(0.8, 1.0) if hard else r.uniform(0.45, 0.6), 0.35, 0.2))
        I.append((t, t + li, 1, 0.1, 0.1))
        t += li + (r.uniform(0.03, 0.08) if hard else r.uniform(0.1, 0.3))
        e = min(t + le, dur - 0.03)
        B.append((t, e, 1.0 if hard else 0.65, 0.1, 0.6))
        if hard:
            V.append((t, e, r.uniform(0.08, 0.18), 0.1, 0.6))
        t = e + (r.uniform(0.02, 0.1) if hard else r.uniform(0.2, 0.5))
    op = 0.7 if hard else [(0, 0.12), (dur * 0.4, 0.12), (dur * 0.45, 0.3), (dur, 0.3)]
    amp = 1.0 if hard else [(t, 1 + 0.18 * math.sin(2 * math.pi * 9 * t)) for t in np.arange(0, 3, 0.01)]  # tense shake
    return voice(dur, PLAYER, 10100 + 10 * hard + k, f0=1.0, B=segs(B), ing=segs(I), V=segs(V), vow="uh" if hard else [(0, "mm"), (dur, "uh")],
                 op=op, amp=amp, clicks=0.4, fric=0.25)
def p_grunt(seed, dur=0.2, strain=0.0):
    return voice(dur, PLAYER, seed, f0=[(0, 1.15 + strain * 0.3), (dur, 0.95)], V=[(0, 0), (0.015, 0.9), (dur * 0.6, 0.7), (dur, 0)],
                 B=[(0, 0.6), (dur * 0.5, 0.3), (dur, 0.5)], fry=strain * 0.4, R=strain * 0.25, vow=[(0, "mm"), (dur, "uh")], op=0.22, oq=0.5)

# ---- foley ----------------------------------------------------------------------------------------
def door_thump(rng, heavy):
    """Body/fist strike on a steel door: low body thump, damped plate modes, latch rattle."""
    n = N(0.9)
    body = thump(n, 95, 52, 0.03, 0.07 if heavy else 0.045) + 0.5 * lp(nburst(n, rng, 40, 400, 0.02), 300)
    modes = [(f * rng.uniform(0.95, 1.05), d, a) for f, d, a in ((112, .32, 1), (187, .26, .8), (263, .22, .6), (341, .18, .5),
                                                                  (455, .14, .35), (590, .1, .25), (820, .08, .15), (1130, .06, .1))]
    plate = modal(n, modes, 0.002, rng)
    rattle = filt(np.where(rng.random(n) < np.exp(-tt(n) / 0.12) * 900 / SR, rng.uniform(-1, 1, n), 0.0), ("bp", 1800, 4), ("pk", 3300, 3, 6))
    return body * (1.3 if heavy else 1.0) + 0.55 * plate + 0.6 * unit(rattle) * (1.3 if heavy else 0.7)
def f_batter(k):
    rng, heavy = RNG(1200 + k), k >= 2
    y = np.zeros(N(rng.uniform(0.6, 0.85)))
    hits = [0.0] if heavy else [0.0, rng.uniform(0.09, 0.16)]
    clang = rec(CLANG, ["10", "11", "5", "7"][k] + ".wav", 0.0, 0.6, speed=0.85, lpf=1800, length=0.55)
    slam, door = rec(RMW, "metal_slam_01.ogg", lpf=2200), rec(DOOR, "DoorClose04.flac", lpf=2500, length=0.7)
    jig = rec(JIG, "LockedDoorHandleJiggle.wav", hpf=400, length=0.4)
    for j, h in enumerate(hits):
        g = 1.0 if j == 0 else 0.75
        place(y, door_thump(rng, heavy), h, g * 0.9)
        place(y, clang, h, g * 0.7)
        place(y, slam, h + 0.003, g * (0.6 if heavy else 0.35))
    place(y, door, 0.0, 0.55 if heavy else 0.3)
    return hp(place(y, jig, hits[-1] + 0.03, 0.35), 35)
def f_bodyfall(k):
    rng = RNG(1300 + k)
    y = np.zeros(N(rng.uniform(0.7, 0.95)))
    t1 = rng.uniform(0.08, 0.14)
    t2 = t1 + rng.uniform(0.12, 0.22)
    for t, g, f0 in ((0.0, 0.55, 110), (t1, 1.0, 85), (t2, 0.35, 140)):  # knees, torso, limb
        place(y, thump(N(0.25), f0, f0 * 0.55, 0.02, 0.05) + 0.6 * lp(nburst(N(0.25), rng, 60, 2000, 0.018), 900), t, g)
    place(y, rec(KR, "dropLeather.ogg", lpf=5000), t1 - 0.004, 0.6)
    place(y, rec(R75, ["hit_07.ogg", "hit_02.ogg", "hit_07.ogg"][k], lpf=3000), t1, 0.45)
    place(y, rec(FANT, ["StoneL1.flac", "StoneR2.flac", "StoneL3.flac"][k], hpf=200, lpf=5000), t2 - 0.01, 0.25)
    place(y, rec(KR, ["cloth1.ogg", "cloth3.ogg", "cloth2.ogg"][k], hpf=150), 0.0, 0.45)
    return hp(place(y, rec(KR, "cloth3.ogg", hpf=150), t2 + 0.05, 0.25), 30)
def stab_core(rng, k):
    n = N(0.45)
    y = thump(n, 150, 75, 0.015, 0.04) * 0.8 + 0.5 * lp(nburst(n, rng, 80, 1500, 0.015), 700)
    place(y, nburst(N(0.03), rng, 900, 3000, 0.004), 0.0, 0.5)
    place(y, rec(RD2, "footstep_wet_0%d.ogg" % (1 + k % 3), lpf=4200), 0.005, 0.7)
    place(y, lp(bubbles(N(0.3), rng, [(0, 0), (0.01, 120), (0.12, 40), (0.2, 0)], 1.0, 4.0, 0.15), 3500), 0.01, 0.5)
    return place(y, friction(0.12, rng, 700, 3200, 90) * 0.8, rng.uniform(0.16, 0.24), 0.6)
def f_knife_slash(k):
    rng = RNG(1400 + k)
    y = swish(0.25, rng, rng.uniform(1300, 1700), rng.uniform(4200, 5600), rng.uniform(0.09, 0.12), 0.3, 0.035)
    return y + 0.25 * swish(0.25, rng, 300, 800, 0.1, 0.5, 0.04)
def f_knife_stab(k):
    rng = RNG(1500 + k)
    return stab_core(rng, k)[: N(rng.uniform(0.32, 0.48))]
def f_takedown(k):
    rng, spk = RNG(1600 + k), SPK[(k + 3) % 6]
    y = np.zeros(N(rng.uniform(1.35, 1.55)))
    place(y, rec(KR, "cloth1.ogg", hpf=150), 0.0, 0.8)
    place(y, lp(nburst(N(0.1), rng, 300, 3000, 0.01), 2000) + thump(N(0.1), 120, 80, 0.01, 0.03), 0.02, 0.6)
    muff = voice(0.55, spk, 16100 + k, f0=[(0, 1.3), (0.55, 1.1)], V=[(0, 0), (0.05, 0.8), (0.35, 0.9), (0.55, 0)], B=0.3, R=0.5, sub=0.3, op=0.1, vow="mm", drive=1.5)
    place(y, lp4(muff, 650), 0.06, 0.55)  # through a hand over the mouth
    place(y, rec(KR, "cloth2.ogg", hpf=150), 0.25, 0.5)
    place(y, rec(FANT, "StoneR1.flac", hpf=250, lpf=4000), 0.33, 0.2)
    ts = rng.uniform(0.6, 0.68)
    place(y, stab_core(rng, k + 1), ts, 0.8)
    ex = voice(0.65, spk, 16200 + k, f0=0.7, fry=1.0, B=[(0, 0), (0.02, 0.8), (0.65, 0)], V=[(0, 0.3), (0.4, 0)], vow=[(0, "uh"), (0.65, "mm")],
               op=0.15, bub=[(0, 15), (0.3, 0)], gurgle=0.4)
    place(y, lp(ex, 1400), ts + 0.12, 0.45)
    return hp(place(y, rec(KR, "cloth3.ogg", hpf=150), ts + 0.3, 0.35), 40)
def f_shove(k):
    rng = RNG(1700 + k)
    y = place(np.zeros(N(0.4)), rec(KR, ["cloth1.ogg", "cloth2.ogg", "cloth4.ogg"][k], hpf=150), 0.0, 0.7)
    place(y, thump(N(0.2), 110, 70, 0.012, 0.035) + 0.6 * nburst(N(0.2), rng, 300, 2500, 0.012), 0.035, 1.0)
    return hp(place(y, p_grunt(17100 + k, rng.uniform(0.18, 0.24)), 0.02, 0.55), 40)
def f_grab_loop():
    """3 s seamless loop: every event is placed circularly (tails wrap into the head)."""
    rng, L = RNG(1800), N(3.0)
    y = np.zeros(L)
    cl = [rec(KR, c, hpf=150) for c in ("cloth1.ogg", "cloth2.ogg", "cloth3.ogg", "cloth4.ogg")]
    for i in range(10):
        place(y, cl[i % 4], i * 0.3 + rng.uniform(0, 0.12), rng.uniform(0.3, 0.6), circ=True)
    for t in (0.35, 1.85):
        place(y, p_grunt(18100 + int(t * 10), 0.32, strain=1.0), t, 0.5, circ=True)
    for j, t in enumerate((0.85, 1.4, 2.45)):
        s = voice(0.3, SPK[j * 2 % 6], 18200 + j, f0=[(0, 1.4), (0.1, 1.9), (0.3, 1.3)], V=[(0, 0), (0.02, 1), (0.22, 0.8), (0.3, 0)],
                  R=0.8, sub=0.5, op=0.7, vow="ah", drive=2.5, B=0.2, clicks=4, oq=0.42)
        place(y, s, t, 0.65, circ=True)
    for t in (0.6, 1.65, 2.7):
        place(y, rec(FANT, "StoneL2.flac", hpf=250, lpf=4000), t, 0.25, circ=True)
    rub = band(rng.standard_normal(L), 500, 4000, circ=True) * (1 + 0.6 * np.sin(2 * math.pi * 6 * np.arange(L) / L + 1.0)) ** 2
    return y + 0.1 * rub / rms(rub)
def f_feed_loop():
    rng, L, X = RNG(1900), N(4.0), N(0.5)
    y = np.zeros(L)
    times = np.cumsum(rng.uniform(0.45, 0.65, 7))
    times = (times - times[0]) * 4.0 / times[-1] * 6 / 7 + 0.1
    for i, t in enumerate(times):  # chew / squelch events
        m = N(0.25)
        sq = lp(bubbles(m, rng, [(0, 0), (0.005, 160), (0.08, 60), (0.15, 0)], 1.0, 4.0, 0.15), 3000)
        sq += 0.5 * band(rng.standard_normal(m), 900, 4500) * np.maximum(0, smooth(rng, m, 120)) ** 2 * np.exp(-tt(m) / 0.06)
        sq += 0.6 * lp(nburst(m, rng, 80, 600, 0.05), 500)
        place(y, sq, t, rng.uniform(0.6, 1.0), circ=True)
        if i % 2 == 0:
            place(y, rec(RD2, "footstep_wet_0%d.ogg" % (1 + i % 3), lpf=3000), t + 0.02, 0.35, circ=True)
        if i % 3 == 1:
            place(y, friction(0.18, rng, 500, 2500, 110) * 0.8, t + 0.12, 0.5, circ=True)
    br = voice(4.5, SPK[3], 19100, f0=0.85, B=segs([(i * 0.9 + 0.1, i * 0.9 + 0.7, 0.8, 0.3, 0.5) for i in range(5)]), V=0.06, fry=1.0,
               vow="mm", op=0.12, gurgle=0.3)
    br, a = lp(br, 1500), np.linspace(0, math.pi / 2, X)
    bl = br[:L].copy()
    bl[:X] = br[:X] * np.sin(a) + br[L:L + X] * np.cos(a)  # equal-power tail-into-head
    for t in (1.2, 3.1):
        g = voice(0.4, SPK[3], 19200 + int(t), f0=0.9, V=[(0, 0), (0.05, 0.7), (0.4, 0)], fry=0.6, vow="mm", op=0.1, R=0.3)
        place(y, lp(g, 1200), t, 0.3, circ=True)
    place(y, lp(bubbles(N(0.3), rng, [(0, 60), (0.15, 0)], 4.0, 8.0, 0.2), 1200), 2.3, 1.0, circ=True)  # swallow
    return y + 0.35 * bl
def f_click(seed, recname, g2):
    rng = RNG(seed)
    y = rec(CLK, recname, hpf=300, lpf=9000, length=0.12)
    m = modal(N(0.12), [(2300, 0.006, 1), (4100, 0.004, 0.6), (6700, 0.003, 0.4)], 0.0002, rng)
    out = place(place(np.zeros(N(0.16)), y, 0.004, 0.8), m, 0.0, 0.4)
    return place(out, m * 0.5 + 0.3 * y, 0.035, g2) if g2 else out
def f_supp_thread():
    rng, t = RNG(2000), 0.05
    y = np.zeros(N(1.6))
    tube = [(2650, 0.03, 1), (4900, 0.02, 0.6), (7400, 0.012, 0.4), (9800, 0.008, 0.25)]
    for turn in range(4):
        d = rng.uniform(0.24, 0.3) + 0.02 * turn
        m = N(d)
        rate = (34 - 5 * turn) * np.sin(np.linspace(0.15, math.pi - 0.15, m)) ** 0.5
        ticks = np.where(rng.random(m) < rate / SR * 1.0, rng.uniform(0.4, 1, m), 0.0)
        tk = fftconv(ticks, modal(N(0.04), [(f * rng.uniform(0.98, 1.02), dd, a) for f, dd, a in tube], 0.0001, rng))[:m]
        scr = band(rng.standard_normal(m), 2000, 7500) * np.sin(np.linspace(0, math.pi, m)) * (0.5 + 0.5 * np.maximum(0, smooth(rng, m, 60)))
        place(y, (0.8 + 0.1 * turn) * tk + 0.12 * scr, t, 1.0)
        t += d + rng.uniform(0.07, 0.11)
        place(y, rec(KR, "handleSmallLeather.ogg", hpf=300), t - 0.05, 0.12)  # re-grip
    return hp(place(y, rec(WS, "ratchet1.wav", 0.35, 0.8, hpf=1500, lpf=8000, snapdb=None), 0.1, 0.12), 150)
def f_supp_seat():
    rng = RNG(2100)
    y = place(np.zeros(N(0.3)), modal(N(0.25), [(1900, 0.03, 1), (3400, 0.02, 0.7), (5600, 0.012, 0.5), (8100, 0.008, 0.3)], 0.0001, rng), 0.0, 0.9)
    place(y, thump(N(0.1), 650, 500, 0.01, 0.012), 0.0, 0.4)
    return place(y, rec(KR, "metalClick.ogg", hpf=500, length=0.2), 0.002, 0.6)
def f_pickup(ammo):
    rng = RNG(2200 + ammo)
    y = place(np.zeros(N(0.6 if ammo else 0.75)), rec(KR, "handleSmallLeather.ogg", hpf=200), 0.0, 0.7)
    if ammo:
        place(y, rec(MIMP, "clink2.wav", lpf=9000), 0.16, 0.5)
        place(y, rec(KR, "handleCoins2.ogg", hpf=800, lpf=9000), 0.2, 0.25)
        for t in (0.24, 0.29):
            place(y, modal(N(0.08), [(3200, 0.01, 1), (6100, 0.006, 0.5)], 0.0001, rng), t, 0.25)
    else:
        place(y, rec(KR, "beltHandle1.ogg", lpf=9000), 0.12, 0.35)
        place(y, rec(KR, "cloth3.ogg", hpf=150), 0.2, 0.5)
        place(y, rec(WS, "clink1.wav", hpf=600, lpf=8000), 0.33, 0.3)
        place(y, thump(N(0.1), 320, 220, 0.01, 0.02), 0.34, 0.3)
    return y
def f_throw(k):
    rng = RNG(2300 + k)
    y = swish(0.3, rng, rng.uniform(350, 450), rng.uniform(1300, 1700), 0.15, 0.55, 0.05)
    return y + 0.4 * place(np.zeros(N(0.3)), rec(KR, "cloth4.ogg", hpf=200), 0.04)
def f_bottle(k):
    rng = RNG(2400 + k)
    y = place(np.zeros(N(rng.uniform(0.7, 0.95))), rec(R75, ["glass_breaking_01.ogg", "glass_breaking_04.ogg", "glass_breaking_06.ogg"][k]), 0.0, 1.0)
    place(y, rec(R75, ["glass_falling_02.ogg", "glass_falling_04.ogg", "glass_falling_01.ogg"][k], hpf=1500), rng.uniform(0.12, 0.2), 0.4)
    place(y, rec(RD2, ["glass_05.ogg", "glass_02.ogg", "glass_03.ogg"][k], hpf=600), 0.002, 0.5)
    place(y, thump(N(0.15), 420, 300, 0.01, 0.018) + 0.6 * thump(N(0.15), 110, 70, 0.01, 0.03), 0.0, 0.5)
    for _ in range(14):  # scattered shards
        place(y, modal(N(0.06), [(rng.uniform(3500, 9500), rng.uniform(0.008, 0.025), 1)], 0.0001, rng), rng.exponential(0.12) + 0.05, rng.uniform(0.05, 0.2))
    return hp(y, 60)
def f_bolt(k):
    rng = RNG(2500 + k)
    y = np.zeros(N(0.8))
    f1 = rng.uniform(720, 980)
    t, g, gap = 0.0, 1.0, rng.uniform(0.16, 0.21)
    while t < 0.62 and g > 0.05:  # bounces: free-bar modes + concrete thunk, geometric timing
        mod = [(f1 * q, d, a) for q, d, a in zip((1, 2.756, 5.404, 8.933), (0.22, 0.12, 0.06, 0.035), rng.uniform(0.2, 1.0, 4))]
        place(y, g * (modal(N(0.4), mod, 0.0001, rng) + lp(nburst(N(0.4), rng, 60, 900, 0.01), 450) + 0.5 * thump(N(0.4), 210, 140, 0.01, 0.025)), t)
        t, gap, g = t + gap, gap * rng.uniform(0.5, 0.65), g * rng.uniform(0.5, 0.65)
    place(y, filt(np.where(rng.random(N(0.15)) < 250 / SR, rng.uniform(-1, 1, N(0.15)), 0.0), ("bp", f1 * 2.756, 8)) * 0.4, t, 1.0)
    place(y, rec(R75, ["metal_falling_02.ogg", "metal_falling_04.ogg", "metal_falling_02.ogg"][k], lpf=7000), 0.0, 0.35)
    if k == 2:  # onto a steel grate
        place(y, rec(THIM, "05.wav", lpf=6000), 0.0, 0.4)
    return hp(y, 50)
def f_heal():
    rng = RNG(2600)
    y = place(np.zeros(N(2.2)), rec(RD1, "paper_01.ogg", hpf=300), 0.03, 0.7)
    place(y, band(sparse(rng, N(0.3), 500), 1800, 7000) * np.sin(np.linspace(0, math.pi, N(0.3))), 0.05, 2.5)  # packet tear
    for i, t in enumerate((0.5, 0.85, 1.2)):  # three wraps
        place(y, friction(0.32, rng, 600, 4500, 40), t, 0.5)
        place(y, rec(KR, ["cloth2.ogg", "cloth3.ogg", "cloth1.ogg"][i], hpf=150), t + 0.05, 0.4)
    place(y, band(sparse(rng, N(0.22), 900), 1500, 6500) * np.exp(-tt(N(0.22)) / 0.12), 1.62, 2.0)  # tape rip
    place(y, rec(KR, "handleSmallLeather.ogg", hpf=200), 1.9, 0.4)
    return hp(place(y, thump(N(0.12), 160, 110, 0.01, 0.025) + 0.4 * lp(nburst(N(0.12), rng, 100, 1500, 0.01), 900), 1.98, 0.35), 60)
def f_listen(into):
    rng, n = RNG(2700 + into), N(0.6)
    e = np.sin(np.linspace(0, math.pi / 2, n)) ** 2 if into else np.cos(np.linspace(0, math.pi / 2, n)) ** 1.5
    y = lp4(rng.standard_normal(n), 160) / 0.05 + 0.6 * np.sin(2 * math.pi * 46 * tt(n)) + 0.15 * band(rng.standard_normal(n), 200, 900)
    return hp(y * e * np.sin(np.linspace(0, math.pi, n)) ** 0.3, 25)
def f_drip(k, ir):
    rng, n, m = RNG(2800 + k), N(0.6), N(0.1)
    f = 3000 / rng.uniform(1.6, 4.0)
    b, d = bubble(f, 0.25, m)
    y = place(np.zeros(n), b, 0.005, 1.0)
    place(y, nburst(N(0.01), rng, 3000, 9000, 0.0008), 0.004, 0.25)
    if k % 2:  # a second, smaller droplet
        place(y, 0.3 * np.sin(2 * math.pi * f * 1.6 * tt(m)) * np.exp(-2 * d * tt(m)), rng.uniform(0.04, 0.08), 0.5)
    return fade(0.7 * y + 0.55 * unit(fftconv(y, ir[k % 2])[:n]) * np.abs(y).max(), 0, 0.25)
def f_title():
    rng, n = RNG(2900), N(4.0)
    y = thump(n, 62, 33, 0.25, 0.7, 0.002) * 1.2
    place(y, rec(CLANG, "10.wav", 0.0, 1.2, speed=0.55, lpf=2500, length=2.0), 0.0, 0.7)
    place(y, rec(RMW, "metal_slam_01.ogg", speed=0.7, lpf=3000), 0.0, 0.5)
    modes = [(f, rng.uniform(1.2, 3.2) * (300 / f) ** 0.35, rng.uniform(0.2, 1) / (1 + f / 1200)) for f in np.sort(rng.uniform(70, 3400, 26))]
    y += 0.35 * unit(modal(n, modes, 0.004, rng) * (1 + 0.2 * smooth(rng, n, 0.8)))
    y = 0.7 * y + 0.5 * unit(fftconv(y, make_ir(29, 3.2, 3.5, 0.02)[0])[:n]) * np.abs(y).max()
    return fade(lp(hp(y, 25), 6000), 0, 1.2)

# ---- stereo ambience beds (every layer circular over the loop length -> sample-seamless) ----------
def harmonic_freq(f, L): return round(f * L / SR) * SR / L  # whole cycles over the loop
def bed_drone(rng, L, freqs):
    t = np.arange(L) / SR
    y = sum(a * np.sin(2 * math.pi * harmonic_freq(f, L) * t + rng.uniform(0, 6.3)) * (1 + 0.3 * np.sin(2 * math.pi * (i + 1) * SR / L * t + rng.uniform(0, 6.3)))
            for i, (f, a) in enumerate(freqs))
    nz = lp(hp(rng.standard_normal(L), 18, True), 110, True)
    y = y / rms(y) + 0.8 * nz / rms(nz)
    return np.stack([y, y])  # identical L/R: coherent bass
def bed_air(rng, L, lvl, lo=300, hi=3500):
    a = np.stack([band(rng.standard_normal(L), lo, hi, True) for _ in range(2)])
    return a / rms(a) * lvl
def bed_event(y, x, t, p, ir, wet, g):
    """Distant event: dry (panned) + circular stereo reverb, wrapped onto the loop."""
    buf = place(np.zeros(y.shape[-1]), unit(x), t, 1.0, circ=True)
    y += g * ((1 - wet) * pan(buf, p) + wet * cconv(buf, ir) * 3.0)
def bed_mix(floor, ev, tgt, rel):
    """Floor (continuous layers) at tgt+rel dB long-term RMS, events filling the rest of the target:
    the bed keeps real quiet between events instead of being a constant wash."""
    return floor / rms(mono_mix(floor)) * db(tgt + rel) + ev / rms(mono_mix(ev)) * math.sqrt(max(db(tgt) ** 2 - db(tgt + rel) ** 2, 1e-12))
def a_dead_facility():
    rng, L = RNG(3000), N(28.0)
    ir = make_ir(3001, 2.8, 3.5, 0.03)
    fl = bed_drone(rng, L, [(31.0, 1.0), (46.5, 0.5), (62.0, 0.3), (93.0, 0.12)]) + bed_air(rng, L, db(-14))
    y = np.zeros((2, L))
    for tc in (2.5, 9.8, 15.1, 21.7, 26.2):  # thermal ticks of metal in clusters
        p = rng.uniform(-0.8, 0.8)
        for j in range(int(rng.integers(1, 4))):
            m = modal(N(0.2), [(rng.uniform(1800, 5200), rng.uniform(0.01, 0.04), 1), (rng.uniform(5000, 8000), 0.01, 0.4)], 0.0001, rng)
            bed_event(y, m, tc + j * rng.uniform(0.2, 0.9), p, ir, 0.75, db(-21) * rng.uniform(0.5, 1))
    for nm, tc, sp, p in (("creak2.ogg", 6.0, 0.45, -0.5), ("creak1.ogg", 18.5, 0.5, 0.6)):
        bed_event(y, rec(KR, nm, speed=sp, lpf=1400, hpf=60), tc, p, ir, 0.85, db(-26))
    bed_event(y, rec(CLANG, "3.wav", 0.0, 2.0, speed=0.6, lpf=700), 13.0, -0.2, ir, 0.9, db(-29))
    return bed_mix(fl, y, TARGET["so_amb_dead_facility"], -9)
def a_pump_dark():
    rng, L, X = RNG(3100), N(26.0), N(1.0)
    ir, y = make_ir(3101, 3.2, 4.0, 0.025), np.zeros((2, N(26.0)))
    fl = bed_air(rng, L, db(-50), 150, 2500)
    w = load(RD2[0], RD2[1] + "loop_water_02.ogg")
    out, k, a = w[N(0.4):].copy(), 0, np.linspace(0, math.pi / 2, X)
    while len(out) < L + X:  # chain recording segments with equal-power crossfades
        seg = w[N([1.7, 0.9, 2.3, 0.4][k % 4]):]
        out, k = np.concatenate([out[:-X], out[-X:] * np.cos(a) + seg[:X] * np.sin(a), seg[X:]]), k + 1
    tr = out[:L].copy()
    tr[:X] = out[:X] * np.sin(a) + out[L:L + X] * np.cos(a)  # equal-power tail-into-head
    tr = band(tr, 150, 3500, True)
    fl += pan(tr / rms(tr) * db(-38), -0.35) + 0.3 * cconv(tr / rms(tr) * db(-38), ir)
    hol = filt(rng.standard_normal(L), ("bp", harmonic_freq(38, L), 12), circ=True) + 0.6 * filt(rng.standard_normal(L), ("bp", 114, 10), circ=True) \
        + 0.3 * filt(rng.standard_normal(L), ("bp", 190, 10), circ=True)  # hollow tank resonance
    hol *= 1 + 0.5 * np.sin(2 * math.pi * 2 * SR / L * np.arange(L) / SR)
    fl += np.stack([hol, hol]) / rms(hol) * db(-41)
    for src, per, p, g in ((0, 1.73, -0.6, 1.0), (1, 3.25, 0.5, 0.7), (2, 6.5, 0.1, 0.45)):  # three drip sources
        t, f = rng.uniform(0, per), rng.uniform(900, 1800)
        while t < 26.0:
            ff = f * rng.uniform(0.92, 1.08)
            bed_event(y, bubble(ff, 0.24, N(0.12))[0], t, p, ir, 0.55 + 0.15 * src, db(-22) * g * rng.uniform(0.6, 1))
            t += per * rng.uniform(0.85, 1.2)
    for tc, p in ((8.0, 0.3), (19.5, -0.4)):  # distant tank knocks
        bed_event(y, modal(N(2.5), [(72, 1.6, 1), (131, 1.2, 0.6), (197, 0.9, 0.4), (288, 0.6, 0.25)], 0.003, rng), tc, p, ir, 0.85, db(-40))
    return bed_mix(fl, y, TARGET["so_amb_pump_dark"], -6)
def a_distant_infected():
    rng, L = RNG(3200), N(30.0)
    ir = make_ir(3201, 3.6, 4.5, 0.04)
    fl = bed_drone(rng, L, [(29.0, 1.0), (43.5, 0.4)]) + bed_air(rng, L, db(-8), 200, 2500)
    y = np.zeros((2, L))
    for x, tc, p, g in ((v_groan(1, 77), 3.0, -0.6, -22), (v_moan(4, 77), 18.5, 0.25, -21), (v_groan(5, 78), 25.6, 0.7, -25)):
        bed_event(y, lp4(x, 1600), tc, p, ir, 0.85, db(g))
    tb = 10.5
    for j in range(5):  # a far door being battered
        bed_event(y, lp4(door_thump(rng, j % 2 == 1), 700), tb, -0.75, ir, 0.9, db(-22) * rng.uniform(0.7, 1))
        tb += rng.uniform(0.4, 0.75)
    return bed_mix(fl, y, TARGET["so_amb_distant_infected"], -12)

# ---- levels, writing, measurement -----------------------------------------------------------------
TARGET = {"so_breath_idle": -30, "so_groan": -22, "so_orient": -24, "so_inhale": -22, "so_moan": -14, "so_pursuit": -16,
          "so_attack": -14, "so_feed_loop": -26, "so_death": -20, "so_wake": -22, "so_batter": -12, "so_bodyfall": -18,
          "so_knife_slash": -24, "so_knife_stab": -18, "so_takedown": -20, "so_shove": -18, "so_grab_struggle_loop": -16,
          "so_player_breath": -30, "so_player_breath_hard": -24, "so_flashlight_on": -26, "so_flashlight_off": -26,
          "so_supp_thread": -22, "so_supp_seat": -22, "so_pickup_ammo": -22, "so_pickup_item": -22, "so_throw": -24,
          "so_bottle_break": -12, "so_bolt_clang": -14, "so_heal": -22, "so_listen_in": -32, "so_listen_out": -32,
          "so_drip": -30, "so_amb_dead_facility": -30, "so_amb_pump_dark": -28, "so_amb_distant_infected": -30, "so_title_hit": -18}
VOCAL = ("so_breath_idle", "so_groan", "so_orient", "so_inhale", "so_moan", "so_pursuit", "so_attack", "so_death", "so_wake")
SOFT = VOCAL + ("so_player_breath", "so_player_breath_hard", "so_listen_in", "so_listen_out", "so_knife_slash", "so_throw")
def st_max(x):
    """Max 100 ms RMS (hop 10 ms, dBFS) of the mono mix."""
    m, w, h = mono_mix(x), N(0.1), N(0.01)
    if len(m) <= w:
        return todb(rms(m))
    c, i = np.concatenate([[0.0], np.cumsum(m * m)]), np.arange(0, len(m) - w + 1, h)
    return 10 * math.log10(max(float(((c[i + w] - c[i]) / w).max()), 1e-24))
def seam(x):
    """End->start sample step as a percentile of the in-file steps; edge RMS difference (50 ms)."""
    x, k = np.atleast_2d(x), N(0.05)
    return (max(100.0 * float(np.mean(np.abs(np.diff(c)) < abs(c[0] - c[-1]))) for c in x),
            max(abs(todb(rms(c[-k:])) - todb(rms(c[:k]))) for c in x))
def master(name, x, loop=False):
    """DC-free, edges faded (one-shots), level set so max 100 ms RMS = family target (beds: long-term
    RMS); a look-ahead gain-riding limiter keeps peaks <= -1 dBFS (loops: memoryless, seam-safe)."""
    tgt, lt = TARGET[family(name)], name.startswith("so_amb_")
    x = np.atleast_2d(np.array(x, dtype=np.float64))
    x -= x.mean(1, keepdims=True)
    if not loop:
        x = fade(x, 0.008 if family(name) in SOFT else 0.0015, min(0.04, x.shape[1] / SR * 0.15))
    for _ in range(8):
        x *= db(tgt - (todb(rms(mono_mix(x))) if lt else st_max(x)))
        if np.abs(x).max() <= db(-1.0) + 1e-9:
            break
        x = limit(x, -1.3) if not loop else np.tanh(x / db(-1.2)) * db(-1.2)
    if not loop:
        x[:, -2:] = 0.0
    return x if x.shape[0] > 1 else x[0]
def voice_metrics(x):
    """Share of energy 100-3000 Hz, octave levels re. the loudest octave, and a YIN analysis of active
    40 ms frames (aperiodicity < 0.25 = voiced): f0 median / 5-95 % range / median frame step, HNR."""
    X, f = np.abs(np.fft.rfft(x)) ** 2, np.fft.rfftfreq(len(x), 1 / SR)
    ob = np.array([X[(f >= lo) & (f < 2 * lo)].sum() for lo in (75, 150, 300, 600, 1200, 2400, 4800)])
    W, H, lo, hi = N(0.04), N(0.01), N(1 / 500), N(1 / 40)
    fr = np.lib.stride_tricks.sliding_window_view(x, W)[::H]
    fr = fr[np.sqrt((fr ** 2).mean(1)) > np.sqrt((fr ** 2).mean(1)).max() * db(-30)]
    fr = fr - fr.mean(1, keepdims=True)
    r = np.fft.irfft(np.abs(np.fft.rfft(fr, 4096, axis=1)) ** 2, 4096, axis=1)[:, :hi + 1]
    c, tau = np.concatenate([np.zeros((len(fr), 1)), np.cumsum(fr ** 2, 1)], 1), np.arange(hi + 1)
    d = c[:, W - tau] + c[:, W:W + 1] - c[:, tau] - 2 * r  # YIN difference function
    seg = (d[:, 1:] * tau[1:] / np.maximum(np.cumsum(d[:, 1:], 1), 1e-12))[:, lo - 1:hi - 1]
    rows = np.arange(len(seg))
    first = np.where((seg < 0.2).any(1), np.argmax(seg < 0.2, 1), np.argmin(seg, 1))
    for _ in range(40):  # walk to the local minimum after the first dip
        nxt = np.minimum(first + 1, seg.shape[1] - 1)
        first = np.where(seg[rows, nxt] < seg[rows, first], nxt, first)
    ap = seg[rows, first]
    v = ap < 0.25
    f0 = SR / (lo + first[v])
    st = 12 * np.log2(f0) if len(f0) > 2 else np.zeros(3)
    return {"b100_3k": round(float(X[(f >= 100) & (f <= 3000)].sum() / X[f >= 20].sum()), 3), "oct_db": [round(10 * math.log10(q / ob.max() + 1e-12)) for q in ob],
            "voiced": round(float(v.mean()), 2), "hnr_db": round(float(np.median(10 * np.log10((1 - ap[v]) / np.maximum(ap[v], 1e-3)))), 1) if v.any() else 0.0,
            "f0_med": round(float(np.median(f0)), 1) if len(f0) else 0.0, "f0_range_st": round(float(np.percentile(st, 95) - np.percentile(st, 5)), 1),
            "f0_step_st": round(float(np.median(np.abs(np.diff(st)))), 2)}
def wav_write(path, q):
    with wave.open(path, "wb") as w:
        w.setnchannels(q.shape[0])
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(q.T.tobytes())

RESULTS, ORDER = {}, []
def build(name, fn, proc, loop=False):
    """Render, master, write 16-bit PCM and measure one output."""
    CUR[0], PROV[name] = name, {"sources": [], "proc": proc}
    y = master(name, fn(), loop)
    q = np.clip(np.round(np.atleast_2d(y) * 32767.0), -32767, 32767).astype("<i2")
    wav_write(os.path.join(OUT, name + ".wav"), q)
    yq = q.astype(np.float64) / 32767.0
    m = {"ch": int(q.shape[0]), "dur": round(q.shape[1] / SR, 3), "peak": round(todb(np.abs(yq).max()), 1),
         "st100": round(st_max(yq if q.shape[0] > 1 else yq[0]), 1), "rms": round(todb(rms(mono_mix(yq))), 1),
         "dc": float(np.abs(yq.mean(1)).max()), "nan": bool(np.isnan(y).any()), "clip": int((np.abs(q) >= 32767).sum())}
    if loop:
        m["seam_pct"], m["seam_edge_db"] = [round(v, 1) for v in seam(yq)]
    if name.startswith("so_amb_"):
        e = 20 * np.log10(np.sqrt(np.convolve(mono_mix(yq) ** 2, np.ones(N(0.1)) / N(0.1), "valid")[:: N(0.05)]) + 1e-9)
        m["quiet_pct"], m["floor"] = round(100 * float(np.mean(e < m["rms"] - 6)), 1), round(float(np.percentile(e, 10)), 1)
    if family(name) in VOCAL:
        m.update(voice_metrics(yq[0]))
    RESULTS[name] = m
    ORDER.append(name)
    print("%-26s %s %5.2fs pk %6.1f st100 %6.1f rms %6.1f dc %.1e clip %d%s" % (
        name, "st" if m["ch"] == 2 else "mo", m["dur"], m["peak"], m["st100"], m["rms"], m["dc"], m["clip"],
        "".join(" %s %s" % (k, m[k]) for k in ("seam_pct", "seam_edge_db", "quiet_pct", "floor", "b100_3k", "oct_db", "voiced", "hnr_db", "f0_med", "f0_range_st", "f0_step_st") if k in m)))

# ---- build list -----------------------------------------------------------------------------------
VP = "formant synthesis (voice(): Rosenberg glottal pulses with jitter/shimmer"
FAMS = [
    ("so_breath_idle", 6, v_breath_idle, VP + "); ragged breath cycles, inhale/exhale colour, one throat catch, creaky weakly-voiced exhales, wet clicks"),
    ("so_groan", 8, v_groan, VP + "); low irregular groan, closed/half-open vowels (mm/uh/oh), vocal fry ending, rasp, throat flutter; six individuals"),
    ("so_orient", 4, v_orient, VP + "); sharp ingressive catch ending in a glottal stop + short creak"),
    ("so_inhale", 4, v_inhale, VP + "); THE TELL: one shared template - rising wet ingressive inhale (breath colour oh->uh->eh->ih, faint rough ingressive phonation 170->280 Hz under the noise, a noise band gliding 0.9 -> 3.2 kHz), rising saliva crackle and bubbles, abrupt glottal stop; variants differ only by 5 % pitch/formant scale and seed"),
    ("so_moan", 6, v_moan, VP + "); alert call: pressed rising-falling moan (x1.8-2.2 of base f0), brief upward voice break, light period doubling, rasp, fry tail, +4 dB presence at 2.9 kHz"),
    ("so_pursuit", 6, v_pursuit, VP + "); 2-4 rough snarl/grunt bursts with period doubling and heavy rasp, sharp intakes between"),
    ("so_attack", 4, v_attack, VP + "); lunge: intake then explosive harsh snarl, saturated, growl/fry decay"),
    ("so_death", 4, v_death, VP + "); final exhale in vocal fry with a hitch, throat gurgle (Minnaert bubbles), mouth closing"),
    ("so_wake", 3, v_wake, VP + "); Sleeper rising: catching inhale with glottal stop, then a low groan with fry"),
    ("so_batter", 4, f_batter, "synthesized door strike (chest/fist body thump, damped steel-door plate modes, latch rattle click train) layered with bart 'clang' (slowed 0.85x, LP 1.8 kHz), rubberduck metal_slam_01 (LP), qubodup DoorClose04 and Cough-E LockedDoorHandleJiggle (HP 400 Hz); variants 0-1 double fist hits, 2-3 single shoulder hits"),
    ("so_bodyfall", 3, f_bodyfall, "three synthesized body impacts (knees, torso, limb: low sine thumps + low-passed noise) with Kenney dropLeather, rubberduck breaking/falling hit (LP 3 kHz), Fantozzi stone scuff and Kenney cloth"),
    ("so_knife_slash", 3, f_knife_slash, "synthesized: noise through a moving log-Gaussian band (1.5 -> 5 kHz -> back), bell envelope, low air layer"),
    ("so_knife_stab", 4, f_knife_stab, "synthesized puncture tick + low thud + bubble squelch and drag friction, with rubberduck 'footstep_wet' squelch (LP 4.2 kHz)"),
    ("so_takedown", 2, f_takedown, "Kenney cloth grab + hand slap, muffled struggle (synth infected voice through a hand: LP 650 Hz), stone scuff, knife-stab layer, fry exhale with gurgle, cloth settle"),
    ("so_shove", 3, f_shove, "Kenney cloth burst, synthesized chest impact, restrained male effort grunt (player formant voice, closed mouth)"),
    ("so_player_breath", 4, lambda k: p_breath(k, 0), VP + ", player speaker); calm-tense nose-in / mouth-out breath with a slight 9 Hz shake"),
    ("so_player_breath_hard", 4, lambda k: p_breath(k, 1), VP + ", player speaker); exerted mouth panting, slightly voiced exhales"),
    ("so_throw", 2, f_throw, "synthesized arm swish (moving band 400 -> 1.5 kHz) + Kenney cloth4 sleeve"),
    ("so_bottle_break", 3, f_bottle, "rubberduck glass breaking + glass falling (HP 1.5 kHz) + rubberduck '100 SFX #2' glass, synthesized bottle-body pop / floor thump and scattered shard tinkles"),
    ("so_bolt_clang", 3, f_bolt, "synthesized steel bolt bounces (free-bar modes 1 : 2.756 : 5.404 : 8.933 from 720-980 Hz, geometric bounce timing, concrete thunk per bounce, final rattle) + rubberduck metal falling (LP 7 kHz); variant 2 adds a Thimras metal step (steel grate)"),
    ("so_drip", 6, lambda k: f_drip(k, IRS[0]), "synthesized drop: impact tick + Minnaert bubble (r 1.6-4 mm, rising chirp), some with a second droplet, through a synthesized large-concrete-room IR (RT60 2.4 s), tail faded at 0.6 s"),
]
ONE = [
    ("so_feed_loop", f_feed_loop, "4 s seamless loop: 7 irregular chew/squelch events (bubbles, wet crackle, low tearing thud), rubberduck 'footstep_wet' squelches (LP 3 kHz), tearing friction, a swallow, two muffled grunts, all placed circularly; muffled nasal fry breathing track equal-power crossfaded tail-into-head", True),
    ("so_grab_struggle_loop", f_grab_loop, "3 s seamless loop: Kenney cloth 1-4 rustles, two strained player grunts, three infected snarls (formant synth), Fantozzi stone scuffs and a cloth rub bed, all placed circularly", True),
    ("so_flashlight_on", lambda: f_click(3300, "3.ogg", 0.7), "'10 Clicks and Switches' click.3 + synthesized plastic switch modes (2.3/4.1/6.7 kHz), press + latch", False),
    ("so_flashlight_off", lambda: f_click(3301, "4.ogg", 0.0), "'10 Clicks and Switches' click.4 + synthesized plastic switch modes, single click", False),
    ("so_supp_thread", f_supp_thread, "synthesized threading: 4 turns of thread ticks (Poisson, slowing) through steel-tube modes (2.65/4.9/7.4/9.8 kHz) + scrape noise, Kenney leather re-grips, low-level bart workshop ratchet (HP 1.5 kHz)", False),
    ("so_supp_seat", f_supp_seat, "synthesized metal seat click (1.9/3.4/5.6/8.1 kHz modes + 650 Hz body) + Kenney metalClick", False),
    ("so_pickup_ammo", lambda: f_pickup(1), "Kenney handleSmallLeather (pouch), BMacZero clink2, Kenney handleCoins2 (HP 800 Hz), synthesized cartridge ticks", False),
    ("so_pickup_item", lambda: f_pickup(0), "Kenney handleSmallLeather + beltHandle1 + cloth3, bart workshop clink1, small synthesized thump", False),
    ("so_heal", f_heal, "rubberduck paper_01 + synthesized packet tear crackle, three bandage wraps (synth friction + Kenney cloth), tape rip crackle, Kenney leather, soft pat", False),
    ("so_listen_in", lambda: f_listen(1), "synthesized low pressure swell: low-passed noise (160 Hz) + 46 Hz tone, rising", False),
    ("so_listen_out", lambda: f_listen(0), "synthesized low pressure release: low-passed noise (160 Hz) + 46 Hz tone, falling", False),
    ("so_title_hit", f_title, "synthesized sub impact (62 -> 33 Hz) + bart clang #10 slowed 0.55x + rubberduck metal_slam_01 slowed 0.7x + 26 inharmonic steel modes 70-3400 Hz (decays 1.2-4 s), synthesized hall IR (RT60 3.2 s), LP 6 kHz", False),
    ("so_amb_dead_facility", a_dead_facility, "28 s stereo loop: coherent 31/46.5/62/93 Hz structural drone + sub noise (identical L/R), faint decorrelated air, clustered thermal metal ticks, two far creaks (Kenney creak1/2 slowed 0.45-0.5x) and a far structural knock (bart clang #3 slowed 0.6x, LP 700 Hz) through a synthesized stereo IR (RT60 2.8 s, coherent below 250 Hz); floor 9 dB under the long-term level, every layer circular", True),
    ("so_amb_pump_dark", a_pump_dark, "26 s stereo loop: rubberduck loop_water_02 channel trickle (segments chained with equal-power crossfades, then tail-into-head), three drip sources at fixed positions with irregular periods (Minnaert drops), hollow tank resonance (38/114/190 Hz band noise, coherent), two distant tank knocks; synthesized pump-hall IR (RT60 3.2 s)", True),
    ("so_amb_distant_infected", a_distant_infected, "30 s stereo loop: mostly silence over a very low coherent drone (12 dB under the long-term level); two distant groans and one moan (formant synth, LP 1.6 kHz) and a far five-hit door battering (synth door strikes, LP 700 Hz), all 85-90 % wet in a synthesized IR (RT60 3.6 s)", True),
]
IRS = []
def main():
    os.makedirs(OUT, exist_ok=True)
    only = sys.argv[1:]  # optional family names: rebuild just those (no doc / preview)
    IRS.append(make_ir(2801, 2.4, 0.6, 0.018, 8, 0.05))
    for fam, cnt, fn, proc in FAMS:
        for k in range(cnt if not only or fam in only else 0):
            build("%s_%d" % (fam, k), (lambda f=fn, k=k: f(k)), proc)
    for name, fn, proc, loop in ONE:
        if not only or name in only:
            build(name, fn, proc, loop)
    if not only:
        write_doc()
        write_preview()
    bad = [n for n, m in RESULTS.items() if m["nan"] or m["clip"] or m["peak"] > -0.9 or m["dc"] > 1e-3]
    print("files: %d  problems: %s" % (len(RESULTS), bad or "none"))

# ---- documentation + preview ----------------------------------------------------------------------
def _meta(src):
    with open(os.path.join(RAW, src, "SOURCE.json"), encoding="utf-8") as fh:
        return json.load(fh)
def _author(m):
    a = re.sub(r"\s+\)", ")", m["author"]).replace("|", "/")
    return a.split("@")[0] + " (OpenGameArt user)" if "@" in a else a
DOC_HEAD = """# SILENT OUTBREAK audio (assets/audio/so_*) - sources and processing

Rebuild: `python -I tools/outbreak/audio_outbreak.py` (no downloads; every recording was already in staging/audio/raw/, see docs/SOURCES_AUDIO*.md). It rewrites all so_*.wav in assets/audio/, this file and the audition montage staging/outbreak_audio_preview.mp3 (not a game asset). `python -I tools/outbreak/audio_outbreak.py so_moan so_groan` rebuilds only the named families.
All recordings are CC0 1.0 (licence recorded in staging/audio/raw/<id>/SOURCE.json, verified on the asset page when fetched). Everything else is synthesized by tools/outbreak/audio_outbreak.py (first-party work of this project). No CC-BY / CC-BY-SA / unclear material is used.
Format: 16-bit PCM WAV, 48 kHz, no dither; mono for every positional sound, stereo only for the so_amb_* beds. Variants are name_0, name_1, ... (Sfx.stream() picks one at random).
Loops (so_feed_loop, so_grab_struggle_loop, so_amb_*) have no fades and need loop mode set on import.

## Voice synthesis

Infected voices are source-filter synthesis, not recordings: a Rosenberg glottal-flow pulse train generated period by period (jitter 2-4 %, shimmer 12-45 %, alternating-period doubling for roughness, blend into vocal fry at 29-48 Hz), pitch-synchronous aspiration plus turbulent breath noise (a brighter colour for inhalation), a false-fold rasp (noise amplitude-modulated at f0/2), five cascade formant resonators morphing between vowel targets with slow formant wobble and a higher-pole correction, applied as a time-varying minimum-phase filter (1024-sample Hann frames, hop 256, linear convolution per frame, overlap-add), lip-closure low-pass, a breathy 2-8.5 kHz aspiration bypass, 20-30 Hz throat flutter, wet clicks (Poisson impulses through 1.7/3.6 kHz resonances), Minnaert bubble gurgles, and mild tanh saturation for the loud calls. Six individuals (f0 66-128 Hz, formant scale 0.90-1.13, different breathiness and jitter) are rotated over the variants. The alert tell (so_inhale) deliberately uses one template for every infected so it stays recognisable.

Objective voice checks (per file in the table): b100_3k = share of energy 100-3000 Hz; octaves = energy of the octaves 75-150 ... 4800-9600 Hz relative to the loudest octave; YIN analysis of active 40 ms frames: voiced = share with aperiodicity < 0.25, HNR = median harmonics-to-noise ratio of voiced frames (natural breathy / rough voice: about 5-12 dB; a clean synthetic buzz would be 20+ dB), f0 = median, range = 5-95 % f0 range in semitones, step = median frame-to-frame f0 change in semitones (no constant pitch). Low-f0 readings (40-60 Hz) are vocal fry and period doubling.

## Source assets

| id (raw/ dir) | asset | author | licence | page |
|---|---|---|---|---|"""
DOC_LOUD = """
## Loudness

Level = max 100 ms RMS (hop 10 ms, dBFS) per family target, every variant set to the same value (= family median); the three beds use long-term RMS. Peaks are held at or under -1 dBFS by a look-ahead gain-riding limiter (one-shots) - no clipping. Loops: seam = end->start sample step as a percentile of all in-file steps (anything under ~P99 is inaudible) and the RMS difference of the last/first 50 ms. Beds: quiet = share of 100 ms windows more than 6 dB under the long-term RMS; floor = 10th percentile of 100 ms levels (space between events).

| file | ch | s | peak dBFS | max 100 ms RMS | RMS | target | notes |
|---|---|---|---|---|---|---|---|"""
def write_doc():
    L = [DOC_HEAD]
    for s in sorted({s for n in ORDER for s, _ in PROV[n]["sources"]}):
        m = _meta(s)
        lic = "CC0" if m["licenses"] == ["CC0"] else "CC0 (dual-licensed: %s; used under CC0)" % " / ".join(m["licenses"])
        L.append("| %s | %s | %s | %s | %s |" % (s, m["title"], _author(m), lic, m["page"]))
    L.append(DOC_LOUD)
    for n in ORDER:
        m, note = RESULTS[n], []
        if "seam_pct" in m:
            note.append("seam P%.0f, edge %.1f dB" % (m["seam_pct"], m["seam_edge_db"]))
        if "quiet_pct" in m:
            note.append("quiet %.0f %%, floor %.1f dBFS" % (m["quiet_pct"], m["floor"]))
        if "b100_3k" in m:
            note.append("b100_3k %.2f; octaves %s dB; voiced %.2f, HNR %.1f dB, f0 %.0f Hz, range %.1f st, step %.2f st" % (
                m["b100_3k"], "/".join("%d" % q for q in m["oct_db"]), m["voiced"], m["hnr_db"], m["f0_med"], m["f0_range_st"], m["f0_step_st"]))
        L.append("| %s | %d | %.2f | %.1f | %.1f | %.1f | %d | %s |" % (n, m["ch"], m["dur"], m["peak"], m["st100"], m["rms"], TARGET[family(n)], "; ".join(note)))
    L += ["", "## Output files", ""]
    for f in dict.fromkeys(family(n) for n in ORDER):
        ns = [x for x in ORDER if family(x) == f]
        srcs = list(dict.fromkeys(s for x in ns for s in PROV[x]["sources"]))
        L.append("### %s" % (", ".join(x + ".wav" for x in ns) if len(ns) < 3 else "%s_0..%d.wav" % (f, len(ns) - 1)))
        L.append("- processing: %s" % PROV[ns[0]]["proc"])
        L += ["- source: fully synthesized (tools/outbreak/audio_outbreak.py)"] if not srcs else []
        for s, rel in srcs:
            m = _meta(s)
            L.append("- source: \"%s\" by %s, file `%s` - %s - licence CC0" % (m["title"], _author(m), rel[2:] if rel.startswith("x/") else rel, m["page"]))
        L.append("")
    with open(DOC, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(L) + "\n")
def write_preview():
    """Audition montage of every output (beds: first 14 s, loops played twice), mp3 in staging/."""
    parts, gap = [], np.zeros((2, N(0.45)))
    for n in ORDER:
        with wave.open(os.path.join(OUT, n + ".wav")) as w:
            ch = w.getnchannels()
            a = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float64).reshape(-1, ch).T / 32767.0
        a = np.vstack([a, a]) if ch == 1 else fade(a[:, : N(14.0)], 0, 1.0)
        parts += [np.tile(a, 2) if n.endswith("_loop") else a, gap]
    tmp = os.path.join(ROOT, "staging", "_outbreak_preview_tmp.wav")
    q = np.clip(np.round(np.concatenate(parts, 1) * 32767), -32767, 32767).astype("<i2")
    wav_write(tmp, q)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", tmp, "-codec:a", "libmp3lame", "-q:a", "3", PREVIEW], check=True)
    os.remove(tmp)
    print("preview:", PREVIEW, "%.0f s" % (q.shape[1] / SR))
if __name__ == "__main__":
    main()
