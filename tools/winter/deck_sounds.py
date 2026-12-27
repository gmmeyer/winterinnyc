#!/usr/bin/env python3
"""The sounds of the observation decks, made from nothing with numpy: an elevator's hum on its way up, its doors, its bell, and a boat's
horn from far across a frozen harbor.

    python3 tools/winter/deck_sounds.py [OUTDIR]      (default web/public/audio; needs ffmpeg for the AAC)
"""
import numpy as np
import small_sounds
from quest_sounds import RATE, add, band, seconds

rng = np.random.default_rng(86)
noise = lambda t: rng.normal(size=len(t))


def lift():
    """Six seconds round and round: the motor far above, air past the car, a guide rail's joints."""
    t = seconds(7.0)
    hum = sum(a * np.sin(2 * np.pi * f * t + p) for f, a, p in ((60, 0.5, 0), (120, 1.0, 1), (180, 0.25, 2), (240, 0.4, 0.4), (363, 0.10, 2.2)))
    hum *= 1 + 0.12 * np.sin(2 * np.pi * t / 1.5)
    air = band(noise(t), 180, 1400) * (0.8 + 0.2 * np.sin(2 * np.pi * t / 3.0))
    out = band(hum * 0.10 + air * 0.55, 50, 2600)
    for k in range(14):
        b = seconds(0.09)
        add(out, 0.25 + k * 0.5, band(noise(b), 90, 700) * np.exp(-b * 60) * 0.35)
    return small_sounds.loop(out, 1.0)


def doors():
    """Two leaves rolling, and meeting."""
    t = seconds(1.5)
    roll = band(noise(t), 160, 1800) * np.clip(t / 0.2, 0, 1) * np.clip((1.22 - t) / 0.12, 0, 1) * (0.7 + 0.3 * np.sin(2 * np.pi * 11 * t))
    out = roll * 0.4
    b = seconds(0.22)
    add(out, 1.18, (np.sin(2 * np.pi * 92 * b) * np.exp(-b * 26) + band(noise(b), 300, 2600) * np.exp(-b * 55) * 0.5) * 0.9)
    return out


def ding():
    t = seconds(2.2)
    return sum(g * np.sin(2 * np.pi * 1046.5 * m * t) * np.exp(-t * d) for m, g, d in ((1, 1, 2.4), (2.01, 0.25, 4.0), (2.76, 0.35, 5.5), (5.4, 0.10, 12)))


def horn():
    """Low, long, and mostly gone by the time it's here; the towers give a little of it back."""
    t = seconds(2.6)
    f = 146.8 * (1 - 0.03 * np.exp(-t * 7))
    phase = 2 * np.pi * np.cumsum(f) / RATE
    tone = sum(np.sin(phase * m + m) / m ** 1.15 for m in range(1, 9)) + 0.7 * sum(np.sin(phase * 1.26 * m) / m ** 1.3 for m in range(1, 7))
    tone *= np.clip(t / 0.18, 0, 1) * np.clip((2.3 - t) / 0.35, 0, 1)
    out = np.zeros(int(6.0 * RATE))
    for at, g, high in ((0, 1, 900), (0.62, 0.30, 600), (1.05, 0.22, 480), (1.9, 0.12, 380), (2.7, 0.07, 320)):
        add(out, at, band(tone, 80, high) * g)
    return out


small_sounds.SOUNDS = {"deck_lift": (lift, 0.5, "48k"), "deck_doors": (doors, 0.6, "48k"), "deck_ding": (ding, 0.45, "48k"), "deck_horn": (horn, 0.6, "48k")}
if __name__ == "__main__":
    small_sounds.main()
