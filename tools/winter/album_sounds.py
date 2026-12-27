#!/usr/bin/env python3
"""The sounds of the album, the holiday windows and the photograph, made from nothing with numpy: a hand stamp, slush thrown by a car,
the clockwork behind a shop window and the little organ it drives (the tune is ours), chestnuts in a pan and one cracked open, a camera's
shutter and winder, and a family laughing.

    python3 tools/winter/album_sounds.py [OUTDIR [NAME...]]      (default web/public/audio; needs ffmpeg for the AAC)
"""
import subprocess, sys, tempfile, wave
from pathlib import Path
import numpy as np
from quest_sounds import RATE, add, band, seconds

rng = np.random.default_rng(1857)
noise = lambda t: rng.normal(size=len(t))
# A loop's file holds this much of it again on either side (web/host/sound.ts).
PAD = 0.25


def stamp():
    """A hand stamp on a pad, then on paper: two soft thuds, the second with the page under it."""
    out = np.zeros(int(0.62 * RATE))
    for at, f, g, damp in ((0.0, 150, 0.35, 60), (0.24, 105, 1.0, 34)):
        t = seconds(0.3)
        add(out, at, (np.sin(2 * np.pi * f * t * (1 - t * 0.5)) * np.exp(-t * damp) + band(noise(t), 200, 1500) * np.exp(-t * 95) * 0.5) * g)
    t = seconds(0.10)
    add(out, 0.44, band(noise(t), 1800, 6000) * np.hanning(len(t)) * 0.10)
    return band(out, 60, 5000)


def splash():
    """A sheet of slush: a rush, a slap on the coat, and drips."""
    t = seconds(1.5)
    rush = band(noise(t), 300, 5200) * np.clip(t / 0.10, 0, 1) * np.exp(-np.maximum(t - 0.12, 0) * 6)
    slap = band(noise(t), 120, 1800) * np.exp(-((t - 0.26) / 0.05) ** 2) * 1.3
    out = rush + slap
    for _ in range(46):
        at, b = 0.3 + rng.exponential(0.28), seconds(rng.uniform(0.015, 0.05))
        if at < 1.4:
            add(out, at, np.sin(2 * np.pi * rng.uniform(700, 1900) * (b + b * b * 5)) * np.exp(-b * 90) * rng.uniform(0.04, 0.25))
    return out * np.clip((1.5 - t) / 0.3, 0, 1)


def looped(x):
    n = int(PAD * RATE)
    return np.concatenate([x[-n:], x, x[:n]])


BEAT = 0.42
BEATS = 48


def organ():
    """A barrel organ no bigger than a biscuit tin: sixteen bars in three, stopped pipes and a wheeze, going round for ever."""
    total = int(BEATS * BEAT * RATE)
    out = np.zeros(total)
    tune = [(72, 1), (76, 1), (79, 1), (81, 2), (79, 1), (77, 1), (74, 1), (77, 1), (76, 3),
            (72, 1), (76, 1), (79, 1), (84, 2), (81, 1), (79, 1), (78, 1), (81, 1), (79, 3),
            (81, 1.5), (79, .5), (77, 1), (79, 2), (76, 1), (74, 1), (77, 1), (81, 1), (79, 3),
            (84, 1), (83, .5), (81, .5), (79, 1), (81, 1), (77, 1), (74, 1), (76, 1), (74, 1), (71, 1), (72, 2), (67, 1)]
    bass = [48, 53, 55, 48, 48, 53, 50, 55, 53, 48, 50, 55, 48, 53, 55, 48]
    chord = {48: (60, 64), 53: (60, 65), 55: (59, 62), 50: (57, 62)}

    def pipe(note, start, length, gain, chiff=0.25):
        t = seconds(length + 0.10)
        f = 440 * 2 ** ((note - 69) / 12)
        wave_ = np.sin(2 * np.pi * f * t + 0.10 * np.sin(2 * np.pi * 5.1 * t)) + 0.22 * np.sin(2 * np.pi * 3 * f * t) + 0.06 * np.sin(2 * np.pi * 5 * f * t)
        puff = band(noise(t), f * 1.5, f * 6) * np.exp(-t * 45) * chiff * 4
        x = (wave_ + puff) * np.minimum(1, t / 0.018) * np.clip((length + 0.05 - t) / 0.06, 0, 1) * gain
        k = (int(start * RATE) + np.arange(len(x))) % total
        np.add.at(out, k, x)

    b = 0
    for note, length in tune:
        pipe(note, b * BEAT, length * BEAT * 0.86, 0.5)
        b += length
    assert b == BEATS, b
    for k, low in enumerate(bass):
        pipe(low, k * 3 * BEAT, BEAT * 0.8, 0.42)
        for j in (1, 2):
            for n in chord[low]:
                pipe(n, (k * 3 + j) * BEAT, BEAT * 0.42, 0.15)
    t = np.arange(total) / RATE
    out += band(rng.normal(size=total), 400, 2600) * 0.018 * (1 + np.sin(2 * np.pi * t / BEAT))
    return looped(band(out, 90, 5200))


def clockwork():
    """Four seconds of small gears: a tick, a tock, a whirr, and one cam that wants oil."""
    total = int(4 * RATE)
    out = band(rng.normal(size=total), 900, 3000) * 0.03
    for k in range(32):
        t = seconds(0.04)
        f = 2300 if k % 2 else 1750
        x = (np.sin(2 * np.pi * f * t) + band(noise(t), 1500, 7000) * 0.8) * np.exp(-t * 210) * (0.5 if k % 4 else 0.8)
        np.add.at(out, (int(k * 0.125 * RATE) + np.arange(len(x))) % total, x)
    t = seconds(0.35)
    x = np.sin(2 * np.pi * (520 + 160 * np.sin(np.pi * t / 0.35)) * t) * np.hanning(len(t)) * 0.10
    np.add.at(out, (int(2.6 * RATE) + np.arange(len(x))) % total, x)
    return looped(out)


def roast():
    """Three seconds of chestnuts in a pan over coals: a low hiss, pops, and the pan shaken once."""
    total = int(3 * RATE)
    out = band(rng.normal(size=total), 2500, 8000) * 0.05 + band(rng.normal(size=total), 200, 900) * 0.03
    for _ in range(60):
        t = seconds(rng.uniform(0.002, 0.012))
        np.add.at(out, (int(rng.uniform(0, 3) * RATE) + np.arange(len(t))) % total, noise(t) * np.exp(-t * rng.uniform(300, 900)) * rng.uniform(0.05, 0.6) ** 1.5)
    for k in range(14):
        t = seconds(0.05)
        np.add.at(out, (int((1.3 + k * 0.035 + rng.uniform(0, 0.02)) * RATE) + np.arange(len(t))) % total, (np.sin(2 * np.pi * rng.uniform(280, 420) * t) + band(noise(t), 700, 3000)) * np.exp(-t * 90) * 0.22)
    return looped(out)


def crack():
    """A chestnut out of its shell: two brittle cracks, a bit of peeling, a bite."""
    out = np.zeros(int(1.3 * RATE))
    for at, g in ((0.0, 1.0), (0.07, 0.5), (0.30, 0.7)):
        t = seconds(0.03)
        add(out, at, band(noise(t), 1200, 8000) * np.exp(-t * 260) * g * 2)
    for _ in range(40):
        t = seconds(rng.uniform(0.002, 0.008))
        add(out, rng.uniform(0.35, 0.65), noise(t) * np.exp(-t * 600) * rng.uniform(0.05, 0.3))
    for at in (0.86, 1.04):
        t = seconds(0.16)
        add(out, at, band(noise(t), 300, 1900) * np.hanning(len(t)) * 0.35)
    return out


def shutter():
    """A film camera with a proper shutter: the mirror up, the curtain, the mirror down, then the lever winding on."""
    out = np.zeros(int(1.35 * RATE))
    for at, f, g in ((0.0, 420, 0.8), (0.022, 1900, 0.9), (0.085, 1500, 0.7), (0.105, 330, 0.8)):
        t = seconds(0.07)
        add(out, at, (np.sin(2 * np.pi * f * t) * np.exp(-t * 75) + band(noise(t), 1200, 8000) * np.exp(-t * 170)) * g)
    for k in range(17):
        t = seconds(0.02)
        add(out, 0.62 + k * 0.022, band(noise(t), 2200, 8000) * np.exp(-t * 330) * (0.28 + 0.02 * k))
    t = seconds(0.08)
    add(out, 1.03, np.sin(2 * np.pi * 620 * t) * np.exp(-t * 80) * 0.4)
    return out


def laugh():
    """Four people caught out by something silly: each a throat (pulses through three formants) saying "ha" a few times, falling."""
    out = np.zeros(int(2.9 * RATE))

    def voice(start, pitch, size, many, gain, gap):
        at = start
        for k in range(many):
            length = 0.13 * rng.uniform(0.9, 1.15)
            t = seconds(length + 0.05)
            f0 = pitch * (1.18 - 0.42 * k / many) * (1 + 0.10 * np.sin(np.pi * np.clip(t / length, 0, 1)))
            phase = 2 * np.pi * np.cumsum(f0) / RATE
            pulses = sum(np.cos(h * phase) / h ** 0.85 for h in range(1, 26))
            breath = noise(t) * (0.9 * np.exp(-t * 26) + 0.10)
            source = pulses * np.clip((t - 0.02) / 0.03, 0, 1) * 0.6 + breath
            x = sum(band(source, c * size * 0.86, c * size * 1.14) * g for c, g in ((820, 1.0), (1280, 0.7), (2700, 0.28), (3700, 0.12)))
            add(out, at, x * np.hanning(len(t)) ** 0.6 * gain * (1 - 0.5 * k / many))
            at += gap * rng.uniform(0.9, 1.12) * (1 + 0.03 * k)

    voice(0.02, 330, 1.28, 9, 0.75, 0.165)
    voice(0.16, 262, 1.14, 8, 0.7, 0.190)
    voice(0.30, 128, 0.94, 7, 0.9, 0.215)
    voice(0.52, 370, 1.34, 8, 0.6, 0.155)
    voice(0.75, 215, 1.06, 6, 0.6, 0.205)
    # Out of doors: softened, with a little of the plaza in it.
    late = np.zeros_like(out)
    for d, g in ((0.043, 0.16), (0.081, 0.11), (0.137, 0.07)):
        late[int(d * RATE):] += out[:-int(d * RATE)] * g
    return band(out + late, 160, 4200)


# What each is saved as, and at how many kbit/s.
ALL = {'album_stamp': (stamp, 48), 'album_splash': (splash, 48), 'windows_organ': (organ, 56), 'windows_clockwork': (clockwork, 48), 'windows_roast': (roast, 40),
       'windows_crack': (crack, 48), 'photo_shutter': (shutter, 56), 'photo_laugh': (laugh, 56)}


def main():
    to = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / 'web/public/audio'
    for name, (make, rate) in ALL.items():
        if len(sys.argv) > 2 and name not in sys.argv[2:]:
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
        print(f'{out.name}: {len(x) / RATE:.2f} s, {out.stat().st_size / 1024:.0f} KB')


if __name__ == '__main__':
    main()
