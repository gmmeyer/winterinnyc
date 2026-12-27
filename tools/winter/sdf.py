"""A small sculptor: figures and ornament as blended solids (signed distances), meshed, thinned out and shaded for the web game.

Used by make_broad_street.py. Everything is numpy; meshing is scikit-image's marching cubes, thinning fast-simplification's.
"""
import numpy as np

V = lambda *a: np.array(a, float)
unit = lambda v: v / max(np.linalg.norm(v), 1e-9)


class Clay:
    """A box of clay: `d` is how far each point of a grid is from the surface (negative inside), exact only near it."""

    def __init__(self, lo, hi, step, band=0.35):
        self.lo, self.step, self.band = np.array(lo, float), step, band
        n = np.ceil((np.array(hi, float) - self.lo) / step).astype(int) + 1
        self.d = np.full(n, band, "f4")

    def part(self, lo, hi):
        a = np.clip(np.floor((np.minimum(lo, hi) - self.lo) / self.step).astype(int), 0, self.d.shape)
        b = np.clip(np.ceil((np.maximum(lo, hi) - self.lo) / self.step).astype(int) + 1, 0, self.d.shape)
        s = tuple(slice(i, j) for i, j in zip(a, b))
        ax = [self.lo[k] + self.step * np.arange(a[k], b[k]) for k in range(3)]
        return s, ax[0][:, None, None], ax[1][None, :, None], ax[2][None, None, :]

    def add(self, lo, hi, f, k=0.03, cut=False):
        """f(x, y, z) -> distance, wherever in lo..hi. k: how softly it runs into what's there. cut: takes away instead."""
        pad = self.band * 0.6 + k
        s, x, y, z = self.part(np.array(lo) - pad, np.array(hi) + pad)
        a = self.d[s]
        if not a.size:
            return self
        b = np.broadcast_to(np.minimum(f(x, y, z), self.band), a.shape)
        if cut:
            a, b = -a, b
        if k > 0:
            h = np.maximum(k - np.abs(a - b), 0) / k
            r = np.minimum(a, b) - h * h * h * k / 6
        else:
            r = np.minimum(a, b)
        self.d[s] = -r if cut else r
        return self

    def ball(self, c, r, k=0.03, turn=None, cut=False):
        """An ellipsoid; turn: its three axes as rows."""
        r = np.broadcast_to(np.array(r, float), 3)
        m = np.eye(3) if turn is None else np.array(turn, float)
        reach = np.sqrt(((m.T * r) ** 2).sum(1))

        def f(x, y, z):
            p = [x - c[0], y - c[1], z - c[2]]
            q = [(m[i, 0] * p[0] + m[i, 1] * p[1] + m[i, 2] * p[2]) for i in range(3)]
            k0 = np.sqrt(sum((q[i] / r[i]) ** 2 for i in range(3)))
            k1 = np.sqrt(sum((q[i] / r[i] ** 2) ** 2 for i in range(3)))
            return k0 * (k0 - 1) / np.maximum(k1, 1e-6)
        return self.add(np.array(c) - reach, np.array(c) + reach, f, k, cut)

    def limb(self, a, b, ra, rb, k=0.03, flat=1.0, across=None, cut=False):
        """A rounded, tapering limb from a to b. flat < 1 thins it along `across`."""
        a, b = np.array(a, float), np.array(b, float)
        ab = b - a
        l2 = max(ab @ ab, 1e-9)
        w = None if across is None else unit(np.array(across, float) - ab * (np.dot(across, ab) / l2))
        r = max(ra, rb)

        def f(x, y, z):
            p = [x - a[0], y - a[1], z - a[2]]
            t = np.clip((p[0] * ab[0] + p[1] * ab[1] + p[2] * ab[2]) / l2, 0, 1)
            q = [p[i] - ab[i] * t for i in range(3)]
            rr = ra + (rb - ra) * t
            if w is None:
                return np.sqrt(q[0] ** 2 + q[1] ** 2 + q[2] ** 2) - rr
            s = q[0] * w[0] + q[1] * w[1] + q[2] * w[2]
            o = sum((q[i] - w[i] * s) ** 2 for i in range(3))
            return (np.sqrt(o + (s / flat) ** 2) - rr) * (0.5 + 0.5 * flat)
        return self.add(np.minimum(a, b) - r, np.maximum(a, b) + r, f, k, cut)

    def box(self, c, half, round_=0.02, k=0.0, turn=None, cut=False):
        m = np.eye(3) if turn is None else np.array(turn, float)
        half = np.array(half, float)
        reach = np.abs(m.T) @ half

        def f(x, y, z):
            p = [x - c[0], y - c[1], z - c[2]]
            q = [np.abs(m[i, 0] * p[0] + m[i, 1] * p[1] + m[i, 2] * p[2]) - half[i] + round_ for i in range(3)]
            out = np.sqrt(sum(np.maximum(v, 0) ** 2 for v in q))
            return out + np.minimum(np.maximum(np.maximum(q[0], q[1]), q[2]), 0) - round_
        return self.add(np.array(c) - reach, np.array(c) + reach, f, k, cut)

    def path(self, points, radii, k=0.02, **o):
        for i in range(len(points) - 1):
            self.limb(points[i], points[i + 1], radii[i], radii[i + 1], k if i else o.get("first", k), o.get("flat", 1.0), o.get("across"))
        return self

    def cloth(self, rings, folds=11, deep=0.03, k=0.03, seed=0, thin=0.0, open_=None, swirl=0.0):
        """Hanging cloth: rings are (center, radius across, radius deep, share of the fold's depth), top to bottom.
        open_: (angle, half width): a gap down the front of it. swirl: how the folds drift going down."""
        rng = np.random.default_rng(seed)
        P = np.array([r[0] for r in rings], float)
        A = np.array([[r[1], r[2], r[3]] for r in rings], float)
        amp = rng.uniform(0.5, 1.0, 4)
        ph = rng.uniform(0, 6.28, 4)
        big = A[:, :2].max()
        lo, hi = P.min(0) - big - deep, P.max(0) + big + deep
        order = np.argsort(P[:, 1])

        def f(x, y, z):
            cx, cz, ax, az, fo = (np.interp(y, P[order, 1], c[order]) for c in (P[:, 0], P[:, 2], A[:, 0], A[:, 1], A[:, 2]))
            px, pz = x - cx, z - cz
            a = np.arctan2(pz / az, px / ax)
            t = (y - P[order[0], 1]) / max(P[order[-1], 1] - P[order[0], 1], 1e-6)
            w = a * folds + swirl * (1 - t) * 3 + ph[0] + 0.9 * np.sin(a * 3 + ph[1]) + 0.5 * np.sin(y * 5 + ph[2])
            ridge = 1 - np.abs(np.sin(w * 0.5)) ** 0.75          # sharp valleys, round ridges
            ridge2 = np.sin(a * (folds * 0.5 + 1.5) + ph[3] + 2 * t)
            r = np.sqrt((px / ax) ** 2 + (pz / az) ** 2)
            m = np.minimum(ax, az) * 0.5 + 0.5 * np.maximum(ax, az)
            d = (r - 1) * m + deep * fo * (ridge * 1.3 * amp[0] - 0.35 * ridge2)
            if thin:
                d = np.maximum(d, -(d + thin))
            if open_ is not None:
                off = np.abs((a - open_[0] + np.pi) % (2 * np.pi) - np.pi) - open_[1]
                d = np.maximum(d, -off * m)
            d = np.maximum(d, P[order[0], 1] - y + 0.02 * np.sin(a * 5 + ph[1]))
            return np.maximum(d, y - P[order[-1], 1]) * 0.75
        return self.add(lo, hi, f, k)

    def wrinkle(self, lo, hi, f):
        """Moves the surface in or out by f(x, y, z)."""
        s, x, y, z = self.part(lo, hi)
        self.d[s] += np.broadcast_to(f(x, y, z), self.d[s].shape).astype("f4")
        return self

    def mesh(self, triangles, sky=True, keep_front=None):
        """(points, normals, triangles, light 0..1: how open each corner is)."""
        from skimage import measure
        import fast_simplification
        from scipy import ndimage
        d = np.pad(self.d, 1, constant_values=self.band)
        p, t, _, _ = measure.marching_cubes(d, 0)
        t = t[:, ::-1]
        if keep_front is not None:   # nobody sees behind it
            z = self.lo[2] + (p[t][:, :, 2].max(1) - 1) * self.step
            t = t[z > keep_front]
        if len(t) > triangles:
            p, t = p.astype("f4"), t.astype("i4")
            for eager in (5, 7, 9, 12):
                if len(t) > triangles * 1.05:
                    p, t = fast_simplification.simplify(p, t, 1 - triangles / len(t), agg=eager)
        used, t = np.unique(t, return_inverse=True)
        t = t.reshape(-1, 3)
        p = p[used]
        soft = ndimage.gaussian_filter(d, 0.8)
        g = np.stack([ndimage.map_coordinates(np.gradient(soft, axis=a), p.T, order=1) for a in range(3)], 1)
        g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
        # Open to the light: how far the surface keeps away along the normal and round it.
        light = np.zeros(len(p))
        rng = np.random.default_rng(1)
        ways = rng.normal(size=(24, 3)); ways /= np.linalg.norm(ways, axis=1, keepdims=True)
        for w in ways:
            v = g + 0.95 * w
            v /= np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-6)
            shut = np.zeros(len(p))
            for far in (2.0, 4.0, 7.0, 11.0):
                q = ndimage.map_coordinates(d, (p + v * far).T, order=1, mode="nearest") / self.step
                shut = np.maximum(shut, np.clip(1 - q / (far * 0.55), 0, 1) * (1 - 0.045 * far))
            light += 1 - shut
        light /= len(ways)
        out = (p - 1) * self.step + self.lo
        # Counterclockwise from outside.
        a, b, c = out[t[:, 0]], out[t[:, 1]], out[t[:, 2]]
        if (np.cross(b - a, c - a) * g[t].mean(1)).sum() < 0:
            t = t[:, ::-1]
        return out, g, t, np.clip(light, 0, 1)

    def look(self, path, axis=2, sign=1, sun=(-0.45, 0.75, 0.6)):
        """A quick picture of it from the front (axis 2) or a side."""
        from PIL import Image
        d = np.moveaxis(self.d, axis, 2)
        if sign > 0:
            d = d[:, :, ::-1]
        hit = d < 0
        some = hit.any(2)
        k = hit.argmax(2)
        g = np.gradient(self.d)
        i, j = np.indices(k.shape)
        real = d.shape[2] - 1 - k if sign > 0 else k
        idx = {2: (i, j, real), 0: (real, i, j), 1: (i, real, j)}[axis]
        n = np.stack([c[idx] for c in g], -1)
        n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
        s = unit(np.array(sun, float))
        c = 0.18 + 0.75 * np.clip(n @ s, 0, 1) + 0.2 * np.clip(n[..., 1], 0, 1)
        c = np.where(some, c, 0.35)
        im = (np.clip(c, 0, 1) * 255).astype("u1")
        im = im.T[::-1] if axis != 0 else im[::-1]
        Image.fromarray(im).save(path)


def two_bones(a, c, l1, l2, bend):
    """Where the elbow (or knee) between a and c goes, bent toward `bend`; and c, brought within reach."""
    a, c = np.array(a, float), np.array(c, float)
    v = c - a
    n = np.linalg.norm(v)
    if n > (l1 + l2) * 0.999:
        c = a + v / n * (l1 + l2) * 0.999
        n = (l1 + l2) * 0.999
    u = (c - a) / n
    x = (l1 * l1 - l2 * l2 + n * n) / (2 * n)
    h = np.sqrt(max(l1 * l1 - x * x, 0))
    w = np.array(bend, float) - u * np.dot(bend, u)
    return a + u * x + unit(w) * h, c


def frame(up, front):
    """right, up, front (rows) from a direction up and roughly the front."""
    u = unit(np.array(up, float))
    f = unit(np.array(front, float) - u * np.dot(front, u))
    return np.array([np.cross(u, f), u, f])


def person(c, o, s, pelvis, chest, head, face, hands, feet, *, hip_front=(0, 0, 1), chest_front=(0, 0, 1), elbows=None, knees=None, toes=None,
           build=1.0, woman=False, legs=True, arms=True, hair=1, fists=(True, True), beard=False, blend=0.03, stout=1.0):
    """A body, unclothed, in the clay. Points are in meters of a 1.8 m person from o, scaled by s.
    pelvis, chest: their middles; head: its middle, face: the way it looks; hands, feet (ankles): [right, left] of the figure.
    stout: how much heavier limbs, hands and head are than life, as sculpture seen from far below wants them."""
    w = lambda p: np.array(o, float) + s * np.array(p, float)
    pelvis, chest, head = (np.array(v, float) for v in (pelvis, chest, head))
    B = build
    up = unit(chest - pelvis)
    hf, cf = frame(up, hip_front), frame(up * 0.75 + 0.25 * unit(head - chest), chest_front)
    sh = 0.185 if not woman else 0.155
    k = blend * s
    H = 0.5 + 0.5 * stout
    sk = s * H
    # Trunk.
    waist = (pelvis + chest) / 2 - cf[2] * 0.01
    c.ball(w(pelvis), np.array([0.165 if not woman else 0.175, 0.12, 0.115]) * s * B, k, hf)
    c.ball(w(waist), np.array([0.135 if not woman else 0.12, 0.14, 0.10]) * s * B, k * 2, cf)
    c.ball(w(chest), np.array([0.165 if not woman else 0.14, 0.19, 0.122]) * s * B, k * 1.6, cf)
    spine = chest + up * 0.14
    if not woman:
        for q in (-1, 1):      # chest muscles, back muscles, belly
            c.ball(w(chest + cf[0] * q * 0.075 + up * 0.055 + cf[2] * 0.085), np.array([0.085, 0.06, 0.045]) * s * B, k * 0.6, cf)
            c.ball(w(chest + cf[0] * q * 0.10 + up * 0.0 - cf[2] * 0.075), np.array([0.075, 0.14, 0.05]) * s * B, k, cf)
            for j in range(3):
                c.ball(w(waist + cf[0] * q * 0.036 + up * (0.075 - 0.07 * j) + cf[2] * 0.088), np.array([0.034, 0.03, 0.016]) * s * B, k * 0.5, cf)
    else:
        for q in (-1, 1):
            c.ball(w(chest + cf[0] * q * 0.07 + up * 0.03 + cf[2] * 0.10), np.array([0.062, 0.062, 0.05]) * s, k * 0.7, cf)
    # Neck and head.
    hd = frame(unit(head - spine) * 0.8 + 0.2 * np.array([0, 1.0, 0]), face)
    axes, hd = hd, hd * H
    c.limb(w(spine), w(head - hd[1] * 0.05), 0.075 * s * B, 0.055 * sk, k)
    for q in (-1, 1):
        c.limb(w(spine + cf[0] * q * 0.11), w(head - hd[1] * 0.09), 0.05 * s * B, 0.035 * sk, k * 1.4)
    skull = head + hd[1] * 0.02
    c.ball(w(skull - hd[2] * 0.012), np.array([0.076, 0.092, 0.094]) * sk, k * 0.4, axes)
    c.ball(w(head - hd[1] * 0.055 + hd[2] * 0.032), np.array([0.054, 0.062, 0.056]) * sk, k * 0.6, axes)          # jaw
    c.ball(w(head + hd[1] * 0.028 + hd[2] * 0.075), np.array([0.052, 0.014, 0.018]) * sk, k * 0.4, axes)            # brow
    c.limb(w(head + hd[1] * 0.012 + hd[2] * 0.088), w(head - hd[1] * 0.03 + hd[2] * 0.105), 0.009 * sk, 0.015 * sk, k * 0.3)
    c.ball(w(head - hd[1] * 0.062 + hd[2] * 0.083), np.array([0.024, 0.012, 0.012]) * sk, k * 0.3, axes)
    c.ball(w(head - hd[1] * 0.097 + hd[2] * 0.070), np.array([0.022, 0.016, 0.018]) * sk, k * 0.4, axes)
    for q in (-1, 1):
        c.ball(w(head + hd[0] * q * 0.03 + hd[1] * 0.006 + hd[2] * 0.090), np.array([0.018, 0.012, 0.012]) * sk, k * 0.25, axes, cut=True)
        c.ball(w(head + hd[0] * q * 0.03 + hd[1] * 0.005 + hd[2] * 0.071), np.array([0.013, 0.010, 0.011]) * sk, 0, axes)
    if hair:
        c.ball(w(skull + hd[1] * 0.022 - hd[2] * 0.022), np.array([0.085, 0.088, 0.096]) * sk, k * 0.25, axes)
        r = np.random.default_rng(int(abs(o[0]) * 100) + 3)
        for _ in range(26 if hair > 1 else 14):
            a, b = r.uniform(0, 6.28), r.uniform(-0.1, 1.3)
            v = hd[0] * np.cos(a) * np.cos(b) + hd[2] * (np.sin(a) * np.cos(b)) + hd[1] * np.sin(b)
            if v @ axes[2] > 0.45 and v @ axes[1] < 0.55:
                continue
            c.ball(w(skull + hd[1] * 0.02 - hd[2] * 0.02 + v * 0.082), 0.024 * sk, k * 0.35)
    if beard:
        for q in (-1, 0, 1):
            c.limb(w(head - hd[1] * 0.075 + hd[2] * 0.06 + hd[0] * q * 0.03), w(head - hd[1] * 0.17 + hd[2] * 0.07 + hd[0] * q * 0.012), 0.032 * sk, 0.014 * sk, k * 0.5)
    where = {}
    # Arms.
    for i, q in enumerate((-1, 1)):
        a = chest + cf[0] * q * sh * B + up * 0.105
        if arms and hands[i] is not None:
            e, h = two_bones(a, hands[i], 0.295, 0.265, (elbows or [(-1, -0.6, -0.6), (1, -0.6, -0.6)])[i])
            ab, eh = unit(e - a), unit(h - e)
            m = (0.8 if woman else 1.0) * B * stout
            c.ball(w(a - up * 0.005), 0.070 * s * m, k)
            c.limb(w(a), w(e), 0.050 * s * m, 0.040 * s * m, k * 0.7)
            side = unit(np.cross(ab, eh) + 1e-6)
            inner = unit(np.cross(side, ab) + 1e-6)
            c.ball(w(a + ab * 0.155 + inner * 0.018), np.array([0.040, 0.085, 0.040]) * s * m, k * 0.8, frame(ab, inner))
            c.limb(w(e), w(h), 0.040 * s * m, 0.027 * s * m, k * 0.6)
            c.ball(w(e + eh * 0.075), np.array([0.042, 0.085, 0.040]) * s * m, k * 0.7, frame(eh, inner))
            hf_ = frame(eh, inner) * H
            hx = hf_ / H
            sh_ = s * H
            if fists[i]:
                c.ball(w(h + eh * 0.055), np.array([0.038, 0.050, 0.034]) * sh_, k * 0.4, hx)
                for j in range(4):
                    c.ball(w(h + eh * 0.075 + hf_[0] * (0.024 - 0.016 * j) + inner * 0.028), 0.014 * sh_, k * 0.15)
            else:
                c.ball(w(h + eh * 0.045), np.array([0.037, 0.045, 0.018]) * sh_, k * 0.4, hx)
                for j in range(4):
                    b0 = h + eh * 0.075 + hf_[0] * (0.026 - 0.0175 * j)
                    c.limb(w(b0), w(b0 + eh * (0.075 - 0.008 * abs(j - 1.3)) + hf_[0] * (0.010 - 0.007 * j) + inner * 0.018), 0.0105 * sh_, 0.008 * sh_, k * 0.12)
                c.limb(w(h + eh * 0.03 + hf_[0] * 0.03), w(h + eh * 0.085 + hf_[0] * 0.065 + inner * 0.01), 0.013 * sh_, 0.009 * sh_, k * 0.2)
            where[("elbow", i)], where[("hand", i)] = w(e), w(h)
        where[("shoulder", i)] = w(a)
    # Legs.
    for i, q in enumerate((-1, 1)):
        a = pelvis + hf[0] * q * 0.095 * B - hf[1] * 0.035
        if legs and feet[i] is not None:
            kn, f = two_bones(a, feet[i], 0.44, 0.43, (knees or [(-0.2, 0, 1), (0.2, 0, 1)])[i])
            th, sn = unit(kn - a), unit(f - kn)
            t = np.array((toes or [(-0.3, 0, 1), (0.3, 0, 1)])[i], float)
            c.ball(w(a - hf[2] * 0.055 + hf[1] * 0.005), np.array([0.088, 0.095, 0.085]) * s * B * stout, k)
            c.limb(w(a), w(kn), 0.088 * s * B * stout, 0.054 * s * B * stout, k)
            fr = frame(th, hf[2] + 0.3 * np.array(t))
            c.ball(w(a + th * 0.20 + fr[2] * 0.022), np.array([0.075, 0.17, 0.062]) * s * B * stout, k, fr)
            c.ball(w(kn + fr[2] * 0.012), 0.053 * s * B * stout, k * 0.5)
            c.limb(w(kn), w(f), 0.050 * s * B * stout, 0.036 * s * stout, k * 0.6)
            back = unit(np.cross(np.cross(th, sn), sn) + 1e-6) if abs(th @ sn) < 0.98 else -unit(t)
            c.ball(w(kn + sn * 0.125 + back * -0.0 - unit(t - sn * (t @ sn)) * 0.030), np.array([0.046, 0.105, 0.046]) * s * B * stout, k * 0.7, frame(sn, t))
            c.limb(w(f - unit(t) * 0.035 + sn * 0.035), w(f + unit(t) * 0.13 + sn * 0.05), 0.044 * s * H, 0.030 * s * H, k * 0.6, flat=1.5, across=np.cross(sn, t))
            where[("knee", i)], where[("foot", i)] = w(kn), w(f)
    where["head"], where["head_frame"], where["chest"], where["pelvis"], where["chest_frame"], where["hip_frame"] = w(head), axes, w(chest), w(pelvis), cf, hf
    return where
