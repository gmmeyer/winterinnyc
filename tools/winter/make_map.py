"""Draws the paper map (web/host/map/): what the page needs to know of Manhattan's shape, in one small file.

    NYC_DATA_DIR=... DOCKS=... uv run --with numpy --with shapely python tools/winter/make_map.py

Everything comes from what the game itself is built of, so the map and the city agree:

- shores, blocks, parks, ponds and bridges: the ground and structures of the built tiles (data/tiles/nyc: lod0, and lod2 beyond them);
  the Hudson's far shore: web/blood/shore.blood
- street names and where they run: web/public/corners.json (make_corners.py)
- the subway's stops and stairs: web/blood/subway.blood
- bike stations: docks.json (make_docks.py; $DOCKS, by default data/tiles/docks)

Run it again when any of those change (`--check` only says whether the stops and stations still agree), and look at the map.

The map is turned 29 degrees, as the streets are: u runs across the island (east), v down it, in meters. web/host/map/map.bin is a gzip of
u32 length of the JSON header, the header, then its layers back to back. A layer is a list of rings as varints: how many points in each,
then all u, then all v, in steps of UNIT, each the zigzag difference from the point before (a ring's first: from the last ring's first).
"""
import argparse, gzip, json, math, os, re, struct
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import numpy as np
import shapely
from shapely import affinity
import pack_web

ROOT = Path(__file__).resolve().parents[2]
DATA = Path(os.environ.get("NYC_DATA_DIR", ROOT / "data"))
DOCKS = Path(os.environ.get("DOCKS", DATA / "tiles" / "docks"))
OUT = ROOT / "web" / "host" / "map" / "map.bin"
TURN = math.radians(29)
COS, SIN = math.cos(TURN), math.sin(TURN)
UNIT = 0.5
# The sheet: u and v of its edges.
SHEET = (-9000, -16000, 11000, 8000)
GROUND, STRUCTURES, WATER = 1, 3, 4
ROADS, PARKS = (1, 22), (2, 5)


def turned(x, z):
    return x * COS + z * SIN, -x * SIN + z * COS


def read(job):
    """A tile's shapes seen from above, on the map: {(surface, kind): geometry}."""
    lod, i, j = job
    size, out = pack_web.SIZE[lod], {}
    for surface, pos, _, _, uv2, index in pack_web.surfaces(pack_web.unzstd(f"{DATA}/tiles/nyc/{lod}/{i}_{j}.nyct")):
        if surface not in (GROUND, STRUCTURES, WATER) or not len(index):
            continue
        tri = index.reshape(-1, 3)
        u, v = turned(pos[:, 0].astype(float) + i * size, pos[:, 2].astype(float) + j * size)
        p = np.stack([u, v], 1)[tri]
        a, b = p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]
        flat = np.abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]) > 0.04
        kinds = np.round(uv2[tri[:, 0], 0]).astype(int)
        for kind in np.unique(kinds[flat]):
            shapes = shapely.set_precision(shapely.polygons(p[flat & (kinds == kind)]), 0.05)
            out[surface, int(kind)] = shapely.union_all(shapes, grid_size=0.05)
    return out


def whole(shapes, close=0.4):
    """Shapes put together, with the hairlines between tiles closed."""
    return shapely.union_all(shapely.buffer(list(shapes), close, join_style="mitre", quad_segs=2)).buffer(-close, join_style="mitre")


def tidy(shape, tolerance, least, hole=None):
    """Polygons worth drawing, with as few points as will do."""
    out = []
    for p in shapely.get_parts(shapely.make_valid(shape.simplify(tolerance))):
        if p.geom_type != "Polygon" or p.area < least:
            continue
        out.append(shapely.Polygon(p.exterior, [r for r in p.interiors if shapely.Polygon(r).area > (hole or least)]))
    return out


def far_shore():
    """New Jersey, as shore.blood has it from the towers."""
    text = (ROOT / "web/blood/shore.blood").read_text()
    block = re.search(r"const LINE:.*?= \[\n(.*?)\n\]", text, re.S)[1]
    line = [turned(float(a), float(b)) for a, b in re.findall(r"\[(-?[\d.]+), (-?[\d.]+), [\d.]+, [\d.]+\]", block)]
    ring = shapely.LineString(line)
    west = [(p[0] - 30000, p[1]) for p in (line[-1], line[0])]
    return shapely.Polygon([*shapely.segmentize(ring, 400).coords, *west])


# ---- Streets ----
WIDE = {f"{side} {n} St" for side in "EW" for n in ("14th", "23rd", "34th", "42nd", "57th", "72nd", "79th", "86th", "96th", "106th", "110th", "116th", "125th", "135th", "145th", "155th", "181st")} | {
    "Canal St", "Houston St", "E Houston St", "W Houston St", "Delancey St", "Central Park S", "Central Park N", "Chambers St", "Cathedral Pkwy", "Wall St", "Fulton St", "Dyckman St"}


def rank(name):
    if re.search(r"\bAve\b|Broadway$|Bowery$|Blvd$|^Central Park W$|Riverside Dr$|Roosevelt Dr$", name) and not re.search(r"Alley|Loop|Mews", name):
        return 1
    return 2 if name in WIDE else 3


def chains(points, reach=420.0):
    """The corners of one street in the order one walks them: the longest ways through the tree that joins neighbors."""
    n = len(points)
    if n < 2:
        return []
    p = np.array(points, float)
    away = np.hypot(p[:, None, 0] - p[None, :, 0], p[:, None, 1] - p[None, :, 1])
    near, best, joined, links = np.zeros(n, int), away[0].copy(), np.zeros(n, bool), {k: set() for k in range(n)}
    joined[0] = True
    for _ in range(n - 1):
        k = int(np.argmin(np.where(joined, np.inf, best)))
        if best[k] < reach:
            links[k].add(int(near[k])); links[int(near[k])].add(k)
        joined[k] = True
        closer = away[k] < best
        near[closer], best[closer] = k, away[k][closer]

    def farthest(start):
        seen, stack, last = {start: None}, [(start, 0.0)], (start, 0.0)
        while stack:
            k, d = stack.pop()
            last = max(last, (k, d), key=lambda e: e[1])
            for m in links[k]:
                if m not in seen:
                    seen[m] = k
                    stack.append((m, d + away[k, m]))
        return last, seen

    out, left = [], set(range(n))
    while left:
        (end, _), seen = farthest(next(iter(left)))
        (other, length), back = farthest(end)
        way, k = [], other
        while k is not None:
            way.append(k)
            k = back[k]
        if length > 60:
            out.append(p[way])
        # (What branches off it is a street's second carriageway, or a stub: only long ones are kept.)
        for k in way:
            for m in links[k]:
                links[m].discard(k)
            links[k] = set()
        left -= set(way)
        left = {k for k in left if links[k]}
    return out


class Middles:
    """Finds the middle of a street near a line of its corners: those are where the sign posts stand, now on one side and now on the other."""
    def __init__(self, roads):
        self.pieces = [p for g in roads for p in shapely.get_parts(g)]
        self.tree = shapely.STRtree(self.pieces)

    def of(self, m, across, reach=36.0):
        """How far across from m the middle of the road there is, or None."""
        cut = shapely.LineString([m - across * reach, m + across * reach])
        found = [q for k in self.tree.query(cut, predicate="intersects") for q in shapely.get_parts(shapely.intersection(self.pieces[k], cut)) if q.length > 0.5]
        # (A road runs on from one tile to the next.)
        spans = []
        for lo, hi in sorted(sorted(float(np.dot(np.array(c) - m, across)) for c in q.coords) for q in found):
            if spans and lo < spans[-1][1] + 0.5:
                spans[-1][1] = max(spans[-1][1], hi)
            else:
                spans.append([lo, hi])
        spans = [s for s in spans if 4 < s[1] - s[0] < 48 and s[0] > -reach + 1 and s[1] < reach - 1]
        if not spans:
            return None
        lo, hi = min(spans, key=lambda s: max(s[0], -s[1], 0) * 10 + abs(s[0] + s[1]))
        return (lo + hi) / 2

    def way(self, corners):
        """The line through the middles of its blocks."""
        out = []
        for a, b in zip(corners, corners[1:]):
            along = (b - a) / max(np.hypot(*(b - a)), 1e-6)
            across = np.array([-along[1], along[0]])
            if np.hypot(*(b - a)) < 24:
                continue
            for t in (0.3, 0.7):
                m = a + (b - a) * t
                off = self.of(m, across)
                if off is not None:
                    out.append(m + across * off)
        if len(out) < 2:
            return corners
        # On to its ends, straight.
        for end, first, second, corner in ((0, out[0], out[1], corners[0]), (len(out) + 1, out[-1], out[-2], corners[-1])):
            on = (first - second) / max(np.hypot(*(first - second)), 1e-6)
            out.insert(end, first + on * max(0.0, float(np.dot(corner - first, on))))
        return np.array(out)


def streets(island, roads):
    middles = Middles(roads)
    corners = json.loads((ROOT / "web/public/corners.json").read_text())
    names, at = corners["names"], corners["at"]
    by_name = {}
    home = island.buffer(30)
    shapely.prepare(home)
    for k in range(0, len(at), 4):
        spot = turned(at[k], at[k + 1])
        if home.contains(shapely.Point(spot)):
            for name in (names[at[k + 2]], names[at[k + 3]]):
                by_name.setdefault(name, []).append(spot)
    out = []
    for name, spots in sorted(by_name.items()):
        for way in chains(spots):
            line = shapely.LineString(middles.way(way)).simplify(3)
            out.append([name, rank(name), [int(round(c)) for q in line.coords for c in q]])
    return out, by_name


# ---- The subway ----
def stops():
    """The stops one can ride to: name, line, the middle of their stairs, and where one stands to go down the first of them."""
    text = (ROOT / "web/blood/subway.blood").read_text()
    ride = (ROOT / "web/blood/subway_ride.blood").read_text()
    names = re.findall(r'"([^"]+)"', re.search(r"const NAMES.*?\n\s*\"?.*?\]\n", text, re.S)[0])
    number = lambda name: int(re.search(rf"const {name}: u64 = (\d+)", ride)[1])
    first, yellow, many = number("STOPS"), number("Q"), number("Q_STOPS")
    stairs = {}
    for stop, x, z, yaw in re.findall(r"Stair \{ stop: (\d+), x: (-?[\d.]+), y: [\d.]+, z: (-?[\d.]+), yaw: (-?[\d.]+) \}", text):
        stairs.setdefault(int(stop), []).append((float(x), float(z), float(yaw)))
    out = []
    for stop in [*range(first), *range(yellow, yellow + many)]:
        (x, z, yaw), all_of = stairs[stop][0], np.array(stairs[stop])
        # (Subway.card has the same: 4.6 m before them, looking down.)
        sx, sz = x + math.cos(yaw) * 4.6, z - math.sin(yaw) * 4.6
        facing = math.degrees(math.atan2(-math.cos(yaw), math.sin(yaw))) + 180
        out.append(dict(name=names[stop], line="2" if stop < yellow else "Q", x=round(all_of[:, 0].mean()), z=round(all_of[:, 1].mean()),
                        go=[round(sx, 1), round(sz, 1), round((facing + 180) % 360 - 180)]))
    return out


# Where the lines run between their stops: corners they pass under, from south to north.
WAYS = {
    "2": ["Wall St", ("William St", "Fulton St"), ("Church St", "Park Pl"), "Chambers St", ("W Broadway", "Franklin St"), ("Varick St", "Canal St"), ("Varick St", "W Houston St"),
          ("7th Ave S", "Bleecker St"), "14 St", "23 St", "34 St–Penn Station", "Times Sq–42 St", ("7th Ave", "W 45th St"), ("Broadway", "W 50th St"), "59 St–Columbus Circle", ("Broadway", "W 66th St"), "72 St",
          ("Broadway", "W 86th St"), "96 St", ("Broadway", "W 103rd St"), ("Central Park W", "W 106th St"), ("Lenox Ave", "Central Park N"), "116 St", "125 St"],
    "Q": ["Canal St", ("Broadway", "Prince St"), ("Broadway", "E 8th St"), "14 St–Union Sq", ("Broadway", "E 17th St"), ("Broadway", "W 24th St"), "34 St–Herald Sq", ("Broadway", "W 39th St"), "Times Sq–42 St", ("7th Ave", "W 45th St"),
          "57 St–7 Av", ("7th Ave", "Central Park S"), ("5th Ave", "E 63rd St"), "Lexington Av–63 St", ("3rd Ave", "E 63rd St"), ("2nd Ave", "E 66th St"), "72 St", "86 St", "96 St"],
}


def ways(all_stops, by_name):
    out = {}
    for line, marks in WAYS.items():
        at = {s["name"]: turned(s["x"], s["z"]) for s in all_stops if s["line"] == line}
        way = []
        for mark in marks:
            if isinstance(mark, str):
                way.append(at[mark])
                continue
            a, b = (np.array(by_name.get(name, [])) for name in mark)
            if not len(a) or not len(b):
                print(f"no corner {mark}, left out")
                continue
            d = np.hypot(a[:, None, 0] - b[None, :, 0], a[:, None, 1] - b[None, :, 1])
            i, j = np.unravel_index(d.argmin(), d.shape)
            if d[i, j] > 60:
                print(f"{mark} do not meet ({d[i, j]:.0f} m), left out")
                continue
            way.append(tuple((a[i] + b[j]) / 2))
        out[line] = [round(c) for p in way for c in p]
    return out


def stations():
    """Bike stations: x, z, docks, and the way one looks at them from the sidewalk behind (degrees)."""
    out = []
    for s in json.loads((DOCKS / "docks.json").read_text())["stations"]:
        if s["rows"]:
            row = max(s["rows"], key=lambda r: r["sections"])
            # A row's front is where the bikes' tails point; one stands 1.8 m behind its posts, or before them on a wide sidewalk.
            back = -1.8 if row["mode"] == "street" else 3.2
            x, z = row["x"] + math.sin(row["yaw"]) * back, row["z"] + math.cos(row["yaw"]) * back
            yaw = math.degrees(row["yaw"]) + (180 if back < 0 else 0)
            out.append([round(x), round(z), s["docks"], round((yaw + 180) % 360 - 180)])
    return sorted(out, key=lambda s: (s[1] // 200, s[0]))


# ---- What's written on it ----
# Names no file here has: where the middle of each is (latitude, longitude), and 1 for the large ones.
QUARTERS = [
    ("Inwood", 40.8662, -73.9215, 1), ("Washington Heights", 40.8420, -73.9385, 1), ("Hamilton Heights", 40.8250, -73.9495, 1), ("Harlem", 40.8120, -73.9455, 1),
    ("East Harlem", 40.7965, -73.9390, 1), ("Morningside Heights", 40.8095, -73.9620, 2), ("Manhattan Valley", 40.7990, -73.9655, 2), ("Upper West Side", 40.7860, -73.9755, 1), ("Upper East Side", 40.7705, -73.9620, 1),
    ("Yorkville", 40.7765, -73.9490, 2), ("Lincoln Square", 40.7735, -73.9860, 2), ("Hell's Kitchen", 40.7630, -73.9925, 1), ("Theater District", 40.7598, -73.9868, 2), ("Midtown", 40.7560, -73.9760, 1),
    ("Hudson Yards", 40.7545, -74.0020, 2), ("Garment District", 40.7530, -73.9905, 2), ("Turtle Bay", 40.7530, -73.9685, 2), ("Murray Hill", 40.7480, -73.9765, 2), ("Chelsea", 40.7460, -74.0010, 1),
    ("Kips Bay", 40.7420, -73.9775, 2), ("Gramercy", 40.7365, -73.9835, 2), ("West Village", 40.7345, -74.0060, 2), ("Greenwich Village", 40.7328, -73.9985, 1), ("East Village", 40.7272, -73.9845, 1),
    ("Alphabet City", 40.7250, -73.9785, 2), ("NoHo", 40.7280, -73.9930, 2), ("SoHo", 40.7235, -74.0010, 1), ("Nolita", 40.7222, -73.9955, 2), ("Lower East Side", 40.7165, -73.9850, 1), ("Little Italy", 40.7192, -73.9973, 2),
    ("Tribeca", 40.7185, -74.0085, 1), ("Chinatown", 40.7155, -73.9965, 2), ("Two Bridges", 40.7112, -73.9935, 2), ("Battery Park City", 40.7115, -74.0160, 2), ("Financial District", 40.7077, -74.0095, 1),
]
GREENS = [
    ("Central Park", 40.7842, -73.9640, 1), ("Riverside Park", 40.8045, -73.9705, 2), ("Inwood Hill Park", 40.8715, -73.9265, 2), ("Fort Tryon Park", 40.8625, -73.9330, 2), ("Highbridge Park", 40.8440, -73.9335, 2),
    ("Morningside Park", 40.8056, -73.9585, 3), ("St Nicholas Park", 40.8165, -73.9490, 3), ("Marcus Garvey Park", 40.8045, -73.9437, 3), ("Sheep Meadow", 40.7717, -73.9750, 3), ("Great Lawn", 40.7813, -73.9665, 3),
    ("The Ramble", 40.7777, -73.9695, 3), ("North Woods", 40.7975, -73.9560, 3), ("Cedar Hill", 40.7774, -73.9650, 3), ("Pilgrim Hill", 40.7735, -73.9690, 3), ("Madison Square", 40.7420, -73.9877, 3), ("Stuyvesant Square", 40.7336, -73.9840, 3),
    ("Tompkins Square", 40.7265, -73.9817, 3), ("The Battery", 40.7033, -74.0167, 3), ("East River Park", 40.7185, -73.9748, 3), ("City Hall Park", 40.7124, -74.0068, 3), ("Carl Schurz Park", 40.7752, -73.9437, 3),
]
# Water and far shores: how it leans on the map (degrees).
WATERS = [("Hudson River", 40.7790, -73.9985, -86), ("Hudson River", 40.8270, -73.9640, -86), ("Hudson River", 40.7260, -74.0215, 80), ("East River", 40.7085, -73.9905, -28), ("East River", 40.7440, -73.9665, 82), ("Harlem River", 40.8215, -73.9315, 68),
          ("Upper Bay", 40.6890, -74.0290, 0), ("Hell Gate", 40.7835, -73.9290, 0), ("The Reservoir", 40.7853, -73.9630, 0), ("The Lake", 40.7763, -73.9730, 0)]
BEYOND = [("New Jersey", 40.7900, -74.0260), ("Queens", 40.7560, -73.9330), ("Brooklyn", 40.7000, -73.9640), ("The Bronx", 40.8330, -73.9080), ("Randalls Island", 40.7935, -73.9215), ("Roosevelt Island", 40.7610, -73.9510), ("Governors Island", 40.6892, -74.0165)]
# From shore to shore.
BRIDGES = [("Brooklyn Bridge", (40.7085, -73.9995), (40.7035, -73.9940)), ("Manhattan Bridge", (40.7105, -73.9925), (40.7040, -73.9890)), ("Williamsburg Bridge", (40.7155, -73.9765), (40.7118, -73.9680)),
           ("Queensboro Bridge", (40.7585, -73.9590), (40.7545, -73.9505)), ("George Washington Bridge", (40.8512, -73.9480), (40.8527, -73.9560))]


def placed(lat, lon):
    return [round(c) for c in turned((lon + 73.9855) * 84330, (40.7580 - lat) * 111050)]


def written():
    return dict(quarters=[[n, r, *placed(a, b)] for n, a, b, r in QUARTERS], greens=[[n, r, *placed(a, b)] for n, a, b, r in GREENS],
                waters=[[n, lean, *placed(a, b)] for n, a, b, lean in WATERS], beyond=[[n, *placed(a, b)] for n, a, b in BEYOND],
                bridges=[[n, *placed(*a), *placed(*b)] for n, a, b in BRIDGES])


# ---- Putting it together ----
def varints(values):
    out = bytearray()
    for v in values:
        v = int(v)
        while v > 127:
            out.append(v & 127 | 128)
            v >>= 7
        out.append(v)
    return bytes(out)


def layer(polygons):
    rings = [np.round(np.array(r.coords)[:-1] / UNIT).astype(int) for p in polygons for r in (p.exterior, *p.interiors)]
    rings = [r for r in rings if len(r) > 2]
    zigzag = lambda d: np.where(d >= 0, d * 2, -d * 2 - 1)
    counts, steps, last = [len(r) for r in rings], ([], []), np.zeros(2, int)
    for r in rings:
        d = np.diff(np.vstack([last, r]), axis=0)
        last = r[0]
        for k in (0, 1):
            steps[k].append(zigzag(d[:, k]))
    return varints(counts) + b"".join(varints(np.concatenate(s)) for s in steps), len(rings), sum(counts)


def main():
    args = argparse.ArgumentParser()
    args.add_argument("--check", action="store_true")
    everything = dict(stops=stops(), stations=stations())
    if args.parse_args().check:
        raw = gzip.decompress(OUT.read_bytes())
        was = json.loads(raw[4:4 + struct.unpack_from("<I", raw)[0]])
        same = all(was[k] == json.loads(json.dumps(v)) for k, v in everything.items())
        print("the map agrees" if same else "the stops or the stations have moved: make the map again")
        raise SystemExit(not same)
    tiles = [(lod, *map(int, p.stem.split("_"))) for lod in ("lod0", "lod2") for p in sorted((DATA / "tiles/nyc" / lod).glob("*.nyct"))]
    with ProcessPoolExecutor() as pool:
        shapes = list(pool.map(read, tiles, chunksize=2))
    near = [s for t, s in zip(tiles, shapes) if t[0] == "lod0"]
    far = [s for t, s in zip(tiles, shapes) if t[0] == "lod2"]
    pick = lambda some, surface, kinds: [g for s in some for (f, k), g in s.items() if f == surface and (kinds is None or k in kinds)]
    sheet = shapely.box(*SHEET)

    land = whole(pick(near, GROUND, None))
    parts = shapely.get_parts(land)
    # The islands one walks on: Manhattan, Roosevelt Island, Randalls Island. The rest is only what lies across the water.
    islands = shapely.union_all([p for p in parts if any(p.contains(shapely.Point(turned(x, z))) for x, z in ((0, 40), (2900, -250), (5200, -4000)))])
    # (Without the thin edges of piers that have no deck.)
    islands = islands.buffer(-2).buffer(2, quad_segs=2)
    print("islands:", [round(p.area / 1e6, 2) for p in shapely.get_parts(islands)], "km2")
    covered = shapely.union_all([affinity.affine_transform(shapely.box(i * 500, j * 500, i * 500 + 500, j * 500 + 500), [COS, SIN, -SIN, COS, 0, 0]) for lod, i, j in tiles if lod == "lod0"])
    beyond = whole([*pick(far, GROUND, None)], 2.0)
    mainland = shapely.union_all([beyond.difference(islands.buffer(60)), far_shore()]).intersection(sheet)
    # (lod2's Manhattan is coarser than lod0's: its slivers along the shore are not land.)
    mainland = mainland.buffer(-12).buffer(12)
    roads = whole(pick(near, GROUND, ROADS))
    parks = whole(pick(near, GROUND, PARKS), 0.6).intersection(islands)
    blocks = islands.difference(roads)
    blocks = blocks.buffer(-1.0).buffer(1.0, quad_segs=2)
    parks = parks.intersection(blocks).buffer(-2.5).buffer(2.5, quad_segs=2)
    ponds = whole(pick(near, WATER, None)).intersection(islands.convex_hull)
    decks = whole([g for k in ((1, 2, 6, 14, 15, 16, 8)) for g in pick(near, STRUCTURES, (k,))], 1.5)
    decks = shapely.union_all([decks, whole(pick(far, STRUCTURES, (1, 6, 14, 15, 16, 8)), 1.5).difference(covered)]).intersection(sheet)
    # (Not every highway of the other boroughs: only what comes near.)
    decks = decks.intersection(islands.buffer(900))
    decks = decks.buffer(-3.2).buffer(3.2, quad_segs=2)
    lawns = whole(pick(far, GROUND, PARKS), 2.0).difference(islands.buffer(60)).intersection(sheet)
    layers = {
        "mainland": tidy(mainland, 14, 9000), "lawns": tidy(lawns, 16, 30000), "islands": tidy(islands, 1.6, 400, 60),
        "blocks": tidy(blocks, 1.3, 90), "parks": tidy(parks, 1.6, 700, 200), "ponds": tidy(ponds, 1.8, 250), "decks": tidy(decks, 1.8, 900, 150),
    }
    named, by_name = streets(islands, pick(near, GROUND, ROADS))
    head = dict(unit=UNIT, turn=29, sheet=SHEET, layers=[], streets=named, ways=ways(everything["stops"], by_name), **everything, **written())
    body = b""
    for name, polygons in layers.items():
        data, rings, points = layer(polygons)
        head["layers"].append([name, len(data), rings])
        body += data
        print(f"{name:9} {rings:5} rings {points:6} points {len(gzip.compress(data)) / 1024:6.1f} KB")
    text = json.dumps(head, separators=(",", ":"), ensure_ascii=False).encode()
    print(f"names, stops, stations: {len(gzip.compress(text)) / 1024:.1f} KB ({len(named)} streets, {len(everything['stops'])} stops, {len(everything['stations'])} stations)")
    OUT.write_bytes(gzip.compress(struct.pack("<I", len(text)) + text + body, 9, mtime=0))
    print(f"{OUT.relative_to(ROOT)}: {OUT.stat().st_size / 1024:.0f} KB")


if __name__ == "__main__":
    main()
