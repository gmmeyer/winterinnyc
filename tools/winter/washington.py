"""George Washington on the steps of Federal Hall, after J. Q. A. Ward's bronze of 1883 (part of make_broad_street.py's carvings).

In his coat, a cloak falling behind him and over the bundle of rods at his right, his right hand held out.
"""
import numpy as np
from sdf import Clay, V, frame, person


def washington(step=0.024):
    s = 1.95
    c = Clay((-1.75, -0.02, -1.45), (1.45, 3.75, 1.75), step)
    w = lambda *p: s * V(*p)
    # The cloak behind him, from the shoulders to the ground.
    c.cloth([(w(0.0, 1.52, -0.09), 0.17 * s, 0.075 * s, 0.25), (w(0.01, 1.30, -0.15), 0.215 * s, 0.09 * s, 0.7), (w(0.0, 0.90, -0.21), 0.235 * s, 0.10 * s, 1.0),
             (w(0.03, 0.45, -0.24), 0.25 * s, 0.11 * s, 1.2), (w(0.05, 0.05, -0.25), 0.27 * s, 0.12 * s, 1.25)], 15, 0.045 * s, 0.03, 12, swirl=0.5)
    p = person(c, V(0, 0, 0), s, (0.015, 0.95, -0.01), (0.0, 1.285, 0.0), (0.0, 1.645, 0.02), (-0.10, 0.02, 1), [(-0.40, 1.09, 0.40), (0.33, 0.93, 0.10)],
               [(-0.09, 0.075, -0.04), (0.17, 0.075, 0.20)], hip_front=(0.10, 0, 1), chest_front=(-0.08, 0, 1), elbows=[(-1, -0.7, -0.5), (1, -0.1, -0.7)],
               knees=[(-0.1, 0, 1), (0.12, 0, 1)], toes=[(-0.55, 0, 1), (0.28, 0, 1)], build=1.10, fists=(False, True), hair=0, blend=0.022, stout=1.09)
    head, hf = p["head"], p["head_frame"]
    h = lambda x, y, z: head + s * (hf[0] * x + hf[1] * y + hf[2] * z)
    # Waistcoat and shirt, smooth over the body; breeches to below the knee, shoes with heels and buckles.
    c.ball(w(0.0, 1.17, 0.015), V(0.150, 0.27, 0.128) * s, 0.05)
    c.ball(w(0.01, 0.985, 0.012), V(0.160, 0.215, 0.128) * s, 0.06)
    for q in (-1, 1):      # its two points below the waist
        c.path([w(q * 0.050 + 0.01, 1.20, 0.062), w(q * 0.056 + 0.01, 1.00, 0.068), w(q * 0.072 + 0.01, 0.89, 0.070), w(q * 0.088 + 0.01, 0.825, 0.072)], [0.076 * s, 0.078 * s, 0.076 * s, 0.062 * s], 0.035)
    c.path([w(0.01, 1.10, 0.066), w(0.01, 0.925, 0.070)], [0.078 * s, 0.070 * s], 0.04)
    c.ball(w(0.0, 1.22, -0.035), V(0.180, 0.30, 0.118) * s, 0.04)      # the coat's back
    for i, q in ((0, -1), (1, 1)):
        k, f = p[("knee", i)], p[("foot", i)]
        c.limb(k + w(0, 0.02, 0), k + w(0, -0.10, -0.012), 0.062 * s, 0.054 * s, 0.03)
        c.limb(k + w(0.045 * q, -0.075, 0.03), k + w(0.045 * q, -0.105, 0.03), 0.013 * s, 0.013 * s, 0.01)
        t = V(-0.48, 0, 0.88) if i == 0 else V(0.27, 0, 0.96)
        c.limb(f + s * (t * 0.02 + V(0, -0.045, 0)), f + s * (t * 0.155 + V(0, -0.052, 0)), 0.047 * s, 0.036 * s, 0.03)
        c.box(f + s * (t * -0.045 + V(0, -0.062, 0)), V(0.030, 0.014, 0.030) * s, 0.005, 0.01)
        c.box(f + s * (t * 0.085 + V(0, -0.006, 0)), V(0.030, 0.014, 0.024) * s, 0.008, 0.008, frame((0, 1, 0.3), t))
        # The coat: sleeves with deep cuffs, a ruffle at the wrist.
        a, e, d = p[("shoulder", i)], p[("elbow", i)], p[("hand", i)]
        c.limb(w(q * 0.05, 1.515, -0.02), a + w(0, 0.010, 0), 0.066 * s, 0.076 * s, 0.05)
        c.path([a, e, e * 0.35 + d * 0.65], [0.070 * s, 0.060 * s, 0.053 * s], 0.035)
        c.limb(e * 0.40 + d * 0.60, e * 0.06 + d * 0.94, 0.064 * s, 0.069 * s, 0.012)
        c.limb(e * 0.10 + d * 0.90, d * 1.02 - e * 0.02, 0.048 * s, 0.052 * s, 0.012)
        # Its front edge from the collar to the skirt, folded back; its skirts hang open to the knee.
        edge = [w(q * 0.050, 1.50, 0.115), w(q * 0.112, 1.36, 0.150), w(q * 0.128, 1.18, 0.150), w(q * 0.150, 0.99, 0.140), w(q * 0.195, 0.80, 0.115), w(q * 0.230, 0.60, 0.075)]
        c.path(edge, [0.020 * s, 0.030 * s, 0.026 * s, 0.024 * s, 0.022 * s, 0.018 * s], 0.03)
        back = [w(q * 0.13, 1.44, 0.02), w(q * 0.165, 1.25, 0.03), w(q * 0.172, 1.05, 0.02), w(q * 0.215, 0.82, -0.02), w(q * 0.250, 0.56, -0.07)]
        rear = [w(q * 0.10, 1.44, -0.09), w(q * 0.13, 1.25, -0.10), w(q * 0.14, 1.05, -0.12), w(q * 0.17, 0.82, -0.17), w(q * 0.20, 0.56, -0.21)]
        for j in range(4):
            for t in (0.25, 0.5, 0.75):
                x0, x1 = edge[j + 1] * (1 - t) + back[j + 1] * t, edge[min(j + 2, 5)] * (1 - t) + back[min(j + 2, 4)] * t
                c.limb(x0, x1, 0.036 * s, (0.036 if j < 3 else 0.030) * s, 0.045)
                y0, y1 = back[j + 1] * (1 - t) + rear[j + 1] * t, back[min(j + 2, 4)] * (1 - t) + rear[min(j + 2, 4)] * t
                c.limb(y0, y1, 0.040 * s, 0.036 * s, 0.045)
        for j in range(6):
            t = j / 5
            c.ball(edge[1] * (1 - t) + edge[3] * t + w(q * 0.024, 0, 0.022), 0.0125 * s, 0.006)
        c.path([w(q * 0.030, 1.555, 0.055), w(q * 0.082, 1.535, -0.01), w(q * 0.05, 1.545, -0.085)], [0.024 * s] * 3, 0.02)
    for j in range(7):      # the waistcoat's buttons
        c.ball(w(0.004 * j, 1.38 - 0.062 * j, 0.139 + 0.004 * min(j, 3)), 0.0095 * s, 0.005)
    c.ball(w(0, 1.535, 0.055), V(0.060, 0.040, 0.055) * s, 0.02)      # the cravat and its lace
    for j in range(5):
        c.ball(w(0.018 * (-1) ** j, 1.485 - 0.026 * j, 0.128), V(0.030, 0.022, 0.018) * s, 0.012)
    # Hair brushed back from a high forehead, rolls over the ears, tied behind.
    c.ball(h(0, 0.040, -0.024), V(0.086, 0.082, 0.092) * s, 0.012, hf)
    c.ball(h(0, 0.062, 0.022), V(0.066, 0.052, 0.050) * s, 0.02, hf)
    for q in (-1, 1):
        for y, z, r in ((0.005, -0.005, 0.030), (-0.030, -0.012, 0.032), (0.040, 0.0, 0.026)):
            c.limb(h(q * 0.083, y, z + 0.018), h(q * 0.083, y, z - 0.040), r * s, r * s * 0.9, 0.012)
        for j in range(5):
            c.limb(h(q * 0.018 * j, 0.100 - 0.006 * j, 0.052 - 0.006 * j), h(q * 0.022 * j, 0.112 - 0.009 * j, -0.060), 0.012 * s, 0.016 * s, 0.010)
        c.ball(h(q * 0.042, -0.018, 0.072), V(0.022, 0.018, 0.018) * s, 0.02, hf)
    c.limb(h(0, -0.02, 0.092), h(0, -0.034, 0.110), 0.011 * s, 0.017 * s, 0.01)
    c.limb(h(0, -0.045, -0.095), h(0.0, -0.17, -0.115), 0.032 * s, 0.022 * s, 0.015)
    c.box(h(0, -0.075, -0.105), V(0.045, 0.016, 0.018) * s, 0.008, 0.01, hf)
    # The rods, bound with straps, on their round foot, and the cloak thrown over them.
    m = V(-0.335, 0, -0.06)
    r = lambda x, y, z: w(*(m + V(x, y, z)))
    c.limb(r(0, 0.02, 0), r(0, 0.035, 0), 0.115 * s, 0.11 * s, 0.01)
    for j in range(12):
        a = j * np.pi / 6
        c.limb(r(np.cos(a) * 0.074, 0.05, np.sin(a) * 0.074), r(np.cos(a) * 0.074, 0.83, np.sin(a) * 0.074), 0.0215 * s, 0.0215 * s, 0.004)
    c.limb(r(0, 0.05, 0), r(0, 0.83, 0), 0.070 * s, 0.070 * s, 0.004)
    for t in (0.14, 0.42):
        c.add(r(-0.12, t - 0.02, -0.12), r(0.12, t + 0.02, 0.12),
              lambda x, y, z, t=t: np.maximum(np.hypot(x - r(0, 0, 0)[0], z - r(0, 0, 0)[2]) - 0.102 * s, np.abs(y - t * s) - 0.017 * s), 0.004)
    c.ball(r(0, 0.86, 0), V(0.125, 0.045, 0.120) * s, 0.03)
    c.cloth([(r(0, 0.90, -0.01), 0.105 * s, 0.10 * s, 0.4), (r(-0.01, 0.80, -0.01), 0.128 * s, 0.125 * s, 0.9), (r(-0.03, 0.46, -0.03), 0.135 * s, 0.13 * s, 1.2)],
            11, 0.035 * s, 0.025, 5, thin=0.05, open_=(1.1, 0.75), swirl=0.4)
    c.path([w(-0.12, 1.02, -0.17), w(-0.24, 0.93, -0.10), r(0.02, 0.895, 0.02)], [0.07 * s, 0.065 * s, 0.05 * s], 0.05)
    c.wrinkle(w(-0.5, 0.5, -0.3), w(0.45, 1.5, 0.5), lambda x, y, z: 0.0055 * np.sin(17 * y + 9 * x + 4 * np.sin(5 * z + 3 * x)) * (0.5 + 0.5 * np.sin(6 * x - 4 * y)))
    c.box((0.0, 0.012, 0.0), (0.98, 0.042, 0.86), 0.01, 0.01)      # its own low plinth
    return c, 21000


if __name__ == "__main__":      # washington.py OUT: pictures from the front, his left, behind
    import sys
    c, _ = washington()
    for n, axis, sign in (("front", 2, 1), ("left", 0, 1), ("right", 0, -1), ("back", 2, -1)):
        c.look(f"{sys.argv[1]}_{n}.png", axis, sign, {2: (-0.45, 0.75, 0.6 * sign), 0: (0.6 * sign, 0.75, 0.45)}[axis])
