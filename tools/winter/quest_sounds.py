#!/usr/bin/env python3
"""The sounds of the winter game's quests, made from nothing with numpy: paper, coins, cocoa poured and sipped, snowballs, and a music
box playing "Silent Night" (Franz Xaver Gruber, 1818: public domain; this arrangement is ours).

    python3 tools/winter/quest_sounds.py [OUTDIR [PREFIX]]      (default web/public/audio; only the names that start so; needs ffmpeg)
"""
import subprocess, sys, tempfile, wave
from pathlib import Path
import numpy as np

RATE = 44100
rng = np.random.default_rng(1818)
seconds = lambda s: np.arange(int(s * RATE)) / RATE


def band(x, low, high):
    f = np.fft.rfft(x)
    hz = np.fft.rfftfreq(len(x), 1 / RATE)
    return np.fft.irfft(f * np.exp(-(low / np.maximum(hz, 1)) ** 4) * np.exp(-(hz / high) ** 4), len(x))


def add(out, at, x):
    k = int(at * RATE)
    n = min(len(x), len(out) - k)
    out[k:k + n] += x[:n]


def paper():
    """A bag rustling: many small crackles, thick at the start and again as it's let go."""
    out = np.zeros(int(0.75 * RATE))
    for _ in range(170):
        at = abs(rng.normal(0.12, 0.07)) if rng.random() < 0.6 else abs(rng.normal(0.42, 0.08))
        t = seconds(rng.uniform(0.002, 0.014))
        add(out, min(at, 0.7), rng.normal(size=len(t)) * np.exp(-t * rng.uniform(300, 1100)) * rng.uniform(0.1, 1.0) ** 2)
    hush = band(rng.normal(size=len(out)), 1500, 7000) * 0.10 * np.hanning(len(out))
    return band(out, 900, 9000) + hush


def coins():
    """Three coins into a tin."""
    out = np.zeros(int(0.8 * RATE))
    for at, pitch in ((0.0, 1.0), (0.09, 1.13), (0.21, 0.94), (0.27, 0.95), (0.31, 0.95)):
        t = seconds(0.35)
        ring = sum(a * np.sin(2 * np.pi * f * pitch * t + rng.uniform(0, 6)) * np.exp(-t * d) for f, a, d in ((3150, 1, 26), (5230, 0.7, 34), (7480, 0.45, 48), (1240, 0.35, 60)))
        add(out, at, ring * (1.0 if at < 0.25 else 0.4))
    return out


def pour():
    """Into a cup: noise and bubbles, the note climbing as it fills."""
    t = seconds(1.9)
    out = band(rng.normal(size=len(t)), 500, 3500) * 0.16
    for _ in range(240):
        at = rng.uniform(0, 1.75)
        f = (420 + 520 * at / 1.75) * rng.uniform(0.8, 1.7)
        b = seconds(rng.uniform(0.02, 0.05))
        add(out, at, np.sin(2 * np.pi * f * (b + b * b * 4)) * np.exp(-b * 95) * rng.uniform(0.1, 0.5))
    return out * np.minimum(1, t / 0.12) * np.minimum(1, (1.9 - t) / 0.25)


def sip():
    t = seconds(0.55)
    flutter = 0.55 + 0.45 * np.sin(2 * np.pi * (23 + 14 * t) * t)
    return band(rng.normal(size=len(t)), 1400, 5200) * flutter * np.hanning(len(t)) ** 0.7


def music():
    """The comb of a music box, the treble and a rocking bass, running down a little at the end."""
    beat = 0.56
    # (note, beats), in 3: midi numbers. Silent Night, once through.
    tune = [(67, 1.5), (69, .5), (67, 1), (64, 3), (67, 1.5), (69, .5), (67, 1), (64, 3), (74, 2), (74, 1), (71, 3), (72, 2), (72, 1), (67, 3),
            (69, 2), (69, 1), (72, 1.5), (71, .5), (69, 1), (67, 1.5), (69, .5), (67, 1), (64, 3), (69, 2), (69, 1), (72, 1.5), (71, .5), (69, 1), (67, 1.5), (69, .5), (67, 1), (64, 3),
            (74, 2), (74, 1), (77, 1.5), (74, .5), (71, 1), (72, 3), (76, 3), (72, 1), (67, 1), (64, 1), (67, 1.5), (65, .5), (62, 1), (60, 5)]
    # Chords, a bar each (three beats).
    C, G, F = (48, 55, 64), (43, 55, 62), (41, 57, 60)
    bars = [C, C, C, C, G, G, C, C, F, F, C, C, F, F, C, C, G, G, C, C, C, G, C, C]
    total = 24 * 3 * beat * 0.5 + 6
    out = np.zeros(int(total * RATE))

    def tine(note, loud, at):
        f = 440 * 2 ** ((note + 12 - 69) / 12) * (1 + rng.normal(0, 0.0007))
        t = seconds(min(3.2, 90 / f ** 0.5 + 0.4))
        x = sum(a * np.sin(2 * np.pi * f * m * t) * np.exp(-t * d) for m, a, d in ((1, 1, 2.3), (2.0, 0.16, 4.5), (6.27, 0.20, 17), (17.5, 0.05, 60)) if f * m < 16000)
        x += band(rng.normal(size=len(t)), 2500, 9000) * np.exp(-t * 260) * 0.12
        add(out, at, x * loud * np.minimum(1, t / 0.0012))

    # The spring runs down: the last bars slow.
    when = lambda b: b * beat * 0.5 + max(0, b - 63) ** 2 * 0.012
    b = 0
    for note, length in tune:
        tine(note, 0.55 * rng.uniform(0.85, 1.0), when(b) + rng.uniform(0, 0.012))
        b += length
    for k, chord in enumerate(bars):
        for j, note in enumerate(chord):
            tine(note, 0.20, when(k * 3 + j) + rng.uniform(0, 0.012))
    # A little of the square around it.
    echo = np.zeros_like(out)
    for d, g in ((0.031, 0.20), (0.047, 0.17), (0.083, 0.13), (0.131, 0.09), (0.197, 0.06)):
        k = int(d * RATE)
        echo[k:] += out[:-k] * g
    out = out + band(echo, 200, 5000)
    return out * np.minimum(1, (total - seconds(total)[:len(out)]) / 2.0)


def crunch(n, size, low, high, spread):
    """Snow giving way: many small dull cracks."""
    out = np.zeros(int(size * RATE))
    for _ in range(n):
        at = rng.beta(*spread) * size * 0.9
        t = seconds(rng.uniform(0.004, 0.022))
        add(out, at, rng.normal(size=len(t)) * np.exp(-t * rng.uniform(150, 600)) * rng.uniform(0.15, 1) ** 2)
    return band(out, low, high)


def scoop():
    """A mitten through the snow, then three squeezes: that creak of packed snow."""
    out = np.zeros(int(0.95 * RATE))
    t = seconds(0.30)
    add(out, 0.0, band(rng.normal(size=len(t)), 500, 4200) * np.hanning(len(t)) * 0.35)
    add(out, 0.0, crunch(60, 0.32, 300, 3800, (2, 2)) * 1.0)
    for at, k in ((0.42, 1.0), (0.60, 0.8), (0.77, 0.9)):
        add(out, at, crunch(70, 0.15, 260, 2600, (2, 3)) * 1.5 * k)
    return out


def toss():
    t = seconds(0.30)
    a = np.exp(-((t - 0.11) / 0.055) ** 2)
    return band(rng.normal(size=len(t)), 350, 1900) * a + 0.3 * band(rng.normal(size=len(t)), 2000, 6000) * a ** 2


def burst(low, high, thump):
    """A ball going to powder: a soft knock and a spray."""
    t = seconds(0.42)
    knock = np.sin(2 * np.pi * thump * t * (1 - 0.6 * t)) * np.exp(-t * 48) * 1.3
    spray = band(rng.normal(size=len(t)), low, high) * (np.exp(-t * 55) * 1.6 + 0.22 * np.exp(-t * 12))
    return (knock + spray) * np.minimum(1, t / 0.0015) + 0.5 * crunch(40, 0.42, 500, high, (1.2, 5))


def hat():
    """Felt off a snowman's head: a hollow pop, and a flutter."""
    t = seconds(0.5)
    pop = np.sin(2 * np.pi * (230 - 160 * t) * t) * np.exp(-t * 30) * 1.4
    flap = band(rng.normal(size=len(t)), 300, 1800) * np.exp(-t * 7) * (0.5 + 0.5 * np.sin(2 * np.pi * 15 * t)) * 0.35
    return pop + flap + np.pad(burst(500, 4500, 150), (0, len(t) - int(0.42 * RATE))) * 0.7


def main():
    to = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / 'web/public/audio'
    for name, make, rate in (('market_paper', paper, 48), ('market_coins', coins, 48), ('market_pour', pour, 48), ('market_sip', sip, 40), ('market_music', music, 56),
                             ('snow_scoop', scoop, 48), ('snow_toss', toss, 40), ('snow_burst', lambda: burst(700, 6500, 120), 48), ('snow_coat', lambda: burst(250, 2600, 95), 48), ('snow_hat', hat, 48)):
        if len(sys.argv) > 2 and not name.startswith(sys.argv[2]):
            continue
        x = make()
        x = x / np.abs(x).max() * 0.8
        with tempfile.TemporaryDirectory() as tmp:
            raw = Path(tmp) / 'x.wav'
            with wave.open(str(raw), 'wb') as f:
                f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
                f.writeframes((x * 32767).astype('<i2').tobytes())
            out = to / f'{name}.m4a'
            subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(raw), '-map_metadata', '-1', '-c:a', 'aac', '-b:a', f'{rate}k', '-movflags', '+faststart', str(out)], check=True)
        print(f'{out.name}: {len(x) / RATE:.1f} s, {out.stat().st_size / 1024:.0f} KB')


if __name__ == '__main__':
    main()
