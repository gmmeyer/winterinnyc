#!/usr/bin/env python3
"""Synthesizes the winter sounds into assets/audio/ as mono 44.1 kHz Ogg
Vorbis files (the bank entries and how loud each plays are in
scripts/audio/sound_bank.gd).

Run with numpy and scipy available and ffmpeg installed:

    uv run --with numpy --with scipy python tools/winter/make_sounds.py
    uv run --with numpy --with scipy python tools/winter/make_sounds.py --only bike_bell_1 step_snow_1
    uv run --with numpy --with scipy python tools/winter/make_sounds.py --spectrograms .tools/audio_spectrograms

Everything is made from seeded noise, grains and tones; nothing is recorded.
Looping beds are built circularly (shaped in the frequency domain over the
exact loop length, grains wrapped around the end, gusts made of whole cycles)
so their last sample flows into their first with no seam. After writing, each
file is decoded again and checked numerically (duration, peak, RMS, spectral
centroid and, for loops, the discontinuity at the loop point).
"""

import argparse
import os
import subprocess
import sys
from pathlib import Path

import numpy as np

try:
    import soundfile as sf
except ImportError:
    # Homebrew's ffmpeg on this machine has no libvorbis encoder (its built-in
    # Vorbis encoder only takes stereo), so libsndfile via soundfile writes
    # the mono Ogg Vorbis files. Re-run under uv with it added to the env.
    if os.environ.get("WINTER_SOUNDS_REEXEC") == "1":
        raise
    os.environ["WINTER_SOUNDS_REEXEC"] = "1"
    os.execvp("uv", ["uv", "run", "--with", "numpy", "--with", "scipy", "--with", "soundfile",
                     "python", __file__, *sys.argv[1:]])

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "audio"
RATE = 44100
DEFAULT_FFMPEG = "/opt/homebrew/bin/ffmpeg"


# ---------------------------------------------------------------- helpers

def db(value: float) -> float:
    return 10.0 ** (value / 20.0)


def highpass(f, cutoff: float, order: int = 2):
    return 1.0 / np.sqrt(1.0 + (cutoff / np.maximum(f, 1e-3)) ** (2 * order))


def lowpass(f, cutoff: float, order: int = 2):
    return 1.0 / np.sqrt(1.0 + (f / cutoff) ** (2 * order))


def band(f, center, octaves):
    return np.exp(-0.5 * (np.log2(np.maximum(f, 1.0) / center) / octaves) ** 2)


def shape_finite(x: np.ndarray, gain) -> np.ndarray:
    """Zero-phase filter of a finite sound, keeping its length."""
    n = len(x)
    spectrum = np.fft.rfft(x)
    spectrum *= gain(np.fft.rfftfreq(n, 1.0 / RATE))
    return np.fft.irfft(spectrum, n)


def periodic_noise(rng: np.random.Generator, n: int, gain) -> np.ndarray:
    """Noise of exactly n samples, shaped in the frequency domain: periodic,
    so it loops seamlessly."""
    spectrum = np.fft.rfft(rng.normal(0.0, 1.0, n))
    spectrum *= gain(np.fft.rfftfreq(n, 1.0 / RATE))
    out = np.fft.irfft(spectrum, n)
    return out / (np.sqrt(np.mean(out ** 2)) + 1e-12)


def normalize(x: np.ndarray, rms_db: float = -16.0, peak_db: float = -1.0) -> np.ndarray:
    """To an RMS over the loud part, without peaks above peak_db. Leaves a dB
    of headroom below peak_db for Vorbis overshoot on sharp transients."""
    peak = np.max(np.abs(x)) + 1e-12
    loud = x[np.abs(x) > peak * db(-40.0)]
    rms = np.sqrt(np.mean(loud ** 2)) + 1e-12
    return x * min(db(rms_db) / rms, db(peak_db - 1.2) / peak)


def fades(x: np.ndarray, fade_in: float = 0.002, fade_out: float = 0.02) -> np.ndarray:
    x = x.copy()
    n_in = min(len(x), int(fade_in * RATE))
    n_out = min(len(x), int(fade_out * RATE))
    if n_in:
        x[:n_in] *= np.linspace(0.0, 1.0, n_in) ** 2
    if n_out:
        x[-n_out:] *= np.linspace(1.0, 0.0, n_out) ** 2
    return x


def wrap_add(out: np.ndarray, start: int, grain: np.ndarray, gain: float = 1.0) -> None:
    """Adds a grain into a loop, wrapping past the end back to the start."""
    n = len(out)
    np.add.at(out, (start + np.arange(len(grain))) % n, grain * gain)


def add_at(out: np.ndarray, start: int, piece: np.ndarray, gain: float = 1.0) -> None:
    if start >= len(out) or start + len(piece) <= 0:
        return
    a = max(start, 0)
    b = min(start + len(piece), len(out))
    out[a:b] += piece[a - start:b - start] * gain


def grain(rng: np.random.Generator, seconds: float, center: float, octaves: float,
          decay: float = 0.35) -> np.ndarray:
    """A tiny burst of filtered noise, for snow grains and grit."""
    n = max(int(seconds * RATE), 8)
    t = np.arange(n) / RATE
    burst = rng.normal(0.0, 1.0, n) * np.exp(-t / (seconds * decay))
    burst *= np.clip(t / 0.0004, 0.0, 1.0)
    burst = shape_finite(burst, lambda f: band(f, center, octaves) * highpass(f, 90.0))
    return burst / (np.max(np.abs(burst)) + 1e-12)


def thump(seconds: float, start_hz: float, end_hz: float, decay: float) -> np.ndarray:
    n = int(seconds * RATE)
    t = np.arange(n) / RATE
    freq = end_hz + (start_hz - end_hz) * np.exp(-t / (decay * 0.6))
    phase = 2.0 * np.pi * np.cumsum(freq) / RATE
    tone = (np.sin(phase) + 0.3 * np.sin(2.0 * phase) + 0.1 * np.sin(3.0 * phase))
    return tone * np.exp(-t / decay) * np.clip(t / 0.002, 0.0, 1.0)


# ---------------------------------------------------------------- footsteps

def step_snow(seed: int, seconds: float) -> np.ndarray:
    """A boot pressing into packed snow: many tiny grains of crunch, a low
    thump and a squeaky 1-4 kHz layer, all over in a couple of hundred ms."""
    rng = np.random.default_rng(seed)
    n = int(seconds * RATE)
    t = np.arange(n) / RATE
    # The grains are dense in the first third and thin out as the step ends.
    grains = np.zeros(n)
    count = int(rng.integers(130, 200))
    for at in rng.beta(1.5, 3.0, count) * seconds * 0.85:
        length = rng.uniform(0.0012, 0.0065)
        center = rng.uniform(1000.0, 4100.0) if rng.random() < 0.72 else rng.uniform(320.0, 950.0)
        g = grain(rng, length, center, rng.uniform(0.3, 0.65))
        # Brighter grains are quieter; the crunch has weight as well as top.
        level = rng.uniform(0.25, 1.0) * (0.7 if center > 1000.0 else 1.0)
        add_at(grains, int(at * RATE), g, level)
    # A slightly longer body of crunch under the grains.
    body_env = np.clip(t / 0.008, 0.0, 1.0) * np.exp(-np.clip(t - 0.008, 0.0, None) / (seconds * 0.22))
    body = shape_finite(rng.normal(0.0, 1.0, n), lambda f: band(f, 1500.0, 0.9) * highpass(f, 350.0)
                        * lowpass(f, 5200.0)) * body_env
    # The squeak: a short chirp falling through 1-4 kHz, lightly modulated.
    sq_start, sq_end = rng.uniform(2300.0, 3400.0), rng.uniform(1300.0, 1800.0)
    sq_freq = sq_start + (sq_end - sq_start) * np.clip(t / 0.09, 0.0, 1.0)
    sq_env = np.clip(t / 0.006, 0.0, 1.0) * np.exp(-np.clip(t - 0.006, 0.0, None) / (rng.uniform(0.018, 0.03)))
    squeak = np.sin(2.0 * np.pi * np.cumsum(sq_freq) / RATE) * sq_env
    squeak += 0.35 * np.sin(2.0 * np.pi * np.cumsum(sq_freq * 1.53) / RATE) * sq_env
    low = thump(seconds, rng.uniform(88.0, 108.0), rng.uniform(46.0, 58.0), rng.uniform(0.032, 0.045))
    low = np.pad(low, (0, max(n - len(low), 0)))[:n]
    out = (0.95 * normalize(grains, -12.0, 0.0) + 0.55 * normalize(body, -14.0, 0.0)
           + 0.22 * normalize(squeak, -18.0, 0.0) + 0.6 * normalize(low, -12.0, 0.0))
    out = shape_finite(out, lambda f: highpass(f, 70.0) * lowpass(f, 7500.0))
    return fades(normalize(out, -16.0, -1.0), 0.0015, 0.018)


def step_slush(seed: int, seconds: float) -> np.ndarray:
    """A wet boot in road slush: a softer slosh of water and grit, a low
    squelch and a few droplets, with less squeak than packed snow."""
    rng = np.random.default_rng(seed)
    n = int(seconds * RATE)
    t = np.arange(n) / RATE
    env = np.clip(t / 0.012, 0.0, 1.0) * np.exp(-np.clip(t - 0.012, 0.0, None) / (seconds * 0.24))
    wet = shape_finite(rng.normal(0.0, 1.0, n),
                       lambda f: band(f, 680.0, 1.05) * lowpass(f, 3600.0) * highpass(f, 140.0)) * env
    # A short squelch sweeping down as the water squeezes out.
    freq = rng.uniform(950.0, 1250.0) * np.exp(-t / 0.055) + 300.0
    squelch = np.sin(2.0 * np.pi * np.cumsum(freq) / RATE) * np.exp(-t / 0.05) * np.clip(t / 0.004, 0.0, 1.0)
    squelch += 0.3 * shape_finite(rng.normal(0.0, 1.0, n), lambda f: band(f, 600.0, 0.7)) * env
    droplets = np.zeros(n)
    for at in rng.uniform(0.02, seconds * 0.65, int(rng.integers(28, 48))):
        g = grain(rng, rng.uniform(0.0012, 0.004), rng.uniform(1700.0, 4200.0), rng.uniform(0.25, 0.5))
        add_at(droplets, int(at * RATE), g, rng.uniform(0.2, 0.7))
    low = thump(seconds, rng.uniform(72.0, 88.0), rng.uniform(40.0, 50.0), rng.uniform(0.03, 0.042))
    low = np.pad(low, (0, max(n - len(low), 0)))[:n]
    out = (0.95 * normalize(wet, -12.0, 0.0) + 0.32 * normalize(squelch, -16.0, 0.0)
           + 0.32 * normalize(droplets, -17.0, 0.0) + 0.5 * normalize(low, -13.0, 0.0))
    out = shape_finite(out, lambda f: highpass(f, 55.0) * lowpass(f, 6000.0))
    return fades(normalize(out, -16.0, -1.0), 0.002, 0.02)


# ---------------------------------------------------------------- bicycle

def bike_freewheel() -> np.ndarray:
    """One second of freewheel ratchet: 15 crisp pawl ticks, wrapping cleanly."""
    rng = np.random.default_rng(101)
    n = RATE
    out = np.zeros(n)
    ticks = 15
    period = n // ticks  # 2940 samples
    tick_len = int(0.014 * RATE)
    t = np.arange(tick_len) / RATE
    for k in range(ticks):
        amp = (0.88 if k % 2 == 0 else 0.72) * rng.uniform(0.92, 1.08)
        metal = (0.55 * np.sin(2 * np.pi * rng.uniform(1750.0, 1950.0) * t)
                 + 0.3 * np.sin(2 * np.pi * rng.uniform(2950.0, 3300.0) * t)
                 + 0.15 * np.sin(2 * np.pi * rng.uniform(4400.0, 5100.0) * t))
        metal *= np.exp(-t / rng.uniform(0.0015, 0.0024))
        click = rng.normal(0.0, 1.0, tick_len) * np.exp(-t / 0.0009)
        click = shape_finite(click, lambda f: band(f, 3200.0, 0.9) * highpass(f, 900.0))
        body = np.sin(2 * np.pi * 430.0 * t) * np.exp(-t / 0.0035)
        tick = 0.7 * normalize(metal, -14.0, 0.0) + 0.8 * normalize(click, -14.0, 0.0) + 0.35 * normalize(body, -16.0, 0.0)
        wrap_add(out, int(k * period + rng.integers(-35, 36)), fades(tick, 0.0004, 0.004), amp)
    # A faint metallic housing resonance glues the ticks together.
    ring = periodic_noise(rng, n, lambda f: band(f, 2400.0, 0.5) * highpass(f, 1000.0) * lowpass(f, 6000.0))
    phases = np.arange(n) % period
    envelope = np.exp(-phases / (0.012 * RATE))
    out += 0.035 * normalize(ring * envelope, -20.0, 0.0)
    out = shape_finite(out, lambda f: highpass(f, 250.0) * lowpass(f, 9500.0))
    # Tame the single-tick peaks so the ticks sit at a useful level under the
    # engine and speed pitch instead of being mostly crest.
    out = np.tanh(out / (np.max(np.abs(out)) + 1e-12) * 2.4)
    return normalize(out, -19.0, -1.5)


def bike_chain() -> np.ndarray:
    """Two seconds of drivetrain while pedalling: soft link ticks over a low
    whirr, seamless (40 links at 20 per second)."""
    rng = np.random.default_rng(102)
    n = 2 * RATE
    out = np.zeros(n)
    links = 40
    period = n // links  # 2205 samples
    length = int(0.02 * RATE)
    t = np.arange(length) / RATE
    for k in range(links):
        amp = rng.uniform(0.65, 1.0) * (0.9 if k % 5 else 1.08)
        tick = (0.6 * np.sin(2 * np.pi * rng.uniform(620.0, 780.0) * t) * np.exp(-t / 0.0035)
                + 0.35 * np.sin(2 * np.pi * rng.uniform(1500.0, 1900.0) * t) * np.exp(-t / 0.0022)
                + 0.25 * rng.normal(0, 1, length) * np.exp(-t / 0.0014))
        tick = shape_finite(tick, lambda f: band(f, 900.0, 1.1) * highpass(f, 180.0) * lowpass(f, 3800.0))
        wrap_add(out, int(k * period + rng.integers(-18, 19)), fades(tick, 0.0004, 0.006), amp * 0.5)
    # Low drivetrain whirr pulsing once per link (whole cycles over 2 s).
    tt = np.arange(n) / RATE
    whirr = periodic_noise(rng, n, lambda f: band(f, 260.0, 0.95) * highpass(f, 90.0) * lowpass(f, 1200.0))
    whirr += 0.3 * periodic_noise(rng, n, lambda f: band(f, 1150.0, 0.8) * highpass(f, 500.0) * lowpass(f, 2800.0))
    pulse = 0.72 + 0.28 * np.sin(2 * np.pi * 20.0 * tt)
    out = normalize(out, -18.0, 0.0) + 0.55 * normalize(whirr * pulse, -18.0, 0.0)
    out = shape_finite(out, lambda f: highpass(f, 80.0) * lowpass(f, 4200.0))
    return normalize(out, -20.0, -3.0)


def bike_tire_snow() -> np.ndarray:
    """Three seconds of tyres rolling on packed snow: a soft low hiss, a
    grainy crunch and a slow swell of grip, all periodic."""
    rng = np.random.default_rng(103)
    n = 3 * RATE
    t = np.arange(n) / RATE
    bed = periodic_noise(rng, n, lambda f: (band(f, 520.0, 1.25) + 0.75 * band(f, 1700.0, 1.1))
                         * highpass(f, 170.0) * lowpass(f, 4600.0))
    slow = (1.0 + 0.16 * np.sin(2 * np.pi * 2.0 * t / 3.0) + 0.08 * np.sin(2 * np.pi * 5.0 * t / 3.0 + 0.7))
    grains = np.zeros(n)
    for _ in range(900):
        at = rng.uniform(0.0, 3.0)
        g = grain(rng, rng.uniform(0.0015, 0.006), rng.uniform(1100.0, 4300.0), rng.uniform(0.3, 0.6))
        wrap_add(grains, int(at * RATE), g, rng.uniform(0.3, 1.0))
    crunch = 0.75 + 0.25 * np.sin(2 * np.pi * 11.0 * t / 3.0 + 1.1)
    out = normalize(bed * slow, -16.0, 0.0) + 0.55 * normalize(grains * crunch, -17.0, 0.0)
    out = shape_finite(out, lambda f: highpass(f, 150.0) * lowpass(f, 5200.0))
    return normalize(out, -20.0, -3.0)


def bike_brake() -> np.ndarray:
    """A short brake squeal: a wavering high resonance with a scrape under it."""
    rng = np.random.default_rng(104)
    seconds = 0.5
    n = int(seconds * RATE)
    t = np.arange(n) / RATE
    env = np.clip(t / 0.035, 0.0, 1.0) * np.exp(-np.clip(t - 0.035, 0.0, None) / 0.16) * np.clip((seconds - t) / 0.08, 0.0, 1.0)
    base = 2280.0 + 110.0 * np.sin(2 * np.pi * 6.5 * t) + 60.0 * np.sin(2 * np.pi * 17.0 * t + 0.5)
    phase = 2 * np.pi * np.cumsum(base) / RATE
    squeal = np.sin(phase) + 0.4 * np.sin(2.01 * phase) + 0.18 * np.sin(3.02 * phase + 0.4)
    noise = shape_finite(rng.normal(0, 1, n), lambda f: band(f, 2900.0, 0.35) * highpass(f, 1200.0))
    scrape = shape_finite(rng.normal(0, 1, n), lambda f: band(f, 520.0, 0.9) * highpass(f, 180.0) * lowpass(f, 2500.0))
    out = normalize(squeal * env, -14.0, 0.0) + 0.45 * normalize(noise * env, -16.0, 0.0) + 0.25 * normalize(scrape * env, -17.0, 0.0)
    out = shape_finite(out, lambda f: highpass(f, 150.0) * lowpass(f, 8000.0))
    return fades(normalize(out, -16.0, -3.0), 0.002, 0.04)


def bike_bell(seed: int, f0: float, second_gap: float) -> np.ndarray:
    """A classic ding-ding: two strikes of an inharmonic metal bell with long
    partial decays."""
    rng = np.random.default_rng(seed)
    seconds = 1.55
    n = int(seconds * RATE)
    out = np.zeros(n)
    ratios = (1.0, 2.31, 3.86, 5.48, 7.36, 9.4)
    amps = (1.0, 0.55, 0.34, 0.2, 0.12, 0.07)
    decays = (0.62, 0.46, 0.32, 0.22, 0.16, 0.11)
    for strike, (start, strength) in enumerate(((0.0, 1.0), (second_gap, 0.88))):
        length = int((seconds - start) * RATE)
        t = np.arange(length) / RATE
        bell = np.zeros(length)
        for i, (ratio, amp, decay) in enumerate(zip(ratios, amps, decays)):
            # Slight detune gives each partial a slow shimmer.
            freq = f0 * ratio * (1.0 + (0.0016 if strike else 0.0) * (1 if i % 2 else -1))
            bell += amp * np.sin(2 * np.pi * freq * t + rng.uniform(0.0, 0.4)) * np.exp(-t / decay)
        # The mallet hit: a tiny bright click at the start.
        click = rng.normal(0.0, 1.0, min(length, int(0.004 * RATE))) * np.exp(-np.arange(min(length, int(0.004 * RATE))) / (0.0008 * RATE))
        click = shape_finite(click, lambda f: band(f, 3800.0, 0.8) * highpass(f, 1200.0))
        bell[:len(click)] += 0.5 * normalize(click, -12.0, 0.0)
        add_at(out, int(start * RATE), normalize(bell, -14.0, 0.0), strength)
    out = shape_finite(out, lambda f: highpass(f, 300.0) * lowpass(f, 12000.0))
    return fades(normalize(out, -16.0, -1.0), 0.001, 0.3)


def bike_kickstand() -> np.ndarray:
    """A kickstand snapping up: metal clack, low knock and a little spring rattle."""
    rng = np.random.default_rng(107)
    seconds = 0.45
    n = int(seconds * RATE)
    out = np.zeros(n)
    t = np.arange(int(0.16 * RATE)) / RATE
    clack = (0.6 * np.sin(2 * np.pi * 390.0 * t) * np.exp(-t / 0.035)
             + 0.45 * np.sin(2 * np.pi * 820.0 * t) * np.exp(-t / 0.025)
             + 0.35 * np.sin(2 * np.pi * 1720.0 * t) * np.exp(-t / 0.016))
    click = rng.normal(0.0, 1.0, len(t)) * np.exp(-t / 0.0016)
    click = shape_finite(click, lambda f: band(f, 1600.0, 1.0) * highpass(f, 350.0))
    add_at(out, 0, normalize(clack + 0.8 * normalize(click, -14.0, 0.0), -14.0, 0.0))
    add_at(out, 0, 0.75 * normalize(thump(0.2, 115.0, 62.0, 0.04), -14.0, 0.0))
    for _ in range(7):
        at = int(rng.uniform(0.035, 0.17) * RATE)
        length = int(0.018 * RATE)
        t2 = np.arange(length) / RATE
        ping = np.sin(2 * np.pi * rng.uniform(2300.0, 3900.0) * t2) * np.exp(-t2 / rng.uniform(0.003, 0.006))
        add_at(out, at, ping, rng.uniform(0.12, 0.3))
    out = shape_finite(out, lambda f: highpass(f, 90.0) * lowpass(f, 7000.0))
    return fades(normalize(out, -17.0, -1.0), 0.001, 0.08)


def bike_dock() -> np.ndarray:
    """A bike-share dock: a heavy clunk as the bike locks in, then beep-beep."""
    rng = np.random.default_rng(108)
    seconds = 1.0
    n = int(seconds * RATE)
    out = np.zeros(n)
    t = np.arange(int(0.25 * RATE)) / RATE
    clank = (0.55 * np.sin(2 * np.pi * 245.0 * t) * np.exp(-t / 0.05)
             + 0.4 * np.sin(2 * np.pi * 610.0 * t) * np.exp(-t / 0.032)
             + 0.25 * np.sin(2 * np.pi * 1380.0 * t) * np.exp(-t / 0.02))
    bang = rng.normal(0.0, 1.0, len(t)) * np.exp(-t / 0.012)
    bang = shape_finite(bang, lambda f: band(f, 900.0, 1.1) * highpass(f, 180.0))
    add_at(out, 0, normalize(clank + 0.5 * normalize(bang, -14.0, 0.0), -13.0, 0.0))
    add_at(out, 0, 0.85 * normalize(thump(0.28, 105.0, 48.0, 0.055), -13.0, 0.0))
    for start in (0.36, 0.54):
        length = int(0.11 * RATE)
        tb = np.arange(length) / RATE
        tone = (np.sin(2 * np.pi * 2093.0 * tb) + 0.18 * np.sin(2 * np.pi * 4186.0 * tb)
                + 0.06 * np.sin(2 * np.pi * 6279.0 * tb))
        env = np.clip(tb / 0.005, 0.0, 1.0) * np.clip((0.11 - tb) / 0.012, 0.0, 1.0)
        add_at(out, int(start * RATE), normalize(tone * env, -14.0, 0.0), 0.85)
    out = shape_finite(out, lambda f: highpass(f, 60.0) * lowpass(f, 9500.0))
    return fades(normalize(out, -16.0, -1.0), 0.001, 0.08)


# ---------------------------------------------------------------- ambience and loops

def amb_winter_wind() -> np.ndarray:
    """Twelve seconds of low gusty winter wind, seamless (gusts cycle whole
    numbers of times over the loop)."""
    rng = np.random.default_rng(201)
    seconds = 12.0
    n = int(seconds * RATE)
    t = np.arange(n) / RATE
    low = periodic_noise(rng, n, lambda f: band(f, 135.0, 1.25) * highpass(f, 42.0) * lowpass(f, 520.0))
    mid = periodic_noise(rng, n, lambda f: band(f, 390.0, 0.95) * highpass(f, 130.0) * lowpass(f, 1300.0))
    thin = periodic_noise(rng, n, lambda f: band(f, 760.0, 0.38) * highpass(f, 420.0) * lowpass(f, 1900.0))
    gust = (0.62 + 0.24 * np.sin(2 * np.pi * 1.0 * t / seconds + 0.0)
            + 0.11 * np.sin(2 * np.pi * 2.0 * t / seconds + 1.3)
            + 0.05 * np.sin(2 * np.pi * 4.0 * t / seconds + 2.4))
    gust2 = 0.65 + 0.22 * np.sin(2 * np.pi * 1.0 * t / seconds + 2.0)
    thin_gust = 0.35 + 0.65 * np.sin(2 * np.pi * 1.0 * t / seconds + 0.8) ** 2
    out = (normalize(low * gust, -14.0, 0.0) + 0.5 * normalize(mid * gust2, -15.0, 0.0)
           + 0.12 * normalize(thin * thin_gust, -18.0, 0.0))
    out = shape_finite(out, lambda f: highpass(f, 38.0) * lowpass(f, 2200.0))
    return normalize(out, -20.0, -3.0)


def amb_snow_hush() -> np.ndarray:
    """Twelve seconds of snow falling: a very soft high fizz, like a distant
    whisper of static, seamless."""
    rng = np.random.default_rng(202)
    seconds = 12.0
    n = int(seconds * RATE)
    t = np.arange(n) / RATE
    fizz = periodic_noise(rng, n, lambda f: (band(f, 5200.0, 0.85) + 0.45 * band(f, 8200.0, 0.7))
                         * highpass(f, 2600.0) * lowpass(f, 12000.0))
    air = periodic_noise(rng, n, lambda f: band(f, 1800.0, 1.0) * highpass(f, 900.0) * lowpass(f, 4000.0))
    breath = (1.0 + 0.08 * np.sin(2 * np.pi * 2.0 * t / seconds + 0.4)
              + 0.04 * np.sin(2 * np.pi * 5.0 * t / seconds + 1.7))
    sparkle = np.zeros(n)
    for _ in range(110):
        at = rng.uniform(0.0, seconds)
        g = grain(rng, rng.uniform(0.001, 0.003), rng.uniform(4500.0, 9000.0), 0.55)
        wrap_add(sparkle, int(at * RATE), g, rng.uniform(0.1, 0.45))
    out = normalize(fizz * breath, -16.0, 0.0) + 0.25 * normalize(air * breath, -18.0, 0.0) + 0.12 * normalize(sparkle, -20.0, 0.0)
    out = shape_finite(out, lambda f: highpass(f, 800.0) * lowpass(f, 12000.0))
    return normalize(out, -24.0, -4.0)


def snow_plow() -> np.ndarray:
    """Four seconds of a snowplough scraping by: diesel rumble, a broad
    scrape of the steel blade on asphalt and its metallic chatter."""
    rng = np.random.default_rng(203)
    seconds = 4.0
    n = int(seconds * RATE)
    t = np.arange(n) / RATE
    # Engine note: whole cycles over 4 s, with a slower surge.
    engine = (np.sin(2 * np.pi * 48.0 * t) + 0.55 * np.sin(2 * np.pi * 96.0 * t + 0.3)
              + 0.22 * np.sin(2 * np.pi * 144.0 * t + 1.1) + 0.12 * np.sin(2 * np.pi * 192.0 * t + 2.0))
    engine *= 0.7 + 0.3 * np.sin(2 * np.pi * 2.0 * t / seconds + 0.5)
    rumble = periodic_noise(rng, n, lambda f: band(f, 75.0, 1.0) * highpass(f, 35.0) * lowpass(f, 260.0))
    scrape = periodic_noise(rng, n, lambda f: (band(f, 1300.0, 1.15) + 0.55 * band(f, 3000.0, 0.7))
                            * highpass(f, 350.0) * lowpass(f, 6500.0))
    # The blade chatters over the road surface: periodic swells and grit.
    chatter = (0.62 + 0.18 * np.sin(2 * np.pi * 8.0 * t / seconds)
               + 0.12 * np.sin(2 * np.pi * 23.0 * t / seconds + 0.6))
    grit = np.zeros(n)
    for _ in range(420):
        at = rng.uniform(0.0, seconds)
        g = grain(rng, rng.uniform(0.0012, 0.0045), rng.uniform(900.0, 4500.0), rng.uniform(0.3, 0.55))
        wrap_add(grit, int(at * RATE), g, rng.uniform(0.2, 0.8))
    ring = periodic_noise(rng, n, lambda f: band(f, 2350.0, 0.35) * highpass(f, 1500.0) * lowpass(f, 5200.0))
    ring *= 0.5 + 0.5 * np.sin(2 * np.pi * 4.0 * t / seconds + 1.0) ** 2
    out = (normalize(engine, -14.0, 0.0) + 0.6 * normalize(rumble, -15.0, 0.0)
           + 0.65 * normalize(scrape * chatter, -14.0, 0.0) + 0.25 * normalize(grit, -18.0, 0.0)
           + 0.1 * normalize(ring, -20.0, 0.0))
    out = shape_finite(out, lambda f: highpass(f, 35.0) * lowpass(f, 7000.0))
    return normalize(out, -18.0, -3.0)


def rink_skates() -> np.ndarray:
    """Six seconds of skates carving round a rink: repeated swishes of blade
    on ice, a little hiss and a low glide, wrapping seamlessly."""
    rng = np.random.default_rng(204)
    seconds = 6.0
    n = int(seconds * RATE)
    t = np.arange(n) / RATE
    # Eight strokes around the loop, each a swish with its own length/pitch.
    strokes = np.zeros(n)
    strokes_count = 8
    for k in range(strokes_count):
        start = (k + rng.uniform(-0.12, 0.12)) * seconds / strokes_count
        length = rng.uniform(0.5, 0.72)
        m = int(length * RATE)
        ts = np.arange(m) / RATE
        env = np.sin(np.pi * np.clip(ts / length, 0.0, 1.0)) ** 1.6
        sweep = rng.uniform(2300.0, 3100.0)
        swish = rng.normal(0.0, 1.0, m)
        # Filter each swish in two halves around its centre frequency.
        spec = np.fft.rfft(swish)
        freqs = np.fft.rfftfreq(m, 1.0 / RATE)
        lo = band(freqs, sweep * 0.82, 0.55) + 0.35 * band(freqs, sweep * 1.7, 0.7)
        hi = band(freqs, sweep * 1.0, 0.55) + 0.35 * band(freqs, sweep * 2.0, 0.7)
        first = np.fft.irfft(spec * lo, m)
        second = np.fft.irfft(spec * hi, m)
        mix = np.cos(0.5 * np.pi * ts / length) ** 2 * first + np.sin(0.5 * np.pi * ts / length) ** 2 * second
        mix = (mix - np.mean(mix)) * env
        mix = shape_finite(mix, lambda f: highpass(f, 900.0) * lowpass(f, 7500.0))
        wrap_add(strokes, int(start * RATE), normalize(mix, -14.0, 0.0), rng.uniform(0.75, 1.0))
    hiss = periodic_noise(rng, n, lambda f: band(f, 4800.0, 0.8) * highpass(f, 2500.0) * lowpass(f, 9000.0))
    hiss *= 0.85 + 0.15 * np.sin(2 * np.pi * 3.0 * t / seconds + 0.5)
    glide = periodic_noise(rng, n, lambda f: band(f, 220.0, 0.9) * highpass(f, 70.0) * lowpass(f, 650.0))
    glide *= 0.75 + 0.25 * np.sin(2 * np.pi * 2.0 * t / seconds + 1.2)
    out = normalize(strokes, -15.0, 0.0) + 0.22 * normalize(hiss, -17.0, 0.0) + 0.18 * normalize(glide, -18.0, 0.0)
    out = shape_finite(out, lambda f: highpass(f, 70.0) * lowpass(f, 9000.0))
    return normalize(out, -20.0, -3.0)


# ---------------------------------------------------------------- building and checking

def all_sounds() -> dict:
    """name -> (samples, loop)."""
    sounds = {}
    snow_durations = (0.22, 0.19, 0.26, 0.24, 0.20, 0.27)
    for i, seconds in enumerate(snow_durations):
        sounds[f"step_snow_{i + 1}"] = (step_snow(11 + i * 7, seconds), False)
    slush_durations = (0.22, 0.19, 0.25, 0.21)
    for i, seconds in enumerate(slush_durations):
        sounds[f"step_slush_{i + 1}"] = (step_slush(51 + i * 5, seconds), False)
    sounds["bike_freewheel"] = (bike_freewheel(), True)
    sounds["bike_chain"] = (bike_chain(), True)
    sounds["bike_tire_snow"] = (bike_tire_snow(), True)
    sounds["bike_brake"] = (bike_brake(), False)
    sounds["bike_bell_1"] = (bike_bell(105, 2080.0, 0.18), False)
    sounds["bike_bell_2"] = (bike_bell(106, 2420.0, 0.22), False)
    sounds["bike_kickstand"] = (bike_kickstand(), False)
    sounds["bike_dock"] = (bike_dock(), False)
    sounds["amb_winter_wind"] = (amb_winter_wind(), True)
    sounds["amb_snow_hush"] = (amb_snow_hush(), True)
    sounds["snow_plow"] = (snow_plow(), True)
    sounds["rink_skates"] = (rink_skates(), True)
    return sounds


def write_ogg(name: str, x: np.ndarray) -> Path:
    out = OUT / f"{name}.ogg"
    sf.write(out, np.clip(x, -1.0, 1.0).astype(np.float32), RATE, format="OGG", subtype="VORBIS",
             compression_level=0.3)
    return out


def decode(path: Path) -> np.ndarray:
    x, _ = sf.read(path, dtype="float64")
    return x


def check(path: Path, loop: bool) -> str:
    x = decode(path)
    n = len(x)
    peak = 20.0 * np.log10(np.max(np.abs(x)) + 1e-12)
    rms = 20.0 * np.log10(np.sqrt(np.mean(x ** 2)) + 1e-12)
    spectrum = np.abs(np.fft.rfft(x))
    freqs = np.fft.rfftfreq(n, 1.0 / RATE)
    centroid = float((spectrum * freqs).sum() / (spectrum.sum() + 1e-12))
    if loop:
        seam = abs(x[0] - x[-1])
        diffs = np.abs(np.diff(x))
        p999 = np.percentile(diffs, 99.9) + 1e-12
        edge = f"seam {20 * np.log10(seam + 1e-12):6.1f} dBFS ({seam / p999:4.2f}x p99.9 step)"
    else:
        edge = f"ends {20 * np.log10(max(abs(x[0]), abs(x[-1])) + 1e-12):5.1f} dBFS"
    return (f"{path.name:22s} {n / RATE:6.3f}s  peak {peak:6.2f} dB  rms {rms:6.2f} dB  "
            f"centroid {centroid:6.0f} Hz  {edge}")


def spectrograms(paths: list[Path], folder: Path, ffmpeg: str) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    for path in paths:
        subprocess.run([ffmpeg, "-v", "error", "-y", "-i", str(path), "-lavfi",
                        "showspectrumpic=s=800x360:legend=0:scale=log:color=magma",
                        str(folder / (path.stem + ".png"))], check=True)


def main() -> None:
    parser = argparse.ArgumentParser(description="Synthesize the winter audio files.")
    parser.add_argument("--ffmpeg", default=DEFAULT_FFMPEG)
    parser.add_argument("--only", nargs="+", default=None, help="only build these names")
    parser.add_argument("--spectrograms", type=Path, default=None,
                        help="also render spectrogram PNGs into this folder")
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    sounds = all_sounds()
    selected = [name for name in sounds if args.only is None or name in args.only]
    if args.only:
        missing = [name for name in args.only if name not in sounds]
        if missing:
            sys.exit(f"unknown sounds: {', '.join(missing)}")
    written = []
    for name in selected:
        x, loop = sounds[name]
        path = write_ogg(name, x)
        written.append(path)
        print(check(path, loop))
    if args.spectrograms is not None:
        spectrograms(written, args.spectrograms, args.ffmpeg)
    print(f"{len(written)} sounds written to {OUT}")


if __name__ == "__main__":
    main()
