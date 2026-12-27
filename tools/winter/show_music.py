#!/usr/bin/env python3
"""The music of the holiday show at the Merriwick (web/blood/show*.blood), made from nothing with numpy: a small theater band and
the house clapping, one stereo file that the dance follows beat by beat.

    python3 tools/winter/show_music.py [OUTDIR]      (default web/public/audio; needs ffmpeg for the AAC; half a minute)

The tunes are old carols, long in the public domain; arrangements, the overture and the bridges are ours:
    snowfall   "Good King Wenceslas" (the spring carol Tempus adest floridum, 1582)
    avenue     "God Rest Ye Merry, Gentlemen" (traditional English), swung
    finale     "Jingle Bells" (James Lord Pierpont, 1857)
    bows       "Joy to the World" (tune "Antioch", Lowell Mason, 1839)
"""
import subprocess, sys, tempfile, wave
from pathlib import Path
import numpy as np

RATE = 44100
rng = np.random.default_rng(1932)
# (beats a minute, beats): show_steps.blood's PARTS. Change both.
PARTS = [(120, 20), (108, 64), (126, 16), (132, 64), (138, 16), (144, 128), (120, 32), (120, 16)]
OVERTURE, SNOW, CHANGE, AVENUE, CHANGE_2, FINALE, BOWS, OUT = range(8)
BEGINS = np.concatenate([[0], np.cumsum([b * 60 / m for m, b in PARTS])])
TOTAL = BEGINS[-1] + 2.0
dry = np.zeros((2, int(TOTAL * RATE)))
wet = np.zeros_like(dry)
seconds = lambda s: np.arange(int(s * RATE)) / RATE


def when(part, beat):
    return BEGINS[part] + beat * 60 / PARTS[part][0]


def band(x, low, high):
    f = np.fft.rfft(x)
    hz = np.fft.rfftfreq(len(x), 1 / RATE)
    return np.fft.irfft(f * np.exp(-(low / np.maximum(hz, 1)) ** 4) * np.exp(-(hz / high) ** 4), len(x))


def put(at, x, pan=0.0, room=0.3):
    """At a time, from a place (-1 left .. 1 right), with so much of the hall round it."""
    k = max(int(at * RATE), 0)
    n = min(len(x), dry.shape[1] - k)
    if n <= 0:
        return
    a = (pan + 1) * np.pi / 4
    for ch, g in ((0, np.cos(a)), (1, np.sin(a))):
        dry[ch, k:k + n] += x[:n] * g
        wet[ch, k:k + n] += x[:n] * g * room


hertz = lambda note: 440 * 2 ** ((note - 69) / 12)


def shaped(t, long, attack, release):
    return np.minimum(1, t / attack) * np.clip((long + release - t) / release, 0, 1)


# ---- The band ----

def bowed(note, long, loud, attack=0.09, bright=1.0, voices=3):
    """Strings: a few players a little apart in tune, slow to speak."""
    t = seconds(long + 0.35)
    f = hertz(note)
    out = np.zeros(len(t))
    for v in range(voices):
        wobble = 1 + rng.uniform(-0.0022, 0.0022)
        phase = 2 * np.pi * f * wobble * t + 0.010 * f / 5.3 * np.sin(2 * np.pi * (5.3 + 0.3 * v) * t + v) * np.minimum(1, t / 0.4) + rng.uniform(0, 6)
        for h in range(1, min(16, int(8000 * bright / f) + 1)):
            out += np.sin(phase * h) / h * np.exp(-(h * f / (2600 * bright)) ** 1.2)
    return out * shaped(t, long, attack, 0.30) * loud / voices


def brass(note, long, loud, bite=1.0):
    """Trumpets and trombones: brighter the louder they speak, with a bite at the front."""
    t = seconds(long + 0.12)
    f = hertz(note)
    env = np.minimum(1, t / 0.022) * (0.72 + 0.28 * np.exp(-t * 9)) * np.clip((long + 0.08 - t) / 0.08, 0, 1)
    out = np.zeros(len(t))
    for v in (-1, 1):
        phase = 2 * np.pi * f * (1 + 0.0014 * v) * t - 0.05 * np.exp(-t * 40) + 0.02 * np.sin(2 * np.pi * 5.6 * t) * np.clip((t - 0.25) * 3, 0, 1)
        for h in range(1, min(18, int(9500 / f) + 1)):
            out += np.sin(phase * h + h * 0.1) * h ** -0.75 * env ** (1 + 0.16 * h) * np.exp(-(h * f / (3300 * bite)) ** 1.5)
    return out * loud * 0.42


def bell(note, loud, long=1.6):
    """A celesta's plates."""
    f = hertz(note)
    t = seconds(long)
    out = sum(a * np.sin(2 * np.pi * f * m * t) * np.exp(-t * d) for m, a, d in ((1, 1, 2.6), (2, .22, 4), (4.02, .30, 9), (9.3, .06, 30)) if f * m < 15000)
    return out * loud * np.minimum(1, t / 0.0015) * np.clip((long - t) / 0.2, 0, 1)


def chime(note, loud):
    f = hertz(note)
    t = seconds(3.2)
    out = sum(a * np.sin(2 * np.pi * f * m * t + m) * np.exp(-t * d) for m, a, d in ((1, .7, .9), (2, .7, 1.2), (2.98, .5, 1.7), (4.1, .35, 2.6), (5.4, .25, 3.8)) if f * m < 15000)
    return out * loud * np.minimum(1, t / 0.002) * np.clip((3.2 - t) / 0.5, 0, 1)


def plucked(note, long, loud):
    """The string bass."""
    f = hertz(note)
    t = seconds(long + 0.1)
    out = sum(np.sin(2 * np.pi * f * h * t) / h ** 1.25 * np.exp(-t * (1.6 + 1.7 * h)) for h in range(1, 9))
    out += band(rng.normal(size=len(t)), 300, 1800) * np.exp(-t * 90) * 0.25
    return out * loud * shaped(t, long, 0.004, 0.08)


def reed(note, long, loud):
    """Clarinets."""
    f = hertz(note)
    t = seconds(long + 0.1)
    phase = 2 * np.pi * f * t + 0.03 * np.sin(2 * np.pi * 5 * t) * np.minimum(1, t / 0.4)
    out = sum(np.sin(phase * h) * a for h, a in ((1, 1), (2, .06), (3, .42), (5, .22), (7, .11), (9, .05)) if f * h < 10000)
    return out * loud * shaped(t, long, 0.025, 0.07)


def tap_noise(long, low, high, fall):
    t = seconds(long)
    x = band(rng.normal(size=len(t)), low, high)
    return x / np.abs(x).max() * np.exp(-t * fall)


KICK = (lambda t: np.sin(2 * np.pi * (52 * t + 3.2 * (1 - np.exp(-t * 34)))) * np.exp(-t * 11))(seconds(0.4))
SNARE = [0.7 * tap_noise(0.22, 1200, 9000, 22) + (lambda t: 0.35 * np.sin(2 * np.pi * 190 * t) * np.exp(-t * 30))(seconds(0.22)) for _ in range(4)]
BRUSH = [tap_noise(0.16, 2500, 9500, 26) for _ in range(4)]
HAT = [tap_noise(0.07, 6500, 15000, 70) for _ in range(4)]
RIDE = [0.5 * tap_noise(0.7, 5000, 14000, 7) + (lambda t: sum(np.sin(2 * np.pi * f * t) for f in (3170, 4630, 5810)) * 0.07 * np.exp(-t * 9))(seconds(0.7)) for _ in range(3)]
CRASH = tap_noise(2.8, 2500, 14000, 1.7)
JINGLE = [sum(np.sin(2 * np.pi * rng.uniform(4800, 9800) * seconds(0.14) + rng.uniform(0, 6)) for _ in range(9)) / 9 * np.exp(-seconds(0.14) * 30) for _ in range(5)]
TIMP = lambda note, loud: (lambda t: (np.sin(2 * np.pi * hertz(note) * t) + .5 * np.sin(2 * np.pi * hertz(note) * 1.5 * t) * np.exp(-t * 3) + .3 * np.sin(2 * np.pi * hertz(note) * 1.98 * t) * np.exp(-t * 4)) * np.exp(-t * 3.4) * loud)(seconds(1.3))
SHOE = [tap_noise(0.045, 1400, 7000, 130) for _ in range(8)]
any_of = lambda these: these[rng.integers(len(these))]


def roll(part, a, b, x, quiet, loud, rate=16, pan=0.1):
    """A stick roll, swelling."""
    t0, t1 = when(part, a), when(part, b)
    n = int((t1 - t0) * rate)
    for k in range(n):
        put(t0 + (k + rng.uniform(-.1, .1)) / rate, (x() if callable(x) else any_of(x)) * (quiet + (loud - quiet) * (k / n) ** 1.6), pan)


def line(part, start, tune, voice, loud, up=0, pan=0.0, room=0.35, short=0.92, swing=False):
    """A tune: (note or None, beats) one after another."""
    b = start
    beat = 60 / PARTS[part][0]
    for note, long in tune:
        if note is not None:
            s = b
            if swing and abs(b % 1 - 0.5) < 0.01:
                s = b + 0.16
            put(when(part, s) + rng.uniform(-.004, .006), voice(note + up, long * beat * short, loud * rng.uniform(.92, 1.0)), pan, room)
        b += long
    return b


def notes(text):
    """"g4 a4:2 -:1": names and beats (1 if not said)."""
    out = []
    for word in text.split():
        name, _, long = word.partition(':')
        long = float(long or 1)
        if name == '-':
            out.append((None, long))
            continue
        step = {'c': 0, 'd': 2, 'e': 4, 'f': 5, 'g': 7, 'a': 9, 'b': 11}[name[0]]
        step += name.count('#') - (1 if len(name) > 2 and name[1] == 'b' else 0)
        out.append((12 * (int(name[-1]) + 1) + step, long))
    return out


CHORDS = {'G': (43, 'maj'), 'C': (48, 'maj'), 'D': (50, 'maj'), 'D7': (50, 'dom'), 'Em': (52, 'min'), 'Am': (45, 'min'), 'B7': (47, 'dom'), 'A7': (45, 'dom'), 'A': (45, 'maj'), 'F': (41, 'maj'),
          'G7': (43, 'dom'), 'Dm': (50, 'min'), 'E7': (52, 'dom'), 'Bm': (47, 'min'), 'F#7': (42, 'dom'), 'E': (52, 'maj')}


def chord(name, about=60):
    """Its notes, near a middle one."""
    root, kind = CHORDS[name]
    steps = {'maj': (0, 4, 7), 'min': (0, 3, 7), 'dom': (0, 4, 7, 10)}[kind]
    return sorted((root + s - about + 6) % 12 + about - 6 for s in steps)


# ---- The score ----

def overture():
    p = OVERTURE
    roll(p, 0, 4, lambda: TIMP(38, 1), .05, .45, 13, -.2)
    # A call that climbs, answered; ours.
    call = notes('d4:.5 d4:.5 g4 b4 d5:1.5 b4:.5 c5 e5 d5:2')
    line(p, 4, call, brass, .50, 0, -.25)
    line(p, 4, call, brass, .34, -12, .25)
    line(p, 12, notes('e5 d5 c5 b4 a4:1.5 b4:.5 c5 a4'), brass, .42, 0, -.2)
    for b, name in ((4, 'G'), (8, 'C'), (10, 'G'), (12, 'C'), (14, 'G'), (16, 'D7')):
        long = 4 if b in (4, 16) else 2
        for n in chord(name, 62):
            put(when(p, b), bowed(n, long * .5 * .95, .20), rng.uniform(-.6, .6), .5)
        put(when(p, b), plucked(chord(name, 40)[0], long * .5, .55))
        put(when(p, b), TIMP(chord(name, 43)[0], .35), -.2)
    put(when(p, 4), CRASH * .22, .3)
    # Strings run up; the curtain goes with them.
    for k in range(32):
        scale = [50, 52, 54, 55, 57, 59, 60]
        n = scale[k % 7] + 12 * (k // 7) if k < 29 else 86
        put(when(p, 14 + k * .17), bowed(n + 12, .10, .10 + .10 * k / 32, .015, 1.2, 2), -.5 + k / 32, .6)
    for k in range(10):
        put(when(p, 18.2 + k * .16), bell(74 + [0, 5, 7, 12, 17, 19, 24, 29, 31, 36][k] - 7, .15), rng.uniform(-.7, .7), .8)


WENCESLAS = 'g4 g4 g4 a4 g4 g4 d4:2 e4 d4 e4 f#4 g4:2 g4:2 '
WENCESLAS_2 = 'd5 c5 b4 a4 b4 a4 g4:2 e4 d4 e4 f#4 g4:2 g4:2 d4 d4 e4 f#4 g4 g4 a4:2 d5 c5 b4 a4 g4:4'
WENCESLAS_CHORDS = ['G', 'G', 'C', 'G', 'G', 'G', 'C', 'G', 'G', 'Em', 'C', 'G', 'D', 'D7', 'G', 'G']


def snow():
    p = SNOW
    whole_tune = notes(WENCESLAS + WENCESLAS + WENCESLAS_2)
    # The celesta alone, then with the clarinets, then everybody, softly.
    b = 0
    for note, long in whole_tune:
        at = when(p, b) + rng.uniform(0, .006)
        put(at, bell(note + 24, .30 if b < 48 else .36), .25, .8)
        if long > 1:
            put(when(p, b + 1), bell(note + 19, .10), -.4, .8)
            put(when(p, b + 1.5), bell(note + 28, .08), .6, .8)
        if 16 <= b < 48:
            put(at, reed(note + 12, long * .5, .11), -.3, .5)
        if b >= 32:
            put(at, bowed(note + 12, long * 60 / 108 * .97, .30, .05), -.45, .55)
        if b >= 48:
            put(at, bowed(note + 24, long * 60 / 108 * .97, .16, .06), .45, .6)
            put(at, brass(note, long * 60 / 108 * .95, .20, .55), .1, .5)
        b += long
    for k, name in enumerate(WENCESLAS_CHORDS):
        b = k * 4
        for n in chord(name, 64):
            put(when(p, b), bowed(n, 4 * 60 / 108, .10 + .05 * (k >= 8), .25, .8), rng.uniform(-.7, .7), .6)
        # A harp turning over under it.
        c = chord(name, 56)
        for j in range(8):
            n = c[[0, 1, 2, 1][j % 4] % len(c)] + (12 if j % 4 == 3 else 0) + (0 if j < 4 else 12)
            put(when(p, b + j * .5), plucked(n, .7, .17), .5, .7)
        put(when(p, b), plucked(chord(name, 41)[0], 1.0, .40), 0, .3)
        put(when(p, b + 2), plucked(chord(name, 41)[-1], 1.0, .28), 0, .3)
        if k >= 4:
            for j in range(8):
                put(when(p, b + j * .5), any_of(JINGLE) * (.30 if j % 2 == 0 else .14), -.55, .4)
        if k >= 12:
            put(when(p, b), KICK * .35)
    # For the arrowhead's reach at the end.
    for k in range(14):
        put(when(p, 58.6 + k * .11), bell(67 + [0, 4, 7, 12][k % 4] + 12 * (k // 4), .13), -.6 + k * .09, .9)
    put(when(p, 60), CRASH * .16, .3)
    for n in (43, 55, 59, 62, 67, 71, 74, 79):
        put(when(p, 60), bowed(n, 2.1, .14, .06), rng.uniform(-.6, .6), .6)
    put(when(p, 60), chime(79, .10), .2, .7)


def drums(part, a, b, loud=1.0, swing=True, shoes=0.0):
    for k in range(a, b):
        strong = k % 4 in (1, 3)
        put(when(part, k), KICK * (.55 if not strong else .22) * loud)
        put(when(part, k), any_of(RIDE) * .16 * loud, .4)
        if strong:
            put(when(part, k), any_of(SNARE) * .26 * loud, -.1)
            put(when(part, k), any_of(HAT) * .18 * loud, -.4)
            put(when(part, k + (.66 if swing else .5)), any_of(RIDE) * .11 * loud, .4)


def walk(part, start, chords, loud=.62, each=4):
    """A bass that walks from chord to chord."""
    beat = 60 / PARTS[part][0]
    for k, name in enumerate(chords):
        root = chord(name, 41)[0]
        c = sorted(set(chord(name, 43)))
        after = chord(chords[(k + 1) % len(chords)], 41)[0]
        steps = [root, c[1 % len(c)], c[2 % len(c)], after + (1 if after < c[-1] else -1)]
        for j in range(each):
            put(when(part, start + k * each + j), plucked(steps[j % 4], beat * .95, loud), .05, .15)


def comp(part, start, chords, loud=.16, each=4, voice=brass):
    beat = 60 / PARTS[part][0]
    for k, name in enumerate(chords):
        for off, long in ((1.66, .22), (3, .4)) if each == 4 else ((1.66, .25),):
            for n in chord(name, 64):
                put(when(part, start + k * each + off), voice(n, long * beat, loud), -.35, .3)


def change():
    p = CHANGE
    # Fingers snap, the bass starts to walk; the band tells what's coming.
    walk(p, 0, ['Em', 'Em', 'B7', 'B7'], .5)
    for k in range(16):
        if k % 2:
            put(when(p, k), any_of(BRUSH) * .24, .2)
            put(when(p, k), any_of(HAT) * .2, -.3)
        elif k >= 8:
            put(when(p, k), KICK * .4)
    line(p, 4, notes('e5:.5 g5:.5 b5:1 - a5:.5 g5:.5 e5:1'), reed, .16, 0, -.3, swing=True)
    line(p, 8, notes('- b4:.5 d#5:.5 f#5:1 a5:1'), reed, .17, 0, -.3, swing=True)
    line(p, 12, notes('b5:.5 a5:.5 f#5:.5 d#5:.5 b4:1.6'), brass, .30, 0, .2, swing=True)
    roll(p, 14, 16, SNARE, .03, .22)


MERRY_A = 'e4 e4 b4 b4 a4 g4 f#4 e4 d4 e4 f#4 g4 a4 b4:3 '
MERRY_B = 'b4 c5 a4 b4 c5 d5 e5 b4 a4 g4 e4 f#4 g4 a4:2 g4 a4 b4:2 c5 b4 b4 a4 g4 f#4 e4:2 g4:.5 f#4:.5 e4 a4:2 g4 a4 b4 c5 d5 e5 b4 a4 g4 f#4 e4:3'
MERRY_CHORDS = ['Em', 'Em', 'Em', 'B7', 'Am', 'G', 'Em', 'D', 'G', 'B7', 'Em', 'D', 'G', 'B7', 'Em']


def avenue():
    p = AVENUE
    drums(p, 0, 60)
    walk(p, 0, ['Em'] + MERRY_CHORDS)
    comp(p, 4, MERRY_CHORDS[:-1])
    # Four bars by the clarinets, the rest by the trumpets, strings on top for the last eight bars.
    a, b = notes(MERRY_A), notes(MERRY_B)
    line(p, 3, a, reed, .20, 12, -.25, swing=True)
    line(p, 3, a, brass, .26, 0, .25, short=.7, swing=True)
    line(p, 19, b, brass, .38, 0, -.15, short=.8, swing=True)
    line(p, 19, b, brass, .20, 12, .2, short=.7, swing=True)
    # Shouts behind the wheels.
    for bar in range(7, 14):
        for n in chord(MERRY_CHORDS[bar - 1], 70):
            put(when(p, bar * 4 + 1.66), brass(n, .11, .13), .45)
            put(when(p, bar * 4 + 2.66), brass(n, .16, .15), .45)
    for k in range(4):
        put(when(p, 28 + 8 * k), CRASH * .10, .35)
    # Brakes on, two hits, the pose by the lamppost.
    for at, long in ((60, .2), (61, .2), (62, 1.1)):
        for n in (40, 52, 59, 64, 67, 71, 73, 78) if at == 62 else (40, 52, 59, 64, 67, 71):
            put(when(p, at), brass(n, long, .20), rng.uniform(-.5, .5), .5)
        put(when(p, at), KICK * .7)
        put(when(p, at), any_of(SNARE) * .4)
    put(when(p, 62), CRASH * .26, .2)
    # Shoes on the boards.
    for k in range(64):
        for s in range(5):
            put(when(p, k) + abs(rng.normal(0, .006)), any_of(SHOE) * (.055 if k < 60 else .02), rng.uniform(-.8, .8), .5)


def change_2():
    p = CHANGE_2
    walk(p, 0, ['C', 'F', 'G7', 'G7'], .55)
    drums(p, 0, 16, .6, False)
    for k in range(32):
        put(when(p, k * .5), any_of(JINGLE) * (.5 if k % 2 == 0 else .25), -.5, .4)
    line(p, 0, notes('g5:.5 e5:.5 c5 g4 -:1 a5:.5 f5:.5 c5 a4 -:1 b5:.5 g5:.5 f5 d5 b4 '), reed, .16, 0, -.3)
    roll(p, 10, 16, SNARE, .02, .34)
    roll(p, 12, 16, lambda: TIMP(43, 1), .03, .30, 12, -.2)
    for k in range(4):
        put(when(p, 12 + k), brass([67, 71, 74, 77][k], .36, .30), -.2)
        put(when(p, 12 + k), brass([55, 59, 62, 65][k], .36, .24), .2)


DASHING = 'g4 e5 d5 c5 g4:4 g4 e5 d5 c5 a4:4 a4 f5 e5 d5 b4:4 g5 g5 f5 d5 e5:4 g4 e5 d5 c5 g4:4 g4 e5 d5 c5 a4:4 a4 f5 e5 d5 g5 g5 g5 g5 a5 g5 f5 d5 c5:2 g5:2'
DASHING_CHORDS = ['C', 'C', 'C', 'F', 'F', 'G7', 'G7', 'C', 'C', 'C', 'C', 'F', 'F', 'G7', 'G7', 'C']
JINGLES = 'e5 e5 e5:2 e5 e5 e5:2 e5 g5 c5:1.5 d5:.5 e5:4 f5 f5 f5:1.5 f5:.5 f5 e5 e5 e5:.5 e5:.5 e5 d5 d5 e5 d5:2 g5:2 e5 e5 e5:2 e5 e5 e5:2 e5 g5 c5:1.5 d5:.5 e5:4 f5 f5 f5:1.5 f5:.5 f5 e5 e5 e5:.5 e5:.5 g5 g5 f5 d5 c5:4'
JINGLES_CHORDS = ['D', 'D', 'D', 'D', 'G', 'D', 'E7', 'A7', 'D', 'D', 'D', 'D', 'G', 'D', 'A7', 'D']


def finale():
    p = FINALE
    beat = 60 / 144
    drums(p, 0, 124, 1.0, False)
    walk(p, 0, DASHING_CHORDS + JINGLES_CHORDS[:-1] + ['D'], .6)
    comp(p, 0, DASHING_CHORDS, .13)
    comp(p, 64, JINGLES_CHORDS[:-1], .17)
    for k in range(248):
        put(when(p, k * .5), any_of(JINGLE) * (.55 if k % 2 == 0 else .26), -.5, .35)
    verse, song = notes(DASHING), notes(JINGLES)
    line(p, 0, verse[:22], reed, .20, 12, -.3)
    line(p, 0, verse[:22], brass, .30, 0, .2, short=.75)
    b = sum(n[1] for n in verse[:22])
    line(p, b, verse[22:], brass, .38, 0, -.15, short=.8)
    line(p, b, verse[22:], bowed, .30, 12, .4)
    # The chorus, a step up, everybody; the second half over bells.
    line(p, 64, song, brass, .46, 2, -.2, short=.8)
    line(p, 64, song, brass, .26, -10, .3, short=.8)
    line(p, 64, song, bowed, .26, 14, .5)
    b = 64
    for note, long in song:
        if 96 <= b < 124:
            put(when(p, b), bell(note + 26, .20, .8), .1, .5)
        b += long
    # Answers from the trombones where the tune holds.
    for start in (76, 108):
        line(p, start, notes('- a3:.5 b3:.5 c#4 d4'), brass, .36, 0, .4)
    for k in (0, 32, 48, 64, 80, 96, 112):
        put(when(p, k), CRASH * .17, .35)
    for k in range(64, 120, 2):
        put(when(p, k), any_of(SNARE) * .20, -.1)
    roll(p, 60, 64, SNARE, .03, .30)
    roll(p, 104, 112, SNARE, .02, .24)
    roll(p, 116, 120, SNARE, .03, .26)
    # The last kick, the arms going up, and a chord to hold them there.
    for at, long, much in ((120, .25, .20), (121, .25, .20), (122, 3.0, .22)):
        for n in (38, 50, 57, 62, 66, 69, 74, 78, 81):
            put(when(p, at), brass(n, long * beat if long < 1 else 2.3, much), rng.uniform(-.6, .6), .5)
        put(when(p, at), KICK * .8)
        put(when(p, at), TIMP(38, .4), -.2)
    put(when(p, 122), CRASH * .34, .2)
    roll(p, 122, 127, lambda: TIMP(38, 1), .22, .05, 13, -.2)
    for k in range(120):
        for s in range(6):
            put(when(p, k) + abs(rng.normal(0, .005)), any_of(SHOE) * (.05 if k < 58 else .085 if k % 2 else .03), rng.uniform(-.8, .8), .5)


JOY = 'd5:2 c#5:1.5 b4:.5 a4:3 g4 f#4:2 e4:2 d4:3 a4 b4:3 b4 c#5:3 c#5 d5:4 d5:4'
JOY_CHORDS = ['D', 'D', 'A7', 'D', 'G', 'A7', 'D', 'D']


def bows():
    p = BOWS
    tune = notes(JOY)
    line(p, 0, tune, brass, .46, 0, -.2)
    line(p, 0, tune, brass, .28, -12, .25)
    line(p, 0, tune, bowed, .30, 12, .5)
    for k, name in enumerate(JOY_CHORDS):
        for n in chord(name, 64):
            put(when(p, k * 4), brass(n, 1.6, .11), rng.uniform(-.6, .6), .5)
            put(when(p, k * 4), bowed(n + 12, 1.9, .10), rng.uniform(-.6, .6), .5)
        for j in range(4):
            put(when(p, k * 4 + j), plucked(chord(name, 41)[[0, 0, -1, 0][j]], .45, .55))
            put(when(p, k * 4 + j), KICK * (.5 if j % 2 == 0 else .2))
            put(when(p, k * 4 + j), any_of(SNARE) * (.05 if j % 2 == 0 else .20))
        put(when(p, k * 4), TIMP(chord(name, 43)[0], .30), -.2)
        if k % 2 == 0:
            put(when(p, k * 4), chime(chord(name, 74)[-1], .13), .3, .7)
            put(when(p, k * 4), CRASH * .12, .3)


def out():
    p = OUT
    # The snow's tune once more, on the way to the doors.
    b = 0
    for note, long in notes('g4 g4 g4 a4 g4 g4 d4:2 e4 d4 e4 f#4 g4:4'):
        put(when(p, b), bell(note + 24 - 5, .26), .2, .9)
        b += long
    for k, name in enumerate(('D', 'D', 'G', 'D')):
        for n in chord(name, 62):
            put(when(p, 4 * k), bowed(n, 2.1, .12, .2, .8), rng.uniform(-.6, .6), .7)
        put(when(p, 4 * k), plucked(chord(name, 41)[0], 1.2, .3))


# ---- The house ----

def clapping():
    """Some hundreds of hands, thicker and thinner as show_stage.blood's applause()."""
    ease = lambda a, b, x: (lambda k: k * k * (3 - 2 * k))(np.clip((x - a) / (b - a), 0, 1))
    during = lambda a, b, c, d, x: ease(a, b, x) * (1 - ease(c, d, x))
    grid = np.arange(0, TOTAL, 0.05)
    much = np.zeros(len(grid))
    for part, f in ((SNOW, lambda b: ease(61.5, 64, b)), (CHANGE, lambda b: 1 - ease(5, 10, b)), (AVENUE, lambda b: ease(61, 64, b)), (CHANGE_2, lambda b: 1 - ease(5, 10, b)),
                    (FINALE, lambda b: .4 * during(70, 73, 78, 82, b) + .6 * during(103, 106, 112, 116, b) + ease(121, 123, b)), (BOWS, lambda b: np.ones_like(b)), (OUT, lambda b: 1 - .9 * ease(7, 15, b))):
        at = (grid >= BEGINS[part]) & (grid < BEGINS[part + 1])
        much[at] = f((grid[at] - BEGINS[part]) * PARTS[part][0] / 60)
    much[grid >= BEGINS[-1]] = .1 * np.clip((TOTAL - grid[grid >= BEGINS[-1]]) / 2, 0, 1)
    hands = [tap_noise(0.035, f * .6, f * 1.8, 150) for f in rng.uniform(900, 2600, 60)]
    people = 150
    for _ in range(people):
        every, t, pan, near = rng.uniform(.19, .30), rng.uniform(0, .3), rng.uniform(-1, 1), rng.uniform(.3, 1) ** 2
        keen, clap = rng.uniform(0.05, .7), any_of(hands)
        while t < TOTAL - .1:
            m = much[int(t / 0.05)]
            if m > keen * .9:
                put(t, clap * .060 * near * rng.uniform(.6, 1) * (.4 + .6 * m), pan, .5)
            t += every * rng.uniform(.93, 1.07)
            if m == 0:
                t += .2


def hall(x):
    """The room: a soft tail, a different one for each ear."""
    out = np.zeros_like(x)
    t = seconds(1.9)
    for ch in (0, 1):
        tail = band(rng.normal(size=len(t)), 160, 5200) * np.exp(-t * 3.4) * np.minimum(1, t / 0.012)
        tail /= np.sqrt((tail ** 2).sum())
        n = x.shape[1] + len(tail)
        n = 1 << (n - 1).bit_length()
        out[ch] = np.fft.irfft(np.fft.rfft(x[ch], n) * np.fft.rfft(tail, n), n)[:x.shape[1]]
    return out


def main():
    to = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / 'web/public/audio'
    for part in (overture, snow, change, avenue, change_2, finale, bows, out):
        part()
    clapping()
    x = dry + hall(wet) * 0.9
    # Evened out a little, as a band in a hall is, then held under the ceiling.
    level = np.sqrt(np.convolve((x ** 2).mean(0), np.ones(RATE // 2) / (RATE // 2), 'same')) + 0.05
    x = x * (level / np.median(level)) ** -0.30
    x = np.tanh(x / np.percentile(np.abs(x), 99.7) * 0.9) * 0.88
    with tempfile.TemporaryDirectory() as tmp:
        raw = Path(tmp) / 'x.wav'
        with wave.open(str(raw), 'wb') as f:
            f.setnchannels(2); f.setsampwidth(2); f.setframerate(RATE)
            f.writeframes((x.T * 32767).astype('<i2').tobytes())
        path = to / 'show_music.m4a'
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(raw), '-map_metadata', '-1', '-c:a', 'aac', '-b:a', '72k', '-movflags', '+faststart', str(path)], check=True)
    print(f'{path.name}: {x.shape[1] / RATE:.1f} s, {path.stat().st_size / 1024:.0f} KB')


if __name__ == '__main__':
    main()
