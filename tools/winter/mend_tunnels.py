"""Puts the city's tunnels back under the ground, in a pack made by pack_web.py.

    uv run --with numpy --with scipy --with shapely python tools/winter/mend_tunnels.py --city PACK --out NEW

A tunnel's first 25 m are a concrete box (tools/citygen/trenches.py, _portal), its ceiling at least 2 m over the
road. The elevation data has its bridges taken out, so where a street crosses a cut on one, or a shallow tunnel runs
close under it, the ground there is lower than that and the box stands out of it: a slab on the street. For each
such box, found by looking for them (nothing here is a list of places, but for PITS):

  - the road under the ground goes down a little, and the cut's road goes down to meet it (SINK, GRADE);
  - the ceiling and the walls' tops go just under the ground over them, and where there's no room left for a tunnel
    (the ground under the road, or close over it) there's only the road;
  - a wall closes the gap from the ceiling to the edge of the ground over the mouth.

PITS are filled first: ground that should lie level over a tunnel, but falls to its road.

NEW is a whole pack: PACK's files, and the tiles that changed written again. It mustn't be PACK.
"""
import argparse, gzip, json, os, shutil, struct, sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np, shapely
from scipy.ndimage import distance_transform_edt, minimum_filter
from scipy.spatial import cKDTree

SIZE = {"lod0": 500, "lod1": 1000}
GROUND, PATHS, STRUCTURES, PROPS, MARKINGS, LANES, BANKS = 1, 2, 3, 5, 6, 7, 20
CLEAR = 2.0      # A box's ceiling over its road, where the ground was too low for more (trenches.py).
LID = 0.2        # The ground over a ceiling.
ROOM = 1.0       # Less than this from road to ceiling: no tunnel.
SINK = 1.6       # The most a mouth's road goes down,
GRADE = 0.1      # and how steeply its cut's road goes down to it.
DRY = 0.3        # The lowest a road that can be seen goes: the rivers' level is 0.
COVER = 3.4      # Ground over a tunnel's road, further in: over the roof of a van.
REACH = 60.0     # How far in the road goes on going down.
BREAK = 0xFFFFFFFF
STEP = 0.5       # The height maps' cells.
PITS = [[(664, -1478), (690, -1480), (693, -1491), (697, -1498), (700, -1512), (692, -1530), (680, -1538),
         (668, -1530), (670, -1524), (660, -1514), (656, -1504), (654, -1494)]]  # West Drive over the 65th St Transverse.


class Tile:
    """A packed tile: [kind, positions (city meters), normals i8, uv+uv2, triangles, header] and its points."""

    def __init__(self, city, lod, i, j):
        self.lod, self.i, self.j, self.changed = lod, i, j, False
        raw = gzip.open(f"{city}/{lod}/{i}_{j}.bin").read()
        n = struct.unpack_from("<I", raw)[0]
        head, at = json.loads(raw[4:4 + n]), 4 + n
        nv, ni, s = head["nv"], head["ni"], SIZE[lod]

        def take(kind, count):
            nonlocal at
            a = np.frombuffer(raw, kind, count, at)
            at += a.nbytes
            return a
        q = np.stack([take("<u2", nv) for _ in range(3)], 1)
        nor = take("i1", nv * 2).reshape(-1, 2)
        uv = np.stack([take("<f4", nv) for _ in range(4)], 1)
        index = take("<u2", ni)
        at += 2 * (ni % 2)
        self.off, self.chunks, self.points = np.array([i * s, 0.0, j * s]), [], []
        v = t = 0
        for c in head["chunks"]:
            a = slice(v, v + c["nv"])
            self.chunks.append([c["k"], q[a] * c["s"] + c["o"] + self.off, nor[a], uv[a],
                                index[t:t + c["ni"]].reshape(-1, 3).astype(np.int64), c, q[a], False])
            v, t = v + c["nv"], t + c["ni"]
        for p in head["points"]:
            a = take("<f4", p["n"] * 10).reshape(-1, 10).copy()
            self.points.append([p["k"], a, take("<u4", p["ni"])])

    def places(self, a):
        return a[:, :3].astype(np.float64) + self.off

    def write(self, out):
        heads, parts = [], []
        for kind, pos, nor, uv, tri, c, q, new in self.chunks:
            if new:
                p = pos - self.off
                lo, hi = p.min(0), p.max(0)
                origin, step = np.floor(lo), 1 / 256
                while (hi - origin).max() / step > 65534:
                    step *= 2
                assert len(p) < 65536
                q = np.round((p - origin) / step).astype("<u2")
                c = dict(c, o=[int(v) for v in origin], s=step, nv=len(p), ni=int(tri.size),
                         b=[round(float(v), 2) for v in (*lo, *hi)])
            heads.append(c)
            parts.append((q, nor, uv, tri.ravel().astype("<u2")))
        nv, ni = sum(h["nv"] for h in heads), sum(h["ni"] for h in heads)
        q, nor, uv, index = (np.concatenate([p[k] for p in parts]) for k in range(4))
        body = b"".join(q[:, k].tobytes() for k in range(3)) + nor.astype("i1").tobytes()
        body += b"".join(uv[:, k].astype("<f4").tobytes() for k in range(4)) + index.tobytes() + b"\0\0" * (ni % 2)
        blobs = b"".join(a.astype("<f4").tobytes() + ii.astype("<u4").tobytes() for _, a, ii in self.points)
        points = [dict(k=k, n=len(a), ni=len(ii)) for k, a, ii in self.points]
        head = json.dumps(dict(chunks=heads, nv=nv, ni=ni, points=points), separators=(",", ":")).encode()
        head += b" " * (-len(head) % 4)
        with open(f"{out}/{self.lod}/{self.i}_{self.j}.bin", "wb") as f:
            f.write(gzip.compress(struct.pack("<I", len(head)) + head + body + blobs, 9, mtime=0))


def near(tri, x, z, r):
    lo, hi = tri.min(1), tri.max(1)
    return (lo[:, 0] < x + r) & (hi[:, 0] > x - r) & (lo[:, 2] < z + r) & (hi[:, 2] > z - r)


class Heights:
    """The top of some triangles, on cells of STEP around a place; nan where there are none."""

    def __init__(self, tris, x, z, r):
        self.x, self.z, self.n = x - r, z - r, int(2 * r / STEP)
        h = np.full((self.n, self.n), -np.inf)
        for a, b, c in tris:
            d = (b[0] - a[0]) * (c[2] - a[2]) - (c[0] - a[0]) * (b[2] - a[2])
            if abs(d) < 1e-6:
                continue
            i0, j0 = ((np.minimum(np.minimum(a, b), c)[[0, 2]] - (self.x, self.z)) / STEP).astype(int).clip(0, self.n)
            i1, j1 = ((np.maximum(np.maximum(a, b), c)[[0, 2]] - (self.x, self.z)) / STEP).astype(int).clip(-1, self.n - 1)
            if i1 < i0 or j1 < j0:
                continue
            px = self.x + (np.arange(i0, i1 + 1) + 0.5) * STEP - a[0]
            pz = self.z + (np.arange(j0, j1 + 1)[:, None] + 0.5) * STEP - a[2]
            s = (px * (c[2] - a[2]) - (c[0] - a[0]) * pz) / d
            t = ((b[0] - a[0]) * pz - px * (b[2] - a[2])) / d
            y = np.where((s >= -1e-6) & (t >= -1e-6) & (s + t <= 1 + 1e-6), a[1] + s * (b[1] - a[1]) + t * (c[1] - a[1]), -np.inf)
            part = h[j0:j1 + 1, i0:i1 + 1]
            np.maximum(part, y, out=part)
        self.h = np.where(np.isfinite(h), h, np.nan)

    def cells(self, xz):
        i = ((np.asarray(xz) - (self.x, self.z)) / STEP).astype(int).clip(0, self.n - 1)
        return i[..., 1], i[..., 0]

    def at(self, xz):
        return self.h[self.cells(xz)]

    def filled(self):
        """Its holes given the height of the nearest cell that has one."""
        full = object.__new__(Heights)
        full.x, full.z, full.n = self.x, self.z, self.n
        full.h = self.h[tuple(distance_transform_edt(np.isnan(self.h), return_distances=False, return_indices=True))]
        return full


class City:
    def __init__(self, city):
        self.city, self.tiles = city, {}
        index = json.load(open(f"{city}/index.json"))
        self.names = {lod: {tuple(t) for t in index[lod]["tiles"]} for lod in SIZE}

    def tile(self, lod, i, j):
        if (lod, i, j) not in self.tiles:
            self.tiles[lod, i, j] = Tile(self.city, lod, i, j)
        return self.tiles[lod, i, j]

    def around(self, lod, x, z, r):
        s = SIZE[lod]
        for i in range(int((x - r) // s), int((x + r) // s) + 1):
            for j in range(int((z - r) // s), int((z + r) // s) + 1):
                if (i, j) in self.names[lod]:
                    yield self.tile(lod, i, j)

    def triangles(self, lod, kind, x, z, r):
        out = [np.zeros((0, 3, 3))]
        for tile in self.around(lod, x, z, r):
            for c in tile.chunks:
                if c[0] == kind:
                    t = c[1][c[4]]
                    out.append(t[near(t, x, z, r)])
        return np.concatenate(out)

    def lanes(self, x, z, r):
        """The lanes there, as points a meter apart."""
        out = [np.zeros((0, 3))]
        for tile in self.around("lod0", x, z, r):
            for kind, a, ii in tile.points:
                if kind == LANES and len(ii):
                    # (Each lane's points in turn, a BREAK between lanes.)
                    p, ii = tile.places(a), ii.astype(np.int64)
                    joined = (ii[:-1] != BREAK) & (ii[1:] != BREAK)
                    for a0, b0 in np.stack([p[ii[:-1][joined]], p[ii[1:][joined]]], 1):
                        if max(abs(a0[0] - x), abs(a0[2] - z)) < r:
                            n = max(2, int(np.linalg.norm(b0 - a0)) + 1)
                            out.append(a0 + (b0 - a0) * np.linspace(0, 1, n)[:, None])
        return np.concatenate(out)


def split(chunk, wanted, longest):
    """Every edge longer than `longest` with its middle where `wanted` says, halved until there are none. (Decided by
    the edge alone, so that the triangles either side of it stay joined, in another chunk or tile too.)"""
    kind, pos, nor, uv, tri = chunk[:5]
    done = False
    for _ in range(8):
        e = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
        a, b = pos[e[:, 0]], pos[e[:, 1]]
        cut = np.linalg.norm(a - b, axis=1) > longest
        cut[cut] = wanted(((a + b) / 2)[cut])
        if not cut.any():
            break
        done = True
        pairs, which = np.unique(np.sort(e[cut], 1), axis=0, return_inverse=True)
        mid = np.full(len(e), -1)
        mid[cut] = len(pos) + which.ravel()
        pos = np.concatenate([pos, pos[pairs].mean(1)])
        uv = np.concatenate([uv, uv[pairs].mean(1).astype(uv.dtype)])
        uv[-len(pairs):, 2:] = uv[pairs[:, 0], 2:]
        nor = np.concatenate([nor, nor[pairs[:, 0]]])
        m = mid.reshape(3, -1).T
        out = [tri[(m < 0).all(1)]]
        for t, h in zip(tri[(m >= 0).any(1)], m[(m >= 0).any(1)]):
            k = int((h >= 0).sum())
            if k == 3:
                out.append(np.array([[t[0], h[0], h[2]], [h[0], t[1], h[1]], [h[2], h[1], t[2]], [h[0], h[1], h[2]]]))
                continue
            r = int(np.argmax(h >= 0)) if k == 1 else (int(np.argmax(h < 0)) + 1) % 3
            t, h = np.roll(t, -r), np.roll(h, -r)
            if k == 1:
                out.append(np.array([[t[0], h[0], t[2]], [h[0], t[1], t[2]]]))
            else:
                out.append(np.array([[h[0], t[1], h[1]], [t[0], h[0], h[1]], [t[0], h[1], t[2]]]))
        tri = np.concatenate(out)
    if done:
        chunk[1:5] = pos, nor, uv, tri
        chunk[7] = True


def fill(city, corners):
    """The ground in a pit made as smooth as a sheet stretched over its rim, and what stands on it lifted along."""
    pit = shapely.Polygon(corners)
    x, z = pit.centroid.coords[0]
    r = 60.0
    ground = Heights(city.triangles("lod0", GROUND, x, z, r), x, z, r)
    full = ground.filled().h
    c = x - r + (np.arange(ground.n) + 0.5) * STEP
    inside = shapely.contains_xy(pit, *np.meshgrid(c, c - x + z)) & np.isfinite(ground.h)
    new = full.copy()
    for _ in range(6000):
        around = (np.roll(new, 1, 0) + np.roll(new, -1, 0) + np.roll(new, 1, 1) + np.roll(new, -1, 1)) / 4
        new[inside] = around[inside]
    lift = np.maximum(new - full, 0)

    def raised(p):
        j, i = ground.cells(p[:, [0, 2]])
        # (Banks and markings lie on the ground; the road through the tunnel stays.)
        return np.where((p[:, 1] > full[j, i] - 0.8) & shapely.contains_xy(pit, p[:, 0], p[:, 2]), lift[j, i], 0)
    for lod in SIZE:
        for tile in list(city.around(lod, x, z, r)):
            for chunk in tile.chunks:
                if chunk[0] in (GROUND, MARKINGS, BANKS) and near(chunk[1][chunk[4]], x, z, r).any():
                    split(chunk, lambda m: shapely.dwithin(pit, shapely.points(m[:, [0, 2]]), 2.0), 2.0)
                    up = raised(chunk[1])
                    if (up > 0.01).any():
                        chunk[1] = chunk[1] + np.outer(up, (0, 1, 0))
                        chunk[7] = tile.changed = True
            for kind, a, _ in tile.points:
                if len(a):
                    up = raised(tile.places(a))
                    if (up > 0.01).any():
                        a[:, 1] += up
                        tile.changed = True
    print(f"pit at {x:.0f}, {z:.0f}: up to {lift.max():.1f} m deeper than the ground round it")


def ceilings(job):
    """The undersides in a tile that have a road CLEAR under them, all of one height: (x, z, height)."""
    city, i, j = job
    out = []
    for c in Tile(city, "lod0", i, j).chunks:
        if c[0] == STRUCTURES:
            t = c[1][c[4]]
            up = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])[:, 1]
            level = (np.ptp(t[:, :, 1], 1) < 0.02) & (np.abs(up) > 0.2)
            out.append(t[level & (up > 0)])   # (Clockwise from above is up: these face down.)
    t = np.concatenate(out) if out else np.zeros((0, 3, 3))
    left = {}
    for q in t:
        left.setdefault(round(q[:, 1].mean() * 50), []).append(shapely.Polygon(q[:, [0, 2]]).buffer(0.15))
    return [(p, y / 50) for y, all_ in left.items() for p in shapely.get_parts(shapely.union_all(all_))]


def boxes(city):
    """Tunnels' boxes at their lowest: {poly, ceiling, road, mouth (its middle), out (away from it), width}."""
    with ProcessPoolExecutor() as pool:
        found = [f for fs in pool.map(ceilings, [(city.city, i, j) for i, j in sorted(city.names["lod0"])], chunksize=4) for f in fs]
    # One across two tiles is one box.
    by = {}
    for p, y in found:
        by.setdefault(round(y * 10), []).append((p, y))
    pieces = [(q, max((p.area, y) for p, y in ps if p.intersects(q))[1])
              for ps in by.values() for q in shapely.get_parts(shapely.union_all([p for p, _ in ps]))]
    # Two carriageways' boxes side by side share the cut's road, and go down as one.
    whole = []
    for poly, y in sorted((p for p in pieces if p[0].area > 20), key=lambda p: -p[0].area):
        for k, (other, high) in enumerate(whole):
            if abs(high - y) < 0.3 and poly.distance(other) < 4 and abs(poly.area - other.area) < 10:
                whole[k] = (shapely.MultiPolygon([*shapely.get_parts(other), poly]), max(high, y))
                break
        else:
            whole.append((poly, y))
    for poly, y in whole:
        if poly.area < 20:
            continue
        x, z = poly.centroid.coords[0]
        r = 45.0
        t = city.triangles("lod0", STRUCTURES, x, z, r)
        up = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])[:, 1]
        level = (np.ptp(t[:, :, 1], 1) < 1.2) & (up < -0.02) & (t.mean(1)[:, 1] < y - 1.2) & (t.mean(1)[:, 1] > y - 4)
        floor = Heights(t[level], x, z, r)
        ground = Heights(city.triangles("lod0", GROUND, x, z, r), x, z, r)
        c = x - r + (np.arange(floor.n) + 0.5) * STEP
        inside = shapely.contains_xy(poly.buffer(-0.4), *np.meshgrid(c, c - x + z))
        road = np.nanmedian(floor.h[inside]) if np.isfinite(floor.h[inside]).any() else np.nan
        if not abs(y - road - CLEAR) < 0.08:
            continue
        over = np.nanmax(np.where(inside, y - ground.h, -np.inf)) if inside.any() else -np.inf
        if np.isnan(ground.h[inside]).mean() > 0.5:
            over = CLEAR
        # (A bridge's lower deck has no walls that stand in the ground beside it.)
        foot = t.reshape(-1, 3)
        foot = foot[np.abs(foot[:, 1] - road + 0.5) < 0.03]
        foot = foot[shapely.dwithin(poly.boundary, shapely.points(foot[:, [0, 2]]), 0.4)] if len(foot) else foot
        if over < 0.02 or len(foot) < 8:
            continue
        # Its mouth: the end with road going on past it and no ground over that.
        q = np.array(shapely.minimum_rotated_rectangle(poly).exterior.coords)[:4]
        best = None
        for k in range(4):
            a, b = q[k], q[(k + 1) % 4]
            out = np.array([b[1] - a[1], a[0] - b[0]]) / np.linalg.norm(b - a)
            out *= np.sign(out @ ((a + b) / 2 - q.mean(0)))
            ahead = np.concatenate([a + (b - a) * np.linspace(0.1, 0.9, 9)[:, None] + out * d for d in (2, 4, 6)])
            score = np.isfinite(floor.at(ahead)).mean() - 0.5 * np.isfinite(ground.at(ahead)).mean()
            if best is None or score > best[0]:
                best = (score, a, b, out)
        yield dict(poly=poly, ceiling=y, road=road, over=over, a=best[1], b=best[2], out=best[3], x=x, z=z, open=best[0] > 0.3)


def mend(city, box):
    poly, x, z, road, out = box["poly"], box["x"], box["z"], box["road"], box["out"]
    r = 110.0
    ground = Heights(city.triangles("lod0", GROUND, x, z, r), x, z, r)
    full = ground.filled()
    low = object.__new__(Heights)
    low.x, low.z, low.n, low.h = full.x, full.z, full.n, minimum_filter(full.h, 7)
    low.h[distance_transform_edt(np.isnan(ground.h)) > 3] = -99   # (Nothing over the tunnel at all.)
    middle = (box["a"] + box["b"]) / 2
    region = poly.buffer(0.6)
    c = x - r + (np.arange(full.n) + 0.5) * STEP
    cover = (np.where(low.h < -90, low.h, full.h) - road)[shapely.contains_xy(poly, *np.meshgrid(c, c - x + z))]
    # A road that comes up through the ground has nowhere to go down to.
    sink = float(np.clip(min(COVER - np.percentile(cover, 2), road - DRY), 0.01, SINK)) if np.percentile(cover, 5) > 0.4 else 0.0
    lanes = city.lanes(x, z, r)
    depth = full.at(lanes[:, [0, 2]]) - lanes[:, 1]
    covered = np.isfinite(ground.at(lanes[:, [0, 2]]))
    lanes, depth, covered = (v[(depth > 0.5) & (depth < 12)] for v in (lanes, depth, covered))
    # Only the road that goes on from this box, either way: its lanes, each point near the last.
    if len(lanes):
        tree = cKDTree(lanes * (1, 3, 1))
        seen = shapely.contains_xy(region, lanes[:, 0], lanes[:, 2]) & (np.abs(lanes[:, 1] - road) < 1)
        todo = list(np.flatnonzero(seen))
        while todo:
            for k in tree.query_ball_point(tree.data[todo.pop()], 3.0):
                if not seen[k]:
                    seen[k] = True
                    todo.append(k)
        lanes, depth, covered = lanes[seen], depth[seen], covered[seen]
    if not len(lanes):
        sink = 0.0
    if sink:
        tree = cKDTree(lanes[:, [0, 2]])
        open_ = lanes[~covered]
        past = (open_[:, [0, 2]] - middle) @ out
        far = np.linalg.norm(open_[:, [0, 2]] - middle, axis=1)
        other = open_[(past < -2) | (far > 60)]
        others = cKDTree(other[:, [0, 2]]) if len(other) else None

    def down(p):
        """How far the road goes down at these places."""
        xz = p[:, [0, 2]]
        if not sink:
            return np.zeros(len(p))
        d = np.maximum((xz - middle) @ out, 0)
        outside = d > 0
        away = np.where(outside, np.linalg.norm(xz - middle, axis=1), 0)
        s = np.clip(1 - away * GRADE / sink, 0, 1)
        ramp = sink * s * s * (3 - 2 * s)
        inn = np.linalg.norm(xz - middle, axis=1)
        need = np.clip(COVER - np.nan_to_num(low.at(xz) - p[:, 1], nan=COVER), 0, None)
        deep = np.minimum(sink + GRADE * inn, np.maximum(sink, need)) * np.clip((REACH + 30 - inn) / 30, 0, 1)
        if others is not None:
            deep = np.minimum(deep, GRADE * others.query(xz)[0])
        return np.where(outside, ramp, deep)

    def seen_down(p):
        """The same for what can be seen: over the water. (Cars go on down through the tunnel's floor, in the dark.)"""
        return np.minimum(down(p), max(road - DRY, 0))

    def on_road(p):
        """What lies on that road or is under it: not the walls' tops, nor the streets above."""
        far, k = tree.query(p[:, [0, 2]])
        up, over = p[:, 1] - lanes[k, 1], ground.at(p[:, [0, 2]]) - p[:, 1]
        return (far < 10) & (up > -1.2) & (up < 0.7) & ~(over < 0.35)

    def lid(p, floor):
        """The ceiling's height, or a little under the road (its own height there) where there's no tunnel."""
        top = np.minimum(floor + 5.0, low.at(p[:, [0, 2]]) - LID)
        return np.where(top - floor > ROOM, top, floor - 0.02)
    flat = lambda p: np.column_stack([p[:, 0], np.full(len(p), road), p[:, 2]])

    def wall(tile, xz, foot, top, facing):
        """A concrete wall along a line, seen from the side `facing` points to."""
        n, k = len(xz), np.arange(len(xz) - 1)
        pos = np.concatenate([np.column_stack([xz[:, 0], y, xz[:, 1]]) for y in (foot, top)])
        tri = np.concatenate([np.column_stack([k, k + 1, k + 1 + n]), np.column_stack([k, k + 1 + n, k + n])])
        # (Clockwise seen from in front, as pack_web.py's are.)
        along = xz[-1] - xz[0]
        if along[0] * facing[1] - along[1] * facing[0] < 0:
            tri = tri[:, ::-1]
        nor = np.tile(np.round(facing / np.abs(facing).sum() * 127).astype("i1"), (2 * n, 1))
        far = np.linalg.norm(xz - xz[0], axis=1)
        uv = np.column_stack([np.tile(far, 2), pos[:, 1], np.full(2 * n, 6.0), np.zeros(2 * n)]).astype("<f4")
        like = min((c for c in tile.chunks if c[0] == STRUCTURES),
                   key=lambda c: np.hypot(*(np.array(c[5]["c"]) + tile.off[[0, 2]] - middle)))
        have = len(like[1])
        like[1:5] = (np.concatenate([like[1], pos]), np.concatenate([like[2], nor]), np.concatenate([like[3], uv]),
                     np.concatenate([like[4], tri + have]))
        like[7] = tile.changed = True

    def front(tile):
        """The wall over the mouth, from the ceiling to the ground's edge, and one either side, from the box to where
        the cut's own walls begin (1 m on)."""
        a, b, wide = box["a"], box["b"], np.linalg.norm(box["b"] - box["a"])
        xz = a + (b - a) * np.linspace(0, 1, int(np.ceil(wide)) + 1)[:, None]
        p = flat(np.column_stack([xz[:, 0], xz[:, 0], xz[:, 1]]))
        foot = lid(p, road - seen_down(p))
        top = np.fmax(foot, ground.at(xz - out * 0.4))
        if (top - foot).max() < 0.05 or not box["open"]:
            return
        wall(tile, xz, foot, top, out)
        for end, other, high in ((a, b, top[0]), (b, a, top[-1])):
            side = np.array([end, end + out * 1.3])
            edge = np.array([np.nan_to_num(ground.at(end + out * d + (end - other) / wide * 0.6), nan=high) for d in (0.0, 1.3)])
            wall(tile, side, np.full(2, road - sink - 0.5), np.maximum(edge, road), (other - end) / wide)

    for lod in SIZE:
        for tile in list(city.around(lod, x, z, r)):
            for chunk in tile.chunks:
                kind = chunk[0]
                if kind not in (STRUCTURES, MARKINGS, BANKS) or not near(chunk[1][chunk[4]], x, z, r).any():
                    continue
                if kind != BANKS:
                    by_box = lambda m: (shapely.dwithin(poly, shapely.points(m[:, [0, 2]]), 0.05) & (m[:, 1] < box["ceiling"] + 0.1)
                                        & (m[:, 1] > road - 1)) | ((down(m) > 0.02) & on_road(m) if sink else False)
                    split(chunk, by_box, 3.0)
                pos = chunk[1]
                move = np.zeros(len(pos))
                if sink:
                    m = on_road(pos)
                    move[m] = -seen_down(pos[m])
                if kind == STRUCTURES:
                    # The box itself: every triangle within its outline with a corner at its ceiling.
                    t = chunk[4]
                    inside = shapely.contains_xy(region, pos[:, 0], pos[:, 2])
                    span = pos[t][:, :, 1]
                    mine = inside[t].all(1) & (span.max(1) < box["ceiling"] + 0.03) & (span.min(1) > road - 0.6)
                    v = np.unique(t[mine])
                    height = pos[v, 1]
                    upper = height > road + 0.05
                    p, floor = pos[v], road - seen_down(flat(pos[v]))
                    share = (height - road) / (box["ceiling"] - road)
                    move[v] = np.where(upper, floor + share * (lid(p, floor) - floor) - height, floor - road)
                if (np.abs(move) > 0.005).any():
                    chunk[1] = pos + np.outer(move, (0, 1, 0))
                    chunk[7] = tile.changed = True
            if lod == "lod0" and (int(middle[0] // SIZE[lod]), int(middle[1] // SIZE[lod])) == (tile.i, tile.j):
                front(tile)
            for kind, a, _ in tile.points:
                if len(a) and sink and kind in (LANES, PROPS):
                    p = tile.places(a)
                    m = on_road(p)
                    if m.any():
                        a[m, 1] -= down(p[m])
                        tile.changed = True
    print(f"box at {x:.0f}, {z:.0f}: stood {box['over']:.1f} m out; road {sink:.1f} m down", flush=True)


def main():
    args = argparse.ArgumentParser()
    args.add_argument("--city", required=True)
    args.add_argument("--out", required=True)
    args = args.parse_args()
    if os.path.realpath(args.city) == os.path.realpath(args.out):
        raise SystemExit("--out must be a folder of its own")
    city = City(args.city)
    for pit in PITS:
        fill(city, pit)
    # (The heights a later box is judged by are the pack's own, but for the pits.)
    for box in list(boxes(city)):
        mend(city, box)
    changed = [t for t in city.tiles.values() if t.changed]
    if not os.path.isdir(args.out):
        shutil.copytree(args.city, args.out)
    for tile in changed:
        tile.write(args.out)
    print(len(changed), "tiles:", " ".join(f"{t.lod}:{t.i},{t.j}" for t in changed))


if __name__ == "__main__":
    main()
