#!/usr/bin/env python3
"""The sounds of the winter game's subway, made from nothing with numpy: the air of a station, a train rolling over the joints, its
motors, its brakes, its doors and their chime (three notes of our own), a turnstile, and somebody drumming on plastic buckets
(the pattern is ours too; blood/subway_busker.blood moves the sticks by the same numbers).

    python3 tools/winter/subway_sounds.py [OUTDIR]      (default web/public/subway; needs ffmpeg for the AAC)
"""
import subprocess, sys, tempfile, wave
from pathlib import Path
import numpy as np
from quest_sounds import RATE, add, band, seconds
from small_sounds import loop

rng = np.random.default_rng(1904)
noise = lambda t: rng.normal(size=len(t))
# Files of loops hold PAD seconds of the loop on either side (web/host/sound.ts).
PAD = 0.25


def padded(x):
    n = int(PAD * RATE)
    return np.concatenate([x[-n:], x, x[:n]])


def room(x, wet=0.5, long=0.9):
    """A long tiled room: many early slaps, then a tail that loses its top."""
    t = seconds(long)
    ir = band(noise(t), 150, 3800) * np.exp(-t * 5.2 / long)
    ir[: int(0.012 * RATE)] = 0
    ir /= np.sqrt((ir ** 2).sum())
    n = len(x) + len(ir)
    y = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)[: len(x)]
    return x + wet * y


def air():
    """Fans far off, the hum of the lights, a drip now and then."""
    t = seconds(12.0)
    x = band(noise(t), 45, 420) * 1.0 + band(noise(t), 400, 2400) * 0.10
    x *= 1 + 0.15 * np.sin(2 * np.pi * t / 6.0)
    y = loop(x / x.std() * 0.2, 2.0)
    t = np.arange(len(y)) / RATE
    y += sum(a * np.sin(2 * np.pi * f * t) for f, a in ((120, 0.022), (240, 0.010), (360, 0.006)))
    for at, f in ((1.7, 1450), (6.3, 1180), (8.9, 1710)):
        b = seconds(0.22)
        add(y, at, np.sin(2 * np.pi * f * (b + 0.9 * b * b)) * np.exp(-b * 45) * 0.10)
    return padded(y)


def roll():
    """Steel on steel: a deep roar, and the two pairs of wheels over each joint."""
    beat, many = 0.62, 8
    t = seconds(beat * many + 0.8)
    x = band(noise(t), 28, 190) * 3.0 + band(noise(t), 190, 900) * 0.8 + band(noise(t), 900, 4200) * 0.16
    y = loop(x / x.std() * 0.24, 0.8)
    y = np.concatenate([y, np.zeros(int(0.3 * RATE))])
    for k in range(many):
        for d, a in ((0.02, 1.0), (0.135, 0.85)):
            b = seconds(0.16)
            hit = band(noise(b), 90, 1500) * np.exp(-b * 42) * 0.9 + np.sin(2 * np.pi * 74 * b) * np.exp(-b * 26) * 0.9 + np.sin(2 * np.pi * 1130 * b) * np.exp(-b * 60) * 0.10
            add(y, k * beat + d, hit * a * rng.uniform(0.40, 0.55))
    return padded(y[: int(beat * many * RATE)])


def motor():
    """Motors under the floor, a plain rising whine: the engine turns the pitch with the speed."""
    t = np.arange(int(3.0 * RATE)) / RATE
    x = sum(a * np.sin(2 * np.pi * f * t + p) for f, a, p in ((210, 0.5, 0), (420, 1.0, 1), (424, 0.5, 2), (840, 0.45, 0.4), (1260, 0.22, 2.2), (2100, 0.08, 1.1)))
    return padded(x * (1 + 0.12 * np.sin(2 * np.pi * 4 * t)))


def brake():
    """The last yards: a thin squeal that wavers and sinks, and the air let out."""
    t = seconds(4.2)
    f = 2350 - 170 * t + 26 * np.sin(2 * np.pi * 5.1 * t) + 14 * np.sin(2 * np.pi * 11.3 * t)
    phase = 2 * np.pi * np.cumsum(f) / RATE
    env = np.clip(t / 0.9, 0, 1) ** 2 * np.clip((3.5 - t) / 0.9, 0, 1)
    x = (np.sin(phase) * 0.5 + np.sin(phase * 1.503) * 0.28 + np.sin(phase * 2.01) * 0.12) * (0.75 + 0.25 * np.sin(2 * np.pi * 7.7 * t)) * env * 0.36
    x += band(noise(t), 1800, 6500) * env * 0.14
    b = seconds(0.75)
    add(x, 3.4, band(noise(b), 900, 7000) * np.exp(-b * 6) * np.clip(b / 0.01, 0, 1) * 0.45)
    return room(x, 0.7)


def doors():
    """Two leaves on their rollers, and the bump at the end."""
    t = seconds(1.6)
    env = np.clip(t / 0.05, 0, 1) * np.clip((1.12 - t) / 0.10, 0, 1)
    x = band(noise(t), 260, 2300) * env * (0.7 + 0.3 * np.sin(2 * np.pi * 23 * t)) * 0.30
    b = seconds(0.3)
    add(x, 0.0, band(noise(b), 1200, 7000) * np.exp(-b * 16) * 0.5)
    thud = np.sin(2 * np.pi * 96 * b) * np.exp(-b * 30) * 1.0 + band(noise(b), 200, 2600) * np.exp(-b * 48) * 0.9
    add(x, 1.09, thud)
    add(x, 1.17, thud * 0.35)
    return room(x, 0.35, 0.5)


def chime():
    """Three notes going up and settling: D, A, F sharp, struck softly like a small vibraphone."""
    x = np.zeros(int(2.6 * RATE))
    for at, f in ((0.0, 587.33), (0.24, 880.0), (0.50, 739.99)):
        t = seconds(1.9)
        add(x, at, sum(a * np.sin(2 * np.pi * f * m * t) * np.exp(-t * d) for m, a, d in ((1, 1, 2.6), (2, 0.16, 4), (3.98, 0.20, 9))) * np.clip(t / 0.004, 0, 1))
    return room(band(x, 200, 5200), 0.18, 0.4)


def gate():
    """A card's beep, the arm's ratchet, and the clunk as the next one drops into place."""
    x = np.zeros(int(1.1 * RATE))
    b = seconds(0.11)
    add(x, 0.0, np.sin(2 * np.pi * 1318.5 * b) * np.hanning(len(b)) ** 0.4 * 0.28)
    for k in range(9):
        c = seconds(0.03)
        add(x, 0.18 + 0.030 * k + 0.0016 * k * k, band(np.concatenate([noise(c), np.zeros(600)]), 900, 5200)[: len(c)] * np.exp(-c * 260) * 0.55)
    d = seconds(0.35)
    add(x, 0.60, (np.sin(2 * np.pi * 138 * d) * np.exp(-d * 28) + band(noise(d), 300, 3400) * np.exp(-d * 60) * 0.9 + np.sin(2 * np.pi * 905 * d) * np.exp(-d * 34) * 0.25) * 0.9)
    return room(x, 0.35, 0.7)


# Sixteen steps to a bar, right hand on the even ones: 0 a soft tap on the middle bucket, 1 its middle, hard, 2 the rim, 3 the left one, 4 the right.
BARS = ["1002100120031024", "1002100120031444", "1032100120431024", "1012341220342222"]
BEAT = 60 / 112 / 4


def buckets():
    """Twelve bars on five-gallon buckets."""
    out = np.zeros(int((12 * 16 * BEAT + 1.4) * RATE))
    def low(a):
        t = seconds(0.42)
        f = 92 + 46 * np.exp(-t * 38)
        return (np.sin(2 * np.pi * np.cumsum(f) / RATE) * np.exp(-t * 13) + band(noise(t), 260, 1500) * np.exp(-t * 70) * 0.7) * a
    def tone(f, a):
        t = seconds(0.26)
        return (np.sin(2 * np.pi * f * t) * np.exp(-t * 24) + 0.5 * np.sin(2 * np.pi * f * 1.62 * t) * np.exp(-t * 34) + band(noise(t), 500, 3200) * np.exp(-t * 85) * 0.7) * a
    def rim(a):
        t = seconds(0.20)
        return (band(noise(t), 1500, 6800) * np.exp(-t * 42) * 1.3 + np.sin(2 * np.pi * 412 * t) * np.exp(-t * 48) * 0.6 + np.sin(2 * np.pi * 1870 * t) * np.exp(-t * 60) * 0.3) * a
    for bar in range(12):
        for k, c in enumerate(BARS[bar % 4]):
            at = (bar * 16 + k) * BEAT + rng.uniform(0, 0.006) + (0.012 if k % 2 else 0)
            a = rng.uniform(0.88, 1.08)
            add(out, at, {"0": lambda: tone(228, 0.17 * a), "1": lambda: low(1.0 * a), "2": lambda: rim(0.72 * a), "3": lambda: tone(262, 0.62 * a), "4": lambda: tone(338, 0.58 * a)}[c]())
    add(out, 12 * 16 * BEAT, low(1.0) + 0)
    return room(band(out, 50, 9000), 0.55, 1.0)


SOUNDS = {"air": (air, 0.55, "40k"), "roll": (roll, 0.85, "64k"), "motor": (motor, 0.5, "40k"), "brake": (brake, 0.6, "48k"), "doors": (doors, 0.75, "48k"),
          "chime": (chime, 0.5, "56k"), "gate": (gate, 0.7, "48k"), "buckets": (buckets, 0.85, "56k")}


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / "web/public/subway")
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
