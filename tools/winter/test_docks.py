"""Tests of make_docks.py and check_docks.py on a made-up block: a sidewalk 100 m long between two corners, its street, its houses.

    uv run --with numpy --with shapely python -m unittest discover -s tools/winter -p 'test_*.py'
"""
import math, os, re, unittest
from unittest import mock
import numpy as np
import shapely
import check_docks
import make_docks
import street
from make_docks import IN_STREET, ON_SIDE, SECTION

DEEP = 6.0


def quad(x0, z0, x1, z1, lift, slope):
    y = lambda x: lift + slope * x
    a, b, c, d = (x0, y(x0), z0), (x1, y(x1), z0), (x1, y(x1), z1), (x0, y(x0), z1)
    return [[a, b, c], [a, c, d]]


def prop(kind, x, z, yaw=0.0, variant=0, height=0.0, width=0.0, extra=0.0, y=0.0):
    return [x, y, z, height, width, yaw, variant, extra, kind, 0.0]


def block(props=(), slope=0.0, deep=DEEP, walks=(), lanes=(), paths=(), wide=12):
    """The street runs along z 0..`wide` and round both corners; the sidewalk is `deep` m, houses behind it."""
    ground = quad(0, -deep, 100, 0, 0.15, slope) + quad(-40, 0, 140, wide, 0, slope) + quad(-40, -30, 0, 0, 0, slope) + quad(100, -30, 140, 0, 0, slope)
    kinds = [street.PAVEMENT] * 2 + [street.ROAD] * 6
    line = [(0, 0.15, -deep), (0, 0.15, 0), (100, 0.15 + slope * 100, 0), (100, 0.15 + slope * 100, -deep)]
    top = slope * 100 + 10
    wall = [[(0, -9, -deep), (100, -9, -deep), (100, top, -deep)], [(0, -9, -deep), (100, top, -deep), (0, top, -deep)]]
    f = lambda a, *shape: np.array(a, float).reshape(-1, *shape)
    return street.Tile(f(ground, 3, 3), np.array(kinds), f(list(zip(line, line[1:])), 2, 3), f([(-1, 0), (0, 1), (1, 0)], 2), f(wall, 3, 3),
                       f(list(walks), 3, 3), f(list(lanes), 2, 3), np.zeros(len(lanes)), f(list(paths), 2, 3), f(list(props), 10))


def city(tile):
    """Every place's tiles are this one."""
    made = mock.Mock()
    made.return_value.round.return_value = [tile]
    made.return_value.tile.return_value = tile
    return mock.patch.object(street, "City", made)


def planned(tile, x=50, z=0, n=4, was=IN_STREET):
    with city(tile):
        return make_docks.plan_within((0, x, z, n, was), make_docks.NEAR)


def audit(tile, rows, others=()):
    with city(tile), mock.patch.object(make_docks, "KEEP", [(1e5, 1e5, 1e5, 1e5, 1.0)]), mock.patch.object(make_docks, "CARTS", [(1e5, 1e5, 1e5, 1e5, 1.0)]):
        return check_docks.check_station((0, np.array(rows), list(others)))[2]


class Grouping(unittest.TestCase):
    def line(self, x, z, n, kiosk=True, yaw=0.0):
        right, _ = street.frame(yaw)
        out = [prop(street.DOCK, x + right[0] * SECTION * k, z + right[1] * SECTION * k, yaw) for k in range(n)]
        if kiosk:
            out.append(prop(street.DOCK, x + right[0] * (SECTION * (n - 1) + 2.2), z + right[1] * (SECTION * (n - 1) + 2.2), yaw, 1))
        return out

    def test_two_stations_and_a_kiosk_each(self):
        docks = np.array(self.line(498, 10, 5, yaw=0.4) + self.line(498, 30, 3, yaw=0.4))
        found = make_docks.stations(docks[::-1])
        self.assertEqual(sorted(len(s) for s, _ in found), [3, 5])
        self.assertTrue(all(k >= 0 for _, k in found))

    def test_a_gap_in_a_line_is_one_station(self):
        docks = np.array(self.line(0, 0, 3, False) + self.line(3 * SECTION + 12.8, 0, 2))
        self.assertEqual([len(s) for s, _ in make_docks.stations(docks)], [5])

    def test_lines_across_each_other_are_two(self):
        docks = np.array(self.line(0, 0, 4) + self.line(1, 4, 4, yaw=math.pi / 2))
        self.assertEqual(len(make_docks.stations(docks)), 2)


class Laying(unittest.TestCase):
    def best(self, tile, **more):
        ways = planned(tile, **more)
        self.assertTrue(ways)
        return ways[0][1]

    def test_in_the_street_by_the_curb_tails_out(self):
        (mode, n, _, p), = self.best(block())
        self.assertEqual((mode, n, len(p)), (IN_STREET, 4, 5))
        self.assertTrue(np.allclose(p[:, 2], make_docks.CURB_STREET, atol=0.01) and np.allclose(p[:, 1], 0, atol=1e-6))
        self.assertTrue(np.allclose(np.cos(p[:, 5]), 1, atol=1e-4))
        self.assertTrue(np.allclose(np.diff(np.sort(p[:4, 0])), SECTION, atol=1e-6))
        self.assertEqual(audit(block(p), p), [])

    def test_never_round_a_corner(self):
        for mode, n, _, p in (r for _, rows in planned(block(), x=0, n=6) for r in rows):
            self.assertGreater(p[:, 0].min(), 3)
            self.assertEqual(audit(block(p), p), [])

    def test_on_the_sidewalk_only_with_a_way_left(self):
        lane = [[(-40, 0, 1.0), (140, 0, 1.0)]]                     # cars drive along the curb
        self.assertEqual(planned(block(lanes=lane, deep=4.0)), [])
        (mode, _, _, p), = self.best(block(lanes=lane))
        self.assertEqual(mode, ON_SIDE)
        self.assertTrue(np.allclose(p[:, 2], -make_docks.CURB_SIDE, atol=0.01) and np.allclose(p[:, 1], 0.15, atol=1e-6))
        self.assertTrue(np.allclose(np.cos(p[:, 5]), -1, atol=1e-4))
        self.assertEqual(audit(block(p, lanes=lane), p), [])

    def test_follows_a_slope_and_refuses_a_steep_one(self):
        (_, _, _, p), = self.best(block(slope=0.06))
        self.assertTrue(np.allclose(p[:, 1], 0.06 * p[:, 0], atol=0.005) and np.allclose(p[:, 3], 0.06, atol=1e-4))
        self.assertEqual(audit(block(p, slope=0.06), p), [])
        self.assertEqual(planned(block(slope=0.12)), [])

    def test_keeps_off_a_hydrant_and_a_crosswalk(self):
        hydrant = prop(street.HYDRANT, 50, -0.5, y=0.15)
        walk = quad(60, 0, 63, 12, 0, 0)
        for _, rows in planned(block([hydrant], walks=walk)):
            for *_, p in rows:
                self.assertEqual(audit(block([hydrant, *p], walks=walk), p), [])

    def test_splits_when_nothing_is_long_enough(self):
        poles = [prop(street.HYDRANT, x, -0.5, y=0.15) for x in (30, 50, 70)]
        ways = planned(block(poles), n=8)
        self.assertTrue(ways)
        self.assertTrue(all(len(rows) == 2 and rows[0][1] + rows[1][1] == 8 for _, rows in ways))


class Racks(unittest.TestCase):
    def lay(self, rows, props=(), **more):
        with city(block([*props, *rows], **more)):
            at = np.column_stack([np.array(rows), np.arange(len(rows))])
            return make_docks.racks(((0, 0), at, np.zeros(0, object)))[2]

    def test_out_of_the_road_and_along_the_curb(self):
        (_, r), = self.lay([prop(street.RACK, 40, 0.4, 1.0, y=0.0)])
        self.assertAlmostEqual(r[2], -make_docks.RACK_CURB, places=2)
        self.assertAlmostEqual(r[1], 0.15, places=3)
        self.assertAlmostEqual(math.cos(r[5]), 1, places=3)

    def test_two_in_one_place_end_up_apart(self):
        found = [r for _, r in self.lay([prop(street.RACK, 40, -0.5), prop(street.RACK, 40.1, -0.5)])]
        self.assertGreater(abs(found[0][0] - found[1][0]), 0.9 + 0.6)

    def test_off_a_tree(self):
        tree = prop(0, 40, -0.5, extra=0.4, y=0.15)
        (_, r), = self.lay([prop(street.RACK, 40, -0.5)], [tree])
        self.assertGreater(abs(r[0] - 40), 0.8)


class Walking(unittest.TestCase):
    def test_a_line_bends_round_a_row(self):
        row = shapely.box(40, -2.4, 60, -0.45)
        points = np.array([[0, 0.15, -2.5], [100, 0.15, -2.5]])
        new, index = make_docks.lead_round((points, np.array([0, 1])), [row])
        self.assertGreater(shapely.LineString(new[:, [0, 2]]).distance(row), 0.9)
        self.assertTrue(np.allclose(new[[0, -1]], points) and len(index) == len(new))

    def test_one_far_off_stays(self):
        self.assertIsNone(make_docks.lead_round((np.array([[0, 0, -9.0], [100, 0, -9.0]]), np.array([0, 1])), [shapely.box(40, -2, 60, 0)]))


class Audit(unittest.TestCase):
    """Each fault put in by hand is found."""

    def row(self, **change):
        p = np.array([prop(street.DOCK, 40 + SECTION * k, make_docks.CURB_STREET, width=SECTION) for k in range(4)])
        for k, v in change.items():
            p[:, dict(x=0, y=1, z=2, yaw=5)[k]] += v
        return p

    def faults(self, p, props=(), **more):
        return audit(block([*props, *p], **more), p)

    def test_a_good_one(self):
        self.assertEqual(self.faults(self.row()), [])

    def test_bad_ones(self):
        lane, walk = [[(-40, 0, 2.5), (140, 0, 2.5)]], quad(52, 0, 55, 12, 0, 0)
        for fault, p, more in [
                ("half on something else", self.row(z=-0.5), {}), ("off the ground", self.row(y=0.2), {}), ("no curb", self.row(yaw=math.pi, z=1.3), {}),
                ("at a corner", self.row(x=-38), {}), ("not by the curb", self.row(z=1.0), {}), ("in the way of cars", self.row(), dict(lanes=lane)),
                ("crosswalk", self.row(), dict(walks=walk)), (f"by {street.HYDRANT}", self.row(), dict(props=[prop(street.HYDRANT, 45, -0.5)])),
                (f"by {street.CAR}", self.row(), dict(props=[prop(street.CAR, 53, 1.2, math.pi / 2, width=4.6)])),
                ("people walk through it", self.row(), dict(paths=[[(45, 0, -3), (45, 0, 9)]]))]:
            with self.subTest(fault):
                self.assertIn(fault, self.faults(p, **more))

    def test_snow_and_a_bend(self):
        tile = block(self.row())
        tile.bank = np.array(quad(44, 0.2, 46, 1.5, 0.4, 0))
        self.assertIn("in the snow", audit(tile, self.row()))
        p = self.row()
        p[2, 5] += 0.1
        self.assertIn("not straight", self.faults(p))

    def test_in_a_building(self):
        tile = block(self.row())
        tile.roofs = np.array(quad(44, -5, 60, 5, 12, 0))
        self.assertIn("in a building", audit(tile, self.row()))
        self.assertTrue(all((abs(p[:, 0] - 52) > 8).all() for _, rows in planned(tile) for *_, p in rows))

    def test_by_a_strip_of_road_only(self):
        tile = block(self.row(), wide=2.6)
        self.assertIn("no street by it", audit(tile, self.row()))
        self.assertEqual(planned(tile), [])

    def test_a_railways_column(self):
        for x, z, fault in ((45, 3.4, "no way out for the bikes"), (51.8, 0.5, "wall")):
            tile = block(self.row())
            column = [[(x, 0, z), (x + 0.4, 0, z), (x + 0.4, 5, z)], [(x, 0, z), (x + 0.4, 5, z), (x, 5, z)]]
            tile.walls = np.concatenate([tile.walls, np.array(column, float)])
            with self.subTest(fault):
                self.assertIn(fault, audit(tile, self.row()))
                for _, rows in planned(tile):
                    for *_, p in rows:
                        clean = block(p)
                        clean.walls = tile.walls
                        self.assertEqual(audit(clean, p), [])

    def test_a_stop_line_and_boughs(self):
        tile = block(self.row())
        tile.stops = np.array(quad(52, 0, 52.45, 6, 0, 0))
        self.assertIn("stop line", audit(tile, self.row()))
        for _, rows in planned(tile):
            for mode, _, _, p in rows:
                self.assertTrue(mode == ON_SIDE or (abs(p[:, 0] - 52.2) > 1.7).all())
        spruce = prop(street.CONIFER, 45, -4, height=12, width=8, extra=0.4, y=0.15)
        self.assertIn(f"by {street.CONIFER}", self.faults(self.row(), props=[spruce]))
        tree = prop(0, 45, -4, height=12, width=8, extra=0.4, y=0.15)
        self.assertEqual(self.faults(self.row(), props=[tree]), [])

    def test_racks(self):
        def found(*racks):
            with city(block(racks)), mock.patch.object(make_docks, "KEEP", [(1e5, 1e5, 1e5, 1e5, 1.0)]), mock.patch.object(make_docks, "CARTS", [(1e5, 1e5, 1e5, 1e5, 1.0)]):
                return [bad for _, bad in check_docks.check_racks([(0, 0)])]
        good = prop(street.RACK, 40, -0.5, y=0.15)
        self.assertEqual(found(good), [[]])
        self.assertIn("off the sidewalk", found(prop(street.RACK, 40, 0.5))[0])
        self.assertIn("askew", found(prop(street.RACK, 40, -0.5, 0.6, y=0.15))[0])
        self.assertIn("wall", found(prop(street.RACK, 40, -5.9, y=0.15))[0])
        self.assertIn("another rack", found(good, prop(street.RACK, 41, -0.5, y=0.15))[0])
        self.assertIn("off the ground", found(prop(street.RACK, 40, -0.5, y=0.3))[0])


class Places(unittest.TestCase):
    """What the game's own source puts on the streets is on the list."""

    def test_all_kept(self):
        web = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../web")
        number = r"(-?[\d.]+)"
        for file, pattern, most in (("host/where.ts", rf"name: '[^']+', x: {number}, z: {number}", 11), ("host/where.ts", rf"facing\('[^']+', {number}, {number}", 2),
                                    ("blood/carols.blood", rf"Group {{ x: {number}, z: {number}", 6),
                                    ("blood/decks.blood", rf"errands\.Spot {{ x: {number}, y: 0\.0, z: {number}", 3)):
            with open(os.path.join(web, file)) as f:
                found = np.array(re.findall(pattern, f.read()), float)
            self.assertGreaterEqual(len(found), most, file)
            for spot, out in zip(found, make_docks.keep_distance(found, make_docks.KEEP)):
                self.assertLess(out, -2, f"{file}: {spot}")


if __name__ == "__main__":
    unittest.main()
