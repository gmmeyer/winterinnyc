"""Makes the winter trees of the web game (web/blood/trees.blood) from grown skeletons:

  web/public/trees/trees.bin        a mesh per species: bark (tubes) and twigs
                                    (cards), each with triangles for up close
                                    and fewer for farther away
  web/public/trees/twigs.webp       the cards' four sprays
  web/public/trees/impostors.webp   every species (and far woods' clumps)
                                    seen from 8 directions, drawn from the
                                    same skeletons down to the last twig

Run it (numpy, and cwebp on the path; about a minute):
    uv run --with numpy python tools/winter/make_trees.py

A skeleton is grown in meters at its species' usual size: a trunk, limbs,
branches and branchlets as bent, tapering tubes that stop at the crown's
envelope, and sprays of fine twigs on the branchlets. The meshes come out at
unit size (base at the origin, 1 tall, the crown 1 wide), so an instance's
size scales them to a tree's own height and width.

trees.bin, little endian: u32 magic "TRE1", then for each impostor row (the
species, a broadleaf clump, a conifer clump) f32[4]: its frame's width over
the crown's, the frame's bottom and top over the height, 0. Then for each
species: f32 trunk radius (m), u32[6] bark vertices, twig vertices, and
indices: bark near, bark far, twigs near, twigs far; then the vertices (16
bytes each) and the indices (u16, each list padded to 4 bytes).
Bark vertex: i16[3] a point on the branch's axis * 16384, i8[3] the direction
out from it * 127, u8 how far around * 255, u16 meters along * 2000, u16
radius (share of the height) * 2^20, u8 order (0 trunk, 1 limbs, 2 branches, 3
branchlets), u8 0. The shader puts the surface at axis + direction * radius,
so it can thicken a branch to the real trunk's size or to a pixel.
Twig vertex: i16[3] position, i8[3] the card's normal, u8 how far out in the
crown * 255, i8[3] along the spray, u8 its u * 15 + 16 * (v * 15), u8 quadrant
in twigs.webp, u8[1] 0.

twigs.webp: R, G the twig's normal along and across the card (0.5 = 0), B how
light it is, A coverage. Quadrants: 0 a drooping elm's, 1 a plane's with its
seed balls, 2 an upright pear's, 3 a conifer's bough.
impostors.webp: R how much of what's seen is snow (at full snow cover), G fine
twigs' share of the wood (conifers: how lit, inside to outside), B the trunk
and limbs (where lights are wound), A coverage. Rows: the species, then a
clump of broadleaves and one with conifers. Columns: from 0, 25, 50 and 90
degrees up, then the same from a quarter turn around.
"""
import math
import multiprocessing
import pathlib
import struct
import subprocess
import tempfile
import zlib

import numpy as np

OUT = pathlib.Path(__file__).resolve().parents[2] / "web" / "public" / "trees"
SPECIES = ["elm", "plane", "honeylocust", "oak", "pear", "ginkgo", "spruce", "pine"]
CONIFERS = ("spruce", "pine")
ELEVATIONS = [0.0, 25.0, 50.0, 90.0]
FRAME = 256  # pixels, an impostor's side
OVERSAMPLE = 4
UP = np.array([0.0, 1.0, 0.0])

# Per species: usual height and crown width (m), trunk radius (m), bare trunk
# (share of the height), leader (how far up the trunk runs on), limbs, their
# angle from the vertical (degrees, lowest to highest), upward pull, how
# crooked, branches per limb, branchlets per branch, sprays per branchlet, a
# spray's length (m), its droop, and its quadrant in twigs.png.
TREES = {
    "elm": dict(h=17.0, w=10.5, r=0.30, bare=0.27, leader=0.34, limbs=6, angle=(38, 20), pull=-0.02, crook=0.10,
                branches=9, lets=5, sprays=3, spray=1.9, droop=0.35, quad=0, shape="vase", seed=11),
    "plane": dict(h=17.0, w=10.5, r=0.31, bare=0.27, leader=0.86, limbs=11, angle=(66, 32), pull=0.05, crook=0.15,
                  branches=7, lets=4, sprays=3, spray=1.7, droop=0.05, quad=1, shape="egg", seed=22),
    "honeylocust": dict(h=13.0, w=8.1, r=0.20, bare=0.29, leader=0.5, limbs=7, angle=(60, 34), pull=0.0, crook=0.22,
                        branches=7, lets=5, sprays=3, spray=1.35, droop=0.1, quad=0, shape="flat", seed=35),
    "oak": dict(h=16.0, w=9.9, r=0.32, bare=0.25, leader=0.74, limbs=11, angle=(80, 36), pull=0.03, crook=0.24,
                branches=7, lets=5, sprays=3, spray=1.45, droop=0.0, quad=1, shape="egg", seed=44),
    "pear": dict(h=10.0, w=4.4, r=0.15, bare=0.20, leader=0.5, limbs=11, angle=(34, 13), pull=0.05, crook=0.07,
                 branches=6, lets=3, sprays=3, spray=1.15, droop=-0.35, quad=2, shape="tear", seed=55),
    "ginkgo": dict(h=13.0, w=5.4, r=0.17, bare=0.24, leader=0.93, limbs=17, angle=(60, 36), pull=0.05, crook=0.10,
                   branches=5, lets=3, sprays=3, spray=1.05, droop=-0.1, quad=2, shape="tear", seed=66),
    "spruce": dict(h=14.0, w=5.9, r=0.19, whorls=19, boughs=8, bare=0.05, angle=(102, 48), quad=3, seed=77),
    "pine": dict(h=15.0, w=6.3, r=0.21, whorls=13, boughs=7, bare=0.16, angle=(86, 40), quad=3, seed=88),
}


def unit(v):
    return v / max(np.linalg.norm(v), 1e-9)


def side_of(d):
    """Two directions square to d and to each other."""
    a = np.cross(d, UP if abs(d[1]) < 0.95 else np.array([1.0, 0.0, 0.0]))
    a = unit(a)
    return a, np.cross(a, d)


def crown_radius(shape, t):
    """A crown's half width (share of its widest) t of the way up it."""
    if t <= 0.0 or t >= 1.0:
        return 0.0
    if shape == "vase":  # widest near the top, narrow at the fork
        return math.sin(math.pi * t ** 1.55) ** 0.6 * (0.35 + 0.65 * min(t / 0.55, 1.0))
    if shape == "flat":
        return math.sin(math.pi * t ** 1.05) ** 0.45
    if shape == "tear":  # widest a third of the way up
        return math.sin(math.pi * t ** 0.62) ** 0.75
    return math.sin(math.pi * t ** 0.85) ** 0.55


class Branch:
    def __init__(self, points, radii, order):
        self.points, self.radii, self.order = np.array(points), np.array(radii), order
        steps = np.linalg.norm(np.diff(self.points, axis=0), axis=1)
        self.along = np.concatenate([[0.0], np.cumsum(steps)])

    def at(self, t):
        """(point, direction, radius) t of the way along."""
        d = t * self.along[-1]
        k = min(int(np.searchsorted(self.along, d, side="right")) - 1, len(self.points) - 2)
        k = max(k, 0)
        f = (d - self.along[k]) / max(self.along[k + 1] - self.along[k], 1e-9)
        step = self.points[k + 1] - self.points[k]
        return self.points[k] + step * f, unit(step), self.radii[k] * (1 - f) + self.radii[k + 1] * f


def bow(base, along, across, normal, quad, u, v):
    """Where (u, v) of a card is. A conifer's boughs bow under their snow,
    and hang at the sides; the ones standing on edge only bow."""
    q = base + along * u + across * v
    if quad == 3:
        length = np.linalg.norm(along)
        q = q - UP * (length * (0.12 * u * u + 0.75 * v * v * abs(normal[1])))
    return q


class Tree:
    """A grown tree: branches, and cards (corner, along, across, normal, quad,
    how far out in the crown 0..1)."""

    def __init__(self, name):
        self.name, self.p = name, TREES[name]
        self.rng = np.random.default_rng(self.p["seed"])
        self.branches, self.cards = [], []
        (self.grow_conifer if name in CONIFERS else self.grow_broadleaf)()

    def inside(self, q, slack=1.0):
        p = self.p
        base = p["bare"] * p["h"] * 0.8
        t = (q[1] - base) / (p["h"] - base)
        return math.hypot(q[0], q[2]) <= crown_radius(p["shape"], t) * p["w"] * 0.5 * slack

    def branch(self, start, d, length, r0, r1, order, segments, pull, crook, bounded=True):
        rng = self.rng
        points, step = [np.array(start)], length / segments
        d = unit(d)
        entered = self.inside(points[0]) if bounded else True
        for _ in range(segments):
            d = unit(d + rng.normal(0.0, crook, 3) + UP * pull)
            q = points[-1] + d * step
            if bounded and entered and not self.inside(q):
                # Bend in along the envelope once, then stop.
                d = unit(d - np.array([q[0], 0.0, q[2]]) * (0.9 / max(math.hypot(q[0], q[2]), 1e-6)) + UP * 0.25)
                q = points[-1] + d * step * 0.6
                points.append(q)
                break
            entered = entered or not bounded or self.inside(q)
            points.append(q)
        n = len(points)
        t = np.linspace(0.0, 1.0, n)
        out = Branch(points, r1 + (r0 - r1) * (1.0 - t) ** 0.85, order)
        self.branches.append(out)
        return out

    def grow_broadleaf(self):
        p, rng = self.p, self.rng
        h, w = p["h"], p["w"]
        top = p["leader"] * h
        trunk = self.branch([0, 0, 0], UP + rng.normal(0, 0.02, 3), top, p["r"], p["r"] * (0.16 if p["leader"] > 0.6 else 0.6),
                            0, 9 if p["leader"] > 0.6 else 5, 0.12, p["crook"] * 0.32, False)
        # The foot flares.
        trunk.radii[0] *= 1.3
        turn = rng.uniform(0, 6.28)
        first = p["bare"] / p["leader"]
        for k in range(p["limbs"]):
            f = k / max(p["limbs"] - 1, 1)
            t = first + (1.0 - first) * (f ** 0.9) * (0.97 if p["leader"] > 0.6 else 0.98)
            start, along, radius = trunk.at(t)
            turn += 2.3999 + rng.normal(0, 0.25)
            lean = math.radians(p["angle"][0] + (p["angle"][1] - p["angle"][0]) * f + rng.normal(0, 4))
            d = np.array([math.cos(turn) * math.sin(lean), math.cos(lean), math.sin(turn) * math.sin(lean)])
            reach = (h - start[1]) if p["shape"] in ("vase", "tear") else w * 0.62 + (h - start[1]) * 0.25
            share = 0.62 if p["leader"] < 0.6 else 0.5
            r0 = min(radius * 0.85, p["r"] * share * (1.0 - 0.35 * f)) * rng.uniform(0.85, 1.1)
            limb = self.branch(start, d, reach * rng.uniform(0.9, 1.08), r0, 0.018, 1, 7, p["pull"], p["crook"])
            self.fork(limb, p["branches"], 2)
        if p["leader"] > 0.6:
            self.fork(trunk, 5, 2, 0.72)

    def fork(self, parent, count, order, start=0.22):
        """Side branches off `parent`, alternating around it, and off those the next order."""
        p, rng = self.p, self.rng
        turn = rng.uniform(0, 6.28)
        length = parent.along[-1]
        count = max(2, round(count * min(1.0, length / (0.35 * p["h"]) if order == 2 else length / (0.14 * p["h"]))))
        for k in range(count):
            t = start + (0.98 - start) * (k + rng.uniform(0.2, 0.8)) / count
            q, along, radius = parent.at(t)
            turn += 2.3999 + rng.normal(0, 0.4)
            a, b = side_of(along)
            out = a * math.cos(turn) + b * math.sin(turn)
            spread = math.radians(rng.uniform(34, 58) * (0.7 if p["shape"] == "tear" else 1.0))
            d = along * math.cos(spread) + out * math.sin(spread)
            if order == 2:
                reach = max(length * (0.62 - 0.3 * t), 0.09 * p["h"]) * rng.uniform(0.75, 1.2)
                child = self.branch(q, d, reach, min(radius * 0.62, 0.07), 0.010, 2, 4, p["pull"], p["crook"] * 1.25)
                self.fork(child, p["lets"], 3)
            else:
                reach = max(length * (0.55 - 0.2 * t), 0.05 * p["h"]) * rng.uniform(0.75, 1.2)
                child = self.branch(q, d, reach, min(radius * 0.65, 0.024), 0.006, 3, 2, p["pull"], p["crook"] * 1.4)
                self.sprays(child, p["sprays"])
        if order == 3:
            self.sprays(parent, 1)

    def sprays(self, parent, count):
        """Cards of fine twigs along a branchlet and off its tip."""
        p, rng = self.p, self.rng
        for k in range(count):
            t = 1.0 if k == count - 1 else rng.uniform(0.25, 0.9)
            q, along, _ = parent.at(t)
            a, b = side_of(along)
            turn = rng.uniform(0, 6.28)
            spread = 0.0 if t == 1.0 else math.radians(rng.uniform(30, 55))
            d = unit(along * math.cos(spread) + (a * math.cos(turn) + b * math.sin(turn)) * math.sin(spread) - UP * p["droop"])
            length = p["spray"] * rng.uniform(0.75, 1.15)
            a, b = side_of(d)
            turn = rng.uniform(0, 6.28)
            across = a * math.cos(turn) + b * math.sin(turn)
            self.card(q, d * length, across * length * 0.8, p["quad"])

    def card(self, base, along, across, quad):
        middle = np.array([0.0, self.p["h"] * 0.62, 0.0])
        out = (base + along * 0.5 - middle) / np.array([self.p["w"] * 0.5, self.p["h"] * 0.38, self.p["w"] * 0.5])
        self.cards.append((np.array(base), along, across, unit(np.cross(along, across)), quad, min(np.linalg.norm(out), 1.0)))

    def grow_conifer(self):
        p, rng = self.p, self.rng
        h, w, pine = p["h"], p["w"], self.name == "pine"
        self.branch([0, 0, 0], UP, h * 0.97, p["r"], 0.02, 0, 7, 0.2, 0.01, False)
        turn = 0.0
        for k in range(p["whorls"]):
            f = (k + 0.3) / p["whorls"]
            # Whorls sit closer together toward the top.
            y = h * (p["bare"] + (1.0 - p["bare"]) * (1.0 - (1.0 - f) ** 1.12))
            wide = (1.0 - f) ** (0.62 if pine else 0.86) * (min(1.0, 0.62 + 2.2 * f) if pine else 1.0)
            count = max(4, round(p["boughs"] * (0.55 + 0.45 * (1.0 - f))))
            for j in range(count):
                turn += 6.2832 / count
                a = turn + k * 0.7 + rng.normal(0, 0.16)
                length = max(w * 0.5 * wide, 0.35) * rng.uniform(0.68 if pine else 0.84, 1.04)
                lean = math.radians(p["angle"][0] + (p["angle"][1] - p["angle"][0]) * f + rng.normal(0, 11 if pine else 8))
                d = np.array([math.cos(a) * math.sin(lean), math.cos(lean), math.sin(a) * math.sin(lean)])
                start = np.array([0.0, y + rng.normal(0, 0.012) * h, 0.0])
                across = unit(np.cross(d, UP)) * length * (0.62 if pine else 0.7) * min(1.0 + 0.6 * f, 1.4)
                along = d * length / max(math.sin(lean), 0.6)
                self.card(start, along, across, 3)
                # Shoots hanging below and standing above the bough, so it has
                # some depth from the side.
                hang = unit(np.cross(across, along))
                hang = (hang if hang[1] > 0 else -hang) * length * rng.uniform(0.42, 0.6) * min(1.0 + 0.8 * f, 1.5)
                self.card(start - hang * 0.1, along * 0.96, hang, 3)


# --- Sprays: one card's twigs, as segments in the card's own square: u along
# (0..1), v across (-0.5..0.5), with widths as a share of the card's length.

def spray(quad):
    rng = np.random.default_rng(900 + quad)
    out = []  # (u0, v0, u1, v1, half width, light, kind)

    def walk(u, v, angle, length, half, level):
        steps = 5 if level == 0 else (4 if level == 1 else 2)
        crook = {0: 0.16, 1: 0.2, 2: 0.08}[quad]
        side = 1 if rng.random() < 0.5 else -1
        for k in range(steps):
            angle += rng.normal(0, crook) - (0.05 * v if quad == 2 else 0.0)
            u1, v1 = u + math.cos(angle) * length / steps, v + math.sin(angle) * length / steps
            if not (0.0 <= u1 <= 0.985 and abs(v1) < 0.485):
                return
            h0 = half * (1 - 0.6 * k / steps)
            out.append((u, v, u1, v1, max(h0, 0.0011), 0.85 + 0.15 * level / 3, 0))
            u, v = u1, v1
            if level < 3:
                for _ in range(2 if level < 2 or quad == 0 else 1):
                    spread = {0: 0.75, 1: 0.85, 2: 0.55}[quad] * rng.uniform(0.7, 1.25)
                    walk(u, v, angle + side * spread, length * rng.uniform(0.42, 0.62) * (1 - 0.35 * k / steps), h0 * 0.62, level + 1)
                    side = -side
            # The tips' buds.
            if level >= 2 and k == steps - 1:
                out.append((u, v, u + math.cos(angle) * 0.006, v + math.sin(angle) * 0.006, 0.0022, 0.7, 0))
        if quad == 1 and level == 1 and rng.random() < 0.3:
            # A plane tree's seed ball on its string.
            out.append((u, v, u + 0.02, v + 0.02, 0.001, 0.8, 0))
            out.append((u + 0.026, v + 0.026, u + 0.027, v + 0.027, 0.0095, 0.55, 1))

    if quad < 3:
        walk(0.0, 0.0, 0.0, 0.96, 0.0052, 0)
        return np.array(out)
    # A conifer's bough: side shoots swept forward off an axis, each thick with needles.
    out.append((0.0, 0.0, 0.97, 0.0, 0.010, 0.5, 0))
    for k in range(30):
        u = 0.03 + 0.9 * k / 30
        side = 1 if k % 2 else -1
        length = 0.52 * math.sin(math.pi * min(0.25 + 0.75 * (1 - u), 1.0)) ** 0.8 * rng.uniform(0.82, 1.08)
        length = max(length, 0.08)
        angle = side * rng.uniform(0.75, 0.95)
        a, v = u, 0.0
        for j in range(4):
            a1, v1 = a + math.cos(angle) * length / 4, v + math.sin(angle) * length / 4
            if a1 > 0.985 or abs(v1) > 0.485:
                break
            out.append((a, v, a1, v1, 0.021 * (1 - 0.18 * j), rng.uniform(0.75, 1.0), 2))
            for s in (-1, 1):
                b = angle + s * 0.7
                n = length * 0.24
                if a1 + math.cos(b) * n < 0.985 and abs(v1 + math.sin(b) * n) < 0.485:
                    out.append((a1, v1, a1 + math.cos(b) * n, v1 + math.sin(b) * n, 0.015, rng.uniform(0.75, 1.0), 2))
            a, v = a1, v1
            angle *= 0.93
    return np.array(out)


SPRAYS = [spray(q) for q in range(4)]


# --- Drawing.

def capsules(size, a, b, ra, rb, depth_a, depth_b, visit):
    """Calls visit(rows, columns, s, t, depth) for each capsule from a to b
    (pixels; x right, y down): the pixels it covers, how far across it they
    are (-1..1) and how far along."""
    for i in range(len(a)):
        reach = max(ra[i], rb[i], 0.5)
        x0, x1 = min(a[i, 0], b[i, 0]) - reach, max(a[i, 0], b[i, 0]) + reach
        y0, y1 = min(a[i, 1], b[i, 1]) - reach, max(a[i, 1], b[i, 1]) + reach
        c0, c1 = max(int(x0), 0), min(int(x1) + 2, size)
        r0, r1 = max(int(y0), 0), min(int(y1) + 2, size)
        if c0 >= c1 or r0 >= r1:
            continue
        x = np.arange(c0, c1) + 0.5 - a[i, 0]
        y = (np.arange(r0, r1) + 0.5 - a[i, 1])[:, None]
        dx, dy = b[i] - a[i]
        length = math.hypot(dx, dy)
        if length > 1e-6:
            t = np.clip((x * dx + y * dy) / length ** 2, 0.0, 1.0)
            px, py = x - t * dx, y - t * dy
            s = (px * -dy + py * dx) / length
        else:
            t = np.zeros((r1 - r0, c1 - c0))
            px, py = x + 0 * y, y + 0 * x
            s = px
        r = np.maximum(ra[i] + (rb[i] - ra[i]) * t, 0.5)
        d = np.hypot(px, py)
        m = d <= r
        if m.any():
            rows, columns = np.nonzero(m)
            tm = t[m]
            visit(i, rows + r0, columns + c0, np.clip(s[m] / r[m], -1, 1), tm, depth_a[i] + (depth_b[i] - depth_a[i]) * tm)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def fill_colors(rgb, alpha):
    """Colors under see-through pixels from the nearest ones that aren't, so
    smaller mips and the edges don't take on black."""
    levels = [(rgb * alpha[..., None], alpha)]
    while levels[-1][1].shape[0] > 1:
        c, w = levels[-1]
        n = w.shape[0] // 2
        levels.append((c.reshape(n, 2, n, 2, 3).mean((1, 3)), w.reshape(n, 2, n, 2).mean((1, 3))))
    c, w = levels.pop()
    out = c / np.maximum(w, 1e-6)[..., None]
    while levels:
        c, w = levels.pop()
        up = out.repeat(2, 0).repeat(2, 1)
        k = np.clip(w * 4, 0, 1)[..., None]
        out = up * (1 - k) + c / np.maximum(w, 1e-6)[..., None] * k
    return out


def shrink(x, k):
    n = x.shape[0] // k
    return x.reshape(n, k, n, k, *x.shape[2:]).mean((1, 3))


def twig_texture(quad, size=1024):
    big = size * 2
    rgb, alpha = np.zeros((big, big, 3)), np.zeros((big, big))
    top = np.zeros((big, big)) - 1.0
    s = SPRAYS[quad]
    a = np.stack([s[:, 0], s[:, 1] + 0.5], 1) * big
    b = np.stack([s[:, 2], s[:, 3] + 0.5], 1) * big
    rng = np.random.default_rng(5)

    def visit(i, rows, columns, across, t, depth):
        if s[i, 6] == 2:  # needles: ragged at the sides
            keep = np.abs(across) < 0.35 + 0.65 * (np.sin(t * 46.0 + np.sign(across) * 1.4 + i) * 0.5 + 0.5)
            rows, columns, across, depth = rows[keep], columns[keep], across[keep], depth[keep]
        height = depth + np.sqrt(1 - across ** 2) * s[i, 4]
        m = height > top[rows, columns]
        rows, columns, across = rows[m], columns[m], across[m]
        top[rows, columns] = height[m]
        d = unit(b[i] - a[i])
        rgb[rows, columns, 0] = 0.5 + 0.5 * across * -d[1]
        rgb[rows, columns, 1] = 0.5 + 0.5 * across * d[0]
        rgb[rows, columns, 2] = s[i, 5] * (0.8 + 0.2 * np.sqrt(1 - across ** 2))
        alpha[rows, columns] = 1.0

    capsules(big, a, b, s[:, 4] * big, s[:, 4] * big, rng.uniform(0, 0.004, len(s)), rng.uniform(0, 0.004, len(s)), visit)
    a1 = shrink(alpha, 2)
    c1 = shrink(rgb * alpha[..., None], 2) / np.maximum(a1, 1e-6)[..., None]
    return np.dstack([fill_colors(c1, a1), a1])


def tree_segments(tree, turn=0.0, offset=(0, 0, 0), scale=1.0):
    """(starts, ends, radii at both, order (4 for twigs, 5 for needles), how
    far out) of every tube and twig, in meters."""
    a, b, ra, rb, order, out = [], [], [], [], [], []
    for br in tree.branches:
        n = len(br.points) - 1
        a.append(br.points[:-1]); b.append(br.points[1:])
        ra.append(br.radii[:-1]); rb.append(br.radii[1:])
        order.append(np.full(n, br.order)); out.append(np.full(n, 0.3))
    for base, along, across, normal, quad, far in tree.cards:
        s = SPRAYS[quad]
        length = np.linalg.norm(along)
        a.append(bow(base, along, across, normal, quad, s[:, :1], s[:, 1:2]))
        b.append(bow(base, along, across, normal, quad, s[:, 2:3], s[:, 3:4]))
        ra.append(s[:, 4] * length); rb.append(s[:, 4] * length)
        order.append(np.where(s[:, 6] == 2, 5, 4))
        out.append(np.clip(np.maximum(far * 0.6, (s[:, 0] + s[:, 2]) * 0.5), 0, 1) if quad == 3 else np.full(len(s), far))
    a, b = np.concatenate(a), np.concatenate(b)
    c, s = math.cos(turn), math.sin(turn)
    m = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
    return (a @ m.T * scale + offset, b @ m.T * scale + offset, np.concatenate(ra) * scale, np.concatenate(rb) * scale,
            np.concatenate(order), np.concatenate(out))


def frame_of(segments):
    """(width, bottom, top) in meters of the frame that holds all of a tree,
    whichever way it's turned (but for a few stray twigs' tips)."""
    a, b = segments[0], segments[1]
    p = np.concatenate([a, b])
    # A conifer's boughs are thick to their ends: none may be cut off.
    stray = 0.0 if (segments[4] == 5).any() else 0.05
    return (2.05 * np.percentile(np.hypot(p[:, 0], p[:, 2]), 100 - stray * 2), min(np.percentile(p[:, 1], stray) - 0.12, -0.1),
            np.percentile(p[:, 1], 100 - stray) + 0.15)


def impostor(segments, frame, azimuth, elevation):
    """One picture of a tree in its frame, FRAME pixels square."""
    a, b, ra, rb, order, out = segments
    big = FRAME * OVERSAMPLE
    az, el = math.radians(azimuth), math.radians(elevation)
    toward = np.array([math.sin(az) * math.cos(el), math.sin(el), math.cos(az) * math.cos(el)])
    right = np.array([math.cos(az), 0.0, -math.sin(az)])
    up = np.cross(toward, right)
    w, low, high = frame
    sx = big / w
    sy = big / ((high - low) * math.cos(el) + w * math.sin(el))
    middle = np.array([0.0, (low + high) * 0.5, 0.0])

    def place(p):
        q = p - middle
        return np.stack([q @ right * sx + big / 2, big / 2 - q @ up * sy], 1), q @ toward
    pa, da = place(a)
    pb, db = place(b)
    pixel = math.sqrt(sx * sy)
    axis = b - a
    axis /= np.maximum(np.linalg.norm(axis, axis=1), 1e-9)[:, None]
    # A tube's normal, `across` of the way from its axis to its edge, is
    # `face` turned toward `side`.
    side = np.cross(axis, toward)
    side /= np.maximum(np.linalg.norm(side, axis=1), 1e-6)[:, None]
    face = np.cross(side, axis)

    # Snow has slid off some of a conifer's shoots.
    patch = np.random.default_rng(3).uniform(0.25, 1.0, len(a)) ** 0.7
    data = np.zeros((big, big, 3))
    solid = np.zeros((big, big))
    near = np.full((big, big), -1e9)
    thick = np.nonzero((np.maximum(ra, rb) * pixel > 0.6) | (order == 5))[0]
    # On the page y runs down, so across (measured that way) flips sides.
    page = np.stack([-(pb - pa)[:, 1], (pb - pa)[:, 0]], 1)
    flip = np.sign(page[:, 0] * (side @ right) - page[:, 1] * (side @ up))

    def visit(j, rows, columns, across, t, depth):
        i = thick[j]
        if order[i] == 5:  # needles let some light through
            keep = ((rows * 7 + columns * 13 + i * 5) % 10) < 8
            rows, columns, across, depth = rows[keep], columns[keep], across[keep], depth[keep]
        depth = depth + np.sqrt(1 - across ** 2) * ra[i]
        m = depth > near[rows, columns]
        rows, columns, across = rows[m], columns[m], across[m]
        near[rows, columns] = depth[m]
        y = side[i, 1] * across * flip[i] + face[i, 1] * np.sqrt(1 - across ** 2)
        if order[i] == 5:
            data[rows, columns, 0] = smoothstep(0.25, 0.85, y) * (0.3 + 0.6 * smoothstep(0.2, 0.8, out[i])) * patch[i]
            data[rows, columns, 1] = 0.25 + 0.75 * out[i]
            data[rows, columns, 2] = 0.0
        else:
            data[rows, columns, 0] = smoothstep(0.42, 0.72, y)
            data[rows, columns, 1] = 0.0 if order[i] < 2 else (0.35 if order[i] == 2 else 0.7)
            data[rows, columns, 2] = 1.0 if order[i] < 2 else (0.6 if order[i] == 2 else 0.0)
        solid[rows, columns] = 1.0
    capsules(big, pa[thick], pb[thick], ra[thick] * pixel, rb[thick] * pixel, da[thick], db[thick], visit)

    # Finer twigs than a pixel: their share of each pixel they cross.
    half = OVERSAMPLE // 2
    grid = big // half
    fine = np.setdiff1d(np.arange(len(a)), thick)
    weight, snow = np.zeros(grid * grid), np.zeros(grid * grid)
    if len(fine):
        length = np.linalg.norm(pb[fine] - pa[fine], axis=1) / half
        count = np.maximum(np.ceil(length * 2).astype(int), 1)
        pick = np.repeat(np.arange(len(fine)), count)
        start = np.concatenate([[0], np.cumsum(count)[:-1]])
        t = (np.arange(len(pick)) - start[pick] + 0.5) / count[pick]
        p = (pa[fine][pick] * (1 - t)[:, None] + pb[fine][pick] * t[:, None]) / half
        share = (ra[fine] + rb[fine])[pick] * pixel / half * length[pick] / count[pick]
        s = np.array([-0.8, -0.4, 0.0, 0.4, 0.8])
        y = side[fine, 1:2] * s + face[fine, 1:2] * np.sqrt(1 - s ** 2)
        lies = smoothstep(0.42, 0.72, y).mean(1)[pick] * 0.55
        column, row = p[:, 0].astype(int), p[:, 1].astype(int)
        m = (column >= 0) & (column < grid) & (row >= 0) & (row < grid)
        at = row[m] * grid + column[m]
        np.add.at(weight, at, share[m])
        np.add.at(snow, at, (share * lies)[m])
    weight, snow = weight.reshape(grid, grid), snow.reshape(grid, grid)
    haze = shrink(1.0 - np.exp(-weight), OVERSAMPLE // half)
    lying = shrink(snow, OVERSAMPLE // half) / np.maximum(shrink(weight, OVERSAMPLE // half), 1e-6)

    a_solid = shrink(solid, OVERSAMPLE)
    c_solid = shrink(data * solid[..., None], OVERSAMPLE)
    c_haze = np.dstack([lying, np.ones_like(haze), np.zeros_like(haze)])
    shown = haze * (1 - 0.7 * a_solid)
    alpha = 1 - (1 - a_solid) * (1 - haze)
    color = (c_solid * (1 - 0.3 * haze)[..., None] + c_haze * shown[..., None]) \
        / np.maximum(a_solid * (1 - 0.3 * haze) + shown, 1e-6)[..., None]
    # Nothing at the very edge, for the mips.
    alpha[[0, -1]] = 0.0
    alpha[:, [0, -1]] = 0.0
    return np.dstack([fill_colors(color, alpha), alpha])


CLUMP = (16.0, 20.0)  # height and width (m) a clump of crowns is drawn at


def row_segments(row):
    """(segments, height, width) of an impostor row."""
    if row < len(SPECIES):
        tree = Tree(SPECIES[row])
        return tree_segments(tree), tree.p["h"], tree.p["w"]
    mixed = row > len(SPECIES)
    rng = np.random.default_rng(400 + row)
    names = ["spruce", "pine", "spruce", "oak", "pine", "spruce"] if mixed else ["oak", "elm", "plane", "honeylocust", "oak", "plane"]
    parts = []
    for k, name in enumerate(names):
        tree = Tree(name)
        a = k * 6.2832 / 5
        far = 0.0 if k == 5 else CLUMP[1] * 0.5 - 4.6
        height = CLUMP[0] * rng.uniform(0.8, 1.0)
        parts.append(tree_segments(tree, rng.uniform(0, 6.28), (math.cos(a) * far, 0.0, math.sin(a) * far), height / tree.p["h"]))
    return tuple(np.concatenate(c) for c in zip(*parts)), CLUMP[0], CLUMP[1]


def impostor_row(row):
    segments, h, w = row_segments(row)
    f = frame_of(segments)
    return np.hstack([impostor(segments, f, az, el) for az in (0.0, 90.0) for el in ELEVATIONS]), (f[0] / w, f[1] / h, f[2] / h, 0.0)


# --- Meshes.

SIDES = (8, 6, 4, 3)  # of a tube, by order


def grid(first, stride, rows, columns):
    """Triangles over rows of vertices `stride` apart: `rows` and `columns`
    say which of them to use."""
    out = []
    for i0, i1 in zip(rows, rows[1:]):
        for k0, k1 in zip(columns, columns[1:]):
            p, q, r, s = (first + i * stride + k for i, k in ((i0, k0), (i1, k0), (i0, k1), (i1, k1)))
            out += [p, q, r, r, q, s]
    return out


def tube_mesh(tree):
    """The branches as tubes: (vertices, near triangles, far triangles)."""
    h, w = tree.p["h"], tree.p["w"]
    size = np.array([w, h, w])
    blob, count = bytearray(), 0
    axis, out, near, far = [], [], [], []
    for br in tree.branches:
        sides = SIDES[br.order]
        points, radii, along = br.points, br.radii, br.along
        if br.order == 0:
            # The flare at the foot, and a little of the trunk under the ground.
            foot = np.array([[0.0, -0.4, 0.0], [0.0, 0.35, 0.0]])
            points = np.vstack([foot[0], points[0], foot[1], points[1:]])
            radii = np.concatenate([[radii[0] * 1.05, radii[0], radii[0] / 1.3], radii[1:]])
            along = np.concatenate([[0.0, 0.4, 0.75], along[1:] + 0.4])
        u, v = side_of(unit(points[1] - points[0]))
        n = len(points)
        for i in range(n):
            d = unit(points[min(i + 1, n - 1)] - points[max(i - 1, 0)])
            u = unit(u - d * (u @ d))
            v = np.cross(u, d)
            for k in range(sides + 1):
                a = 6.2831853 * k / sides
                normal = unit(u * math.cos(a) + v * math.sin(a))
                axis.append(points[i])
                out.append(normal * radii[i])
                blob += struct.pack("<3h3bB2H2B", *np.round(points[i] / size * 16384).astype(int), *np.round(normal * 127).astype(int),
                                    round(k / sides * 255), round(along[i] * 2000), round(radii[i] / h * 2 ** 20), br.order, 0)
        near += grid(count, sides + 1, range(n), range(sides + 1))
        # From afar limbs have half the sides, finer ones fewer joints.
        joints = range(n) if br.order < 2 else sorted({*range(0, n, 2), n - 1}) if br.order == 2 else (0, n - 1)
        far += grid(count, sides + 1, joints, range(0, sides + 1, 2 if br.order == 1 else 1))
        count += n * (sides + 1)
    axis, out = np.array(axis), np.array(out)
    return bytes(blob), outward(axis, out, near), outward(axis, out, far)


def outward(axis, out, index):
    """Triangles counterclockwise seen from outside."""
    t = np.array(index).reshape(-1, 3)
    p = axis + out
    n = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]])
    wrong = (n * out[t].mean(1)).sum(1) < 0
    t[wrong] = t[wrong][:, [0, 2, 1]]
    return t.reshape(-1)


def card_mesh(tree):
    """The sprays as cards (a conifer's boughs droop over a ridge, in 2 x 2
    quads): (vertices, near triangles, far triangles)."""
    h, w = tree.p["h"], tree.p["w"]
    size = np.array([w, h, w])
    blob, count, near, far = bytearray(), 0, [], []
    for c, (base, along, across, normal, quad, reach) in enumerate(tree.cards):
        conifer = quad == 3
        n = 2 if conifer else 1
        if conifer and normal[1] < 0:
            normal, across = -normal, -across
        length = np.linalg.norm(along)
        for i in range(n + 1):
            for j in range(n + 1):
                u, v = i / n, j / n - 0.5
                q = bow(base, along, across, normal, quad, u, v)
                lean = normal
                if conifer:
                    lean = unit(normal + across / np.linalg.norm(across) * v * 1.2 * abs(normal[1]) + along / length * 0.2 * u)
                blob += struct.pack("<3h3bB3bB2B", *np.round(q / size * 16384).astype(int), *np.round(lean * 127).astype(int),
                                    round((max(reach * 0.6, u) if conifer else reach) * 255), *np.round(along / length * 127).astype(int),
                                    round(u * 15) + 16 * round((v + 0.5) * 15), quad, 0)
        near += grid(count, n + 1, range(n + 1), range(n + 1))
        # From afar half of a broadleaf's sprays do (the shader makes them denser).
        if conifer or c % 2 == 0:
            far += grid(count, n + 1, (0, n), (0, n))
        count += (n + 1) ** 2
    return bytes(blob), near, far


def write_png(path, image):
    """An RGBA image of 0..1 floats."""
    data = (np.clip(image, 0, 1) * 255 + 0.5).astype(np.uint8)
    height, width = data.shape[:2]
    # Filter 1 (each byte less the pixel to its left): these compress better.
    rows = data.reshape(height, -1).astype(np.int16)
    rows[:, 4:] -= data.reshape(height, -1)[:, :-4]
    raw = np.hstack([np.ones((height, 1), np.uint8), rows.astype(np.uint8)]).tobytes()

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def write_webp(path, image, quality, alpha):
    with tempfile.TemporaryDirectory() as folder:
        png = pathlib.Path(folder) / "image.png"
        write_png(png, image)
        subprocess.run(["cwebp", "-quiet", "-exact", "-m", "6", "-q", str(quality), "-alpha_q", str(alpha), str(png), "-o", str(path)], check=True)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    parts = []
    for name in SPECIES:
        tree = Tree(name)
        bark, twigs = tube_mesh(tree), card_mesh(tree)
        lists = [*bark[1:], *twigs[1:]]
        parts.append(struct.pack("<f6I", tree.p["r"], len(bark[0]) // 16, len(twigs[0]) // 16, *map(len, lists)))
        parts += [bark[0], twigs[0]]
        for index in lists:
            data = np.array(index, "<u2").tobytes()
            parts.append(data + bytes(-len(data) % 4))
        print(f"{name}: {len(tree.branches)} branches, {len(tree.cards)} cards, triangles: bark {len(lists[0]) // 3}, {len(lists[1]) // 3}"
              f" from afar; twigs {len(lists[2]) // 3}, {len(lists[3]) // 3}", flush=True)
    with multiprocessing.get_context("spawn").Pool(min(10, multiprocessing.cpu_count())) as pool:
        sprays = pool.map_async(twig_texture, range(4))
        rows, frames = zip(*pool.map(impostor_row, range(len(SPECIES) + 2), chunksize=1))
        q = [shrink(x, 2) for x in sprays.get()]
    (OUT / "trees.bin").write_bytes(b"TRE1" + np.array(frames, "<f4").tobytes() + b"".join(parts))
    write_webp(OUT / "twigs.webp", np.vstack([np.hstack(q[:2]), np.hstack(q[2:])]), 80, 90)
    write_webp(OUT / "impostors.webp", np.vstack(rows), 72, 70)
    for name, f in zip([*SPECIES, "broadleaf clump", "conifer clump"], frames):
        print(f"{name}'s frame: {f[0]:.2f} of its width, {f[1]:.2f} to {f[2]:.2f} of its height")
    for f in sorted(OUT.iterdir()):
        print(f"{f.name}: {f.stat().st_size / 1e6:.2f} MB")


if __name__ == "__main__":
    main()
