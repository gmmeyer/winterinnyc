#!/usr/bin/env python3
"""The sounds of the winter game's small quests, made from nothing with numpy: a doorbell, a pulley, a taxi's wheels spinning in slush and
its engine, a shovel, snow being rolled and patted, a sled, and an old upright piano behind a parlor window playing "Good King
Wenceslas" as a slow stride (the tune is from Piae Cantiones, 1582: public domain; this setting is ours).

    python3 tools/winter/small_sounds.py [OUTDIR]      (default web/public/audio; needs ffmpeg for the AAC)
"""
import subprocess, sys, tempfile, wave
from pathlib import Path
import numpy as np
from quest_sounds import RATE, add, band, seconds

rng = np.random.default_rng(2112)
noise = lambda t: rng.normal(size=len(t))
fade = lambda t, a, b: np.clip(t / a, 0, 1) * np.clip((t[-1] - t) / b, 0, 1)


def loop(x, over):
    """So that its end runs into its beginning."""
    n = int(over * RATE)
    k = np.linspace(0, np.pi / 2, n)
    y = x[:-n].copy()
    y[:n] = y[:n] * np.sin(k) + x[-n:] * np.cos(k)
    return y


def doorbell():
    """Two struck bars behind a door: ding, dong."""
    out = np.zeros(int(2.2 * RATE))
    for at, f, a in ((0.0, 659.3, 1.0), (0.42, 523.3, 0.95)):
        t = seconds(1.7)
        out_ = sum(g * np.sin(2 * np.pi * f * m * t) * np.exp(-t * d) for m, g, d in ((1, 1, 2.6), (2.76, 0.32, 5.5), (5.4, 0.12, 11)))
        add(out, at, (out_ + band(noise(t), 1500, 5000) * np.exp(-t * 170) * 0.25) * a)
    return band(out, 200, 3800)


def pulley():
    """A small wheel that wants oil, and the rope through it, hand over hand."""
    t = seconds(2.9)
    out = np.zeros(len(t))
    for k in range(6):
        at = 0.10 + k * 0.46
        b = seconds(0.34)
        f = 1150 + 260 * np.sin(np.pi * b / 0.34) + rng.uniform(-60, 60)
        squeak = np.sin(2 * np.pi * np.cumsum(f) / RATE + 2.2 * np.sin(2 * np.pi * 31 * b)) * np.hanning(len(b)) ** 1.4
        add(out, at, squeak * rng.uniform(0.25, 0.45) + band(noise(b), 700, 3200) * np.hanning(len(b)) * 0.5)
    return out


def spin():
    """Tires going round in slush: a wet tearing whine with the engine under it. One heave, up and off again."""
    t = seconds(1.5)
    k = np.clip(t / 0.28, 0, 1) * np.clip((1.5 - t) / 0.55, 0, 1)
    rpm = 34 + 46 * k
    phase = 2 * np.pi * np.cumsum(rpm) / RATE
    motor = sum(a * np.sin(phase * m + p) for m, a, p in ((1, 0.5, 0), (2, 1, 1.1), (3, 0.35, 0.3), (4, 0.5, 2), (6, 0.22, 1)))
    whine = np.sin(2 * np.pi * np.cumsum(280 + 420 * k + 18 * np.sin(2 * np.pi * 13 * t)) / RATE) * 0.16
    wet = band(noise(t), 500, 5200) * (0.55 + 0.45 * np.sin(phase * 0.5) ** 2)
    return motor * 0.22 * (0.4 + 0.6 * k) * fade(t, 0.05, 0.2) + (whine + wet * 0.55) * k ** 1.3


def idle():
    t = seconds(3.2)
    turns = 11.25   # whole turns in the loop's 2.4 s
    phase = 2 * np.pi * turns * t
    x = sum(a * np.sin(phase * m + p) for m, a, p in ((1, 0.35, 0), (2, 1, 1.1), (3, 0.2, 0.3), (4, 0.45, 2), (6, 0.2, 1), (8, 0.16, 0.4)))
    return loop(band(x * (1 + 0.05 * noise(t)) + band(noise(t), 90, 900) * 0.5, 20, 1400), 0.8)


def shovel():
    """Steel pushed along stone under snow, then the load let go."""
    t = seconds(1.15)
    scrape = band(noise(t), 1700, 7600) * (0.7 + 0.3 * np.sin(2 * np.pi * 47 * t)) * np.exp(-((t - 0.20) / 0.13) ** 2) * 0.55
    ring = sum(np.sin(2 * np.pi * f * t) for f in (1830, 2710, 3950)) * np.exp(-np.maximum(t - 0.08, 0) * 13) * (t > 0.08) * 0.035
    crunch = band(noise(t), 350, 2600) * np.exp(-((t - 0.24) / 0.14) ** 2) * 0.9
    b = seconds(0.32)
    out = scrape + ring + crunch
    add(out, 0.80, band(noise(b), 120, 1500) * np.exp(-b * 17) * 1.0)
    return out


def roll():
    """Snow packing under a rolling ball: a slow squeaky crunch that goes round and round."""
    t = seconds(3.4)
    x = band(noise(t), 260, 2100) * 0.35
    for _ in range(330):
        b = seconds(rng.uniform(0.008, 0.035))
        add(x, rng.uniform(0, 3.35), band(np.concatenate([noise(b), np.zeros(900)]), 500, 3800)[: len(b)] * np.exp(-b * 120) * rng.uniform(0.4, 1.6))
    return loop(x, 0.9)


def pat():
    t = seconds(0.42)
    return band(noise(t), 130, 1900) * (np.exp(-t * 34) + 0.6 * np.exp(-np.abs(t - 0.13) * 55) * (t > 0.10))


def sled():
    """Runners on packed snow, a steady hiss with a rumble under it."""
    t = seconds(3.6)
    hiss = band(noise(t), 1300, 6800) * (0.8 + 0.2 * band(noise(t), 1, 7) * 12)
    return loop(hiss * 0.5 + band(noise(t), 50, 330) * 0.7, 1.0)


def whoop():
    """A sled over a bump: air, then a wooden clack and a thump."""
    out = np.zeros(int(0.7 * RATE))
    b = seconds(0.5)
    add(out, 0.0, band(noise(b), 90, 1100) * np.exp(-b * 13))
    for f, a in ((310, 1), (505, 0.6), (870, 0.35)):
        add(out, 0.01, np.sin(2 * np.pi * f * b) * np.exp(-b * 38) * a * 0.5)
    return out


def piano():
    """Good King Wenceslas, once through, by someone who has all evening. Heard through a window."""
    beat = 0.50
    tune = [(65, 1), (65, 1), (65, 1), (67, 1), (65, 1), (65, 1), (60, 2), (62, 1), (60, 1), (62, 1), (64, 1), (65, 2), (65, 2)] * 2
    tune += [(72, 1), (70, 1), (69, 1), (67, 1), (69, 1), (67, 1), (65, 2), (62, 1), (60, 1), (62, 1), (64, 1), (65, 2), (65, 2),
             (60, 1), (60, 1), (62, 1), (64, 1), (65, 1), (65, 1), (67, 2), (72, 1), (70, 1), (69, 1), (67, 1), (65, 2), (70, 2), (65, 4)]
    F, B, C, D = (41, 57, 60, 65), (46, 58, 62, 65), (36, 58, 60, 64), (38, 57, 60, 65)
    half = [F, B, F, C, B, C, F, F]
    bars = half + half + [F, C, D, C, B, C, F, F, C, C, D, C, F, C, B, F, F]
    total = sum(b for _, b in tune) * beat
    out = np.zeros(int((total + 3.5) * RATE))

    def key(note, at, loud, long):
        f = 440 * 2 ** ((note - 69) / 12)
        t = seconds(min(long + 0.9, 3.4))
        x = np.zeros(len(t))
        for cents in (-2.6, 0.4, 3.1):   # three strings, not quite agreeing
            g = f * 2 ** (cents / 1200)
            for m in range(1, 9):
                fm = g * m * np.sqrt(1 + 0.0004 * m * m)
                if fm < 5200:
                    x += np.sin(2 * np.pi * fm * t + m) * np.exp(-t * (1.1 + 0.55 * m) * (f / 262) ** 0.5) / m ** 1.45
        hold = np.where(t < long, 1, np.exp(-(t - long) * 9))
        x += band(noise(t), 150, 1600) * np.exp(-t * 95) * 0.5
        add(out, at, x * loud * hold * np.minimum(1, t / 0.004))

    at = 0.25
    for note, n in tune:
        late = rng.uniform(-0.012, 0.022)
        key(note + 12, max(at + late, 0), 0.62 * rng.uniform(0.85, 1.08), n * beat * 0.94)
        if n == 2 and rng.random() < 0.6:
            key(note + 9, at + beat * 1.5 + late, 0.26, beat * 0.4)
        at += n * beat
    for k, (low, a, b, c) in enumerate(bars):
        t0 = 0.25 + k * 2 * beat
        if t0 > 0.25 + total - 0.1:
            break
        key(low, t0 + rng.uniform(0, 0.015), 0.55, beat * 0.9)
        for n in (a, b, c):
            key(n, t0 + beat + rng.uniform(0, 0.02), 0.20, beat * 0.45)
    # The room, and the glass in the way.
    wet = np.zeros(len(out))
    for d, g in ((0.031, 0.35), (0.047, 0.28), (0.071, 0.22), (0.113, 0.15)):
        n = int(d * RATE)
        wet[n:] += out[:-n] * g
    return band(out + wet, 90, 2100)


SOUNDS = {"errand_doorbell": (doorbell, 0.5, "48k"), "errand_pulley": (pulley, 0.45, "48k"), "errand_spin": (spin, 0.8, "56k"), "errand_idle": (idle, 0.5, "48k"),
          "errand_shovel": (shovel, 0.7, "56k"), "errand_piano": (piano, 0.7, "56k"), "snowman_roll": (roll, 0.6, "48k"), "snowman_pat": (pat, 0.7, "48k"),
          "sled_run": (sled, 0.6, "48k"), "sled_bump": (whoop, 0.8, "48k")}


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / "web/public/audio")
    for name, (make, loud, rate) in SOUNDS.items():
        x = make()
        x = x / np.abs(x).max() * loud
        with tempfile.NamedTemporaryFile(suffix=".wav") as f:
            with wave.open(f.name, "wb") as w:
                w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
                w.writeframes((x * 32767).astype("<i2").tobytes())
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", f.name, "-c:a", "aac", "-b:a", rate, "-movflags", "+faststart", str(out / f"{name}.m4a")], check=True)
        print(name, f"{len(x) / RATE:.2f} s", (out / f"{name}.m4a").stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main()
