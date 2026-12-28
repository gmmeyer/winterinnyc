"""The lanes' seating and the walls' trimming, on made-up roads.

    uv run --with numpy --with scipy --with shapely python -m unittest discover -s tools/winter -p 'test_*.py'
"""
import unittest
import numpy as np
from mend_tunnels import GROUND, STRUCTURES
from mend_walls import PARAPET, trimmed
from seat_lanes import seat, sunk


def lane(y, over, floor=None, x=0.0, nodes=(1, 2)):
    """A lane south along x, a point a meter: its height, the ground over it, whether a tunnel's floor lies there."""
    n = len(over)
    row = np.zeros(10)
    row[3:5] = nodes
    place = np.stack([np.full(n, x), np.full(n, y) if np.isscalar(y) else y, np.arange(n, dtype=float)], 1)
    return row, place, np.arange(n, dtype=float), np.asarray(over, float), np.zeros(n, bool) if floor is None else floor


def box(a, b, y):
    """An up-facing floor from a to b (x, z)."""
    p = np.array([[a[0], y, a[1]], [b[0], y, a[1]], [b[0], y, b[1]], [a[0], y, b[1]]], float)
    return p[[[0, 1, 2], [0, 2, 3]]]


class Lanes(unittest.TestCase):
    def test_a_lane_just_under_the_street_comes_up(self):
        over = np.zeros(200)
        over[40:160] = 1.4
        up, = seat([lane(0.0, over)])
        self.assertTrue(np.allclose(up[40:160], 1.4))
        self.assertTrue(np.allclose(up[:40], 0))

    def test_a_tunnel_between_openings_goes_down_until_a_bus_fits(self):
        over = np.full(300, np.nan)         # Open cuts at both ends,
        over[60:240] = 2.6                  # a ceiling lower than a bus between them.
        up, = seat([lane(0.0, over)])
        self.assertTrue((up <= 0).all())
        self.assertAlmostEqual(over[150] - up[150], 3.6, places=1)
        self.assertLess(np.abs(np.diff(up)).max(), 0.09)
        self.assertTrue((up[:60] == 0).all())

    def test_a_lane_on_the_ground_stays(self):
        up, = seat([lane(3.0, np.full(80, 0.05))])
        self.assertTrue((up == 0).all())

    def test_sunk_counts_roofs_that_stick_out(self):
        self.assertEqual(sunk([lane(0.0, [0.0, 1.0, 2.5, 5.0])]), (1, 2))


class Tile:
    def __init__(self, chunks):
        self.chunks, self.lod, self.i, self.j, self.points = chunks, "lod0", 0, 0, []


class Town:
    """One tile: a road at y 0 between x 100 and 110, ground at y 4 on its west side, nothing (the river) on its east."""
    def __init__(self, tops):
        west = np.array([[100, -0.5, 100], [100, -0.5, 200], [100, tops[0], 200], [100, tops[0], 100]], float)
        east = np.array([[110, -0.5, 100], [110, -0.5, 200], [110, tops[1], 200], [110, tops[1], 100]], float)
        self.parts = {STRUCTURES: np.concatenate([box((100, 100), (110, 200), 0.0), west[[[0, 1, 2], [0, 2, 3]]], east[[[0, 1, 2], [0, 2, 3]]]]),
                      GROUND: box((60, 90), (100, 210), 4.0)}
        t = self.parts[STRUCTURES]
        self.t = Tile([[STRUCTURES, t.reshape(-1, 3), None, None, np.arange(len(t) * 3).reshape(-1, 3), None, None, False]])

    def tile(self, lod, i, j):
        return self.t

    def triangles(self, lod, kind, x, z, r):
        return self.parts[kind]


class Walls(unittest.TestCase):
    def tops(self, west, east):
        town = Town((west, east))
        found = trimmed(town, 0, 0)
        place = town.t.chunks[0][1]
        y = found[2][0][1] if found else place[:, 1]
        up = place[:, 1] > 0.1
        return y[up & (place[:, 0] == 100)], y[up & (place[:, 0] == 110)]

    def test_walls_end_a_parapet_over_what_they_hold(self):
        west, east = self.tops(9.0, 7.0)
        self.assertTrue(np.allclose(west, 4 + PARAPET))
        self.assertTrue(np.allclose(east, PARAPET))      # By the river: over the road.

    def test_a_wall_that_ends_under_the_ground_reaches_it(self):
        west, _ = self.tops(3.0, 1.0)
        self.assertTrue(np.allclose(west, 4.05))

    def test_good_walls_stay(self):
        west, east = self.tops(4.6, 0.9)
        self.assertTrue(np.allclose(west, 4.6) and np.allclose(east, 0.9))


if __name__ == "__main__":
    unittest.main()
