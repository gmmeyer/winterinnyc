#!/usr/bin/env python3
"""The sounds of bringing home a tree, made from nothing with numpy: netting, boughs, the door, a switch, glass, a fire, and
bells a few streets off playing "Adeste Fideles" (John Francis Wade, about 1744: public domain; this setting is ours).

    python3 tools/winter/home_sounds.py [OUTDIR]      (default web/public/audio; needs ffmpeg for the AAC)
"""
import subprocess, sys, tempfile, wave
from pathlib import Path
import numpy as np
from quest_sounds import RATE, add, band, seconds

rng = np.random.default_rng(1744)
noise = lambda t: rng.normal(size=len(t))


def crackles(length, many, when, low, high, short=(300, 1100)):
    out = np.zeros(int(length * RATE))
    for _ in range(many):
        t = seconds(rng.uniform(0.002, 0.014))
        add(out, min(max(when(), 0), length - 0.02), noise(t) * np.exp(-t * rng.uniform(*short)) * rng.uniform(0.1, 1) ** 2)
    return band(out, low, high)


def rustle():
    """A fir taken up: boughs brushing wool."""
    t = seconds(0.9)
    swell = np.exp(-((t - 0.22) / 0.13) ** 2) + 0.6 * np.exp(-((t - 0.55) / 0.12) ** 2)
    return band(noise(t), 1200, 6500) * swell * 0.35 + crackles(0.9, 220, lambda: rng.normal(0.35, 0.17), 1500, 9000)


def net():
    """Through the drum: the net's cords running off its edge, the boughs folding, a thump at the end."""
    t = seconds(3.9)
    pull = np.clip(t / 0.3, 0, 1) * np.clip((3.6 - t) / 0.4, 0, 1)
    zip_ = band(noise(t), 1800, 7000) * (0.45 + 0.55 * np.abs(np.sin(2 * np.pi * (17 + 3 * np.sin(t * 2.2)) * t)) ** 3) * pull * 0.4
    out = zip_ + band(noise(t), 300, 1500) * pull * 0.22 + crackles(3.9, 420, lambda: rng.uniform(0.2, 3.5), 1200, 9000)
    b = seconds(0.3)
    add(out, 3.45, np.sin(2 * np.pi * 85 * b) * np.exp(-b * 22) * 0.8)
    return out


def door():
    """A heavy front door: the latch, its hinges, and shut."""
    out = np.zeros(int(1.6 * RATE))
    for at, f, g in ((0.0, 1900, 0.5), (0.05, 1250, 0.6), (1.02, 1500, 0.5)):
        t = seconds(0.09)
        add(out, at, (np.sin(2 * np.pi * f * t) * 0.4 + band(noise(t), 900, 5000)) * np.exp(-t * 90) * g)
    t = seconds(0.6)
    add(out, 0.2, band(noise(t), 200, 900) * np.hanning(len(t)) * 0.10)
    t = seconds(0.5)
    add(out, 1.0, (np.sin(2 * np.pi * 68 * t) + 0.5 * np.sin(2 * np.pi * 131 * t)) * np.exp(-t * 16) + band(noise(t), 80, 900) * np.exp(-t * 28) * 0.8)
    return out


def knock():
    out = np.zeros(int(0.9 * RATE))
    for at, g in ((0.0, 1), (0.19, 0.8), (0.40, 1.0)):
        t = seconds(0.2)
        add(out, at, (np.sin(2 * np.pi * 210 * t) * np.exp(-t * 45) + np.sin(2 * np.pi * 395 * t) * np.exp(-t * 60) * 0.6 + band(noise(t), 300, 2500) * np.exp(-t * 130) * 0.5) * g)
    return out


def click():
    out = np.zeros(int(0.2 * RATE))
    for at, f, g in ((0.0, 2600, 0.6), (0.028, 1700, 1.0)):
        t = seconds(0.05)
        add(out, at, (np.sin(2 * np.pi * f * t) * 0.5 + band(noise(t), 1200, 8000)) * np.exp(-t * 170) * g)
    return out


def hang():
    """Glass against a needle or two, and the branch giving."""
    out = np.zeros(int(1.1 * RATE))
    for at, g in ((0.03, 1.0), (0.17, 0.35), (0.25, 0.2)):
        t = seconds(0.8)
        add(out, at, g * sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t * d) for f, a, d in ((2780, 1, 9), (4410, 0.5, 13), (6930, 0.3, 19), (9100, 0.12, 26))))
    return out + crackles(1.1, 40, lambda: rng.normal(0.12, 0.08), 1500, 8000) * 0.4


def fire():
    """Crackle and breath, ends met so that it loops."""
    length, lap = 9.0, 1.0
    t = seconds(length + lap)
    out = band(noise(t), 60, 420) * (0.75 + 0.25 * np.sin(2 * np.pi * 0.7 * t) * np.sin(2 * np.pi * 0.23 * t)) * 0.16
    out += crackles(length + lap, 190, lambda: rng.uniform(0, length + lap), 700, 8000, (200, 900)) * 0.9
    for _ in range(9):
        p = seconds(0.05)
        add(out, rng.uniform(0.2, length - 0.3), band(noise(p), 500, 5000) * np.exp(-p * 130) * rng.uniform(0.5, 1.2))
    n, k = int(length * RATE), int(lap * RATE)
    w = np.linspace(0, 1, k)
    out[:k] = out[:k] * np.sqrt(w) + out[n:n + k] * np.sqrt(1 - w)
    return out[:n]


def bells():
    """A church's bells over the snow: soft, far, one line, with a low one under each bar."""
    beat = 0.57
    G, D, A, B, C, E, F, D5 = 67, 62, 69, 71, 72, 64, 66, 74
    tune = [(G, 1), (G, 2), (D, 1), (G, 1), (A, 2), (D, 2), (B, 1), (A, 1), (B, 1), (C, 1), (B, 2), (A, 1), (G, 1), (G, 2), (F, 1), (E, 1), (F, 1), (G, 1), (A, 1), (B, 1),
            (F, 2), (E, 1.5), (D, .5), (D, 4), (D5, 2), (C, 1), (B, 1), (C, 2), (B, 2), (A, 1), (B, 1), (G, 1), (A, 1), (F, 1.5), (E, .5), (D, 1),
            (G, 1), (G, 1), (F, 1), (G, 1), (A, 1), (G, 2), (D, 1), (B, 1), (B, 1), (A, 1), (B, 1), (C, 1), (B, 2), (A, 1), (B, 1), (C, 1), (B, 1), (A, 1), (G, 1),
            (F, 2), (G, 1), (C, 1), (B, 2), (A, 1.5), (G, .5), (G, 4)]
    under = [43, 50, 43, 43, 48, 50, 50, 50, 43, 48, 43, 50, 43, 43, 43, 43, 48, 50, 50, 43]
    total = sum(b for _, b in tune) * beat + 7
    out = np.zeros(int(total * RATE))

    def strike(note, loud, at):
        f = 440 * 2 ** ((note - 69) / 12) * (1 + rng.normal(0, 0.0012))
        t = seconds(5.5)
        x = sum(a * np.sin(2 * np.pi * f * m * t + rng.uniform(0, 6)) * np.exp(-t * d) for m, a, d in
                ((0.5, 0.35, 0.8), (1, 1, 1.1), (1.19, 0.28, 1.7), (1.5, 0.16, 2.2), (2, 0.55, 2.0), (2.67, 0.12, 4), (3.01, 0.14, 5), (4.1, 0.08, 8)))
        add(out, at, x * loud * np.minimum(1, t / 0.006))

    b = 0
    for note, length in tune:
        strike(note, 0.5 * rng.uniform(0.85, 1), b * beat + rng.uniform(0, 0.02))
        b += length
    for k, note in enumerate(under):
        strike(note, 0.28, (1 + 4 * k) * beat)
    # Streets and snow between: the highs gone, and long soft echoes.
    t = seconds(2.6)
    room = band(noise(t), 150, 1800) * np.exp(-t * 2.0) * (t > 0.03)
    n = len(out) + len(room)
    far = np.fft.irfft(np.fft.rfft(out, n) * np.fft.rfft(room, n), n)[:len(out)]
    out = band(out, 120, 1900) * 0.6 / np.abs(out).max() + far * 0.75 / np.abs(far).max()
    return out * np.clip((total - seconds(total)[:len(out)]) / 4, 0, 1)


def main():
    to = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / 'web/public/audio'
    for make, rate in ((net, 48), (rustle, 48), (door, 48), (knock, 40), (click, 40), (hang, 48), (fire, 40), (bells, 48)):
        x = make()
        x = x / np.abs(x).max() * 0.8
        with tempfile.TemporaryDirectory() as tmp:
            raw = Path(tmp) / 'x.wav'
            with wave.open(str(raw), 'wb') as f:
                f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
                f.writeframes((x * 32767).astype('<i2').tobytes())
            out = to / f'home_{make.__name__}.m4a'
            subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(raw), '-map_metadata', '-1', '-c:a', 'aac', '-b:a', f'{rate}k', '-movflags', '+faststart', str(out)], check=True)
        print(f'{out.name}: {len(x) / RATE:.1f} s, {out.stat().st_size / 1024:.0f} KB')


if __name__ == '__main__':
    main()
