"""Plowed snowbanks along the curbs, from the built city tiles.

Run: uv run --with numpy --with zstandard python tools/winter/make_banks.py [i_j ...]
Reads data/tiles/nyc/lod0/*.nyct, writes data/tiles/banks/I_J.bank (zstd):
u32 vertex count, u32 index count, positions f32x3 (tile-local), normals
f32x3, uv f32x2 (0 street side .. 1 sidewalk side, height of the bank here m),
indices u32. scripts/world/snow_banks.gd draws them (shaders/snow_bank.gdshader).

A bank runs along each curb (the ground's vertical CONCRETE faces, whose
normals point into the street), pushed up by plows and shovels: lumpy, 0.2 to
0.9 m high, lower and pushed back where cars are parked, highest near corners;
open at crosswalks, hydrants, bus stops and the odd gap people have dug.
"""
import multiprocessing as mp, os, struct, sys
import numpy as np, zstandard
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data", "tiles")
STEP = 1.1
# (across: m from the curb into the street, share of the height)
PROFILE = [(1.25, -0.06), (0.8, 0.34), (0.35, 0.86), (-0.05, 1.0), (-0.45, 0.72), (-0.95, -0.06)]
CARS, HYDRANTS, SHELTERS, SIGNALS, STAIRS = 15, 5, 6, 10, 9

def surfaces(path):
    d = zstandard.ZstdDecompressor().decompress(open(path, "rb").read(), max_output_size=1 << 29)
    _, _, n = struct.unpack_from("<4sII", d); o = 12; heads = []
    for _ in range(n): heads.append(struct.unpack_from("<III", d, o)); o += 12
    out = {}
    for k, v, c in heads:
        parts = []
        for w in (3, 3, 2, 2):
            parts.append(np.frombuffer(d, "<f4", v * w, o).reshape(-1, w)); o += v * w * 4
        parts.append(np.frombuffer(d, "<u4", c, o)); o += c * 4
        out[k] = parts
    return out

def h2(x, y):
    a = np.floor(x).astype(np.int64); b = np.floor(y).astype(np.int64)
    v = (a * 374761393 + b * 668265263) & 0xffffffff; v = ((v ^ (v >> 13)) * 1274126177) & 0xffffffff
    return ((v ^ (v >> 16)) & 0xffff) / 65535.0

def noise(x, y):
    fx, fy = x - np.floor(x), y - np.floor(y); u, w = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    return (h2(x, y) * (1 - u) + h2(x + 1, y) * u) * (1 - w) + (h2(x, y + 1) * (1 - u) + h2(x + 1, y + 1) * u) * w

def nearest(p, q):
    """Distance from each of p (n, 2) to the closest of q (m, 2)."""
    if not len(q): return np.full(len(p), 1e9)
    best = np.full(len(p), 1e9)
    for s in range(0, len(q), 256):
        best = np.minimum(best, np.sqrt(((p[:, None] - q[None, s:s + 256]) ** 2).sum(2)).min(1))
    return best

def build(name):
    s = surfaces(f"{ROOT}/nyc/lod0/{name}.nyct"); i, j = map(int, name.split("_"))
    if 1 not in s: return 0
    P, N, _, U2, I = s[1]; T = I.reshape(-1, 3)
    kinds = np.floor(U2[:, 0] + 0.02).astype(int); road = {1, 22}
    T = T[(kinds[T[:, 0]] == 6) & (np.abs(N[T[:, 0], 1]) < 0.3)]
    if not len(T): return 0
    tri = P[T]; y = tri[:, :, 1]
    # Each curb quad is two triangles; the one with two top corners gives the edge.
    order = np.argsort(-y, axis=1); a = tri[np.arange(len(tri)), order[:, 0]]; b = tri[np.arange(len(tri)), order[:, 1]]
    c = tri[np.arange(len(tri)), order[:, 2]]
    flat = lambda u, v: np.hypot(u[:, 0] - v[:, 0], u[:, 2] - v[:, 2])
    keep = (flat(a, b) > 0.05) & (np.minimum(flat(a, c), flat(b, c)) < 0.02) & (y.max(1) - y.min(1) - np.abs(a[:, 1] - b[:, 1]) < 0.4)
    # On a slope the bottom corner can beat a top one: the pair must not be a vertical one.
    a, b, n = a[keep], b[keep], N[T[keep, 0]][:, [0, 2]]
    low = tri[keep].min(1)[:, 1]
    # Chain segments into runs so banks bend round corners without seams.
    key = lambda p: (round(float(p[0]) * 20), round(float(p[2]) * 20))
    left = np.stack([n[:, 1], -n[:, 0]], 1)
    swap = ((b - a)[:, [0, 2]] * left).sum(1) < 0
    a[swap], b[swap] = b[swap].copy(), a[swap].copy()
    seen = {}
    for q in range(len(a)):
        seen.setdefault((key(a[q]), key(b[q])), q)
    segs = list(seen.values()); starts = {key(a[q]): q for q in segs}; ends = {key(b[q]) for q in segs}
    runs, used = [], set()
    for q in [q for q in segs if key(a[q]) not in ends] + segs:
        run = []
        while q is not None and q not in used:
            used.add(q); run.append(q); q = starts.get(key(b[q]))
        if run: runs.append(run)
    prop = s.get(5); mark = s.get(6)
    def props(kind):
        if prop is None: return np.zeros((0, 2))
        return prop[0][np.floor(prop[3][:, 0] + 0.5) == kind][:, [0, 2]]
    cars = props(CARS); clear = np.concatenate([props(HYDRANTS), props(STAIRS)]); shelters = props(SHELTERS)
    walks = np.zeros((0, 2))
    if mark is not None:
        mk = np.floor(mark[3][:, 0] + 0.02).astype(int); t = mark[4].reshape(-1, 3); t = t[mk[t[:, 0]] == 13]
        if len(t):
            m = mark[0][t][:, :, [0, 2]]
            walks = np.concatenate([m.mean(1), m[:, 0], m[:, 1], m[:, 2], (m[:, 0] + m[:, 1]) / 2, (m[:, 1] + m[:, 2]) / 2, (m[:, 0] + m[:, 2]) / 2])
    V, NN, UV, IX, base = [], [], [], [], 0
    for run in runs:
        line = np.array([a[run[0]]] + [b[q] for q in run]); d = np.r_[0, np.cumsum(np.hypot(*np.diff(line[:, [0, 2]], axis=0).T))]
        if d[-1] < 4: continue
        count = max(int(d[-1] / STEP), 3); t = np.linspace(0, d[-1], count)
        p = np.stack([np.interp(t, d, line[:, k]) for k in range(3)], 1)
        g = np.gradient(p[:, [0, 2]], axis=0); g /= np.maximum(np.hypot(*g.T), 1e-6)[:, None]
        for _ in range(2): g[1:-1] = (g[:-2] + g[1:-1] * 2 + g[2:]) / 4
        g /= np.maximum(np.hypot(*g.T), 1e-6)[:, None]
        out = np.stack([-g[:, 1], g[:, 0]], 1)
        mid = n[run[len(run) // 2]]
        if (out[count // 2] * mid).sum() < 0: out = -out
        xz = p[:, [0, 2]]; w = xz + [i * 500.0, j * 500.0]
        lumps = noise(w[:, 0] * 0.09 + 7, w[:, 1] * 0.09) * 0.6 + noise(w[:, 0] * 0.45, w[:, 1] * 0.45 + 3) * 0.4
        size = 0.18 + 0.75 * np.clip(lumps * 1.5 - 0.3, 0, 1) ** 1.4
        parked = np.clip(1.6 - nearest(xz + out * 1.2, cars) / 3.2, 0, 1)
        size *= 1 - 0.45 * parked
        corner = nearest(xz, walks)
        size *= 1 + 0.35 * np.clip(1 - np.abs(corner - 6) / 4, 0, 1)
        gate = np.clip((corner - 2.0) / 1.6, 0, 1) * np.clip((nearest(xz, clear) - 1.1) / 1.0, 0, 1) * np.clip((nearest(xz, shelters) - 3.5) / 1.5, 0, 1)
        gate *= np.clip((noise(w[:, 0] * 0.055 + 40, w[:, 1] * 0.055 + 11) - 0.2) * 9, 0, 1)
        gate *= np.clip(np.minimum(t, d[-1] - t) / 1.5, 0, 1)
        size *= gate
        rows = len(PROFILE); pos = np.zeros((count, rows, 3)); uv = np.zeros((count, rows, 2))
        for r, (across, share) in enumerate(PROFILE):
            wob = (noise(w[:, 0] * 0.7 + r * 9.1, w[:, 1] * 0.7) - 0.5)
            off = across * (0.55 + 0.5 * np.clip(size / 0.5, 0, 1.2)) + wob * 0.3
            off = off - parked * np.where(across > 0, across * 0.75 + 0.05, 0.12)
            q = xz + out * off[:, None]
            drop = np.where(off > 0.02, 0.17, 0.0)
            pos[:, r, 0], pos[:, r, 2] = q.T
            pos[:, r, 1] = p[:, 1] - drop + (size * share * (1 + wob * 0.5) + (drop if share > 0 else 0) * min(1, max(share, 0)))
            uv[:, r, 0], uv[:, r, 1] = r / (rows - 1), size
        dt = np.gradient(pos, axis=0); dr = np.gradient(pos, axis=1); nn = np.cross(dt, dr); nn *= np.sign(nn[:, :, 1:2] + 1e-9)
        nn /= np.maximum(np.linalg.norm(nn, axis=2, keepdims=True), 1e-6)
        open_ = size > 0.03
        for k in np.nonzero(open_[:-1] | open_[1:])[0]:
            for r in range(rows - 1):
                v = base + k * rows + r; IX.append((v, v + 1, v + rows, v + 1, v + rows + 1, v + rows))
        V.append(pos.reshape(-1, 3)); NN.append(nn.reshape(-1, 3)); UV.append(uv.reshape(-1, 2)); base += count * rows
    if not IX: return 0
    V, NN, UV = (np.concatenate(z).astype("<f4") for z in (V, NN, UV)); IX = np.array(IX, dtype="<u4").reshape(-1)
    live, IX = np.unique(IX, return_inverse=True); V, NN, UV = V[live], NN[live], UV[live]
    raw = struct.pack("<II", len(V), len(IX)) + V.tobytes() + NN.tobytes() + UV.tobytes() + IX.astype("<u4").tobytes()
    with open(f"{ROOT}/banks/{name}.bank", "wb") as f: f.write(struct.pack("<I", len(raw)) + zstandard.ZstdCompressor(6).compress(raw))
    return len(V)

if __name__ == "__main__":
    os.makedirs(f"{ROOT}/banks", exist_ok=True)
    names = sys.argv[1:] or sorted(f[:-5] for f in os.listdir(f"{ROOT}/nyc/lod0") if f.endswith(".nyct"))
    with mp.Pool(max(os.cpu_count() // 2, 1)) as pool: n = pool.map(build, names, chunksize=2)
    print(len(names), "tiles,", sum(n), "vertices, largest", max(n))
