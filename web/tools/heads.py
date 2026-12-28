"""Heads: the face, ears, hair and glasses that tailor.py gives the crowd and show_dancer.py the dancers.

One face for everybody, sculpted here; person.wgsl (deform) makes it each person's own, and face.wgsl paints it. Lengths are
in millimeters from between the eyes, x to the left, y up, z ahead; `place` puts them in figure.bin's bind space (meters).
face.wgsl knows where these features are (EYE, MOUTH, the hairline): change both.
"""
from math import sin, cos, pi, exp, sqrt, radians
import numpy as np

EYES_AT = 1.685
EYE = (31.5, 0.0)
MOUTH = -67.0

# The head's sections: height, front, half width, where it's widest, back.
SECTIONS = np.array([
    (-116, 52, 5, 44, 38), (-113, 72, 20, 34, 0), (-108, 84, 30, 26, -20), (-101, 91, 39.5, 19, -36), (-91, 94, 48, 14, -47),
    (-80, 94.5, 54.5, 11, -56), (-67, 95.5, 60, 8, -63), (-52, 95, 65, 5, -71), (-38, 94, 69, 3, -79), (-22, 94, 72.5, 0, -87),
    (0, 95, 74.5, -3, -95), (18, 98, 75.5, -5, -101), (35, 97.5, 76.5, -8, -105), (55, 95, 77, -10, -107), (74, 90, 75.5, -10, -105),
    (92, 82, 70.5, -10, -99), (108, 69, 61, -10, -88), (120, 50, 48, -10, -72), (129, 24, 28, -10, -45), (133, -6, 3, -10, -14)], float)


def section(y):
    """Front, half width, widest and back at a height, smoothly."""
    ys = SECTIONS[:, 0]
    y = min(max(y, ys[0]), ys[-1])
    i = min(int(np.searchsorted(ys, y, 'right')) - 1, len(ys) - 2)
    h = ys[i + 1] - ys[i]
    t = (y - ys[i]) / h
    a, b = SECTIONS[i, 1:], SECTIONS[i + 1, 1:]

    def slope(k):
        if k in (0, len(ys) - 1):
            return (SECTIONS[1, 1:] - SECTIONS[0, 1:]) / (ys[1] - ys[0]) if k == 0 else (SECTIONS[-1, 1:] - SECTIONS[-2, 1:]) / (ys[-1] - ys[-2])
        d0 = (SECTIONS[k, 1:] - SECTIONS[k - 1, 1:]) / (ys[k] - ys[k - 1])
        d1 = (SECTIONS[k + 1, 1:] - SECTIONS[k, 1:]) / (ys[k + 1] - ys[k])
        return np.where(d0 * d1 > 0, 2 * d0 * d1 / np.where(d0 + d1 == 0, 1, d0 + d1), 0)
    m0, m1 = slope(i) * h, slope(i + 1) * h
    return a * (2 * t**3 - 3 * t**2 + 1) + m0 * (t**3 - 2 * t**2 + t) + b * (3 * t**2 - 2 * t**3) + m1 * (t**3 - t**2)


def on_head(t, y, off=0.0):
    """The bare head's surface at angle t (0 ahead) and height y, `off` out from it."""
    front, wide, mid, back = section(y)
    s, c = sin(t), cos(t)
    deep = (front - mid) if c > 0 else (mid - back)
    # (A little squarer than an ellipse, as heads are.)
    p = np.array([wide * np.copysign(abs(s)**.94, s), y, mid + deep * np.copysign(abs(c)**.94, c)])
    if off:
        n = np.array([s / max(wide, 8), 0, c / max(deep, 8)])
        p += off * n / np.linalg.norm(n)
    return p


def place(p):
    return np.array([p[0], p[1], p[2]]) / 1000 + np.array([0, EYES_AT, 0])


def curve(points, x):
    xs, ys = zip(*points)
    if x <= xs[0] or x >= xs[-1]:
        return ys[0] if x <= xs[0] else ys[-1]
    i = max(k for k in range(len(xs)) if xs[k] <= x)
    t = (x - xs[i]) / (xs[i + 1] - xs[i])
    return ys[i] + (ys[i + 1] - ys[i]) * t * t * (3 - 2 * t)


def hill(x, y, a, b, rx, ry):
    return exp(-((abs(x) - a) / rx)**2 - ((y - b) / ry)**2)


# How far the nose stands out along its ridge.
RIDGE = [(-52, 0), (-48.5, 2), (-46, 7.5), (-43.5, 14), (-40, 19), (-36, 20.5), (-31, 19), (-23, 14), (-14, 9), (-5, 5), (3, 2), (12, 0)]


def sculpt(p, small=1.0):
    """Features on the bare head. small: how strong the grown-up ones are (the dancers' are finer)."""
    x, y, z = p
    if z < 20:
        return p
    k = min(1, (z - 20) / 25)
    a = abs(x)
    d = 0.0
    # Brow and forehead, the root of the nose, temples.
    d += 2.6 * small * hill(x, y, 27, 17, 20, 7) + 1.6 * small * hill(x, y, 0, 17, 13, 8) - 3.0 * hill(x, y, 0, 3, 13, 9)
    d += 1.5 * hill(x, y, 22, 42, 26, 16) - 2.0 * small * hill(x, y, 62, 14, 12, 17)
    # Sockets.
    d -= 10.5 * hill(x, y, 26, 3, 17, 11) + 4.0 * hill(x, y, 44, 1, 10, 9)
    # Cheekbones, and what's fuller below them.
    d += 4.6 * hill(x, y, 45, -23, 17, 13) + 2.6 * hill(x, y, 34, -36, 16, 15)
    d -= 1.7 * small * exp(-((a - (20 + .42 * max(0, -40 - y))) / 3.6)**2) * exp(-((y + 53) / 13)**2)
    # The mouth's mound, the lips, the chin.
    d += 3.6 * hill(x, y, 0, -62, 26, 17)
    d += 2.9 * hill(x, y, 5, -62.6, 13, 3.4) + 3.7 * hill(x, y, 0, -72.2, 15, 4.2)
    d -= 2.7 * exp(-((y - MOUTH - .0016 * x * x) / 1.7)**2) * max(0, 1 - (a / 27)**4)
    d -= 1.5 * hill(x, y, 27, -67, 5, 6)
    d -= 3.0 * hill(x, y, 0, -81, 18, 4.6) + .0
    d += 4.4 * hill(x, y, 0, -94, 17, 9)
    d -= .7 * hill(x, y, 0, -54, 3, 6)
    z += d * k
    # The nose: a ridge, its tip, and the wings.
    ridge = curve(RIDGE, y)
    wide = curve([(-46, 11.5), (-38, 11), (-28, 8.5), (-15, 7.5), (0, 8.5), (10, 11)], y)
    nose = ridge * exp(-(a / wide)**2.5)
    wing = 9.5 * exp(-((a - 12.8) / 5.4)**2 - ((y + 39.5) / 6.2)**2)
    z += (nose**3 + wing**3)**(1 / 3) if nose + wing > .01 else 0
    # An eyeball under its lids.
    r2 = 15.5**2 - (a - EYE[0] - .5)**2 - (y - EYE[1])**2
    if r2 > 0:
        ball = 66.6 + sqrt(r2)
        h = 2.2
        # (A smooth maximum.)
        m = max(z, ball)
        e = max(h - abs(z - ball), 0) / h
        z = m + e * e * h * .25
    # The tip hangs a little over the lip.
    return np.array([x, y - 1.2 * hill(x, y, 0, -44, 12, 3), z])


COLUMNS = [0, 1.7, 3.4, 5.2, 7, 8.9, 10.9, 13, 15.4, 18, 20.8, 23.8, 27, 30.4, 34, 38, 42.5, 47.5, 53, 60, 69, 80, 95, 118, 148, 180]
ROWS = [-116, -112, -107, -101, -96, -91, -86, -82, -78.5, -75.5, -73, -70.5, -68.4, -67, -65.6, -64, -61.5, -58.5, -55, -51.5, -48.5, -46, -43.5,
        -41, -38, -35, -31.5, -27.5, -23, -18.5, -14.5, -11, -8, -5.2, -2.4, .4, 3.2, 6, 9, 12.5, 16.5, 21, 26.5, 34, 45, 60, 78, 97, 114, 126, 133]
FACE_ROWS = [None, [-116, -106, -94, -83, -74, -67, -60, -51, -45, -38, -30, -20, -10, 0, 10, 20, 34, 60, 95, 120, 133],
             [-116, -92, -60, -36, -10, 20, 70, 133], [-116, -78, -34, 24, 133]]
FACE_COLUMNS = [None, [0, 5, 10.5, 17, 24, 32, 41, 53, 72, 105, 142, 180], [0, 22, 50, 105, 180], [0, 50, 110, 180]]


def around(columns):
    right = [radians(c) for c in columns]
    return right + [-t for t in right[-2:0:-1]]


def face(m, tag, level, small=1.0):
    rows = FACE_ROWS[level] or ROWS
    turns = around(FACE_COLUMNS[level] or COLUMNS)
    m.rings(tag, [[place(sculpt(on_head(t, y), small)) for t in turns] for y in rows])


def ears(m, tag, level):
    """A rim, the fold in it, the hollow and the lobe, standing off a little toward the back."""
    n = (18, 9)[level]
    profile = [(0, 2.5), (.36, 2.2), (.55, 6.5), (.70, 7.6), (.80, 6.2), (.92, 9.0), (1.0, 6.5), (.86, 0), (.5, -6)] if level == 0 else [(0, 3), (.6, 5), (.9, 9), (1, 6), (.6, -5)]
    for s in (-1, 1):
        rings = []
        for v, out in profile:
            ring = []
            for i in range(n):
                t = 2 * pi * i / n * s
                # Wider above; the lobe soft and flat.
                y, z = 30 * v * cos(t), 17 * v * sin(t) * (1 + .22 * cos(t))
                low = max(0, -cos(t))**2
                x = 73.5 + out * (1 - .35 * low * (v > .4)) - .46 * z - (.0 if y > 0 else .05 * -y)
                ring.append(place((s * x, y - 16 + .16 * z, z - 13 + .12 * y)))
            rings.append(ring)

        def shade(x, y, z):
            q = np.hypot((y - EYES_AT) * 1000 + 16, ((z * 1000) + 13) * 1.7)
            return .5 + .5 * min(1, abs(q - 11) / 12) if q < 22 else 1
        m.rings(tag, rings, shade)


# Where hair begins, by angle: the forehead, the temples, before the ears, over them, down the neck.
HAIRLINE = [(0, 66), (12, 67), (22, 71), (32, 69), (41, 57), (49, 36), (56, 11), (62, -10), (70, -14), (78, -12), (84, 6), (93, 21), (103, 17), (112, -8), (122, -38), (140, -56), (180, -60)]


def hair(m, tag, level):
    """Short hair, close at the sides, its edge on the hairline. The color's last fifth (shade 0..1) is the edge, which the shader frays."""
    degrees = ([0, 6, 12, 18, 24, 29, 34, 39, 44, 48, 52, 56, 60, 65, 70, 74, 78, 83, 92, 101, 107, 113, 119, 126, 138, 158, 180], [0, 14, 27, 38, 47, 56, 66, 78, 95, 112, 130, 180],
               [0, 35, 60, 110, 180], [0, 60, 120, 180])[level]
    steps = ([0, .05, .13, .23, .34, .46, .58, .70, .82, .92, 1.0, 1.0], [0, .1, .3, .55, .8, 1.0, 1.0], [0, .3, .7, 1.0], [0, .5, 1.0])[level]
    turns = around(degrees)
    rows, ends = [], {}
    for j, s in enumerate(steps):
        last = j == len(steps) - 1 and level < 2
        ring = []
        for t in turns:
            d = abs(t) * 180 / pi
            low = curve(HAIRLINE, d)
            y = 137 + (low - 137) * s**.85 if s else 138
            top = max(0, min(1, (y - 20) / 90))
            off = (3.5 + 8.5 * top + 2.0 * max(0, cos(t)) * top) * (1 - s**6 * .72)
            p = on_head(t, min(y, 133), -5 if last else off)
            p[1] = y + (9 * (1 - s) if s < .6 else 0) * 0 + (min(off, 9) if s < .25 else 0) * (1 - s * 4 if s < .25 else 0)
            # (Closed at the crown.)
            ring.append(place(p if s else (0, p[1] + 2, -10)))
        rows.append(ring)
        ends[j] = s
    n = len(turns)
    # (`rings` wants the lowest first.)
    count = [0]

    def shade(x, y, z):
        j = len(steps) - 1 - count[0] // n
        count[0] += 1
        return 1 - max(0, (ends[j] - .75) / .25) * .9 if level < 2 else 1
    m.rings(tag, rows[::-1], shade)


def long_hair(m, tag, level):
    """Hair to the jaw, parted from the face; the shader makes it longer, or curls it."""
    degrees = ([0, 8, 16, 24, 32, 39, 45, 49, 51.5, 54, 58, 64, 71, 79, 88, 98, 109, 121, 134, 148, 164, 180], [0, 20, 36, 47, 52, 58, 72, 92, 115, 145, 180], [0, 40, 54, 100, 180])[level]
    steps = ([0, .06, .13, .21, .30, .39, .48, .57, .66, .75, .84, .92, .97, 1.0, 1.0], [0, .12, .3, .5, .72, .92, 1.0, 1.0], [0, .3, .7, 1.0])[level]
    turns = around(degrees)
    rows = []
    for j, s in enumerate(steps):
        last = j == len(steps) - 1 and level < 2
        ring = []
        for t in turns:
            d = abs(t) * 180 / pi
            low = curve([(0, 57), (16, 60), (32, 54), (45, 38), (49, 20), (51.5, -40), (54, -96), (60, -112), (90, -118), (180, -122)], d)
            y = 138 + (low - 138) * s
            top = max(0, min(1, (y - 10) / 90))
            # It falls straight from where the head is widest, turning in at the ends.
            fall = max(0, min(1, -y / 110))
            off = 10 + 6 * top + 7 * sin(pi * min(1, fall * 1.15)) - 9 * max(0, fall - .72) / .28
            off *= 1 + .16 * sin(t * 9 + y * .02) * (1 - top)
            if d < 50:
                off = (3 + 9 * top) * (1 - s**6 * .8)
            elif d < 56:
                off *= .62
            p = on_head(t, max(min(y, 133), -4), -6 if last else off)
            p[1] = y + (13 * (1 - s * 6) if s < 1 / 6 else 0)
            p[2] -= 9 * fall if d < 90 else 0
            ring.append(place(p if s else (0, p[1] + 2, -10)))
        rows.append(ring)
    n = len(turns)
    count = [0]

    def shade(x, y, z):
        j = len(steps) - 1 - count[0] // n
        count[0] += 1
        return 1 - max(0, (steps[j] - .84) / .16) * .9 if level < 2 else 1
    m.rings(tag, rows[::-1], shade)


def glasses(m, tag, level):
    n = (22, 10)[level]
    thick, sides = (.0019, 5) if level == 0 else (.0024, 4)

    def rim(s):
        path = []
        for i in range(n + 1):
            t = 2 * pi * i / n
            x = 33.5 + 24 * np.copysign(abs(cos(t))**.72, cos(t))
            y = -4 + 19.5 * np.copysign(abs(sin(t))**.78, sin(t)) - .6 * (sin(t) < 0)
            path.append(place((s * x, y, 100.5 - .0052 * x * x + .06 * y)))
        return path
    for s in (-1, 1):
        m.cord(tag, rim(s), thick, sides)
        m.cord(tag, [place(p) for p in [(s * 57, 4, 84.5), (s * 63, 5, 74), (s * 70, 5, 40), (s * 77, 4, 0), (s * 78, 0, -12), (s * 77, -9, -20)]], thick, sides)
    m.cord(tag, [place((x, 3 + 2.4 * cos(x / 7), 101.5 - .01 * x * x)) for x in np.linspace(-10, 10, 5)], thick, sides)
