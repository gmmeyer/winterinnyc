#!/usr/bin/env python3
"""The sounds of the first morning at home, made from nothing with numpy: a steam radiator, a kettle put on, a letter unfolded, a coat,
and a tap.

    python3 tools/winter/story_sounds.py [OUTDIR]      (default web/public/audio; needs ffmpeg for the AAC)
"""
import subprocess, sys, tempfile, wave
from pathlib import Path
import numpy as np
from quest_sounds import RATE, add, band, seconds

rng = np.random.default_rng(1978)
noise = lambda t: rng.normal(size=len(t))


def radiator():
    """Steam: a valve's long breath, water ticking in the pipe, a knock from somewhere under the floor. Ends met so that it loops."""
    length, lap = 11.0, 1.0
    t = seconds(length + lap)
    breath = 0.35 + 0.65 * np.clip(np.sin(2 * np.pi * t / 5.5 - 0.6), 0, 1) ** 1.4
    out = band(noise(t), 2600, 7500) * breath * 0.16 + band(noise(t), 90, 300) * 0.05
    for at in (1.9, 2.15, 2.36, 6.4, 7.7, 7.86, 9.6):
        p = seconds(0.4)
        f = rng.uniform(640, 820)
        add(out, at, sum(a * np.sin(2 * np.pi * f * m * p) * np.exp(-p * d) for m, a, d in ((1, 1, 30), (2.71, 0.5, 45), (5.2, 0.25, 70))) * rng.uniform(0.15, 0.4))
    n, k = int(length * RATE), int(lap * RATE)
    w = np.linspace(0, 1, k)
    out[:k] = out[:k] * np.sqrt(w) + out[n:n + k] * np.sqrt(1 - w)
    return out[:n]


def kettle():
    """Set down, the switch, and the water beginning to think about it."""
    out = np.zeros(int(5.2 * RATE))
    p = seconds(0.35)
    add(out, 0.02, (np.sin(2 * np.pi * 520 * p) * np.exp(-p * 26) + 0.6 * np.sin(2 * np.pi * 1370 * p) * np.exp(-p * 34) + band(noise(p), 200, 2500) * np.exp(-p * 60) * 0.5) * 0.7)
    p = seconds(0.05)
    add(out, 0.55, (np.sin(2 * np.pi * 1900 * p) * 0.4 + band(noise(p), 1200, 8000)) * np.exp(-p * 170) * 0.7)
    t = seconds(4.4)
    rise = np.clip(t / 3.2, 0, 1) ** 2 * np.clip((4.4 - t) / 1.0, 0, 1)
    add(out, 0.75, band(noise(t), 260, 1500) * rise * 0.22)
    for _ in range(130):
        at = 0.9 + 4.0 * rng.random() ** 0.5
        p = seconds(0.03)
        add(out, min(at, 5.1), np.sin(2 * np.pi * rng.uniform(500, 1500) * p * (1 + 4 * p)) * np.exp(-p * 150) * 0.10 * np.interp(at, (0.9, 3.8, 5.0), (0.1, 1, 0.1)))
    return out


def letter():
    """Two folds of good paper opened, and smoothed flat."""
    out = np.zeros(int(1.15 * RATE))
    for middle, many, wide in ((0.10, 70, 0.035), (0.40, 90, 0.045)):
        for _ in range(many):
            p = seconds(rng.uniform(0.001, 0.008))
            add(out, float(np.clip(rng.normal(middle, wide), 0, 1.1)), noise(p) * np.exp(-p * rng.uniform(400, 1200)) * rng.uniform(0.1, 1) ** 2)
    t = np.arange(len(out)) / RATE
    return band(out, 1000, 9000) + band(noise(t), 900, 5000) * np.exp(-((t - 0.78) / 0.13) ** 2) * 0.16


def coat():
    """Off the hook, one arm, the other, a zip, and the scarf round."""
    out = np.zeros(int(2.0 * RATE))
    t = seconds(2.0)
    for at, wide, g in ((0.14, 0.07, 0.9), (0.48, 0.10, 1.0), (0.80, 0.10, 0.9), (1.72, 0.12, 0.7)):
        out += band(noise(t), 350, 3800) * np.exp(-((t - at) / wide) ** 2) * g * 0.4
    z = seconds(0.42)
    teeth = np.abs(np.sin(2 * np.pi * (70 + 120 * z) * z)) ** 4
    add(out, 1.12, band(noise(z), 2200, 8000) * teeth * np.hanning(len(z)) ** 0.4 * 0.5)
    return out


def tap():
    """A squeak of the handle, water into an enamel basin, and shut again: the last drops."""
    out = np.zeros(int(5.4 * RATE))
    p = seconds(0.14)
    add(out, 0.02, np.sin(2 * np.pi * (880 + 900 * p) * p) * np.hanning(len(p)) * 0.10)
    t = seconds(4.3)
    flow = np.clip(t / 0.25, 0, 1) * np.clip((4.3 - t) / 0.35, 0, 1) * (0.88 + 0.12 * np.sin(2 * np.pi * 3.1 * t) * np.sin(2 * np.pi * 1.3 * t))
    add(out, 0.12, (band(noise(t), 700, 5200) * 0.24 + band(noise(t), 220, 700) * 0.16) * flow)
    for _ in range(260):
        p = seconds(0.025)
        add(out, rng.uniform(0.35, 4.2), np.sin(2 * np.pi * rng.uniform(500, 1700) * p * (1 + 5 * p)) * np.exp(-p * 170) * rng.uniform(0.02, 0.09))
    for at in (4.72, 5.05):
        p = seconds(0.06)
        add(out, at, np.sin(2 * np.pi * rng.uniform(900, 1200) * p * (1 + 6 * p)) * np.exp(-p * 80) * 0.14)
    return out


def main():
    to = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / 'web/public/audio'
    for make, rate in ((radiator, 40), (kettle, 48), (letter, 48), (coat, 48), (tap, 48)):
        x = make()
        x = x / np.abs(x).max() * 0.8
        with tempfile.TemporaryDirectory() as tmp:
            raw = Path(tmp) / 'x.wav'
            with wave.open(str(raw), 'wb') as f:
                f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
                f.writeframes((x * 32767).astype('<i2').tobytes())
            out = to / f'story_{make.__name__}.m4a'
            subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(raw), '-map_metadata', '-1', '-c:a', 'aac', '-b:a', f'{rate}k', '-movflags', '+faststart', str(out)], check=True)
        print(f'{out.name}: {len(x) / RATE:.1f} s, {out.stat().st_size / 1024:.0f} KB')


if __name__ == '__main__':
    main()
