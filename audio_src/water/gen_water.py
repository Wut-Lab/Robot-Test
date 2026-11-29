"""Generates the lake lapping and stream babbling loops (assets/audio/lake_lap.ogg, stream.ogg).
Run from the repo root: python3 audio_src/water/gen_water.py  (needs numpy and ffmpeg)."""
import subprocess, numpy as np

SR = 44100
rng = np.random.default_rng(7)


def lowpass(x, cutoff):
    """One-pole low-pass, run forward and back so it has no phase lag."""
    a = np.exp(-2 * np.pi * cutoff / SR)
    for _ in range(2):
        y = np.empty_like(x); acc = 0.0
        for i, v in enumerate(x):
            acc = (1 - a) * v + a * acc; y[i] = acc
        x = y[::-1]
    return x


def band(x, lo, hi):
    return lowpass(x, hi) - lowpass(x, lo)


def loop_fade(x, sec=0.5):
    """Crossfade the tail into the head so the loop has no click."""
    n = int(sec * SR); t = np.linspace(0, 1, n)
    head = x[:n] * t + x[-n:] * (1 - t)
    return np.concatenate([head, x[n:-n]])


def save(x, name):
    x = x / np.max(np.abs(x)) * 0.7
    st = np.stack([x, np.roll(x, 900)], 1)  # a little width
    pcm = (st * 32767).astype('<i2').tobytes()
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-f', 's16le', '-ar', str(SR), '-ac', '2', '-i', '-',
                    '-c:a', 'libvorbis', '-q:a', '3', f'assets/audio/{name}.ogg'], input=pcm, check=True)


def lake(sec=10.5):
    n = int(sec * SR); t = np.arange(n) / SR
    out = band(rng.standard_normal(n), 120, 900) * 0.25  # soft constant wash
    for start in np.cumsum(rng.uniform(0.9, 2.2, 20)):   # small waves slapping the shore
        if start > sec - 1.2: break
        i = int(start * SR); m = int(rng.uniform(0.5, 0.9) * SR)
        env = np.sin(np.linspace(0, np.pi, m)) ** 3
        out[i:i + m] += band(rng.standard_normal(m), 200, rng.uniform(1100, 1800)) * env * rng.uniform(0.6, 1.0)
    for start in rng.uniform(0, sec - 0.2, 26):           # tiny plips
        i = int(start * SR); m = int(0.06 * SR); tt = np.arange(m) / SR
        f = rng.uniform(500, 900) * (1 + 2.5 * tt / 0.06)
        out[i:i + m] += np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt * 70) * 0.09
    return loop_fade(out)


def stream(sec=8.5):
    n = int(sec * SR)
    out = band(rng.standard_normal(n), 300, 3500) * 0.5   # rushing water
    wob = lowpass(rng.standard_normal(n), 3) * 40 + 1     # the rush swells and eases
    out *= np.clip(wob, 0.4, 1.6)
    for start in rng.uniform(0, sec - 0.1, 220):          # bubbling: quick rising blips
        i = int(start * SR); m = int(rng.uniform(0.02, 0.05) * SR); tt = np.arange(m) / SR
        f = rng.uniform(600, 1800) * (1 + 3 * tt / (m / SR))
        out[i:i + m] += np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt * 90) * rng.uniform(0.04, 0.12)
    return loop_fade(out)


save(lake(), 'lake_lap')
save(stream(), 'stream')
