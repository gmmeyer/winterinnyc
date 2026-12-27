"""Makes public/bethesda/near.bin and far.bin: the bronze of Bethesda Fountain (blood/bethesda*.blood reads it), all of it modelled here by code.

    uv run --with numpy --with numba --with scikit-image --with trimesh --with embreex --with fast-simplification --with scipy \\
        python tools/bethesda/make.py            (in web; under a minute)     LOOK=/tmp/x.png also takes pictures

The files: levels of detail (near.bin the finest, which phones do without; far.bin the next two), each: u32 corners, u32 indices, f32 low xyz, f32 size xyz, then 12 bytes a corner (position u16 x 3
in that box, normal i8 x 3, and three bytes: the sky it sees, the sky straight above it, how deep snow lies on it) and u16 indices, padded to 4 bytes.
Space: the monument's, y from the pool's floor, +z the way the angel looks (the terrace), in meters.
"""
import os, sys, time
from pathlib import Path
import struct
import numpy as np
from concurrent.futures import ThreadPoolExecutor
sys.path.insert(0, str(Path(__file__).parent))
import sculpt as S, angel as A, cherubs as C

ANGEL_Y, GROUP_Y = 5.64, 3.44      # bethesda.blood has the stone's heights


def disc(y, r, n=32):
    a = np.arange(n) / n * 2 * np.pi
    v = np.concatenate([[[0, y, 0]], np.stack([r * np.cos(a), np.full(n, y), r * np.sin(a)], 1)])
    return v, np.array([[0, 1 + k, 1 + (k + 1) % n] for k in range(n)])


def soften(f, x, times):
    from scipy.sparse import coo_matrix, diags
    n = len(x); e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]); e = np.concatenate([e, e[:, ::-1]])
    m = coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n)).tocsr(); m.data[:] = 1
    m = diags(1 / np.maximum(m.sum(1).A1, 1)) @ m
    for _ in range(times): x = 0.5 * x + 0.5 * (m @ x)
    return x


def above(v, n, solid, rays=40):
    import trimesh
    m = trimesh.Trimesh(*solid, process=False); rng = np.random.default_rng(3)
    seen = np.zeros(len(v))
    for _ in range(rays):
        d = rng.normal(size=3) * 0.42; d[1] = 1.0; d /= np.linalg.norm(d)
        o = v + n * 0.006 + np.array([0, 0.004, 0])
        seen += ~((S.first(m, o, d)) < 3.0)
    return seen / rays


def main():
    t0 = time.time()
    body = S.outward(*S.surface(A.field, (-.62, -.06, -.98), (.62, 2.36, .66), .0062))
    rock = S.outward(*S.surface(A.rock_field, (-.66, -.36, -.68), (.66, .10, .62), .012))
    group = S.outward(*S.surface(C.field, (-.95, -.03, -.95), (.95, 1.50, .95), .0075, C.POSES))
    print('sculpted', len(body[1]), len(group[1]), round(time.time() - t0, 1))
    lift = lambda m, y: (m[0] + np.array([0, y, 0]), m[1])
    shades = S.join(disc(5.22, 1.30), disc(2.80, 2.2))
    out = [b'', b'']
    for level, (nb, nr, ng, fine) in enumerate([(27000, 900, 25000, 2), (5200, 300, 5600, 1), (1500, 90, 3400, 0)]):
        parts = [lift(S.simplify(*body, nb, 7 if level else 3), ANGEL_Y), lift(S.simplify(*rock, nr), ANGEL_Y), lift(S.simplify(*group, ng, 4 if level else 3), GROUP_Y)]
        parts += [lift(A.wing(s, fine), ANGEL_Y) for s in (1, -1)]
        v, f = S.join(*parts)
        n = S.normals(v, f)
        occluders = S.join((v, f), shades)
        sky, up = S.sky(v, n, occluders, 64), above(v, n, occluders)
        snow = np.clip((soften(f, n[:, 1], 2) - 0.42) / 0.40, 0, 1) * np.clip(up * 1.5 - 0.35, 0, 1)
        snow = np.clip(soften(f, snow, 3) * 1.15, 0, 1)
        lo, size = v.min(0), np.ptp(v, 0)
        q = np.round((v - lo) / size * 65535).astype('<u2')
        rec = np.zeros(len(v), [('p', '<u2', 3), ('n', 'i1', 3), ('b', 'u1', 3)])
        rec['p'] = q; rec['n'] = np.round(n * 127); rec['b'] = np.round(np.stack([sky, up, snow], 1) * 255)
        assert len(v) < 65536 and rec.itemsize == 12
        # In an order that's kind to the vertex cache isn't worth it here; indices are what they are.
        ix = f.astype('<u2').tobytes(); ix += b'\0' * (-len(ix) % 4)
        out[min(level, 1)] += struct.pack('<II6f', len(v), f.size, *lo, *size) + rec.tobytes() + ix
        print('level', level, len(v), 'corners', len(f), 'triangles', round(time.time() - t0, 1))
        if level < 2 and os.environ.get('LOOK'): S.look(os.environ['LOOK'].replace('.png', f'{level}.png'), (v, f), [((0, 7, 9), (0, 5.7, 0), 2.5), ((-7, 5, 7), (0, 5.7, 0), 2.5), ((5, 3, -8), (0, 5.7, 0), 2.5)], size=(700, 1000))
    to = Path(__file__).parents[2] / 'public/bethesda'
    to.mkdir(exist_ok=True)
    for name, b in zip(('near', 'far'), out): (to / f'{name}.bin').write_bytes(b); print(name, len(b), 'bytes')


if __name__ == '__main__': main()
