"""The Angel of the Waters (after Emma Stebbins, 1873), modelled by code from what photographs show: 2.3 m from the rock to her hair, striding
toward +z, her right hand (-x) held out over the water, lilies in her left, the gown blown back, the wings up and away."""
import math
import numpy as np
from numba import njit, prange
from sculpt import F, smin, smax, clamp, smooth, limb, ball, ridge, wander, outward, join

PITCH, YAW, ROLL = 0.36, -0.16, 0.05
_c, _s = math.cos, math.sin
HEAD = (-0.012, 2.118, 0.085)
_R = (np.array([[_c(YAW), 0, _s(YAW)], [0, 1, 0], [-_s(YAW), 0, _c(YAW)]]) @ np.array([[1, 0, 0], [0, _c(PITCH), -_s(PITCH)], [0, _s(PITCH), _c(PITCH)]])
      @ np.array([[_c(ROLL), -_s(ROLL), 0], [_s(ROLL), _c(ROLL), 0], [0, 0, 1]]))
R = tuple(_R.flatten())


@njit(**F)
def head(px, py, pz):
    """Face and hair, in the head's own space."""
    a, b, c = px - HEAD[0], py - HEAD[1], pz - HEAD[2]
    x = R[0] * a + R[3] * b + R[6] * c
    y = R[1] * a + R[4] * b + R[7] * c
    z = R[2] * a + R[5] * b + R[8] * c
    if x * x + y * y + z * z > 0.085: return math.sqrt(x * x + y * y + z * z) - 0.2
    m = abs(x)
    d = ball(x, y, z, 0, 0.03, -0.015, 0.090, 0.106, 0.110)
    d = smin(d, ball(x, y, z, 0, -0.036, 0.026, 0.067, 0.096, 0.079), 0.035)
    d = smin(d, ball(m, y, z, 0.043, -0.024, 0.060, 0.026, 0.024, 0.024), 0.035)
    d = smin(d, ball(x, y, z, 0, -0.114, 0.074, 0.021, 0.018, 0.018), 0.030)
    # Sockets, the brow over them, the lowered lids.
    d = smax(d, -ball(m, y, z, 0.034, 0.004, 0.108, 0.023, 0.015, 0.018), 0.022)
    d = smin(d, limb(m, y, z, 0.012, 0.027, 0.099, 0.056, 0.024, 0.076, 0.0085, 0.006), 0.016)
    lid = ball(m, y, z, 0.0335, 0.004, 0.081, 0.0185, 0.0150, 0.0165)
    d = smin(d, lid, 0.004)
    d = smin(d, limb(m, y, z, 0.018, -0.0045, 0.0955, 0.050, -0.0035, 0.086, 0.0024, 0.0022), 0.003)
    # Nose and mouth.
    d = smin(d, limb(x, y, z, 0, 0.022, 0.099, 0, -0.028, 0.121, 0.0085, 0.0115), 0.016)
    d = smin(d, ball(m, y, z, 0.0105, -0.034, 0.109, 0.0085, 0.0075, 0.0095), 0.008)
    d = smin(d, ball(m, y, z, 0.0075, -0.0620, 0.0985, 0.0165, 0.0058, 0.0105), 0.006)
    d = smin(d, ball(x, y, z, 0, -0.0745, 0.0970, 0.0185, 0.0070, 0.0105), 0.007)
    d = smax(d, -limb(m, y, z, 0, -0.0683, 0.1100, 0.024, -0.0672, 0.0970, 0.0018, 0.0012), 0.004)
    # Hair: parted in the middle, waved over the temples and ears to a knot at the nape.
    h = ball(x, y, z, 0, 0.038, -0.032, 0.107, 0.110, 0.118)
    along = math.atan2(z + 0.03, y + 0.02)          # over the head from the brow to the nape
    out = m / 0.107
    w = ridge(along * 1.55 + out * 1.7 + 0.22 * math.sin(out * 7 + along * 2.5), 0.55) * 0.0058 + ridge(along * 4.7 + out * 5.0 + 0.3 * math.sin(out * 9), 0.3) * 0.0022
    h = h - w
    h = smax(h, -ball(x, y, z, 0, -0.040, 0.120, 0.068, 0.112, 0.082), 0.014)
    # The roll of waves that frames the face.
    ox, oy, oz = 0.004, 0.122, 0.070
    for k in range(9):
        t = (k + 1) / 9.0
        ang = 0.06 + 1.72 * t
        qx = 0.106 * math.sin(ang) ** 0.92; qy = 0.128 * math.cos(ang) - 0.004 - 0.030 * t * t; qz = 0.074 - 0.030 * t - 0.055 * t * t + 0.007 * math.sin(t * 19.0)
        r0 = 0.0190 + 0.0090 * math.sin(t * 2.9); r1 = 0.0190 + 0.0090 * math.sin((t + 0.11) * 2.9)
        h = smin(h, limb(m, y, z, ox, oy, oz, qx, qy, qz, r0, r1) - 0.0030 * ridge(math.atan2(y, m) * 5.2 + (z + 0.4 * m) * 30.0, 0.35), 0.010)
        ox, oy, oz = qx, qy, qz
    h += math.exp(-(m / 0.005) ** 2) * 0.007 * smooth(0.02, 0.09, y)
    bun = ball(x, y, z, 0, -0.018, -0.140, 0.060, 0.046, 0.044) - 0.0040 * math.sin(math.atan2(y + 0.018, x) * 3 + math.sqrt(x * x + (y + 0.018) ** 2) * 120)
    h = smin(h, bun, 0.014)
    h = smin(h, limb(m, y, z, 0.080, -0.030, -0.040, 0.045, -0.050, -0.110, 0.026, 0.026) - 0.0030 * ridge(m * 26 + y * 34, 0.4), 0.016)
    return smin(d, h, 0.004)


@njit(**F)
def sleeve(x, y, z, ax, ay, az, bx, by, bz, ra, rb, seed):
    """A loose sleeve from shoulder a to past the elbow b, its folds hanging and gathered."""
    dx, dy, dz = bx - ax, by - ay, bz - az
    L2 = dx * dx + dy * dy + dz * dz
    qx, qy, qz = x - ax, y - ay, z - az
    t = clamp((qx * dx + qy * dy + qz * dz) / L2, 0.0, 1.0)
    ex, ey, ez = qx - dx * t, qy - dy * t, qz - dz * t
    d = math.sqrt(ex * ex + ey * ey + ez * ez) - (ra + (rb - ra) * t)
    a = math.atan2(ex, ez)
    return d - 0.0090 * (0.25 + t) * ridge(a * 0.63662 + t * 1.5 + seed + 0.18 * math.sin(a * 2 + seed * 9), 0.45) - 0.0035 * t * ridge(a * 1.27324 - t * 1.6 + seed * 2, 0.3)


@njit(**F)
def forearm(x, y, z, ax, ay, az, bx, by, bz, ra, rb):
    """The close sleeve under it, wrung in soft turns down to the wrist."""
    dx, dy, dz = bx - ax, by - ay, bz - az
    qx, qy, qz = x - ax, y - ay, z - az
    t = clamp((qx * dx + qy * dy + qz * dz) / (dx * dx + dy * dy + dz * dz), 0.0, 1.0)
    ex, ey, ez = qx - dx * t, qy - dy * t, qz - dz * t
    d = math.sqrt(ex * ex + ey * ey + ez * ez) - (ra + (rb - ra) * t)
    return d - 0.0030 * ridge(t * 6.0 + math.atan2(ex, ey) * 0.15915 + 0.3 * math.sin(t * 13), 0.3) * smooth(1.0, 0.85, t) - 0.0030 * smooth(0.955, 0.97, t)


@njit(**F)
def hand(x, y, z, wx, wy, wz, fx, fy, fz, ux, uy, uz, side, curl):
    """A hand at the wrist w, pointing along f, its back facing u; the thumb to `side` of f x u."""
    if (x - wx) ** 2 + (y - wy) ** 2 + (z - wz) ** 2 > 0.09: return math.sqrt((x - wx) ** 2 + (y - wy) ** 2 + (z - wz) ** 2) - 0.2
    sx, sy, sz = fy * uz - fz * uy, fz * ux - fx * uz, fx * uy - fy * ux
    a = ((x - wx) * sx + (y - wy) * sy + (z - wz) * sz) * side
    b = (x - wx) * ux + (y - wy) * uy + (z - wz) * uz
    c = (x - wx) * fx + (y - wy) * fy + (z - wz) * fz
    d = ball(a, b, c, 0.0, 0.0, 0.058, 0.041, 0.019, 0.062)
    d = smin(d, limb(a, b, c, 0, 0, -0.03, 0, 0, 0.02, 0.029, 0.027), 0.03)
    for k in range(4):
        o = (k - 1.5) * 0.0205
        L = 0.088 - 0.007 * abs(k - 1.2) - (0.010 if k == 3 else 0.0)
        cu = curl * (0.7 + 0.22 * k)
        c1 = 0.104 - 0.004 * abs(k - 1); b1 = -0.002
        c2 = c1 + L * 0.48 * math.cos(cu * 0.5); b2 = b1 - L * 0.48 * math.sin(cu * 0.5)
        c3 = c2 + L * 0.52 * math.cos(cu * 1.35); b3 = b2 - L * 0.52 * math.sin(cu * 1.35)
        d = smin(d, limb(a, b, c, -o, b1, c1 - 0.012, -o * 1.15, b2, c2, 0.0118, 0.0102), 0.010)
        d = smin(d, limb(a, b, c, -o * 1.15, b2, c2, -o * 1.2, b3, c3, 0.0102, 0.0075), 0.004)
    d = smin(d, limb(a, b, c, 0.026, -0.006, 0.030, 0.055, -0.018, 0.072, 0.0165, 0.0125), 0.014)
    return smin(d, limb(a, b, c, 0.055, -0.018, 0.072, 0.056, -0.026, 0.104, 0.0120, 0.0085), 0.004)


@njit(**F)
def foot(x, y, z, hx, hy, hz, tx, ty, tz):
    """A bare foot from its heel h to the ball of the toes t."""
    if (x - hx) ** 2 + (y - hy) ** 2 + (z - hz) ** 2 > 0.12: return math.sqrt((x - hx) ** 2 + (y - hy) ** 2 + (z - hz) ** 2) - 0.25
    dx, dy, dz = tx - hx, ty - hy, tz - hz
    d = ball(x, y, z, hx, hy + 0.005, hz, 0.036, 0.040, 0.042)
    d = smin(d, limb(x, y, z, hx, hy + 0.055, hz + 0.02, tx, ty + 0.004, tz, 0.038, 0.026), 0.04)
    d = smin(d, limb(x, y, z, hx, hy, hz, tx, ty, tz, 0.030, 0.026), 0.03)
    l = math.sqrt(dx * dx + dz * dz); ux, uz = dx / l, dz / l
    for k in range(5):
        o = (k - 1.7) * 0.0195
        L = 0.062 - 0.009 * k
        r = 0.0145 if k == 0 else 0.0105 - 0.0006 * k
        bx, bz = tx - uz * o * -1.0, tz + ux * o * -1.0
        d = smin(d, limb(x, y, z, bx, ty - 0.002, bz, bx + ux * L, ty - 0.014, bz + uz * L, r + 0.002, r), 0.010)
    return d


# Joints: her left leg forward (+x), the right heel off the rock.
@njit(**F)
def gown(x, y, z):
    T = 1.47
    t = clamp((T - y) / 1.20, 0.0, 1.12)
    cz = -0.012 - 0.215 * t ** 1.15
    cx = 0.012 * t
    f = math.atan2(x - cx, z - cz)                       # 0 in front, grows to her left
    back = 0.5 - 0.5 * math.cos(f)
    ax = 0.135 + 0.082 * smooth(0.0, 0.24, t) + 0.250 * t ** 1.9
    af = 0.108 + 0.285 * t
    ab = 0.112 + 0.05 * smooth(0.0, 0.2, t) + 0.345 * t ** 1.25
    az = af + (ab - af) * smooth(0.25, 0.75, back)
    u, v = (x - cx) / ax, (z - cz) / az
    k = math.sqrt(u * u + v * v)
    d = (k - 1.0) * min(ax, az) * (0.9 if k < 1 else 1.0)
    # Folds fall from the belt, sweep back with the stride, and break into ruffles at the hem.
    q = f / 6.2831853
    lay = q * 12.0 + 0.62 * math.sin(f + 0.6) + 0.34 * math.sin(2 * f + 2.0) + 0.60 * t * math.sin(f) + 0.16 * math.sin(t * 6 + f * 2)
    calm = 1.0 - 0.72 * math.exp(-((f - 0.20) / 0.33) ** 2) * smooth(0.02, 0.25, t)
    deep = (0.007 + 0.074 * t ** 1.05) * calm * (0.72 + 0.28 * math.sin(f * 5 + 2.2 * t + 1.0))
    fold = ridge(lay, 0.62) * deep + ridge(q * 27.0 + 1.1 * math.sin(f * 3 + 1) + 0.8 * t + 0.3 * math.sin(t * 8 + f * 4), 0.3) * (0.003 + 0.011 * t) * calm
    hem = 0.262 + 0.030 * math.sin(f * 3 + 0.7) + 0.022 * math.sin(lay * 6.2831853 + 0.9) + 0.055 * back
    curl = smooth(hem + 0.17, hem, y)
    fold += curl * (0.034 * ridge(lay * 1.0 + 0.16, 0.2) + 0.020 + 0.014 * ridge(q * 27.0 + 0.4 + 0.8 * t, 0.2)) * (0.45 + 0.55 * back)
    d -= fold
    # The limbs under it: the forward leg presses the cloth smooth.
    leg = limb(x, y, z, 0.095, 1.20, 0.015, 0.075, 0.675, 0.225, 0.108, 0.079)
    leg = smin(leg, limb(x, y, z, 0.075, 0.675, 0.225, 0.045, 0.22, 0.150, 0.077, 0.052), 0.05)
    # (Its own folds: drawn taut from the knee, slanting up to the hip and down behind the shin.)
    s = y * 7.5 + x * 5.0 - z * 6.5
    leg -= 0.0095 * ridge(s * 0.62 + 0.2 * math.sin(y * 9), 0.55) * smooth(1.30, 1.0, y) + 0.004
    d = smin(d, leg, 0.075)
    rear = limb(x, y, z, -0.105, 1.19, -0.02, -0.12, 0.66, -0.04, 0.112, 0.085)
    d = smin(d, rear, 0.11)
    d = smin(d, ball(x, y, z, 0, 1.24, -0.055, 0.178, 0.15, 0.135), 0.10)
    d = max(d, y - T)
    # Hollow under the hem, and the hem itself.
    d = max(d, -max(d + 0.036, y - (hem + 0.20)))
    return smax(d, hem - y, 0.012)


@njit(**F)
def bodice(x, y, z):
    d = ball(x, y, z, 0, 1.70, -0.012, 0.158, 0.205, 0.118)
    d = smin(d, limb(x, y, z, -0.185, 1.875, -0.020, 0.185, 1.875, -0.020, 0.066, 0.066), 0.09)
    d = smin(d, ball(abs(x), y, z, 0.072, 1.700, 0.070, 0.066, 0.070, 0.062), 0.055)
    d = smin(d, limb(x, y, z, 0, 1.86, -0.03, -0.004, 1.99, 0.005, 0.088, 0.052), 0.05)
    # Cloth drawn together under the bosom.
    a = math.atan2(x, y - 1.43)
    fr = smooth(-0.02, 0.05, z)
    reach = smooth(1.50, 1.60, y) * smooth(1.93, 1.80, y)
    d -= (0.0095 * ridge(a * 3.4 + 0.25 * math.sin(y * 17), 0.55) + 0.004 * ridge(a * 8.2, 0.4)) * reach * (0.45 + 0.55 * fr)
    # Its fullness over the belt.
    q = math.atan2(x, z + 0.01)
    puff = ball(x, y, z, 0, 1.522, -0.002, 0.158, 0.056, 0.130) - 0.0105 * ridge(q * 3.3 + 0.4 * math.sin(q * 2), 0.6)
    d = smin(d, puff, 0.028)
    # Bands crossed on the breast.
    if z > 0:
        m = abs(x)
        l1 = abs((m - 0.004) * 0.905 - (y - 1.600) * 0.425)
        band = smooth(0.0145, 0.0085, l1) * smooth(1.585, 1.60, y) * smooth(1.90, 1.86, y)
        d -= 0.0085 * band
        d -= 0.010 * smooth(0.020, 0.010, math.sqrt(x * x + (y - 1.605) ** 2))
    return d


@njit(**F)
def belt(x, y, z):
    k = math.sqrt((x / 0.145) ** 2 + ((z + 0.004) / 0.118) ** 2)
    return smax((k - 1.0) * 0.118, abs(y - 1.468) - 0.021, 0.010) - 0.0016 * math.cos((y - 1.468) * 420)


@njit(**F)
def lily(x, y, z, cx, cy, cz, dx, dy, dz, size):
    """An open flower: six petals curling back from a throat."""
    px, py, pz = x - cx, y - cy, z - cz
    if px * px + py * py + pz * pz > 0.02: return math.sqrt(px * px + py * py + pz * pz) - 0.09
    h = px * dx + py * dy + pz * dz
    ex, ey, ez = px - dx * h, py - dy * h, pz - dz * h
    r = math.sqrt(ex * ex + ey * ey + ez * ez)
    # An angle about the stalk, from any two directions across it.
    ax, ay, az = dy, -dx, 0.0
    l = math.sqrt(ax * ax + ay * ay) + 1e-6
    ax, ay = ax / l, ay / l
    bx, by, bz = ay * dz, -ax * dz, ax * dy - ay * dx
    a = math.atan2(ex * bx + ey * by + ez * bz, ex * ax + ey * ay)
    petal = 0.62 + 0.38 * abs(math.cos(a * 3.0)) ** 0.7
    H = h / size
    want = size * (0.16 + 0.75 * max(H, 0.0) ** 1.8)
    d = abs(r - want) * 0.8 - 0.0048
    return max(max(d, h - size * petal), -h - size * 0.25)


@njit(**F)
def angel(x, y, z):
    d = min(gown(x, y, z), belt(x, y, z))
    d = smin(d, bodice(x, y, z), 0.006)
    d = min(d, head(x, y, z))
    # Right arm: out over the water, the palm down.
    d = smin(d, sleeve(x, y, z, -0.215, 1.865, -0.015, -0.325, 1.575, 0.045, 0.079, 0.088, 0.2), 0.030)
    cuff = sleeve(x, y, z, -0.325, 1.575, 0.045, -0.325, 1.515, 0.165, 0.084, 0.080, 0.7)
    cuff = smin(cuff, limb(x, y, z, -0.330, 1.52, 0.09, -0.350, 1.400, 0.075, 0.058, 0.036) - 0.006 * ridge(math.atan2(x + 0.335, z - 0.09) * 1.3, 0.5), 0.05)
    d = smin(d, cuff, 0.035)
    d = smin(d, forearm(x, y, z, -0.325, 1.560, 0.06, -0.285, 1.475, 0.365, 0.055, 0.0300), 0.012)
    d = min(d, hand(x, y, z, -0.284, 1.474, 0.368, 0.10, -0.30, 0.9487, 0.031, 0.9535, 0.2982, -1.0, 0.55))
    # Left arm: down at her side, a stem of lilies in the fingers.
    d = smin(d, sleeve(x, y, z, 0.215, 1.865, -0.015, 0.325, 1.570, -0.005, 0.079, 0.088, 0.45), 0.030)
    c2 = sleeve(x, y, z, 0.325, 1.570, -0.005, 0.345, 1.475, 0.055, 0.084, 0.078, 0.1)
    c2 = smin(c2, limb(x, y, z, 0.335, 1.53, -0.02, 0.352, 1.345, -0.050, 0.060, 0.036) - 0.006 * ridge(math.atan2(x - 0.34, z + 0.03) * 1.3, 0.5), 0.05)
    d = smin(d, c2, 0.035)
    d = smin(d, forearm(x, y, z, 0.330, 1.550, 0.01, 0.335, 1.275, 0.175, 0.055, 0.0300), 0.012)
    d = min(d, hand(x, y, z, 0.335, 1.273, 0.176, -0.05, -0.9100, 0.4117, 0.9660, 0.0580, 0.2520, 1.0, 1.0))
    stem = limb(x, y, z, 0.318, 1.10, 0.235, 0.335, 1.42, 0.215, 0.0075, 0.0075)
    stem = min(stem, limb(x, y, z, 0.335, 1.42, 0.215, 0.360, 1.585, 0.205, 0.0075, 0.0065))
    stem = min(stem, limb(x, y, z, 0.335, 1.42, 0.215, 0.300, 1.505, 0.245, 0.0065, 0.006))
    stem = min(stem, limb(x, y, z, 0.330, 1.36, 0.217, 0.385, 1.445, 0.240, 0.0065, 0.006))
    d = min(d, stem)
    d = min(d, lily(x, y, z, 0.365, 1.605, 0.205, 0.35, 0.82, 0.454, 0.088))
    d = min(d, lily(x, y, z, 0.292, 1.525, 0.258, -0.36, 0.55, 0.754, 0.085))
    d = min(d, lily(x, y, z, 0.398, 1.462, 0.252, 0.60, 0.40, 0.693, 0.082))
    for k in range(5):     # long leaves
        a = k * 1.9; h = 1.18 + 0.045 * k
        d = min(d, limb(x, y, z, 0.325, h, 0.222, 0.325 + 0.055 * math.cos(a), h + 0.11, 0.222 + 0.055 * math.sin(a), 0.0095, 0.003))
    # Ankles and bare feet.
    d = smin(d, limb(x, y, z, 0.050, 0.42, 0.185, 0.036, 0.105, 0.145, 0.056, 0.032), 0.004)
    d = min(d, smin(foot(x, y, z, 0.034, 0.045, 0.125, 0.050, 0.020, 0.262), limb(x, y, z, 0.050, 0.42, 0.185, 0.036, 0.090, 0.140, 0.056, 0.031), 0.03))
    d = min(d, smin(foot(x, y, z, -0.112, 0.120, -0.365, -0.120, 0.022, -0.265), limb(x, y, z, -0.12, 0.55, -0.12, -0.112, 0.175, -0.345, 0.055, 0.031), 0.03))
    return d


@njit(parallel=True, fastmath=True)
def field(lo, n, step):
    out = np.empty((n[0], n[1], n[2]), np.float32)
    for i in prange(n[0]):
        for j in range(n[1]):
            for k in range(n[2]):
                out[i, j, k] = angel(lo[0] + i * step, lo[1] + j * step, lo[2] + k * step)
    return out


@njit(parallel=True, fastmath=True)
def rock_field(lo, n, step):
    out = np.empty((n[0], n[1], n[2]), np.float32)
    for i in prange(n[0]):
        for j in range(n[1]):
            for k in range(n[2]):
                x, y, z = lo[0] + i * step, lo[1] + j * step, lo[2] + k * step
                d = ball(x, y, z, 0, -0.300, -0.02, 0.60, 0.345, 0.60)
                # Broken faces: a few flat cuts, and roughness.
                for c in range(14):
                    a = c * 2.399; e = 0.15 + 0.75 * ((c * 0.618) % 1.0)
                    nx, ny, nz = math.cos(a) * math.cos(e), math.sin(e), math.sin(a) * math.cos(e)
                    d = smax(d, x * nx + (y + 0.300) * ny + (z + 0.02) * nz - (0.555 - 0.235 * ny * ny - 0.03 * ((c * 0.37) % 1.0)), 0.018)
                d -= 0.007 * wander(x * 9 + z * 4) * wander(z * 11 - y * 7) + 0.003 * wander(x * 31 + y * 17) * wander(z * 27 - x * 9)
                out[i, j, k] = max(d, -0.36 - y)
    return out


def unit(v): v = np.asarray(v, float); return v / np.linalg.norm(v)


def feather(o, d, across, up, length, wide, droop, tip=0.5, cells=(9, 4), thick=0.0045, twist=0.12):
    """A feather from o along d, `across` its width, arched toward -up; two skins with a shaft down the middle."""
    n, m = cells
    P = []
    for side in (1, -1):
        for i in range(n + 1):
            t = i / n
            t = 1 - (1 - t) ** 1.35
            w = wide * min(1.0, 0.5 + 2.0 * t) * max(0.0, 1 - max(0.0, (t - (1 - tip)) / tip) ** 2.2) ** 0.5
            c = np.asarray(o) + d * length * t - up * droop * t * t
            for j in range(m + 1):
                a = j / m * 2 - 1
                h = thick * (1.2 - 0.95 * a * a) * side * (1 - 0.6 * t) + 0.0045 * math.exp(-(a / 0.2) ** 2) * (side > 0) * (1 - t)
                h -= wide * 0.16 * a * a * abs(a)                                   # cupped
                P.append(c + across * (a * w) + up * (h + twist * a * w) - d * (0.25 * wide * a * a * (t > 0.3)))
    P = np.array(P); f = []; row = m + 1; half = (n + 1) * row
    for s in (0, 1):
        for i in range(n):
            for j in range(m):
                a = s * half + i * row + j
                q = [[a, a + 1, a + row + 1], [a, a + row + 1, a + row]]
                f += q if s == 0 else [t[::-1] for t in q]
    for i in range(n):
        for j, flip in ((0, 0), (m, 1)):
            a = i * row + j; q = [[a, a + row, a + half + row], [a, a + half + row, a + half]]
            f += [t[::-1] for t in q] if flip else q
    return P, np.array(f)


def wing(s, fine=2):
    """Her wing on side s (+1: her left)."""
    X = lambda x, y, z: np.array([s * x, y, z])
    root, elbow, wrist, tip = X(0.085, 1.775, -0.11), None, X(0.345, 2.225, -0.185), X(0.80, 2.335, -0.435)
    curve = lambda t: ((1 - t) ** 3 * root + 3 * (1 - t) ** 2 * t * X(0.045, 1.96, -0.40) + 3 * (1 - t) * t * t * X(0.165, 2.175, -0.36) + t ** 3 * wrist)
    hand_ = lambda t: wrist * (1 - t) ** 2 + 2 * t * (1 - t) * X(0.505, 2.315, -0.15) + tip * t * t
    d_in, d_mid, d_out = unit(X(0.10, -0.84, -0.53)), unit(X(0.42, -0.36, -0.83)), unit(X(0.875, 0.105, -0.47))
    parts = []
    cells = [(4, 2), (6, 2), (9, 4)][fine]
    def put(o, d, edge, length, wide, lift, droop, tip=0.5, twist=0.10, cells=cells):
        up = unit(np.cross(edge, d)) * s                  # the upper (back) face
        across = unit(np.cross(d, up))
        parts.append(feather(o + up * lift, d, across, up, length, wide, droop, tip, cells, twist=twist * s))
    mix = lambda a, b, t: unit(a * (1 - t) + b * t)
    P, S = 10, 9
    for i in range(P):
        t = i / (P - 1)
        o = hand_(t); e = unit(hand_(min(t + .02, 1)) - hand_(max(t - .02, 0)))
        put(o, mix(d_mid, d_out, t ** 0.75), e, 0.60 + 0.34 * t ** 0.8, 0.066 - 0.014 * t, 0.0012 * i, 0.055, 0.30)
    for i in range(S):
        t = i / S
        o = curve(t); e = unit(curve(min(t + .02, 1)) - curve(max(t - .02, 0)))
        put(o, mix(d_in, d_mid, t ** 1.3), e, 0.40 + 0.18 * t, 0.058, 0.0, 0.03, 0.26)
    # Coverts, on both faces: three rows of shorter ones, like slates.
    for face in (1, -1):
        for row, (n, share, wide, lift) in enumerate([(17, 0.60, 0.050, 0.011), (18, 0.41, 0.045, 0.020), (20, 0.26, 0.038, 0.028), (22, 0.14, 0.033, 0.034)][:[0, 2, 4][fine]]):
            for i in range(n):
                u = (i + 0.5 * (row % 2)) / (n - 1)
                if u > 1: continue
                if u < 0.5: t = u * 2; o = curve(t); e = unit(curve(min(t + .02, 1)) - curve(max(t - .02, 0))); d = mix(d_in, d_mid, t ** 1.3); L = 0.40 + 0.18 * t
                else: t = u * 2 - 1; o = hand_(t); e = unit(hand_(min(t + .02, 1)) - hand_(max(t - .02, 0))); d = mix(d_mid, d_out, t ** 0.75); L = 0.58 + 0.16 * t
                put(o, d, e, L * share, wide, lift * face, 0.02 * share, 0.42, twist=0.10 * face, cells=[(3, 2), (4, 2), (5, 2)][fine])
    # The arm along the front edge.
    ring = [6, 10, 12][fine]; path = [curve(t) for t in np.linspace(0, 1, 9)] + [hand_(t) for t in np.linspace(0.12, 1, 8)] + [tip + d_out * 0.93 * t for t in (0.12, .3, .5, .7, .86)]
    radius = np.interp(np.linspace(0, 1, len(path)), [0, .15, .38, .7, 1], [.055, .046, .040, .022, .006])
    V, f = [], []
    for i, c in enumerate(path):
        a = unit(path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]); u = unit(np.cross(a, X(0, 0, 1) if abs(a[2]) < .8 else X(0, 1, 0))); w = np.cross(a, u)
        for j in range(ring): b = j / ring * 2 * math.pi; V.append(c + (u * math.cos(b) + w * math.sin(b)) * radius[i])
    for i in range(len(path) - 1):
        for j in range(ring): a, b = i * ring + j, i * ring + (j + 1) % ring; f += [[a, b, b + ring], [a, b + ring, a + ring]]
    parts.append(outward(np.array(V), np.array(f)))
    return join(*[outward(*p) for p in parts])
