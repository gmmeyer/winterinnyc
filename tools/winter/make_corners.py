"""Lists the city's street corners for the web page's "where am I" line.

    uv run --with numpy python tools/winter/make_corners.py

Reads the street name blades (props of type 26) in the near tiles the web game
loads (data/web/lod0, or $WINTER_CITY/lod0) and assets/signs/street_names.txt,
and writes web/public/corners.json: {names: [...], at: [x, z, a, b, ...]},
x and z in whole meters and a, b indices into names. A post carries the names
of the two streets crossing at it; the posts of one pair of streets close
together are one corner, at their middle.
"""
import gzip, json, os, re, struct
from collections import defaultdict
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
CITY = Path(os.environ.get("WINTER_CITY", ROOT / "data" / "web"))
OUT = ROOT / "web" / "public" / "corners.json"
KIND_PROPS, STREET_SIGN, OVERHEAD = 5, 26, 2
ON_POST, SAME_CORNER = 2.0, 45.0  # meters


def signs(path):
    """(x, z, name id) of a tile's blades, in the world."""
    i, j = map(int, path.stem.split("_"))
    raw = gzip.decompress(path.read_bytes())
    size = struct.unpack_from("<I", raw)[0]
    head = json.loads(raw[4:4 + size])
    ni = head["ni"]
    at = 4 + size + head["nv"] * 24 + (ni + ni % 2) * 2
    for p in head["points"]:
        data = np.frombuffer(raw, "<f4", p["n"] * 10, at).reshape(-1, 10)
        at += p["n"] * 40 + p["ni"] * 4
        if p["k"] != KIND_PROPS:
            continue
        data = data[data[:, 8] == STREET_SIGN]
        tone = np.round(data[:, 6]).astype(int)
        data, tone = data[tone % 4 != OVERHEAD], tone[tone % 4 != OVERHEAD]
        names = (tone // 4) * 1024 + np.round(data[:, 7]).astype(int)
        for row, name in zip(data, names):
            yield i * 500 + float(row[0]), j * 500 + float(row[2]), int(name)


ORDINALS = {1: "st", 2: "nd", 3: "rd"}
WORDS = {"Av": "Ave", "Pkwy": "Pkwy", "Plz": "Plaza"}


def pretty(name):
    """"5 Av" -> "5th Ave", "W 29 St" -> "W 29th St"."""
    words = name.split()
    for k, word in enumerate(words):
        if re.fullmatch(r"\d+", word) and k + 1 < len(words):
            n = int(word)
            words[k] = word + ("th" if 10 <= n % 100 <= 20 else ORDINALS.get(n % 10, "th"))
    return " ".join(WORDS.get(w, w) for w in words)


def main():
    table = [line.split("\t")[0] for line in (ROOT / "assets/signs/street_names.txt").read_text().splitlines()]
    blades = [s for f in sorted((CITY / "lod0").glob("*.bin")) for s in signs(f)]
    # The names on one post: blades within a couple of meters.
    cells = defaultdict(list)
    for x, z, name in blades:
        cells[int(x // 8), int(z // 8)].append((x, z, name))
    pairs = defaultdict(list)
    for x, z, name in blades:
        cx, cz = int(x // 8), int(z // 8)
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for ox, oz, other in cells.get((cx + dx, cz + dz), ()):
                    if other > name and (ox - x) ** 2 + (oz - z) ** 2 < ON_POST ** 2:
                        pairs[name, other].append((x, z))
    corners = []
    for (a, b), points in pairs.items():
        groups = []
        for p in sorted(points):
            for g in groups:
                if np.hypot(*(np.mean(g, 0) - p)) < SAME_CORNER:
                    g.append(p)
                    break
            else:
                groups.append([p])
        for g in groups:
            x, z = np.mean(g, 0)
            corners.append((int(round(x)), int(round(z)), a, b))
    corners.sort(key=lambda c: (c[1] // 250, c[0]))
    used = sorted({c[k] for c in corners for k in (2, 3)})
    index = {name: k for k, name in enumerate(used)}
    # Avenues (and Broadway) first: "5th Ave & W 29th St".
    avenue = lambda n: bool(re.search(r"\b(Av|Broadway|Bowery|Blvd)\b", table[n]))
    at = []
    for x, z, a, b in corners:
        if avenue(b) and not avenue(a):
            a, b = b, a
        at += [x, z, index[a], index[b]]
    OUT.write_text(json.dumps({"names": [pretty(table[n]) for n in used], "at": at}, separators=(",", ":")))
    print(f"{len(blades)} blades, {len(corners)} corners, {len(used)} names: "
          f"{OUT.stat().st_size // 1024} KB, {len(gzip.compress(OUT.read_bytes())) // 1024} KB gzipped")


if __name__ == "__main__":
    main()
