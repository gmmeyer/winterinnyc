"""Makes the walls of the sunken roads end where the ground beside them does, in a pack made by mend_tunnels.py.

    uv run --with numpy --with scipy --with shapely python tools/winter/mend_walls.py --city PACK --out NEW

The walls' tops follow a coarser ground than the one that's drawn: they stood up to 4 m over it in steps, or ended below
its edge, so that one looked under the ground. Every wall along a cut's edge now ends PARAPET over the ground at most, and
never under it. LEVELS come first: places where the elevation data heaps a slope over a road that lies open.
"""
import argparse, os, shutil
from concurrent.futures import ProcessPoolExecutor
import numpy as np, shapely
from scipy.spatial import cKDTree
import mend_tunnels as tunnels
from mend_tunnels import BANKS, City, GROUND, Heights, LANES, MARKINGS, PROPS, SIZE, STRUCTURES, split

PARAPET = 1.0
BESIDE = 1.6        # A wall belongs to a road's edge this close.
SUNK = 0.5          # A road this far under the ground beside it lies in a cut.
SLOPE = 7.0         # The ground beside a levelled road comes down to it over so many meters,
HALF = 6.0          # which begin so far from its lanes.
# The FDR Drive by East 38th Street: what to level, and where the tunnel stood that the heap made: only its floor stays.
LEVELS = [dict(about=(2165, 85), reach=95, z=(25, 140), 
               box=[(2167, 70), (2183, 81), (2165, 111), (2151, 134), (2137, 126), (2146, 108), (2143, 103), (2150, 94)])]


def level(city, place):
    """The ground under a highway's lanes laid as they run, and what stands on it with it; the tunnel's boxes gone."""
    (x, z), r = place["about"], place["reach"]
    lanes = city.lanes(x, z, r + 20)
    ground = Heights(city.triangles("lod0", GROUND, x, z, r + 20), x, z, r + 20)
    slow = np.array([False] * len(lanes))
    for tile in city.around("lod0", x, z, r + 20):
        for kind, a, index in tile.points:
            if kind == LANES:
                p = tile.places(a)
                slow |= cKDTree(p[a[:, 5] < 15][:, [0, 2]]).query(lanes[:, [0, 2]])[0] < 1.0 if (a[:, 5] < 15).any() else False
    lanes = lanes[~slow & (lanes[:, 2] > place["z"][0] - 25) & (lanes[:, 2] < place["z"][1] + 25)]
    tree = cKDTree(lanes[:, [0, 2]])

    def lowered(p):
        far, k = tree.query(p[:, [0, 2]], k=6)
        w = 1 / np.maximum(far, 0.5) ** 2
        road = (lanes[k, 1] * w).sum(1) / w.sum(1)
        share = np.clip((HALF + SLOPE - far[:, 0]) / SLOPE, 0, 1)
        share = share * share * (3 - 2 * share)
        share *= np.clip((r - np.abs(p[:, [0, 2]] - (x, z)).max(1)) / 15, 0, 1)
        share *= np.clip((p[:, 2] - place["z"][0]) / 15 + 1, 0, 1) * np.clip((place["z"][1] - p[:, 2]) / 15 + 1, 0, 1)
        up = road - ground.filled().at(p[:, [0, 2]])
        return np.where(up < 0, up * share, np.minimum(up, 1.6) * np.clip((5 - far[:, 0]) / 2.5, 0, 1) * (share > 0))
    ground_ = ground.filled()
    ground.filled = lambda: ground_
    box = shapely.Polygon(place["box"])
    for lod in SIZE:
        for tile in list(city.around(lod, x, z, r)):
            for c in tile.chunks:
                if not tunnels.near(c[1][c[4]], x, z, r).any():
                    continue
                if c[0] == BANKS:
                    # (The snow along the edge of the tunnel's mouth, now in the middle of the road.)
                    middle = c[1][c[4]].mean(1)
                    gone = shapely.contains_xy(box, middle[:, 0], middle[:, 2])
                    c[4], c[7], tile.changed = c[4][~gone], True, True
                if c[0] in (GROUND, MARKINGS, BANKS):
                    split(c, lambda m: np.abs(lowered(m)) > 0.02, 2.0)
                    move = lowered(c[1])
                elif c[0] == STRUCTURES:
                    t = c[1][c[4]]
                    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
                    middle = t.mean(1)
                    road = lanes[tree.query(middle[:, [0, 2]])[1], 1]
                    floor = (n[:, 1] < -0.8 * np.linalg.norm(n, axis=1)) & (middle[:, 1] < road + 0.6)
                    gone = shapely.contains_xy(box, middle[:, 0], middle[:, 2]) & ~floor
                    if gone.any():
                        # (The floor lies a hand under the ground, for where that has a hole.)
                        under = shapely.contains_xy(box, c[1][:, 0], c[1][:, 2]) & np.isfinite(ground.at(c[1][:, [0, 2]]))
                        c[1] = c[1] - np.outer(under * 0.1, (0, 1, 0))
                        c[4], c[7], tile.changed = c[4][~gone], True, True
                    continue
                else:
                    continue
                if (np.abs(move) > 0.01).any():
                    c[1] = c[1] + np.outer(move, (0, 1, 0))
                    c[7] = tile.changed = True
            for kind, a, _ in tile.points:
                if kind == PROPS and len(a):
                    p = tile.places(a)
                    m = np.abs(p[:, 1] - ground_.at(p[:, [0, 2]])) < 0.6
                    m[m] = (np.abs(p[m][:, [0, 2]] - (x, z)) < r).all(1)
                    if m.any():
                        a[m, 1] += lowered(p[m])
                        tile.changed = True
    print(f"level at {x}, {z}")


def rims(tris):
    """The edges only one of these triangles has, and that one's third corner."""
    v = np.round(tris.reshape(-1, 3) * 100).astype(np.int64)
    u, at = np.unique(v, axis=0, return_inverse=True)
    t = at.reshape(-1, 3)
    e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    third = np.concatenate([t[:, 2], t[:, 0], t[:, 1]])
    _, first, count = np.unique(np.sort(e, 1), axis=0, return_index=True, return_counts=True)
    m = first[count == 1]
    return u[e[m]] / 100, u[third[m]] / 100


def trim(job):
    """One tile's walls. Returns (i, j, chunks' new places by number) for what changed."""
    folder, i, j = job
    city = City(folder)
    return trimmed(city, i, j)


def trimmed(city, i, j):
    x, z, r = (i + 0.5) * 500, (j + 0.5) * 500, 262.0
    tile = city.tile("lod0", i, j)
    if not any(c[0] == STRUCTURES for c in tile.chunks):
        return None
    t = city.triangles("lod0", STRUCTURES, x, z, r)
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    lean = n[:, 1] / np.maximum(np.linalg.norm(n, axis=1), 1e-9)
    floor = t[lean < -0.8]
    if not len(floor):
        return None
    edge, third = rims(floor)
    along = edge[:, 1] - edge[:, 0]
    long = np.hypot(along[:, 0], along[:, 2])
    edge, third, along, long = (v[long > 0.2] for v in (edge, third, along, long))
    # Points along the rims, and which way is out.
    count = np.ceil(long / 0.8).astype(int)
    k = np.repeat(np.arange(len(edge)), count)
    s = np.concatenate([(np.arange(c) + 0.5) / c for c in count]) if len(count) else np.zeros(0)
    p = edge[k, 0] + along[k] * s[:, None]
    out = np.stack([-along[:, 2], along[:, 0]], 1) / long[:, None]
    out *= -np.sign(((third - edge[:, 0])[:, [0, 2]] * out).sum(1))[:, None]
    out = out[k]
    ground = Heights(city.triangles("lod0", GROUND, x, z, r), x, z, r)
    beside = np.fmax(ground.at(p[:, [0, 2]] + out * 0.6), ground.at(p[:, [0, 2]] + out * 1.1))
    open_ = np.isnan(ground.at(p[:, [0, 2]] - out * 1.2))
    # (Beside the river there's no ground, or only its bed: there a wall ends a parapet over the road.)
    roof = t[(np.abs(lean) > 0.5) & (t[:, :, 1].min(1) > floor[:, :, 1].min())]
    over = Heights(roof, x, z, r)
    under_open_sky = ~(over.at(p[:, [0, 2]] - out * 1.2) > p[:, 1] + 2)
    river = open_ & under_open_sky & ~(beside > p[:, 1] - 0.5) & ~(over.at(p[:, [0, 2]] + out * 1.2) > p[:, 1] - 1)
    beside = np.where(river, p[:, 1], beside)
    cut = open_ & np.isfinite(beside) & ((beside > p[:, 1] + SUNK) | river)
    # (Under a street's bridge, and by the edge of a road on pillars, walls end at those.)
    other = cKDTree(p[~cut][:, [0, 2]]) if (~cut).any() else None
    rim, high, low = p[cut], beside[cut], p[cut, 1]
    if not len(rim):
        return None
    if other is not None:
        near, at = other.query(rim[:, [0, 2]])
        fine = (near > 2.0) | (np.abs(p[~cut][at, 1] - rim[:, 1]) < 1.0)
        rim, high, low = rim[fine], high[fine], low[fine]
        if not len(rim):
            return None
    tree = cKDTree(rim[:, [0, 2]])
    changed = []
    for number, c in enumerate(tile.chunks):
        if c[0] != STRUCTURES:
            continue
        pos, tri = c[1], c[4]
        q = pos[tri]
        m = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])
        steep = np.abs(m[:, 1]) / np.maximum(np.linalg.norm(m, axis=1), 1e-9)
        wall = np.zeros(len(pos), bool)
        wall[tri[steep < 0.1]] = True
        far, near = tree.query(pos[:, [0, 2]], k=min(3, len(rim)))
        far, near = far.reshape(len(pos), -1), near.reshape(len(pos), -1)
        close = far[:, 0] < BESIDE
        top = np.where(far < BESIDE, high[near], -99).max(1)
        road = low[near[:, 0]]
        # The parapet's cap goes with the walls' tops.
        cap = np.zeros(len(pos), bool)
        cap[tri[steep > 0.8]] = True
        mine = close & (wall | cap) & (pos[:, 1] > road + SUNK)
        new = pos[:, 1].copy()
        tall = mine & (new > top + PARAPET + 0.15)
        new[tall] = top[tall] + PARAPET
        # The upper end of a wall along the edge (not of one across the road) that stops under the ground's.
        middle = q.mean(1)[:, [0, 2]]
        off = m[:, [0, 2]] / np.maximum(np.linalg.norm(m, axis=1), 1e-9)[:, None]
        higher = np.fmax(ground.at(middle + off), ground.at(middle - off)) > road[tri].max(1) + SUNK
        across = np.zeros(len(pos), bool)
        across[tri[(steep < 0.1) & ~higher]] = True
        key = np.round(pos[:, [0, 2]] * 20).astype(np.int64)
        _, spot = np.unique(key, axis=0, return_inverse=True)
        highest = np.full(spot.max() + 1, -np.inf)
        np.maximum.at(highest, spot.ravel(), np.where(wall, pos[:, 1], -np.inf))
        short = close & wall & ~across & (pos[:, 1] > road + 0.05) & (pos[:, 1] > highest[spot.ravel()] - 0.05) & (new < top - 0.05) & (new > top - 6)
        new[short] = top[short] + 0.05
        if (np.abs(new - pos[:, 1]) > 0.02).any():
            changed.append((number, new))
    return (i, j, changed) if changed else None


def main():
    args = argparse.ArgumentParser()
    args.add_argument("--city", required=True)
    args.add_argument("--out", required=True)
    args = args.parse_args()
    if os.path.realpath(args.city) == os.path.realpath(args.out):
        raise SystemExit("--out must be a folder of its own")
    city = City(args.city)
    for place in LEVELS:
        level(city, place)
    if not os.path.isdir(args.out):
        shutil.copytree(args.city, args.out)
    done = {(t.lod, t.i, t.j) for t in city.tiles.values() if t.changed}
    for t in city.tiles.values():
        if t.changed:
            t.write(args.out)
    city = City(args.out)
    with ProcessPoolExecutor() as pool:
        found = [f for f in pool.map(trim, [(args.out, i, j) for i, j in sorted(city.names["lod0"])], chunksize=2) if f]
    for i, j, chunks in found:
        tile = city.tile("lod0", i, j)
        for number, y in chunks:
            tile.chunks[number][1] = np.column_stack([tile.chunks[number][1][:, 0], y, tile.chunks[number][1][:, 2]])
            tile.chunks[number][7] = True
        tile.write(args.out)
        done.add(("lod0", i, j))
    print(len(done), "tiles:", " ".join(f"{lod}:{i},{j}" for lod, i, j in sorted(done)))


if __name__ == "__main__":
    main()
