"""Copies the sounds the web game plays into web/public/audio as small AAC
(.m4a, which Safari, Chrome, Edge and Firefox all decode).

    python3 tools/winter/web_sounds.py

A loop (web/blood/audio.blood asks for it as "name.m4a#loop=SECONDS") is
written with PAD seconds of itself before and after, so the browser can loop
exactly the middle: an AAC encoder's own lead-in can't make a gap there.
The sources are all made by tools/winter/make_sounds.py and tools/audio.
"""
import json, subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC, OUT = ROOT / "assets" / "audio", ROOT / "web" / "public" / "audio"
PAD = 0.25  # web/host/sound.ts has the same
# name: (loop length in seconds, or 0 for a one-shot; kbit/s)
SOUNDS = {
    "amb_city_far": (16, 56), "amb_traffic_day": (20, 56), "amb_traffic_night": (20, 56),
    "amb_times_square": (24, 64), "amb_winter_wind": (12, 48), "amb_snow_hush": (12, 48),
    "rink_skates": (6, 56), "snow_plow": (4, 56), "bike_chain": (2, 64), "bike_freewheel": (1, 64),
    "bike_tire_snow": (3, 64), "bike_brake": (0, 64), "bike_bell_1": (0, 72), "bike_bell_2": (0, 72),
    "bike_kickstand": (0, 64), "train_rumble": (0, 56), "siren_1": (0, 48), "siren_2": (0, 48),
    **{f"horn_{k}": (0, 56) for k in range(1, 6)}, **{f"bird_{k}": (0, 56) for k in range(1, 5)},
    **{f"step_snow_{k}": (0, 80) for k in range(1, 7)}, **{f"step_slush_{k}": (0, 80) for k in range(1, 5)},
    **{f"step_concrete_{k}": (0, 80) for k in range(1, 6)},
}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    total = 0
    for name, (loop, rate) in SOUNDS.items():
        source, target = SRC / f"{name}.ogg", OUT / f"{name}.m4a"
        info = json.loads(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration:stream=channels",
                                          "-of", "json", source], capture_output=True, check=True).stdout)
        length = float(info["format"]["duration"])
        filters = []
        if loop:
            assert abs(length - loop) < 0.005, f"{name} is {length} s, not {loop}"
            filters = ["-filter_complex",
                       f"[0]asplit=3[a][b][c];[a]atrim=start={loop - PAD},asetpts=PTS-STARTPTS[head];"
                       f"[c]atrim=end={PAD},asetpts=PTS-STARTPTS[tail];[head][b][tail]concat=n=3:v=0:a=1"]
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", source, *filters, "-c:a", "aac", "-b:a", f"{rate}k",
                        "-map_metadata", "-1", "-movflags", "+faststart", target], check=True)
        total += target.stat().st_size
    print(f"{len(SOUNDS)} sounds, {total / 1024:.0f} KB")


if __name__ == "__main__":
    main()
