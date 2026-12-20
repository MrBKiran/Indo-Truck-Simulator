"""Checks for geo.py that do not depend on any remembered coordinates.
Run from the project folder:  python -I -m unittest discover -s tools/map -t tools/map
"""
import math
import random
import unittest

import geo

A, F = geo.A, geo.F
E2 = F * (2 - F)


def meridian_arc(phi: float, steps: int = 20000) -> float:
    """Distance along a meridian from the equator to latitude phi (radians), by Simpson integration."""
    def f(p):
        return A * (1 - E2) / (1 - E2 * math.sin(p) ** 2) ** 1.5
    h = phi / steps
    s = f(0) + f(phi)
    for i in range(1, steps):
        s += (4 if i % 2 else 2) * f(i * h)
    return s * h / 3


class ProjectionChecks(unittest.TestCase):
    def test_zone_of_sira_longitude(self):
        self.assertEqual(geo.utm_zone(76.9), 43)
        self.assertEqual(geo.central_meridian(43), 75.0)

    def test_equator_on_central_meridian_is_the_false_origin(self):
        e, n = geo.to_utm(0.0, 75.0, 43)
        self.assertAlmostEqual(e, 500000.0, places=6)
        self.assertAlmostEqual(n, 0.0, places=6)

    def test_northing_on_central_meridian_is_k0_times_arc(self):
        for lat in (1.0, 13.7, 30.0):
            _, n = geo.to_utm(lat, 75.0, 43)
            self.assertAlmostEqual(n, geo.K0 * meridian_arc(math.radians(lat)), delta=0.01, msg="lat %s" % lat)

    def test_round_trip_is_sub_millimetre(self):
        rng = random.Random(7)
        for _ in range(500):
            lat, lon = rng.uniform(8.0, 35.0), rng.uniform(72.0, 78.0)
            e, n = geo.to_utm(lat, lon, 43)
            lat2, lon2 = geo.from_utm(e, n, 43)
            self.assertLess(abs(lat - lat2), 1e-9)
            self.assertLess(abs(lon - lon2), 1e-9)

    def test_distance_scale_matches_the_ellipsoid(self):
        # Two points about 2 km apart near Sira. Ellipsoidal local distance uses the radii of curvature.
        lat1, lon1, lat2, lon2 = 13.700, 76.900, 13.714, 76.912
        mid = math.radians((lat1 + lat2) / 2)
        m_rad = A * (1 - E2) / (1 - E2 * math.sin(mid) ** 2) ** 1.5
        n_rad = A / math.sqrt(1 - E2 * math.sin(mid) ** 2)
        dn = m_rad * math.radians(lat2 - lat1)
        de = n_rad * math.cos(mid) * math.radians(lon2 - lon1)
        geodesic = math.hypot(dn, de)
        e1, n1 = geo.to_utm(lat1, lon1, 43)
        e2, n2 = geo.to_utm(lat2, lon2, 43)
        grid = math.hypot(e2 - e1, n2 - n1)
        lam = math.radians((lon1 + lon2) / 2 - 75.0) * math.cos(mid)
        expected_k = geo.K0 * (1 + lam * lam / 2)            # point scale factor, first order
        self.assertAlmostEqual(grid / geodesic, expected_k, delta=2e-5)


class LocalFrameChecks(unittest.TestCase):
    def setUp(self):
        self.frame = geo.LocalFrame.around(13.7, 76.9)

    def test_origin_is_whole_metres_and_describes_itself(self):
        d = self.frame.describe()
        self.assertEqual(d["zone"], 43)
        self.assertEqual(d["epsg"], 32643)
        self.assertEqual(d["origin_easting_m"], round(d["origin_easting_m"]))
        self.assertEqual(d["origin_northing_m"], round(d["origin_northing_m"]))

    def test_north_east_point_catches_swaps_and_mirroring(self):
        f = self.frame
        lat, lon = geo.from_utm(f.origin_e + 1000.0, f.origin_n + 1000.0, f.zone)   # 1 km north, 1 km east
        x, z = f.to_local(lat, lon)
        self.assertAlmostEqual(x, 1000.0, places=4)       # east is +x
        self.assertAlmostEqual(z, -1000.0, places=4)      # north is -z
        lat_s, lon_s = geo.from_utm(f.origin_e - 500.0, f.origin_n - 250.0, f.zone)  # south-west
        x, z = f.to_local(lat_s, lon_s)
        self.assertAlmostEqual(x, -500.0, places=4)
        self.assertAlmostEqual(z, 250.0, places=4)

    def test_local_round_trip(self):
        f = self.frame
        x, z = f.to_local(13.7125, 76.9188)
        lat, lon = f.to_wgs84(x, z)
        self.assertAlmostEqual(lat, 13.7125, places=9)
        self.assertAlmostEqual(lon, 76.9188, places=9)


if __name__ == "__main__":
    unittest.main()
