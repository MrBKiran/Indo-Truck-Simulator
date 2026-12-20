"""Checks for alignment.py and dem.py. Behaviour under test: polyline resampling, nearest point, offsets,
smoothing, curvature, intersections, the segment index, and SRTM tile reading (row order, bilinear, voids).
No other test file covers these modules. Run: python -I -m unittest discover -s tools/map -t tools/map
"""
import array
import gzip
import math
import os
import sys
import tempfile
import unittest

import alignment as al
import dem


class AlignmentChecks(unittest.TestCase):
    def test_resample_keeps_ends_and_spacing(self):
        line = [(0.0, 0.0), (100.0, 0.0)]
        pts = al.resample(line, 5.0)
        self.assertEqual(len(pts), 21)
        self.assertEqual(pts[0], (0.0, 0.0))
        self.assertAlmostEqual(pts[-1][0], 100.0)
        for a, b in zip(pts, pts[1:]):
            self.assertAlmostEqual(al.dist(a, b), 5.0, places=9)

    def test_point_at_clamps_and_reports_tangent(self):
        line = [(0.0, 0.0), (10.0, 0.0), (10.0, 10.0)]
        cum = al.cumulative(line)
        p, t = al.point_at(line, cum, 15.0)
        self.assertEqual((round(p[0], 9), round(p[1], 9)), (10.0, 5.0))
        self.assertEqual((round(t[0], 9), round(t[1], 9)), (0.0, 1.0))
        self.assertEqual(al.point_at(line, cum, -5.0)[0], (0.0, 0.0))
        self.assertEqual(al.point_at(line, cum, 99.0)[0], (10.0, 10.0))

    def test_nearest_gives_perpendicular_distance_and_station(self):
        line = [(0.0, 0.0), (100.0, 0.0)]
        d, s, q = al.nearest(line, (30.0, 7.0))
        self.assertAlmostEqual(d, 7.0)
        self.assertAlmostEqual(s, 30.0)
        self.assertEqual(q, (30.0, 0.0))

    def test_offset_left_of_eastward_travel_is_north(self):
        line = al.resample([(0.0, 0.0), (100.0, 0.0)], 10.0)
        left = al.offset(line, 2.0)
        self.assertTrue(all(abs(p[1] - 2.0) < 1e-9 for p in left))
        right = al.offset(line, -2.0)
        self.assertTrue(all(abs(p[1] + 2.0) < 1e-9 for p in right))

    def test_gaussian_smooth_fixes_ends_and_calms_zigzag(self):
        zig = [(i * 5.0, (2.0 if i % 2 else -2.0)) for i in range(41)]
        sm = al.gaussian_smooth(zig, 20.0, 5.0)
        self.assertEqual(sm[0], zig[0])
        self.assertEqual(sm[-1], zig[-1])
        self.assertLess(max(abs(p[1]) for p in sm[5:-5]), 0.3)

    def test_moving_average_of_a_constant_and_a_ramp(self):
        self.assertEqual(al.moving_average([4.0] * 9, 5), [4.0] * 9)
        ramp = al.moving_average([float(i) for i in range(11)], 3)
        self.assertAlmostEqual(ramp[5], 5.0)                  # interior of a linear ramp is unchanged
        self.assertAlmostEqual(ramp[0], (0 + 0 + 1) / 3.0)    # edge is replicated

    def test_min_radius_of_a_sampled_circle(self):
        r = 300.0
        circle = [(r * math.cos(a / 100.0), r * math.sin(a / 100.0)) for a in range(0, 150, 5)]
        self.assertAlmostEqual(al.min_radius(circle), r, delta=r * 0.01)
        self.assertEqual(al.min_radius([(0.0, 0.0), (1.0, 0.0), (2.0, 0.0)]), float("inf"))

    def test_intersection(self):
        p = al.intersection((0.0, 0.0), (10.0, 10.0), (0.0, 10.0), (10.0, 0.0))
        self.assertEqual((round(p[0], 9), round(p[1], 9)), (5.0, 5.0))
        self.assertIsNone(al.intersection((0.0, 0.0), (1.0, 0.0), (0.0, 1.0), (1.0, 1.0)))

    def test_segment_index_finds_only_near_segments(self):
        idx = al.SegIndex(64.0)
        idx.add("road", (0.0, 0.0), (500.0, 0.0))
        idx.add("far", (0.0, 900.0), (500.0, 900.0))
        hits = list(idx.near((250.0, 12.0), 30.0))
        self.assertEqual([h[0] for h in hits], ["road"])
        self.assertAlmostEqual(hits[0][1], 12.0)
        self.assertEqual(list(idx.near((250.0, 400.0), 30.0)), [])


class DemChecks(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # 1201 x 1201 tile of N13E076 with height = 1000 + row (so it falls going south), one void sample.
        size = 1201
        a = array.array("h")
        for r in range(size):
            a.extend([1000 + r] * size)
        a[600 * size + 300] = dem.VOID
        if sys.byteorder == "little":
            a.byteswap()
        cls.tmp = tempfile.mkdtemp()
        cls.path = os.path.join(cls.tmp, "N13E076.hgt.gz")
        with gzip.open(cls.path, "wb") as f:
            f.write(a.tobytes())
        cls.tile = dem.Tile.load(cls.path, 13, 76)

    def test_row_zero_is_the_north_edge(self):
        n = self.tile.n
        self.assertAlmostEqual(self.tile.height(13.99999, 76.5), 1000.0, delta=0.05)         # near the top: row 0
        self.assertAlmostEqual(self.tile.height(13.00001, 76.5), 1000.0 + n, delta=0.05)     # near the bottom
        self.assertGreater(self.tile.height(13.2, 76.5), self.tile.height(13.8, 76.5))      # lower latitude = more rows = bigger value

    def test_bilinear_halfway_between_rows(self):
        lat = 14.0 - 100.5 / self.tile.n
        self.assertAlmostEqual(self.tile.height(lat, 76.4), 1100.5, places=6)

    def test_void_and_out_of_tile_raise(self):
        lat = 14.0 - 600.0 / self.tile.n
        lon = 76.0 + 300.0 / self.tile.n
        with self.assertRaises(ValueError):
            self.tile.height(lat - 1e-6, lon + 1e-6)
        with self.assertRaises(ValueError):
            self.tile.height(14.5, 76.5)
        self.assertEqual(self.tile.count_voids(13.4, 13.6, 76.2, 76.3), 1)

    def test_rejects_a_non_square_file(self):
        bad = os.path.join(self.tmp, "bad.hgt")
        with open(bad, "wb") as f:
            f.write(b"\x00\x00" * 10)
        with self.assertRaises(ValueError):
            dem.Tile.load(bad, 13, 76)


if __name__ == "__main__":
    unittest.main()
