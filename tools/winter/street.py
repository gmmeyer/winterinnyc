"""What stands where on the city's streets, for laying things out along the curbs (make_docks.py) and for checking them
(check_docks.py): the ground's triangles, the curbs as lines, walls, crosswalks, lanes and everything on the sidewalks.

A `Tile` comes from the built city (`built`: data/tiles/nyc/lod0) or from what the game loads (`packed`: data/web/lod0);
both are in the world's meters (x east, y up, z south). A `Scene` is the tiles round one place, with quick questions.
"""
import gzip, json, os, struct, subprocess
from dataclasses import dataclass, field
from functools import lru_cache
import numpy as np
import shapely

TREES, LAMP, HYDRANT, SHELTER, LINK, BENCH, STAIRS, SIGNAL = (0, 1, 2), 4, 5, 6, 7, 8, 9, 10
BASKET, RACK, METER, NEWSSTAND, CAR, SHED, DOCK, TABLE, PLANTER, FOOD, POLE, NAME = 11, 12, 13, 14, 15, 19, 20, 21, 22, 23, 24, 26
PAVEMENT, ROAD, PARK, CONCRETE, PAVERS, COBBLES = 0, 1, 2, 6, 21, 22
STOP_LINE, CROSSWALK = 10, 13
CONIFER = 2
# Kinds of surface that stand in the way: buildings, structures, landmarks, churches, fronts' railings, the waterfront...
SOLID = (0, 3, 8, 10, 11, 12, 13, 14)
SIZE = 500.0


@dataclass
class Tile:
    """Triangles are (n, 3, 3), segments (n, 2, 3); props are the tiles' ten numbers, positions in the world."""
    ground: np.ndarray
    kinds: np.ndarray
    curbs: np.ndarray
    outs: np.ndarray       # each curb segment's way into the street (x, z)
    walls: np.ndarray
    walks: np.ndarray      # crosswalks' triangles
    lanes: np.ndarray
    speeds: np.ndarray
    paths: np.ndarray      # where people walk
    props: np.ndarray
    bank: np.ndarray = field(default_factory=lambda: np.zeros((0, 3, 3)))
    roofs: np.ndarray = field(default_factory=lambda: np.zeros((0, 3, 3)))    # buildings' level faces
    stops: np.ndarray = field(default_factory=lambda: np.zeros((0, 3, 3)))    # stop lines' triangles (and highways' edge lines)


def unzstd(path):
    return subprocess.run(["zstd", "-dc", path], capture_output=True, check=True).stdout


def read_built(path):
    """{kind: [positions, normals, uv, uv2, indices]} of a .nyct."""
    data = unzstd(path)
    count = struct.unpack_from("<I", data, 8)[0]
    at, out = 12 + count * 12, {}
    for s in range(count):
        kind, nv, ni = struct.unpack_from("<III", data, 12 + s * 12)
        parts = []
        for width in (3, 3, 2, 2):
            parts.append(np.frombuffer(data, "<f4", nv * width, at).reshape(-1, width))
            at += nv * width * 4
        parts.append(np.frombuffer(data, "<u4", ni, at))
        at += ni * 4
        out[kind] = parts
    return out


def read_packed(path):
    """The same from a .bin (pack_web.py says how it's laid out); normals of points only."""
    raw = gzip.decompress(open(path, "rb").read())
    size = struct.unpack_from("<I", raw)[0]
    head = json.loads(raw[4:4 + size])
    nv, ni, at = head["nv"], head["ni"], 4 + size
    x, y, z = (np.frombuffer(raw, "<u2", nv, at + k * nv * 2) for k in range(3))
    uv = np.stack([np.frombuffer(raw, "<f4", nv, at + nv * 8 + k * nv * 4) for k in range(4)], 1)
    index = np.frombuffer(raw, "<u2", ni, at + nv * 24)
    found, v0, i0 = {}, 0, 0
    for c in head["chunks"]:
        p = np.stack([x[v0:v0 + c["nv"]], y[v0:v0 + c["nv"]], z[v0:v0 + c["nv"]]], 1) * c["s"] + np.array(c["o"], float)
        found.setdefault(c["k"], []).append((p, uv[v0:v0 + c["nv"]], index[i0:i0 + c["ni"]].astype(np.int64)))
        v0 += c["nv"]
        i0 += c["ni"]
    out = {}
    for kind, parts in found.items():
        base = np.cumsum([0] + [len(p[0]) for p in parts[:-1]])
        both = np.concatenate([p[1] for p in parts])
        out[kind] = [np.concatenate([p[0] for p in parts]), None, both[:, :2], both[:, 2:],
                     np.concatenate([p[2] + b for p, b in zip(parts, base)])]
    at += nv * 24 + (ni + ni % 2) * 2
    for p in head["points"]:
        a = np.frombuffer(raw, "<f4", p["n"] * 10, at).reshape(-1, 10)
        at += p["n"] * 40
        out[p["k"]] = [a[:, :3], a[:, 3:6], a[:, 6:8], a[:, 8:], np.frombuffer(raw, "<u4", p["ni"], at)]
        at += p["ni"] * 4
    return out


def lines(surface, i, j):
    """A surface of polylines as segments, with their vertices' normals."""
    if surface is None or not len(surface[4]):
        return np.zeros((0, 2, 3)), np.zeros((0, 3))
    p, n, _, _, index = surface
    p = p.astype(np.float64) + (i * SIZE, 0.0, j * SIZE)
    a, b = index[:-1], index[1:]
    ok = (a != 0xffffffff) & (b != 0xffffffff)
    return np.stack([p[a[ok]], p[b[ok]]], 1), n[a[ok]].astype(np.float64)


def curbs(tri, normal):
    """The curbs' top edges and their way into the street, from the ground's upright concrete faces."""
    none = np.zeros((0, 2, 3)), np.zeros((0, 2))
    if not len(tri):
        return none
    y = tri[:, :, 1]
    # Each curb quad is two triangles; the one with two top corners gives the edge. (On a slope the bottom corner can beat a
    # top one: the pair must not be a vertical one.)
    order, rows = np.argsort(-y, axis=1), np.arange(len(tri))
    a, b, c = (tri[rows, order[:, k]] for k in range(3))
    flat = lambda u, v: np.hypot(u[:, 0] - v[:, 0], u[:, 2] - v[:, 2])
    keep = (flat(a, b) > 0.05) & (np.minimum(flat(a, c), flat(b, c)) < 0.02) & (y.max(1) - y.min(1) - np.abs(a[:, 1] - b[:, 1]) < 0.4)
    a, b, n = a[keep], b[keep], normal[keep]
    # The street on the left of the way from a to b... as make_banks.py has them.
    left = np.stack([n[:, 1], -n[:, 0]], 1)
    swap = ((b - a)[:, [0, 2]] * left).sum(1) < 0
    a[swap], b[swap] = b[swap].copy(), a[swap].copy()
    return np.stack([a, b], 1), n


def tile_of(s, i, j):
    here = np.array([i * SIZE, 0.0, j * SIZE])

    def triangles(kind):
        p, _, _, uv2, index = s[kind]
        t = index.reshape(-1, 3)
        return p.astype(np.float64)[t] + here, t, np.floor(uv2[:, 0] + 0.02).astype(int)[t[:, 0]]

    ground, kinds, edge, outs = np.zeros((0, 3, 3)), np.zeros(0, int), np.zeros((0, 2, 3)), np.zeros((0, 2))
    walls = []
    if 1 in s:
        tri, t, k = triangles(1)
        n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
        size = np.linalg.norm(n, axis=1)
        ok = size > 1e-6
        tri, t, k, n = tri[ok], t[ok], k[ok], n[ok] / size[ok, None]
        flat = np.abs(n[:, 1]) > 0.3
        ground, kinds = tri[flat], k[flat]
        up = ~flat & (k == CONCRETE)
        # The tiles wind clockwise: the face looks the other way than this.
        n2 = -n[up][:, [0, 2]]
        if s[1][1] is not None:
            n2 = s[1][1][t[up][:, 0]][:, [0, 2]].astype(np.float64)
        n2 = n2 / np.maximum(np.linalg.norm(n2, axis=1, keepdims=True), 1e-9)
        edge, outs = curbs(tri[up], n2)
        high = tri[~flat]
        # (Not the curbs, however far they climb: how tall such a face is, is its upright side.)
        side = high - np.roll(high, 1, 1)
        upright = np.where(np.hypot(side[:, :, 0], side[:, :, 2]) < 0.02, np.abs(side[:, :, 1]), 0).max(1)
        walls.append(high[np.where(upright > 0, upright, np.ptp(high[:, :, 1], axis=1)) > 0.45])
    for kind in SOLID:
        if kind in s:
            walls.append(triangles(kind)[0])
    roofs = np.zeros((0, 3, 3))
    if 0 in s:
        tri = triangles(0)[0]
        n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
        roofs = tri[np.abs(n[:, 1]) > 0.5 * np.maximum(np.linalg.norm(n, axis=1), 1e-9)]
    walks = stops = np.zeros((0, 3, 3))
    if 6 in s:
        tri, _, k = triangles(6)
        walks, stops = tri[k == CROSSWALK], tri[k == STOP_LINE]
    lanes, info = lines(s.get(7), i, j)
    paths, _ = lines(s.get(2), i, j)
    props = np.zeros((0, 10))
    if 5 in s:
        p, n, uv, uv2, _ = s[5]
        props = np.hstack([p, n, uv, uv2]).astype(np.float64)
        props[:, :3] += here
    bank = triangles(20)[0] if 20 in s else np.zeros((0, 3, 3))
    return Tile(ground, kinds, edge, outs, np.concatenate(walls) if walls else np.zeros((0, 3, 3)), walks, lanes, info[:, 2], paths, props, bank, roofs, stops)


@dataclass(frozen=True)
class City:
    """A folder of tiles, built or packed."""
    folder: str
    ending: str = ".nyct"

    def names(self):
        found = (f[:-len(self.ending)] for f in os.listdir(self.folder) if f.endswith(self.ending))
        return sorted((tuple(map(int, n.split("_"))) for n in found))

    def tile(self, i, j):
        return _tile(self, i, j)

    def round(self, x, z, reach):
        """The tiles whose ground is within `reach` of (x, z)."""
        out = []
        for i in range(int((x - reach) // SIZE), int((x + reach) // SIZE) + 1):
            for j in range(int((z - reach) // SIZE), int((z + reach) // SIZE) + 1):
                t = self.tile(i, j)
                if t is not None:
                    out.append(t)
        return out


@lru_cache(maxsize=14)
def _tile(city, i, j):
    path = f"{city.folder}/{i}_{j}{city.ending}"
    if not os.path.exists(path):
        return None
    return tile_of((read_built if city.ending == ".nyct" else read_packed)(path), i, j)


def frame(yaw):
    """(right, front) of a prop on the ground (x, z)."""
    s, c = np.sin(yaw), np.cos(yaw)
    return np.stack([c, -s], -1), np.stack([s, c], -1)


def box_of(p):
    """What a prop takes up on the ground as drawn: half its size along its right and its front, and how far ahead its
    middle is; None for what stands on no ground."""
    kind, variant = int(round(p[8])), int(round(p[6]))
    if kind in TREES:
        r = float(np.clip(p[7] * 0.5, 0.08, 0.7))
        if kind == CONIFER:
            # Its lowest boughs hang near the ground, as wide as it gets.
            r = max(r, float(p[4]) * 0.5)
        elif 0.0 < p[3] < 5.0:
            # A young tree's twigs are where one stands.
            r = max(r, float(p[4]) * 0.3)
        return r, r, 0.0
    if kind == LAMP:
        return None if p[7] > 0.5 else (0.13, 0.13, 0.0)
    if kind == STAIRS:
        return (1.2, 0.9, 0.0) if variant == 2 else (2.2, 0.95, 0.0)
    if kind == PLANTER:
        return (0.55, 0.55, 0.0) if variant else (0.92, 0.42, 0.0)
    if kind == SIGNAL:
        return None if variant == 1 else (0.17, 0.17, 0.0)
    if kind == SHED:
        return p[4] * 0.5, max(p[7], 1.0) * 0.5, max(p[7], 1.0) * 0.5
    if kind == NAME:
        return (0.05, 0.05, 0.0) if variant % 4 == 0 else None
    if kind == RACK:
        return (0.46, 0.05, 0.0) if variant == 0 else (0.6, 0.06, 0.0)
    if kind == DOCK:
        return (0.5, 0.42, 0.0) if variant == 1 else (1.6, 0.96, 0.54)
    return {HYDRANT: (0.2, 0.2, 0.0), SHELTER: (2.15, 0.85, 0.0), LINK: (0.16, 0.47, 0.0) if variant == 0 else (0.3, 0.3, 0.0),
            BENCH: (p[4] * 0.5, 0.32, 0.0), BASKET: (0.33, 0.36, 0.0), METER: (0.2, 0.18, 0.0), NEWSSTAND: (1.7, 1.15, 0.0),
            CAR: (0.97, p[4] * 0.5, 0.0), TABLE: (0.85, 0.85, 0.0), FOOD: (1.4, 1.3, 0.0), POLE: (0.18, 0.18, 0.0)}.get(kind)


def rect(x, z, yaw, half_x, half_z, ahead=0.0):
    """Corners on the ground, (4, 2)."""
    right, front = frame(yaw)
    m = np.array([x, z]) + front * ahead
    return np.array([m - right * half_x - front * half_z, m + right * half_x - front * half_z,
                     m + right * half_x + front * half_z, m - right * half_x + front * half_z])


class Scene:
    """The street within `reach` of (x, z)."""

    def __init__(self, tiles, x, z, reach):
        lo, hi = np.array([x - reach, z - reach]), np.array([x + reach, z + reach])

        def near(a):
            """Which of triangles or segments touch the square."""
            q = a[:, :, [0, 2]]
            return (q.max(1) >= lo).all(1) & (q.min(1) <= hi).all(1)

        def pick(name, *with_):
            out = [[] for _ in range(1 + len(with_))]
            for t in tiles:
                a = getattr(t, name)
                keep = near(a) if len(a) else np.zeros(0, bool)
                out[0].append(a[keep])
                for k, other in enumerate(with_):
                    out[k + 1].append(getattr(t, other)[keep])
            return [np.concatenate(o) for o in out]

        self.x, self.z, self.reach = x, z, reach
        self.ground, self.kinds = pick("ground", "kinds")
        self.curbs, self.outs = pick("curbs", "outs")
        self.walls, = pick("walls")
        self.walks, = pick("walks")
        self.stops, = pick("stops")
        self.lanes, self.speeds = pick("lanes", "speeds")
        self.paths, = pick("paths")
        self.bank, = pick("bank")
        self.roofs, = pick("roofs")
        self.roof_tree = shapely.STRtree(shapely.polygons(self.roofs[:, :, [0, 2]]))
        props = np.concatenate([t.props for t in tiles])
        self.props = props[(np.abs(props[:, 0] - x) < reach) & (np.abs(props[:, 2] - z) < reach)]
        self.ground_tree = shapely.STRtree(shapely.polygons(self.ground[:, :, [0, 2]]))
        # A wall seen from above is a line, a slab a triangle.
        q = self.walls[:, :, [0, 2]]
        u, v = q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]
        flat = np.abs(u[:, 0] * v[:, 1] - u[:, 1] * v[:, 0]) > 0.01
        self.wall_shapes = shapely.linestrings(np.concatenate([q, q[:, :1]], 1))
        self.wall_shapes[flat] = shapely.polygons(q[flat])
        self.wall_tree = shapely.STRtree(self.wall_shapes)

    def floor(self, points):
        """(kind, height) of the ground under points (n, 2); kind -1 where there's none, the highest where there are two."""
        points = np.asarray(points, float).reshape(-1, 2)
        kind, height = np.full(len(points), -1), np.full(len(points), np.nan)
        at, tri = self.ground_tree.query(shapely.points(points), predicate="intersects")
        if not len(at):
            return kind, height
        a, b, c = (self.ground[tri, k] for k in range(3))
        p = points[at]
        area = (b[:, 0] - a[:, 0]) * (c[:, 2] - a[:, 2]) - (c[:, 0] - a[:, 0]) * (b[:, 2] - a[:, 2])
        area = np.where(np.abs(area) < 1e-9, 1e-9, area)
        u = ((p[:, 0] - a[:, 0]) * (c[:, 2] - a[:, 2]) - (c[:, 0] - a[:, 0]) * (p[:, 1] - a[:, 2])) / area
        v = ((b[:, 0] - a[:, 0]) * (p[:, 1] - a[:, 2]) - (p[:, 0] - a[:, 0]) * (b[:, 2] - a[:, 2])) / area
        y = a[:, 1] + (b[:, 1] - a[:, 1]) * u + (c[:, 1] - a[:, 1]) * v
        order = np.argsort(y, kind="stable")
        kind[at[order]], height[at[order]] = self.kinds[tri[order]], y[order]
        return kind, height

    def indoors(self, points, y):
        """Whether a building's roof is over points (n, 2) on ground of height y: here and there a house stands over the sidewalk."""
        points, y = np.asarray(points, float).reshape(-1, 2), np.asarray(y, float)
        out = np.zeros(len(points), bool)
        at, tri = self.roof_tree.query(shapely.points(points), predicate="intersects")
        out[at[self.roofs[tri, :, 1].max(1) > y[at] + 1.5]] = True
        return out

    def walled(self, points, y, away, low=0.25, high=2.3):
        """Whether something solid stands within `away` of points (n, 2), between those heights over the ground's y."""
        points, y = np.asarray(points, float).reshape(-1, 2), np.asarray(y, float)
        out = np.zeros(len(points), bool)
        good = np.flatnonzero(np.isfinite(y))
        at, tri = self.wall_tree.query(shapely.points(points[good]), predicate="dwithin", distance=away)
        at = good[at]
        tops, feet = self.walls[tri, :, 1].max(1), self.walls[tri, :, 1].min(1)
        out[at[(tops > y[at] + low) & (feet < y[at] + high)]] = True
        return out


def chains(edges, outs):
    """Curb segments joined end to end: a list of (points (n, 3), ways into the street (n - 1, 2))."""
    key = lambda p: (round(float(p[0]) * 10), round(float(p[2]) * 10))
    around = lambda k: [(k[0] + dx, k[1] + dz) for dx in (0, -1, 1) for dz in (0, -1, 1)]
    seen, starts = {}, {}
    for q in range(len(edges)):
        seen.setdefault((key(edges[q, 0]), key(edges[q, 1])), q)
    segs = sorted(seen.values())
    for q in segs:
        starts.setdefault(key(edges[q, 0]), []).append(q)
    after, before = {}, set()
    for q in segs:
        for k in around(key(edges[q, 1])):
            found = [r for r in starts.get(k, ()) if r != q and r not in before and np.hypot(*(edges[r, 0] - edges[q, 1])[[0, 2]]) < 0.12]
            if found:
                after[q] = found[0]
                before.add(found[0])
                break
    out, used = [], set()
    for q in [q for q in segs if q not in before] + segs:
        run = []
        while q is not None and q not in used:
            used.add(q)
            run.append(q)
            q = after.get(q)
        if run:
            out.append((np.array([edges[run[0], 0]] + [edges[q, 1] for q in run]), outs[run]))
    return out


def boxes(props, kinds=None):
    """The boxes of props that stand on the ground: (n, 6) x, z, yaw, half x, half z, kind (middles moved ahead)."""
    out = []
    for p in props:
        if kinds is not None and int(round(p[8])) not in kinds:
            continue
        b = box_of(p)
        if b is None:
            continue
        _, front = frame(p[5])
        out.append((p[0] + front[0] * b[2], p[2] + front[1] * b[2], p[5], b[0], b[1], p[8]))
    return np.array(out).reshape(-1, 6)


def box_distance(points, b):
    """How far each of points (n, 2) is from each box (m, 6): (n, m), 0 inside."""
    right, front = frame(b[:, 2])
    d = points[:, None] - b[None, :, :2]
    along = np.abs((d * right[None]).sum(2)) - b[None, :, 3]
    across = np.abs((d * front[None]).sum(2)) - b[None, :, 4]
    return np.hypot(np.maximum(along, 0), np.maximum(across, 0))


def segment_distance(points, segs):
    """The distance (n,) from points (n, 2) to the nearest of segments (m, 2, 3), on the ground."""
    best = np.full(len(points), np.inf)
    a, d = segs[:, 0][:, [0, 2]], (segs[:, 1] - segs[:, 0])[:, [0, 2]]
    long = np.maximum((d * d).sum(1), 1e-9)
    for s in range(0, len(segs), 512):
        o = points[:, None] - a[None, s:s + 512]
        k = np.clip((o * d[None, s:s + 512]).sum(2) / long[None, s:s + 512], 0, 1)
        best = np.minimum(best, np.linalg.norm(o - k[:, :, None] * d[None, s:s + 512], axis=2).min(1))
    return best
