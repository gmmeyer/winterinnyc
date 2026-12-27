"""Lays the bike share's docks and the bike racks again, on the streets as they're built.

    uv run --with numpy --with shapely --with zstandard python tools/winter/make_docks.py

The built tiles have every station as one straight line of sections through the curb's nearest point: across corners, half in the
road, through whatever stands there. This groups the sections into stations and lays each one again near where it was, on one
straight stretch of curb with room for it (or two, round a corner; or shorter, where there's no more), either in the parking
lane, the bikes' tails to the street, or on a wide sidewalk, their tails to the buildings and a clear way left to walk. Racks
get the same: by the curb, along it, clear of everything. The rules are in `RULES`; check_docks.py measures them.

Reads data/tiles/nyc/lod0 (NYC_DATA_DIR overrides data), writes data/tiles/docks (DOCKS overrides it):
    I_J.npz     `props`: the tile's props without what was taken away, with the new docks and racks; `paths`, `index`: where
                people walk (surface 2), led round the rows on sidewalks. Only the tiles that change.
    docks.json  every station's rows, every rack, and what was moved, split, shortened and taken away.
Run it before make_banks.py (which opens the snow at docks) and pack_web.py (which packs all three).

A section's numbers in the tiles: position (the middle of its posts' line, on the ground), normal = (its slope to the right, m per
m, its length, yaw: the bikes' tails point that way), uv = (0 docks, 1 the kiosk; its slope to the front), uv2 = (20, seed).
"""
import json, math, os, sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np
import shapely
import street
from street import (BASKET, BENCH, CAR, COBBLES, DOCK, FOOD, HYDRANT, LAMP, LINK, METER, NAME, NEWSSTAND, PARK, PAVEMENT, PAVERS,
                    PLANTER, POLE, RACK, ROAD, SHED, SHELTER, SIGNAL, SIZE, STAIRS, TABLE, TREES)

ROOT = os.environ.get("NYC_DATA_DIR", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data"))
SRC = os.path.join(ROOT, "tiles/nyc/lod0")
OUT = os.environ.get("DOCKS", os.path.join(ROOT, "tiles/docks"))

SECTION, KIOSK_AT, KIOSK_ROOM = 3.2, 0.6, 1.1   # a section; the kiosk past the last one's end: its middle, and all it takes (m)
# From the posts' line to the plate's edge behind them, and to the bikes' back wheels in front (props_models.blood).
BEHIND, AHEAD = 0.42, 1.50
CURB_STREET, CURB_SIDE = 0.56, 0.87             # the posts' line from the curb: out in the street, or in on the sidewalk
WALK = 2.2                                      # what's left to walk past the bikes on a sidewalk (m)
WAY_OUT = 2.0                                   # what's left behind the bikes' tails to back one out in the street (m)
RACK_CURB = 0.50                                # a rack's middle from the curb

# How far (m) from a station's rows everything else keeps: in the street, on a sidewalk; and from a rack.
RULES = {
    "corner": (3.0, 3.0, 1.5), "crosswalk": (2.0, 2.0, 1.0), "stop": (1.0, 0.0, 0.0), "lane": (1.3, 0.0, 0.0), "wall": (1.0, 0.8, 0.35),
    "path": (0.0, 0.0, 0.9), "station": (2.0, 2.0, 1.0), "car": (0.6, 0.0, 0.1), "rack": (0.5, 1.0, 0.7),
    TREES[0]: (0.35, 0.5, 0.45), TREES[1]: (0.35, 0.5, 0.45), TREES[2]: (0.35, 0.5, 0.45),
    LAMP: (0.35, 0.5, 0.45), HYDRANT: (3.0, 1.5, 1.0), SHELTER: (9.0, 2.5, 1.0), LINK: (0.5, 1.0, 0.8), BENCH: (0.5, 1.0, 0.6),
    STAIRS: (1.0, 1.8, 1.0), SIGNAL: (0.5, 1.0, 0.6), BASKET: (0.3, 0.6, 0.4), METER: (0.4, 0.8, 0.6), NEWSSTAND: (1.5, 1.8, 0.8),
    SHED: (0.3, 0.4, 0.0), TABLE: (0.6, 1.0, 0.6), PLANTER: (0.4, 0.8, 0.5), FOOD: (1.5, 2.0, 1.0), POLE: (0.35, 0.5, 0.45),
    NAME: (0.35, 0.5, 0.45),
}
IN_STREET, ON_SIDE, FOR_RACK = 0, 1, 2
STRAIGHT = 0.10        # a row's curb is this straight (m from its chord)
STEEP = 0.09           # the steepest a station may stand
FLAT = 0.035           # how far the ground under a section may be from one plane (m)
NEAR, FAR = 60.0, 130.0
RACK_FAR = 18.0
STEP = 0.25            # along the curbs
STREET_WIDE = 3.4      # this much road from the curb at least (m)
SPARE = 0.04           # between a plate and a curb that bulges toward it (m)


def grid(x, z, along, side):
    """A spot told from a crossing of Manhattan's grid (places_mesh.blood's at_offset)."""
    a = -math.radians(29.0)
    return x + math.cos(a) * along + math.sin(a) * side, z + math.cos(a) * side - math.sin(a) * along


# Where the game puts things of its own (places_data.blood, the quests): (x0, z0, x1, z1, m round that line).
KEEP = [(x, z, x, z, r) for x, z, r in [
    (597.9, -71.4, 46), (165.0, 471.5, 50), (930.9, -1086.0, 48), (-984.6, 2985.0, 12), (-980.1, 2972.2, 22), (-432.0, 2539.0, 27),
    (-191.2, 1710.3, 8), (375.0, -1160.0, 21), (316.7, 566.7, 5), (325.8, 549.6, 5),      # the rinks, trees, markets, the arch, the lions
    (3368.2, -5548.0, 8), (559.2, -2172.0, 8), (367.1, 509.2, 8), (-1619.6, 2659.8, 8), (-308.4, 4177.5, 8), (-2144.8, 5664.4, 8),  # choirs
    (469.6, -325.9, 17), (699.4, -25.9, 17), (427.9, -2758.0, 12), (655.0, -2679.4, 7),   # the show, the windows, the tree stand, home
    (519.7, -2667.9, 8), (635.4, -2689.5, 5), (574.7, -2539.3, 5), (531.8, -2470.8, 5),   # the parcels
    (-1263.7, 1501.1, 17), (3408.5, -5291.9, 9), (-1644.4, 2811.4, 6),                    # the cab, the stoop, the mitten
    (-802.5, 2677.3, 8), (-1292.4, 2736.3, 8), (-670.0, 3158.8, 8), (-1446.5, 3069.2, 8), (-1203.7, 3272.2, 8), (-825.4, 2964.0, 8),  # the carolers
    (18.5, 1046.5, 8), (-2368.0, 4985.1, 8), (-1282.1, 416.1, 8), (648.8, -2677.3, 4),    # the observation decks' doors, the neighbor's shovel
    (3620.6, -2024.0, 8), (3597.0, -1994.9, 6), (3547.5, -2020.9, 8), (3530.5, -2022.2, 8),  # Gracie Mansion's gates
    (-2145.5, 5684.4, 20), (-2113.1, 5655.0, 18), (1236.8, -1813.3, 34),                  # before the Exchange and Federal Hall; Bethesda
    # Where "Go to" sets one down (web/host/where.ts).
    (13.0, -67.0, 6), (634.0, -51.0, 6), (186.4, 492.2, 6), (632.0, 636.0, 6), (-121.0, 1441.0, 6), (-291.0, 1711.0, 6), (-968.4, 2959.0, 6),
    (-429.0, 2571.0, 6), (317.0, -1170.0, 6), (1230.2, -1792.2, 6), (905.0, -1050.0, 6), (3615.0, -2022.0, 6), (-2114.8, 5657.1, 6)]]
# Broad, Wall and Nassau Streets, closed to cars (broad.blood), with the posts across their ends.
KEEP += [(-2167.0, 5731.0, -2124.6, 5644.8, 11.0), (-2171.5, 5611.5, -2130.0, 5647.5, 7.5), (-2130.0, 5647.5, -2036.0, 5725.0, 8.0), (-2096.5, 5596.5, -2130.0, 5644.0, 8.0)]
KEEP += [(*grid(597.94, -71.36, 25.7 + 7.4 * j, 0.0), *grid(597.94, -71.36, 25.7 + 7.4 * j, 0.0), 3.5) for j in range(6)]
_WAY = [(-1604.2, 2878.9), (-1628.2, 2888.0), (-1650.0, 2896.9), (-1658.3, 2888.9), (-1672.5, 2855.7), (-1679.3, 2840.6), (-1676.9, 2838.2),
        (-1657.6, 2831.2), (-1642.6, 2825.2), (-1644.3, 2812.3)]
KEEP += [(*a, *b, 1.5) for a, b in zip(_WAY, _WAY[1:])]
# Food carts and tree sellers find their spots on the sidewalks round these crossings when the game runs: (x, z, heading).
CROSSINGS = [(116.7, 350.7, 29.2), (390.3, 501.9, 29.1), (429.2, -212.2, 28.7), (700.4, -60.5, 28.6), (973.3, -552.4, 28.9), (701.2, -702.4, 28.8),
             (461.4, -835.2, 29.0), (118.4, -383.2, 27.1), (-90.0, -407.3, 29.3), (-431.8, 776.3, 29.1), (-189.7, 910.5, 26.2), (80.6, 1060.1, 28.4),
             (524.7, 576.0, 30.1), (973.8, 725.9, 29.0), (836.7, 15.6, 29.2), (1158.3, -262.6, 29.2), (1109.2, -477.2, 29.5), (895.6, 228.5, 29.0),
             (469.3, 357.2, 28.7), (25.9, -617.1, 29.9), (-346.1, 1826.7, 28.8), (-442.8, 2577.7, 38.7), (-1038.1, 3749.3, 32.8)]


def _carts():
    out = []
    for x, z, heading in CROSSINGS:
        a = -math.radians(heading)
        for along, half in ((22.0, 1.8), (-20.0, 1.8), (-28.0, 3.0)):
            for side in (-1, 1):
                ends = [(x + math.cos(a) * side * d + math.sin(a) * along, z + math.cos(a) * along - math.sin(a) * side * d) for d in (8.0, 16.8)]
                out.append((*ends[0], *ends[1], half))
    return out


CARTS = _carts()


def keep_distance(points, spots):
    """How far points (n, 2) are outside the nearest of KEEP or CARTS."""
    k = np.array(spots, float)
    a, d = k[:, :2], k[:, 2:4] - k[:, :2]
    o = points[:, None] - a[None]
    t = np.clip((o * d[None]).sum(2) / np.maximum((d * d).sum(1), 1e-9)[None], 0, 1)
    return (np.linalg.norm(o - t[:, :, None] * d[None], axis=2) - k[None, :, 4]).min(1)


# ---- The stations as they are ----

def lines(docks):
    """Which dock sections and kiosks (n, 10; world positions) stand in one line, 3.2 m apart, the kiosk at the end: lists of rows."""
    is_kiosk = np.round(docks[:, 6]) == 1
    right, _ = street.frame(docks[:, 5])
    at = docks[:, [0, 2]]
    tree = shapely.STRtree(shapely.points(at))
    parent = np.arange(len(docks))

    def root(k):
        while parent[k] != k:
            parent[k] = parent[parent[k]]
            k = parent[k]
        return k

    a, b = tree.query(shapely.points(at), predicate="dwithin", distance=SECTION * 2.1)
    for p, q in zip(a, b):
        if p >= q or abs(math.remainder(docks[p, 5] - docks[q, 5], math.tau)) > 0.025:
            continue
        d = at[q] - at[p]
        along, across = abs(d @ right[p]), abs(d[0] * right[p][1] - d[1] * right[p][0])
        # (One or none missing between: some were left out inside buildings.)
        if across > 0.12:
            continue
        steps = [2.2, 5.4] if is_kiosk[p] != is_kiosk[q] else [] if is_kiosk[p] else [SECTION, 2 * SECTION]
        if any(abs(along - s) < 0.06 for s in steps):
            parent[root(q)] = root(p)
    groups = {}
    for k in range(len(docks)):
        groups.setdefault(root(k), []).append(k)
    return list(groups.values())


def stations(docks):
    """Groups dock sections and kiosks into the city's stations: [(sections' rows, kiosk's row or -1)] in the order of their places."""
    is_kiosk = np.round(docks[:, 6]) == 1
    right, _ = street.frame(docks[:, 5])
    at, out = docks[:, [0, 2]], []
    for g in lines(docks):
        sections = [k for k in g if not is_kiosk[k]]
        kiosks = [k for k in g if is_kiosk[k]]
        out.append((sections, kiosks[0] if kiosks else -1))
    # Rows in one line with a wider gap are one station too: the first builder left out what fell inside buildings.
    alone = [g for g in out if not g[0]]
    whole = sorted((g for g in out if g[0]), key=lambda g: g[1] < 0)
    kept = []
    for sections, kiosk in whole:
        for n, (other, k) in enumerate(kept if kiosk < 0 else ()):
            d = at[sections][:, None] - at[other][None]
            r = right[other[0]]
            if (abs(math.remainder(docks[sections[0], 5] - docks[other[0], 5], math.tau)) < 0.025 and np.abs(d[:, :, 0] * r[1] - d[:, :, 1] * r[0]).max() < 0.5
                    and np.hypot(d[:, :, 0], d[:, :, 1]).min() < 40):
                kept[n] = (sorted(other + sections), k)
                break
        else:
            kept.append((sections, kiosk))
    whole = kept
    for _, kiosk in alone:
        best = None
        for n, (sections, k) in enumerate(whole):
            d = at[sections] - at[kiosk]
            if k >= 0 or abs(math.remainder(docks[kiosk, 5] - docks[sections[0], 5], math.tau)) > 0.025:
                continue
            if np.abs(d[:, 0] * right[kiosk][1] - d[:, 1] * right[kiosk][0]).max() < 0.5 and np.hypot(*d.T).min() < 40:
                best = n
        if best is not None:
            whole[best] = (whole[best][0], kiosk)
        else:
            whole.append(([], kiosk))
    whole.sort(key=lambda g: tuple(np.round(at[(g[0] or [g[1]])].mean(0), 2)))
    return whole


# ---- What there's room for ----

class Curb:
    """One line of curb in steps of STEP, and at each step whether a slice of a row may stand there, in the street and on the sidewalk."""

    def __init__(self, scene, points, outs, center, reach):
        xz = points[:, [0, 2]]
        d = np.r_[0, np.cumsum(np.hypot(*np.diff(xz, axis=0).T))]
        self.long = d[-1]
        self.d, self.xz = d, xz
        n = max(int(self.long / STEP), 1) + 1
        self.s = np.arange(n) * STEP
        self.at = np.stack([np.interp(self.s, d, xz[:, k]) for k in (0, 1)], 1)
        self.y = np.interp(self.s, d, points[:, 1])
        ahead = np.stack([np.interp(self.s + 1.0, d, xz[:, k]) for k in (0, 1)], 1)
        back = np.stack([np.interp(self.s - 1.0, d, xz[:, k]) for k in (0, 1)], 1)
        t = ahead - back
        t /= np.maximum(np.hypot(*t.T), 1e-9)[:, None]
        self.t = t
        seg = np.clip(np.searchsorted(d, self.s, side="right") - 1, 0, len(outs) - 1)
        out = np.stack([-t[:, 1], t[:, 0]], 1)
        self.out = np.where(((out * outs[seg]).sum(1) < 0)[:, None], -out, out)
        self.near = np.hypot(*(self.at - center).T) < reach
        # A corner: where the curb has turned by more than some degrees within a little way.
        w = int(RULES["corner"][0] / STEP) + 4
        a = np.unwrap(np.arctan2(t[:, 1], t[:, 0]))
        pad = np.pad(a, w, mode="edge")
        turn = np.max([np.abs(pad[k:k + n] - a) for k in range(2 * w + 1)], axis=0)
        self.calm = (turn < math.radians(12)) & (self.s > 1.5) & (self.s < self.long - 1.5)

    def points(self, across):
        return (self.at[:, None] + self.out[:, None] * np.asarray(across)[None, :, None]).reshape(-1, 2)


def touched(points, shapes, away):
    """Which of points (n, 2) are within `away` (one number, or one for each) of any of the shapes."""
    out = np.zeros(len(points), bool)
    if len(shapes):
        out[shapely.STRtree(shapely.points(points)).query(shapes, predicate="dwithin", distance=away)[1]] = True
    return out


def near_boxes(points, boxes, away):
    return touched(points, np.array([shapely.Polygon(street.rect(*b[:5])) for b in boxes], object), away)


def slices(scene, curb, mode, boxes, taken=()):
    """Which steps of a curb a row may cover."""
    ok = curb.near & curb.calm
    if not ok.any():
        return ok
    live = np.flatnonzero(ok)
    n = len(live)
    make = lambda across: (curb.at[live][:, None] + curb.out[live][:, None] * np.asarray(across)[None, :, None]).reshape(-1, 2)
    all_ = lambda good, width: good.reshape(n, width).all(1)
    if mode == IN_STREET:
        body = np.linspace(CURB_STREET - BEHIND, CURB_STREET + AHEAD, 8)
        good = np.ones(n, bool)
        p = make(body)
        kind, y = scene.floor(p)
        good &= all_(np.isin(kind, (ROAD, COBBLES)), len(body))
        # Room to back a bike out: no column of an elevated railway, no wall.
        way = make(np.linspace(CURB_STREET + AHEAD, CURB_STREET + AHEAD + WAY_OUT, 6))
        good &= all_(~scene.walled(way, scene.floor(way)[1], 0.25), 6)
        good &= all_(~touched(p, scene.stop_shapes, RULES["stop"][0]), len(body))
        # A sidewalk behind it, a curb's height up, not a traffic island.
        behind = make([-0.4, -1.0, -1.7, -2.4])
        k2, y2 = scene.floor(behind)
        rise = y2.reshape(n, 4) - y.reshape(n, len(body))[:, :1]
        good &= all_(np.isin(k2, (PAVEMENT, PAVERS, PARK)), 4) & (rise > 0.03).all(1) & (rise < 0.5).all(1)
        good &= all_(~touched(p, scene.lane_shapes, RULES["lane"][0]), len(body))
        good &= all_(~touched(p, scene.path_shapes, 0.4), len(body))   # where people cross
    else:
        body = np.linspace(-CURB_SIDE + BEHIND, -CURB_SIDE - AHEAD, 8)
        good = np.ones(n, bool)
        p = make(body)
        kind, y = scene.floor(p)
        good &= all_(np.isin(kind, (PAVEMENT, PAVERS)), len(body))
        way = make(np.linspace(-CURB_SIDE - AHEAD, -CURB_SIDE - AHEAD - WALK, 12))
        k2, y2 = scene.floor(way)
        good &= all_(np.isin(k2, (PAVEMENT, PAVERS)), 12) & all_(~scene.walled(way, y2, 0.15, 0.1), 12)
        good &= all_(~near_boxes(way, boxes[(boxes[:, 5] != SHED) & (boxes[:, 5] != CAR)], 0.15), 12)
        good &= all_(keep_distance(p, CARTS) > 0.5, len(body))
    good &= all_(~scene.walled(p, y, RULES["wall"][mode]) & ~scene.indoors(p, y), len(body))
    # A street to stand by, not a strip of road between two sidewalks.
    strip = make(np.linspace(0.3, STREET_WIDE, 6))
    k3, y3 = scene.floor(strip)
    good &= all_(np.isin(k3, (ROAD, COBBLES)) & ~scene.walled(strip, y3, 0.3, high=2.5), 6)
    good &= all_(keep_distance(p, KEEP) > 0.0, len(body))
    good &= all_(~touched(p, scene.walk_shapes, RULES["crosswalk"][mode]), len(body))
    if len(taken):
        good &= all_(~touched(p, np.array(taken, object), RULES["station"][mode] + 0.2), len(body))
    others = boxes[boxes[:, 5] != CAR]
    good &= all_(~near_boxes(p, others, np.array([RULES[int(k)][mode] for k in others[:, 5]])), len(body))
    ok = np.zeros(len(curb.s), bool)
    ok[live] = good
    return ok


def row_at(curb, s, long, mode, center):
    """The straight row of `long` m from s on: its frame, or None where the curb bends."""
    a, b = (np.array([np.interp(v, curb.d, curb.xz[:, k]) for k in (0, 1)]) for v in (s, s + long))
    t = b - a
    size = math.hypot(*t)
    if size < long - 0.05:
        return None
    t /= size
    inside = curb.xz[(curb.d > s) & (curb.d < s + long)]
    if len(inside):
        off = (inside - a) @ np.array([-t[1], t[0]])
        if np.abs(off).max() > STRAIGHT:
            return None
    out = np.array([-t[1], t[0]])
    if out @ curb.out[min(int((s + long / 2) / STEP), len(curb.s) - 1)] < 0:
        out = -out
    front = out if mode == IN_STREET else -out
    # The way to the right of the front, as props have it: (cos yaw, -sin yaw) for a front of (sin yaw, cos yaw).
    yaw = math.atan2(front[0], front[1])
    right, _ = street.frame(yaw)
    middle = (a + b) / 2 + out * (CURB_STREET if mode == IN_STREET else -CURB_SIDE)
    return dict(x=float(middle[0]), z=float(middle[1]), yaw=yaw, right=right, long=long, mode=mode)


def plane(scene, x, z, yaw, half, behind=BEHIND, ahead=AHEAD):
    """The ground under a rectangle as a plane in its own frame: (height at its place, slope to the right, slope to the front,
    the farthest any of it is from that)."""
    right, front = street.frame(yaw)
    u, v = (g.ravel() for g in np.meshgrid(np.linspace(-half, half, 9), np.linspace(-behind, ahead, 6)))
    p = np.array([x, z]) + u[:, None] * right + v[:, None] * front
    _, y = scene.floor(p)
    if not np.isfinite(y).all():
        return None
    m = np.stack([np.ones_like(u), u, v], 1)
    fit = np.linalg.lstsq(m, y, rcond=None)[0]
    return float(fit[0]), float(fit[1]), float(fit[2]), float(np.abs(m @ fit - y).max())


def lay(scene, row, n, kiosk):
    """The props of a row: n sections and maybe the kiosk past the last, standing on the ground; None if it isn't flat enough."""
    out, right = [], row["right"]
    start = -row["long"] / 2
    for k in range(n + (1 if kiosk else 0)):
        off, half = (start + SECTION * (k + 0.5), SECTION / 2) if k < n else (start + SECTION * n + KIOSK_AT, 0.5)
        x, z = row["x"] + right[0] * off, row["z"] + right[1] * off
        found = plane(scene, x, z, row["yaw"], half, BEHIND + SPARE) if k < n else plane(scene, x, z, row["yaw"], half, BEHIND + SPARE, 0.42)
        if found is None:
            return None
        y, along, ahead, rough = found
        if rough > FLAT or math.hypot(along, ahead) > STEEP:
            return None
        out.append((x, y, z, along, SECTION if k < n else 0.6, row["yaw"], 0.0 if k < n else 1.0, ahead, float(DOCK), 0.0))
    return np.array(out)


def rows_of(curb, ok, long, mode, want):
    """Starts of all rows of `long` m whose every step is ok."""
    steps = int(math.ceil(long / STEP)) + 1
    if len(ok) < steps:
        return np.zeros(0, int)
    total = np.r_[0, np.cumsum(ok)]
    return np.flatnonzero(total[steps:] - total[:-steps] == steps)


def plan(job):
    """All the good ways to lay one station: [(cost, rows)], rows = [(mode, n, kiosk, props)]. Looks near by first."""
    ways = plan_within(job, NEAR)
    return job[0], ways if len(ways) >= 14 else plan_within(job, FAR)


def plan_within(job, most_far, taken=()):
    """The ways within so far (m), clear of the shapes other stations have taken."""
    _, x, z, n, was = job
    city = street.City(SRC)
    reach = most_far + 60
    scene = scene_at(city, x, z, reach)
    boxes = street.boxes(scene.props[~np.isin(scene.props[:, 8], (RACK, DOCK))])
    center = np.array([x, z])
    curbs = [Curb(scene, p, o, center, most_far + 40) for p, o in street.chains(scene.curbs, scene.outs)]
    curbs = [c for c in curbs if c.near.any() and c.long > 2 * SECTION]
    ok = {(k, mode): slices(scene, c, mode, boxes, taken) for k, c in enumerate(curbs) for mode in (IN_STREET, ON_SIDE)}
    cache = {}

    def singles(count, kiosk, most):
        """Rows of count sections by how far they are from where the station was, a few meters apart."""
        key = count, kiosk
        if key not in cache:
            long, found = count * SECTION + (KIOSK_ROOM if kiosk else 0.0), []
            for (k, mode), good in ok.items():
                c = curbs[k]
                for s in rows_of(c, good, long, mode, most):
                    i = min(s + int(long / 2 / STEP), len(c.s) - 1)
                    away = math.hypot(*(c.at[i] - center))
                    if away < most_far:
                        found.append((away + (0.0 if mode == was else 7.0), k, mode, float(c.s[s])))
            found.sort()
            cache[key] = found
        out, taken = [], []
        for cost, k, mode, s in cache[key]:
            if cost > most or len(out) >= 14:
                break
            if any(k == q and mode == m and abs(s - v) < 2.0 for q, m, v in taken):
                continue
            row = row_at(curbs[k], s, count * SECTION + (KIOSK_ROOM if kiosk else 0.0), mode, center)
            props = lay(scene, row, count, kiosk) if row else None
            if props is None:
                continue
            taken.append((k, mode, s))
            out.append((cost, (mode, count, kiosk, props)))
        return out

    def splits(total, most):
        out = []
        for first in range(total - 2, (total + 1) // 2 - 1, -1):
            for ca, a in singles(first, True, most)[:8]:
                for cb, b in singles(total - first, False, most)[:10]:
                    gap = np.hypot(*(a[3][:, None, [0, 2]] - b[3][None, :, [0, 2]]).reshape(-1, 2).T).min()
                    if gap < SECTION + 2.0 or gap > 45 or a[0] != b[0]:
                        continue
                    out.append((max(ca, cb) + gap * 0.3 + (total - first), [a, b]))
        out.sort(key=lambda o: o[0])
        return out[:14]

    ways, tier = [], 0.0
    for kind, most in (("one", NEAR), ("two", NEAR), ("one", FAR), ("two", FAR)):
        found = [(c, [r]) for c, r in singles(n, True, most)] if kind == "one" else splits(n, most) if n >= 4 else []
        ways += [(tier + c, r) for c, r in found]
        tier += 1000.0
        if len(ways) >= 14 or tier > 1500 and most_far == NEAR:
            break
    if len(ways) < 14 and most_far == FAR:
        for fewer in range(n - 1, 0 if n < 3 else 1, -1):
            found = [(c, [r]) for c, r in singles(fewer, True, FAR)] + (splits(fewer, FAR) if fewer >= 4 else [])
            ways += [(tier + c, r) for c, r in found]
            tier += 1000.0
            if len(ways) >= 20:
                break
    return ways


def scene_at(city, x, z, reach):
    s = street.Scene(city.round(x, z, reach), x, z, reach)
    s.walk_shapes = shapely.polygons(s.walks[:, :, [0, 2]]) if len(s.walks) else np.zeros(0, object)
    s.stop_shapes = shapely.polygons(s.stops[:, :, [0, 2]]) if len(s.stops) else np.zeros(0, object)
    s.lane_shapes = shapely.linestrings(s.lanes[:, :, [0, 2]]) if len(s.lanes) else np.zeros(0, object)
    s.path_shapes = shapely.linestrings(s.paths[:, :, [0, 2]]) if len(s.paths) else np.zeros(0, object)
    s.walk_tree = shapely.STRtree(shapely.polygons(s.walks[:, :, [0, 2]])) if len(s.walks) else None
    return s


def outline(rows):
    """What a station's rows take up on the ground, as one shape."""
    return shapely.union_all([shapely.polygons(street.rect(p[0], p[2], p[5], SECTION / 2 if p[6] < 0.5 else 0.5, (BEHIND + AHEAD) / 2, (AHEAD - BEHIND) / 2))
                              for _, _, _, props in rows for p in props])


# ---- Racks ----

def racks(job):
    """Where every rack of a tile goes: [(its place in the tile, new numbers or None)]."""
    (i, j), rows, blocked = job
    if not len(rows):
        return i, j, []
    city = street.City(SRC)
    out, laid = [], []
    x, z = (i + 0.5) * SIZE, (j + 0.5) * SIZE
    scene = scene_at(city, x, z, SIZE / 2 + 40)
    boxes = street.boxes(scene.props[~np.isin(scene.props[:, 8], (RACK, DOCK))])
    room = np.array([RULES["car" if k == CAR else int(k)][FOR_RACK] for k in boxes[:, 5]])
    curbs = [Curb(scene, p, o, np.array([x, z]), 1e9) for p, o in street.chains(scene.curbs, scene.outs)]
    curbs = [c for c in curbs if c.long > 3.0]
    of = np.concatenate([np.full(len(c.s), k) for k, c in enumerate(curbs)]) if curbs else np.zeros(0, int)
    spots = np.concatenate([c.at - c.out * RACK_CURB for c in curbs]) if curbs else np.zeros((0, 2))
    ways = np.concatenate([c.out for c in curbs]) if curbs else np.zeros((0, 2))
    tops = np.concatenate([c.y for c in curbs]) if curbs else np.zeros(0)
    calm = np.concatenate([c.calm for c in curbs]) if curbs else np.zeros(0, bool)
    tree = shapely.STRtree(shapely.points(spots))
    curb_shapes = shapely.linestrings(scene.curbs[:, :, [0, 2]]) if len(scene.curbs) else np.zeros(0, object)
    curb_tree = shapely.STRtree(curb_shapes)
    laid_tree = shapely.STRtree(blocked) if len(blocked) else None

    def fits(p, yaw, half, by_curb):
        """The height a rack stands at, or None."""
        right, front = street.frame(yaw)
        along = np.linspace(-half, half, 9)
        at = np.concatenate([p + along[:, None] * right, p + along[:, None] * right - front * (0.35 if by_curb else 0.2), p + along[:, None] * right + front * 0.2])
        kind, y = scene.floor(at)
        if not np.isin(kind, (PAVEMENT, PAVERS)).all():
            return None
        m = np.stack([np.ones(9), along], 1)
        fit = np.linalg.lstsq(m, y[:9], rcond=None)[0]
        if by_curb:
            # As far from the curb at both ends.
            ends = [shapely.distance(curb_shapes[curb_tree.query(shapely.Point(q), predicate="dwithin", distance=2.0)], shapely.Point(q)) for q in at[[0, 8]]]
            if not all(len(e) and abs(e.min() - RACK_CURB) < 0.07 for e in ends):
                return None
        if np.abs(m @ fit - y[:9]).max() > 0.02 or abs(fit[1]) > 0.15:
            return None
        road = np.linspace(RACK_CURB + 0.3, RACK_CURB + STREET_WIDE, 10)
        if by_curb:
            strip = np.concatenate([p + right * u + front * road[:, None] for u in (-0.45, 0.0, 0.45)])
            k3, y3 = scene.floor(strip)
            if not np.isin(k3, (ROAD, COBBLES)).all() or scene.walled(strip, y3, 0.3, high=2.5).any():
                return None
        if scene.indoors(at, y).any() or scene.walled(at, y, RULES["wall"][FOR_RACK], 0.1).any() or keep_distance(at[:9], KEEP).min() < 0 or keep_distance(at[:9], CARTS).min() < 0:
            return None
        close = np.hypot(boxes[:, 0] - p[0], boxes[:, 1] - p[1]) < 12
        if close.any() and (street.box_distance(at[:9], boxes[close]) < room[close][None]).any():
            return None
        if scene.walk_tree is not None and len(scene.walk_tree.query(shapely.points(at[:9]), predicate="dwithin", distance=RULES["crosswalk"][FOR_RACK])[0]):
            return None
        if laid_tree is not None and len(laid_tree.query(shapely.points(at[:9]), predicate="dwithin", distance=RULES["station"][FOR_RACK])[0]):
            return None
        for q in laid:
            if abs(q[0] - p[0]) + abs(q[1] - p[1]) < 5:
                # End to end along the curb a bike's length has to fit past each; side by side they want elbow room.
                if street.box_distance(at[:9], np.array([[q[0], q[1], q[2], q[3], 0.05, 0]])).min() < RULES["rack"][FOR_RACK]:
                    return None
        return float(fit[0]), float(fit[1])

    order = np.lexsort((rows[:, 2], rows[:, 0]))
    for q in order:
        r = rows[q]
        p, half = r[[0, 2]], 0.45 if round(r[6]) == 0 else 0.6
        near = tree.query(shapely.points(p), predicate="dwithin", distance=RACK_FAR) if len(spots) else np.zeros(0, int)
        by_curb = len(near) and np.hypot(*(spots[near] - p).T).min() < 2.2
        near = near[calm[near]]
        away = np.hypot(*(spots[near] - p).T)
        near, away = near[np.argsort(away, kind="stable")], np.sort(away)
        new = None
        # On a plaza or deep in a sidewalk, where nobody's in the way, it stays.
        if not by_curb:
            stand = fits(p, r[5], half, 0)
            if stand is not None and (not len(scene.paths) or street.segment_distance(p[None], scene.paths)[0] > RULES["path"][FOR_RACK] + 0.6):
                new = (p[0], p[1], r[5], *stand)
        for k, d in zip(near[::2], away[::2]):
            if new is not None:
                break
            yaw = math.atan2(ways[k][0], ways[k][1])
            stand = fits(spots[k], yaw, half, 1)
            # (Here and there a curb stands well over the sidewalk behind it, and its snow would bury a rack.)
            if stand is not None and abs(tops[k] - stand[0]) < 0.08 and street.segment_distance(spots[k][None], scene.paths)[0] > RULES["path"][FOR_RACK]:
                new = (spots[k][0], spots[k][1], yaw, *stand)
        if new is None:
            out.append((int(r[10]), None))
            continue
        laid.append((new[0], new[1], new[2], half))
        out.append((int(r[10]), (new[0], new[3], new[1], new[4], r[4], new[2], r[6], 0.0, r[8], r[9])))
    return i, j, out


# ---- Where people walk ----

def lead_round(tile, rows):
    """The tile's walking lines (points, indices), bent round the sidewalk rows given as shapes. None if none is touched."""
    points, index = tile
    if not len(index) or not rows:
        return None
    room = 1.25
    around = [(shape, shapely.buffer(shape, room, join_style="mitre")) for shape in rows]
    lines, now = [], []
    for v in index:
        if v == 0xffffffff:
            lines.append(now)
            now = []
        else:
            now.append(int(v))
    lines.append(now)
    touched, out = False, []
    for line in lines:
        if len(line) < 2:
            continue
        p = points[line][:, [0, 2]]
        y = points[line][:, 1]
        track = shapely.LineString(p)
        for shape, wide in around:
            if not track.intersects(wide):
                continue
            track, touched = bend(track, shape, room), True
        q = np.array(track.coords)
        d0 = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]
        where = shapely.line_locate_point(shapely.LineString(p), shapely.points(q))
        out.append(np.column_stack([q[:, 0], np.interp(where, d0, y), q[:, 1]]))
    if not touched:
        return None
    index, at = [], 0
    for q in out:
        if index:
            index.append(0xffffffff)
        index += range(at, at + len(q))
        at += len(q)
    return np.concatenate(out), np.array(index, "u4")


def bend(track, row, room):
    """The track moved to the side of a row its bikes' tails point to: round it at `room` m."""
    corners = np.array(row.minimum_rotated_rectangle.exterior.coords)[:4]
    sides = np.roll(corners, -1, 0) - corners
    long = int(np.argmax(np.hypot(*sides.T)))
    t = sides[long] / np.hypot(*sides[long])
    front = np.array([-t[1], t[0]])
    middle = corners.mean(0)
    p = np.array(track.coords)
    # The bikes' side is the one away from the curb: where the track itself mostly is.
    near = p[np.argmin(np.hypot(*(p - middle).T))]
    on = np.array(shapely.ops.nearest_points(track, shapely.Point(middle))[0].coords[0]) if len(p) else near
    if (on - middle) @ front < 0:
        front = -front
    half_long, half_deep = np.abs((corners - middle) @ t).max(), np.abs((corners - middle) @ front).max()
    fine = np.array(shapely.segmentize(track, 1.0).coords)
    along, across = (fine - middle) @ t, (fine - middle) @ front
    # A smooth way out and back over 4 m.
    k = np.clip((half_long + room + 4.0 - np.abs(along)) / 4.0, 0, 1)
    k = k * k * (3 - 2 * k)
    beside = (across > -half_deep - 0.5) & (across < half_deep + room)
    push = np.where(beside, (half_deep + room - across) * k, 0.0)
    moved = fine + push[:, None] * front
    # Keep the old corners' points and only what's needed of the new.
    return shapely.simplify(shapely.LineString(moved), 0.03)


import shapely.ops  # noqa: E402


def seed(x, z):
    return float(np.modf(abs(math.sin(x * 12.9898 + z * 78.233) * 43758.5453))[0])


# ---- All of it ----

def main():
    os.makedirs(OUT, exist_ok=True)
    for f in os.listdir(OUT):
        if f.endswith(".npz"):
            os.remove(os.path.join(OUT, f))
    names = street.City(SRC).names()
    with ProcessPoolExecutor(min(os.cpu_count() - 4, 24)) as pool:
        tiles = dict(zip(names, pool.map(props_of, names, chunksize=4)))
        docks = np.concatenate([p[p[:, 8] == DOCK] for p in tiles.values()])
        groups = stations(docks)
        jobs = []
        for k, (sections, kiosk) in enumerate(groups):
            rows = docks[sections or [kiosk]]
            jobs.append((k, float(rows[:, 0].mean()), float(rows[:, 2].mean()), max(len(sections), 1), -1))
        # Which way it stood: in the street if the ground at its middle was the street.
        was = list(pool.map(stood, jobs, chunksize=8))
        jobs = [(*job[:4], w) for job, w in zip(jobs, was)]
        found = dict(pool.map(plan, jobs, chunksize=2))
        shapes, chosen = [], {}
        # Those with the least choice go first.
        for k in sorted(found, key=lambda k: (len(found[k]) >= 14, len(found[k]), k)):
            tree = shapely.STRtree(shapes) if shapes else None
            for cost, rows in found[k]:
                shape = outline(rows)
                if tree is not None and len(tree.query(shape, predicate="dwithin", distance=RULES["station"][0])):
                    continue
                chosen[k] = cost, rows
                shapes.append(shape)
                break
        # Those that others left no room look again for what's still free.
        for k in sorted(k for k in found if k not in chosen or chosen[k][0] >= 4000.0):
            center = shapely.Point(jobs[k][1], jobs[k][2])
            others = [outline(chosen[q][1]) for q in sorted(chosen) if q != k]
            others = [q for q in others if q.distance(center) < FAR + 60]
            ways = plan_within(jobs[k], FAR, others)
            if ways and (k not in chosen or ways[0][0] < chosen[k][0]):
                chosen[k] = ways[0]
        shapes = [outline(chosen[k][1]) for k in sorted(chosen)]
        solid = np.array(shapes, object)
        # Racks: tile by tile, then once more across the tiles' borders.
        tree = shapely.STRtree(shapes)
        todo = []
        for (i, j), p in tiles.items():
            at = np.flatnonzero(p[:, 8] == RACK)
            around = shapely.box((i - 0.1) * SIZE, (j - 0.1) * SIZE, (i + 1.1) * SIZE, (j + 1.1) * SIZE)
            todo.append(((i, j), np.column_stack([p[at], at]), solid[tree.query(around)]))
        stood_at = {(i, j): list(r) for i, j, r in pool.map(racks, todo, chunksize=2)}
    write(tiles, docks, groups, jobs, chosen, stood_at)


def props_of(name):
    t = street.City(SRC).tile(*name)
    return t.props


def stood(job):
    _, x, z, _, _ = job
    kind, _ = street.Scene(street.City(SRC).round(x, z, 10), x, z, 10).floor([[x, z]])
    return IN_STREET if kind[0] in (ROAD, COBBLES) else ON_SIDE


def write(tiles, docks, groups, jobs, chosen, stood_at):
    new, report, sidewalk = [], [], []
    for k, (sections, kiosk) in enumerate(groups):
        _, x, z, n, was = jobs[k]
        entry = dict(id=k, was=[round(x, 1), round(z, 1)], docks=len(sections) * 4)
        if k not in chosen:
            report.append({**entry, "rows": [], "how": "removed"})
            continue
        _, rows = chosen[k]
        count = sum(r[1] for r in rows)
        middle = np.concatenate([r[3] for r in rows])[:, [0, 2]].mean(0)
        entry |= dict(how="split" if len(rows) > 1 else "one", lost=max(len(sections) - count, 0) * 4, moved=round(float(math.hypot(middle[0] - x, middle[1] - z)), 1),
                      rows=[dict(mode=("street", "sidewalk")[r[0]], sections=r[1], x=round(float(r[3][:, 0].mean()), 2), y=round(float(r[3][:, 1].mean()), 2),
                                 z=round(float(r[3][:, 2].mean()), 2), yaw=round(float(r[3][0, 5]), 4)) for r in rows])
        report.append(entry)
        for r in rows:
            p = r[3].copy()
            p[:, 9] = [seed(v[0], v[2]) for v in p]
            new.append(np.column_stack([p, np.full(len(p), k)]))
            if r[0] == ON_SIDE:
                sidewalk.append(outline([r]))
    new = np.concatenate(new)
    # Parked cars in the way go.
    street_rows = [outline([r]) for _, rows in chosen.values() for r in rows if r[0] == IN_STREET]
    tree = shapely.STRtree(street_rows)
    # Racks laid by different tiles too near each other over the border: the later goes.
    racks_new = [(i, j, at, r) for (i, j), found in sorted(stood_at.items()) for at, r in found if r is not None]
    pts = np.array([[r[0], r[2]] for *_, r in racks_new])
    near = shapely.STRtree(shapely.points(pts))
    dead = set()
    a, b = near.query(shapely.points(pts), predicate="dwithin", distance=2.2)
    for p, q in zip(a, b):
        if p < q and racks_new[p][:2] != racks_new[q][:2] and p not in dead:
            u, v = racks_new[p][3], racks_new[q][3]
            hu, hv = (0.45 if round(w[6]) == 0 else 0.6 for w in (u, v))
            if shapely.polygons(street.rect(u[0], u[2], u[5], hu, 0.05)).distance(shapely.polygons(street.rect(v[0], v[2], v[5], hv, 0.05))) < RULES["rack"][FOR_RACK]:
                dead.add(q)
    gone = {(racks_new[q][0], racks_new[q][1], racks_new[q][2]) for q in dead}
    cars_out, moves, removed, changed = 0, [], 0, 0
    fresh = {}
    for row in new:
        fresh.setdefault((int(row[0] // SIZE), int(row[2] // SIZE)), []).append(row[:10])
    for (i, j), p in tiles.items():
        keep = p[:, 8] != DOCK
        cars = np.flatnonzero(p[:, 8] == CAR)
        if len(cars):
            shapes = shapely.polygons(np.stack([street.rect(c[0], c[2], c[5], 0.95, c[4] / 2) for c in p[cars]]))
            hit = np.unique(tree.query(shapes, predicate="dwithin", distance=RULES["car"][0])[0])
            keep[cars[hit]] = False
            cars_out += len(hit)
        out = p.copy()
        for at, r in stood_at.get((i, j), ()):
            if r is None or (i, j, at) in gone:
                keep[at] = False
                removed += 1
            else:
                moves.append(math.hypot(r[0] - p[at, 0], r[2] - p[at, 2]))
                out[at] = r
        out = out[keep]
        # (A rack or a section may now stand over the border; a tile's numbers may reach a little past it.)
        out = np.concatenate([out, *[np.array(fresh[i, j])]] if (i, j) in fresh else [out])
        out = out[np.argsort(out[:, 8], kind="stable")]
        if (i, j) in fresh or len(out) != len(p) or not np.array_equal(out, p):
            out[:, [0, 2]] -= (i * SIZE, j * SIZE)
            np.savez(f"{OUT}/{i}_{j}.npz", props=out.astype("<f4"))
            changed += 1
    bent = 0
    side_tree = shapely.STRtree(sidewalk) if sidewalk else None
    for (i, j) in tiles if side_tree is not None else ():
        shapes = [sidewalk[k] for k in sorted(side_tree.query(shapely.box(i * SIZE - 5, j * SIZE - 5, (i + 1) * SIZE + 5, (j + 1) * SIZE + 5)))]
        if not shapes:
            continue
        s = street.read_built(f"{SRC}/{i}_{j}.nyct").get(2)
        if s is None:
            continue
        here = np.array([i * SIZE, 0.0, j * SIZE])
        found = lead_round((s[0].astype(float) + here, s[4]), shapes)
        if found is None:
            continue
        path = f"{OUT}/{i}_{j}.npz"
        have = dict(np.load(path)) if os.path.exists(path) else {}
        np.savez(path, **have, paths=(found[0] - here).astype("<f4"), index=found[1].astype("<u4"))
        bent += 1
    laid = [r for r in report if r["rows"]]
    summary = dict(stations=len(report), whole=sum(r["how"] == "one" and not r["lost"] for r in laid), split=sum(r["how"] == "split" for r in laid),
                   shortened=sum(r["lost"] > 0 for r in laid), removed=sum(r["how"] == "removed" for r in report),
                   docks_were=sum(r["docks"] for r in report), docks=int((new[:, 6] < 0.5).sum()) * 4,
                   in_street=sum(q["mode"] == "street" for r in laid for q in r["rows"]), on_sidewalks=sum(q["mode"] == "sidewalk" for r in laid for q in r["rows"]),
                   moved_median=float(np.median([r["moved"] for r in laid])), moved_most=max(r["moved"] for r in laid), cars_taken_out=cars_out,
                   racks_were=len(moves) + removed, racks=len(moves), racks_removed=removed, racks_moved_over_half_meter=int(np.sum(np.array(moves) > 0.5)),
                   racks_moved_median=round(float(np.median(moves)), 2), tiles_changed=changed, tiles_with_paths_bent=bent)
    json.dump(dict(summary=summary, stations=report), open(f"{OUT}/docks.json", "w"), indent=0)
    print(json.dumps(summary, indent=1))
    for r in report:
        if r["how"] == "removed" or r.get("lost", 0):
            print("station", r["id"], r["was"], "docks", r["docks"], r["how"], "lost", r.get("lost", r["docks"]))


if __name__ == "__main__":
    main()
