"""Puts the cars' lanes on the road, or well under the ground, in a pack made by mend_tunnels.py.

    uv run --with numpy --with scipy --with shapely python tools/winter/seat_lanes.py --city PACK --out NEW
    ... seat_lanes.py --city PACK --check        (counts only; exits 1 if cars would stand in a road)

The lanes' heights are the road network's, the ground's are the elevation model's, and along the rivers' highways and in
the parks they differ by up to 2 m: cars drove along waist-deep in the asphalt. Every stretch of lane that runs under
the ground is one of two things:

  - too low (never deeper than SHALLOW, or a short dip that comes up again with nothing to go under): it goes up onto
    the ground;
  - a tunnel: away from its mouths it goes down until a bus fits (TALL), no steeper than GRADE. Only what can't be seen
    moves: near a mouth the road stays.

What's left, near mouths and where the data has a lane dive through a street with no way down, the game must know: each
lane point but a lane's first (whose numbers are the lane's own) has in its last number the ground over it, as
-(meters). traffic.blood keeps tall vehicles off such lanes and draws no car that would stick out of the ground.
"""
import argparse, os, shutil, sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from scipy.ndimage import maximum_filter
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components, dijkstra
from scipy.spatial import cKDTree
from mend_tunnels import BREAK, City, GROUND, Heights, LANES, STRUCTURES, Tile

COVERED = 0.12    # Less ground than this over a lane is snow.
SHALLOW = 2.3     # No tunnel's ceiling is lower over its road,
DIP = 60.0        # nor is one shorter that begins and ends on the ground.
TALL = 3.6        # Room for a bus.
GRADE = 0.08
LONG = 40.0       # A tunnel's lane this long at less than SHALLOW is a lane too low that leads to one.
BLEND = 25.0
STEP = 1.0        # Lanes are looked at so often (m),
KEEP = 4.0        # and those that change have a point so often.
WIDE = 250.0
LEFT = 1000        # Meters of lane in all the city that may stay too low: the last ones into tunnels, where the game hides cars.


def sampled(job):
    """A tile's lanes, a point every STEP: [(row of the first point, place, ground over it, floor of a structure there)]."""
    folder, i, j = job
    city = City(folder)
    x, z = (i + 0.5) * 500, (j + 0.5) * 500
    lanes = []
    for kind, a, index in city.tile("lod0", i, j).points:
        if kind == LANES:
            p = city.tile("lod0", i, j).places(a)
            for part in split(index):
                q = p[part]
                d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
                s = np.linspace(0, d[-1], max(2, int(d[-1] / STEP) + 1))
                lanes.append((a[part[0]], np.stack([np.interp(s, d, q[:, k]) for k in range(3)], 1), s))
    if not lanes:
        return []
    at = np.concatenate([p for _, p, _ in lanes])
    r = max(np.abs(at[:, 0] - x).max(), np.abs(at[:, 2] - z).max(), WIDE) + 3
    ground = Heights(city.triangles("lod0", GROUND, x, z, r), x, z, r).at(at[:, [0, 2]]) - at[:, 1]
    floor = np.abs(Heights(city.triangles("lod0", STRUCTURES, x, z, r), x, z, r).at(at[:, [0, 2]]) - at[:, 1]) < 0.3
    cuts = np.cumsum([len(p) for _, p, _ in lanes])[:-1]
    return [(i, j, k, row, p, s, g, f) for k, ((row, p, s), g, f) in enumerate(zip(lanes, np.split(ground, cuts), np.split(floor, cuts)))]


def split(index):
    index = index.astype(np.int64)
    return [p for p in (q[q != BREAK] for q in np.split(index, np.flatnonzero(index == BREAK))) if len(p) > 1]


def stretches(mask):
    e = np.flatnonzero(np.diff(np.concatenate([[0], mask.astype(int), [0]])))
    return list(zip(e[::2], e[1::2]))


def seat(lanes):
    """How far each point of each lane goes up. lanes: [(row, place, along, ground over, floor)]."""
    first = np.concatenate([[0], np.cumsum([len(l[1]) for l in lanes])])
    place, over = np.concatenate([l[1] for l in lanes]), np.concatenate([l[3] for l in lanes])
    floor = np.concatenate([l[4] for l in lanes])
    covered = np.nan_to_num(over, nan=-9) > COVERED
    # The lanes as a graph: along each, and from each one's end to the starts that follow at its node.
    a = np.concatenate([np.arange(f, t - 1) for f, t in zip(first[:-1], first[1:])])
    edges = [np.stack([a, a + 1])]
    starts, ends = {}, {}
    for k, l in enumerate(lanes):
        starts.setdefault(int(l[0][3]), []).append(first[k])
        ends.setdefault(int(l[0][4]), []).append(first[k + 1] - 1)
    joins = np.array([(e, s) for n, es in ends.items() for e in es for s in starts.get(n, [])
                      if np.hypot(*(place[e] - place[s])[[0, 2]]) < 25 and abs(place[e, 1] - place[s, 1]) < 2], int).reshape(-1, 2)
    edges = np.concatenate([edges[0], joins.T], 1)
    far = np.maximum(np.linalg.norm(place[edges[0]] - place[edges[1]], axis=1), 0.01)
    n = len(place)
    both = covered[edges].all(0)
    _, run = connected_components(coo_matrix((np.ones(both.sum()), edges[:, both]), shape=(n, n)), directed=False)
    up = np.zeros(n)
    tunnel = np.zeros(n, bool)
    on_ground = np.abs(np.nan_to_num(over, nan=9)) < 0.5
    streets = cKDTree(place[on_ground][:, [0, 2]])
    deep = np.flatnonzero(covered & (over > SHALLOW))
    crossed = np.zeros(n, bool)
    crossed[deep] = streets.query(place[deep][:, [0, 2]])[0] < 3   # (Another street runs over it.)
    leaves = np.zeros(n, bool)      # The last covered point before an opening.
    for u, v in (edges, edges[::-1]):
        leaves[u[covered[u] & ~covered[v] & ~on_ground[v]]] = True
    order = np.argsort(run, kind="stable")
    order = order[covered[order]]
    for part in np.split(order, np.flatnonzero(np.diff(run[order])) + 1):
        if not len(part):
            continue
        d = over[part]
        size = max(np.ptp(place[part, 0]), np.ptp(place[part, 2]))
        dip = size < DIP and not leaves[part].any() and not crossed[part].any()
        if np.percentile(d, 95) < SHALLOW or dip:
            up[part] = d
        else:
            tunnel[part] = True
    # A long shallow way into a tunnel goes up too, but for its last BLEND meters.
    for f, t in zip(first[:-1], first[1:]):
        for b, e in stretches(tunnel[f:t] & (over[f:t] < SHALLOW)):
            b, e = b + f, e + f
            if (e - b) * STEP < LONG or leaves[b:e].any():
                continue
            k = np.arange(b, e)
            edge = np.full(e - b, 1e9)
            if e < t and tunnel[e] or e == t and over[e - 1] > 1:
                edge = np.minimum(edge, e - k)
            if b > f and tunnel[b - 1] or b == f and over[b] > 1:
                edge = np.minimum(edge, k - b + 1)
            up[b:e] = over[b:e] * np.clip(edge * STEP / BLEND, 0, 1)
            tunnel[b:e] = up[b:e] < 0.01
    # Down where there's a tunnel, as far as it's from the last place that can be seen.
    inside = tunnel & ~floor
    graph = coo_matrix((far, edges), shape=(n + 1, n + 1)).tocsr()
    graph = graph + graph.T
    seen = np.flatnonzero(~inside)
    near = np.unique(np.concatenate([edges[0][inside[edges[1]] & ~inside[edges[0]]], edges[1][inside[edges[0]] & ~inside[edges[1]]]]))
    away = dijkstra(graph, indices=near, min_only=True, limit=60.0) if len(near) else np.full(n + 1, np.inf)
    away[seen] = 0
    want = np.where(inside, np.clip(TALL - over, 0, None), 0)
    up -= np.minimum(np.nan_to_num(want), GRADE * np.minimum(away[:n], 1e3))
    return np.split(up, first[1:-1])


def sunk(lanes):
    """Meters of lane where a car would stand in the ground with its roof out of it."""
    over = np.concatenate([l[3] for l in lanes])
    return int(((over > 0.3) & (over < 1.9)).sum()), int(((over > 0.3) & (over < 3.3)).sum())


def main():
    args = argparse.ArgumentParser()
    args.add_argument("--city", required=True)
    args.add_argument("--out")
    args.add_argument("--check", action="store_true")
    args = args.parse_args()
    if not args.check and (not args.out or os.path.realpath(args.city) == os.path.realpath(args.out)):
        raise SystemExit("--out must be a folder of its own")
    city = City(args.city)
    with ProcessPoolExecutor() as pool:
        lanes = [l for part in pool.map(sampled, [(args.city, i, j) for i, j in sorted(city.names["lod0"])], chunksize=2) for l in part]
    keys, lanes = [l[:3] for l in lanes], [l[3:] for l in lanes]
    ups = seat(lanes)
    print("cars in the ground along %d m of lanes, buses along %d m" % sunk(lanes))
    after = [(row, p + np.outer(up, (0, 1, 0)), s, over - up, f) for (row, p, s, over, f), up in zip(lanes, ups)]
    low = np.concatenate([u > 0.3 for u in ups]).sum()
    if args.check:
        print(low, "m of lanes lie too low")
        return int(low > LEFT)
    print("then: along %d m, buses along %d m" % sunk(after))
    if not os.path.isdir(args.out):
        shutil.copytree(args.city, args.out)
    by = {}
    for (i, j, k), lane, up in zip(keys, after, ups):
        by.setdefault((i, j), []).append((k, lane, up))
    changed = []
    for (i, j), found in by.items():
        if not any((np.abs(up) > 0.03).any() or (np.nan_to_num(l[3]) > 0.3).any() for _, l, up in found):
            continue
        tile = Tile(args.city, "lod0", i, j)
        block = next(b for b in tile.points if b[0] == LANES)
        parts = split(block[2])
        rows, index = [], []
        for k, (row, p, s, over, _), up in sorted(found, key=lambda f: f[0]):
            old = block[1][parts[k]]
            cover = np.where(np.nan_to_num(over) > COVERED, np.minimum(np.nan_to_num(over), 99), 0)
            if (np.abs(up) > 0.03).any() or (cover > 0).any():
                d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(tile.places(old), axis=0), axis=1))])
                near = maximum_filter((np.abs(up) > 0.03) | (cover > 0), 2 * int(KEEP) + 1)
                every = s[near][::int(KEEP)]
                at = np.unique(np.concatenate([d, every[(np.abs(every[:, None] - d).min(1) > 1.0)] if len(every) else []]))
                new = np.tile(old[0], (len(at), 1))
                for c in range(3):
                    new[:, c] = np.interp(at, d, old[:, c])
                new[:, 1] += np.interp(at, s, up)
                new[1:, 9] = -np.interp(at, s, cover)[1:]
            else:
                new = old
            first = sum(len(r) for r in rows)
            rows.append(new)
            index += [np.arange(first, first + len(new)), [BREAK]]
        block[1], block[2] = np.concatenate(rows).astype("<f4"), np.concatenate(index).astype("<u4")
        tile.write(args.out)
        changed.append((i, j))
    print(len(changed), "tiles:", " ".join(f"lod0:{i},{j}" for i, j in changed))


if __name__ == "__main__":
    sys.exit(main())
