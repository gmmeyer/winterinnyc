#!/usr/bin/env python3
"""The sounds of skating, made from nothing with numpy: blades pushing, gliding and stopping, boards, a fall, laces, mittens
clapping, and a waltz from a horn loudspeaker: "The Blue Danube" (Johann Strauss II, 1866: public domain; arrangement ours),
its first strain twice, for a small rink organ.

    python3 tools/winter/skating_sounds.py [OUTDIR]      (default web/public/audio; needs ffmpeg for the AAC)
"""
import subprocess, sys, tempfile, wave
from pathlib import Path
import numpy as np

RATE = 44100
PAD = 0.25     # of a loop, on either side (web/host/sound.ts)
rng = np.random.default_rng(1866)
seconds = lambda s: np.arange(int(round(s * RATE))) / RATE


def band(x, low, high):
    f = np.fft.rfft(x)
    hz = np.fft.rfftfreq(len(x), 1 / RATE)
    return np.fft.irfft(f * np.exp(-(low / np.maximum(hz, 1)) ** 4) * np.exp(-(hz / high) ** 4), len(x))


def add(out, at, x):
    k = int(at * RATE)
    n = min(len(x), len(out) - k)
    out[k:k + n] += x[:n]


def grit(n, low, high, rough):
    """Steel on ice: noise whose loudness flickers as the edge catches."""
    x = band(rng.normal(size=n), low, high)
    flicker = np.abs(band(rng.normal(size=n), 8, rough))
    return x / x.std() * (0.35 + 0.65 * flicker / flicker.mean())


def push(k):
    """An edge digs in, bites harder as the leg straightens, and leaves the ice with a tick."""
    long = 0.44 + 0.05 * k
    t = seconds(long)
    u = t / long
    env = np.minimum(u / 0.12, 1) * (0.45 + 0.75 * u) * np.minimum((1 - u) / 0.16, 1)
    x = grit(len(t), 1500, 5200, 90) * env + grit(len(t), 380, 1100, 60) * env * 0.55
    ring = sum(a * np.sin(2 * np.pi * f * (1 + 0.01 * k) * t) for f, a in ((2310, 0.10), (3170, 0.07), (4730, 0.05))) * env
    out = np.concatenate([x + ring, np.zeros(int(0.08 * RATE))])
    tick = seconds(0.05)
    add(out, long - 0.02, band(rng.normal(size=len(tick)), 2500, 9000) * np.exp(-tick * 140) * 0.9)
    return out


def glide():
    """Four seconds round: a thin hiss, and the ice's hollow rumble under it."""
    n = int(4 * RATE)
    # Noise made of whole cycles of the loop, so its ends meet.
    def ring(low, high):
        hz = np.fft.rfftfreq(n, 1 / RATE)
        f = (rng.normal(size=len(hz)) + 1j * rng.normal(size=len(hz))) * np.exp(-(low / np.maximum(hz, 0.1)) ** 4) * np.exp(-(hz / high) ** 4)
        x = np.fft.irfft(f, n)
        return x / x.std()
    x = ring(2400, 7000) * (0.8 + 0.2 * np.clip(ring(1, 9), -2, 2)) * 0.45 + ring(140, 520) * 0.60 + ring(900, 1900) * 0.22
    p = int(PAD * RATE)
    return np.concatenate([x[-p:], x, x[:p]])


def stop():
    """Both blades across: a long tearing scrape, falling away."""
    t = seconds(1.0)
    env = np.minimum(t / 0.05, 1) * np.exp(-t * 1.7) * np.minimum((1.0 - t) / 0.3, 1)
    return grit(len(t), 900, 6500, 140) * env + grit(len(t), 200, 800, 50) * env * 0.7


def knock(f, d, long=0.5):
    t = seconds(long)
    return sum(a * np.sin(2 * np.pi * f * m * t * (1 - 0.06 * t)) * np.exp(-t * d * m ** 0.7) for m, a in ((1, 1), (1.62, 0.6), (2.41, 0.4), (3.9, 0.2)))


def thud():
    """A padded shoulder into hollow boards, which rattle on their posts."""
    out = np.zeros(int(0.7 * RATE))
    add(out, 0, knock(92, 15))
    t = seconds(0.12)
    add(out, 0, band(rng.normal(size=len(t)), 150, 1400) * np.exp(-t * 55) * 1.6)
    for at in (0.07, 0.12, 0.19):
        add(out, at, knock(188 * rng.uniform(0.9, 1.1), 42, 0.2) * 0.22)
    return out


def fall():
    """Skates away, a soft sit-down, a slide on wool."""
    out = np.zeros(int(1.5 * RATE))
    t = seconds(0.2)
    add(out, 0, grit(len(t), 1800, 6000, 120) * np.hanning(len(t)) * 0.35)
    add(out, 0.34, knock(64, 20) * 1.5)
    t = seconds(0.10)
    add(out, 0.34, band(rng.normal(size=len(t)), 90, 700) * np.exp(-t * 45) * 2.0)
    add(out, 0.47, knock(150, 45, 0.2) * 0.35)
    t = seconds(0.85)
    add(out, 0.40, grit(len(t), 500, 2600, 30) * np.exp(-t * 3.4) * 0.16)
    return out


def lace():
    """Waxed laces pulled through eyelets, three times, and the knot."""
    out = np.zeros(int(1.6 * RATE))
    for at, long in ((0.05, 0.24), (0.42, 0.26), (0.80, 0.24), (1.22, 0.16)):
        t = seconds(long)
        u = t / long
        zip_ = band(rng.normal(size=len(t)), 900 + 500 * at, 5200) * np.sin(np.pi * u) ** 0.7
        add(out, at, zip_ * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * (60 + 60 * u) * t))))
    return out


def clap():
    """An old man in wool gloves, for a good while."""
    out = np.zeros(int(4.2 * RATE))
    at = 0.05
    while at < 3.7:
        t = seconds(0.09)
        add(out, at, (band(rng.normal(size=len(t)), 250, 1500) + 0.4 * band(rng.normal(size=len(t)), 1500, 3200)) * np.exp(-t * rng.uniform(60, 85)) * rng.uniform(0.7, 1) * min(1, (4.0 - at) / 1.2))
        at += rng.uniform(0.27, 0.32)
    return out


# ---- The waltz ----

BEAT = 0.375                       # 160 to the minute; 2 x 32 bars of 3 are 72 s
#  (beat within the strain, note, beats). C major; the strain begins with its pickup, a beat before the first bar.
def strain():
    tune, echo = [], []
    def phrase(bar, notes, long, ends):
        """da-da-da-da daaa, plink plink, plink plink."""
        tune.append((bar * 3 - 1, notes[0], 0.9))
        for j in range(3):
            tune.append((bar * 3 + j, notes[j + 1], 0.9))
        tune.append((bar * 3 + 3, long, 2.8))
        for beat, pair in zip((5, 6, 8, 9), (ends[0], ends[0], ends[1], ends[1])):
            echo.append((bar * 3 + beat, pair))
    C, D, E, F, G, A, B = 60, 62, 64, 65, 67, 69, 71
    phrase(0, (C, C, E, G), G, ((76, 79), (72, 76)))
    phrase(4, (C, C, E, G), G, ((77, 79), (74, 77)))
    phrase(8, (B - 12, B - 12, D, A), A, ((77, 81), (74, 77)))
    phrase(12, (B - 12, B - 12, D, A), A, ((76, 81), (72, 76)))
    phrase(16, (C, C, E, G), 72, ((79, 84), (76, 79)))
    phrase(20, (C, C, E, G), 72, ((81, 84), (77, 81)))
    b = 24 * 3
    tune += [(b - 1, D, .9), (b, D, .9), (b + 1, F, .9), (b + 2, A, .9), (b + 3, A, 3.9), (b + 7, 66, .95), (b + 8, G, .95),
             (b + 9, 76, 3.9), (b + 13, 72, .95), (b + 14, E, .95), (b + 15, E, 1.95), (b + 17, D, .95), (b + 18, A, 1.95), (b + 20, G, .95), (b + 21, C, 1.8)]
    # Bass and two chords a bar.
    c, g7, f, dm, dim = (48, (60, 64, 67)), (43, (59, 62, 65)), (41, (60, 65, 69)), (50, (57, 62, 65)), (42, (60, 63, 69))
    bars = [c, c, c, c, c, c, g7, g7, g7, g7, g7, g7, g7, g7, c, c, c, c, c, c, c, c, f, f, dm, dm, dim, (43, (60, 64, 67)), (43, (60, 64, 67)), g7, g7, c]
    return tune, echo, bars


def waltz():
    total = 72.0
    n = int(total * RATE)
    out = np.zeros(n)
    hz = lambda note: 440 * 2 ** ((note - 69) / 12)

    def put(at, x):
        """Onto the loop, its tail running over the end to the start."""
        k = int(at * RATE) % n
        for j in range(0, len(x), n):
            part = x[j:j + n]
            end = min(len(part), n - k)
            out[k:k + end] += part[:end]
            out[:len(part) - end] += part[end:]

    def pipe(note, beats, loud, stops, vib=0.0):
        long = beats * BEAT
        t = seconds(long + 0.12)
        env = np.minimum(t / 0.035, 1) * np.clip((long + 0.10 - t) / 0.10, 0, 1)
        f = hz(note)
        phase = 2 * np.pi * f * t + vib * np.sin(2 * np.pi * 5.6 * t) * np.minimum(t / 0.5, 1)
        return sum(a * np.sin(m * phase + m) for m, a in stops if f * m < 9000) * env * loud

    def bell(note, loud):
        t = seconds(1.1)
        f = hz(note)
        return sum(a * np.sin(2 * np.pi * f * m * t) * np.exp(-t * d) for m, a, d in ((1, 1, 5), (2.76, 0.35, 9), (5.4, 0.15, 16))) * np.minimum(t / 0.002, 1) * loud

    flute = ((1, 1), (2, 0.42), (3, 0.13), (4, 0.10), (6, 0.03))
    reed = ((1, 1), (2, 0.7), (3, 0.5), (4, 0.3), (5, 0.2), (6, 0.12))
    tune, echo, bars = strain()
    for turn in range(2):
        start = turn * 96
        # A little push and pull, as a dancer would have it, that comes out even over eight bars.
        when = lambda b: (start + b + 0.16 * np.sin(2 * np.pi * b / 24)) * BEAT
        for b, note, beats in tune:
            lift = 12 if turn else 0
            put(when(b), pipe(note + 12, beats, 0.34, flute, 0.10))
            put(when(b), pipe(note + lift, beats, 0.15, reed, 0.07))
            if turn:
                put(when(b), bell(note + 24, 0.09))
        for b, pair in echo:
            for note in pair:
                put(when(b), bell(note + 12, 0.16))
                put(when(b), pipe(note, 0.45, 0.07, flute))
        for k, (bass, chord) in enumerate(bars):
            put(when(k * 3), pipe(bass, 0.95, 0.42, ((1, 1), (2, 0.5), (3, 0.22), (4, 0.1))))
            if k == 31:
                put(when(k * 3 + 1), pipe(60, 0.5, 0.12, reed))
                continue
            for j in (1, 2):
                for note in chord:
                    put(when(k * 3 + j - (0.05 if j == 1 else 0)), pipe(note, 0.5, 0.085, reed))
    # Out of a horn, over ice, past walls.
    x = np.concatenate([out[-RATE:], out, out[:RATE]])
    x = band(x, 260, 3600)
    x = np.tanh(x / np.abs(x).max() * 1.7)
    wet = np.zeros_like(x)
    for d, g in ((0.043, 0.24), (0.071, 0.18), (0.127, 0.14), (0.211, 0.10), (0.337, 0.06)):
        k = int(d * RATE)
        wet[k:] += x[:-k] * g
    x = x + band(wet, 250, 2200)
    p = int(PAD * RATE)
    return x[RATE - p:RATE + n + p]


def main():
    to = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / 'web/public/audio'
    all_ = [(f'push_{k + 1}', lambda k=k: push(k), 48) for k in range(3)] + [('glide', glide, 48), ('stop', stop, 48), ('thud', thud, 40), ('fall', fall, 40), ('lace', lace, 40), ('clap', clap, 40), ('waltz', waltz, 40)]
    size = 0
    for name, make, rate in all_:
        x = make()
        x = x / np.abs(x).max() * 0.8
        with tempfile.TemporaryDirectory() as tmp:
            raw = Path(tmp) / 'x.wav'
            with wave.open(str(raw), 'wb') as f:
                f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
                f.writeframes((x * 32767).astype('<i2').tobytes())
            out = to / f'skate_{name}.m4a'
            subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(raw), '-map_metadata', '-1', '-c:a', 'aac', '-b:a', f'{rate}k', '-movflags', '+faststart', str(out)], check=True)
        size += out.stat().st_size
        print(f'{out.name}: {len(x) / RATE:.1f} s, {out.stat().st_size / 1024:.0f} KB')
    print(f'{size / 1024:.0f} KB in all')


if __name__ == '__main__':
    main()
