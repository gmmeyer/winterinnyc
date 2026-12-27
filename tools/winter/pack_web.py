"""Packs the city's tiles (and its snowbanks) for the web engine.

    uv run --with numpy python tools/winter/pack_web.py [--only lod0:-1,2]

Reads data/tiles/nyc/<lod>/I_J.nyct, data/tiles/docks/I_J.npz (make_docks.py:
the docks and racks laid again, in place of the tile's own props and walking
lines) and data/tiles/banks/I_J.bank (make_banks.py, after make_docks.py),
writes data/web/<lod>/I_J.bin and data/web/index.json. NYC_DATA_DIR overrides
the data root, DOCKS, BANKS and OUT those folders. A .bin is a gzip of:

    u32 length of the JSON header (padded with spaces to 4 bytes), the header,
    then the sections it lists, back to back.

header.chunks: triangles, cut into square cells so they can be culled:
    {k: surface kind, c: [x, z] the middle of its cell (m, tile-local), o: [x, y, z] origin (whole meters, tile-local),
     s: quantum in meters (a power of two), nv, ni, b: [min xyz, max xyz]}
header.nv / ni: totals. Sections, each a plane so that gzip bites:
    x u16[nv], y u16[nv], z u16[nv], n (octahedral normal) i8[nv*2],
    u f32[nv], v f32[nv], u2 f32[nv], v2 f32[nv], i u16[ni] (+2 bytes if odd)
    Position = o + (x, y, z) * s; indices are relative to the chunk.
header.points: [{k, n, ni}] (sidewalks, props, traffic lanes, tracks), each
    f32[n*10] interleaved (position, normal, uv, uv2), then u32[ni].
"""
import argparse, gzip, json, os, struct, subprocess, sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np

ROOT = os.environ.get("NYC_DATA_DIR", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data"))
SRC = os.path.join(ROOT, "tiles/nyc")
BANKS, DOCKS = (os.environ.get(name, os.path.join(ROOT, "tiles", name.lower())) for name in ("BANKS", "DOCKS"))
OUT = os.environ.get("OUT", os.path.join(ROOT, "web"))
SIZE = {"lod0": 500, "lod1": 1000, "lod2": 4000}
CELL = {"lod0": 125, "lod1": 250, "lod2": 1000}
POINTS = {2, 5, 7, 9}
KIND_BUILDINGS = 0
KIND_LANDMARK_PARTS = 14
KIND_BANK = 20
KIND_PATHS, KIND_PROPS = 2, 5


def unzstd(path):
    return subprocess.run(["zstd", "-dc", path], capture_output=True, check=True).stdout


def oct8(n):
    n = n / np.maximum(np.abs(n).sum(1, keepdims=True), 1e-9)
    xz = n[:, [0, 2]].copy()
    low = n[:, 1] < 0
    sgn = np.where(xz >= 0, 1.0, -1.0)
    xz[low] = ((1 - np.abs(n[:, [2, 0]])) * sgn)[low]
    return np.round(np.clip(xz, -1, 1) * 127).astype("i1")


def surfaces(data):
    count = struct.unpack_from("<I", data, 8)[0]
    at = 12 + count * 12
    for s in range(count):
        kind, nv, ni = struct.unpack_from("<III", data, 12 + s * 12)
        parts = []
        for width in (3, 3, 2, 2):
            parts.append(np.frombuffer(data, "<f4", nv * width, at).reshape(-1, width))
            at += nv * width * 4
        index = np.frombuffer(data, "<u4", ni, at)
        at += ni * 4
        yield kind, *parts, index


def bank(path):
    raw = open(path, "rb").read()
    raw = subprocess.run(["zstd", "-dc"], input=raw[4:], capture_output=True, check=True).stdout
    nv, ni = struct.unpack_from("<II", raw, 0)
    at = 8
    out = []
    for width in (3, 3, 2):
        out.append(np.frombuffer(raw, "<f4", nv * width, at).reshape(-1, width))
        at += nv * width * 4
    return KIND_BANK, *out, np.zeros((nv, 2), "f4"), np.frombuffer(raw, "<u4", ni, at)


def laid_again(name, sources):
    """The tile's surfaces with make_docks.py's props and walking lines in place of its own."""
    path = f"{DOCKS}/{name}.npz"
    if not os.path.exists(path):
        return sources
    with np.load(path) as z:
        new = {}
        if "props" in z:
            p = z["props"].astype("<f4")
            new[KIND_PROPS] = (KIND_PROPS, p[:, :3], p[:, 3:6], p[:, 6:8], p[:, 8:], np.zeros(0, "<u4"))
        if "paths" in z:
            p, none = z["paths"].astype("<f4"), np.zeros((len(z["paths"]), 7), "<f4")
            new[KIND_PATHS] = (KIND_PATHS, p, none[:, :3], none[:, 3:5], none[:, 5:], z["index"].astype("<u4"))
    out = [new.pop(s[0], s) for s in sources]
    return out + list(new.values())


def cut(kind, pos, nor, uv, uv2, index, cell):
    tri = index.reshape(-1, 3).astype(np.int64)
    if not len(tri):
        return
    # drop zero-area triangles
    a, b, c = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
    tri = tri[np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-7]
    mid = pos[tri].mean(1)
    key = np.floor(mid[:, 0] / cell).astype(np.int64) * 10007 + np.floor(mid[:, 2] / cell).astype(np.int64)
    order = np.argsort(key, kind="stable")
    tri, key = tri[order], key[order]
    mid = mid[order]
    cuts = np.flatnonzero(np.diff(key)) + 1
    stack = [(p, np.floor(m[0, [0, 2]] / cell)) for p, m in zip(np.split(tri, cuts), np.split(mid, cuts)) if len(p)]
    while stack:
        part, at = stack.pop()
        used, local = np.unique(part, return_inverse=True)
        if len(used) > 65000:
            stack += [(part[: len(part) // 2], at), (part[len(part) // 2:], at)]
            continue
        # vertices in the order the triangles use them: better for both the cache and gzip
        first = np.full(len(used), len(part) * 3)
        np.minimum.at(first, local.ravel(), np.arange(local.size))
        rank = np.argsort(first)
        inverse = np.empty_like(rank); inverse[rank] = np.arange(len(rank))
        used, local = used[rank], inverse[local.ravel()]
        p = pos[used].astype(np.float64)
        lo, hi = p.min(0), p.max(0)
        origin = np.floor(lo)
        step = 1 / 256
        while (hi - origin).max() / step > 65534:
            step *= 2
        q = np.round((p - origin) / step).astype("<u2")
        yield (dict(k=int(kind), c=[int((v + 0.5) * cell) for v in at], o=[int(v) for v in origin], s=step, nv=len(used), ni=int(local.size),
                    b=[round(float(v), 2) for v in (*lo, *hi)]),
               q, oct8(nor[used]), uv[used], uv2[used], local.astype("<u2"))


def pack(job):
    lod, i, j = job
    name = f"{i}_{j}"
    data = unzstd(f"{SRC}/{lod}/{name}.nyct")
    chunks, points, blobs = [], [], []
    sources = list(surfaces(data))
    if lod == "lod0":
        sources = laid_again(name, sources)
    if lod == "lod0" and os.path.exists(f"{BANKS}/{name}.bank"):
        sources.append(bank(f"{BANKS}/{name}.bank"))
    for kind, pos, nor, uv, uv2, index in sources:
        if kind in POINTS:
            points.append(dict(k=int(kind), n=len(pos), ni=len(index)))
            blobs.append(np.hstack([pos, nor, uv, uv2]).astype("<f4").tobytes() + index.astype("<u4").tobytes())
        elif kind == KIND_BUILDINGS and len(index):
            # Use the same corner as the flat material code in city.wgsl.
            triangles = index.reshape(-1, 3)
            archetype = np.rint(uv2[triangles[:, 0], 0]).astype(np.int32) % 64
            landmark = archetype >= 16
            chunks += list(cut(kind, pos, nor, uv, uv2, triangles[~landmark].ravel(), CELL[lod]))
            chunks += list(cut(KIND_LANDMARK_PARTS, pos, nor, uv, uv2, triangles[landmark].ravel(), CELL[lod]))
        elif len(index):
            chunks += list(cut(kind, pos, nor, uv, uv2, index, CELL[lod]))
    heads = [c[0] for c in chunks]
    nv, ni = sum(h["nv"] for h in heads), sum(h["ni"] for h in heads)
    body = b""
    if chunks:
        q, n, uv, uv2 = (np.concatenate([c[k] for c in chunks]) for k in (1, 2, 3, 4))
        body = (q[:, 0].tobytes() + q[:, 1].tobytes() + q[:, 2].tobytes() + n.tobytes()
                + uv[:, 0].astype("<f4").tobytes() + uv[:, 1].astype("<f4").tobytes()
                + uv2[:, 0].astype("<f4").tobytes() + uv2[:, 1].astype("<f4").tobytes()
                + np.concatenate([c[5] for c in chunks]).tobytes() + (b"\0\0" if ni % 2 else b""))
    head = json.dumps(dict(chunks=heads, nv=nv, ni=ni, points=points), separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    packed = gzip.compress(struct.pack("<I", len(head)) + head + body + b"".join(blobs), 9, mtime=0)
    os.makedirs(f"{OUT}/{lod}", exist_ok=True)
    with open(f"{OUT}/{lod}/{name}.bin", "wb") as f:
        f.write(packed)
    return lod, i, j, len(packed), nv, ni // 3


def main():
    args = argparse.ArgumentParser()
    args.add_argument("--only", nargs="*")
    only = args.parse_args().only
    if not os.path.isdir(DOCKS):
        raise SystemExit(f"{DOCKS} isn't there: run make_docks.py, then make_banks.py, first")
    jobs = []
    for lod in SIZE:
        for f in sorted(os.listdir(f"{SRC}/{lod}")):
            i, j = map(int, f[:-5].split("_"))
            if not only or f"{lod}:{i},{j}" in only:
                jobs.append((lod, i, j))
    with ProcessPoolExecutor() as pool:
        done = list(pool.map(pack, jobs, chunksize=2))
    for lod in SIZE:
        sizes = [d[3] for d in done if d[0] == lod]
        if sizes:
            print(lod, len(sizes), "tiles", sum(sizes) // 2**20, "MB, largest", max(sizes) // 1024, "KB, median",
                  sorted(sizes)[len(sizes) // 2] // 1024, "KB")
    if not only:
        index = {lod: dict(size=SIZE[lod], tiles=[[d[1], d[2]] for d in done if d[0] == lod]) for lod in SIZE}
        json.dump(index, open(f"{OUT}/index.json", "w"), separators=(",", ":"))


if __name__ == "__main__":
    main()
