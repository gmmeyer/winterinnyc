"""Mirrors the built city tiles Winter Manhattan needs from the public site to
data/tiles/nyc (gitignored): every far tile (the whole skyline), every
mid-distance tile, and the detailed ones in and around Manhattan.
Re-runnable; files already there are kept."""
import concurrent.futures as cf, json, math, os, urllib.request
SITE = "https://nycheroes.party/tiles/nyc/"
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "data", "tiles", "nyc")
# Manhattan, roughly (lat, lon), clockwise from the Battery up the Hudson.
SHAPE = [(40.700, -74.019), (40.752, -74.010), (40.80, -73.975), (40.852, -73.944), (40.879, -73.929),
         (40.874, -73.907), (40.835, -73.933), (40.80, -73.926), (40.775, -73.940), (40.735, -73.970),
         (40.709, -73.974)]
MARGIN = 1300.0  # m; the game loads detail within 700 m

def get(path):
    req = urllib.request.Request(SITE + path, headers={"User-Agent": "tile-mirror"})
    for attempt in range(4):
        try:
            return urllib.request.urlopen(req, timeout=60).read()
        except Exception:
            if attempt == 3: raise

def main():
    os.makedirs(OUT, exist_ok=True)
    raw = get("manifest.json"); m = json.loads(raw)
    ring = [((lon + 73.9855) * 111320 * math.cos(math.radians(40.77)), -(lat - 40.758) * 111050) for lat, lon in SHAPE]
    def near(x, z):
        inside, best = False, 1e9
        for (ax, az), (bx, bz) in zip(ring, ring[1:] + ring[:1]):
            if (az > z) != (bz > z) and x < (bx - ax) * (z - az) / (bz - az) + ax: inside = not inside
            t = max(0, min(1, ((x - ax) * (bx - ax) + (z - az) * (bz - az)) / ((bx - ax) ** 2 + (bz - az) ** 2)))
            best = min(best, math.hypot(x - ax - t * (bx - ax), z - az - t * (bz - az)))
        return inside or best < MARGIN
    jobs = [m["canopy"]["file"]]
    for level in m["levels"]:
        s = level["tile_size"]
        os.makedirs(os.path.join(OUT, level["name"]), exist_ok=True)
        jobs += [f"{level['name']}/{t['i']}_{t['j']}.nyct" for t in level["tiles"]
                 if level["name"] != "lod0" or near((t["i"] + .5) * s, (t["j"] + .5) * s)]
    todo = [j for j in jobs if not os.path.exists(os.path.join(OUT, j))]
    print(len(jobs), "files,", len(todo), "to download", flush=True)
    def fetch(j):
        data = get(j); p = os.path.join(OUT, j)
        with open(p + ".part", "wb") as f: f.write(data)
        os.replace(p + ".part", p); return len(data)
    with cf.ThreadPoolExecutor(24) as pool: total = sum(pool.map(fetch, todo))
    with open(os.path.join(OUT, "manifest.json"), "wb") as f: f.write(raw)
    print(f"{total / 1e6:.0f} MB downloaded")
main()
