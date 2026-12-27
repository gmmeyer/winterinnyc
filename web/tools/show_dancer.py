"""Shapes the dancers of the holiday show (blood/show*.blood) in figure.bin's bind space, as tailor.py does the crowd.

    python3 tools/show_dancer.py        (in web, with numpy) writes public/show/dancers.bin

Our own costumes: a fitted bodice with long gloves, a short full skirt that the shader lifts off the thighs, tights, strapped
shoes with a heel, and a headpiece for each of the three scenes (show_dancer.wgsl shows one and hides the others).
The file is tailor.py's: a mesh per level of detail, 14 bytes a corner (people.unpack_clothes reads it).
"""
from math import sin, cos, pi, exp
from pathlib import Path
import struct
import numpy as np
import tailor

# Parts, shared with show_dancer.wgsl.
(FACE, EAR, HAIR, BUN, SNOW_CROWN, HAT, STAR_CROWN, CHEST, BODICE, ARM, HAND, LEG, SHOE, SKIRT, STRAP, FRILL, BELT) = range(17)
# How much the foot is tipped onto its ball by the heel (show_steps.blood's HEEL).
HEEL = 0.36


def skin(x, y, z, tag):
    """Which bones hold a corner: (one, other, share of the other)."""
    side = int(x < 0)
    if tag in (FACE, EAR, HAIR, BUN, SNOW_CROWN, HAT, STAR_CROWN):
        return 6
    if tag == HAND:
        return 10 + 19 * side
    if tag == ARM:
        a = 8 + 19 * side
        if abs(x) < .27:
            return (4, a, (abs(x) - .125) / .12)
        if abs(x) < .62:
            return (a, a + 1, (abs(x) - .425) / .085)
        return (a + 1, a + 2, (abs(x) - .715) / .05)
    if tag in (LEG, SHOE, STRAP):
        b = 45 + side * 4
        if tag != LEG or y < .10:
            return (b + 2, b + 3, (z - .075) / .06)
        if y < .35:
            return (b + 2, b + 1, (y - .085) / .06)
        return (b + 1, b, (y - .485) / .10)
    if tag in (SKIRT, BELT):
        return 1
    if tag == CHEST and y > 1.44:
        return (4, 5, (y - 1.46) / .09) if y < 1.56 else (5, 6, (y - 1.56) / .05)
    if y < 1.0:
        return 1
    if y < 1.10:
        return (1, 2, (y - 1.0) / .10)
    if y < 1.22:
        return (2, 3, (y - 1.10) / .12)
    return (3, 4, (y - 1.22) / .12)


class Dancer(tailor.Mesh):
    def pick(self, rows, *which):
        """The rows a level keeps."""
        ids = which[self.lod - 1] if self.lod else range(len(rows))
        return [rows[i] for i in ids]

    def head(self):
        l = self.lod
        n = (36, 16, 8)[l]
        # As the crowd's (tailor.py), with a finer jaw and chin.
        profile = [(1.571, .013, .012, .071), (1.576, .027, .032, .052), (1.585, .041, .055, .033), (1.600, .053, .073, .020),
                   (1.612, .059, .081, .014), (1.625, .064, .087, .009), (1.638, .068, .092, .004), (1.649, .071, .095, .001),
                   (1.660, .074, .097, -.001), (1.672, .076, .098, -.003), (1.685, .078, .099, -.004), (1.704, .079, .102, -.004),
                   (1.735, .080, .102, -.006), (1.768, .075, .095, -.007), (1.797, .058, .075, -.006), (1.815, .030, .036, -.006),
                   (1.819, .002, .003, -.005)]

        def sculpt(x, y, z, t):
            def hill(a, b, rx, ry):
                return exp(-((abs(x) - a) / rx) ** 2 - ((y - b) / ry) ** 2)
            if z > .02:
                z += (.013 * hill(0, 1.660, .010, .026) + .009 * hill(0, 1.651, .011, .008) + .006 * hill(.010, 1.647, .005, .005)
                      - .006 * hill(.031, 1.686, .019, .012) + .006 * hill(.040, 1.662, .020, .017) + .003 * hill(.03, 1.705, .026, .008)
                      + .006 * hill(0, 1.613, .020, .009) + .004 * hill(0, 1.583, .018, .010))
            return x, y, z
        self.loft(FACE, self.pick(profile, [0, 2, 4, 6, 7, 8, 10, 12, 13, 14, 16], [0, 3, 7, 10, 13, 16]), n, warp=sculpt)
        if l == 0:
            for s in (-1, 1):
                self.oval(EAR, .077 * s, 1.660, .0, .011, .027, .015, 10, 6)

        # Hair combed back into a knot.
        def hairline(x, y, z, t):
            front = max(0, min(1, (cos(t) + .12) * 1.3))
            f = min(1, max(0, (1.827 - y) / .22))
            return x, y + f * .128 * front, z + .010 * front * f
        self.loft(HAIR, self.pick([(1.604, .060, .064, -.030), (1.632, .079, .092, -.018), (1.690, .087, .106, -.012), (1.750, .087, .108, -.010),
                                   (1.795, .074, .091, -.008), (1.822, .046, .060, -.004), (1.832, .002, .003, 0)], [0, 1, 3, 4, 6], [0, 2, 4, 6]),
                  (28, 12, 8)[l], warp=hairline)
        self.oval(BUN, 0, 1.672, -.124, .045, .043, .036, (14, 8, 5)[l], (8, 5, 3)[l],
                  lambda x, y, z, t: (x * (1 + .04 * sin(t * 5 + y * 90)), y, z))

        # A crown of ice needles for the snow, three of them long.
        many = (13, 9, 5)[l]
        for k in range(many):
            a = (k / (many - 1) - .5) * 2.5
            tall = (.036, .058)[k % 2 == (many // 2) % 2] + .026 * cos(a) ** 6
            r = np.array([.088 * sin(a), 1.752, .002 + .094 * cos(a)])
            up = np.array([sin(a) * .30, 1, cos(a) * .34 - .10])
            self.spike(SNOW_CROWN, r, r + up * tall, .0065)
        if l < 2:
            self.cord(SNOW_CROWN, [(.090 * sin(a), 1.752, .002 + .096 * cos(a)) for a in np.linspace(-1.5, 1.5, (15, 7)[l])], .006, 5 - l)

        # A little round hat worn on one side for the avenue, with a quill.
        def tilt(x, y, z, t):
            d = np.array([x, y, z])
            c, s = cos(-.42), sin(-.42)
            x, y = d[0] * c - d[1] * s, d[0] * s + d[1] * c
            c, s = cos(.16), sin(.16)
            y, z = y * c - z * s, y * s + z * c
            return x + .042, y + 1.800, z + .022
        self.loft(HAT, self.pick([(-.012, .066, .066, 0), (.0, .073, .073, 0), (.006, .073, .073, 0), (.008, .058, .058, 0), (.044, .053, .053, 0), (.050, .046, .046, 0),
                                  (.051, .002, .002, 0)], [0, 2, 3, 4, 6], [1, 4, 6]), (22, 10, 7)[l], warp=tilt)
        if l < 2:
            self.cord(HAT, [tilt(.050, .01 + .115 * u, -.02 - .10 * u * u, 0) for u in np.linspace(0, 1, 7 - 3 * l)], .0055, 5 - l)

        # A star's rays for the finale: a fan standing behind the brow.
        rays = (11, 9, 7)[l]
        for k in range(rays):
            a = (k / (rays - 1) - .5) * 2.7
            long = (.075, .135)[k % 2 == (rays // 2) % 2]
            foot = np.array([.072 * sin(a), 1.765 + .045 * cos(a), .030 - .035 * abs(sin(a))])
            self.spike(STAR_CROWN, foot, foot + np.array([sin(a), .28 + .92 * cos(a), -.10]) * long, .0095)
        if l < 2:
            self.cord(STAR_CROWN, [(.083 * sin(a), 1.752 + .055 * cos(a), .042 - .050 * abs(sin(a))) for a in np.linspace(-1.75, 1.75, (17, 7)[l])], .0085, 6 - l)

    def spike(self, tag, a, b, r):
        """A flat diamond needle from a to b."""
        a, b = np.array(a, float), np.array(b, float)
        way = b - a
        side = tailor.unit(np.cross(way, [0, 0, 1]))
        out = tailor.unit(np.cross(side, way))
        mid = a + way * .28
        ring = lambda p, w: [p + side * w, p + out * w * .5, p - side * w, p - out * w * .5]
        self.rings(tag, [ring(a, r * .35), ring(mid, r), ring(b, r * .05)])

    def torso(self):
        l = self.lod
        n = (28, 14, 8)[l]
        bust = lambda x, y: .030 * exp(-((abs(x) - .060) / .040) ** 2 - ((y - 1.292) / .046) ** 2)

        def shape(x, y, z, t):
            seat = .018 * exp(-((abs(x) - .070) / .050) ** 2 - ((y - .905) / .050) ** 2)
            return x, y, z + (bust(x, y) if z > .02 else 0) - (seat if z < -.02 else 0) - (.010 * exp(-(x / .02) ** 2) if 1.05 < y < 1.38 and z < -.04 else 0)
        body = [(.838, .012, .020, .004), (.846, .048, .062, -.002), (.868, .100, .092, -.006), (.900, .145, .108, -.010), (.940, .164, .113, -.012),
                (.980, .163, .109, -.009), (1.030, .147, .098, -.004), (1.080, .128, .089, .000), (1.125, .120, .085, .002), (1.170, .123, .088, .003),
                (1.215, .133, .094, .004), (1.255, .143, .099, .003), (1.292, .149, .100, .000), (1.330, .150, .096, -.006), (1.362, .150, .090, -.012),
                (1.372, .147, .087, -.013)]
        self.loft(BODICE, self.pick(body, [0, 2, 3, 4, 6, 8, 10, 12, 14, 15], [0, 3, 5, 8, 12, 15]), n, warp=shape,
                  shade=lambda x, y, z: min(1, .72 + abs(y - .86) * 4))
        # A heart-shaped edge, and bare shoulders over it.
        chest = [(1.335, .146, .090, -.008), (1.372, .1485, .0865, -.015), (1.405, .148, .078, -.024), (1.432, .138, .068, -.032), (1.455, .112, .058, -.034), (1.472, .082, .052, -.028),
                 (1.488, .058, .048, -.020), (1.510, .047, .046, -.012), (1.545, .0435, .0445, -.004), (1.585, .044, .046, .002), (1.622, .047, .050, .005)]
        self.loft(CHEST, self.pick(chest, [0, 2, 3, 4, 6, 8, 10], [0, 2, 4, 6, 10]), n, warp=shape,
                  shade=lambda x, y, z: min(1, .74 + abs(y - 1.585) * 4.2))
        self.loft(BELT, [(1.052, .141, .0975, -.002), (1.060, .1445, .1005, -.002), (1.092, .1315, .0935, .0), (1.100, .126, .0895, .001)], n)
        # The skirt: folds that open toward the hem. The shader lifts it off a raised thigh.
        rows = [(1.062, .142, .099, -.003), (1.030, .160, .113, -.004), (.985, .194, .148, -.008), (.930, .232, .190, -.010), (.875, .264, .226, -.012), (.825, .290, .254, -.013)]
        waves = (14, 7, 0)[l]

        def folds(x, y, z, t):
            open_ = max(0, (1.03 - y) / .205)
            k = 1 + (.075 if l < 2 else 0) * open_ * sin(t * waves)
            return x * k, y + .008 * open_ * cos(t * waves), z * k
        self.loft(SKIRT, self.pick(rows, [0, 1, 3, 5], [0, 2, 5]), (84, 28, 10)[l], warp=folds, shade=lambda x, y, z: .80 + .2 * min(1, max(0, (1.06 - y) * 5)))
        # An underskirt a little shorter, for its thickness.
        if l < 2:
            low = [(y + .016, rx * .93, rz * .93, z) for y, rx, rz, z in rows]
            self.loft(FRILL, self.pick(low, [1, 3, 5], []), (84, 28)[l], warp=lambda x, y, z, t: folds(x, y, z, t + .22), shade=.72)

    def limbs(self, s):
        l = self.lod
        n = (18, 9, 5)[l]
        leg = [(.050, .029, .070, .010), (.072, .032, .064, -.004), (.094, .031, .050, -.022), (.118, .031, .039, -.033), (.150, .031, .036, -.036), (.190, .035, .041, -.040),
               (.250, .044, .053, -.045), (.315, .051, .061, -.046), (.380, .050, .058, -.039), (.440, .046, .052, -.025), (.490, .046, .051, -.011), (.528, .048, .053, -.002),
               (.565, .048, .053, .001), (.620, .055, .061, .001), (.690, .064, .072, -.001), (.770, .073, .083, -.004), (.840, .079, .090, -.007), (.890, .079, .090, -.009),
               (.930, .067, .077, -.009), (.962, .036, .042, -.009), (.972, .003, .003, -.009)]
        self.loft(LEG, self.pick(leg, [0, 2, 4, 7, 9, 11, 13, 15, 17, 19, 20], [0, 3, 7, 11, 15, 18, 20]), n, .089 * s,
                  shade=lambda x, y, z: min(1, .62 + max(0, .90 - y) * 3.2))
        # The shoe, low in front, and a heel that stands straight when the foot is tipped onto its ball.
        shoe = [(-.005, .001, .060, .044), (-.004, .020, .100, .044), (.000, .031, .118, .045), (.010, .0375, .126, .045), (.030, .0375, .121, .041), (.044, .0355, .108, .029), (.050, .031, .098, .022)]

        def vamp(x, y, z, t):
            # Higher at the heel and toes, open over the instep.
            up = max(0, y - .02) / .03
            return x, y + up * (.030 * max(0, -cos(t)) ** 2 - .006 * max(0, cos(t))), z
        self.loft(SHOE, self.pick(shoe, [0, 1, 2, 4, 6], [0, 2, 6]), n, .089 * s, warp=vamp, power=.86)
        down = np.array([0, -cos(HEEL), -sin(HEEL)])
        top = np.array([.089 * s, .012, -.056])
        if l < 2:
            path = [top - down * .006, top + down * .020, top + down * .052, top + down * .0525]
            wide = [.020, .012, .0105, .0005]
            fore = np.cross([1, 0, 0], down)
            self.rings(SHOE, [[p + r * (sin(a) * np.array([1, 0, 0]) + cos(a) * fore) for a in np.arange(7 - l) * 2 * pi / (7 - l)][::-1] for p, r in zip(path, wide)])
            self.cord(STRAP, [(.089 * s + .0335 * sin(a), .098 + .010 * cos(a), -.024 + .050 * cos(a)) for a in np.linspace(0, 2 * pi, (15, 8)[l])], .0042, 5 - l)

        # Arms run out along x; a long glove from above the elbow.
        arm = [(.118, .026), (.140, .047), (.172, .056), (.205, .055), (.250, .049), (.320, .043), (.390, .039), (.398, .043), (.425, .0405), (.462, .0385), (.500, .040), (.550, .0385), (.620, .033),
               (.690, .0265), (.735, .0245), (.752, .026)]

        def sleeve(x, y, z, t):
            return s * y, 1.441 - s * x, -.066 + z * (1 if y > .3 else .94)
        self.loft(ARM, [(x, r, r, 0) for x, r in self.pick(arm, [0, 2, 3, 5, 6, 7, 9, 11, 13, 15], [0, 2, 5, 9, 12, 15])], (14, 7, 5)[l], warp=sleeve)
        self.oval(HAND, s * .790, 1.441, -.066, .048, .0155, .036, (14, 7, 5)[l], (6, 4, 3)[l])
        if l < 2:
            # Long straight fingers, together.
            for i in range(4 if l == 0 else 2):
                far, z = ((.880, .888, .884, .866)[i], -.094 + .0185 * i) if l == 0 else (.884, -.086 + .034 * i)
                self.oval(HAND, s * (.79 + far) / 2, 1.440, z, (far - .775) / 2, .0088 + .002 * l, .0098 + .006 * l, 7 - 2 * l, 5 - l)
            self.oval(HAND, s * .812, 1.432, -.022, .036, .0095, .0105, 7 - 2 * l, 5 - l)

    def build(self):
        self.head()
        self.torso()
        for s in (-1, 1):
            self.limbs(s)
        print(f'level {self.lod}: {len(self.vertices)} vertices, {len(self.faces)} triangles')
        return (struct.pack('<II', len(self.vertices), 3 * len(self.faces)) + b''.join(self.vertices)
                + np.array(self.faces, dtype='<u2').tobytes())


if __name__ == '__main__':
    tailor.skin = skin
    out = Path(__file__).resolve().parents[1] / 'public/show/dancers.bin'
    out.parent.mkdir(exist_ok=True)
    out.write_bytes(b''.join(Dancer(i).build() for i in range(3)))
    print(out.stat().st_size, 'bytes')
