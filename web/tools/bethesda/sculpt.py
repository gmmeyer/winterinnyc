"""Clay for sculpting by code: signed distances (numba), their surface as a mesh, a quick look at it."""
import math
import numpy as np
from numba import njit, prange

F = {'fastmath': True, 'inline': 'always'}


@njit(**F)
def smin(a, b, k):
    h = max(k - abs(a - b), 0.0) / k
    return min(a, b) - h * h * k * 0.25


@njit(**F)
def smax(a, b, k): return -smin(-a, -b, k)


@njit(**F)
def clamp(x, a, b): return min(max(x, a), b)


@njit(**F)
def smooth(a, b, x):
    t = clamp((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


@njit(**F)
def limb(px, py, pz, ax, ay, az, bx, by, bz, ra, rb):
    """A capsule from a to b, its radius going from ra to rb."""
    dx, dy, dz = bx - ax, by - ay, bz - az
    qx, qy, qz = px - ax, py - ay, pz - az
    t = clamp((qx * dx + qy * dy + qz * dz) / (dx * dx + dy * dy + dz * dz), 0.0, 1.0)
    ex, ey, ez = qx - dx * t, qy - dy * t, qz - dz * t
    return math.sqrt(ex * ex + ey * ey + ez * ez) - (ra + (rb - ra) * t)


@njit(**F)
def ball(px, py, pz, cx, cy, cz, rx, ry, rz):
    """An ellipsoid."""
    x, y, z = px - cx, py - cy, pz - cz
    k0 = math.sqrt((x / rx) ** 2 + (y / ry) ** 2 + (z / rz) ** 2)
    k1 = math.sqrt((x / rx / rx) ** 2 + (y / ry / ry) ** 2 + (z / rz / rz) ** 2)
    return k0 * (k0 - 1.0) / max(k1, 1e-6)


@njit(**F)
def ridge(x, sharp):
    """A row of folds with period 1: round valleys, tighter crests; -1..1."""
    s = math.sin(x * 6.2831853)
    q = math.sin(x * 3.14159265)
    c = 1.02 - math.sqrt(q * q + 0.035)
    return s * (1 - sharp) + (2.2 * c ** 1.5 - 0.8) * sharp


@njit(**F)
def wander(x):
    """Smooth random -1..1 along a line."""
    return 0.5 * math.sin(x * 1.7 + 0.3) + 0.3 * math.sin(x * 3.1 + 1.9) + 0.2 * math.sin(x * 5.3 + 4.1)


def surface(field, lo, hi, step, *args):
    """The zero surface of a compiled field(points) within a box, normals from the field itself."""
    from skimage.measure import marching_cubes
    lo, hi = np.asarray(lo, float), np.asarray(hi, float)
    n = np.ceil((hi - lo) / step).astype(int) + 1
    g = field(lo, n, step, *args)
    v, f, _, _ = marching_cubes(g, 0.0)
    v = v * step + lo
    return v, f[:, ::-1]


def join(*parts):
    vs, fs, at = [], [], 0
    for v, f in parts:
        vs.append(np.asarray(v, float)); fs.append(np.asarray(f, np.int64) + at); at += len(v)
    return np.concatenate(vs), np.concatenate(fs)


def outward(v, f):
    import trimesh
    m = trimesh.Trimesh(v, f, process=False)
    return (v, f[:, ::-1]) if m.volume < 0 else (v, f)


def normals(v, f):
    a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    n = np.cross(b - a, c - a)
    out = np.zeros_like(v)
    for k in range(3): np.add.at(out, f[:, k], n)
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)


def simplify(v, f, faces, agg=7):
    import fast_simplification
    if len(f) <= faces: return v, f
    v, f = fast_simplification.simplify(v.astype('f4'), f.astype('i4'), target_reduction=1 - faces / len(f), agg=agg)
    return v.astype(float), f.astype(np.int64)


def sky(v, n, solid, rays=96, reach=1.2, seed=1):
    """How much of the sky (0..1, weighted by the surface's slope to it) each corner sees past `solid`."""
    import trimesh
    m = trimesh.Trimesh(*solid, process=False)
    rng = np.random.default_rng(seed)
    d = rng.normal(size=(rays, 3)); d /= np.linalg.norm(d, axis=1, keepdims=True)
    seen, whole = np.zeros(len(v)), np.zeros(len(v))
    for k in range(rays):
        w = np.einsum('ij,j->i', n, d[k])
        on = w > 0.05
        o = v[on] + n[on] * 0.004
        hit = m.ray.intersects_any(o, np.repeat(d[k:k + 1], on.sum(), 0)) if reach is None else \
            (lambda t: t < reach)(first(m, o, d[k]))
        whole[on] += w[on]; seen[on] += w[on] * ~hit
    return seen / np.maximum(whole, 1e-9)


def first(m, o, d):
    r = m.ray
    loc, ray, _ = r.intersects_location(o, np.repeat(d[None], len(o), 0), multiple_hits=False)
    t = np.full(len(o), 1e9)
    if len(ray): t[ray] = np.linalg.norm(loc - o[ray], axis=1)
    return t


def look(path, solid, views, size=(560, 760), color=(0.22, 0.30, 0.26), sun=(-0.45, 0.62, 0.64)):
    """A picture of it from each view (eye, target, half height in meters), sunlit."""
    import trimesh
    from PIL import Image
    v, f = solid
    m = trimesh.Trimesh(v, f, process=False)
    nv = normals(v, f)
    W, H = size
    out = Image.new('RGB', (W * len(views), H))
    sun = np.array(sun) / np.linalg.norm(sun)
    for k, (eye, at, half) in enumerate(views):
        eye, at = np.array(eye, float), np.array(at, float)
        z = (at - eye); z /= np.linalg.norm(z); x = np.cross(z, [0, 1, 0]); x /= np.linalg.norm(x); y = np.cross(x, z)
        a, b = np.meshgrid((np.arange(W) + .5 - W / 2) / (H / 2) * half, -(np.arange(H) + .5 - H / 2) / (H / 2) * half)
        o = eye + a.reshape(-1, 1) * x + b.reshape(-1, 1) * y
        d = np.repeat(z[None], len(o), 0)
        loc, ray, tri = m.ray.intersects_location(o, d, multiple_hits=False)
        img = np.full((W * H, 3), 0.75)
        T = f[tri]; A, B, C = v[T[:, 0]], v[T[:, 1]], v[T[:, 2]]
        area = np.linalg.norm(np.cross(B - A, C - A), axis=1) + 1e-15
        u = np.linalg.norm(np.cross(C - B, loc - B), axis=1) / area; w = np.linalg.norm(np.cross(A - C, loc - C), axis=1) / area
        n = nv[T[:, 0]] * u[:, None] + nv[T[:, 1]] * w[:, None] + nv[T[:, 2]] * (1 - u - w)[:, None]
        n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
        n[np.einsum('ij,j->i', n, z) > 0] *= -1
        lit = np.maximum(n @ sun, 0) * ~m.ray.intersects_any(loc + n * .006, np.repeat(sun[None], len(loc), 0))
        h = sun - z; h /= np.linalg.norm(h)
        base = np.array(color)
        img[ray] = base * (lit[:, None] * 1.7 + (0.35 + 0.3 * n[:, 1:2])) + (np.maximum(n @ h, 0) ** 30 * 0.35 * (lit > 0))[:, None]
        out.paste(Image.fromarray((np.clip(img, 0, 1) ** (1 / 1.6) * 255).astype('u1').reshape(H, W, 3)), (W * k, 0))
    out.save(path)
