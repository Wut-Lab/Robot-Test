# Three biome themes for later use, rendered on circular buffers so each loops seamlessly.
#   rust_dunes.ogg   - desert / wasteland: D Phrygian dominant, oud-like plucks, frame drum, drone, zills, hot wind (90 BPM, 128 s)
#   frostline.ogg    - snow and ice: E Lydian, glass bells, ice tinkles, breath pads, sub swells, thin cold wind (free time, 120 s)
#   fungal_marsh.ogg - glowing swamp: A Dorian, marimba groove, round bass, bubbles, frogs, drips, shaker (96 BPM, 120 s)
# Usage: python3 gen_biomes.py <out dir>   (needs numpy and ffmpeg with libvorbis)
import numpy as np, wave, sys, os
OUT = sys.argv[1] if len(sys.argv) > 1 else '.'; SR = 22050
def hz(m): return 440.0 * 2 ** ((m - 69) / 12)
def env(n, a, r):
    e = np.ones(n); a = max(1, int(a * SR)); r = max(1, int(r * SR)); a = min(a, n); r = min(r, n)
    e[:a] = 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, a)); e[-r:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, r)); return e

class Track:
    def __init__(s, secs, seed):
        s.N = int(secs * SR); s.L = np.zeros(s.N); s.R = np.zeros(s.N); s.rng = np.random.default_rng(seed); s.secs = secs
        s.F = np.fft.rfftfreq(s.N, 1 / SR)
    def fit(s, f): return round(f * s.secs) / s.secs   # whole cycles per loop, so continuous tones wrap cleanly
    def put(s, sig, t, pan=0.0):
        idx = (int(t * SR) + np.arange(len(sig))) % s.N
        np.add.at(s.L, idx, sig * np.cos((pan + 1) * np.pi / 4)); np.add.at(s.R, idx, sig * np.sin((pan + 1) * np.pi / 4))
    def whole(s, sig, pan=0.0):  # a continuous layer the length of the loop
        s.L += sig * np.cos((pan + 1) * np.pi / 4); s.R += sig * np.sin((pan + 1) * np.pi / 4)
    def slow(s, seed, fmax):
        x = np.random.default_rng(seed).standard_normal(s.N); x = np.fft.irfft(np.fft.rfft(x) * (s.F < fmax), s.N); x -= x.min(); return x / x.max()
    def band(s, x, lo, hi):
        g = 1 / (1 + ((s.F - (lo + hi) / 2) / ((hi - lo) / 2)) ** 2); return np.fft.irfft(np.fft.rfft(x) * g, s.N)
    def noise_layer(s, seed, lo, hi):
        x = s.band(np.random.default_rng(seed).standard_normal(s.N), lo, hi); return x / np.abs(x).max()
    def verb(s, x, seed, sec, damp, decay=1.4):
        r = np.random.default_rng(seed); n = int(sec * SR); tt = np.arange(n) / SR
        ir = r.standard_normal(n) * np.exp(-tt * decay); ir[:int(0.025 * SR)] = 0; ir /= np.sqrt((ir ** 2).sum())
        h = np.zeros(s.N); h[:n] = ir; y = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(h), s.N)
        return np.fft.irfft(np.fft.rfft(y) / (1 + (s.F / damp) ** 2), s.N)
    def render(s, name, peak, wet, dry, sec=4.0, damp=4000, decay=1.4):
        L = s.L * dry + s.verb(s.L, 1, sec, damp, decay) * wet; R = s.R * dry + s.verb(s.R, 2, sec, damp, decay) * wet
        m = np.stack([L, R], 1); m = m / np.abs(m).max() * peak
        raw = os.path.join(OUT, name + '_raw.wav'); d = (np.clip(m, -1, 1) * 32767).astype('<i2')
        with wave.open(raw, 'wb') as w: w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(d.tobytes())
        os.system(f'ffmpeg -loglevel error -y -i {raw} -c:a libvorbis -q:a 3 {os.path.join(OUT, name + ".ogg")}'); os.remove(raw)

# ---------- instruments ----------
def pluck(f, dur, bright=0.5, damp=0.996, seed=0):  # Karplus-Strong string (oud / bass)
    n = int(dur * SR); p = max(2, int(SR / f)); r = np.random.default_rng(seed)
    buf = r.uniform(-1, 1, p); buf = np.convolve(buf, np.ones(3) / 3, 'same') * (0.6 + bright * 0.4)
    out = np.zeros(n); b = buf.copy(); i = 0
    for k in range(n):
        out[k] = b[i]; nxt = (i + 1) % p
        b[i] = damp * 0.5 * (b[i] + b[nxt])  # the classic averaging filter: high partials die first
        i = nxt
    out *= np.minimum(1, np.arange(n) / (0.002 * SR)); out[-200:] *= np.linspace(1, 0, 200); return out
def bell(f, dur, decay=1.2, ratio=3.5, idx=1.2):  # FM bell / glass
    t = np.arange(int(dur * SR)) / SR
    x = np.sin(2 * np.pi * f * t + idx * np.exp(-t * 3) * np.sin(2 * np.pi * f * ratio * t)) * np.exp(-t * decay)
    return x * np.minimum(1, t * 400)
def mallet(f, dur=1.2):  # marimba-ish: fundamental, 4x partial, a woody tick
    t = np.arange(int(dur * SR)) / SR
    x = np.sin(2 * np.pi * f * t) * np.exp(-t * 4.5) + 0.35 * np.sin(2 * np.pi * f * 4 * t) * np.exp(-t * 14) + 0.15 * np.sin(2 * np.pi * f * 9.9 * t) * np.exp(-t * 40)
    return x * np.minimum(1, t * 600)
def pad(tr, m, t, dur, amp, a=2.5, r=3.0, saw=0.0, pans=(-0.6, 0, 0.6)):
    n = int(dur * SR); tt = np.arange(n) / SR
    for det, pan in zip((-0.07, 0.0, 0.08), pans):
        f = hz(m) * 2 ** (det / 12); ph = 2 * np.pi * f * tt + tr.rng.uniform(0, 6)
        x = np.sin(ph) + saw * (0.5 * np.sin(2 * ph) + 0.33 * np.sin(3 * ph) + 0.25 * np.sin(4 * ph))
        x *= 1 + 0.15 * np.sin(2 * np.pi * tr.rng.uniform(0.07, 0.2) * tt)
        tr.put(x * env(n, a, r) * amp, t, pan)
def noise_hit(n, lo, hi, seed, decay):
    x = np.random.default_rng(seed).standard_normal(n); F = np.fft.rfftfreq(n, 1 / SR); g = 1 / (1 + ((F - (lo + hi) / 2) / ((hi - lo) / 2)) ** 2)
    x = np.fft.irfft(np.fft.rfft(x) * g, n); x /= np.abs(x).max(); return x * np.exp(-np.arange(n) / SR * decay)

# ================= RUST DUNES =================
tr = Track(128.0, 21); r = tr.rng; BEAT = 60 / 90; BAR = BEAT * 4; NB = 48
SC = [50, 51, 54, 55, 57, 58, 60, 62, 63, 66, 67, 69, 70, 72, 74]  # D Phrygian dominant over two octaves (D3..D5)
# drone: D and A, slightly beating, breathing slowly
tt = np.arange(tr.N) / SR
for f, a, pan in ((hz(38), 0.16, -0.3), (hz(38) * 1.003, 0.12, 0.3), (hz(45), 0.08, 0.0), (hz(50), 0.05, 0.1)):
    f = tr.fit(f); ph = 2 * np.pi * f * tt
    x = np.sin(ph) + 0.4 * np.sin(2 * ph) + 0.25 * np.sin(3 * ph) + 0.12 * np.sin(5 * ph)
    tr.whole(x * a * (0.7 + 0.3 * tr.slow(30 + int(f), 0.05)), pan)
# hot wind
tr.whole(tr.noise_layer(31, 200, 1400) * (0.2 + 0.8 * tr.slow(32, 0.04) ** 2) * 0.07, -0.5)
tr.whole(tr.noise_layer(33, 250, 1600) * (0.2 + 0.8 * tr.slow(34, 0.04) ** 2) * 0.07, 0.5)
# frame drum: a maqsum-like groove (doum . tek . . tek . doum-tek pattern on eighths); sparse in the opening bars
def doum(seed):
    n = int(0.5 * SR); t = np.arange(n) / SR; return np.sin(2 * np.pi * np.cumsum(75 - 30 * t / 0.5) / SR) * np.exp(-t * 9) + noise_hit(n, 60, 300, seed, 30) * 0.3
def tek(seed):
    n = int(0.12 * SR); return noise_hit(n, 1800, 4500, seed, 45) * 0.6 + np.sin(2 * np.pi * 420 * np.arange(n) / SR) * np.exp(-np.arange(n) / SR * 50) * 0.3
PAT = [('D', 0), ('T', 1), ('T', 3), ('D', 4), ('T', 6)]
for b in range(NB):
    t0 = b * BAR; full = 4 <= b < 44
    for kind, e in PAT:
        if not full and kind == 'T' and e != 6: continue
        acc = 1.0 if e in (0, 4) else 0.7
        tr.put((doum(b * 10 + e) * 0.55 if kind == 'D' else tek(b * 10 + e) * 0.35) * acc * r.uniform(0.85, 1.0), t0 + e * BEAT / 2 + r.normal(0, 0.004), -0.15 if kind == 'D' else 0.2)
    if 16 <= b < 40 and b % 2:  # a ghosted roll in the busy middle
        for k in range(3): tr.put(tek(900 + b * 3 + k) * 0.15, t0 + (7 + k / 3) * BEAT / 2, 0.3)
    if b % 4 == 0:  # finger cymbals
        n = int(1.8 * SR); t = np.arange(n) / SR; z = (np.sin(2 * np.pi * 3150 * t) + 0.6 * np.sin(2 * np.pi * 4730 * t)) * np.exp(-t * 3)
        tr.put(z * 0.06, t0, 0.5); tr.put(z * 0.04, t0 + BEAT * 0.5, -0.5)
# oud: phrases built from short motifs on the scale, answering each other; denser in the middle
def phrase(start_bar, bars, density, octave, seed):
    rr = np.random.default_rng(seed); pos = 7 + octave * 7; t = start_bar * BAR; end = (start_bar + bars) * BAR
    rhythm = [[1, 1, 2], [0.5, 0.5, 1, 2], [1.5, 0.5, 2], [0.5, 0.5, 0.5, 0.5, 2]]
    while t < end - BEAT:
        for d in rhythm[rr.integers(0, len(rhythm))]:
            if t >= end - BEAT: break
            pos = int(np.clip(pos + rr.choice([-2, -1, -1, 1, 1, 2, 0]), 0, len(SC) - 1))
            if rr.random() < density:
                f = hz(SC[pos]); dur = min(2.5, d * BEAT + 0.8)
                tr.put(pluck(f, dur, 0.6, seed=int(rr.integers(1e6))) * 0.32, t + rr.normal(0, 0.006), rr.uniform(-0.2, 0.3))
                if d >= 1 and rr.random() < 0.35:  # oud tremolo flourish on long notes
                    for k in range(1, 4): tr.put(pluck(f, 0.3, 0.7, seed=int(rr.integers(1e6))) * 0.14, t + k * BEAT / 8, 0.1)
            t += d * BEAT
        # land on D at the end of each phrase
        tr.put(pluck(hz(SC[7 if octave else 0]), 2.5, 0.5, seed=int(rr.integers(1e6))) * 0.3, t, 0.0); t += 2 * BEAT
for i, (sb, nb, dens, octv) in enumerate([(4, 4, 0.55, 0), (10, 4, 0.6, 0), (16, 4, 0.8, 1), (20, 4, 0.8, 0), (24, 4, 0.85, 1), (28, 4, 0.85, 1), (32, 4, 0.75, 0), (38, 4, 0.6, 0)]):
    phrase(sb, nb, dens, octv, 100 + i)
# low plucked bass on the doum, through the middle
for b in range(8, 44):
    for e, m in ((0, 38), (4, 38 if b % 4 < 2 else 43)):
        tr.put(pluck(hz(m), 0.9, 0.3, 0.995, seed=b * 7 + e) * 0.3, b * BAR + e * BEAT / 2, 0.0)
# heat haze: a high shimmering pad in the busy middle section
for b in range(16, 40, 4): pad(tr, 74 if b % 8 else 69, b * BAR, BAR * 4 + 2, 0.025, a=3, r=3)
tr.render('rust_dunes', 0.6, 0.45, 0.75, sec=3.0, damp=3500, decay=1.8)
print('rust_dunes done')

# ================= FROSTLINE =================
tr = Track(120.0, 41); r = tr.rng; CL = 10.0
CH = [[52, 59, 63, 66, 68], [49, 56, 59, 63, 64], [45, 52, 56, 63, 61], [47, 54, 58, 61, 66]]  # Emaj9, C#m(add9), Amaj7#11, B6/9
for i in range(12):
    c = CH[i % 4]; t = i * CL
    for m in c: pad(tr, m, t, CL + 4, 0.035, a=4, r=5)
    pad(tr, c[0] - 12, t, CL + 3, 0.04, a=3, r=4, pans=(0, 0, 0))
    # glass arpeggio: slow, ping-pong, rising then settling; sparser at the start and end of the loop
    notes = [m + 24 for m in c[1:]] + [c[2] + 36]
    step = 0.62 if 2 <= i < 10 else 1.25
    for k, m in enumerate(notes if i % 2 == 0 else notes[::-1]):
        tr.put(bell(hz(m), 5.0, 1.0, 3.5, 0.8) * 0.07, t + 0.4 + k * step, -0.7 if k % 2 else 0.7)
    # a celesta answer in the middle section
    if 4 <= i < 8:
        mot = [c[1] + 24, c[3] + 24, c[2] + 24, c[1] + 24 + (2 if i % 2 else 0)]
        for k, m in enumerate(mot): tr.put(bell(hz(m), 3.0, 2.2, 2.0, 0.5) * 0.08, t + 5.0 + k * 0.45, 0.2)
# ice tinkles: tiny high plinks in little clusters
for k in range(70):
    t0 = r.uniform(0, 120); n = int(r.integers(1, 4))
    for j in range(n): tr.put(bell(r.uniform(3500, 6500), 0.5, 9.0, 1.41, 0.4) * r.uniform(0.01, 0.025), t0 + j * r.uniform(0.04, 0.12), r.uniform(-0.9, 0.9))
# sub swells under every second chord
for i in range(0, 12, 2):
    n = int(16 * SR); t = np.arange(n) / SR; tr.put(np.sin(2 * np.pi * hz(28) * t) * np.sin(np.pi * t / 16) ** 2 * 0.12, i * CL, 0)
# breath: soft filtered noise swelling with the chords, and a thin whistling wind
tr.whole(tr.noise_layer(42, 300, 900) * (0.3 + 0.7 * tr.slow(43, 0.06)) * 0.035, -0.4)
w = tr.noise_layer(44, 1200, 2600) * tr.slow(45, 0.05) ** 3 * 0.05; tr.whole(w, 0.5)
whf = 900 + 500 * tr.slow(46, 0.03); tr.whole(np.sin(2 * np.pi * np.cumsum(whf) / SR) * tr.slow(47, 0.04) ** 4 * 0.01, 0.2)
tr.render('frostline', 0.55, 0.9, 0.5, sec=6.0, damp=6000, decay=0.9)
print('frostline done')

# ================= FUNGAL MARSH =================
tr = Track(120.0, 61); r = tr.rng; BEAT = 60 / 96; BAR = BEAT * 4; NB = 48
CH = [[57, 60, 64, 67], [50, 57, 60, 66], [55, 59, 62, 64], [52, 55, 59, 62]]  # Am7, D9(no 3rd), G6, Em7  (A Dorian)
ROOT = [45, 50, 43, 40]
# marimba ostinato on 16ths: a syncopated figure through the chord tones
FIG = [0, None, 2, 1, None, 3, None, 2, 0, None, 1, None, 3, 2, None, 1]
for b in range(NB):
    c = CH[(b // 2) % 4]; t0 = b * BAR; intro = b < 4 or b >= 44
    for k, deg in enumerate(FIG):
        if deg is None or (intro and k % 4): continue
        m = c[deg] + (12 if (b % 8 >= 4 and k in (5, 12)) else 0)
        tr.put(mallet(hz(m)) * (0.22 if k % 4 == 0 else 0.15) * r.uniform(0.85, 1.0), t0 + k * BEAT / 4 + r.normal(0, 0.003), -0.35 + 0.7 * (deg / 3))
    # round bass: on 1 and the "and" of 2, with a little pickup
    if not intro:
        rt = ROOT[(b // 2) % 4]
        for e, m in ((0, rt), (1.5, rt), (3.5, rt + 7)):
            n = int(0.7 * SR); t = np.arange(n) / SR; f = hz(m) * (1 + 0.5 * np.exp(-t * 40))
            tr.put(np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 4) * np.minimum(1, t * 300) * 0.4, t0 + e * BEAT, 0.0)
    # shaker on 8ths with an accent on the off-beats
    if 8 <= b < 44:
        for k in range(8):
            tr.put(noise_hit(int(0.07 * SR), 5000, 9000, b * 8 + k, 60) * (0.07 if k % 2 else 0.035), t0 + k * BEAT / 2 + r.normal(0, 0.004), 0.45)
    # warm pad every 2 bars
    if b % 2 == 0:
        for m in c: pad(tr, m - 12, t0, BAR * 2 + 1.5, 0.018, a=1.5, r=2.0, saw=0.4)
# a lazy lead melody on soft mallets (an octave up) in the middle
MEL = [(0, 76), (1.5, 74), (2, 72), (3, 69), (4.5, 72), (6, 74), (7, 76), (8, 79), (9.5, 76), (10, 74), (12, 72), (13.5, 69), (14, 71), (16, 69)]
for rep in (16, 32):
    for beat, m in MEL: tr.put(mallet(hz(m), 1.6) * 0.16, rep * BAR + beat * BEAT, 0.25)
# bubbles: little rising blips in clusters
for k in range(90):
    t0 = r.uniform(0, 120); n = int(r.integers(1, 5)); pan = r.uniform(-0.8, 0.8)
    for j in range(n):
        d = r.uniform(0.03, 0.06); m = int(d * SR); t = np.arange(m) / SR; f0 = r.uniform(250, 600)
        tr.put(np.sin(2 * np.pi * np.cumsum(f0 * (1 + 1.5 * t / d)) / SR) * np.sin(np.pi * t / d) * 0.05, t0 + j * r.uniform(0.05, 0.15), pan)
# frogs: two croakers answering each other
def croak(f, d, seed):
    n = int(d * SR); t = np.arange(n) / SR; x = noise_hit(n, f * 0.7, f * 1.6, seed, 0) * 0.5 + np.sin(2 * np.pi * f * t)
    return x * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 28 * t))) * np.sin(np.pi * t / d) ** 0.5
for t0 in np.arange(6, 120, 13.0):
    tr.put(croak(180, 0.35, int(t0)) * 0.06, t0 + r.uniform(0, 2), -0.7)
    if r.random() < 0.7: tr.put(croak(240, 0.25, int(t0) + 1) * 0.05, t0 + r.uniform(2.5, 4), 0.7)
# drips
for k in range(18):
    m = int(0.12 * SR); t = np.arange(m) / SR; f = 1400 - 700 * t / 0.12 + 1600 * np.maximum(0, t - 0.06) / 0.06
    tr.put(np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 30) * 0.05, r.uniform(0, 120), r.uniform(-0.6, 0.6))
# night insects bed
tr.whole(tr.noise_layer(62, 2500, 6000) * (0.5 + 0.5 * np.abs(np.sin(2 * np.pi * tr.fit(6.0) * np.arange(tr.N) / SR))) * 0.012, 0.0)
tr.render('fungal_marsh', 0.6, 0.6, 0.7, sec=3.5, damp=4500, decay=1.5)
print('fungal_marsh done')
