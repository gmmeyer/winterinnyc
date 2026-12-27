#!/usr/bin/env python3
"""The sounds of lighting the big tree, made from nothing with numpy: a crowd that murmurs, counts and cheers (some dozens of
simple voices: a pulse through the resonances of a vowel, each with its own pitch, throat and lateness), the plug, the old
lever, and the bells that climb with the lights. (The carol after it is a recording: carol_sounds.py.)

    python3 tools/winter/lighting_sounds.py [OUTDIR]      (default web/public/audio; needs ffmpeg for the AAC)
"""
import subprocess, sys, tempfile, wave
from pathlib import Path
import numpy as np

RATE = 32000
PAD = 0.25  # web/host/sound.ts has the same
rng = np.random.default_rng(1931)  # the first tree here
seconds = lambda s: np.arange(int(s * RATE)) / RATE

# First three resonances of a grown throat (Hz).
VOWELS = {'e': (560, 1800, 2500), 'a': (780, 1250, 2550), 'i': (310, 2200, 2950), 'I': (400, 1950, 2550), 'o': (520, 880, 2500), 'u': (340, 950, 2300), 'A': (660, 1150, 2450), 'n': (270, 1100, 2200), 'O': (450, 800, 2500)}


def band(x, low, high):
    f = np.fft.rfft(x)
    hz = np.fft.rfftfreq(len(x), 1 / RATE)
    return np.fft.irfft(f * np.exp(-(low / np.maximum(hz, 1)) ** 4) * np.exp(-(hz / high) ** 4), len(x))


def add(out, at, x, gain=1.0, round_=False):
    k = int(at * RATE)
    if round_:
        np.add.at(out, (k + np.arange(len(x))) % len(out), x * gain)
        return
    if k < 0: x, k = x[-k:], 0
    n = min(len(x), len(out) - k)
    if n > 0: out[k:k + n] += x[:n] * gain


def voice(path, pitch, throat, breath=0.05):
    """A note sung or called along `path`, [(seconds, vowel)], its pitch a function of 0..1. Harmonics weighed by the vowel's
    resonances at each moment, so it glides from one to the next."""
    total = sum(p[0] for p in path)
    t = seconds(total)
    at, marks, rows = 0.0, [], []
    for long, v in path:
        marks += [at + long * 0.25, at + long * 0.75]
        rows += [VOWELS[v]] * 2
        at += long
    f = np.stack([np.interp(t, marks, [r[k] for r in rows]) for k in range(3)]) * throat
    hz = pitch(t / total) * (1 + 0.006 * np.sin(2 * np.pi * rng.uniform(4.8, 6) * t + rng.uniform(0, 6)))
    phase = 2 * np.pi * np.cumsum(hz) / RATE + rng.uniform(0, 6)
    out = np.zeros(len(t))
    for h in range(1, int(4600 / hz.min()) + 1):
        w = h * hz
        a = sum(g / (1 + ((w - f[k]) / b) ** 2) for k, (g, b) in enumerate(((1.0, 90), (0.55, 120), (0.30, 180))))
        out += a * np.sin(h * phase) * h ** -0.55 * (w < 5200)
    out += band(rng.normal(size=len(t)), 900, 4200) * breath
    edge = np.minimum(1, t / 0.035) * np.minimum(1, (total - t) / 0.09)
    return out / (np.abs(out).max() + 1e-9) * edge


def person():
    kind = rng.random()
    return (rng.uniform(98, 140), 1.0) if kind < 0.42 else (rng.uniform(185, 245), 1.16) if kind < 0.84 else (rng.uniform(270, 350), 1.32)


def air(x, long=0.9, wet=0.22, round_=False):
    """The square: early walls and a soft tail."""
    n = len(x)
    t = seconds(long)
    tail = band(rng.normal(size=len(t)), 200, 3800) * np.exp(-t * 6.0 / long)
    tail /= np.sqrt((tail ** 2).sum())
    m = n if round_ else n + len(t)
    y = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(tail, m), m)[:n]
    return x + wet * y * np.sqrt((x ** 2).mean() / ((y ** 2).mean() + 1e-12)) * 1.6


def crowd():
    """Eight seconds that go round: talk with no words in it."""
    out = np.zeros(8 * RATE)
    for _ in range(46):
        base, throat = person()
        at, far = rng.uniform(0, 8), rng.uniform(0.15, 1) ** 2
        for _ in range(rng.integers(3, 9)):
            v = rng.choice(list('eaiIouAO'), 2)
            long = rng.uniform(0.10, 0.24)
            a, b = base * rng.uniform(0.9, 1.25), base * rng.uniform(0.82, 1.1)
            add(out, at % 8, voice([(long / 2, v[0]), (long / 2, v[1])], lambda k: a + (b - a) * k, throat), far * rng.uniform(0.4, 1), True)
            at += long + rng.uniform(0, 0.07)
    # A laugh.
    for at in (2.7, 6.1):
        base, throat = person()
        for k in range(5): add(out, at + k * 0.17, voice([(0.12, 'a')], lambda u: base * (1.6 - 0.12 * k) * (1 - 0.2 * u), throat, 0.2), 0.35, True)
    return air(out, 0.9, 0.35, True)


WORDS = [[(.07, 'I'), (.26, 'e'), (.14, 'n')], [(.08, 'n'), (.18, 'a'), (.16, 'I'), (.10, 'n')], [(.22, 'e'), (.20, 'I')], [(.20, 'e'), (.10, 'A'), (.13, 'n')], [(.26, 'I')],
         [(.22, 'a'), (.18, 'I')], [(.12, 'O'), (.34, 'o')], [(.40, 'i')], [(.40, 'u')], [(.08, 'u'), (.34, 'A'), (.16, 'n')]]


def count():
    """Ten to one, a second apart, everybody a little late in their own way and louder each time."""
    out = np.zeros(int(10.6 * RATE))
    for n, word in enumerate(WORDS):
        for _ in range(30 + 3 * n):
            base, throat = person()
            top = base * rng.uniform(1.35, 1.6) * (1 + 0.018 * n)
            stretch = rng.uniform(0.9, 1.25)
            x = voice([(a * stretch, v) for a, v in word], lambda k: top * (1.06 - 0.26 * k * k), throat, 0.10)
            add(out, n + abs(rng.normal(0.02, 0.035)), x, rng.uniform(0.2, 1) * (0.55 + 0.05 * n))
        if n in (4, 3):  # the s of six and seven
            add(out, n + (0.24 if n == 4 else 0.0), band(rng.normal(size=int(0.16 * RATE)), 3800, 9000) * np.hanning(int(0.16 * RATE)), 5.0)
    return air(out, 1.1, 0.30)


def cheer():
    out = np.zeros(int(8.0 * RATE))
    t = seconds(8.0)
    for _ in range(130):
        base, throat = person()
        at = 0.05 + abs(rng.normal(0, 0.22)) if rng.random() < 0.6 else rng.uniform(0.6, 5.0)
        long = rng.uniform(0.6, 2.0)
        up = rng.uniform(1.5, 2.3)
        kind = rng.random()
        path = [(long * 0.25, 'i'), (long * 0.75, 'e')] if kind < 0.3 else [(long * 0.3, 'u'), (long * 0.7, 'u')] if kind < 0.55 else [(long, 'a')]
        add(out, at, voice(path, lambda k: base * up * (0.82 + 0.30 * np.sin(np.pi * np.minimum(k * 1.25, 1)) ** 0.7), throat, 0.12), rng.uniform(0.15, 0.8) * np.exp(-at * 0.22))
    claps = np.zeros_like(out)
    for _ in range(60):
        at, step, loud = rng.uniform(0.3, 1.4), rng.uniform(0.17, 0.27), rng.uniform(0.1, 1) ** 1.5
        f = rng.uniform(900, 2100)
        while at < 7.8:
            c = seconds(0.045)
            add(claps, at, band(rng.normal(size=len(c)), f * 0.6, f * 2.1) * np.exp(-c * 130), loud * min(1, (7.9 - at) / 2.6))
            at += step * rng.uniform(0.94, 1.06)
    out = out + claps * 2.4
    for at, f in ((1.1, 1900), (2.4, 2150), (4.2, 1800)):
        w = seconds(0.7)
        g = f * (1 + 0.32 * np.sin(np.pi * w / 0.7) ** 2)
        add(out, at, np.sin(2 * np.pi * np.cumsum(g) / RATE) * np.hanning(len(w)), 0.55)
    return air(out, 1.3, 0.35) * np.minimum(1, (8.0 - t) / 3.0)


def lever():
    """The knife switch: a creak, brass into brass, the box's thump, and the hum of the current for a moment."""
    out = np.zeros(int(1.3 * RATE))
    c = seconds(0.18)
    add(out, 0.0, band(rng.normal(size=len(c)), 500, 1500) * (np.sin(2 * np.pi * 34 * c) > 0.6) * np.hanning(len(c)), 0.5)
    k = seconds(0.6)
    ring = sum(a * np.sin(2 * np.pi * f * k + rng.uniform(0, 6)) * np.exp(-k * d) for f, a, d in ((820, .8, 22), (1370, .9, 26), (2210, .7, 32), (3480, .5, 44), (5100, .3, 60)))
    add(out, 0.20, ring, 0.6)
    add(out, 0.20, band(rng.normal(size=len(k)), 60, 260) * np.exp(-k * 24), 3.2)
    add(out, 0.20, np.sin(2 * np.pi * 74 * k) * np.exp(-k * 15), 1.0)
    h = seconds(1.0)
    add(out, 0.24, sum(np.sin(2 * np.pi * 60 * n * h) / n for n in (1, 2, 3, 4, 6)) * np.exp(-h * 3.2) * np.minimum(1, h / 0.03), 0.28)
    return out


def plug():
    out = np.zeros(int(0.45 * RATE))
    for at, f, g in ((0.02, 420, 0.7), (0.11, 260, 1.0), (0.16, 640, 0.4)):
        k = seconds(0.12)
        add(out, at, band(rng.normal(size=len(k)), f * 0.6, f * 3) * np.exp(-k * 55) + 0.4 * np.sin(2 * np.pi * f * 0.5 * k) * np.exp(-k * 40), g)
    return out


def rise():
    """Bells that climb as the lights do (lighting.blood: off the ground at .75 s, at the top at 6.15, the star at 6.70)."""
    from math import pi
    total = 12.0
    out = np.zeros(int(total * RATE))
    note = lambda m: 440 * 2 ** ((m - 69) / 12)

    def bell(m, at, loud, long=1.0):
        k = seconds(3.2 * long)
        f = note(m)
        x = sum(a * np.sin(2 * pi * f * r * k + rng.uniform(0, 6)) * np.exp(-k * d / long) for r, a, d in ((1, 1, 2.2), (2.0, .35, 3.6), (3.01, .16, 6), (5.43, .10, 11)) if f * r < 14000)
        add(out, at, x * np.minimum(1, k / 0.003), loud)

    # G major with its sixth and ninth, from low to high, the steps closer together as they go.
    scale = [43, 50, 55, 59, 62, 64, 67, 69, 71, 74, 76, 79, 81, 83, 86, 88, 91, 93, 95, 98]
    for k in range(64):
        u = k / 63
        at = 0.75 + 5.4 * (1.32 * u - 0.32 * u * u)
        place = u * (len(scale) - 5) + (0, 2, 1, 3)[k % 4]
        bell(scale[int(min(place, len(scale) - 1))], at + rng.uniform(0, 0.02), 0.10 + 0.13 * u, 0.7 + 0.3 * u)
    # A breath under it that swells.
    t = seconds(6.7)
    swell = np.zeros(len(t))
    for m in (43, 50, 55, 59, 62, 67, 71):
        for cents in (-6, 0, 5):
            f = note(m) * 2 ** (cents / 1200)
            swell += sum(np.sin(2 * pi * f * h * t + rng.uniform(0, 6)) / h ** 1.7 for h in range(1, 6))
    swell *= np.clip((t - 0.4) / 6.0, 0, 1) ** 2.2 * np.minimum(1, (6.72 - t) / 0.10)
    add(out, 0, swell, 0.045)
    # The star.
    for k, m in enumerate((43, 55, 62, 67, 71, 74, 79, 83, 86, 91, 95, 98)): bell(m, 6.70 + 0.012 * k, 0.30, 1.7)
    for k in range(26): bell(int(rng.choice([86, 88, 91, 93, 95, 98, 103])), 6.9 + rng.uniform(0, 3.2), 0.05 * rng.uniform(0.4, 1), 0.7)
    k = seconds(total - 6.7)
    chord = sum(np.sin(2 * pi * note(m) * 2 ** (c / 1200) * h * k + rng.uniform(0, 6)) / h ** 1.8 for m in (43, 50, 55, 59, 62, 67, 71, 74) for c in (-5, 4) for h in range(1, 5))
    add(out, 6.70, chord * np.minimum(1, k / 0.05) * np.exp(-k * 0.75), 0.06)
    return air(out, 1.8, 0.30) * np.minimum(1, (total - seconds(total)) / 2.5)


def main():
    to = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / 'web/public/audio'
    for name, make, rate, loop in (('crowd', crowd, 40, 8), ('count', count, 44, 0), ('cheer', cheer, 48, 0), ('lever', lever, 48, 0), ('plug', plug, 40, 0), ('rise', rise, 64, 0)):
        x = make()
        x = x / np.abs(x).max() * 0.82
        if loop: x = np.concatenate([x[-int(PAD * RATE):], x, x[:int(PAD * RATE)]])
        with tempfile.TemporaryDirectory() as tmp:
            raw = Path(tmp) / 'x.wav'
            with wave.open(str(raw), 'wb') as f:
                f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
                f.writeframes((x * 32767).astype('<i2').tobytes())
            out = to / f'lighting_{name}.m4a'
            subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(raw), '-map_metadata', '-1', '-c:a', 'aac', '-b:a', f'{rate}k', '-movflags', '+faststart', str(out)], check=True)
        print(f'{out.name}: {len(x) / RATE:.1f} s, {out.stat().st_size / 1024:.0f} KB, rms {20 * np.log10(np.sqrt((x * x).mean())):.0f} dB')


if __name__ == '__main__':
    main()
