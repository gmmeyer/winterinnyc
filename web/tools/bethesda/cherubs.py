"""Temperance, Purity, Health and Peace: four children about the stem that carries the angel's basin, each facing outward (their own +z)."""
import math
import numpy as np
from numba import njit, prange
from sculpt import F, smin, smax, clamp, smooth, limb, ball, ridge, wander

# Each: right elbow, right hand, left elbow, left hand, right knee, right ankle, left knee, left ankle, how the head turns and nods, the side the cloth falls.
POSES = np.array([
    [-.250, .845, .040, -.300, 1.070, .070, .215, .640, -.030, .115, .500, .070, -.072, .275, .055, -.080, .055, .000, .075, .255, .020, .085, .055, -.050, .35, .10, 1.0],
    [-.205, .640, .050, -.030, .560, .165, .205, .640, .050, .040, .600, .170, -.065, .260, .045, -.075, .055, -.020, .070, .290, .085, .050, .055, .060, -.12, .32, -1.0],
    [-.215, .640, -.020, -.130, .500, .085, .245, .860, .020, .235, 1.085, .075, -.070, .255, .020, -.080, .055, -.050, .072, .275, .060, .085, .055, .010, -.40, .05, -1.0],
    [-.205, .625, .030, -.190, .440, .110, .195, .660, .060, .035, .735, .170, -.070, .285, .080, -.050, .055, .050, .070, .255, .020, .080, .055, -.040, .22, .26, 1.0]])
STEM = 0.50   # how far from the middle they stand


@njit(**F)
def child(x, y, z, q):
    if x * x + z * z > 0.30 or y > 1.3: return math.sqrt(x * x + z * z + max(y - 1.0, 0.0) ** 2) - (0.36 if y < 1.0 else 0.0) + 0.02
    d = ball(x, y, z, 0, 0.600, 0.030, 0.122, 0.140, 0.112)
    d = smin(d, ball(x, y, z, 0, 0.745, 0.008, 0.124, 0.110, 0.092), 0.06)
    d = smin(d, limb(x, y, z, -0.095, 0.815, 0, 0.095, 0.815, 0, 0.052, 0.052), 0.05)
    d = smin(d, ball(abs(x), y, z, 0.052, 0.455, -0.045, 0.074, 0.080, 0.068), 0.04)
    d = smin(d, limb(x, y, z, 0, 0.83, 0, 0, 0.90, 0.01, 0.046, 0.044), 0.03)
    d = smax(d, -ball(x, y, z, 0, 0.585, 0.150, 0.010, 0.010, 0.012), 0.012)
    for s in range(2):
        o = s * 6; h = -1.0 if s == 0 else 1.0
        ex, ey, ez, wx, wy, wz = q[o], q[o + 1], q[o + 2], q[o + 3], q[o + 4], q[o + 5]
        d = smin(d, limb(x, y, z, h * 0.122, 0.808, 0, ex, ey, ez, 0.048, 0.039), 0.022)
        d = smin(d, limb(x, y, z, ex, ey, ez, wx, wy, wz, 0.041, 0.026), 0.012)
        lx, ly, lz = wx - ex, wy - ey, wz - ez; l = math.sqrt(lx * lx + ly * ly + lz * lz); lx /= l; ly /= l; lz /= l
        d = smin(d, ball(x, y, z, wx + lx * .034, wy + ly * .034, wz + lz * .034, 0.028, 0.028, 0.028), 0.014)
        for k in range(4):
            a = (k - 1.5) * 0.014
            bx, by, bz = wx + lx * .050 + a * (1 - abs(lx)), wy + ly * .050 + a * 0.3, wz + lz * .050 + a * (1 - abs(lz)) * 0.5
            d = smin(d, limb(x, y, z, bx, by, bz, bx + lx * .036, by + ly * .036 - 0.010, bz + lz * .036, 0.0092, 0.0072), 0.006)
        o = 12 + s * 6
        kx, ky, kz, ax, ay, az = q[o], q[o + 1], q[o + 2], q[o + 3], q[o + 4], q[o + 5]
        d = smin(d, limb(x, y, z, h * 0.058, 0.47, 0, kx, ky, kz, 0.079, 0.054), 0.035)
        d = smin(d, limb(x, y, z, kx, ky, kz, ax, ay, az, 0.054, 0.033), 0.016)
        d = smin(d, ball(x, y, z, kx, ky - 0.095, kz - 0.020, 0.045, 0.062, 0.045), 0.025)
        d = smin(d, limb(x, y, z, ax, ay - 0.022, az - 0.008, ax + h * 0.018, ay - 0.034, az + 0.088, 0.031, 0.023), 0.018)
        for k in range(5):
            a = (k - 2) * 0.0115
            d = smin(d, ball(x, y, z, ax + h * 0.020 + a, ay - 0.040, az + 0.112 - abs(a) * 0.4, 0.0085, 0.0085, 0.013), 0.006)
    # Head: round cheeks, a small nose, curls.
    cy, sy, cp, sp = math.cos(q[24]), math.sin(q[24]), math.cos(q[25]), math.sin(q[25])
    a, b, c = x, y - 0.990, z - 0.022
    X = cy * a - sy * c; c1 = sy * a + cy * c
    Y = cp * b + sp * c1; Z = -sp * b + cp * c1
    m = abs(X)
    h = ball(X, Y, Z, 0, 0.018, -0.008, 0.098, 0.103, 0.108)
    h = smin(h, ball(X, Y, Z, 0, -0.048, 0.030, 0.070, 0.062, 0.070), 0.035)
    h = smin(h, ball(m, Y, Z, 0.044, -0.034, 0.062, 0.031, 0.028, 0.027), 0.022)
    h = smax(h, -ball(m, Y, Z, 0.037, 0.008, 0.106, 0.021, 0.012, 0.016), 0.016)
    h = smin(h, ball(m, Y, Z, 0.036, 0.006, 0.083, 0.0165, 0.0135, 0.0145), 0.004)
    h = smin(h, limb(X, Y, Z, 0, 0.012, 0.098, 0, -0.016, 0.113, 0.009, 0.0125), 0.014)
    h = smin(h, ball(m, Y, Z, 0.007, -0.0455, 0.0985, 0.0135, 0.0058, 0.010), 0.006)
    h = smin(h, ball(X, Y, Z, 0, -0.0555, 0.0960, 0.0145, 0.0066, 0.010), 0.006)
    h = smin(h, ball(X, Y, Z, 0, -0.085, 0.072, 0.024, 0.017, 0.018), 0.022)
    h = smin(h, ball(m, Y, Z, 0.099, -0.012, 0.000, 0.012, 0.024, 0.018), 0.006)
    hair = ball(X, Y, Z, 0, 0.034, -0.020, 0.110, 0.107, 0.114)
    hair = smax(hair, -ball(X, Y, Z, 0, -0.044, 0.105, 0.084, 0.108, 0.100), 0.012)
    hair -= 0.0085 * math.sin(X * 78 + 2.0 * math.sin(Y * 55)) * math.sin(Y * 82 + 2.0 * math.sin(Z * 50)) + 0.0045 * math.sin(Z * 95 + 3 * math.sin(X * 60))
    h = smin(h, hair, 0.004)
    d = smin(d, h, 0.012)
    # The cloth: wound about the hips, knotted, falling behind one leg.
    s = q[26]
    lean = (x * s * 0.35 + 0.02)
    k = math.sqrt((x / 0.152) ** 2 + ((z - 0.005) / 0.138) ** 2)
    w = max((k - 1.0) * 0.138, abs(y - 0.440 - lean * 0.6) - 0.058 - 0.02 * math.sin(x * 9)) - 0.0085 * ridge((y - x * s * 0.8) * 13 + 0.5 * math.sin(x * 14), 0.5)
    fall = limb(x, y, z, s * 0.150, 0.47, -0.015, s * 0.165, 0.03, -0.085, 0.044, 0.078) - 0.014 * ridge((x - z) * 9 + 0.3 * math.sin(y * 12), 0.5)
    w = smin(w, fall, 0.03)
    return smin(d, w, 0.004)


@njit(**F)
def group(x, y, z, poses):
    r = math.sqrt(x * x + z * z)
    # The bronze mound they stand on.
    d = ball(x, y, z, 0, -0.01, 0, 0.82, 0.125, 0.82) - 0.010 * wander(x * 8 + z * 5) * wander(z * 9 - x * 4) - 0.004 * wander(x * 27) * wander(z * 25)
    d = max(d, r - 0.80)
    # The stem, wrapped in two tiers of water leaves.
    a = math.atan2(x, z) / 6.2831853
    stem = r - (0.215 + 0.055 * smooth(0.95, 1.42, y) + 0.05 * smooth(0.25, 0.05, y))
    for tier in range(3):
        y0 = 0.05 + 0.42 * tier; tall = 0.62
        n = 10.0
        u = a * n + 0.5 * tier; u = abs(u - math.floor(u + 0.5))
        t = clamp((y - y0) / tall, 0.0, 1.0)
        wide = 0.46 * math.sqrt(max(1e-5, 1 - t ** 2.4)) * (0.72 + 0.28 * smooth(0.0, 0.3, t))
        if y >= y0 and t < 1.0:
            leaf = clamp(1 - (u / wide) ** 2, 0.0, 1.0)
            out = (0.016 + 0.034 * t * t) * leaf ** 0.55 + 0.011 * math.exp(-(u / 0.045) ** 2) * (1 - t) - 0.004 * math.sin(u * 60) * leaf * (1 - t)
            stem = min(stem, (r - 0.222 - 0.055 * smooth(0.95, 1.42, y)) - out)
    d = smin(d, stem * 0.7, 0.03)
    # Reeds and rushes between the children.
    for k in range(4):
        b = (k + 0.5) * 1.5707963
        for j in range(5):
            e = b + (j - 2) * 0.17; h = 0.62 + 0.13 * math.sin(k * 7 + j * 3.0)
            d = min(d, limb(x, y, z, 0.42 * math.sin(e), 0.05, 0.42 * math.cos(e), 0.37 * math.sin(e + 0.05), h, 0.37 * math.cos(e + 0.05), 0.027, 0.010) - 0.003 * math.sin(y * 40))
        d = smin(d, ball(x, y, z, 0.50 * math.sin(b), 0.10, 0.50 * math.cos(b), 0.17, 0.15, 0.17) - 0.012 * wander(x * 21 + k) * wander(z * 23 + y * 15), 0.05)
    for k in range(4):
        s, c = math.sin(k * 1.5707963), math.cos(k * 1.5707963)
        px = c * x - s * z; pz = s * x + c * z
        d = smin(d, child(px, y - 0.085, pz - STEM, poses[k]), 0.010)
    return max(d, -y)


@njit(parallel=True, fastmath=True)
def field(lo, n, step, poses):
    out = np.empty((n[0], n[1], n[2]), np.float32)
    for i in prange(n[0]):
        for j in range(n[1]):
            for k in range(n[2]):
                out[i, j, k] = group(lo[0] + i * step, lo[1] + j * step, lo[2] + k * step, poses)
    return out
