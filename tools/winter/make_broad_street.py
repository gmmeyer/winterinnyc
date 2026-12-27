"""Carves the sculpture and ornament of the two buildings at Broad and Wall Streets: writes web/public/broad/carved_*.bin.

    uv run --with numpy,scipy,scikit-image,fast-simplification,pillow python tools/winter/make_broad_street.py [--look DIR] [part ...]

Modeled from scratch after photographs (CREDITS.md, "Broad and Wall Streets"). Meters; +z is out from the wall, y up. With --look it only
takes pictures of the parts named. Two files, for near and for farther off (all a phone gets), gzipped: u32 how many meshes, then for each
u32 corners, u32 triangles, f32 lo xyz, f32 step xyz, then planes of bytes (`carve`), padded to 4. web/blood/broad_shapes.blood reads them.
"""
import argparse, gzip, os, struct, sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sdf import Clay, V, unit, frame, person as body
from washington import washington

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../web/public/broad")


def person(*a, **o):
    """Heavier than life: these are seen from thirty meters below."""
    return body(*a, **{"stout": 1.22, "blend": 0.042, **o})


# ---- The pediment's figures: x from its middle, y over its floor, z from its wall ----

def clay(x0, x1, y1, z1=1.45, step=0.042):
    return Clay((x0, -0.05, -0.25), (x1, y1, z1), step, 0.3)

def skirt(c, o, s, top, deep=0.03, folds=11, wide=(0.17, 0.30), at=(0, 0), seed=0, foot=0.03, swirl=0.3):
    c.cloth([((o[0] + s * at[0], o[1] + s * top, o[2]), s * wide[0], s * wide[0] * 0.8, 0.3),
             ((o[0] + s * at[0], o[1] + s * (top * 0.6), o[2] + s * 0.02), s * (wide[0] * 0.55 + wide[1] * 0.55), s * wide[1] * 0.75, 0.8),
             ((o[0] + s * at[0], o[1] + s * foot, o[2] + s * 0.03), s * wide[1], s * wide[1] * 0.85, 1.2)], folds, s * deep, 0.03 * s, seed, swirl=swirl)

def integrity():
    c = clay(-2.3, 2.2, 5.3, 1.7)
    o, s = V(0, 0.12, 0.52), 2.52
    w = lambda *p: o + s * V(*p)
    # The cloak: behind her, held out by both arms.
    c.cloth([(w(0, 1.50, -0.05), 0.16 * s, 0.10 * s, 0.2), (w(0, 1.30, -0.10), 0.40 * s, 0.10 * s, 0.6), (w(0.0, 0.85, -0.12), 0.50 * s, 0.11 * s, 1.1),
             (w(0.02, 0.35, -0.12), 0.46 * s, 0.12 * s, 1.3), (w(0.02, 0.02, -0.12), 0.40 * s, 0.13 * s, 1.3)], 19, 0.045 * s, 0.05, 4, swirl=0.4)
    skirt(c, o, s, 1.12, 0.032, 13, (0.135, 0.27), seed=2)
    p = person(c, o, s, (0, 0.95, 0), (0, 1.27, 0.01), (-0.01, 1.63, 0.03), (-0.15, -0.12, 1), [(-0.64, 1.20, 0.30), (0.40, 1.53, 0.30)], [None, None], woman=True,
               elbows=[(-0.3, -1, -0.2), (0.6, -1, 0)], fists=(False, True), legs=False, hair=2)
    # A girdle, the collar, sleeves hanging from the arms, and a winged cap.
    c.cloth([(w(0, 1.40, 0.0), 0.15 * s, 0.105 * s, 0.3), (w(0, 1.12, 0.02), 0.125 * s, 0.11 * s, 1.0)], 12, 0.02 * s, 0.03, 7)
    for i, q in ((0, -1), (1, 1)):
        a, e, h = p[("shoulder", i)], p[("elbow", i)], p[("hand", i)]
        c.path([a, e, e * 0.4 + h * 0.6], [0.075 * s, 0.075 * s, 0.062 * s], 0.05)
        for j in range(5):
            t = j / 4
            top = e * (1 - t * 0.55) + h * t * 0.55 if j > 1 else a * (0.6 - 0.6 * j) + e * (0.4 + 0.6 * j)
            low = top + V(q * 0.10 + 0.1 * (0.5 - t) * q, -(1.6 - 0.9 * t), -0.25)
            c.limb(top, low, 0.085, 0.05, 0.07)
    hd, hf = p["head"], p["head_frame"]
    c.ball(hd + s * hf[1] * 0.075 - s * hf[2] * 0.01, V(0.092, 0.058, 0.10) * s, 0.02, hf)
    for q in (-1, 1):
        for j in range(4):
            c.limb(hd + s * (hf[0] * q * 0.085 + hf[1] * 0.07 + hf[2] * 0.04), hd + s * (hf[0] * q * (0.135 + 0.012 * j) + hf[1] * (0.19 - 0.035 * j) - hf[2] * (0.05 + 0.03 * j)), 0.034 * s, 0.018 * s, 0.03)
    c.box((0, 0.06, 0.45), (0.75, 0.07, 0.5), 0.02)
    return c, 6000

def reclining_worker():     # far left: lying toward the corner, up on his arms, at work with the next one
    c = clay(-14.9, -8.0, 2.9)
    o, s = V(-9.55, 0.0, 0.5), 2.1
    person(c, o, s, (-0.62, 0.17, 0.0), (-0.32, 0.40, 0.04), (-0.13, 0.68, 0.10), (0.8, -0.7, 0.5), [(0.10, 0.10, 0.28), (0.18, 0.20, 0.02)], [(-1.42, 0.08, 0.16), (-1.40, 0.10, -0.10)],
           hip_front=(0.35, -0.2, 1), chest_front=(0.6, -0.5, 1), elbows=[(-0.7, 0.2, 0.7), (0.2, 0.9, 0.2)], knees=[(0, 0.6, 1), (0, 1, 0.2)], toes=[(-1, -0.3, 0.4), (-1, -0.2, 0.1)], build=1.05)
    c.cloth([((-11.3, 0.62, 0.45), 0.55, 0.28, 0.5), ((-11.5, 0.05, 0.5), 1.0, 0.5, 1.2)], 9, 0.10, 0.05, 3)
    c.path([(-14.6, 0.10, 0.35), (-13.4, 0.18, 0.4), (-12.4, 0.16, 0.6)], [0.10, 0.17, 0.12], 0.08)
    return c, 3600

def crouching_worker():     # bent low over him, one knee down
    c = clay(-9.3, -5.7, 3.3)
    o, s = V(-7.35, 0.0, 0.52), 2.08
    person(c, o, s, (0.16, 0.44, -0.02), (-0.10, 0.79, 0.04), (-0.37, 0.93, 0.14), (-0.7, -0.8, 0.5), [(-0.46, 0.36, 0.30), (-0.30, 0.30, 0.12)], [(-0.22, 0.09, 0.26), (0.34, 0.08, -0.05)],
           hip_front=(-0.7, 0.1, 0.8), chest_front=(-0.7, -0.8, 0.7), elbows=[(-0.3, 0.1, 1), (0.8, -0.3, 0.6)], knees=[(-0.6, 1, 0.3), (-0.8, -0.2, 0.6)], toes=[(-1, 0, 0.5), (1, -0.1, 0)], build=1.1)
    c.box((-8.2, 0.20, 0.7), (0.42, 0.22, 0.35), 0.05)
    c.limb((-8.6, 0.55, 0.9), (-7.7, 0.48, 0.95), 0.07, 0.07, 0.02)
    return c, 3800

def young_woman():          # standing, her arms folded over her work
    c = clay(-6.4, -4.1, 3.75)
    o, s = V(-5.28, 0.05, 0.42), 1.93
    skirt(c, o, s, 1.10, 0.030, 10, (0.13, 0.245), seed=9, swirl=0.8)
    person(c, o, s, (0, 0.93, 0), (0.0, 1.25, 0.0), (0.0, 1.60, 0.03), (0.15, -0.1, 1), [(0.10, 1.16, 0.17), (-0.09, 1.22, 0.17)], [None, None], woman=True, legs=False,
           elbows=[(-1, -0.7, 0.1), (1, -0.7, 0.1)], hair=2)
    w = lambda *p: o + s * V(*p)
    c.cloth([(w(0, 1.42, 0), 0.15 * s, 0.10 * s, 0.4), (w(0, 1.08, 0.01), 0.13 * s, 0.10 * s, 0.9)], 9, 0.018 * s, 0.03, 5)
    c.path([w(-0.12, 0.9, 0.16), w(-0.20, 0.55, 0.20), w(-0.10, 0.25, 0.26)], [0.05, 0.07, 0.10], 0.04)
    return c, 3000

def builder():              # stooping forward over a wheel
    c = clay(-5.4, -1.7, 4.25)
    o, s = V(-3.65, 0.0, 0.62), 2.28
    person(c, o, s, (-0.10, 0.83, -0.02), (0.13, 1.16, 0.05), (0.38, 1.36, 0.14), (0.75, -0.6, 0.5), [(0.36, 0.62, 0.28), (0.52, 0.66, 0.06)], [(-0.58, 0.08, 0.10), (0.14, 0.09, 0.08)],
           hip_front=(0.55, -0.1, 0.9), chest_front=(0.65, -0.6, 0.8), elbows=[(-0.1, -0.6, 0.8), (0.6, -0.5, -0.5)], knees=[(0.4, 0, 1), (0.9, 0.3, 0.6)], toes=[(-0.3, 0, 0.9), (0.9, 0, 0.5)], build=1.1)
    # The wheel and its block.
    m = V(-2.35, 0.95, 0.72)
    for a in np.linspace(0, 2 * np.pi, 22, endpoint=False):
        b = a + 2 * np.pi / 22
        c.limb(m + 0.42 * V(np.cos(a), np.sin(a), 0), m + 0.42 * V(np.cos(b), np.sin(b), 0), 0.085, 0.085, 0.01)
        if int(a * 22 / 6.28) % 2:
            c.ball(m + 0.52 * V(np.cos(a), np.sin(a), 0), 0.055, 0.01)
    for a in (0.3, 1.35, 2.4):
        c.limb(m + 0.4 * V(np.cos(a), np.sin(a), 0), m - 0.4 * V(np.cos(a), np.sin(a), 0), 0.05, 0.05, 0.02)
    c.box((-2.45, 0.24, 0.62), (0.5, 0.26, 0.42), 0.04)
    c.cloth([((-3.95, 1.95, 0.48), 0.33, 0.26, 0.5), ((-4.25, 0.75, 0.32), 0.42, 0.22, 1.3)], 8, 0.09, 0.05, 6)
    return c, 3900

def child(cx, face, seed, lift=0.0):
    c = clay(cx - 0.95, cx + 0.95, 2.1)
    o, s = V(cx, lift, 0.72), 1.36
    f = face
    person(c, o, s, (-0.05 * f, 0.18, 0), (-0.02 * f, 0.45, 0.02), (0.02 * f, 0.76, 0.04), (0.7 * f, 0.15, 0.8), [(-0.02 if f > 0 else -0.42, 0.42, 0.26), (0.42 if f > 0 else 0.05, 0.46, 0.24)],
           [(-0.12 + 0.25 * f, 0.06, 0.34), (0.10 + 0.34 * f, 0.06, 0.22)], hip_front=(0.6 * f, 0, 1), chest_front=(0.6 * f, 0, 1), build=1.28, hair=2,
           knees=[(0, 1, 0.5), (0.2, 1, 0.4)], blend=0.04)
    c.box((cx, 0.06, 0.6), (0.7, 0.10, 0.4), 0.05, 0.03)
    return c, 2000

def bearer():               # bowed under a great sack, going left
    c = clay(1.0, 4.9, 4.6)
    o, s = V(2.95, 0.0, 0.62), 2.36
    p = person(c, o, s, (0.22, 0.90, 0.0), (-0.05, 1.24, 0.06), (-0.33, 1.20, 0.18), (-0.75, -0.5, 0.6), [(-0.34, 1.02, 0.36), (0.02, 1.54, 0.30)], [(-0.10, 0.10, 0.20), (0.56, 0.09, 0.0)],
               hip_front=(-0.75, -0.1, 0.8), chest_front=(-0.8, -0.8, 0.7), elbows=[(-0.3, -0.7, 0.7), (-0.5, 0.2, 1)], knees=[(-0.9, 0, 0.6), (-0.6, 0, 0.8)], toes=[(-0.9, 0, 0.6), (0.1, 0, 1)], build=1.12)
    w = lambda *q: o + s * V(*q)
    c.ball(w(0.12, 1.42, -0.02), V(0.36, 0.22, 0.21) * s, 0.06, frame((0.35, 1, 0), (0, 0, 1)))
    c.ball(w(0.36, 1.22, -0.03), V(0.19, 0.24, 0.17) * s, 0.12)
    c.limb(w(-0.18, 1.55, 0.10), w(-0.30, 1.42, 0.16), 0.09 * s, 0.05 * s, 0.06)
    c.wrinkle(w(-0.3, 1.0, -0.4), w(0.7, 1.75, 0.5), lambda x, y, z: 0.018 * np.sin(9 * x + 5 * y + 2 * np.sin(4 * y)) * np.clip((y - w(0, 1.28, 0)[1]) * 3, 0, 1))
    return c, 3900

def farm_woman():           # in a bonnet, a ram beside her
    c = clay(4.0, 6.75, 4.0)
    o, s = V(5.05, 0.05, 0.48), 2.06
    skirt(c, o, s, 1.10, 0.034, 11, (0.135, 0.26), seed=21, swirl=0.5)
    p = person(c, o, s, (0, 0.93, 0), (0.0, 1.26, 0.0), (0.0, 1.60, 0.04), (0.1, -0.15, 1), [(-0.23, 0.92, 0.17), (0.34, 0.86, 0.16)], [None, None], woman=True, legs=False,
               elbows=[(-1, -0.2, -0.2), (1, 0, -0.2)], hair=1)
    w = lambda *q: o + s * V(*q)
    c.cloth([(w(0, 1.42, 0), 0.155 * s, 0.11 * s, 0.4), (w(0, 1.08, 0.01), 0.135 * s, 0.11 * s, 0.9)], 9, 0.02 * s, 0.03, 15)
    for i in (0, 1):
        c.path([p[("shoulder", i)], p[("elbow", i)]], [0.085 * s, 0.07 * s], 0.05)
    hd, hf = p["head"], p["head_frame"]
    c.ball(hd + s * (hf[1] * 0.03 - hf[2] * 0.02), V(0.115, 0.125, 0.105) * s, 0.02, hf)
    c.ball(hd + s * (hf[2] * 0.12 - hf[1] * 0.02), V(0.074, 0.092, 0.09) * s, 0.02, hf, cut=True)
    c.ball(hd + s * hf[2] * 0.035, V(0.062, 0.082, 0.07) * s, 0.01, hf)
    c.limb(hd + s * (hf[2] * 0.09), hd + s * (hf[2] * 0.115 - hf[1] * 0.03), 0.02, 0.032, 0.015)
    # The ram: chest, neck, face, curled horns.
    c.ball((6.15, 0.85, 0.35), (0.42, 0.62, 0.42), 0.08)
    c.limb((6.10, 1.1, 0.5), (5.95, 1.72, 0.72), 0.33, 0.22, 0.08)
    c.limb((5.95, 1.78, 0.75), (5.78, 1.52, 1.02), 0.19, 0.10, 0.05)
    for q in (-1, 1):
        for a in np.linspace(0, 5.2, 13):
            r = 0.21 - 0.020 * a
            c.ball((5.98 + q * 0.20 + 0.03 * q * a, 1.80 + r * np.sin(a + 1.2), 0.70 - r * np.cos(a + 1.2)), 0.085 - 0.009 * a, 0.02)
    c.limb((6.05, 0.7, 0.62), (5.98, 0.08, 0.68), 0.13, 0.075, 0.05)
    c.limb((6.36, 0.7, 0.5), (6.40, 0.08, 0.55), 0.13, 0.075, 0.05)
    c.wrinkle((5.6, 0.4, -0.2), (6.75, 1.6, 1.2), lambda x, y, z: 0.018 * np.sin(23 * x) * np.sin(21 * y) * np.sin(22 * z))
    return c, 4200

def prospector():           # sitting low with his staff
    c = clay(6.6, 9.2, 3.4)
    o, s = V(7.55, 0.0, 0.5), 2.05
    p = person(c, o, s, (-0.12, 0.30, -0.02), (-0.04, 0.68, 0.02), (0.10, 1.00, 0.10), (0.6, -0.55, 0.7), [(0.22, 0.24, 0.36), (0.42, 0.72, 0.22)], [(0.02, 0.08, 0.42), (0.40, 0.08, 0.10)],
               hip_front=(0.6, 0, 0.9), chest_front=(0.6, -0.4, 0.9), elbows=[(-0.6, -0.5, 0.6), (0.6, -0.6, 0.2)], knees=[(-0.1, 1, 0.5), (0.5, 1, 0)], toes=[(0.6, 0, 0.8), (1, 0, 0.3)], build=1.08, hair=2, beard=True)
    c.limb((8.15, 2.25, 1.02), (8.70, 0.05, 0.85), 0.055, 0.045, 0.015)
    c.ball((7.2, 0.18, 0.45), (0.55, 0.25, 0.45), 0.06)
    c.ball((8.05, 0.42, 1.18), (0.24, 0.17, 0.17), 0.03)
    return c, 3600

def miner():                # on his hands and one knee, the other leg stretched out behind him
    c = clay(8.6, 15.9, 2.9, step=0.045)
    o, s = V(9.95, 0.0, 0.52), 2.12
    person(c, o, s, (0.60, 0.56, 0.0), (0.14, 0.60, 0.03), (-0.21, 0.50, 0.14), (-0.9, -0.6, 0.6), [(-0.16, 0.07, 0.27), (0.12, 0.07, 0.04)], [(1.12, 0.09, 0.16), (1.62, 0.22, -0.08)],
           hip_front=(-0.2, -1, 0.35), chest_front=(-0.2, -1, 0.35), elbows=[(0.3, 0, 1), (0.9, 0, 0.1)], knees=[(-1, -0.6, 0.4), (0, -1, 0.3)], toes=[(0.8, -0.8, 0.1), (0.9, -0.5, 0)], build=1.12)
    c.ball((11.6, 0.16, 0.55), (0.9, 0.28, 0.42), 0.08)
    # Coral and shells run out into the corner.
    c.path([(13.0, 0.12, 0.45), (14.1, 0.24, 0.40), (14.9, 0.38, 0.42), (15.25, 0.22, 0.45), (15.0, 0.14, 0.5)], [0.10, 0.14, 0.12, 0.09, 0.06], 0.06)
    c.ball((14.2, 0.12, 0.55), (0.55, 0.16, 0.25), 0.06)
    return c, 4200

FIGURES = dict(reclining_worker=reclining_worker, crouching_worker=crouching_worker, young_woman=young_woman, builder=builder, child_left=lambda: child(-1.62, 1, 1, 0.05),
               integrity=integrity, child_right=lambda: child(1.35, 1, 2, 0.05), bearer=bearer, farm_woman=farm_woman, prospector=prospector, miner=miner)


# ---- Ornament ----

def leaf(c, way, side, up0, base, tall, out, wide, k=0.02):
    """An acanthus leaf that climbs from `base` along the bell and curls over: way: outward, side: across it."""
    pts = [(0.0, 0.0, 1.0), (0.30, 0.02, 1.05), (0.58, 0.10, 1.0), (0.80, 0.30, 0.86), (0.95, 0.62, 0.66), (0.96, 0.92, 0.45), (0.84, 1.05, 0.25)]
    at = [base + V(0, up0 + tall * h, 0) + way * (out * r) for h, r, _ in pts]
    for i in range(len(at) - 1):
        a, b = at[i], at[i + 1]
        n = unit(np.cross(side, b - a))
        for q in (-1, 0, 1):
            w0, w1 = wide * pts[i][2], wide * pts[i + 1][2]
            c.limb(a + side * q * w0 * 0.62 + n * 0.02 * (q == 0), b + side * q * w1 * 0.62 + n * 0.02 * (q == 0), w0 * 0.44, w1 * 0.44, k, 0.34, n)
        if i < 5:
            for q in (-1, 1):       # the lobes at its edges
                c.ball(b + side * q * wide * pts[i + 1][2] * 1.02 + way * 0.012, wide * 0.24, k * 0.8)

def scroll(c, m, axis, across, r, thick, turns=2.1, sign=1, k=0.012, wire=0.30):
    """A volute round m, seen along `axis`."""
    up = np.cross(axis, across)
    n = 26
    last = None
    for i in range(n + 1):
        a = i / n * turns * 2 * np.pi
        rr = r * (1 - 0.82 * i / n)
        p = m + across * (sign * rr * np.sin(a)) + up * (rr * np.cos(a)) + axis * 0.10 * r * (i / n)
        if last is not None:
            c.limb(last, p, r * wire * (1 - 0.55 * i / n), r * wire * (1 - 0.55 * i / n), k, thick, axis)
        last = p
    c.ball(m + axis * 0.06, r * 0.20, k)

def capital():
    c = Clay((-1.5, 0, -1.5), (1.5, 2.0, 1.5), 0.030, 0.16)
    def bell(x, y, z):
        r = np.sqrt(x * x + z * z)
        return np.maximum(r - (0.70 + 0.05 * y + 0.10 * np.clip(y - 0.9, 0, 2) ** 2), np.maximum(-y, y - 1.75)) * 0.95
    c.add((-1.1, 0, -1.1), (1.1, 1.8, 1.1), bell, 0)
    for a in range(8):
        w = V(np.cos(a * np.pi / 4), 0, np.sin(a * np.pi / 4)); s = np.cross(V(0, 1, 0), w)
        leaf(c, w, s, 0.02, w * 0.74, 0.72, 0.30, 0.255)
        a += 0.5
        w = V(np.cos(a * np.pi / 4), 0, np.sin(a * np.pi / 4)); s = np.cross(V(0, 1, 0), w)
        leaf(c, w, s, 0.42, w * 0.74, 0.86, 0.32, 0.225)
    for a in range(4):
        d = (a + 0.5) * np.pi / 2
        w = V(np.cos(d), 0, np.sin(d)); s = np.cross(V(0, 1, 0), w)
        c.path([w * 0.80 + V(0, 0.95, 0), w * 0.93 + V(0, 1.30, 0), w * 1.12 + V(0, 1.62, 0)], [0.06, 0.09, 0.11], 0.03)
        for q in (-1, 1):
            scroll(c, w * 1.20 + V(0, 1.48, 0) + s * q * 0.085, s * q, w, 0.23, 0.8, 1.9, q, 0.015)
        leaf(c, w, s, 0.98, w * 0.86, 0.42, 0.24, 0.16)
        d = a * np.pi / 2
        w = V(np.cos(d), 0, np.sin(d)); s = np.cross(V(0, 1, 0), w)
        for q in (-1, 1):
            c.path([w * 0.80 + s * q * 0.40 + V(0, 1.05, 0), w * 0.88 + s * q * 0.34 + V(0, 1.38, 0)], [0.05, 0.06], 0.02)
            scroll(c, w * 0.93 + s * q * 0.19 + V(0, 1.47, 0), w, s, 0.15, 0.7, 1.6, q, 0.012)
        for i in range(6):
            v = i * np.pi / 3
            c.ball(w * 1.08 + V(0, 1.80, 0) + s * 0.10 * np.cos(v) + V(0, 0.10 * np.sin(v), 0), 0.085, 0.015)
        c.ball(w * 1.17 + V(0, 1.80, 0), 0.07, 0.01)
    def abacus(x, y, z):
        ax, az = np.abs(x), np.abs(z)
        lo, hi = np.minimum(ax, az), np.maximum(ax, az)
        side = hi - (0.90 + 0.20 * (lo / 1.05) ** 2)
        return np.maximum(np.maximum(side, (ax + az) * 0.7071 - 1.42), np.abs(y - 1.86) - 0.11 + 0.05 * np.clip(1.86 - y, 0, 1))
    c.add((-1.3, 1.7, -1.3), (1.3, 2.0, 1.3), abacus, 0.01)
    return c, 5000

def pilaster_capital():
    c = Clay((-1.75, 0, -0.2), (1.75, 2.0, 0.85), 0.030, 0.16)
    c.box((0, 0.88, -0.1), (1.24, 0.88, 0.22), 0.02)
    f, s = V(0, 0, 1), V(1, 0, 0)
    for i in range(5):
        leaf(c, f, s, 0.02, V((i - 2) * 0.54, 0, 0.12), 0.72, 0.30, 0.255)
    for i in range(4):
        leaf(c, f, s, 0.42, V((i - 1.5) * 0.54, 0, 0.12), 0.86, 0.32, 0.225)
    for q in (-1, 1):
        w = unit(V(q, 0, 1)); t = np.cross(V(0, 1, 0), w)
        leaf(c, w, t, 0.02, V(q * 1.24, 0, 0.10), 0.72, 0.26, 0.22); leaf(c, w, t, 0.42, V(q * 1.24, 0, 0.10), 0.86, 0.28, 0.2)
        c.path([V(q * 1.15, 1.0, 0.2), V(q * 1.26, 1.35, 0.3), V(q * 1.42, 1.62, 0.42)], [0.06, 0.09, 0.11], 0.03)
        for r in (-1, 1):
            scroll(c, V(q * 1.45, 1.48, 0.44) + t * r * 0.085, t * r, w, 0.23, 0.8, 1.9, r, 0.015)
        for r in (0.24, 0.72):
            scroll(c, V(q * r, 1.47, 0.32), f, s, 0.155, 0.7, 1.6, q if r < 0.5 else -q, 0.012)
    for i in range(6):
        v = i * np.pi / 3
        c.ball(V(0.11 * np.cos(v), 1.80 + 0.11 * np.sin(v), 0.46), 0.09, 0.015)
    c.add((-1.7, 1.7, -0.2), (1.7, 2.0, 0.7), lambda x, y, z: np.maximum(np.maximum(z - (0.36 + 0.20 * (np.abs(x) / 1.5) ** 2), np.abs(x) - 1.50), np.abs(y - 1.86) - 0.11), 0.01)
    return c, 3800

def bracket():
    """Under a balcony's end: top at y 0, its back at z 0, 1.3 out."""
    c = Clay((-0.36, -1.75, -0.1), (0.36, 0.05, 1.5), 0.022, 0.12)
    prof = [(-0.12, 0.10), (-0.14, 0.7), (-0.20, 1.05), (-0.42, 1.18), (-0.60, 1.02), (-0.66, 0.72), (-0.86, 0.46), (-1.12, 0.30)]
    for x in (-0.17, 0.0, 0.17):        # three ribs down its front
        c.path([V(x, y - 0.02, z) for y, z in prof], [0.10, 0.12, 0.13, 0.14, 0.12, 0.11, 0.10, 0.09], 0.02)
    c.add((-0.24, -1.1, 0), (0.24, 0, 1.2), lambda x, y, z: np.maximum(np.abs(x) - 0.22, np.maximum(y, np.maximum(z - 1.08 - 0.75 * np.clip(y + 0.55, -1, 0), -z))) * 0.8, 0.02)
    for q in (-1, 1):
        scroll(c, V(q * 0.24, -0.38, 0.92), V(q, 0, 0), V(0, 0, 1), 0.27, 0.6, 2.0, 1, 0.012)
        scroll(c, V(q * 0.24, -1.02, 0.30), V(q, 0, 0), V(0, 0, 1), 0.19, 0.6, 1.8, -1, 0.012)
    leaf(c, V(0, 0, 1), V(1, 0, 0), -1.0, V(0, 0, 0.62), 0.55, 0.42, 0.17)
    # What hangs below it.
    for i, (y, r) in enumerate(((-1.22, 0.17), (-1.38, 0.15), (-1.53, 0.11), (-1.65, 0.06))):
        c.ball((0, y, 0.14), (r, 0.11, r * 0.9), 0.02)
    return c, 1900

def keystone():
    """The scroll over each arch, with its leaves: the arch's crown is at y 0."""
    c = Clay((-0.85, -0.55, -0.08), (0.85, 1.05, 0.85), 0.024, 0.12)
    c.path([V(0, -0.45, 0.14), V(0, -0.05, 0.26), V(0, 0.42, 0.42)], [0.16, 0.21, 0.27], 0.02)
    for x in (-0.18, 0, 0.18):
        c.path([V(x, -0.42, 0.24), V(x, 0.0, 0.44), V(x, 0.45, 0.62)], [0.05, 0.06, 0.08], 0.02)
    for q in (-1, 1):
        scroll(c, V(q * 0.30, 0.52, 0.40), V(q, 0, 0), V(0, 0, 1), 0.27, 0.8, 2.0, 1, 0.012)
        w = unit(V(q, 0.15, 0.25))
        for a, r in ((0.95, 0.42), (0.45, 0.50), (-0.05, 0.46), (-0.55, 0.38)):
            d = V(q * np.cos(a), np.sin(a), 0)
            c.path([V(q * 0.28, 0.28, 0.16), V(q * 0.28, 0.28, 0.20) + d * r * 0.6, V(q * 0.28, 0.26, 0.10) + d * r], [0.09, 0.115, 0.05], 0.03, flat=0.6, across=(0, 0, 1))
    c.box((0, 0.88, 0.25), (0.62, 0.07, 0.33), 0.02, 0.02)
    return c, 1700

def lion():
    """A lion's head on the main cornice, looking down a little."""
    c = Clay((-0.55, -0.55, -0.05), (0.55, 0.6, 0.85), 0.021, 0.12)
    rng = np.random.default_rng(3)
    c.ball((0, 0, 0.12), (0.40, 0.44, 0.22), 0)
    for ring, (r, z, n, b) in enumerate(((0.41, 0.12, 15, 0.10), (0.33, 0.27, 13, 0.095), (0.25, 0.38, 10, 0.08))):
        for i in range(n):
            a = (i + 0.5 * (ring % 2)) / n * 2 * np.pi
            d = V(np.cos(a), np.sin(a), 0)
            c.limb(d * r * 0.7 + V(0, 0, z), d * r * 1.12 + V(0, -0.05, z - 0.03), b * rng.uniform(0.8, 1.1), b * 0.45, 0.018)
    c.ball((0, 0.02, 0.38), (0.20, 0.23, 0.22), 0.03)
    c.ball((0, -0.09, 0.58), (0.135, 0.11, 0.14), 0.04)
    c.limb((0, 0.08, 0.55), (0, -0.04, 0.70), 0.055, 0.065, 0.02)
    c.ball((0, -0.03, 0.72), (0.06, 0.035, 0.035), 0.01)
    c.ball((0, -0.24, 0.52), (0.10, 0.06, 0.11), 0.03)
    c.ball((0, -0.185, 0.66), (0.10, 0.022, 0.10), 0.015, cut=True)
    for q in (-1, 1):
        c.ball((q * 0.085, 0.13, 0.55), (0.06, 0.028, 0.04), 0.02)
        c.ball((q * 0.085, 0.075, 0.585), (0.035, 0.026, 0.03), 0.01, cut=True)
        c.ball((q * 0.075, -0.10, 0.665), (0.06, 0.05, 0.05), 0.02)
        c.ball((q * 0.21, 0.22, 0.34), (0.07, 0.08, 0.05), 0.02)
    return c, 1500

def swag():
    """Fruit and leaves hung between two brackets, 2.7 wide."""
    c = Clay((-1.4, -0.65, -0.06), (1.4, 0.16, 0.42), 0.024, 0.12)
    rng = np.random.default_rng(8)
    c.box((0, -0.24, 0.0), (1.36, 0.34, 0.05), 0.01)
    for i in range(74):
        t = rng.uniform(-1, 1)
        fat = 0.06 + 0.13 * (1 - t * t)
        a = rng.uniform(0, np.pi)
        m = V(t * 1.18, -0.02 - 0.34 * (1 - t * t) + fat * 0.95 * np.cos(a), 0.06 + fat * 0.95 * np.sin(a))
        if i % 3:
            c.ball(m, rng.uniform(0.045, 0.075), 0.012)
        else:
            d = unit(V(rng.uniform(-1, 1), rng.uniform(-0.6, 0.6), 0.4))
            c.limb(m - d * 0.09, m + d * 0.09, 0.055, 0.02, 0.012, 0.4, unit(V(0, 0.2, 1)))
    for q in (-1, 1):
        for i in range(5):
            c.ball((q * (1.2 + 0.05 * np.cos(i * 1.257)), 0.03 + 0.05 * np.sin(i * 1.257), 0.09), 0.05, 0.01)
        c.path([V(q * 1.2, 0.0, 0.08), V(q * 1.25, -0.22, 0.07), V(q * 1.16, -0.40, 0.07), V(q * 1.24, -0.55, 0.06)], [0.04, 0.05, 0.05, 0.02], 0.01)
    return c, 1700

def rinceau():
    """Two turns of the frieze's scrolling leaves, 2.52 long, that go on in the next."""
    c = Clay((-1.26, -0.56, -0.06), (1.26, 0.56, 0.36), 0.022, 0.12)
    c.box((0, 0, -0.02), (1.4, 0.55, 0.05), 0.0)
    rng = np.random.default_rng(12)
    for m, q in ((-0.63, 1), (0.63, -1)):
        last = None
        for i in range(34):
            a = i / 33 * 4.2 * np.pi
            r = 0.47 * (1 - 0.80 * i / 33)
            p = V(m - np.cos(a) * r * 1.12, q * np.sin(a) * r * 0.98, 0.07 + 0.10 * i / 33)
            if last is not None:
                c.limb(last, p, 0.070 - 0.0009 * i, 0.070 - 0.0010 * i, 0.012)
                if i % 3 != 0:
                    d = unit(V(p[0] - m, p[1], 0))
                    t = unit(p - last)
                    for s, l in ((1, 0.15), (-1, 0.10)):
                        e = p + d * s * l + t * l * 0.8
                        if abs(e[1]) < 0.50:
                            c.limb(p + V(0, 0, 0.01), e + V(0, 0, 0.05), 0.062, 0.030, 0.018, 0.7, (0, 0, 1))
                            c.ball(e + V(0, 0, 0.04), 0.045, 0.012)
            last = p
        for i in range(6):
            v = i * np.pi / 3
            c.ball((m + 0.085 * np.cos(v), 0.085 * np.sin(v), 0.19), 0.062, 0.012)
        c.ball((m, 0, 0.24), 0.05, 0.01)
        for x, y in ((-0.56, -0.42), (0.56, 0.42), (-0.56, 0.42), (0.56, -0.42)):
            for i in range(4):
                a = rng.uniform(0, 6.28)
                c.limb((m + x, q * y, 0.05), (m + x + 0.10 * np.cos(a), q * y + 0.08 * np.sin(a), 0.10), 0.045, 0.02, 0.012)
    c.d[[0, -1]] = np.minimum(c.d[[0, -1]], c.band)
    return c, 3000

ORNAMENT = dict(capital=capital, pilaster_capital=pilaster_capital, bracket=bracket, keystone=keystone, lion=lion, swag=swag, rinceau=rinceau, washington=washington)
PARTS = dict(FIGURES, **ORNAMENT)

# Where nobody sees behind it: only what's farther out than this is kept.
FRONT = dict({n: -0.12 for n in FIGURES}, pilaster_capital=0.0, bracket=0.0, keystone=0.0, lion=0.02, swag=0.02, rinceau=0.02)
# A coarser one too, for farther off: this share of the triangles.
COARSE = 0.22

def oct8(n):
    n = n / np.maximum(np.abs(n).sum(1, keepdims=True), 1e-9)
    e = n[:, :2].copy()
    low = n[:, 2] < 0
    e[low] = ((1 - np.abs(n[:, [1, 0]])) * np.where(n[:, :2] >= 0, 1, -1))[low]
    return np.round(np.clip(e, -1, 1) * 127).astype("i1")

def carve(job):
    """A part's bytes at one level: near or coarse."""
    name, coarse = job
    c, triangles = PARTS[name]()
    p, n, t, light = c.mesh(int(triangles * (COARSE if coarse else 1)), keep_front=FRONT.get(name))
    lo, hi = p.min(0), p.max(0)
    step = np.maximum((hi - lo) / 4095, 1e-9)
    order = np.argsort(np.unique(t.ravel(), return_index=True)[1])       # corners as the triangles meet them: smaller, and kinder to the cache
    rank = np.empty_like(order); rank[order] = np.arange(len(order))
    p, n, light, t = p[order], n[order], light[order], rank[t]
    q = np.round((p - lo) / step).astype(np.int32)
    # Each corner as the step from the one before, a plane per byte: that packs to a third.
    def planes(v, wide):
        d = np.diff(v, prepend=0)
        z = np.where(d >= 0, d * 2, -d * 2 - 1)
        return b"".join(((z >> (8 * k)) & 255).astype("u1").tobytes() for k in range(wide))
    e = oct8(n).astype(np.int32)
    body = b"".join(planes(q[:, k], 2) for k in range(3)) + b"".join(planes(e[:, k], 2) for k in range(2)) + planes(np.round(light * 255).astype(np.int32), 2)
    # Each index as how far back from the newest corner so far.
    index = t.ravel().astype(np.int64)
    newest = np.maximum.accumulate(np.concatenate([[-1], index[:-1]]))
    back = newest + 1 - index
    body += (back & 255).astype("u1").tobytes() + (back >> 8).astype("u1").tobytes()
    return struct.pack("<II6f", len(p), len(t), *lo, *step) + body + b"\0" * (-len(body) % 4)

def look(job):
    name, out = job
    c, _ = PARTS[name]()
    c.look(f"{out}/{name}.png")
    return name

if __name__ == "__main__":
    a = argparse.ArgumentParser(); a.add_argument("--look"); a.add_argument("parts", nargs="*")
    a = a.parse_args()
    names = a.parts or list(PARTS)
    os.makedirs(OUT, exist_ok=True)
    with ProcessPoolExecutor(8) as pool:
        if a.look:
            os.makedirs(a.look, exist_ok=True)
            print(*pool.map(look, [(n, a.look) for n in names]))
        else:
            jobs = [(n, coarse) for n in names for coarse in (False, True)]
            blobs = list(pool.map(carve, jobs))
            for (name, _), x, y in zip(jobs[::2], blobs[::2], blobs[1::2]):
                print(name, struct.unpack_from("<II", x), struct.unpack_from("<II", y))
            for which, file in ((0, "carved_near.bin"), (1, "carved_far.bin")):
                raw = struct.pack("<I", len(names)) + b"".join(blobs[which::2])
                packed = gzip.compress(raw, 9, mtime=0)
                with open(os.path.join(OUT, file), "wb") as f:
                    f.write(packed)
                print(file, len(raw) // 1024, "KB,", len(packed) // 1024, "KB packed")
