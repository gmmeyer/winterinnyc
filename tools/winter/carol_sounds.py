#!/usr/bin/env python3
"""The carols the winter game plays: real recordings by the Singing Sergeants of the United States Air Force Band, works of the
U.S. government and in the public domain, cut to a verse each (CREDITS.md says what and whence).

    python3 tools/winter/carol_sounds.py ORIGINALS [OUTDIR]     (ORIGINALS: a folder with the four files below, each as it
                                                                 was downloaded; OUTDIR: web/public/audio; needs ffmpeg)
Nothing is added to the singing but level, short fades and, in choir_room, a little more of the square around it.
"""
import hashlib, subprocess, sys, tempfile, wave
from pathlib import Path
import numpy as np

RATE = 44100
# The file's name here, and its SHA-256.
ORIGINALS = {
    'wassail.mp3': '44713a68e283be4630b5470fde633f24c10713d095fe412280d309bfac955852',
    'deck.mp3': 'bfac337a85ba78268bd1a6f74035dc25c61a11fe70c3dac2cc96e6b0724a4680',
    'silent.mp3': '0ee704a92f2c179923f7e68d29effe82c5f13a0ece4e5c42309d60b55e946c7b',
    'season.mp3': '66d984e73bcf899e2410c733fa7ddbead791ad324b9ea40dde487bbb56af3470',
}
# name: (original, from, to (s), fade in, fade out, kbit/s). The street's singers are one place each, so mono.
STREET = {
    'choir_deck': ('deck.mp3', 0.0, 21.2, 0.02, 0.8, 48),
    'choir_rejoice': ('wassail.mp3', 25.86, 55.45, 0.03, 0.35, 48),
    'choir_torch': ('wassail.mp3', 55.45, 90.24, 0.03, 0.15, 48),
    'choir_midwinter': ('wassail.mp3', 90.20, 117.95, 0.02, 0.3, 48),
    'choir_sheep': ('wassail.mp3', 149.42, 176.45, 0.02, 0.3, 48),
    'choir_bells': ('wassail.mp3', 199.70, 222.55, 0.03, 0.15, 48),
    'lighting_song': ('season.mp3', 170.60, 248.4, 0.02, 1.5, 44),
}
rng = np.random.default_rng(1818)


def read(path):
    raw = subprocess.run(['ffmpeg', '-v', 'quiet', '-i', str(path), '-vn', '-ac', '2', '-ar', str(RATE), '-f', 'f32le', '-'], stdout=subprocess.PIPE, stdin=subprocess.DEVNULL, check=True).stdout
    return np.frombuffer(raw, '<f4').reshape(-1, 2).astype(np.float64)


def cut(x, a, b, fade_in, fade_out):
    y = x[int(a * RATE):int(b * RATE)].copy()
    t = np.arange(len(y)) / RATE
    y *= (np.minimum(1, t / fade_in) * np.minimum(1, (len(y) / RATE - t) / fade_out))[:, None]
    return y


def loud(x):
    """How loud it is while it's sounding (rms of the louder half of its half-seconds)."""
    n = RATE // 2
    e = np.sort([(x[k:k + n] ** 2).mean() for k in range(0, len(x) - n, n)])
    return np.sqrt(e[len(e) // 2:].mean())


def level(x, to=0.13):
    y = x * to / loud(x)
    # Peaks are rounded off above .7.
    return np.where(np.abs(y) > 0.7, np.sign(y) * (0.7 + 0.28 * np.tanh((np.abs(y) - 0.7) / 0.28)), y)


def write(to, name, x, rate):
    x = x if x.ndim == 2 else x[:, None]
    with tempfile.TemporaryDirectory() as tmp:
        raw = Path(tmp) / 'x.wav'
        with wave.open(str(raw), 'wb') as f:
            f.setnchannels(x.shape[1]); f.setsampwidth(2); f.setframerate(RATE)
            f.writeframes((np.clip(x, -1, 1) * 32767).astype('<i2').tobytes())
        out = to / f'{name}.m4a'
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(raw), '-map_metadata', '-1', '-ar', '32000', '-c:a', 'aac', '-b:a', f'{rate}k', '-movflags', '+faststart', str(out)], check=True)
    print(f'{out.name}: {len(x) / RATE:.1f} s, {out.stat().st_size / 1024:.0f} KB, peak {np.abs(x).max():.2f}, rms {20 * np.log10(np.sqrt((x ** 2).mean())):.0f} dB')


def main():
    of = Path(sys.argv[1])
    to = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(__file__).resolve().parents[2] / 'web/public/audio'
    whole = {}
    for name, sha in ORIGINALS.items():
        assert hashlib.sha256((of / name).read_bytes()).hexdigest() == sha, f'{name} is not the file this was made from'
        whole[name] = read(of / name)
    for name, (source, a, b, i, o, rate) in STREET.items(): write(to, name, level(cut(whole[source], a, b, i, o).mean(1)), rate)
    # "Silent Night" for the arch, in two that are played together: the middle of the choir, which is what a few voices sound
    # like, and all that's to either side with the square's own echo, which comes up as more of them stand there.
    x = cut(whole['silent.mp3'], 1.6, 81.6, 0.3, 0.6)
    x = level(x, 0.15)
    mid, side = x.mean(1), (x[:, 0] - x[:, 1]) / 2
    n = len(mid) + RATE * 2
    t = np.arange(int(1.9 * RATE)) / RATE
    f = np.fft.rfftfreq(n, 1 / RATE)
    dry = np.fft.rfft(mid, n) * np.exp(-(130 / np.maximum(f, 1)) ** 4) * np.exp(-(f / 4200) ** 2)
    room = []
    for _ in range(2):
        tail = rng.normal(size=len(t)) * np.exp(-t * 3.4) * np.minimum(1, t / 0.018)
        room.append(np.fft.irfft(dry * np.fft.rfft(tail / np.sqrt((tail ** 2).sum()), n), n)[:len(mid)])
    write(to, 'choir_few', mid, 40)
    write(to, 'choir_room', np.stack([side + 0.42 * room[0], -side + 0.42 * room[1]], 1), 64)


if __name__ == '__main__':
    main()
